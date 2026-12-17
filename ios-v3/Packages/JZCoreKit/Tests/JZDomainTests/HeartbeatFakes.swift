import Foundation
import XCTest
import JZCore
@testable import JZDomain

// MARK: - 文件 / 诊断 / 时钟

/// 内存文件桩（不触真实 Documents；键 = 路径，值 = 字节）。
actor HeartbeatMemoryFiles: FileStore {
    private var storage: [String: Data] = [:]

    func read(at path: String) async throws(AppFailure) -> Data {
        guard let data = storage[path] else { throw AppFailure.fileMissing }
        return data
    }

    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure) {
        storage[path] = data
    }

    func remove(at path: String) async throws(AppFailure) {
        guard storage.removeValue(forKey: path) != nil else { throw AppFailure.fileMissing }
    }

    func put(_ path: String, _ data: Data) { storage[path] = data }
    func raw(_ path: String) -> Data? { storage[path] }
    func has(_ path: String) -> Bool { storage[path] != nil }
}

/// 写入必失败的 FileStore（验证「写失败只诊断不崩」）。
actor HeartbeatWriteFailingFiles: FileStore {
    func read(at path: String) async throws(AppFailure) -> Data { throw AppFailure.fileMissing }
    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure) { throw AppFailure.diskFull }
    func remove(at path: String) async throws(AppFailure) { throw AppFailure.fileMissing }
}

final class HeartbeatDiagnostics: DiagnosticsPort, @unchecked Sendable {
    struct Event: Equatable {
        let message: String
        let level: DiagnosticLevel
    }

    private let lock = NSLock()
    private var storage: [Event] = []

    func record(_ event: String, level: DiagnosticLevel) {
        lock.lock()
        defer { lock.unlock() }
        storage.append(Event(message: event, level: level))
    }

    var events: [Event] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    var messages: [String] { events.map(\.message) }

    func contains(_ prefix: String) -> Bool {
        messages.contains { $0.hasPrefix(prefix) }
    }
}

/// 可控时钟（测试用；不读真实时间）。
final class HeartbeatClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date

    init(_ start: Date = HeartbeatFixtures.baseNow) { self.value = start }

    func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func advance(by interval: TimeInterval) {
        lock.lock()
        value = value.addingTimeInterval(interval)
        lock.unlock()
    }

    func set(_ date: Date) {
        lock.lock()
        value = date
        lock.unlock()
    }
}

// MARK: - 夹具

enum HeartbeatFixtures {
    static let baseNow = Date(timeIntervalSince1970: 1_800_000_000)

    static func track(_ raw: String, title: String? = nil, artist: String = "歌手",
                      duration: TimeInterval = 200, platform: MusicPlatform = .qq) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: platform.rawValue, raw: raw),
                       title: title ?? "歌\(raw)",
                       artists: [artist], album: "专辑", duration: duration,
                       coverURL: nil, platform: platform)
    }

    /// 旧 `Track`（导入歌单 fixture 用；`DownloadRecordCodec.displayTrack(from:)` 还原展示字段）。
    static func legacySong(_ raw: String, title: String, singer: String,
                           album: String = "旧专辑", duration: TimeInterval = 210,
                           platform: MusicPlatform = .qq) -> Track {
        Track(platform: platform.rawValue, platformID: raw, name: title, singer: singer,
              album: album, duration: duration, picURL: "https://img.test/\(raw).jpg")
    }

    static func resolvedAudio(_ track: DisplayedTrack) -> ResolvedAudio {
        ResolvedAudio(url: URL(string: "https://fake.test/\(track.id.key).mp3")!,
                      backend: "fake",
                      facts: AudioFacts(container: .mp3, totalBytes: 8_000_000,
                                        measuredKbps: 320, measuredDuration: track.duration,
                                        method: .rangeSniff),
                      identity: .same(.exactTitle), origin: .network)
    }

    static func playingState(queue: [DisplayedTrack], index: Int = 0,
                             mode: PlaybackMode = .heartbeat) -> PlaybackState {
        var state = PlaybackState.idle(mode: mode)
        if let playQueue = QueueFactory.all(queue, origin: .search),
           index >= 0, index < queue.count {
            state.queue = playQueue
            state.index = index
            state.phase = .playing
            state.position = 0
            state.duration = queue[index].duration
        }
        return state
    }

    static func downloadItem(_ track: DisplayedTrack, status: DownloadStatus,
                             createdAt: Date = baseNow) -> DownloadItem {
        DownloadItem(track: track, requestedQuality: .high, status: status, createdAt: createdAt)
    }
}

