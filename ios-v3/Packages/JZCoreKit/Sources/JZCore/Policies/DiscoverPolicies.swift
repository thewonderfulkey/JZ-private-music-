import Foundation

/// 本地日（`yyyy-MM-dd`，设备本地时区）：发现页每日缓存的唯一日键（FR-HOME-005）。
public struct LocalDay: Equatable, Hashable, Sendable, Comparable {
    public let raw: String

    public init(raw: String) {
        self.raw = raw
    }

    public static func from(_ date: Date, calendar: Calendar = .current) -> LocalDay {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let year = parts.year ?? 0
        let month = parts.month ?? 0
        let day = parts.day ?? 0
        return LocalDay(raw: String(format: "%04d-%02d-%02d", year, month, day))
    }

    public static func today(now: Date = Date(), calendar: Calendar = .current) -> LocalDay {
        from(now, calendar: calendar)
    }

    public static func < (lhs: LocalDay, rhs: LocalDay) -> Bool {
        lhs.raw < rhs.raw
    }
}

extension LocalDay: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        raw = try container.decode(String.self)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(raw)
    }
}

/// 发现页数据 section 清单与顺序：**唯一真值源**（需求 §9 D-09）。
/// 搜索入口是 UI 固定第一块，不在数据 section 内；10 个顶层模块 = 搜索 + 以下 9 个。
public enum DiscoverSectionID: String, CaseIterable, Codable, Sendable {
    case banner
    case artists
    case recentPlays
    case myPlaylists
    case newReleases
    case kuwoHot
    case neteaseHot
    case bilibiliChart
    case playlistSquare
}

public enum DiscoverLoadingStyle: String, Equatable, Sendable {
    case skeleton
    case hidden
}

public enum DiscoverFallbackStyle: String, Equatable, Sendable {
    case failureRow
    case hidden
}

public struct DiscoverSectionRule: Equatable, Sendable {
    public let loading: DiscoverLoadingStyle
    public let empty: DiscoverFallbackStyle
    public let failure: DiscoverFallbackStyle
    public let cachesDaily: Bool

    public init(loading: DiscoverLoadingStyle, empty: DiscoverFallbackStyle,
                failure: DiscoverFallbackStyle, cachesDaily: Bool) {
        self.loading = loading
        self.empty = empty
        self.failure = failure
        self.cachesDaily = cachesDaily
    }
}

/// 引擎状态到策略表的统一输入（不含任何 UI/载荷）。
public enum DiscoverSectionRuntime: Equatable, Sendable {
    case loading
    case loaded(isEmpty: Bool)
    case stale(isEmpty: Bool)
    case failed(AppFailure)
}

/// 策略表唯一输出：Feature 层只按它渲染，不再自己判空/判失败/判隐藏（FR-HOME-014）。
public enum DiscoverSectionDisplay: Equatable, Sendable {
    case skeleton
    case content(notice: String?)
    case failure(reason: String)
    case hidden
}

public enum DiscoverPolicies {
    public static let sectionOrder: [DiscoverSectionID] = DiscoverSectionID.allCases

    public static func index(of id: DiscoverSectionID) -> Int {
        sectionOrder.firstIndex(of: id) ?? sectionOrder.count
    }

    /// 按 D-09 顺序输出给定的 section（只保留传入的；未实现的不会凭空出现）。
    public static func ordered(_ ids: [DiscoverSectionID]) -> [DiscoverSectionID] {
        let wanted = Set(ids)
        return sectionOrder.filter { wanted.contains($0) }
    }

    public static func rule(for id: DiscoverSectionID) -> DiscoverSectionRule {
        switch id {
        case .banner:
            return DiscoverSectionRule(loading: .skeleton, empty: .hidden, failure: .hidden,
                                       cachesDaily: true)
        case .artists:
            return DiscoverSectionRule(loading: .skeleton, empty: .failureRow, failure: .failureRow,
                                       cachesDaily: true)
        case .recentPlays:
            return DiscoverSectionRule(loading: .hidden, empty: .hidden, failure: .hidden,
                                       cachesDaily: false)
        case .myPlaylists:
            return DiscoverSectionRule(loading: .hidden, empty: .hidden, failure: .hidden,
                                       cachesDaily: false)
        case .newReleases:
            return DiscoverSectionRule(loading: .skeleton, empty: .failureRow, failure: .failureRow,
                                       cachesDaily: true)
        case .kuwoHot:
            return DiscoverSectionRule(loading: .skeleton, empty: .failureRow, failure: .failureRow,
                                       cachesDaily: true)
        case .neteaseHot:
            return DiscoverSectionRule(loading: .skeleton, empty: .failureRow, failure: .failureRow,
                                       cachesDaily: true)
        case .bilibiliChart:
            return DiscoverSectionRule(loading: .hidden, empty: .hidden, failure: .hidden,
                                       cachesDaily: true)
        case .playlistSquare:
            return DiscoverSectionRule(loading: .skeleton, empty: .failureRow, failure: .failureRow,
                                       cachesDaily: true)
        }
    }
}

