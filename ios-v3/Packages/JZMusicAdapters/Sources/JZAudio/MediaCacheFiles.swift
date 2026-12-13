import Foundation
import JZCore

/// 播放缓存的文件命名与侧车结构（身份 = RecordingRef，复用前由调用方复核）。
enum MediaCacheFileNames {
    static let sidecarExtension = "json"

    static func key(for track: TrackID) -> String {
        sanitized(track.key)
    }

    static func sanitized(_ raw: String) -> String {
        let mapped = raw.map { character -> Character in
            if character.isLetter || character.isNumber || "._-".contains(character) {
                return character
            }
            return "_"
        }
        let text = String(mapped)
        return text.isEmpty ? "track" : text
    }
}

struct MediaCacheSidecar: Codable, Sendable {
    let title: String
    let artists: [String]
    let album: String
    let duration: TimeInterval?
    let versionClass: VersionClass
    let savedAt: Date

    init(recording: RecordingRef, savedAt: Date = Date()) {
        self.title = recording.title
        self.artists = recording.artists
        self.album = recording.album
        self.duration = recording.duration
        self.versionClass = recording.versionClass
        self.savedAt = savedAt
    }

    var recordingRef: RecordingRef {
        RecordingRef(title: title, artists: artists, album: album,
                     duration: duration, versionClass: versionClass)
    }
}

enum MediaCacheLocation {
    static func defaultDirectory(using fileManager: FileManager) -> URL {
        let base = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return base.appendingPathComponent("Media", isDirectory: true)
    }
}
