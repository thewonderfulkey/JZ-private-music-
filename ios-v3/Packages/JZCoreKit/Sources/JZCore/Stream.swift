import Foundation

/// 取流后端标识（QQ 官方 / 洛雪 / 网易 player / 酷我官方 …）。
/// 用字符串而不是 enum：新增后端只加适配器文件与注册一行，不改业务层（FR-SRC-003）。
public struct BackendID: RawRepresentable, Hashable, Codable, Sendable,
                          ExpressibleByStringLiteral, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.rawValue = value }

    public var description: String { rawValue }
}

/// 端上嗅探出的容器（不看接口自报，FR-SRC-004）。
public enum AudioContainer: String, Codable, Sendable, CaseIterable, Equatable {
    case mp3
    case m4a
    case flac
    case wav
    case ape
    case ogg
    case aac
    case unknown

    public var isLossless: Bool {
        switch self {
        case .flac, .wav, .ape: return true
        default: return false
        }
    }

    public var fileExtension: String {
        switch self {
        case .mp3: return "mp3"
        case .m4a: return "m4a"
        case .flac: return "flac"
        case .wav: return "wav"
        case .ape: return "ape"
        case .ogg: return "ogg"
        case .aac: return "aac"
        case .unknown: return "bin"
        }
    }
}

/// 这条音频从哪来（决定离线可播性、能否落缓存）。
public enum AudioOrigin: String, Codable, Sendable, Equatable {
    case localFile
    case playbackCache
    case network

    public var isLocal: Bool {
        self == .localFile || self == .playbackCache
    }
}

/// 音质档位：三档，在线播放与下载口径见需求 §9 D-03（FR-SRC-011）。
public enum QualityTier: String, Codable, Sendable, CaseIterable, Equatable {
    case standard
    case high
    case lossless

    public var displayName: String {
        switch self {
        case .standard: return "标准"
        case .high: return "高品"
        case .lossless: return "无损"
        }
    }
}

/// 端上实测得到的音频事实（FR-SRC-004 / FR-PLAY-015）。
public struct AudioFacts: Equatable, Sendable {
    public enum Method: String, Codable, Sendable, Equatable {
        /// Range: bytes=0-4095 + 206/200，既拿头又拿总长
        case rangeSniff
        /// HEAD 200，只拿总长
        case headOnly
        /// 本地文件直接读
        case localFile
        /// 只有接口自报，不可采信（仅作为线索）
        case declared
    }

    public let container: AudioContainer
    public let totalBytes: Int64
    public let measuredKbps: Int64
    /// 实测时长；nil = 还没测出来（播放器起播后以播放器为准补齐）
    public let measuredDuration: TimeInterval?
    public let method: Method

    public init(container: AudioContainer, totalBytes: Int64, measuredKbps: Int64,
                measuredDuration: TimeInterval?, method: Method) {
        self.container = container
        self.totalBytes = totalBytes
        self.measuredKbps = measuredKbps
        self.measuredDuration = measuredDuration
        self.method = method
    }
}

/// 一条待验的取流结果（适配器产出，还没过闸）。
public struct StreamCandidate: Equatable, Sendable {
    public let url: URL
    public let backend: BackendID
    public let declaredQuality: QualityTier?
    public let declaredContainer: AudioContainer?
    public let declaredDuration: TimeInterval?
    public let referer: String?
    public let headers: [String: String]

    public init(url: URL, backend: BackendID, declaredQuality: QualityTier? = nil,
                declaredContainer: AudioContainer? = nil, declaredDuration: TimeInterval? = nil,
                referer: String? = nil, headers: [String: String] = [:]) {
        self.url = url
        self.backend = backend
        self.declaredQuality = declaredQuality
        self.declaredContainer = declaredContainer
        self.declaredDuration = declaredDuration
        self.referer = referer
        self.headers = headers
    }
}

/// 适配器自报能力（新增后端不改业务层，只注册）。
public struct StreamCapabilities: Equatable, Sendable {
    public let platforms: Set<MusicPlatform>
    public let maxQuality: QualityTier
    /// 这条腿能否只凭「歌名 + 歌手」元数据找歌（不依赖平台 id）：如酷我妖狐（按关键词搜并过身份闸）。
    /// 下载选档时，搜索没命中的平台若存在这种腿，引擎会按同一录音身份补一个元数据种子去试（查全音源）；
    /// 在线播放不走这条（D-03）。
    public let searchesByMetadata: Bool