enum HeartbeatTestTiming {
    /// 短时序：单测不等真实 2s/10s。
    static let fast = HeartbeatTiming(planDelay: .milliseconds(5),
                                      fallbackWait: .milliseconds(500),
                                      livePlanBudget: .milliseconds(800),
                                      lookaheadBudget: .seconds(2),
                                      candidateResolve: .milliseconds(600),
                                      planAttempts: 4,
                                      lookahead: 2)
}

// MARK: - 五路信号 / 热榜 / 搜索 / 试流 / 设置

actor FakeHeartbeatSignals: HeartbeatSignalReading {
    private var current: HeartbeatSignals
    private(set) var calls = 0

    init(_ signals: HeartbeatSignals = HeartbeatSignals(now: HeartbeatFixtures.baseNow)) {
        self.current = signals
    }

    func set(_ signals: HeartbeatSignals) { current = signals }

    func signals(now: Date) async -> HeartbeatSignals {
        calls += 1
        var snapshot = current
        snapshot.now = now
        return snapshot
    }
}

actor FakeHeartbeatHot: HeartbeatHotChartReading {
    private var result: Result<[DisplayedTrack], AppFailure>
    private(set) var calls = 0
    private(set) var forces: [Bool] = []

    init(_ tracks: [DisplayedTrack] = [], failure: AppFailure? = nil) {
        if let failure {
            result = .failure(failure)
        } else {
            result = .success(tracks)
        }
    }

    func set(_ tracks: [DisplayedTrack], failure: AppFailure? = nil) {
        if let failure {
            result = .failure(failure)
        } else {
            result = .success(tracks)
        }
    }

    func loadChartSongs(force: Bool) async -> Result<[DisplayedTrack], AppFailure> {
        calls += 1
        forces.append(force)
        return result
    }
}

actor FakeHeartbeatSearch: SearchServing {
    private var responses: [String: [DisplayedTrack]] = [:]
    private var defaultSongs: [DisplayedTrack] = []
    private var delays: [String: Duration] = [:]
    private var defaultDelay: Duration?
    private(set) var requests: [SearchRequest] = []

    init(responses: [String: [DisplayedTrack]] = [:], defaultSongs: [DisplayedTrack] = []) {
        self.responses = responses
        self.defaultSongs = defaultSongs
    }

    func set(_ songs: [DisplayedTrack], for query: String) { responses[query] = songs }
    func setDefault(_ songs: [DisplayedTrack]) { defaultSongs = songs }
    func setDelay(_ delay: Duration?, for query: String) { delays[query] = delay }
    func setDefaultDelay(_ delay: Duration?) { defaultDelay = delay }

    func search(_ request: SearchRequest) async -> SearchOutcome {
        requests.append(request)
        let keyword = request.text
        if let delay = delays[keyword] ?? defaultDelay {
            do {
                try await ContinuousClock().sleep(for: delay)
            } catch {
                let empty = SearchOutcome(request: request, songs: [], platformStatus: [],
                                          mergedCount: 0, dedupedCount: 0, hasMore: false)
                return empty
            }
        }
        let songs = responses[keyword] ?? defaultSongs
        return SearchOutcome(request: request, songs: songs, platformStatus: [],
                             mergedCount: songs.count, dedupedCount: songs.count, hasMore: false)
    }

    func suggest(_ prefix: String) async -> [Suggestion] { [] }
}

