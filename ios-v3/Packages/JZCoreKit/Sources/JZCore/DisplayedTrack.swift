import Foundation

public struct DisplayedTrack: Identifiable, Codable, Equatable, Hashable, Sendable {
    public let id: TrackID
    public let title: String
    public let artists: [String]
    public let album: String
    public let duration: TimeInterval
    public let coverURL: String?
    public let platform: MusicPlatform

    public init(id: TrackID, title: String, artists: [String], album: String,
                duration: TimeInterval, coverURL: String?, platform: MusicPlatform) {
        self.id = id
        self.title = title
        self.artists = artists
        self.album = album
        self.duration = duration
        self.coverURL = coverURL
        self.platform = platform
    }

    public var recordingRef: RecordingRef {
        RecordingRef(title: title, artists: artists, album: album, duration: duration)
    }

    public var artistLine: String {
        artists.isEmpty ? "未知歌手" : artists.joined(separator: "/")
    }

    public var versionClass: VersionClass {
        IdentityEngine.classifyVersion(title, album: album)
    }
}
