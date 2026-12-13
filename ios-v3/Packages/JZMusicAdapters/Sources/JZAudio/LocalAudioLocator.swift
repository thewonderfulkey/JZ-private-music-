import Foundation
import JZCore
import JZDomain

/// 已下载到本地的歌：先查下载记录（TrackID → localPath），再按 `<TrackID.key>.<ext>` 兜底。
public struct LocalAudioLocator: LocalAudioLocating {
    private let musicDirectory: URL
    private let records: JSONFileStore?
    private let recordsPath: String?
    private let diagnostics: (any DiagnosticsPort)?

    public init(files: (any FileStore)? = nil,
                musicDirectory: URL? = nil,
                diagnostics: (any DiagnosticsPort)? = nil) {
        self.musicDirectory = musicDirectory ?? Self.defaultMusicDirectory()
        if let files {
            self.records = JSONFileStore(files: files)
            self.recordsPath = MigrationPaths.newFile(for: .downloadRecords)
        } else {
            self.records = nil
            self.recordsPath = nil
        }
        self.diagnostics = diagnostics
    }

    public func localURL(for track: TrackID) async -> URL? {
        if let recorded = await locateFromRecords(track) {
            return recorded
        }
        return locateByFileName(track)
    }

    private func locateFromRecords(_ track: TrackID) async -> URL? {
        guard let records, let recordsPath else { return nil }
        switch await records.load([DownloadRecord].self, from: recordsPath) {
        case .loaded(let list):
            return firstExisting(list, track: track)
        case .recoveredFromBackup(let list):
            diagnostics?.record("local-audio.records-recovered-from-backup", level: .warning)
            return firstExisting(list, track: track)
        case .empty:
            return nil
        case .unrecoverable(let failure):
            diagnostics?.record("local-audio.records-unrecoverable:\(failure)", level: .warning)
            return nil
        }
    }

    private func firstExisting(_ records: [DownloadRecord], track: TrackID) -> URL? {
        let manager = FileManager.default
        for record in records where record.song.id == track {
            guard let localPath = record.localPath, !localPath.isEmpty else { continue }
            let url = URL(fileURLWithPath: localPath)
            guard manager.fileExists(atPath: url.path) else { continue }
            guard isInsideMusicDirectory(url) else { continue }
            return url
        }
        return nil
    }

    private func locateByFileName(_ track: TrackID) -> URL? {
        let manager = FileManager.default
        let key = track.key
        for container in AudioContainer.allCases where StreamPolicies.playableContainers.contains(container) {
            let candidate = musicDirectory.appendingPathComponent("\(key).\(container.fileExtension)")
            if manager.fileExists(atPath: candidate.path) { return candidate }
        }
        guard let files = directoryContents() else { return nil }
        for file in files where AudioFileExtensions.isPlayable(extension: file.pathExtension) {
            if file.deletingPathExtension().lastPathComponent.caseInsensitiveCompare(key) == .orderedSame {
                return file
            }
        }
        return nil
    }

    private func directoryContents() -> [URL]? {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: musicDirectory.path, isDirectory: &isDirectory),
              isDirectory.boolValue else { return nil }
        do {
            return try FileManager.default.contentsOfDirectory(
                at: musicDirectory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
        } catch {
            diagnostics?.record("local-audio.directory-read-failed", level: .warning)
            return nil
        }
    }

    private func isInsideMusicDirectory(_ url: URL) -> Bool {
        let root = musicDirectory.standardizedFileURL.path
        let path = url.standardizedFileURL.path
        let prefix = root.hasSuffix("/") ? root : root + "/"
        return path == root || path.hasPrefix(prefix)
    }

    private static func defaultMusicDirectory() -> URL {
        let manager = FileManager.default
        let documents = manager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        return documents.appendingPathComponent(Self.relativeMusicPath, isDirectory: true)
    }

    private static var relativeMusicPath: String {
        let legacy = LegacyLayout.downloadMusicDir
        let prefix = "Documents/"
        if legacy.hasPrefix(prefix) {
            return String(legacy.dropFirst(prefix.count))
        }
        return legacy
    }
}
