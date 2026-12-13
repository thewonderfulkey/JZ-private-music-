import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import JZCore
import JZDomain

/// 播放缓存：整首落盘 + 身份侧车 + LRU 淘汰（FR-PLAY-011）。只有这一份实现。
public actor MediaCacheLive: MediaCachePort {
    private let settings: SettingsStore
    private let diagnostics: (any DiagnosticsPort)?
    private let fileManager: FileManager
    private let directory: URL

    public init(settings: SettingsStore,
                directory: URL? = nil,
                diagnostics: (any DiagnosticsPort)? = nil,
                fileManager: FileManager = .default) {
        self.settings = settings
        self.diagnostics = diagnostics
        self.fileManager = fileManager
        self.directory = directory ?? MediaCacheLocation.defaultDirectory(using: fileManager)
    }

    public func cachedURL(for track: TrackID) async -> URL? {
        let key = MediaCacheFileNames.key(for: track)
        guard let audio = locateAudio(forKey: key), sidecarExists(forKey: key) else { return nil }
        touch(audio)
        return audio
    }

    public func cachedIdentity(for track: TrackID) async -> RecordingRef? {
        let key = MediaCacheFileNames.key(for: track)
        guard locateAudio(forKey: key) != nil else { return nil }
        return sidecar(forKey: key)?.recordingRef
    }

    public func store(_ audio: ResolvedAudio, for target: PlaybackTarget) async {
        guard audio.origin != .playbackCache else { return }
        let key = MediaCacheFileNames.key(for: target.trackID)
        let fileName = "\(key).\(audio.facts.container.fileExtension)"
        do {
            try ensureDirectory()
            let destination = directory.appendingPathComponent(fileName)
            try await transfer(from: audio.url, to: destination)
            try writeSidecar(MediaCacheSidecar(recording: target.seed.recordingRef), forKey: key)
            removeStaleAudio(forKey: key, keeping: destination)
            await evictIfNeeded()
        } catch {
            diagnostics?.record("media-cache.store-failed:\(error)", level: .warning)
        }
    }

    public func evictIfNeeded() async {
        guard fileManager.fileExists(atPath: directory.path) else { return }
        guard let files = directoryContents() else { return }

        var audioEntries: [(url: URL, key: String, modified: Date)] = []
        var sidecarKeys = Set<String>()
        for file in files {
            let key = file.deletingPathExtension().lastPathComponent
            if file.pathExtension.lowercased() == MediaCacheFileNames.sidecarExtension {
                sidecarKeys.insert(key)
            } else if AudioFileExtensions.isPlayable(extension: file.pathExtension) {
                audioEntries.append((file, key, modificationDate(of: file)))
            }
        }

        let audioKeys = Set(audioEntries.map(\.key))
        for key in sidecarKeys where !audioKeys.contains(key) {
            remove(sidecarURL(forKey: key), reason: "media-cache.orphan-sidecar")
        }

        audioEntries.sort { lhs, rhs in
            if lhs.modified != rhs.modified { return lhs.modified > rhs.modified }
            return lhs.key < rhs.key
        }

        var kept = Set<String>()
        for entry in audioEntries where sidecarKeys.contains(entry.key) {
            if kept.contains(entry.key) {
                remove(entry.url, reason: "media-cache.duplicate-audio")
                continue
            }
            if kept.count < cacheLimit() {
                kept.insert(entry.key)
            } else {
                remove(entry.url, reason: "media-cache.evicted")
                remove(sidecarURL(forKey: entry.key), reason: "media-cache.evicted-sidecar")
                diagnostics?.record("media-cache.evicted:\(entry.key)", level: .info)
            }
        }

        for entry in audioEntries where !sidecarKeys.contains(entry.key) {
            remove(entry.url, reason: "media-cache.orphan-audio")
        }
    }

    public func clear() async {
        guard fileManager.fileExists(atPath: directory.path) else { return }
        guard let files = directoryContents() else { return }
        for file in files {
            remove(file, reason: "media-cache.clear-failed")
        }
    }

    // MARK: - 落盘

    private func ensureDirectory() throws(AppFailure) {
        if fileManager.fileExists(atPath: directory.path) { return }
        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        } catch {
            throw AppFailure.unknown("media-cache-directory")
        }
    }

    private func transfer(from source: URL, to destination: URL) async throws(AppFailure) {
        if fileManager.fileExists(atPath: destination.path) {
            do {
                try fileManager.removeItem(at: destination)
            } catch {
                throw AppFailure.unknown("media-cache-replace")
            }
        }
        if source.isFileURL {
            do {
                try fileManager.copyItem(at: source, to: destination)
            } catch {
                throw AppFailure.unknown("media-cache-copy")
            }
            return
        }
        let temporary: URL
        do {
            (temporary, _) = try await URLSession.shared.download(from: source)
        } catch {
            throw AppFailure.unknown("media-cache-download")
        }
        do {
            try fileManager.moveItem(at: temporary, to: destination)
        } catch {
            do {
                try fileManager.copyItem(at: temporary, to: destination)
            } catch {
                throw AppFailure.unknown("media-cache-move")
            }
            remove(temporary, reason: "media-cache-temp-remove-failed")
        }
    }

    private func writeSidecar(_ sidecar: MediaCacheSidecar, forKey key: String) throws(AppFailure) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data: Data
        do {
            data = try encoder.encode(sidecar)
        } catch {
            throw AppFailure.unknown("media-cache-sidecar-encode")
        }
        do {
            try data.write(to: sidecarURL(forKey: key), options: .atomic)
        } catch {
            throw AppFailure.unknown("media-cache-sidecar-write")
        }
    }

    // MARK: - 查询

    private func locateAudio(forKey key: String) -> URL? {
        for container in AudioContainer.allCases where StreamPolicies.playableContainers.contains(container) {
            let url = directory.appendingPathComponent("\(key).\(container.fileExtension)")
            if fileManager.fileExists(atPath: url.path) { return url }
        }
        return nil
    }

    private func sidecarExists(forKey key: String) -> Bool {
        fileManager.fileExists(atPath: sidecarURL(forKey: key).path)
    }

    private func sidecar(forKey key: String) -> MediaCacheSidecar? {
        let data: Data
        do {
            data = try Data(contentsOf: sidecarURL(forKey: key))
        } catch {
            diagnostics?.record("media-cache.sidecar-read-failed", level: .warning)
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            return try decoder.decode(MediaCacheSidecar.self, from: data)
        } catch {
            diagnostics?.record("media-cache.sidecar-decode-failed", level: .warning)
            return nil
        }
    }

    private func sidecarURL(forKey key: String) -> URL {
        directory.appendingPathComponent("\(key).\(MediaCacheFileNames.sidecarExtension)")
    }

    private func cacheLimit() -> Int {
        let configured = settings.int(.playbackCacheLimit)
        let range = SettingsPolicies.playbackCacheLimitRange
        return min(max(configured, range.lowerBound), range.upperBound)
    }

    // MARK: - 维护

    private func removeStaleAudio(forKey key: String, keeping destination: URL) {
        for container in AudioContainer.allCases where StreamPolicies.playableContainers.contains(container) {
            let url = directory.appendingPathComponent("\(key).\(container.fileExtension)")
            if url.standardizedFileURL != destination.standardizedFileURL,
               fileManager.fileExists(atPath: url.path) {
                remove(url, reason: "media-cache.stale-removed")
            }
        }
    }

    private func touch(_ url: URL) {
        do {
            try fileManager.setAttributes([.modificationDate: Date()], ofItemAtPath: url.path)
        } catch {
            diagnostics?.record("media-cache.touch-failed", level: .warning)
        }
    }

    private func directoryContents() -> [URL]? {
        do {
            return try fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.contentModificationDateKey],
                options: [.skipsHiddenFiles]
            )
        } catch {
            diagnostics?.record("media-cache.list-failed", level: .warning)
            return nil
        }
    }

    private func modificationDate(of url: URL) -> Date {
        do {
            let values = try url.resourceValues(forKeys: [.contentModificationDateKey])
            return values.contentModificationDate ?? Date.distantPast
        } catch {
            diagnostics?.record("media-cache.mtime-failed", level: .warning)
            return Date.distantPast
        }
    }

    private func remove(_ url: URL, reason: String) {
        do {
            try fileManager.removeItem(at: url)
        } catch {
            diagnostics?.record(reason, level: .warning)
        }
    }
}
