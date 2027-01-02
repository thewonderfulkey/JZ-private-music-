import Foundation
import JZCore

/// 一条收藏：存展示快照（FR-FAV-007），不存 id 后实时解析。
public struct FavoriteEntry: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let track: DisplayedTrack
    public let addedAt: Date

    public var id: TrackID { track.id }

    public init(track: DisplayedTrack, addedAt: Date = Date()) {
        self.track = track
        self.addedAt = addedAt
    }
}

/// 收藏的只读投影：任何心形 / 列表都读同一份（FR-FAV-001 单一状态源）。
public struct FavoriteState: Equatable, Sendable {
    public let ids: Set<TrackID>
    public let revision: Int

    public init(ids: Set<TrackID>, revision: Int = 0) {
        self.ids = ids
        self.revision = revision
    }

    public static let empty = FavoriteState(ids: [])

    public func contains(_ id: TrackID) -> Bool { ids.contains(id) }
}

public protocol FavoriteReading: Sendable {
    func favorites() async -> [FavoriteEntry]
    func favoriteState() async -> FavoriteState
    /// 订阅后先发一次当前状态，之后每次变化再发一次。
    func favoriteChanges() async -> AsyncStream<FavoriteState>
}

public protocol FavoriteWriting: Sendable {
    func addFavorite(_ track: DisplayedTrack) async
    func removeFavorite(_ id: TrackID) async
    /// 返回操作后是否已收藏。
    @discardableResult
    func toggleFavorite(_ track: DisplayedTrack) async -> Bool
}

public typealias FavoriteStoring = FavoriteReading & FavoriteWriting

public protocol RecentPlayRecording: Sendable {
    func recordPlay(_ track: DisplayedTrack) async
    func recentPlays() async -> [DisplayedTrack]
    func clearRecentPlays() async
}

public protocol RecognizeHistoryRecording: Sendable {
    func recordRecognized(_ track: DisplayedTrack) async
    func recognizeHistory() async -> [DisplayedTrack]
    func clearRecognizeHistory() async
}

/// 一条带日期的搜索历史（M7-S2 心动搜索通道的时间信号；`Data/SearchHistory.json` 载荷，
/// 唯一写入口仍是 `LibraryStore`）。
public struct SearchHistoryEntry: Codable, Equatable, Sendable {
    public let keyword: String
    public let recordedAt: Date

    public init(keyword: String, recordedAt: Date) {
        self.keyword = keyword
        self.recordedAt = recordedAt
    }
}

/// 心动搜索信号读取口（窄端口；`LibraryStore` 唯一实现）。
public protocol SearchHistoryEntryReading: Sendable {
    func searchHistoryEntries() async -> [SearchHistoryEntry]
}

/// 收藏 / 最近 / 识曲历史的纯规则：去重键统一用 `TrackID`，顺序统一「最新在前」。
public enum LibraryRules {
    public static func upsertFavorite(_ entries: [FavoriteEntry], with track: DisplayedTrack,
                                      at date: Date = Date()) -> [FavoriteEntry] {
        // T124（第二轮）：同 TrackID 或同一录音（含跨语言歌手别名）都算已有；不同版本/不同歌手保留。
        // 先用轻量标题串做性能前置筛（不是身份判定；最终由唯一身份引擎决定），避免 2000 首收藏时
        // 对每条都重算版本类/跨语言别名。
        let ref = track.recordingRef
        let titleProbe = Self.favoriteTitleProbe(track.title)
        let next = entries.filter { entry in
            guard entry.track.id != track.id else { return false }
            guard Self.favoriteTitleProbe(entry.track.title) == titleProbe else { return true }
            return !IdentityEngine.sameRecordingExactTitle(entry.track.recordingRef, ref)
        }
        var out = next
        out.insert(FavoriteEntry(track: track, addedAt: date), at: 0)
        return Array(out.prefix(LibraryLimits.favorites))
    }

