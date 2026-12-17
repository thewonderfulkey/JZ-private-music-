import Foundation

/// 心动模式（FR-HB-001~008）纯值类型：信号/画像/打分/理由/快照。
/// 全部无 I/O、无 `Date()` 默认值（`now` 由调用方传入）；参数唯一表在 `Policies/HeartbeatPolicies.swift`。

/// 一条已关闭的播放事件（T7：由播放状态近似记录；当前曲未关闭时不进画像）。
public struct HeartbeatPlayEvent: Codable, Equatable, Sendable {
    public let track: DisplayedTrack
    public let startedAt: Date
    public let listenedSeconds: TimeInterval
    public let completed: Bool

    public init(track: DisplayedTrack, startedAt: Date,
                listenedSeconds: TimeInterval = 0, completed: Bool = false) {
        self.track = track
        self.startedAt = startedAt
        self.listenedSeconds = listenedSeconds
        self.completed = completed
    }
}

/// 带时间的一首歌（下载/收藏信号）。
public struct DatedTrack: Codable, Equatable, Sendable {
    public let track: DisplayedTrack
    public let at: Date

    public init(track: DisplayedTrack, at: Date) {
        self.track = track
        self.at = at
    }
}

/// 带时间的搜索关键词（搜索历史日期由 `LibraryStore` 唯一保存）。
public struct DatedKeyword: Codable, Equatable, Sendable {
    public let keyword: String
    public let at: Date

    public init(keyword: String, at: Date) {
        self.keyword = keyword
        self.at = at
    }
}

/// 导入歌单的一首歌（第五路信号；生产只读 `Data/ImportedPlaylists.json`）。
public struct HeartbeatImportSignal: Codable, Equatable, Sendable {
    public let track: DisplayedTrack
    public let playlistName: String
    public let at: Date

    public init(track: DisplayedTrack, playlistName: String, at: Date) {
        self.track = track
        self.playlistName = playlistName
        self.at = at
    }
}

/// 五路信号快照（收藏/下载/导入/搜索/播放）+ 本次规划固定的 `now`。
public struct HeartbeatSignals: Equatable, Sendable {
    public var downloads: [DatedTrack]
    public var favorites: [DatedTrack]
    public var imports: [HeartbeatImportSignal]
    public var searches: [DatedKeyword]
    public var plays: [HeartbeatPlayEvent]
    public var now: Date

    public init(downloads: [DatedTrack] = [], favorites: [DatedTrack] = [],
                imports: [HeartbeatImportSignal] = [], searches: [DatedKeyword] = [],
                plays: [HeartbeatPlayEvent] = [], now: Date) {
        self.downloads = downloads
        self.favorites = favorites
        self.imports = imports
        self.searches = searches
        self.plays = plays
        self.now = now
    }

    public var downloadedIDs: Set<TrackID> { Set(downloads.map(\.track.id)) }
    public var favoriteIDs: Set<TrackID> { Set(favorites.map(\.track.id)) }
}

/// 搜索通道的一条提示：关键词 + 权重（理由「搜过「kw」」与搜索命中分用）。
public struct HeartbeatSearchHint: Equatable, Sendable {
    public let keyword: String
    public let weight: Double

    public init(keyword: String, weight: Double) {
        self.keyword = keyword
        self.weight = weight
    }
}

/// 口味画像（纯函数构建；`isEmpty` 判定旧口径「画像为空」）。
public struct HeartbeatProfile: Equatable, Sendable {
    public var vec: [String: Double]
    public var artist: [String: Double]
    public var tag: [String: Double]
    public var lastPlayed: [TrackID: Date]
    public var playCount: [TrackID: Int]
    public var seen7d: Set<TrackID>
    public var searchHints: [HeartbeatSearchHint]
    public var topArtists: [String]
    public var topTags: [String]

    public init(vec: [String: Double] = [:], artist: [String: Double] = [:],
                tag: [String: Double] = [:], lastPlayed: [TrackID: Date] = [:],
                playCount: [TrackID: Int] = [:], seen7d: Set<TrackID> = [],
                searchHints: [HeartbeatSearchHint] = [], topArtists: [String] = [],
                topTags: [String] = []) {
        self.vec = vec
        self.artist = artist
        self.tag = tag
        self.lastPlayed = lastPlayed
        self.playCount = playCount
        self.seen7d = seen7d
        self.searchHints = searchHints
        self.topArtists = topArtists
        self.topTags = topTags
    }

    public var isEmpty: Bool { vec.isEmpty && artist.isEmpty }
}

/// 八类推荐理由（优先级：download > favorite > playlist > search > artist > seed > explore；hot 仅热榜池）。
public enum RecommendationReason: String, Codable, Sendable, CaseIterable, Equatable {
    case download
    case favorite
    case playlist
    case search
    case artist
    case seed
    case explore
    case hot
}

