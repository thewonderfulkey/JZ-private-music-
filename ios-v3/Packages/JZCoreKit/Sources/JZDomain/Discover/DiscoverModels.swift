import Foundation
import JZCore

public enum PlaylistSquareSort: String, CaseIterable, Codable, Sendable, Equatable {
    case hot
    case new

    public var title: String {
        switch self {
        case .hot: return DiscoverCopy.squareHot
        case .new: return DiscoverCopy.squareNew
        }
    }
}

/// 最新单曲条目：展示数据 + 发行日（`yyyy-MM-dd`；缺/空 → 排序最后）。
public struct DiscoverRelease: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let track: DisplayedTrack
    public let releaseDate: String?

    public init(track: DisplayedTrack, releaseDate: String?) {
        self.track = track
        self.releaseDate = releaseDate
    }

    public var id: TrackID { track.id }
}

/// 酷我热歌榜：接口原序 + 换榜日期（`pub`）。
public struct KuwoChartPage: Codable, Equatable, Sendable {
    public let publishedDate: String?
    public let songs: [DisplayedTrack]

    public init(publishedDate: String?, songs: [DisplayedTrack]) {
        self.publishedDate = publishedDate
        self.songs = songs
    }
}

// MARK: - S2 模型（Banner / 网易 / B 站）

/// Banner 条目（网易首页 `HOMEPAGE_BANNER` 块；真实图/标题/歌单目标；空/失败不造内容 → 隐藏）。
public struct BannerItem: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let imageURL: String
    public let title: String
    public let playlistID: String?

    public init(imageURL: String, title: String, playlistID: String?) {
        self.imageURL = imageURL
        self.title = title
        self.playlistID = playlistID
    }

    public var id: String { "\(playlistID ?? "-")|\(imageURL)" }
}

/// 网易热歌榜（`/api/v3/playlist/detail?id=3778678`，回退 v1）：官方原序（rank=下标+1）。
public struct NeteaseChartPage: Codable, Equatable, Sendable {
    public let songs: [DisplayedTrack]
    public let updateTime: Int?

    public init(songs: [DisplayedTrack], updateTime: Int? = nil) {
        self.songs = songs
        self.updateTime = updateTime
    }
}

/// B 站榜类型：`all_period?list_type=1` 全站音乐榜（热歌榜）/ `list_type=3` 二创榜。
/// 默认热歌榜（旧线上代码口径；设计稿"默认二创"未批准，见计划 E4）。
public enum BiliChartKind: Int, CaseIterable, Codable, Sendable, Equatable, Identifiable {
    case hot = 1
    case creation = 3

    public var id: Int { rawValue }

    public var title: String {
        switch self {
        case .hot: return DiscoverCopy.biliHotTab
        case .creation: return DiscoverCopy.biliCreationTab
        }
    }

    /// 缓存文件名/证据键用的稳定片段（`hot` / `creation`）。
    public var key: String {
        switch self {
        case .hot: return "hot"
        case .creation: return "creation"
        }
    }
}

/// B 站榜一期（`all_period` 一行）：`list_id` 就是期号指针；`year` 来自响应年份 key（往期按年分组）。
public struct BiliPeriod: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let listID: Int
    public let period: Int
    public let publishedAt: Date
    public let year: Int

    public init(listID: Int, period: Int, publishedAt: Date, year: Int) {
        self.listID = listID
        self.period = period
        self.publishedAt = publishedAt
        self.year = year
    }

    public var id: Int { listID }
}

/// B 站榜单行（展示身份来源）：歌名/歌手/专辑/封面/热度/官方名次全部取接口原字段；
/// 解析得到的四平台记录只进 `TrackSeed`（`PlaybackTarget(display:seed:)`），不回写这些字段（FR-HOME-009）。
public struct BiliChartItem: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let musicID: String
    public let title: String
    /// 榜单行 `singer` 原串（多人以逗号/顿号分隔；展示 `artistLine` 必须与之逐字一致）。
    public let singer: String
    public let album: String
    public let heat: Int
    public let rank: Int
    public let coverURL: String?

    public init(musicID: String, title: String, singer: String, album: String,
                heat: Int, rank: Int, coverURL: String?) {
        self.musicID = musicID
        self.title = title
        self.singer = singer
        self.album = album
        self.heat = heat
        self.rank = rank
        self.coverURL = coverURL
    }

    public var id: String { musicID }
}