    public init(platforms: Set<MusicPlatform>, maxQuality: QualityTier,
                searchesByMetadata: Bool = false) {
        self.platforms = platforms
        self.maxQuality = maxQuality
        self.searchesByMetadata = searchesByMetadata
    }
}

/// 取流种子：展示身份之外，适配器还需要平台 id 与时长。
public struct TrackSeed: Equatable, Hashable, Sendable {
    public let platform: MusicPlatform
    public let platformID: String
    public let title: String
    public let artists: [String]
    public let album: String
    public let duration: TimeInterval
    public let coverURL: String?

    public init(platform: MusicPlatform, platformID: String, title: String,
                artists: [String], album: String, duration: TimeInterval,
                coverURL: String?) {
        self.platform = platform
        self.platformID = platformID
        self.title = title
        self.artists = artists
        self.album = album
        self.duration = duration
        self.coverURL = coverURL
    }

    public init(display: DisplayedTrack) {
        self.init(platform: display.platform, platformID: display.id.raw,
                  title: display.title, artists: display.artists, album: display.album,
                  duration: display.duration, coverURL: display.coverURL)
    }

    public var recordingRef: RecordingRef {
        RecordingRef(title: title, artists: artists, album: album, duration: duration)
    }

    public var trackID: TrackID {
        TrackID(platform: platform.rawValue, raw: platformID)
    }

    /// 同一录音身份的元数据种子（platformID 留空）：下载选档对「可按歌名+歌手元数据找歌」的平台补查用（T74）。
    /// 唯一构造点留在本文件（G23：其它位置不得自行 `TrackSeed(...)`）。
    public func metadataSeed(on platform: MusicPlatform) -> TrackSeed {
        TrackSeed(platform: platform, platformID: "", title: title, artists: artists,
                  album: album, duration: duration, coverURL: coverURL)
    }
}

/// 取流种子来源端口（FR-HOME-009 / NFR-ARCH-004）：普通四平台记录 = 展示身份即种子；
/// 外部榜单行（B 站榜）展示身份来自榜单行，解析只用于取流种子（seed），展示字段永不从解析结果回写。
/// `deadline` 是本次起播的总截止时刻（FR-SRC-002：点歌→第一声 ≤8 秒，禁止两级 8 秒超时串联）：
/// 外部解析必须从总预算里切出子预算（`TimeBudget.externalSeedResolve`），不得吃掉流媒体验真/取流的时间。
public protocol TrackSeedProviding: Sendable {
    func seed(for display: DisplayedTrack, before deadline: Deadline) async -> Result<TrackSeed, AppFailure>
}

/// 默认实现：展示身份与取流身份相同（四平台普通记录 / 本地文件）。
public struct IdentityTrackSeedProvider: TrackSeedProviding {
    public init() {}

    public func seed(for display: DisplayedTrack, before deadline: Deadline) async -> Result<TrackSeed, AppFailure> {
        .success(TrackSeed(display: display))
    }
}

/// 取流目标：展示身份 + 取流种子。
public struct PlaybackTarget: Equatable, Sendable {
    public let display: DisplayedTrack
    public let seed: TrackSeed

    public init(display: DisplayedTrack, seed: TrackSeed? = nil) {
        self.display = display
        self.seed = seed ?? TrackSeed(display: display)
    }

    public var trackID: TrackID { display.id }
}

/// 已过闸、可以进播放器的音频。不向 UI 暴露任何直链字段（FR-SRC-010）。
public struct ResolvedAudio: Equatable, Sendable {
    public let url: URL
    public let backend: BackendID
    public let facts: AudioFacts
    public let identity: IdentityVerdict
    public let origin: AudioOrigin
    /// 取这条音频要带的请求头（CDN 防盗链的 Referer/UA）。只在下载时用，不对外展示。
    public let headers: [String: String]
    /// 实际拿到这条音频的录音身份（跨平台补源时是候选取自的平台的元数据，不是目标曲自己的身份）。
    /// T47：缓存 sidecar 必须写它，不允许再用目标 `TrackSeed` 的身份“自证”；本地/缓存命中时为 nil。
    public let sourceRecording: RecordingRef?
    /// 实际拿到这条音频的候选曲目（补源时是另一个平台的 TrackID）；用于诊断/回读来源。
    public let sourceTrack: TrackID?

