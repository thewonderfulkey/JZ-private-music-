import Foundation
import JZCore

public enum DataCategory: String, CaseIterable, Codable, Sendable {
    case favorites
    case recentPlays
    case searchHistory
    case recognizeHistory
    case importedPlaylists
    case downloadRecords
    case settings
    case companions
    case playbackCache

    public var isMustKeep: Bool { self != .playbackCache }
}

public struct PlaylistSnapshot: Codable, Equatable, Sendable {
    public var platform: String
    public var sourceID: String
    public var name: String
    public var creator: String
    public var cover: String?
    public var songs: [Track]
    public var importedAt: Double

    public init(platform: String, sourceID: String, name: String, creator: String,
                cover: String?, songs: [Track], importedAt: Double) {
        self.platform = platform
        self.sourceID = sourceID
        self.name = name
        self.creator = creator
        self.cover = cover
        self.songs = songs
        self.importedAt = importedAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        platform = try container.decodeIfPresent(String.self, forKey: .platform) ?? ""
        sourceID = try container.decodeIfPresent(String.self, forKey: .sourceID) ?? ""
        name = try container.decodeIfPresent(String.self, forKey: .name) ?? ""
        creator = try container.decodeIfPresent(String.self, forKey: .creator) ?? ""
        cover = try container.decodeIfPresent(String.self, forKey: .cover)
        songs = try container.decodeIfPresent([Track].self, forKey: .songs) ?? []
        importedAt = try container.decodeIfPresent(Double.self, forKey: .importedAt) ?? 0
    }
}

public struct SongFileTruth: Codable, Equatable, Sendable {
    public var title: String
    public var artist: String
    public var album: String
    public var cover: String
    public var lyrics: String
    public var hasCoverSidecar: Bool
    public var hasLyricsSidecar: Bool
    public var unsupported: Bool
    public var note: String?

    public init(title: String = "empty", artist: String = "empty", album: String = "empty",
                cover: String = "empty", lyrics: String = "empty", hasCoverSidecar: Bool = false,
                hasLyricsSidecar: Bool = false, unsupported: Bool = false, note: String? = nil) {
        self.title = title
        self.artist = artist
        self.album = album
        self.cover = cover
        self.lyrics = lyrics
        self.hasCoverSidecar = hasCoverSidecar
        self.hasLyricsSidecar = hasLyricsSidecar
        self.unsupported = unsupported
        self.note = note
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? "empty"
        artist = try container.decodeIfPresent(String.self, forKey: .artist) ?? "empty"
        album = try container.decodeIfPresent(String.self, forKey: .album) ?? "empty"
        cover = try container.decodeIfPresent(String.self, forKey: .cover) ?? "empty"
        lyrics = try container.decodeIfPresent(String.self, forKey: .lyrics) ?? "empty"
        hasCoverSidecar = try container.decodeIfPresent(Bool.self, forKey: .hasCoverSidecar) ?? false
        hasLyricsSidecar = try container.decodeIfPresent(Bool.self, forKey: .hasLyricsSidecar) ?? false
        unsupported = try container.decodeIfPresent(Bool.self, forKey: .unsupported) ?? false
        note = try container.decodeIfPresent(String.self, forKey: .note)
    }
}

