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

/// S1 已实现 section 的载荷（S2 追加 banner/myPlaylists/neteaseHot/bilibiliChart）。
/// 缓存 JSON 形状固定为 `{"kind":"<section>","payload":{...}}`（可读、可版本化、便于证据脚本数条目）。
public enum DiscoverSectionContent: Equatable, Sendable {
    case artists(ArtistPage)
    case recentPlays([DisplayedTrack])
    case newReleases([DiscoverRelease])
    case kuwoHot(KuwoChartPage)
    case playlistSquare(PlaylistSquarePage)

    public var sectionID: DiscoverSectionID {
        switch self {
        case .artists: return .artists
        case .recentPlays: return .recentPlays
        case .newReleases: return .newReleases
        case .kuwoHot: return .kuwoHot
        case .playlistSquare: return .playlistSquare
        }
    }

    public var kind: String { sectionID.rawValue }

    public var isEmpty: Bool {
        switch self {
        case .artists(let page): return page.items.isEmpty
        case .recentPlays(let tracks): return tracks.isEmpty
        case .newReleases(let releases): return releases.isEmpty
        case .kuwoHot(let page): return page.songs.isEmpty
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
        let artists: ArtistPage?
        let recentPlays: [DisplayedTrack]?
        let newReleases: [DiscoverRelease]?
        let kuwoHot: KuwoChartPage?
        let playlistSquare: PlaylistSquarePage?
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try container.decode(String.self, forKey: .kind)
        let payload = try container.decode(AnyPayload.self, forKey: .payload)
        switch kind {
        case DiscoverSectionID.artists.rawValue:
            guard let value = payload.artists else { throw DecodingError.dataCorruptedError(
                forKey: .payload, in: container, debugDescription: "artists payload missing") }
            self = .artists(value)
        case DiscoverSectionID.recentPlays.rawValue:
            guard let value = payload.recentPlays else { throw DecodingError.dataCorruptedError(
                forKey: .payload, in: container, debugDescription: "recentPlays payload missing") }
            self = .recentPlays(value)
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
        case .artists(let page):
            try container.encode(AnyPayload(artists: page, recentPlays: nil, newReleases: nil,
                                            kuwoHot: nil, playlistSquare: nil), forKey: .payload)
        case .recentPlays(let tracks):
            try container.encode(AnyPayload(artists: nil, recentPlays: tracks, newReleases: nil,
                                            kuwoHot: nil, playlistSquare: nil), forKey: .payload)
        case .newReleases(let releases):
            try container.encode(AnyPayload(artists: nil, recentPlays: nil, newReleases: releases,
                                            kuwoHot: nil, playlistSquare: nil), forKey: .payload)
        case .kuwoHot(let page):
            try container.encode(AnyPayload(artists: nil, recentPlays: nil, newReleases: nil,
                                            kuwoHot: page, playlistSquare: nil), forKey: .payload)
        case .playlistSquare(let page):
            try container.encode(AnyPayload(artists: nil, recentPlays: nil, newReleases: nil,
                                            kuwoHot: nil, playlistSquare: page), forKey: .payload)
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

public struct DiscoverFeedSnapshot: Equatable, Sendable {
    public let sections: [DiscoverSectionSnapshot]

    public init(sections: [DiscoverSectionSnapshot]) {
        self.sections = sections
    }

    /// 只保留策略表判为可见的 section（`.hidden` 不进 Feature 层：FR-HOME-014）。
    public var visibleSections: [DiscoverSectionSnapshot] {
        sections.filter { $0.display != .hidden }
    }

    public static let empty = DiscoverFeedSnapshot(sections: [])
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