/// 候选试流/预取假件：可配置失败曲目、整轮失败、慢首调（验证等待上限）、逐曲延迟。
actor FakeHeartbeatStreams: HeartbeatStreamResolving {
    private var failing: Set<String> = []
    private var failAll = false
    private var delays: [String: Duration] = [:]
    private var slowCalls = 0
    private var slowDelay: Duration?
    private var callCount = 0
    private var gatedCall: Int?
    private var gateContinuation: CheckedContinuation<Void, Never>?
    private(set) var gatedCallReached = false
    private(set) var calls: [TrackID] = []
    private(set) var deadlines: [Deadline] = []

    func fail(_ tracks: [DisplayedTrack]) {
        for track in tracks { failing.insert(track.id.key) }
    }

    func setFailAll(_ value: Bool) { failAll = value }

    func setDelay(_ delay: Duration?, for tracks: [DisplayedTrack]) {
        for track in tracks { delays[track.id.key] = delay }
    }

    /// 前 `count` 次调用慢到 deadline（被取消 → cancelled；否则 timeout），用于验证 fallbackWait 有上限。
    func setSlowFirstCalls(_ count: Int, delay: Duration) {
        slowCalls = count
        slowDelay = delay
    }

    /// 把第 `call` 次 `resolve` 卡在一个闸上（测试「现场算期间用户手点」：等 `gatedCallReached` 后 `openGate()`）。
    func gate(call: Int) {
        gatedCall = call
        gatedCallReached = false
    }

    func openGate() {
        gateContinuation?.resume()
        gateContinuation = nil
    }

    func resolve(_ track: DisplayedTrack, before deadline: Deadline) async -> StreamResolution {
        calls.append(track.id)
        deadlines.append(deadline)
        callCount += 1
        if callCount == gatedCall {
            gatedCallReached = true
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                gateContinuation = continuation
            }
        }
        if callCount <= slowCalls, let slowDelay {
            let target = Deadline(instant: ContinuousClock().now.advanced(by: slowDelay)).capped(by: deadline)
            do {
                try await ContinuousClock().sleep(until: target.instant)
            } catch {
                return .failed(.cancelled)
            }
            return .failed(.timeout)
        }
        if let delay = delays[track.id.key] {
            let target = Deadline(instant: ContinuousClock().now.advanced(by: delay)).capped(by: deadline)
            do {
                try await ContinuousClock().sleep(until: target.instant)
            } catch {
                return .failed(.cancelled)
            }
            if target == deadline { return .failed(.timeout) }
        }
        if failAll || failing.contains(track.id.key) { return .failed(.noSource) }
        return .resolved(HeartbeatFixtures.resolvedAudio(track))
    }
}

actor FakeHeartbeatSettings: HeartbeatSettingsReading {
    private var share: Double
    private(set) var reads = 0

    init(share: Double = SettingsPolicies.heartbeatOldShareDefault) { self.share = share }

    func set(_ value: Double) { share = value }

    func heartbeatOldShare() async -> Double {
        reads += 1
        return share
    }
}

// MARK: - 下载（采集器读 completed.createdAt）