/// 候选来源通道（测试/诊断用；UI 不展示）。
public enum HeartbeatChannel: String, Codable, Sendable, CaseIterable, Equatable {
    case recall
    case oldLove
    case playlist
    case hot
    case library

    /// 旧爱位（拉高熟悉度滑杆时多出的旧歌）。
    public var isOld: Bool { self == .oldLove || self == .playlist || self == .library }
}

/// 打分后的候选（未绑定通道/预取结果）。
public struct HeartbeatScored: Equatable, Sendable {
    public let track: DisplayedTrack
    public let score: Double
    public let reason: RecommendationReason
    public let detail: String

    public init(track: DisplayedTrack, score: Double,
                reason: RecommendationReason, detail: String) {
        self.track = track
        self.score = score
        self.reason = reason
        self.detail = detail
    }
}

/// 一条可播推荐（已过试流/预取）：理由文案只经 `HeartbeatCopy`。
public struct HeartbeatPick: Equatable, Sendable {
    public let track: DisplayedTrack
    public let reason: RecommendationReason
    public let detail: String
    public let score: Double
    public let channel: HeartbeatChannel
    /// 热榜池候选的官方原序名次（1 起；非热榜为 nil），T9。
    public let chartRank: Int?

    public init(track: DisplayedTrack, reason: RecommendationReason, detail: String,
                score: Double, channel: HeartbeatChannel, chartRank: Int? = nil) {
        self.track = track
        self.reason = reason
        self.detail = detail
        self.score = score
        self.channel = channel
        self.chartRank = chartRank
    }

    public var reasonText: String { HeartbeatCopy.reasonText(reason, detail: detail) }
}

/// 架构 §5.11 对齐名（推荐 = 一条可播 pick）。
public typealias HeartbeatRecommendation = HeartbeatPick

/// 热榜入口：官方原序名次 + 行（`hotPool` 过滤前算名次，T9）。
public struct HeartbeatHotEntry: Equatable, Sendable {
    public let track: DisplayedTrack
    public let rank: Int

    public init(track: DisplayedTrack, rank: Int) {
        self.track = track
        self.rank = rank
    }
}

/// 规划时一次固定的「去重/惩罚」上下文（T4）。
public struct HeartbeatRankContext: Equatable, Sendable {
    public var sessionPlayed: Set<TrackID>
    public var queuedIDs: Set<TrackID>
    /// 本会话最近起播的曲（最新在最后，上限 20）。
    public var recentTracks: [DisplayedTrack]
    /// 本会话最近起播的主歌手（最新在最后，上限 20）。
    public var recentArtists: [String]
    /// 最近 5 首的风格标签并集。
    public var recentTags: Set<String>
    public var dislikedSongs: Set<TrackID>
    public var dislikedArtists: Set<String>
    public var seen7d: Set<TrackID>

    public init(sessionPlayed: Set<TrackID> = [], queuedIDs: Set<TrackID> = [],
                recentTracks: [DisplayedTrack] = [], recentArtists: [String] = [],
                recentTags: Set<String> = [], dislikedSongs: Set<TrackID> = [],
                dislikedArtists: Set<String> = [], seen7d: Set<TrackID> = []) {
        self.sessionPlayed = sessionPlayed
        self.queuedIDs = queuedIDs
        self.recentTracks = recentTracks
        self.recentArtists = recentArtists
        self.recentTags = recentTags
        self.dislikedSongs = dislikedSongs
        self.dislikedArtists = dislikedArtists
        self.seen7d = seen7d
    }
}

/// 心动模式对 Feature 暴露的只读投影（`PlayerModel` 订阅）。
public struct HeartbeatSnapshot: Equatable, Sendable {
    public var isActive: Bool
    /// 当前正在播放的曲若是推荐曲，这里是它的 pick（理由条）；手点/种子曲为 nil。
    public var currentPick: HeartbeatPick?
    /// 已算好并已开始预取、尚未进队列的下一批（只读；点播/不感兴趣走命令）。
    public var upcoming: [HeartbeatPick]
    /// 降级/失败提示（优先于理由显示；由引擎置位/清空，视图不拼文案）。
    public var notice: String?
    public var isPlanning: Bool
    public var dislikedCount: Int

    public init(isActive: Bool = false, currentPick: HeartbeatPick? = nil,
                upcoming: [HeartbeatPick] = [], notice: String? = nil,
                isPlanning: Bool = false, dislikedCount: Int = 0) {
        self.isActive = isActive
        self.currentPick = currentPick
        self.upcoming = upcoming
        self.notice = notice
        self.isPlanning = isPlanning
        self.dislikedCount = dislikedCount
    }

    public static let idle = HeartbeatSnapshot()

    public var currentReasonText: String? { currentPick?.reasonText }
}

/// 播放引擎询问下一首的原因（诊断/分支用）。
public enum HeartbeatNextReason: String, Sendable, Equatable {
    case trackEnded
    case userNext
    case dislike
    case upcomingPlay
}
