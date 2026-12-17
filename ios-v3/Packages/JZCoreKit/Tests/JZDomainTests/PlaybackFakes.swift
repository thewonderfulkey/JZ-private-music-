import Foundation
import XCTest
import JZCore
@testable import JZDomain

// MARK: - 取流假件

actor FakeTransport: HTTPTransport {
    private var responses: [String: HTTPResponse] = [:]
    private var failure: AppFailure?
    private var delay: Duration?
    private(set) var requestedURLs: [String] = []

    func set(_ url: String, status: Int = 200, headers: [String: String] = [:],
             body: Data) {
        responses[url] = HTTPResponse(status: status, headers: headers, body: body)
    }

    func setFailure(_ failure: AppFailure?) { self.failure = failure }
    func setDelay(_ delay: Duration?) { self.delay = delay }

    func send(_ request: HTTPRequest, before deadline: Deadline) async throws(AppFailure) -> HTTPResponse {
        requestedURLs.append(request.url.absoluteString)
        if let delay {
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

    func set(url: URL?, identity: RecordingRef?, for track: TrackID) {
        urls[track.key] = url
        identities[track.key] = identity
    }

    func cachedURL(for track: TrackID) async -> URL? { urls[track.key] }

    func cachedIdentity(for track: TrackID) async -> RecordingRef? { identities[track.key] }

    func store(_ audio: ResolvedAudio, for target: PlaybackTarget) async {
        stored.append(target.trackID.key)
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

actor FakeLocal: LocalAudioLocating {
    private var files: [String: URL] = [:]
    func set(_ url: URL?, for track: TrackID) { files[track.key] = url }
    func localURL(for track: TrackID) async -> URL? { files[track.key] }
}

struct FakeAdapter: StreamAdapting {
    let backend: BackendID
    let capabilities: StreamCapabilities
    let delay: Duration?
    let make: @Sendable (TrackSeed) -> [StreamCandidate]

    init(backend: BackendID = "fake", platforms: Set<MusicPlatform> = [.qq],
         delay: Duration? = nil,
         make: @escaping @Sendable (TrackSeed) -> [StreamCandidate]) {
        self.backend = backend
        self.capabilities = StreamCapabilities(platforms: platforms, maxQuality: .high)
        self.delay = delay
        self.make = make
    }

    func candidates(for seed: TrackSeed, quality: QualityTier,
                    before deadline: Deadline) async -> [StreamCandidate] {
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
    init(targets: [PlaybackTarget]) { self.targets = targets }
    func rescueTargets(for seed: TrackSeed, before deadline: Deadline) async -> [PlaybackTarget] {
        calls += 1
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
    private(set) var loadedURLs: [URL] = []
    private(set) var loadedPositions: [TimeInterval] = []
    private(set) var playing = false
    private(set) var seeks: [TimeInterval] = []
    private var currentDuration: TimeInterval = 0

    func setDuration(_ duration: TimeInterval) { currentDuration = duration }

    func events() async -> AsyncStream<AudioPlayerEvent> {
        AsyncStream { continuation in
            self.continuation = continuation
        }
    }

    func emit(_ event: AudioPlayerEvent) { continuation?.yield(event) }

    func load(_ url: URL, at position: TimeInterval) async throws(AppFailure) {
        loadedURLs.append(url)
        loadedPositions.append(position)
        playing = false
    }

    func play() async { playing = true }
    func pause() async { playing = false }
    func stop() async { playing = false }
    func seek(to position: TimeInterval) async { seeks.append(position) }
    func duration() async -> TimeInterval { currentDuration }
}

actor FakeNowPlaying: NowPlayingPort {
    private var continuation: AsyncStream<NowPlayingCommand>.Continuation?
    private(set) var updated: [NowPlayingItem] = []
    private(set) var cleared = 0

    func commands() async -> AsyncStream<NowPlayingCommand> {
        AsyncStream { continuation in
            self.continuation = continuation
        }
    }

    func emit(_ command: NowPlayingCommand) { continuation?.yield(command) }

    func update(_ item: NowPlayingItem) async { updated.append(item) }
    func clear() async { cleared += 1 }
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
    private(set) var activations = 0
    func activateForPlayback() async { activations += 1 }
    func deactivate() async {}
    func allowMixing(_ allowed: Bool) async {}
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
