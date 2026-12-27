import Foundation
import JZCore

public enum HTTPMethod: String, Sendable, Equatable {
    case get = "GET"
    case post = "POST"
}

public struct HTTPRequest: Sendable, Equatable {
    public let method: HTTPMethod
    public let url: URL
    public let headers: [String: String]
    public let body: Data?

    public init(method: HTTPMethod, url: URL, headers: [String: String] = [:], body: Data? = nil) {
        self.method = method
        self.url = url
        self.headers = headers
        self.body = body
    }
}

public struct HTTPResponse: Sendable, Equatable {
    public let status: Int
    public let headers: [String: String]
    public let body: Data
    /// 最终落地 URL（重定向跟随后的 `response.url`；非重定向/旧构造为 nil）。
    /// 歌单短链展开靠它拿落地 URL；不新建第二套 URLSession/重定向解析器。
    public let finalURL: URL?

    public init(status: Int, headers: [String: String] = [:], body: Data,
                finalURL: URL? = nil) {
        self.status = status
        self.headers = headers
        self.body = body
        self.finalURL = finalURL
    }

    public var isSuccess: Bool {
        (200..<300).contains(status)
    }
}

public protocol HTTPTransport: Sendable {
    func send(_ request: HTTPRequest, before deadline: Deadline) async throws(AppFailure) -> HTTPResponse
}

public protocol FileStore: Sendable {
    func read(at path: String) async throws(AppFailure) -> Data
    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure)
    func remove(at path: String) async throws(AppFailure)
}

public enum DiagnosticLevel: String, Sendable, Codable, Equatable, CaseIterable {
    case info
    case warning
    case error
}

public protocol DiagnosticsPort: Sendable {
    func record(_ event: String, level: DiagnosticLevel)
}

public protocol AudioPlayerPort: Sendable {
    /// 装载音频；`position` 是一次性的起始位置（续播/换歌都走这一条路径，FR-PLAY-013）
    func load(_ url: URL, at position: TimeInterval) async throws(AppFailure)
    func play() async
    func pause() async
    func stop() async
    /// 寻址并返回音频确认落点（实际 `currentTime`）；UI 只认这个返回值，不拿请求目标冒充已落地。
    func seek(to position: TimeInterval) async -> TimeInterval
    func duration() async -> TimeInterval
    func events() async -> AsyncStream<AudioPlayerEvent>
}

public enum AudioPlayerEvent: Sendable, Equatable {
    case ready(duration: TimeInterval)
    case tick(position: TimeInterval, duration: TimeInterval)
    case ended
    case failed(AppFailure)
    case routeChanged(AudioRoute)
    case routeLost
    case interrupted(Bool)
}

/// 已下载到本地文件的歌（FR-SRC-001 第 1 步：本地优先）。
public protocol LocalAudioLocating: Sendable {
    func localURL(for track: TrackID) async -> URL?
}

/// 网络可达性（离线短路 ≤1s，FR-SRC-008）。
public protocol NetworkStatusPort: Sendable {
    func isOffline() async -> Bool
}

/// 网络可达性变化流（离线失败后网恢复自动续播同一首，FR-SRC-008 / T46）。
/// 每个订阅先拿到当前状态，再收到后续变化；Bool = 是否离线。
public protocol NetworkReachabilityObserving: Sendable {
    func offlineChanges() -> AsyncStream<Bool>
}

/// 播放缓存：整首落盘、只存验真字节、复用前复核身份（FR-PLAY-011）。
public protocol MediaCachePort: Sendable {
    func cachedURL(for track: TrackID) async -> URL?
    func cachedIdentity(for track: TrackID) async -> RecordingRef?
    func store(_ audio: ResolvedAudio, for target: PlaybackTarget) async
    func evictIfNeeded() async
    func clear() async
}

/// 锁屏/控制中心（FR-SYS-001 / FR-PLAY-009）。
public protocol NowPlayingPort: Sendable {
    func update(_ item: NowPlayingItem) async
    func clear() async
    func commands() async -> AsyncStream<NowPlayingCommand>
}

public struct NowPlayingItem: Equatable, Sendable {
    public let title: String
    public let artist: String
    public let album: String
    public let duration: TimeInterval
    public let position: TimeInterval
    public let isPlaying: Bool
    public let artworkURL: URL?

    public init(title: String, artist: String, album: String, duration: TimeInterval,
                position: TimeInterval, isPlaying: Bool, artworkURL: URL?) {
        self.title = title
        self.artist = artist
        self.album = album
        self.duration = duration
        self.position = position
        self.isPlaying = isPlaying
        self.artworkURL = artworkURL
    }
}

public enum NowPlayingCommand: Sendable, Equatable {
    case play
    case pause
    case toggle
    case next
    case previous
    case seek(TimeInterval)
}

/// 音频会话仲裁（FR-PLAY-014）：真正起播才独占，识曲/其它场景可混音。
public protocol AudioSessionPort: Sendable {
    func activateForPlayback() async
    func deactivate() async
    func allowMixing(_ allowed: Bool) async
    /// 车机/蓝牙路由观察（r2）：混音激活一个不打断其他 App 的会话，仅用于接收 routeChange；
    /// 不占用 owner；默认空实现（测试假件可忽略）。
    func activateForRouteObservation() async
}

public extension AudioSessionPort {
    func activateForRouteObservation() async {}
}

/// 识曲采集会话（JZAudio `AudioSessionLive` 与 `AudioSessionArbiter` 都实现；M7-S3 三 owner 收口）。
/// 采集方只依赖这个协议，不直接持 `AudioSessionLive`，保证会话切换只经 owner 仲裁。
public protocol RecognitionCaptureSessionPort: Sendable {
    func beginRecognitionCapture() async throws(AppFailure)
    func endRecognitionCapture() async
}