/// B 站整页/模块的一期榜单（期信息 + 原序行）。
/// `previousPublishedAt` = 上一期发布时间（仓库从 `all_period` 列表相邻项填；仅用于模块副标题「每周X更新」的
/// 7 天间隔判定，两期不满足 7 天时退化为「第N期 · M月D日更新」；可选 → 旧缓存 JSON 缺失也能解码）。
public struct BiliChartPage: Codable, Equatable, Sendable {
    public let kind: BiliChartKind
    public let listID: Int
    public let period: Int
    public let publishedAt: Date
    public let year: Int
    public let items: [BiliChartItem]
    public let previousPublishedAt: Date?

    public init(kind: BiliChartKind, period: BiliPeriod, items: [BiliChartItem],
                previousPublishedAt: Date? = nil) {
        self.kind = kind
        self.listID = period.listID
        self.period = period.period
        self.publishedAt = period.publishedAt
        self.year = period.year
        self.items = items
        self.previousPublishedAt = previousPublishedAt
    }

    public var periodValue: BiliPeriod {
        BiliPeriod(listID: listID, period: period, publishedAt: publishedAt, year: year)
    }
}

public struct ArtistSummary: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let alias: String?
    public let avatarURL: String?
    public let fans: Int
    public let songCount: Int
    public let albumCount: Int

    public init(id: String, name: String, alias: String?, avatarURL: String?,
                fans: Int, songCount: Int, albumCount: Int) {
        self.id = id
        self.name = name
        self.alias = alias
        self.avatarURL = avatarURL
        self.fans = fans
        self.songCount = songCount
        self.albumCount = albumCount
    }
}

public struct ArtistPage: Codable, Equatable, Sendable {
    public let total: Int
    public let items: [ArtistSummary]

    public init(total: Int, items: [ArtistSummary]) {
        self.total = total
        self.items = items
    }
}

public struct ArtistSongPage: Codable, Equatable, Sendable {
    public let total: Int
    public let items: [DisplayedTrack]

    public init(total: Int, items: [DisplayedTrack]) {
        self.total = total
        self.items = items
    }
}

public struct PlaylistSummary: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let coverURL: String?
    public let creator: String
    public let songCount: Int
    public let playCount: Int

    public init(id: String, name: String, coverURL: String?, creator: String,
                songCount: Int, playCount: Int) {
        self.id = id
        self.name = name
        self.coverURL = coverURL
        self.creator = creator
        self.songCount = songCount
        self.playCount = playCount
    }
}

public struct PlaylistSquarePage: Codable, Equatable, Sendable {
    public let total: Int
    public let items: [PlaylistSummary]

    public init(total: Int, items: [PlaylistSummary]) {
        self.total = total
        self.items = items
    }
}

public struct KuwoPlaylistDetail: Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let coverURL: String?
    public let creator: String
    public let totalSongCount: Int
    public let playCount: Int
    public let songs: [DisplayedTrack]

    public init(id: String, name: String, coverURL: String?, creator: String,
                totalSongCount: Int, playCount: Int, songs: [DisplayedTrack]) {
        self.id = id
        self.name = name
        self.coverURL = coverURL
        self.creator = creator
        self.totalSongCount = totalSongCount
        self.playCount = playCount
        self.songs = songs
    }
}

/// 通用歌单详情类型（酷我/网易共用同一形状）：S1 名为 `KuwoPlaylistDetail`，S2 起网易详情同型。
public typealias PlaylistDetail = KuwoPlaylistDetail

