import Foundation
import XCTest
import JZCore
@testable import JZDomain

// MARK: - 取流假件

actor FakeTransport: HTTPTransport {
    private var responses: [String: HTTPResponse] = [:]
    private var failure: AppFailure?
    private var delay: Duration?
    private var delaysByURL: [String: Duration] = [:]
    private(set) var requestedURLs: [String] = []

    func set(_ url: String, status: Int = 200, headers: [String: String] = [:],
             body: Data) {
        responses[url] = HTTPResponse(status: status, headers: headers, body: body)
    }

    func setFailure(_ failure: AppFailure?) { self.failure = failure }
    func setDelay(_ delay: Duration?) { self.delay = delay }
    func setDelay(_ delay: Duration?, for url: String) { delaysByURL[url] = delay }

    func send(_ request: HTTPRequest, before deadline: Deadline) async throws(AppFailure) -> HTTPResponse {
        requestedURLs.append(request.url.absoluteString)
        if let delay = delaysByURL[request.url.absoluteString] ?? delay {
            do {
                try await ContinuousClock().sleep(for: delay)
            } catch {
                throw AppFailure.cancelled
            }
        }
        if let failure { throw failure }
        guard let response = responses[request.url.absoluteString] else {
            throw AppFailure.noSource
        }
        return response
    }
}

actor FakeCache: MediaCachePort {
    private var urls: [String: URL] = [:]
    private var identities: [String: RecordingRef] = [:]
    private(set) var stored: [String] = []
    /// T47：实际落缓存的 ResolvedAudio（检查来源身份，不允许用目标 seed 自证）。
    private(set) var storedAudio: [ResolvedAudio] = []

    func set(url: URL?, identity: RecordingRef?, for track: TrackID) {
        urls[track.key] = url
        identities[track.key] = identity
    }

    func cachedURL(for track: TrackID) async -> URL? { urls[track.key] }

    func cachedIdentity(for track: TrackID) async -> RecordingRef? { identities[track.key] }

    func store(_ audio: ResolvedAudio, for target: PlaybackTarget) async {
        stored.append(target.trackID.key)
        storedAudio.append(audio)
    }

    func evictIfNeeded() async {}
    func clear() async { urls.removeAll(); identities.removeAll() }
}

actor FakeNetwork: NetworkStatusPort {
    private var offline: Bool
    init(offline: Bool = false) { self.offline = offline }
    func setOffline(_ value: Bool) { offline = value }
    func isOffline() async -> Bool { offline }
}

/// T46 / FR-SRC-008：可注入离线状态变化的观察者假件（订阅时先收到当前状态）。
final class FakeNetworkObserver: NetworkReachabilityObserving, @unchecked Sendable {
    private let lock = NSLock()
    private var offline: Bool
    private var continuations: [UUID: AsyncStream<Bool>.Continuation] = [:]

    init(offline: Bool = false) { self.offline = offline }

    func offlineChanges() -> AsyncStream<Bool> {
        AsyncStream { continuation in
            let id = UUID()
            lock.lock()
            let current = offline
            continuations[id] = continuation
            lock.unlock()
            continuation.yield(current)
            continuation.onTermination = { [weak self] _ in
                guard let self else { return }
                self.lock.lock()
                self.continuations[id] = nil
                self.lock.unlock()
            }
        }
    }

    func emit(offline value: Bool) {
        lock.lock()
        offline = value
        let targets = Array(continuations.values)
        lock.unlock()
        for continuation in targets { continuation.yield(value) }
    }
}

actor FakeLocal: LocalAudioLocating {
    private var files: [String: URL] = [:]
    func set(_ url: URL?, for track: TrackID) { files[track.key] = url }
    func localURL(for track: TrackID) async -> URL? { files[track.key] }
}

/// 记录适配器收到的种子与预算（T74：验证元数据种子 / 下载时间档案 / 播放不扫描）。
actor FakeLegProbe {
    private(set) var seeds: [TrackSeed] = []
    private(set) var attemptBudgets: [Duration] = []
    private(set) var deadlines: [Duration] = []

    func record(seed: TrackSeed, attemptBudget: Duration, deadline: Deadline) {
        seeds.append(seed)
        attemptBudgets.append(attemptBudget)
        deadlines.append(deadline.remaining)
    }
}

struct FakeAdapter: StreamAdapting {
    let backend: BackendID
    let capabilities: StreamCapabilities
    let delay: Duration?
    let probe: FakeLegProbe?
    let make: @Sendable (TrackSeed) -> [StreamCandidate]