actor FakeHeartbeatDownloads: DownloadServing {
    private var stored: [DownloadItem]
    private(set) var itemsCalls = 0

    init(_ items: [DownloadItem] = []) { self.stored = items }

    func set(_ items: [DownloadItem]) { stored = items }
    func start() async {}
    func enqueue(_ track: DisplayedTrack, quality: QualityTier) async -> DownloadEnqueueResult {
        .rejected(.unknown("fake"))
    }
    func confirm(_ id: DownloadID) async {}
    func decline(_ id: DownloadID) async {}
    func cancel(_ id: DownloadID) async {}
    func delete(_ id: DownloadID) async {}
    func retry(_ id: DownloadID) async -> DownloadEnqueueResult { .rejected(.unknown("fake")) }
    func items() async -> [DownloadItem] { itemsCalls += 1; return stored }
    func changes() async -> AsyncStream<[DownloadItem]> { AsyncStream { _ in } }
    func downloadedFile(for id: TrackID) async -> DownloadedFile? { nil }
    func refreshFilePresence() async {}
    func unresolved() async -> [DownloadItem] { [] }
    func unresolvedText() async -> String { "" }
    func saveLocation() async -> DownloadSaveLocation {
        DownloadSaveLocation(displayName: "默认", path: "/tmp/fake", isDefault: true)
    }
    func setSaveLocation(url: URL) async throws(AppFailure) -> DownloadSaveLocation {
        DownloadSaveLocation(displayName: url.lastPathComponent, path: url.path, isDefault: false)
    }
    func resetSaveLocation() async {}
}

/// 播放引擎（真实 `PlaybackEngine` 测试用）的 `StreamServing` 假件：记录 intent/target，返回已解析音频。
actor FakePlaybackStreams: StreamServing {
    private var failing: Set<String> = []
    private var failAll = false
    private(set) var calls: [TrackID] = []
    private(set) var intents: [UserIntentKind] = []
    private(set) var targets: [PlaybackTarget] = []

    func fail(_ tracks: [DisplayedTrack]) {
        for track in tracks { failing.insert(track.id.key) }
    }

    func setFailAll(_ value: Bool) { failAll = value }

    func resolve(_ target: PlaybackTarget, intent: UserIntentKind,
                 before deadline: Deadline) async -> StreamResolution {
        calls.append(target.trackID)
        intents.append(intent)
        targets.append(target)
        if failAll || failing.contains(target.trackID.key) { return .failed(.noSource) }
        return .resolved(HeartbeatFixtures.resolvedAudio(target.display))
    }
}

// MARK: - 播放控制假件（引擎单测：模拟 PlaybackEngine 的 .heartbeatAdvance / .command(.next) / 手动点歌）

