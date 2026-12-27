import Foundation
import JZCore

public struct SearchRequest: Equatable, Sendable {
    public let text: String
    public let scope: SearchScope
    public let page: Int
    public let limit: Int
    /// 是否把关键词写进用户搜索历史：**用户主动搜索=true（默认）；自动补搜/榜单种子解析=false**（S2 E7）。
    public let recordHistory: Bool

    public init(text: String, scope: SearchScope = .all, page: Int = 1,
                limit: Int = SearchPagingPolicy.pageSize, recordHistory: Bool = true) {
        self.text = text
        self.scope = scope
        self.page = page
        self.limit = limit
        self.recordHistory = recordHistory
    }

    public var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public struct SearchCandidate: Equatable, Sendable {
    public let platform: MusicPlatform
    public let platformID: String
    public let title: String
    public let artists: [String]
    public let album: String
    public let duration: TimeInterval
    public let coverURL: String?
    public let platformRank: Int
    public let platformScore: Double?

    public init(platform: MusicPlatform, platformID: String, title: String,
                artists: [String], album: String, duration: TimeInterval,
                coverURL: String?, platformRank: Int, platformScore: Double? = nil) {
        self.platform = platform
        self.platformID = platformID
        self.title = title
        self.artists = artists
        self.album = album
        self.duration = duration
        self.coverURL = coverURL
        self.platformRank = platformRank
        self.platformScore = platformScore
    }

    public var displayedTrack: DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: platform.rawValue, raw: platformID),
                       title: title, artists: artists, album: album,
                       duration: duration, coverURL: coverURL, platform: platform)
    }
}

public struct PlatformCapabilities: Equatable, Sendable {
    public let supportsTitleSearch: Bool
    public let supportsArtistSearch: Bool
    public let supportsAlbumSearch: Bool

    public init(supportsTitleSearch: Bool = true, supportsArtistSearch: Bool = true,
                supportsAlbumSearch: Bool = true) {
        self.supportsTitleSearch = supportsTitleSearch
        self.supportsArtistSearch = supportsArtistSearch
        self.supportsAlbumSearch = supportsAlbumSearch
    }
}

public struct PlatformSearchResult: Equatable, Sendable {
    public let platform: MusicPlatform
    public let candidates: [SearchCandidate]
    public let failure: AppFailure?
    public let elapsed: Duration

    public init(platform: MusicPlatform, candidates: [SearchCandidate],
                failure: AppFailure?, elapsed: Duration) {
        self.platform = platform
        self.candidates = candidates
        self.failure = failure
        self.elapsed = elapsed
    }
}

public struct PlatformStatus: Equatable, Sendable {
    public let platform: MusicPlatform
    public let resultCount: Int?
    public let failure: AppFailure?
    public let elapsed: Duration

    public init(platform: MusicPlatform, resultCount: Int?, failure: AppFailure?, elapsed: Duration) {
        self.platform = platform
        self.resultCount = resultCount
        self.failure = failure
        self.elapsed = elapsed
    }
}

public struct SearchOutcome: Equatable, Sendable {
    public let request: SearchRequest
    public let songs: [DisplayedTrack]
    public let platformStatus: [PlatformStatus]
    public let mergedCount: Int
    public let dedupedCount: Int
    public let hasMore: Bool
    public let alternates: [TrackID: [DisplayedTrack]]
    /// 展示用跨源封面回填（T42；只给缺封面的行；不改 `songs` 里的记录）。
    public let displayCoverURLs: [TrackID: String]

    public init(request: SearchRequest, songs: [DisplayedTrack],
                platformStatus: [PlatformStatus], mergedCount: Int,
                dedupedCount: Int, hasMore: Bool,
                alternates: [TrackID: [DisplayedTrack]] = [:],
                displayCoverURLs: [TrackID: String] = [:]) {
        self.request = request
        self.songs = songs
        self.platformStatus = platformStatus
        self.mergedCount = mergedCount
        self.dedupedCount = dedupedCount
        self.hasMore = hasMore
        self.alternates = alternates
        self.displayCoverURLs = displayCoverURLs
    }

    public var failedPlatforms: [PlatformStatus] {
        platformStatus.filter { $0.failure != nil }
    }
}

public struct Suggestion: Identifiable, Equatable, Sendable {
    public let id: String
    public let text: String
    public let platform: MusicPlatform
    /// 歌手副行（旧版建议项标题下的小字；缺省空串，兼容只传 title/platform 的旧调用与测试）。
    public let artistLine: String

    public init(text: String, platform: MusicPlatform, artistLine: String = "") {
        self.id = "\(platform.rawValue)_\(text)"
        self.text = text
        self.platform = platform
        self.artistLine = artistLine
    }

    /// 建议项副行：显示歌手，歌名已含歌手时留空（规则唯一源 `SearchSuggestionPolicy`）。
    public var subtitle: String {
        SearchSuggestionPolicy.subtitle(title: text, artistLine: artistLine)
    }
}

public protocol SearchAdapting: Sendable {
    var platform: MusicPlatform { get }
    var capabilities: PlatformCapabilities { get }
    func search(_ request: SearchRequest, before deadline: Deadline) async -> PlatformSearchResult
}

public protocol SearchServing: Sendable {
    func search(_ request: SearchRequest) async -> SearchOutcome
    func suggest(_ prefix: String) async -> [Suggestion]
}

public protocol SearchHistoryRecording: Sendable {
    func recordSearch(_ keyword: String) async
    func searchHistory() async -> [String]
    func clearSearchHistory() async
}