    /// 读盘降级：旧的重复收藏按唯一身份引擎折叠（保留列表顺序第一条=最新），不静默丢不同版本。
    /// 先按轻量标题串分桶，只在同桶里做歌手别名/版本比较。
    public static func dedupedFavorites(_ entries: [FavoriteEntry]) -> [FavoriteEntry] {
        var kept: [FavoriteEntry] = []
        var seenIDs = Set<TrackID>()
        var byTitle: [String: [RecordingRef]] = [:]
        for entry in entries {
            guard seenIDs.insert(entry.track.id).inserted else { continue }
            let ref = entry.track.recordingRef
            let key = Self.favoriteTitleProbe(entry.track.title)
            if let bucket = byTitle[key],
               bucket.contains(where: { IdentityEngine.sameRecordingExactTitle($0, ref) }) {
                continue
            }
            kept.append(entry)
            byTitle[key, default: []].append(ref)
        }
        return kept
    }

    public static func removingFavorite(_ entries: [FavoriteEntry], id: TrackID) -> [FavoriteEntry] {
        entries.filter { $0.track.id != id }
    }

    public static func removingFavorite(_ entries: [FavoriteEntry],
                                        matching track: DisplayedTrack) -> [FavoriteEntry] {
        let ref = track.recordingRef
        let titleProbe = Self.favoriteTitleProbe(track.title)
        return entries.filter { entry in
            guard entry.track.id != track.id else { return false }
            guard Self.favoriteTitleProbe(entry.track.title) == titleProbe else { return true }
            return !IdentityEngine.sameRecordingExactTitle(entry.track.recordingRef, ref)
        }
    }

    /// 收藏去重的性能前置筛：只做繁简/大小写/标点空白折叠；真正的同录音判定仍由 IdentityEngine 完成。
    private static func favoriteTitleProbe(_ title: String) -> String {
        TextFold.toSimplified(title).lowercased().filter { $0.isLetter || $0.isNumber }
    }

    public static func mergedRecent(_ plays: [DisplayedTrack],
                                    adding track: DisplayedTrack) -> [DisplayedTrack] {
        deduped(plays, limit: LibraryLimits.recentPlays, adding: track)
    }

    public static func insertingRecognized(_ entries: [DisplayedTrack],
                                           track: DisplayedTrack) -> [DisplayedTrack] {
        deduped(entries, limit: LibraryLimits.recognizeHistory, adding: track)
    }

    public static func deduped(_ tracks: [DisplayedTrack], limit: Int,
                               adding track: DisplayedTrack? = nil) -> [DisplayedTrack] {
        var next = tracks
        if let track {
            next.removeAll { $0.id == track.id }
            next.insert(track, at: 0)
        }
        var seen = Set<TrackID>()
        var unique: [DisplayedTrack] = []
        for item in next where seen.insert(item.id).inserted {
            unique.append(item)
        }
        return Array(unique.prefix(limit))
    }

    // MARK: - 搜索历史（带日期；旧 `[String]` 兼容回填，M7-S2）

    /// 写入一条搜索：大小写不敏感去重、最新在前、不超过 `SearchPagingPolicy.historyLimit`。
    public static func upsertSearchHistory(_ entries: [SearchHistoryEntry],
                                           keyword: String, at date: Date) -> [SearchHistoryEntry] {
        var next = entries.filter { $0.keyword.caseInsensitiveCompare(keyword) != .orderedSame }
        next.insert(SearchHistoryEntry(keyword: keyword, recordedAt: date), at: 0)
        return Array(next.prefix(SearchPagingPolicy.historyLimit))
    }

    /// 旧 `[String]` 载荷没有日期：按列表序回填（最新 = `now`，越旧每项 -`searchBackfillStepDays` 天，
    /// 封顶 `searchBackfillMaxDays` 天；旧 `LibraryStore.backfillMissingDates` 口径，计划 §8.6）。
    public static func backfilledSearchHistory(_ keywords: [String],
                                               now: Date) -> [SearchHistoryEntry] {
        keywords.enumerated().map { index, keyword in
            let elapsedDays = min(Double(index) * HeartbeatPolicies.searchBackfillStepDays,
                                  HeartbeatPolicies.searchBackfillMaxDays)
            let recordedAt = now.addingTimeInterval(-elapsedDays * HeartbeatPolicies.secondsPerDay)
            return SearchHistoryEntry(keyword: keyword, recordedAt: recordedAt)
        }
    }
}