/// 发现页 section 载荷（S1：artists/recentPlays/newReleases/kuwoHot/playlistSquare；
/// S2 追加 banner/neteaseHot/bilibiliChart；M8-6 IMP 追加 myPlaylists（本地投影，永不进日缓存））。
/// 缓存 JSON 形状固定为 `{"kind":"<section>","payload":{...}}`（可读、可版本化、便于证据脚本数条目）。
public enum DiscoverSectionContent: Equatable, Sendable {
    case banner([BannerItem])
    case artists(ArtistPage)
    case recentPlays([DisplayedTrack])
    /// 我的歌单（M8-6 IMP）：`ImportedPlaylistSummary` 轻量投影（唯一来源是 `PlaylistImportServing.summaries()`，
    /// 本地 section 每次重读、`cachesDaily=false` 不写日缓存；空/失败由策略表隐藏）。
    case myPlaylists([ImportedPlaylistSummary])
    case newReleases([DiscoverRelease])
    case kuwoHot(KuwoChartPage)
    case neteaseHot(NeteaseChartPage)
    case bilibiliChart(BiliChartPage)
    case playlistSquare(PlaylistSquarePage)

    public var sectionID: DiscoverSectionID {
        switch self {
        case .banner: return .banner
        case .artists: return .artists
        case .recentPlays: return .recentPlays
        case .myPlaylists: return .myPlaylists
        case .newReleases: return .newReleases
        case .kuwoHot: return .kuwoHot
        case .neteaseHot: return .neteaseHot
        case .bilibiliChart: return .bilibiliChart
        case .playlistSquare: return .playlistSquare
        }
    }

    public var kind: String { sectionID.rawValue }

    public var isEmpty: Bool {
        switch self {
        case .banner(let items): return items.isEmpty
        case .artists(let page): return page.items.isEmpty
        case .recentPlays(let tracks): return tracks.isEmpty
        case .myPlaylists(let summaries): return summaries.isEmpty
        case .newReleases(let releases): return releases.isEmpty
        case .kuwoHot(let page): return page.songs.isEmpty
        case .neteaseHot(let page): return page.songs.isEmpty
        case .bilibiliChart(let page): return page.items.isEmpty
        case .playlistSquare(let page): return page.items.isEmpty
        }
    }
}

extension DiscoverSectionContent: Codable {
    private enum CodingKeys: String, CodingKey {
        case kind
        case payload
    }