actor FakeHeartbeatPlayback: PlaybackControlling {
    private var state: PlaybackState
    private var continuations: [UUID: AsyncStream<PlaybackState>.Continuation] = [:]
    private var nextProvider: (any HeartbeatNextProviding)?
    private(set) var sentEvents: [PlaybackEvent] = []
    private(set) var providerNextCalls = 0

    init(queue: [DisplayedTrack] = [], index: Int = 0, mode: PlaybackMode = .heartbeat,
         origin: QueueOrigin = .search) {
        self.state = HeartbeatFixtures.playingState(queue: queue, index: index, mode: mode)
        if let playQueue = QueueFactory.all(queue, origin: origin),
           index >= 0, index < queue.count {
            self.state.queue = playQueue
        }
    }

    func setProvider(_ provider: (any HeartbeatNextProviding)?) { nextProvider = provider }

    func snapshot() async -> PlaybackState { state }

    func updates() async -> AsyncStream<PlaybackState> {
        let current = state
        return AsyncStream { continuation in
            let id = UUID()
            continuations[id] = continuation
            continuation.yield(current)
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeContinuation(id) }
            }
        }
    }

    private func removeContinuation(_ id: UUID) { continuations[id] = nil }

    private func publish() {
        for continuation in continuations.values { continuation.yield(state) }
    }

    func send(_ event: PlaybackEvent) async {
        sentEvents.append(event)
        switch event {
        case .heartbeatAdvance(let track):
            applyHeartbeatAdvance(track)
            publish()
        case .command(.next):
            // 与 PlaybackEngine 同口径：心动模式先问 provider；nil → 走原列表推进（index+1 / 末尾停住）。
            if state.mode == .heartbeat, let provider = nextProvider {
                providerNextCalls += 1
                let track = await provider.nextTrackForPlayback(reason: .userNext)
                if let track {
                    // 与 PlaybackEngine 同口径：拿到推荐曲 → 派发 `.heartbeatAdvance(track)`。
                    sentEvents.append(.heartbeatAdvance(track))
                    applyHeartbeatAdvance(track)
                } else {
                    applyCommandNext()
                }
            } else {
                applyCommandNext()
            }
            publish()
        case .command(.setMode(let mode)):
            state.mode = mode
            publish()
        case .command(.stop):
            state = PlaybackState.idle(mode: state.mode)
            publish()
        case .command(.play):
            if state.phase == .paused, state.currentItem != nil {
                state.phase = .playing
                publish()
            }
        default:
            break
        }
    }

    /// 模拟用户点行（整列队列、当前项=所点行；mode 不变）。
    func playQueue(_ queue: [DisplayedTrack], tapped: DisplayedTrack,
                   origin: QueueOrigin = .search) async {
        guard let playQueue = QueueFactory.all(queue, origin: origin),
              let index = playQueue.index(of: tapped.id) else { return }
        state.queue = playQueue
        state.index = index
        state.phase = .playing
        state.position = 0
        state.duration = tapped.duration
        state.startIntent = .userTap
        state.generation &+= 1
        publish()
    }

    /// 当前曲播到 `position`（可同时更新 `duration`）——用于曲终/播放质量场景。
    func tick(_ position: TimeInterval, duration: TimeInterval? = nil) {
        state.position = position
        if let duration, duration > 0 { state.duration = duration }
        publish()
    }

    /// 直接改阶段（失败/暂停/恢复/尾部停住等）。
    func update(phase: PlaybackPhase, position: TimeInterval? = nil,
                duration: TimeInterval? = nil) {
        state.phase = phase
        if let position { state.position = position }
        if let duration, duration > 0 { state.duration = duration }
        publish()
    }

    private func applyHeartbeatAdvance(_ track: DisplayedTrack) {
        let merged: PlayQueue
        if let existing = state.queue {
            merged = QueueFactory.appended(existing, with: [track])
        } else if let created = QueueFactory.all([track], origin: .heartbeat) {
            merged = created
        } else {
            return
        }
        guard let target = merged.index(of: track.id) else { return }
        state.queue = merged
        state.index = target
        state.phase = .playing
        state.position = 0
        state.duration = track.duration
        state.startIntent = .heartbeat
        state.generation &+= 1
        state.consecutiveNoSource = 0
    }

    private func applyCommandNext() {
        guard let queue = state.queue, state.index >= 0, state.index < queue.count else { return }
        let target = state.index + 1
        guard target < queue.count else {
            // 心动末尾不回绕：paused + position=duration，index 不变。
            state.phase = .paused
            state.position = state.duration
            return
        }
        state.index = target
        state.phase = .playing
        state.position = 0
        state.duration = queue.items[target].duration
        state.startIntent = .userTap
        state.generation &+= 1
    }
}

// MARK: - 测试装配

/// 一个心动引擎 + 全部假端口（内存文件、可控时钟；不联网、不触真实 Documents）。
final class HeartbeatTestRig: @unchecked Sendable {
    let files: HeartbeatMemoryFiles
    let diagnostics: HeartbeatDiagnostics
    let clock: HeartbeatClock
    let store: HeartbeatSignalStore
    let signals: FakeHeartbeatSignals
    let hot: FakeHeartbeatHot
    let search: FakeHeartbeatSearch
    let streams: FakeHeartbeatStreams
    let settings: FakeHeartbeatSettings
    let playback: FakeHeartbeatPlayback
    let engine: HeartbeatEngine