    init(backend: BackendID = "fake", platforms: Set<MusicPlatform> = [.qq],
         maxQuality: QualityTier = .high,
         searchesByMetadata: Bool = false,
         delay: Duration? = nil,
         probe: FakeLegProbe? = nil,
         make: @escaping @Sendable (TrackSeed) -> [StreamCandidate]) {
        self.backend = backend
        self.capabilities = StreamCapabilities(platforms: platforms,
                                               maxQuality: maxQuality,
                                               searchesByMetadata: searchesByMetadata)
        self.delay = delay
        self.probe = probe
        self.make = make
    }

    func candidates(for seed: TrackSeed, quality: QualityTier,
                    before deadline: Deadline,
                    attemptBudget: Duration) async -> [StreamCandidate] {
        await probe?.record(seed: seed, attemptBudget: attemptBudget, deadline: deadline)
        if let delay {
            do {
                try await ContinuousClock().sleep(for: delay)
            } catch {
                return []
            }
        }
        return make(seed)
    }
}

actor FakeRescue: CrossPlatformRescuing {
    private var targets: [PlaybackTarget]
    private(set) var calls = 0
    private(set) var remainingBudgets: [Duration] = []
    init(targets: [PlaybackTarget]) { self.targets = targets }
    func rescueTargets(for seed: TrackSeed, before deadline: Deadline) async -> [PlaybackTarget] {
        calls += 1
        remainingBudgets.append(deadline.remaining)
        return targets
    }
}

final class FakeDiagnostics: DiagnosticsPort, @unchecked Sendable {
    private let lock = NSLock()
    private var events: [String] = []

    var recorded: [String] {
        lock.lock(); defer { lock.unlock() }
        return events
    }

    func record(_ event: String, level: DiagnosticLevel) {
        lock.lock(); defer { lock.unlock() }
        events.append(event)
    }
}

// MARK: - 播放假件

actor FakeAudio: AudioPlayerPort {
    private var continuation: AsyncStream<AudioPlayerEvent>.Continuation?
    private let log: FakeCallLog?
    private(set) var loadedURLs: [URL] = []
    private(set) var loadedPositions: [TimeInterval] = []
    private(set) var playing = false
    private(set) var seeks: [TimeInterval] = []
    private var currentDuration: TimeInterval = 0
    private var holdsSeek = false
    private var suspendedSeeks: [CheckedContinuation<Void, Never>] = []
    /// T46：接下来 N 次 `load` 抛出 `.decodeFailed`，用来验证播放装载失败后的同曲换源。
    private var loadFailuresRemaining = 0

    func setLoadFailures(_ count: Int) { loadFailuresRemaining = count }
    /// 可选：模拟音频实际落点与请求目标不同（验证 UI 只认音频确认值）。
    private var seekLanding: TimeInterval?

    /// 下一次 `seek` 是否挂起，模拟 AVPlayer 异步 seek（确定性注入在途窗口）。
    func setSeekHold(_ hold: Bool) { holdsSeek = hold }

    /// 设置后续 seek 的音频确认落点；nil = 确认落在请求目标。
    func setSeekLanding(_ position: TimeInterval?) { seekLanding = position }

    /// 已挂起、等待放行的 seek 数。
    var heldSeekCount: Int { suspendedSeeks.count }

    /// 放行所有挂起的 seek（先 `setSeekHold(false)` 可避免后续 seek 再挂起）。
    func releaseHeldSeeks() {
        let waiters = suspendedSeeks
        suspendedSeeks.removeAll()
        for waiter in waiters { waiter.resume() }
    }

    init(log: FakeCallLog? = nil) { self.log = log }

    func setDuration(_ duration: TimeInterval) { currentDuration = duration }

    func events() async -> AsyncStream<AudioPlayerEvent> {
        AsyncStream { continuation in
            self.continuation = continuation
        }
    }

    func emit(_ event: AudioPlayerEvent) {
        // 真实播放器播完即停声；假件同步这一语义（否则「曲终后解析途中被暂停」会读到陈旧 playing=true）。
        if case .ended = event { playing = false }
        continuation?.yield(event)
    }

    func load(_ url: URL, at position: TimeInterval) async throws(AppFailure) {
        loadedURLs.append(url)
        loadedPositions.append(position)
        playing = false
        await log?.append("audio.load")
        if loadFailuresRemaining > 0 {
            loadFailuresRemaining -= 1
            throw AppFailure.decodeFailed
        }
    }

    func play() async {
        playing = true
        await log?.append("audio.play")
    }

    func pause() async {
        playing = false
        await log?.append("audio.pause")
    }

    func stop() async {
        playing = false
        await log?.append("audio.stop")
    }

    func seek(to position: TimeInterval) async -> TimeInterval {
        seeks.append(position)
        await log?.append("audio.seek")
        if holdsSeek {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                suspendedSeeks.append(continuation)
            }
        }
        return seekLanding ?? position
    }

    func duration() async -> TimeInterval { currentDuration }
}