    private struct AnyPayload: Codable {
        let banner: [BannerItem]?
        let artists: ArtistPage?
        let recentPlays: [DisplayedTrack]?
        let myPlaylists: [ImportedPlaylistSummary]?
        let newReleases: [DiscoverRelease]?
        let kuwoHot: KuwoChartPage?
        let neteaseHot: NeteaseChartPage?
        let bilibiliChart: BiliChartPage?
        let playlistSquare: PlaylistSquarePage?
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(String.self, forKey: .kind)
        let payload = try container.decode(AnyPayload.self, forKey: .payload)
        switch kind {
        case DiscoverSectionID.banner.rawValue:
            guard let value = payload.banner else { throw DecodingError.dataCorruptedError(
                forKey: .payload, in: container, debugDescription: "banner payload missing") }
            self = .banner(value)
        case DiscoverSectionID.neteaseHot.rawValue:
            guard let value = payload.neteaseHot else { throw DecodingError.dataCorruptedError(
                forKey: .payload, in: container, debugDescription: "neteaseHot payload missing") }
            self = .neteaseHot(value)
        case DiscoverSectionID.bilibiliChart.rawValue:
            guard let value = payload.bilibiliChart else { throw DecodingError.dataCorruptedError(
                forKey: .payload, in: container, debugDescription: "bilibiliChart payload missing") }
            self = .bilibiliChart(value)
        case DiscoverSectionID.artists.rawValue:
            guard let value = payload.artists else { throw DecodingError.dataCorruptedError(
                forKey: .payload, in: container, debugDescription: "artists payload missing") }
            self = .artists(value)
        case DiscoverSectionID.recentPlays.rawValue:
            guard let value = payload.recentPlays else { throw DecodingError.dataCorruptedError(
                forKey: .payload, in: container, debugDescription: "recentPlays payload missing") }
            self = .recentPlays(value)
        case DiscoverSectionID.myPlaylists.rawValue:
            guard let value = payload.myPlaylists else { throw DecodingError.dataCorruptedError(
                forKey: .payload, in: container, debugDescription: "myPlaylists payload missing") }
            self = .myPlaylists(value)
        case DiscoverSectionID.newReleases.rawValue:
            guard let value = payload.newReleases else { throw DecodingError.dataCorruptedError(
                forKey: .payload, in: container, debugDescription: "newReleases payload missing") }
            self = .newReleases(value)
        case DiscoverSectionID.kuwoHot.rawValue:
            guard let value = payload.kuwoHot else { throw DecodingError.dataCorruptedError(
                forKey: .payload, in: container, debugDescription: "kuwoHot payload missing") }
            self = .kuwoHot(value)
        case DiscoverSectionID.playlistSquare.rawValue:
            guard let value = payload.playlistSquare else { throw DecodingError.dataCorruptedError(
                forKey: .payload, in: container, debugDescription: "playlistSquare payload missing") }
            self = .playlistSquare(value)
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .kind, in: container, debugDescription: "unknown discover section: \(kind)")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(kind, forKey: .kind)
        switch self {
        case .banner(let items):
            try container.encode(AnyPayload(banner: items, artists: nil, recentPlays: nil,
                                            myPlaylists: nil, newReleases: nil, kuwoHot: nil,
                                            neteaseHot: nil, bilibiliChart: nil,
                                            playlistSquare: nil), forKey: .payload)
        case .artists(let page):
            try container.encode(AnyPayload(banner: nil, artists: page, recentPlays: nil,
                                            myPlaylists: nil, newReleases: nil, kuwoHot: nil,
                                            neteaseHot: nil, bilibiliChart: nil,
                                            playlistSquare: nil), forKey: .payload)
        case .recentPlays(let tracks):
            try container.encode(AnyPayload(banner: nil, artists: nil, recentPlays: tracks,
                                            myPlaylists: nil, newReleases: nil, kuwoHot: nil,
                                            neteaseHot: nil, bilibiliChart: nil,
                                            playlistSquare: nil), forKey: .payload)
        case .myPlaylists(let summaries):
            try container.encode(AnyPayload(banner: nil, artists: nil, recentPlays: nil,
                                            myPlaylists: summaries, newReleases: nil,
                                            kuwoHot: nil, neteaseHot: nil, bilibiliChart: nil,
                                            playlistSquare: nil), forKey: .payload)
        case .newReleases(let releases):
            try container.encode(AnyPayload(banner: nil, artists: nil, recentPlays: nil,
                                            myPlaylists: nil, newReleases: releases, kuwoHot: nil,
                                            neteaseHot: nil, bilibiliChart: nil,
                                            playlistSquare: nil), forKey: .payload)
        case .kuwoHot(let page):
            try container.encode(AnyPayload(banner: nil, artists: nil, recentPlays: nil,
                                            myPlaylists: nil, newReleases: nil, kuwoHot: page,
                                            neteaseHot: nil, bilibiliChart: nil,
                                            playlistSquare: nil), forKey: .payload)
        case .neteaseHot(let page):
            try container.encode(AnyPayload(banner: nil, artists: nil, recentPlays: nil,
                                            myPlaylists: nil, newReleases: nil, kuwoHot: nil,
                                            neteaseHot: page, bilibiliChart: nil,
                                            playlistSquare: nil), forKey: .payload)
        case .bilibiliChart(let page):
            try container.encode(AnyPayload(banner: nil, artists: nil, recentPlays: nil,
                                            myPlaylists: nil, newReleases: nil, kuwoHot: nil,
                                            neteaseHot: nil, bilibiliChart: page,
                                            playlistSquare: nil), forKey: .payload)
        case .playlistSquare(let page):
            try container.encode(AnyPayload(banner: nil, artists: nil, recentPlays: nil,
                                            myPlaylists: nil, newReleases: nil, kuwoHot: nil,
                                            neteaseHot: nil, bilibiliChart: nil,
                                            playlistSquare: page), forKey: .payload)
        }
    }
}

public enum DiscoverSectionState: Equatable, Sendable {
    case loading
    case loaded(DiscoverSectionContent)
    case stale(DiscoverSectionContent, AppFailure)
    case failed(AppFailure)

    public var content: DiscoverSectionContent? {
        switch self {
        case .loaded(let content), .stale(let content, _): return content
        case .loading, .failed: return nil
        }
    }

