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

/// 收藏 / 最近 / 识曲历史的纯规则：去重键统一用 `TrackID`，顺序统一「最新在前」。
public enum LibraryRules {
    public static func upsertFavorite(_ entries: [FavoriteEntry], with track: DisplayedTrack,
                                      at date: Date = Date()) -> [FavoriteEntry] {
        var next = entries.filter { $0.track.id != track.id }
        next.insert(FavoriteEntry(track: track, addedAt: date), at: 0)
        return Array(next.prefix(LibraryLimits.favorites))
    }

    public static func removingFavorite(_ entries: [FavoriteEntry], id: TrackID) -> [FavoriteEntry] {
        entries.filter { $0.track.id != id }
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
}