public enum DiscoverDisplayPolicy {
    public static func display(runtime: DiscoverSectionRuntime,
                               rule: DiscoverSectionRule) -> DiscoverSectionDisplay {
        switch runtime {
        case .loading:
            return rule.loading == .skeleton ? .skeleton : .hidden
        case .loaded(let isEmpty):
            guard isEmpty else { return .content(notice: nil) }
            return rule.empty == .failureRow
                ? .failure(reason: FailureCopy.discoverEmpty)
                : .hidden
        case .stale(let isEmpty):
            guard isEmpty else { return .content(notice: FailureCopy.discoverStaleNotice) }
            return rule.empty == .failureRow
                ? .failure(reason: FailureCopy.discoverEmpty)
                : .hidden
        case .failed(let failure):
            guard rule.failure == .failureRow else { return .hidden }
            return .failure(reason: FailureCopy.message(for: failure))
        }
    }
}

public enum DiscoverLimits {
    public static let maxConcurrentLoads = 4
    public static let kuwoHotModule = 21
    public static let kuwoHotPage = 100
    public static let neteaseHotModule = 21
    public static let neteaseHotPage = 100
    public static let latestModule = 12
    public static let latestPage = 100
    public static let squarePageSize = 30
    public static let squareModuleCards = 8
    public static let artistPageSize = 30
    public static let artistModule = 12
    public static let artistSongsPageSize = 50
    public static let recentModuleCards = 8
    public static let neteasePlaylistLimit = 30
    public static let neteasePlaylistModuleCards = 8
    public static let playlistDetailPage = 100
    public static let bilibiliModule = 21
    public static let bilibiliDefaultPageSize = 30
    public static let myPlaylistCoverSide = 96.0
}

/// 发现页外部数据源配置（唯一来源；改接口只改这里/适配器）。
public enum DiscoverSourceIDs {
    public static let kuwoHotMobileID = "16"
    public static let kuwoHotWebID = "489927"
    public static let kuwoLatestPlaylistID = "1082685104"
    public static let neteaseHotChartID = "3778678"
    public static let neteaseNewChartID = "3779629"
    public static let bilibiliWebLocation = "333.934"
}

public enum DiscoverCacheLocation {
    /// 真机/Caches 下的发现页缓存目录（`Library/Caches/Discover`）。
    public static let folderName = "Discover"
    public static let evidencePath = "Library/Caches/Discover"
    public static let imagesFolderName = "Images"
    public static let imagesEvidencePath = "Library/Caches/Images"
    public static let maxSectionFileBytes = 4_000_000
    public static let maxDetailFileBytes = 2_000_000
}

/// 本页搜索（列表内过滤）：复用全局身份键做「包含」匹配，不另造相似度/归一化口径（G09）。
public enum DiscoverListSearchPolicy {
    public static func matches(track: DisplayedTrack, query: String) -> Bool {
        matches(title: track.title, artists: track.artists, album: track.album, query: query)
    }

    public static func matches(title: String, artists: [String], album: String,
                               query: String) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        let words = trimmed.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !words.isEmpty else { return true }
        let fields = [
            IdentityEngine.identityKey(title: title),
            IdentityEngine.identityKey(title: artists.joined(separator: " ")),
            IdentityEngine.identityKey(title: album),
        ]
        return words.allSatisfy { word in
            let key = IdentityEngine.identityKey(title: word)
            if key.isEmpty { return true }
            return fields.contains { $0.contains(key) }
        }
    }
}

public struct DiscoverArtistCategory: Equatable, Sendable, Identifiable {
    public let id: Int
    public let title: String

    public init(id: Int, title: String) {
        self.id = id
        self.title = title
    }

    public var key: String { String(id) }
}

public enum DiscoverArtistDirectory {
    public static let allCategoryID = 0
    public static let hotLetter = "热门"

    public static let categories: [DiscoverArtistCategory] = [
        DiscoverArtistCategory(id: 0, title: "全部"),
        DiscoverArtistCategory(id: 11, title: "华语"),
        DiscoverArtistCategory(id: 13, title: "欧美"),
        DiscoverArtistCategory(id: 12, title: "组合"),
        DiscoverArtistCategory(id: 4, title: "日韩男"),
        DiscoverArtistCategory(id: 5, title: "日韩女"),
        DiscoverArtistCategory(id: 6, title: "日韩组合"),
    ]

    public static let letters: [String] = [hotLetter] + (65...90).map { String(UnicodeScalar($0)!) }

    public static func categoryTitle(_ id: Int) -> String {
        categories.first { $0.id == id }?.title ?? "全部"
    }
}

/// 发现页面向用户的正常文案（来源/标题/动作）。失败/空态文案只在 `FailureCopy`。
public enum DiscoverCopy {
    public static let searchPlaceholder = "搜索歌曲、歌手、专辑"
    public static let viewAll = "查看全部"

