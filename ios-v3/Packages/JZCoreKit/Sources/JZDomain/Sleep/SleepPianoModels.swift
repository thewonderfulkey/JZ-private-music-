import Foundation
import JZCore

// MARK: - 精选源与快照（T80）

/// 人工精选的公开歌单源（配置，不是第二套爬虫；链接只交给唯一 PlaylistImportEngine 识别/取数）。
public struct SleepPianoSource: Equatable, Hashable, Codable, Sendable {
    public let id: String
    public let platform: MusicPlatform
    public let link: String
    public let displayName: String
    /// true = 歌单主题本身已人工确认为助眠钢琴（过滤只做时长/负关键词）；
    /// false = 混合歌单（还需正关键词，留给后续扩容）。
    public let curated: Bool

    public init(id: String, platform: MusicPlatform, link: String,
                displayName: String, curated: Bool) {
        self.id = id
        self.platform = platform
        self.link = link
        self.displayName = displayName
        self.curated = curated
    }
}

/// T80 初始精选名单：5 个公开助眠/轻柔钢琴歌单（A1 2026-12-30 匿名 GET 均 200；
/// 不登录、不带 Cookie、不绕过 403/429；源顺序 = 合并轮询顺序）。
public enum SleepPianoCatalog {
    public static let sources: [SleepPianoSource] = [
        SleepPianoSource(id: "netease-12543759330",
                         platform: .netease,
                         link: "https://music.163.com/playlist?id=12543759330",
                         displayName: "【纯音乐】钢琴治愈助眠",
                         curated: true),
        SleepPianoSource(id: "netease-9390820200",
                         platform: .netease,
                         link: "https://music.163.com/playlist?id=9390820200",
                         displayName: "助眠欧美钢琴 | 流行舒缓节拍伴你入睡",
                         curated: true),
        SleepPianoSource(id: "qq-7796524496",
                         platform: .qq,
                         link: "https://y.qq.com/n/ryqq/playlist/7796524496",
                         displayName: "舒缓助眠｜带您进入梦乡的钢琴曲",
                         curated: true),
        SleepPianoSource(id: "qq-6995718306",
                         platform: .qq,
                         link: "https://y.qq.com/n/ryqq/playlist/6995718306",
                         displayName: "钢琴纯音：工作后的解压良药",
                         curated: true),
        SleepPianoSource(id: "kugou-8873779",
                         platform: .kugou,
                         link: "https://www.kugou.com/yy/special/single/8873779.html",
                         displayName: "「安静时光」舒缓钢琴曲畅享愉悦心情",
                         curated: true),
    ]

    /// 当前源配置指纹（所有 id 顺序拼接）：快照 TTL 同时校验它，配置增删源后旧的单源快照立即失效重拉。
    public static var fingerprint: String { sources.map(\.id).joined(separator: ",") }
}

/// 落盘快照（`Data/SleepPiano.json`，JSONFileStore 信封；唯一真值源）。
public struct SleepPianoSnapshot: Codable, Equatable, Sendable {
    public var tracks: [Track]
    public var fetchedAt: Date?
    public var sourceID: String
    public var sourceName: String

    public init(tracks: [Track] = [], fetchedAt: Date? = nil,
                sourceID: String = "", sourceName: String = "") {
        self.tracks = tracks
        self.fetchedAt = fetchedAt
        self.sourceID = sourceID
        self.sourceName = sourceName
    }

    public static let empty = SleepPianoSnapshot()
}

// MARK: - 端口

/// 歌单快照读取/按 TTL 刷新（JZDomain `SleepPianoCatalogStore` 实现；引擎只认端口，不联网/不读文件）。
public protocol SleepPianoCatalogProviding: Sendable {
    /// 只读本地快照（不联网）。
    func load() async -> SleepPianoSnapshot
    /// TTL 内直接返回本地快照；过期才经唯一歌单引擎取数；失败/空保留旧快照。
    func refreshIfNeeded(now: Date) async -> SleepPianoSnapshot
}

/// 公开歌单取数口（App 组合根用 `PlaylistImportServing.fetchPublicDraft` 实现；不写用户导入库）。
public protocol SleepPianoPlaylistFetching: Sendable {
    func fetch(_ source: SleepPianoSource) async -> Result<[Track], AppFailure>
}

/// 钢琴播放端口（JZAudio `AVPlayer` 实现；单曲播完/失败发事件，由引擎做列表循环；不配置会话、不写锁屏）。
public enum SleepPianoPlayerEvent: Equatable, Sendable {
    case itemEnded
    case itemFailed
}

public protocol SleepPianoPlayerPort: Sendable {
    func play(url: URL, headers: [String: String], volume: Float) async throws(AppFailure)
    func setVolume(_ volume: Float) async
    func pause() async
    func resume() async throws(AppFailure)
    func stop() async
    func events() async -> AsyncStream<SleepPianoPlayerEvent>
}

// MARK: - 快照投影（Feature 只读）

public enum SleepPianoPhase: String, Equatable, Sendable {
    case idle
    case preparing
    case playing
    case paused
}

public struct SleepPianoTrackInfo: Equatable, Sendable {
    public let title: String
    public let artist: String

    public init(title: String, artist: String) {
        self.title = title
        self.artist = artist
    }
}

/// 钢琴层展示态（唯一真值在 SleepEngine；UI 只做只读投影）。
public struct SleepPianoState: Equatable, Sendable {
    public let phase: SleepPianoPhase
    public let level: Float
    public let current: SleepPianoTrackInfo?
    public let next: SleepPianoTrackInfo?
    public let position: Int
    public let total: Int
    public let mode: SleepPianoMode
    public let hasPlaylist: Bool

    public init(phase: SleepPianoPhase, level: Float, current: SleepPianoTrackInfo?,
                next: SleepPianoTrackInfo?, position: Int, total: Int,
                mode: SleepPianoMode, hasPlaylist: Bool) {
        self.phase = phase
        self.level = level
        self.current = current
        self.next = next
        self.position = position
        self.total = total
        self.mode = mode
        self.hasPlaylist = hasPlaylist
    }

    public static let inactive = SleepPianoState(
        phase: .idle, level: SleepPolicies.defaultLayerVolume, current: nil, next: nil,
        position: 0, total: 0, mode: .sequential, hasPlaylist: false)

    /// 是否被用户打开（准备中/播放中/暂停/保留态）；用于混音条标题与层数。
    public var isActive: Bool { phase != .idle }
}