public struct DownloadRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var song: Track
    public var streamURL: String
    public var backendName: String
    public var quality: String
    public var fileName: String
    public var localPath: String?
    public var status: String
    public var progress: Double
    public var receivedBytes: Int64
    public var totalBytes: Int64
    public var expectedBytes: Int64?
    public var createdAt: Date
    public var finishedAt: Date?
    public var errorMessage: String?
    public var actualNote: String?
    public var companionsNote: String?
    public var origin: String?
    public var contentHash: String?
    public var companionState: String?
    public var companionAttempts: Int?
    public var companionNextAt: Date?
    public var companionReason: String?
    public var matchSuggest: Track?
    public var fileTruth: SongFileTruth?
    public var fileMissing: Bool?
    public var matchedName: String?
    public var matchedSinger: String?
    public var matchedPlatformID: String?
    public var matchedDurationSec: Double?
    public var fileDurationSec: Double?
    public var displayTrack: DisplayedTrack?
    public var actualQualityRaw: String?
    public var containerRaw: String?
    public var confirmedLower: Bool?

    public init(id: UUID, song: Track, streamURL: String, backendName: String, quality: String,
                fileName: String, localPath: String?, status: String, progress: Double,
                receivedBytes: Int64, totalBytes: Int64, expectedBytes: Int64? = nil,
                createdAt: Date, finishedAt: Date? = nil, errorMessage: String? = nil,
                actualNote: String? = nil, companionsNote: String? = nil, origin: String? = nil,
                contentHash: String? = nil, companionState: String? = nil,
                companionAttempts: Int? = nil, companionNextAt: Date? = nil,
                companionReason: String? = nil, matchSuggest: Track? = nil,
                fileTruth: SongFileTruth? = nil, fileMissing: Bool? = nil,
                matchedName: String? = nil, matchedSinger: String? = nil,
                matchedPlatformID: String? = nil, matchedDurationSec: Double? = nil,
                fileDurationSec: Double? = nil,
                displayTrack: DisplayedTrack? = nil, actualQualityRaw: String? = nil,
                containerRaw: String? = nil, confirmedLower: Bool? = nil) {
        self.id = id
        self.song = song
        self.streamURL = streamURL
        self.backendName = backendName
        self.quality = quality
        self.fileName = fileName
        self.localPath = localPath
        self.status = status
        self.progress = progress
        self.receivedBytes = receivedBytes
        self.totalBytes = totalBytes
        self.expectedBytes = expectedBytes
        self.createdAt = createdAt
        self.finishedAt = finishedAt
        self.errorMessage = errorMessage
        self.actualNote = actualNote
        self.companionsNote = companionsNote
        self.origin = origin
        self.contentHash = contentHash
        self.companionState = companionState
        self.companionAttempts = companionAttempts
        self.companionNextAt = companionNextAt
        self.companionReason = companionReason
        self.matchSuggest = matchSuggest
        self.fileTruth = fileTruth
        self.fileMissing = fileMissing
        self.matchedName = matchedName
        self.matchedSinger = matchedSinger
        self.matchedPlatformID = matchedPlatformID
        self.matchedDurationSec = matchedDurationSec
        self.fileDurationSec = fileDurationSec
        self.displayTrack = displayTrack
        self.actualQualityRaw = actualQualityRaw
        self.containerRaw = containerRaw
        self.confirmedLower = confirmedLower
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        song = try container.decode(Track.self, forKey: .song)
        streamURL = try container.decodeIfPresent(String.self, forKey: .streamURL) ?? ""
        backendName = try container.decodeIfPresent(String.self, forKey: .backendName) ?? ""
        quality = try container.decodeIfPresent(String.self, forKey: .quality) ?? "320k"
        fileName = try container.decodeIfPresent(String.self, forKey: .fileName) ?? ""
        localPath = try container.decodeIfPresent(String.self, forKey: .localPath)
        status = try container.decodeIfPresent(String.self, forKey: .status) ?? "pending"
        progress = try container.decodeIfPresent(Double.self, forKey: .progress) ?? 0
        receivedBytes = try container.decodeIfPresent(Int64.self, forKey: .receivedBytes) ?? 0
        totalBytes = try container.decodeIfPresent(Int64.self, forKey: .totalBytes) ?? 0
        expectedBytes = try container.decodeIfPresent(Int64.self, forKey: .expectedBytes)
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt)
            ?? Date(timeIntervalSinceReferenceDate: 0)
        finishedAt = try container.decodeIfPresent(Date.self, forKey: .finishedAt)
        errorMessage = try container.decodeIfPresent(String.self, forKey: .errorMessage)
        actualNote = try container.decodeIfPresent(String.self, forKey: .actualNote)
        companionsNote = try container.decodeIfPresent(String.self, forKey: .companionsNote)
        origin = try container.decodeIfPresent(String.self, forKey: .origin)
        contentHash = try container.decodeIfPresent(String.self, forKey: .contentHash)
        companionState = try container.decodeIfPresent(String.self, forKey: .companionState)
        companionAttempts = try container.decodeIfPresent(Int.self, forKey: .companionAttempts)
        companionNextAt = try container.decodeIfPresent(Date.self, forKey: .companionNextAt)
        companionReason = try container.decodeIfPresent(String.self, forKey: .companionReason)
        matchSuggest = try container.decodeIfPresent(Track.self, forKey: .matchSuggest)
        fileTruth = try container.decodeIfPresent(SongFileTruth.self, forKey: .fileTruth)
        fileMissing = try container.decodeIfPresent(Bool.self, forKey: .fileMissing)
        matchedName = try container.decodeIfPresent(String.self, forKey: .matchedName)
        matchedSinger = try container.decodeIfPresent(String.self, forKey: .matchedSinger)
        matchedPlatformID = try container.decodeIfPresent(String.self, forKey: .matchedPlatformID)
        matchedDurationSec = try container.decodeIfPresent(Double.self, forKey: .matchedDurationSec)
        fileDurationSec = try container.decodeIfPresent(Double.self, forKey: .fileDurationSec)
        displayTrack = try container.decodeIfPresent(DisplayedTrack.self, forKey: .displayTrack)
        actualQualityRaw = try container.decodeIfPresent(String.self, forKey: .actualQualityRaw)
        containerRaw = try container.decodeIfPresent(String.self, forKey: .containerRaw)
        confirmedLower = try container.decodeIfPresent(Bool.self, forKey: .confirmedLower)
    }
}

public struct SearchHistoryItem: Codable, Equatable, Sendable {
    public var id: UUID
    public var keyword: String
    public var createdAt: Date

    public init(id: UUID = UUID(), keyword: String, createdAt: Date = Date()) {
        self.id = id
        self.keyword = keyword
        self.createdAt = createdAt
    }
}