actor FakeNowPlaying: NowPlayingPort {
    /// 写入/清除顺序记录（S3：切换时先清旧锁屏再交给新 owner，旧 owner 迟到写入不覆盖）。
    enum Op: Equatable, Sendable {
        case update(NowPlayingItem)
        case clear
    }

    private var continuation: AsyncStream<NowPlayingCommand>.Continuation?
    private let log: FakeCallLog?
    private(set) var updated: [NowPlayingItem] = []
    private(set) var cleared = 0
    private(set) var ops: [Op] = []
    /// `commands()` 被订阅次数（S3：路由只订阅底层一次）。
    private(set) var commandSubscriptions = 0

    init(log: FakeCallLog? = nil) { self.log = log }

    func commands() async -> AsyncStream<NowPlayingCommand> {
        commandSubscriptions += 1
        return AsyncStream { continuation in
            self.continuation = continuation
        }
    }

    func emit(_ command: NowPlayingCommand) { continuation?.yield(command) }

    func update(_ item: NowPlayingItem) async {
        updated.append(item)
        ops.append(.update(item))
        await log?.append("nowPlaying.update:\(item.title)")
    }

    func clear() async {
        cleared += 1
        ops.append(.clear)
        await log?.append("nowPlaying.clear")
    }
}

/// 取流种子假件（S2）：按 `display.id.key` 预设结果；未预设走 `defaultSeed`。
/// 记录被请求的 key，验证「解析失败不进 stream」「展示身份不被改写」。
actor FakeSeedProvider: TrackSeedProviding {
    private var results: [String: Result<TrackSeed, AppFailure>] = [:]
    private(set) var requestedKeys: [String] = []
    private let defaultSeed: @Sendable (DisplayedTrack) -> TrackSeed

    init(defaultSeed: @escaping @Sendable (DisplayedTrack) -> TrackSeed = { TrackSeed(display: $0) }) {
        self.defaultSeed = defaultSeed
    }

    func set(_ result: Result<TrackSeed, AppFailure>, for key: String) {
        results[key] = result
    }

    func seed(for display: DisplayedTrack, before deadline: Deadline) async
        -> Result<TrackSeed, AppFailure> {
        requestedKeys.append(display.id.key)
        if let result = results[display.id.key] { return result }
        return .success(defaultSeed(display))
    }
}

actor FakeSession: AudioSessionPort {
    enum Call: Equatable, Sendable {
        case activate
        case deactivate
        case allowMixing(Bool)
        case routeObservation
    }

    private let log: FakeCallLog?
    private(set) var activations = 0
    private(set) var deactivations = 0
    private(set) var routeObservations = 0
    private(set) var calls: [Call] = []

    init(log: FakeCallLog? = nil) { self.log = log }

    func activateForPlayback() async {
        activations += 1
        calls.append(.activate)
        await log?.append("session.activate")
    }

    func deactivate() async {
        deactivations += 1
        calls.append(.deactivate)
        await log?.append("session.deactivate")
    }

    func allowMixing(_ allowed: Bool) async {
        calls.append(.allowMixing(allowed))
        await log?.append("session.allowMixing:\(allowed)")
    }

    func activateForRouteObservation() async {
        routeObservations += 1
        calls.append(.routeObservation)
        await log?.append("session.routeObservation")
    }
}

// MARK: - S3 音频 owner 仲裁 / Now Playing 路由假件

/// 跨假件调用顺序日志：验证「置新 owner → 清旧锁屏 → 旧 yielder → 新 owner 激活」的先后关系。
actor FakeCallLog {
    private(set) var entries: [String] = []

    func append(_ entry: String) { entries.append(entry) }

    func count(_ entry: String) -> Int { entries.filter { $0 == entry }.count }

    func count(prefix: String) -> Int { entries.filter { $0.hasPrefix(prefix) }.count }
}

/// 识曲采集会话假件：记录 begin/end 调用；可注入 begin 失败。
actor FakeCaptureSession: RecognitionCaptureSessionPort {
    enum Call: Equatable, Sendable {
        case begin
        case end
    }

    private let log: FakeCallLog?
    private var beginFailure: AppFailure?
    private(set) var beginCalls = 0
    private(set) var endCalls = 0
    private(set) var calls: [Call] = []

    init(failure: AppFailure? = nil, log: FakeCallLog? = nil) {
        self.beginFailure = failure
        self.log = log
    }

    func setBeginFailure(_ failure: AppFailure?) { beginFailure = failure }

    func beginRecognitionCapture() async throws(AppFailure) {
        beginCalls += 1
        calls.append(.begin)
        await log?.append("capture.begin")
        if let beginFailure { throw beginFailure }
    }

    func endRecognitionCapture() async {
        endCalls += 1
        calls.append(.end)
        await log?.append("capture.end")
    }
}

