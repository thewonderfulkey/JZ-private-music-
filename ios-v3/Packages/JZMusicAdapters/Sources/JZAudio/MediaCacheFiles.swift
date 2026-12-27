import Foundation
import JZCore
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
    /// v2：必须记录实际来源 identity 与后端；旧 sidecar 无此字段 → 解码失败 → 不复用（T47）。
    let schemaVersion: Int
    let title: String
    let artists: [String]
    let album: String
    let duration: TimeInterval?
    let versionClass: VersionClass
    let backend: String?
    let sourceTrackKey: String?
    let savedAt: Date

    init(recording: RecordingRef, backend: String? = nil, sourceTrackKey: String? = nil,
         savedAt: Date = Date()) {
        self.schemaVersion = StreamPolicies.playbackCacheSidecarSchema
        self.title = recording.title
        self.artists = recording.artists
        self.album = recording.album
        self.duration = recording.duration
        self.versionClass = recording.versionClass
        self.backend = backend
        self.sourceTrackKey = sourceTrackKey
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