    public var runtime: DiscoverSectionRuntime {
        switch self {
        case .loading:
            return .loading
        case .loaded(let content):
            return .loaded(isEmpty: content.isEmpty)
        case .stale(let content, _):
            return .stale(isEmpty: content.isEmpty)
        case .failed(let failure):
            return .failed(failure)
        }
    }
}

/// 引擎对外快照：`display` 已由策略表算好，Feature 层只渲染它（FR-HOME-014）。
public struct DiscoverSectionSnapshot: Equatable, Sendable, Identifiable {
    public let sectionID: DiscoverSectionID
    public let state: DiscoverSectionState
    public let display: DiscoverSectionDisplay

    public var id: DiscoverSectionID { sectionID }

    public var content: DiscoverSectionContent? { state.content }

    public init(sectionID: DiscoverSectionID, state: DiscoverSectionState,
                display: DiscoverSectionDisplay) {
        self.sectionID = sectionID
        self.state = state
        self.display = display
    }
}

/// 子行快照（S2：歌单广场模块下的网易歌单子行）：`display` 已由 `DiscoverSubRowDisplayPolicy` 算好。
public struct DiscoverSubRowSnapshot: Equatable, Sendable, Identifiable {
    public let subRowID: DiscoverSubRowID
    /// 仅在 `.content` 时有值（骨架/失败/旧内容+提示时为空数组）。
    public let items: [PlaylistSummary]
    public let display: DiscoverSectionDisplay

    public var id: DiscoverSubRowID { subRowID }

    public init(subRowID: DiscoverSubRowID, items: [PlaylistSummary],
                display: DiscoverSectionDisplay) {
        self.subRowID = subRowID
        self.items = items
        self.display = display
    }
}

public struct DiscoverFeedSnapshot: Equatable, Sendable {
    public let sections: [DiscoverSectionSnapshot]
    public let subRows: [DiscoverSubRowSnapshot]

    public init(sections: [DiscoverSectionSnapshot],
                subRows: [DiscoverSubRowSnapshot] = []) {
        self.sections = sections
        self.subRows = subRows
    }

    /// 只保留策略表判为可见的 section（`.hidden` 不进 Feature 层：FR-HOME-014）。
    public var visibleSections: [DiscoverSectionSnapshot] {
        sections.filter { $0.display != .hidden }
    }

    /// 只保留策略表判为可见的子行（关闭/隐藏不进 Feature 层）。
    public var visibleSubRows: [DiscoverSubRowSnapshot] {
        subRows.filter { $0.display != .hidden }
    }

    public static let empty = DiscoverFeedSnapshot(sections: [], subRows: [])
}

/// 首帧同步预读的缓存条目：某 section 的缓存日 + 已解码内容。
public struct DiscoverPrimedSection: Equatable, Sendable {
    public let day: LocalDay
    public let content: DiscoverSectionContent

    public init(day: LocalDay, content: DiscoverSectionContent) {
        self.day = day
        self.content = content
    }
}

public typealias DiscoverPrimedCache = [DiscoverSectionID: DiscoverPrimedSection]

/// 首帧同步预读的子行缓存条目（S2：网易歌单子行与广场网易来源共用 `square-netease-v2-p1` 缓存）。
public struct DiscoverPrimedSubRow: Equatable, Sendable {
    public let day: LocalDay
    public let items: [PlaylistSummary]

    public init(day: LocalDay, items: [PlaylistSummary]) {
        self.day = day
        self.items = items
    }
}

public typealias DiscoverPrimedSubRows = [DiscoverSubRowID: DiscoverPrimedSubRow]

public struct DiscoverCacheEnvelope<Payload: Codable & Sendable & Equatable>: Codable, Equatable, Sendable {
    public static var currentSchema: Int { 1 }

    public let schema: Int
    public let day: LocalDay
    public let savedAt: Date
    public let payload: Payload

    public init(day: LocalDay, payload: Payload, savedAt: Date = Date(),
                schema: Int = DiscoverCacheEnvelope.currentSchema) {
        self.schema = schema
        self.day = day
        self.savedAt = savedAt
        self.payload = payload
    }
}
