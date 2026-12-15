import Foundation
import JZCore

/// 播放引擎：事件串行入口 + effect 执行。所有异步结果带 generation，过期即丢（D5）。
public actor PlaybackEngine: PlaybackControlling {
    private let audio: any AudioPlayerPort
    private let streams: any StreamServing
    private let nowPlaying: any NowPlayingPort
    private let session: any AudioSessionPort
    private let snapshots: any PlaybackSnapshotStoring
    private let settings: any PlaybackSettingsReading
    private let diagnostics: any DiagnosticsPort
    /// 取流种子来源（S2：B 站榜行经此解析四平台 seed；普通记录走默认 `IdentityTrackSeedProvider`）。
    private let seeds: any TrackSeedProviding

    private var state: PlaybackState
    private var continuations: [UUID: AsyncStream<PlaybackState>.Continuation] = [:]
    /// 当前已交给 AudioPort 的那一代（audio 事件没有 generation，用这个对齐）
    private var activeGeneration: UInt64 = 0
    private var resolveTask: Task<Void, Never>?
    private var prefetchTask: Task<Void, Never>?
    private var subscriptions: [Task<Void, Never>] = []
    private var started = false

    public init(audio: any AudioPlayerPort, streams: any StreamServing,
                nowPlaying: any NowPlayingPort, session: any AudioSessionPort,
                snapshots: any PlaybackSnapshotStoring, settings: any PlaybackSettingsReading,
                diagnostics: any DiagnosticsPort,
                seeds: any TrackSeedProviding = IdentityTrackSeedProvider()) {
        self.audio = audio
        self.streams = streams
        self.nowPlaying = nowPlaying
        self.session = session
        self.snapshots = snapshots
        self.settings = settings
        self.diagnostics = diagnostics
        self.seeds = seeds
        self.state = .idle()
    }

    /// 启动：读回模式、订阅系统事件、按快照恢复（FR-PLAY-012）。
    public func start() async {
        guard !started else { return }
        started = true
        state.mode = await settings.playbackMode()
        subscribeAudio()
        subscribeRemote()
        if let snapshot = await snapshots.load() {
            await send(.restore(snapshot))
        }
    }

    public func snapshot() -> PlaybackState { state }

    public func updates() -> AsyncStream<PlaybackState> {
        AsyncStream { continuation in
            let id = UUID()
            continuations[id] = continuation
            continuation.yield(state)
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeObserver(id) }
            }
        }
    }

    public func send(_ event: PlaybackEvent) async {
        let effects = reduce(&state, event, now: Date())
        await publish()
        await perform(effects)
    }

    // MARK: - 观察者

    private func removeObserver(_ id: UUID) {
        continuations[id] = nil
    }

    private func publish() async {
        for continuation in continuations.values {
            continuation.yield(state)
        }
    }

    // MARK: - effect 执行

    private func perform(_ effects: [PlaybackEffect]) async {
        for effect in effects {
            switch effect {
            case .resolve(let index, let deadline):
                beginResolve(index: index, deadline: deadline)
            case .cancelResolve:
                resolveTask?.cancel()
                resolveTask = nil
            case .load(let audio, let position, let generation):
                activeGeneration = generation
                await session.activateForPlayback()
                do {
                    try await self.audio.load(audio.url, at: position)
                } catch {
                    await send(.resolveFailed(generation, failure(from: error)))
                }
            case .play:
                await audio.play()
            case .pause:
                await audio.pause()
            case .seek(let position):
                await audio.seek(to: position)
            case .prefetch(let index, let deadline):
                beginPrefetch(index: index, deadline: deadline)
            case .cancelPrefetch:
                prefetchTask?.cancel()
                prefetchTask = nil
            case .persistSnapshot:
                await persistSnapshot()
            case .clearSnapshot:
                await snapshots.clear()
            case .updateNowPlaying:
                await pushNowPlaying()
            case .stopAudio:
                resolveTask?.cancel()
                resolveTask = nil
                await audio.stop()
                await nowPlaying.clear()
            case .scheduleTick:
                break  // 进度由 AudioPort 的 tick 事件驱动，不需要额外定时器
            case .report(let failure):
                diagnostics.record("playback.failure \(failure)", level: .warning)
            }
        }
    }

    private func beginResolve(index: Int, deadline: Deadline) {
        guard let display = display(at: index) else { return }
        let intent = state.startIntent
        let generation = state.generation
        resolveTask?.cancel()
        resolveTask = Task { [weak self] in
            guard let self else { return }
            let result = await Self.resolveTarget(display: display, seeds: seeds, streams: streams,
                                                  intent: intent, deadline: deadline)
            guard !Task.isCancelled else { return }
            await self.completeResolve(result, generation: generation)
        }
    }

    /// 先解析取流种子（普通记录即时；B 站榜行经 `TrackSeedProviding` 解析四平台 seed），
    /// 再以同一总截止时刻取流。**展示身份 `display` 原样进 `PlaybackTarget`，解析结果只进 seed**
    /// （FR-HOME-009：歌名/歌手/封面永远不会被解析结果覆盖）。
    private static func resolveTarget(display: DisplayedTrack, seeds: any TrackSeedProviding,
                                      streams: any StreamServing, intent: UserIntentKind,
                                      deadline: Deadline) async -> StreamResolution {
        let seedResult = await seeds.seed(for: display, before: deadline)
        guard !Task.isCancelled else { return .failed(.cancelled) }
        switch seedResult {
        case .failure(let failure):
            return .failed(failure)
        case .success(let seed):
            return await streams.resolve(PlaybackTarget(display: display, seed: seed),
                                         intent: intent, before: deadline)
        }
    }

    private func completeResolve(_ result: StreamResolution, generation: UInt64) async {
        switch result {
        case .resolved(let audio):
            await send(.resolveSucceeded(generation, audio))
        case .failed(let failure):
            await send(.resolveFailed(generation, failure))
        }
    }

    private func beginPrefetch(index: Int, deadline: Deadline) {
        guard let display = display(at: index) else { return }
        prefetchTask?.cancel()
        prefetchTask = Task { [weak self] in
            guard let self else { return }
            let result = await Self.resolveTarget(display: display, seeds: seeds, streams: streams,
                                                  intent: .autoNext, deadline: deadline)
            guard !Task.isCancelled else { return }
            switch result {
            case .resolved(let audio):
                await self.send(.prefetchReady(index, audio))
            case .failed(let failure):
                await self.send(.prefetchFailed(index, failure))
            }
        }
    }

    private func display(at index: Int) -> DisplayedTrack? {
        guard let queue = state.queue, index >= 0, index < queue.count else { return nil }
        return queue.items[index]
    }

    // MARK: - 系统事件订阅

    private func subscribeAudio() {
        let task = Task { [weak self] in
            guard let self else { return }
            let stream = await self.audio.events()
            for await event in stream {
                await self.handleAudio(event)
            }
        }
        subscriptions.append(task)
    }

    private func subscribeRemote() {
        let task = Task { [weak self] in
            guard let self else { return }
            let stream = await self.nowPlaying.commands()
            for await command in stream {
                await self.handleRemote(command)
            }
        }
        subscriptions.append(task)
    }

    private func handleAudio(_ event: AudioPlayerEvent) async {
        switch event {
        case .ready:
            await send(.itemReady(activeGeneration))
        case .tick(let position, let duration):
            await send(.tick(activeGeneration, position: position, duration: duration))
        case .ended:
            await send(.itemEnded(activeGeneration))
        case .failed(let failure):
            await send(.resolveFailed(activeGeneration, failure))
        case .routeChanged(let route):
            await send(.audioRouteChanged(route))
        case .routeLost:
            await send(.audioRouteLost)
        case .interrupted(let began):
            await send(.interruption(began))
        }
    }

    private func handleRemote(_ command: NowPlayingCommand) async {
        switch command {
        case .play: await send(.command(.play))
        case .pause: await send(.command(.pause))
        case .toggle: await send(.command(.toggle))
        case .next: await send(.command(.next))
        case .previous: await send(.command(.previous))
        case .seek(let position): await send(.command(.seek(position)))
        }
    }

    // MARK: - 快照与锁屏

    private func persistSnapshot() async {
        // 队列还没有（刚冷启动、restore 还没跑完）时**保留旧快照**：
        // 否则一次后台切换就会把仅有的断点抹掉（真机 2026-12-13 复现过）。
        // 清空只由用户主动 stop 走 .clearSnapshot。
        guard let queue = state.queue, state.currentItem != nil else { return }
        let ahead = min(queue.count, state.index + 1 + PlaybackPolicies.snapshotAheadLimit)
        let snapshot = PlaybackSnapshot(items: Array(queue.items.prefix(ahead)),
                                        origin: queue.origin, index: state.index,
                                        position: state.position, duration: state.duration,
                                        mode: state.mode, savedAt: Date(),
                                        completedNaturally: false)
        await snapshots.save(snapshot)
        let savedMode = await settings.playbackMode()
        if state.mode != savedMode {
            await settings.savePlaybackMode(state.mode)
        }
    }

    private func pushNowPlaying() async {
        guard let item = state.currentItem else {
            await nowPlaying.clear()
            return
        }
        let artwork = item.coverURL.flatMap { URL(string: $0) }
        await nowPlaying.update(NowPlayingItem(title: item.title,
                                               artist: item.artistLine,
                                               album: item.album,
                                               duration: state.duration,
                                               position: state.position,
                                               isPlaying: state.phase == .playing,
                                               artworkURL: artwork))
    }

    private func failure(from error: Error) -> AppFailure {
        if let failure = error as? AppFailure { return failure }
        return .unknown("audio-load")
    }
}