    init(queue: [DisplayedTrack], index: Int = 0, mode: PlaybackMode = .heartbeat,
         signals: HeartbeatSignals = HeartbeatSignals(now: HeartbeatFixtures.baseNow),
         hotChart: [DisplayedTrack] = [], hotFailure: AppFailure? = nil,
         searchResponses: [String: [DisplayedTrack]] = [:], searchDefault: [DisplayedTrack] = [],
         streamFailAll: Bool = false, streamFailTracks: [DisplayedTrack] = [],
         oldShare: Double = SettingsPolicies.heartbeatOldShareDefault,
         timing: HeartbeatTiming = HeartbeatTestTiming.fast,
         preDislikes: [(DisplayedTrack, String?)] = [],
         now: Date = HeartbeatFixtures.baseNow) async {
        let files = HeartbeatMemoryFiles()
        let diagnostics = HeartbeatDiagnostics()
        let clock = HeartbeatClock(now)
        let store = HeartbeatSignalStore(files: files, diagnostics: diagnostics)
        for (track, artist) in preDislikes {
            await store.dislike(track: track.id, artist: artist)
        }
        let signalsReader = FakeHeartbeatSignals(signals)
        let hotReader = FakeHeartbeatHot(hotChart, failure: hotFailure)
        let searchReader = FakeHeartbeatSearch(responses: searchResponses, defaultSongs: searchDefault)
        let streams = FakeHeartbeatStreams()
        if streamFailAll { await streams.setFailAll(true) }
        if !streamFailTracks.isEmpty { await streams.fail(streamFailTracks) }
        let settingsReader = FakeHeartbeatSettings(share: oldShare)
        let playback = FakeHeartbeatPlayback(queue: queue, index: index, mode: mode)
        let engine = HeartbeatEngine(signals: signalsReader, hot: hotReader, search: searchReader,
                                     streams: streams, settings: settingsReader, store: store,
                                     playback: playback, diagnostics: diagnostics,
                                     clock: { clock.now() }, timing: timing)
        self.files = files
        self.diagnostics = diagnostics
        self.clock = clock
        self.store = store
        self.signals = signalsReader
        self.hot = hotReader
        self.search = searchReader
        self.streams = streams
        self.settings = settingsReader
        self.playback = playback
        self.engine = engine
    }

    /// 启动：接线 provider → start（与 App 组合根同顺序）。
    func start() async {
        await playback.setProvider(engine)
        await engine.start()
    }

    func waitUntil(timeoutMs: Int = 4_000,
                   _ condition: @escaping @Sendable () async -> Bool) async -> Bool {
        let deadline = ContinuousClock().now.advanced(by: .milliseconds(timeoutMs))
        while ContinuousClock().now < deadline {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return await condition()
    }

    @discardableResult
    func waitForUpcoming(_ count: Int = 1, timeoutMs: Int = 4_000) async -> Bool {
        await waitUntil(timeoutMs: timeoutMs) { await self.engine.upcoming.count >= count }
    }

    @discardableResult
    func waitForPlanningIdle(timeoutMs: Int = 4_000) async -> Bool {
        await waitUntil(timeoutMs: timeoutMs) {
            let snapshot = await self.engine.snapshot()
            return !snapshot.isPlanning
        }
    }

    /// 消费下一首推荐（模拟 PlaybackEngine：provider → `.heartbeatAdvance` → 起播）。
    func consumeNext(reason: HeartbeatNextReason = .userNext)
        async -> (track: DisplayedTrack, pick: HeartbeatPick?)? {
        guard let track = await engine.nextTrackForPlayback(reason: reason) else { return nil }
        await playback.send(.heartbeatAdvance(track))
        _ = await waitUntil { await self.engine.currentTrack?.id == track.id }
        let pick = await engine.currentPick
        return (track, pick)
    }

    /// 模拟 PlaybackEngine 的「用户按下一首」：先问 provider；nil → 原列表推进（不绕过引擎）。
    func pressNext() async {
        await playback.send(.command(.next))
        let state = await playback.snapshot()
        _ = await waitUntil { await self.engine.currentTrack?.id == state.currentItem?.id }
    }

    func snapshot() async -> HeartbeatSnapshot { await engine.snapshot() }
}