/// 可门控取流假件（S3 仲裁集成测试）：把播放引擎卡在 resolving 态，便于在解析途中注入 owner 切换。
actor GatedStreams: StreamServing {
    private var continuation: CheckedContinuation<StreamResolution, Never>?
    private(set) var calls = 0
    private(set) var targets: [PlaybackTarget] = []

    var isWaiting: Bool { continuation != nil }

    func resolve(_ target: PlaybackTarget, intent: UserIntentKind,
                 before deadline: Deadline) async -> StreamResolution {
        calls += 1
        targets.append(target)
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }

    func release(_ result: StreamResolution) {
        continuation?.resume(returning: result)
        continuation = nil
    }
}

/// 收集 scoped 命令流（S3 Now Playing 路由测试）：记录当前 owner 收到的远程命令。
actor CommandBox {
    private(set) var received: [NowPlayingCommand] = []

    func append(_ command: NowPlayingCommand) { received.append(command) }
}

actor FakeSnapshots: PlaybackSnapshotStoring {
    private var snapshot: PlaybackSnapshot?
    private(set) var saves = 0
    private(set) var clears = 0

    init(initial: PlaybackSnapshot? = nil) { snapshot = initial }

    func load() async -> PlaybackSnapshot? { snapshot }

    func save(_ snapshot: PlaybackSnapshot) async {
        self.snapshot = snapshot
        saves += 1
    }

    func clear() async {
        snapshot = nil
        clears += 1
    }
}

actor FakeSettings: PlaybackSettingsReading {
    private var mode: PlaybackMode
    private(set) var savedModes: [PlaybackMode] = []
    init(mode: PlaybackMode = .repeatAll) { self.mode = mode }
    func playbackMode() async -> PlaybackMode { mode }
    func savePlaybackMode(_ mode: PlaybackMode) async {
        self.mode = mode
        savedModes.append(mode)
    }
}

/// 心动接续假件（S2）：记录 `PlaybackEngine` 询问下一首的原因与可切换的返回曲；
/// `enqueue` 按调用顺序逐条返回（快速连点/曲终与点下一首重叠时各拿一首不同曲）。
actor FakeHeartbeatNext: HeartbeatNextProviding {
    private var result: DisplayedTrack?
    private var queued: [DisplayedTrack?] = []
    private(set) var reasons: [HeartbeatNextReason] = []

    init(result: DisplayedTrack? = nil) { self.result = result }

    func setResult(_ track: DisplayedTrack?) { result = track }

    func enqueue(_ track: DisplayedTrack?) { queued.append(track) }

    func nextTrackForPlayback(reason: HeartbeatNextReason) async -> DisplayedTrack? {
        reasons.append(reason)
        if !queued.isEmpty { return queued.removeFirst() }
        return result
    }
}

/// 可门控的心动接续假件（S2 重入/顺序测试）：询问会挂起，直到 `release()` 才返回结果。
actor GatedHeartbeatNext: HeartbeatNextProviding {
    private let result: DisplayedTrack?
    private var continuation: CheckedContinuation<DisplayedTrack?, Never>?
    private(set) var reasons: [HeartbeatNextReason] = []

    init(result: DisplayedTrack?) { self.result = result }

    var isWaiting: Bool { continuation != nil }

    func nextTrackForPlayback(reason: HeartbeatNextReason) async -> DisplayedTrack? {
        reasons.append(reason)
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
        }
    }

    func release() {
        continuation?.resume(returning: result)
        continuation = nil
    }
}

// MARK: - 公共构造

enum Fixture {
    static func track(_ raw: String, platform: MusicPlatform = .qq,
                      duration: TimeInterval = 200) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: platform.rawValue, raw: raw),
                       title: "歌\(raw)", artists: ["歌手"], album: "专辑",
                       duration: duration, coverURL: nil, platform: platform)
    }

    static func target(_ raw: String = "1", platform: MusicPlatform = .qq,
                       duration: TimeInterval = 200) -> PlaybackTarget {
        PlaybackTarget(display: track(raw, platform: platform, duration: duration))
    }

    static func queue(_ count: Int, origin: QueueOrigin = .search) -> PlayQueue {
        QueueFactory.all((0..<count).map { track("\($0)") }, origin: origin)!
    }

    /// 32 字节的合法 MP3 头（0xFF 0xFB ...），用来让嗅探认成 mp3
    static var mp3Head: Data {
        Data([0xFF, 0xFB, 0x90, 0x00] + Array(repeating: UInt8(0), count: 28))
    }
}