    public static let artistsTitle = "歌手大全"
    public static let recentTitle = "最近播放"
    public static let newReleasesTitle = "最新单曲"
    public static let kuwoHotTitle = "酷我热歌榜"
    public static let neteaseHotTitle = "网易热歌榜"
    public static let bilibiliTitle = "Bilibili全站音乐榜"
    public static let playlistSquareTitle = "歌单广场"
    public static let myPlaylistsTitle = "我的歌单"

    public static let kuwoHotSource = "酷我官方榜 · 每日更新"
    public static let newReleasesSource = "酷我每日新歌 · 每日更新"
    public static let neteaseHotSource = "网易官方榜 · 每日更新"
    public static let artistsSource = "酷我歌手"
    public static let squareSource = "酷我歌单"

    public static let newBadge = "新单曲"
    public static let squareHot = "热门"
    public static let squareNew = "最新"
    public static let squareEnd = "没有更多了"
    public static let artistsEnd = "没有更多了"
    public static let artistLoadMore = "显示更多"
    public static let listSearchPlaceholder = "搜索本页歌曲、歌手、专辑"
    public static let locate = "定位"
    public static let playAll = "播放全部"
    public static let shuffle = "随机"
    public static let noMatchPrefix = "没有匹配「"
    public static let noMatchSuffix = "」的歌"
    public static let clearSearch = "清除搜索"
    public static let noNowPlaying = "还没有在播放的歌"
    public static let listEmpty = "列表还是空的"
    public static let locatedElsewherePrefix = "《"
    public static let locatedElsewhereSuffix = "》不在这个列表里"

    public static func artistCount(_ total: Int) -> String {
        "\(total) 位 · \(artistsSource)"
    }

    public static func recentCount(_ count: Int) -> String {
        "\(count) 首"
    }

    public static func squareCount(_ total: Int) -> String {
        "\(total) 张 · \(squareSource)"
    }

    public static func kuwoChartMeta(_ count: Int) -> String {
        "共 \(count) 首 · \(kuwoHotSource)"
    }

    public static func neteaseChartMeta(_ count: Int) -> String {
        "共 \(count) 首 · \(neteaseHotSource)"
    }

    public static func newSongsMeta(_ count: Int) -> String {
        "共 \(count) 首 · \(newReleasesSource)"
    }

    public static func squareMeta(_ total: Int) -> String {
        "\(total) 张 · \(squareSource)"
    }

    public static func playlistMeta(songCount: Int, creator: String) -> String {
        var parts = ["\(songCount) 首", squareSource]
        if !creator.isEmpty { parts.append(creator) }
        return parts.joined(separator: " · ")
    }

    public static func playlistLoadedNote(loaded: Int, total: Int) -> String {
        guard total > loaded else { return "共 \(loaded) 首" }
        return "已载入 \(loaded) 首 / 共 \(total) 首"
    }

    public static func artistMeta(fans: Int, songCount: Int, albumCount: Int) -> String {
        var parts: [String] = []
        if fans > 0 { parts.append("\(shortCount(fans))粉丝") }
        if songCount > 0 { parts.append("\(songCount) 首") }
        if albumCount > 0 { parts.append("\(albumCount) 张专辑") }
        return parts.joined(separator: " · ")
    }

    public static func artistProgress(shown: Int, total: Int) -> String {
        "已显示 \(shown) / \(total)"
    }

    public static func artistAllLoaded(_ count: Int) -> String {
        "已全部加载 · \(count) 首"
    }

    public static func artistMoreFailed(shown: Int, total: Int) -> String {
        "已显示 \(shown) / \(total) · 刚才没取到，点重试"
    }

    public static func playlistEnd(_ count: Int) -> String {
        "已显示全部 \(count) 首 · \(squareEnd)"
    }

    public static func listCount(shown: Int, total: Int) -> String {
        shown == total ? "共 \(shown) 首" : "共 \(shown) 首（筛选后 · 全部 \(total) 首）"
    }

    public static func noMatch(_ query: String) -> String {
        "没有匹配「\(query)」的歌"
    }

    public static func locatedElsewhere(_ title: String) -> String {
        "《\(title)》不在这个列表里"
    }

    public static func chartRowLabel(rank: Int, title: String, artist: String) -> String {
        "第 \(rank) 名 \(title) \(artist)"
    }

    public static func shortCount(_ value: Int) -> String {
        if value >= 100_000_000 {
            let scaled = Double(value) / 100_000_000
            return String(format: "%.1f亿", scaled)
        }
        if value >= 10_000 {
            let scaled = Double(value) / 10_000
            return String(format: "%.1f万", scaled)
        }
        return "\(value)"
    }

    public static func neteaseBannerCaption(_ raw: String) -> String? {
        let title = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        let generic: Set<String> = ["歌单", "演出", "独家策划", "新歌", "数字专辑", "专题", "活动"]
        if generic.contains(title) { return nil }
        if title.count <= 2 { return nil }
        return title
    }
}
