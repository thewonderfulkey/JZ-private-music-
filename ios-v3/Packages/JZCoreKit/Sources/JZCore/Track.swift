import Foundation

public struct TrackID: Hashable, Codable, Sendable {
    public let platform: String
    public let raw: String

    public init(platform: String, raw: String) {
        self.platform = platform
        self.raw = raw
    }

    public var key: String { "\(platform)_\(raw)" }
}

public struct TrackMeta: Codable, Equatable, Hashable, Sendable {
    public var source: String
    public var locked: [String]
    public var matchedPlatform: String?
    public var matchedID: String?
    public var score: Double
    public var coverStale: Bool
    public var coverRevision: Int

    public init(source: String = "unmatched", locked: [String] = [],
                matchedPlatform: String? = nil, matchedID: String? = nil,
                score: Double = 0, coverStale: Bool = false, coverRevision: Int = 0) {
        self.source = source
        self.locked = locked
        self.matchedPlatform = matchedPlatform
        self.matchedID = matchedID
        self.score = score
        self.coverStale = coverStale
        self.coverRevision = coverRevision
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        source = try container.decodeIfPresent(String.self, forKey: .source) ?? "unmatched"
        locked = try container.decodeIfPresent([String].self, forKey: .locked) ?? []
        matchedPlatform = try container.decodeIfPresent(String.self, forKey: .matchedPlatform)
        matchedID = try container.decodeIfPresent(String.self, forKey: .matchedID)
        score = try container.decodeIfPresent(Double.self, forKey: .score) ?? 0
        coverStale = try container.decodeIfPresent(Bool.self, forKey: .coverStale) ?? false
        coverRevision = try container.decodeIfPresent(Int.self, forKey: .coverRevision) ?? 0
    }
}

public struct OriginalInfo: Codable, Equatable, Hashable, Sendable {
    public var source: String
    public var mark: Int
    public var artist: String
    public var title: String
    public var platformID: String
    public var form: String
    public var primary: Bool

    public init(source: String = "", mark: Int = 0, artist: String = "", title: String = "",
                platformID: String = "", form: String = "unknown", primary: Bool = true) {
        self.source = source
        self.mark = mark
        self.artist = artist
        self.title = title
        self.platformID = platformID
        self.form = form
        self.primary = primary
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        source = try container.decodeIfPresent(String.self, forKey: .source) ?? ""
        mark = try container.decodeIfPresent(Int.self, forKey: .mark) ?? 0
        artist = try container.decodeIfPresent(String.self, forKey: .artist) ?? ""
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        platformID = try container.decodeIfPresent(String.self, forKey: .platformID) ?? ""
        form = try container.decodeIfPresent(String.self, forKey: .form) ?? "unknown"
        primary = try container.decodeIfPresent(Bool.self, forKey: .primary) ?? true
    }
}

public struct Track: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let platform: String
    public let platformID: String
    public let name: String
    public let singer: String
    public let album: String
    public let duration: Double
    public let picURL: String?
    public let meta: TrackMeta?
    public let original: OriginalInfo?

    public init(platform: String, platformID: String, name: String, singer: String,
                album: String, duration: Double, picURL: String? = nil,
                meta: TrackMeta? = nil, original: OriginalInfo? = nil) {
        self.platform = platform
        self.platformID = platformID
        self.name = name
        self.singer = singer
        self.album = album
        self.duration = duration
        self.picURL = picURL
        self.meta = meta
        self.original = original
    }

    public var id: TrackID { TrackID(platform: platform, raw: platformID) }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        platform = try container.decode(String.self, forKey: .platform)
        platformID = try container.decode(String.self, forKey: .platformID)
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        singer = try container.decodeIfPresent(String.self, forKey: .singer) ?? ""
        album = try container.decodeIfPresent(String.self, forKey: .album) ?? ""
        duration = try container.decodeIfPresent(Double.self, forKey: .duration) ?? 0
        picURL = try container.decodeIfPresent(String.self, forKey: .picURL)
        meta = try container.decodeIfPresent(TrackMeta.self, forKey: .meta)
        original = try container.decodeIfPresent(OriginalInfo.self, forKey: .original)
    }
}
