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
    /// 网络状态变化（T46 / FR-SRC-008）：离线失败后网恢复自动续播同一首；nil = 不订阅（测试/演示）。
    private let network: (any NetworkReachabilityObserving)?
    private var state: PlaybackState
    private var continuations: [UUID: AsyncStream<PlaybackState>.Continuation] = [:]
    /// 当前已交给 AudioPort 的那一代（audio 事件没有 generation，用这个对齐）
    private var activeGeneration: UInt64 = 0
    private var resolveTask: Task<Void, Never>?
    private var prefetchTask: Task<Void, Never>?
    private var subscriptions: [Task<Void, Never>] = []
    private var started = false
    /// seek 串行：音频层同一时刻只跑一次 seek，避免旧 seek 重试压过新目标。
    private var seekInFlight = false
    private var queuedSeek: SeekRequest?
    /// T87：解析阶段瞬态失败自动重试（同一曲/同一代次）；新代次重新计预算。
    private var resolveRetryGeneration: UInt64 = 0
    private var resolveRetryTrack: TrackID?
    private var resolveRetriesUsed = 0
    private var resolveRetryTask: Task<Void, Never>?
    /// 心动「下一首」端口（T11）：App 启动后经 `setHeartbeatNext` 接线；nil = 不接心动接续。
    private var heartbeatNext: (any HeartbeatNextProviding)?
    /// 用户主动改播放态的动作序号（FR-PLAY-006 用户意图优先）：
    /// 心动 provider 等待期间若有这类动作，迟到的 pick / 回退一律作废，不覆盖用户刚点的歌。
    private var userActionSeq: UInt64 = 0
    public init(audio: any AudioPlayerPort, streams: any StreamServing,
                nowPlaying: any NowPlayingPort, session: any AudioSessionPort,
                snapshots: any PlaybackSnapshotStoring, settings: any PlaybackSettingsReading,
                diagnostics: any DiagnosticsPort,
                seeds: any TrackSeedProviding = IdentityTrackSeedProvider(),
                network: (any NetworkReachabilityObserving)? = nil) {
        self.audio = audio
        self.streams = streams
        self.nowPlaying = nowPlaying
        self.session = session
        self.snapshots = snapshots
        self.settings = settings
        self.diagnostics = diagnostics
        self.seeds = seeds
        self.network = network
        self.state = .idle()
    }
    /// 启动：读回模式、订阅系统事件、按快照恢复（FR-PLAY-012）。
    public func start() async {
        guard !started else { return }
        started = true
        state.mode = await settings.playbackMode()
        subscribeAudio()
        subscribeRemote()
        subscribeNetwork()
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

    /// 接线心动「下一首」端口（T11）；启动后调用即可生效，传 nil 卸下。非心动模式不会询问它。
    public func setHeartbeatNext(_ provider: (any HeartbeatNextProviding)?) async {
        heartbeatNext = provider
    }

    public func send(_ event: PlaybackEvent) async {
        // 心动模式下的「下一首」（按钮/锁屏/耳机）先问心动引擎；拿不到再走原列表推进（T11）。
        // 注意：provider 返回后必须回到 `dispatch`（不递归进入 `send`），否则 nil 回退会再次命中本分支。
        if case .command(.next) = event, state.mode == .heartbeat, let provider = heartbeatNext {
            let seq = userActionSeq
            let entryGeneration = state.generation
            // 心动模式的下一首要先等 provider 选歌：等待前就立刻停旧歌（用户要求切歌即停，不拖延到接续返回）。
            if state.phase == .playing {
                await audio.pause()
            }
            let track = await provider.nextTrackForPlayback(reason: .userNext)
            // provider 等待期间用户主动改了播放态（点歌/换队列/切模式/上一首/seek/停止/暂停）：
            // 迟到 pick 与 nil 回退都作废，不覆盖用户刚点的歌（FR-PLAY-006）。
            guard userActionSeq == seq else {
                // 若是切模式（且用户没换曲/没换队列、generation 未变）：按新模式执行原 next，不卡住。
                if state.mode != .heartbeat, state.generation == entryGeneration {
                    await dispatch(event)
                }
                return
            }
            if let track {
                await dispatch(.heartbeatAdvance(track))
            } else {
                await dispatch(event)
            }
            return
        }
        await dispatch(event)
    }

    /// 事件唯一落点：reduce → publish → perform。
    /// 心动接续先 `await` provider，拿到结果后回到这里统一推进（不递归进入 `send`）。
    private func dispatch(_ event: PlaybackEvent) async {
        noteUserAction(event)
        let effects = reduce(&state, event, now: Date())
        let generation = state.generation
        await publish()
        await perform(effects, generation: generation)
    }

    /// 只有「用户主动改播放态」的动作才推进 `userActionSeq`：
    /// 点歌/新队列/停止/切模式/上一首/seek，以及**明确的暂停**（`.pause`；`.toggle` 仅 playing→暂停时）。
    /// `.command(.next)` 不推进（重叠 next 双消费）；`.heartbeatAdvance` 不推进（它是接续结果本身）；
    /// `.command(.play)` 与 paused 态的 `.toggle` 不推进（用户要播，接续结果照常生效）。
    private func noteUserAction(_ event: PlaybackEvent) {
        switch event {
        case .startQueue, .adoptQueue, .userTappedRow:
            userActionSeq &+= 1
        case .command(.stop), .command(.setMode), .command(.previous), .command(.seek),
             .command(.pause):
            userActionSeq &+= 1
        case .command(.toggle):
            // 递增前 state.phase 是旧值：playing 时 toggle 等价于暂停（用户要停）；
            // paused 时 toggle 等价于播放（用户要播），不取消接续。
            if state.phase == .playing { userActionSeq &+= 1 }
        default:
            break
        }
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

    private func perform(_ effects: [PlaybackEffect], generation: UInt64) async {
        for effect in effects {
            switch effect {
            case .resolve(let index, let deadline):
                beginResolve(index: index, deadline: deadline, generation: generation)
            case .cancelResolve:
                resolveTask?.cancel()
                resolveTask = nil
                resolveRetryTask?.cancel()
                resolveRetryTask = nil
            case .load(let audio, let position, let generation):
                // T46：旧代 load 迟到时不能覆盖新代（否则旧歌的 ready/failed 会被算到新歌头上）。
                guard generation == state.generation else { return }
                await session.activateForPlayback()
                guard generation == state.generation else { return }
                activeGeneration = generation
                let trackKey = state.currentTrackID?.key ?? "-"
                diagnostics.record("playback.load.start track=\(trackKey) generation=\(generation)"
                                   + " origin=\(audio.origin.rawValue) backend=\(audio.backend.rawValue)",
                                   level: .info)
                do {
                    try await self.audio.load(audio.url, at: position)
                } catch {
                    guard generation == state.generation else { return }
                    let mapped = failure(from: error)
                    diagnostics.record("playback.load.fail track=\(trackKey)"
                                       + " generation=\(generation) reason=\(AppFailureCode.encode(mapped))",
                                       level: .warning)
                    await send(.resolveFailed(generation, mapped))
                }
            case .play:
                // 先 acquire(.music)：暂停中用户点播放也要把 owner 从助眠/识曲手里抢回来（旧 2.4.110 根因）。
                await session.activateForPlayback()
                await audio.play()
            case .pause:
                await audio.pause()
            case .seek(let position, let generation, let token):
                await performSeek(position: position, generation: generation, token: token)
            case .prefetch(let index, let token, let deadline):
                beginPrefetch(index: index, token: token, deadline: deadline)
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
                // 停歌后释放 music owner（仅 owner 匹配才生效；已被助眠/识曲抢占时为 stale no-op）。
                await session.deactivate()
            case .scheduleTick:
                break  // 进度由 AudioPort 的 tick 事件驱动，不需要额外定时器
            case .report(let failure):
                let trackKey = state.currentTrackID?.key ?? "-"
                let switched = state.currentTrackID.map { state.blacklist.count(for: $0) } ?? 0
                diagnostics.record("playback.failure \(failure) track=\(trackKey)"
                                   + " badSources=\(switched) generation=\(generation)",
                                   level: .warning)
            }
        }
    }

    private func beginResolve(index: Int, deadline: Deadline, generation: UInt64,
                              fromRetry: Bool = false) {
        // 同一批 effect 可能在 await（如 pause）期间被更新一代的事件越过：旧代 resolve 直接丢弃。
        guard generation == state.generation, let display = display(at: index) else { return }
        if !fromRetry {
            resolveRetryTask?.cancel()
            resolveRetryTask = nil
            if resolveRetryGeneration != generation || resolveRetryTrack != state.currentTrackID {
                resolveRetryGeneration = generation
                resolveRetryTrack = state.currentTrackID
                resolveRetriesUsed = 0
            }
        }
        let intent = state.startIntent
        // T46：把当前曲已确认失效的源交给取流引擎排除（同曲换源，不重复选到刚失败的源）。
        let rejectedURLs = state.blacklist.rejectedURLs(for: display.id)
        let rejecting = streams as? any StreamRejecting
        diagnostics.record("playback.resolve.start track=\(display.id.key) index=\(index)"
                           + " intent=\(intent.rawValue) excluding=\(rejectedURLs.count)",
                           level: .info)
        resolveTask?.cancel()
        resolveTask = Task { [weak self] in
            guard let self else { return }
            if let rejecting {
                await rejecting.setRejectedURLs(rejectedURLs, for: display.id)
            }
            let result = await Self.resolveTarget(display: display, seeds: seeds, streams: streams,
                                                  intent: intent, deadline: deadline)
            guard !Task.isCancelled else { return }
            await self.completeResolve(result, generation: generation)
        }
    }

    private func completeResolve(_ result: StreamResolution, generation: UInt64) async {
        let trackKey = state.currentTrackID?.key ?? "-"
        switch result {
        case .resolved(let audio):
            diagnostics.record("playback.resolve.ok track=\(trackKey) generation=\(generation)"
                               + " backend=\(audio.backend.rawValue) origin=\(audio.origin.rawValue)",
                               level: .info)
            await send(.resolveSucceeded(generation, audio))
        case .failed(let failure):
            diagnostics.record("playback.resolve.fail track=\(trackKey) generation=\(generation)"
                               + " reason=\(AppFailureCode.encode(failure))", level: .warning)
            // T87：解析阶段瞬态失败（noSource/timeout 等）先在引擎内自动重试同一首，不先弹“重试”页。
            if shouldRetryResolve(failure, generation: generation) {
                resolveRetriesUsed += 1
                diagnostics.record("playback.resolve.retry track=\(trackKey)"
                                   + " generation=\(generation) attempt=\(resolveRetriesUsed)"
                                   + " reason=\(AppFailureCode.encode(failure))",
                                   level: .info)
                scheduleResolveRetry(generation: generation)
                return
            }
            await send(.resolveFailed(generation, failure))
        }
    }

    /// 只对「用户主动点的当前曲 / 还没 resolved / 仍在 resolving」做有界自动重试；
    /// 离线走网络恢复、自动续播走 fail 的跳歌口径，这里不重复介入。
    private func shouldRetryResolve(_ failure: AppFailure, generation: UInt64) -> Bool {
        guard state.generation == generation,
              state.phase == .resolving,
              state.resolved == nil,
              state.startIntent.isUserInitiated,
              resolveRetriesUsed < PlaybackPolicies.maxResolveRetries else { return false }
        return PlaybackPolicies.isResolveRetryable(failure)
    }

    private func scheduleResolveRetry(generation: UInt64) {
        resolveRetryTask?.cancel()
        resolveRetryTask = Task { [weak self] in
            do {
                try await ContinuousClock().sleep(for: PlaybackPolicies.resolveRetryDelay)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            await self?.performResolveRetry(generation: generation)
        }
    }

    private func performResolveRetry(generation: UInt64) async {
        guard state.generation == generation,
              state.phase == .resolving,
              state.resolved == nil else { return }
        beginResolve(index: state.index, deadline: Deadline.after(TimeBudget.firstAudio),
                     generation: generation, fromRetry: true)
    }

    private func beginPrefetch(index: Int, token: UInt64, deadline: Deadline) {
        guard let display = display(at: index) else { return }
        prefetchTask?.cancel()
        prefetchTask = Task { [weak self] in
            guard let self else { return }
            let result = await Self.resolveTarget(display: display, seeds: seeds, streams: streams,
                                                  intent: .autoNext, deadline: deadline)
            guard !Task.isCancelled else { return }
            switch result {
            case .resolved(let audio):
                await self.send(.prefetchReady(token: token, index: index, audio: audio))
            case .failed(let failure):
                await self.send(.prefetchFailed(token: token, index: index, failure: failure))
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
            await handleEnded()
        case .failed(let failure):
            let trackKey = state.currentTrackID?.key ?? "-"
            diagnostics.record("playback.audio-failed track=\(trackKey)"
                               + " generation=\(activeGeneration) reason=\(AppFailureCode.encode(failure))",
                               level: .warning)
            await send(.resolveFailed(activeGeneration, failure))
        case .routeChanged(let route):
            await send(.audioRouteChanged(route))
        case .routeLost:
            await send(.audioRouteLost)
        case .interrupted(let began):
            await send(.interruption(began))
        }
    }

    /// 曲终：心动模式先问心动引擎（reason=.trackEnded）；拿不到再走原 `itemEnded`（列表下一首/末尾停住）。
    /// T46 / FR-SRC-008：订阅网络状态变化；离线失败后网恢复 → 自动重试当前曲（走唯一 retry 口径）。
    private func subscribeNetwork() {
        guard let network else { return }
        subscriptions.append(Task { [weak self] in
            guard let self else { return }
            for await offline in network.offlineChanges() where !offline {
                let failed = await self.snapshot()
                guard failed.phase == .failed(.offline), let item = failed.currentItem else { continue }
                self.diagnostics.record("playback.retry-on-network track=\(item.id.key)", level: .info)
                await self.send(.command(.play))
            }
        })
    }

    private func handleEnded() async {
        if state.mode == .heartbeat, let provider = heartbeatNext {
            // 先记下动作序号与这一代音频：等待期间用户主动改播放态 → 本次曲终结果作废（不覆盖用户意图）；
            // 回退的 itemEnded 必须带旧代，由 reducer 的 generation 校验丢弃，避免误推进新曲。
            let seq = userActionSeq
            let endedGeneration = activeGeneration
            let track = await provider.nextTrackForPlayback(reason: .trackEnded)
            guard userActionSeq == seq else {
                // 切模式（用户没点歌/停止）→ 按新模式推进原 itemEnded，不卡在「playing + 已播完」；
                // 若用户点歌换了 generation，itemEnded 会被 reducer 丢弃，不会误推进用户新曲。
                if state.mode != .heartbeat {
                    await dispatch(.itemEnded(endedGeneration))
                }
                return
            }
            if let track {
                await dispatch(.heartbeatAdvance(track))
            } else {
                await dispatch(.itemEnded(endedGeneration))
            }
            return
        }
        await dispatch(.itemEnded(activeGeneration))
    }

    // MARK: - 快照与锁屏

    private func persistSnapshot() async {
        // 模式与快照分开持久化（R13）：无队列/无当前曲也要同步 .playMode（切模式不落盘会重启丢失）。
        let savedMode = await settings.playbackMode()
        if state.mode != savedMode {
            await settings.savePlaybackMode(state.mode)
        }
        // 队列还没有（刚冷启动、restore 还没跑完）时**保留旧快照**：
        // 否则一次后台切换就会把仅有的断点抹掉（真机 2026-12-13 复现过）。
        // 清空只由用户主动 stop 走 .clearSnapshot。
        guard let queue = state.queue, state.currentItem != nil else { return }
        let ahead = min(queue.count, state.index + 1 + PlaybackPolicies.snapshotAheadLimit)
        let atEnd = state.duration > 0 && state.position >= state.duration
        let snapshot = PlaybackSnapshot(items: Array(queue.items.prefix(ahead)),
                                        origin: queue.origin, index: state.index,
                                        position: state.position, duration: state.duration,
                                        mode: state.mode, savedAt: Date(),
                                        completedNaturally: state.phase == .paused && atEnd)
        await snapshots.save(snapshot)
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

}

private struct SeekRequest {
    let position: TimeInterval
    let generation: UInt64
    let token: UInt64
}

private extension PlaybackEngine {
    /// 串行执行 seek：同一时刻只让音频层跑一次 seek，连续 seek 只保留最新一次。
    /// audio.seek 返回（完成或重试耗尽）后发令牌完成事件；迟到完成由令牌/代次丢弃。
    func performSeek(position: TimeInterval, generation: UInt64, token: UInt64) async {
        let request = SeekRequest(position: position, generation: generation, token: token)
        guard !seekInFlight else {
            queuedSeek = request
            return
        }
        seekInFlight = true
        var current = request
        var landed = current.position
        while true {
            if state.generation == current.generation,
               state.pendingSeekToken == current.token {
                landed = await audio.seek(to: current.position)
            }
            if let next = queuedSeek {
                queuedSeek = nil
                current = next
                continue
            }
            await send(.seekSettled(generation: current.generation, token: current.token,
                                    position: landed))
            // settle 挂起期间进来的新 seek 也要继续处理；队列清空后才允许退出。
            guard let next = queuedSeek else { break }
            queuedSeek = nil
            current = next
        }
        seekInFlight = false
    }
}