    public init(url: URL, backend: BackendID, facts: AudioFacts,
                identity: IdentityVerdict, origin: AudioOrigin,
                headers: [String: String] = [:],
                sourceRecording: RecordingRef? = nil,
                sourceTrack: TrackID? = nil) {
        self.url = url
        self.backend = backend
        self.facts = facts
        self.identity = identity
        self.origin = origin
        self.headers = headers
        self.sourceRecording = sourceRecording
        self.sourceTrack = sourceTrack
    }

    /// 标记这条音频的真实来源（不改变音频字节/后端）；取流引擎在返回前统一调用。
    public func withSource(recording: RecordingRef, track: TrackID) -> ResolvedAudio {
        ResolvedAudio(url: url, backend: backend, facts: facts, identity: identity,
                      origin: origin, headers: headers,
                      sourceRecording: recording, sourceTrack: track)
    }
}

/// 取流结果（范式化，避免 `Result` 里带 AppFailure 的泛型噪音）。
public enum StreamResolution: Equatable, Sendable {
    case resolved(ResolvedAudio)
    case failed(AppFailure)

    public var audio: ResolvedAudio? {
        if case .resolved(let audio) = self { return audio }
        return nil
    }

    public var failure: AppFailure? {
        if case .failed(let failure) = self { return failure }
        return nil
    }
}

/// 一个取流后端（每个平台每家 1~N 个）。新增后端 = 新增一个实现 + 注册一行（FR-SRC-003）。
/// `attemptBudget` 由引擎按 `StreamTimingProfile`（播放/下载）传入，适配器只把它交给共享请求工具，
/// 不自带超时数字（2026-12-29 下载选档查全所有源：慢腿 3.49s 需要比播放 1.5s 更宽的尝试预算）。
public protocol StreamAdapting: Sendable {
    var backend: BackendID { get }
    var capabilities: StreamCapabilities { get }
    func candidates(for seed: TrackSeed, quality: QualityTier,
                    before deadline: Deadline,
                    attemptBudget: Duration) async -> [StreamCandidate]
}

/// 取流唯一入口（顺序与规则写死在 StreamPolicy，不散落）。
public protocol StreamServing: Sendable {
    func resolve(_ target: PlaybackTarget, intent: UserIntentKind,
                 before deadline: Deadline) async -> StreamResolution
    /// T118：只解析本地文件 / 播放缓存（不触网）。分享在「仅 Wi-Fi 下载」+ 蜂窝时
    /// 仍允许已下载/已缓存（正在播放）的歌曲直接分享；返回 nil 表示需联网取流。
    /// 默认实现视为未命中（保持旧行为：进入联网流程）。
    func resolveLocalOrCached(_ target: PlaybackTarget) async -> StreamResolution?
}

public extension StreamServing {
    func resolveLocalOrCached(_ target: PlaybackTarget) async -> StreamResolution? { nil }
}

/// 坏源拉黑能力（FR-SRC-007）：播放层把当前曲已确认失效的 URL 集合交给取流引擎，
/// 重新解析同一首时这些 URL 不再作为候选（切歌/重新起播按 TrackID 隔离；传空集合 = 清空，
/// 与 reducer 的 SourceBlacklist 保持同一真源）。
public protocol StreamRejecting: Sendable {
    func setRejectedURLs(_ urls: [URL], for track: TrackID) async
}

/// 按用户选的档位取流（下载用，FR-DL-002/003：一次只解用户选的这一档）。
/// 播放走 `StreamServing`（自动择优）；下载走这里——两个入口共用同一个引擎实现，不是两套。
public protocol QualityStreamServing: StreamServing {
    func resolve(_ target: PlaybackTarget, quality: QualityTier,
                 before deadline: Deadline) async -> StreamResolution
}
