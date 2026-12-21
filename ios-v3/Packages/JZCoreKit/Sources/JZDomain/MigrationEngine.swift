import Foundation
import JZCore

public actor MigrationEngine {
    private enum CategoryData {
        case absent
        case tracks([Track])
        case keywords([String])
        case playlists([PlaylistSnapshot])
        case downloads([DownloadRecord])
        case settings([String: SettingValue])
        case files(Int)
    }

    private struct Facts {
        var read = 0
        var filesExpected = 0
        var filesPresent = 0
        var issues: [String] = []
    }

    private let files: FileStore
    private let legacy: LegacySource
    private let preferences: LegacyPreferences
    private let diagnostics: DiagnosticsPort?
    private let store: JSONFileStore

    public init(files: FileStore, legacy: LegacySource, preferences: LegacyPreferences,
                diagnostics: DiagnosticsPort? = nil) {
        self.files = files
        self.legacy = legacy
        self.preferences = preferences
        self.diagnostics = diagnostics
        self.store = JSONFileStore(files: files)
    }

    public func marker() async -> MigrationMarker? {
        switch await store.load(MigrationMarker.self, from: MigrationPaths.marker) {
        case .loaded(let marker), .recoveredFromBackup(let marker):
            return marker
        case .empty, .unrecoverable:
            return nil
        }
    }

    public func dryRun() async -> MigrationReport {
        let fingerprint = await fingerprint()
        var categories: [MigrationReport.Category] = []
        for category in DataCategory.allCases {
            do {
                let (_, facts) = try await readCategory(category)
                categories.append(MigrationReport.Category(
                    category: category, status: "ok", read: facts.read, copied: 0, verified: 0,
                    filesExpected: facts.filesExpected, filesPresent: facts.filesPresent,
                    issues: facts.issues))
            } catch {
                categories.append(MigrationReport.Category(
                    category: category, status: "degraded", read: 0, copied: 0, verified: 0,
                    filesExpected: 0, filesPresent: 0, issues: ["\(error)"]))
            }
        }
        return MigrationReport(mode: .dryRun, legacyFingerprint: fingerprint, categories: categories)
    }

    public func run(progress: (@Sendable (MigrationProgress) -> Void)? = nil) async -> MigrationReport {
        let fingerprint = await fingerprint()
        var state: MigrationMarker
        if let existing = await marker(), existing.legacyFingerprint == fingerprint {
            state = existing
        } else {
            state = MigrationMarker(legacyFingerprint: fingerprint)
        }

        let all = DataCategory.allCases
        var categories: [MigrationReport.Category] = []
        for (index, category) in all.enumerated() {
            progress?(MigrationProgress(category: category, index: index + 1, total: all.count))

            if let done = state.categories[category.rawValue], done.status == "ok" {
                categories.append(MigrationReport.Category(
                    category: category, status: "skipped", read: done.read, copied: done.copied,
                    verified: done.verified, filesExpected: done.filesExpected,
                    filesPresent: done.filesPresent, issues: []))
                continue
            }

            let result: MigrationReport.Category
            do {
                result = try await migrate(category)
            } catch {
                result = MigrationReport.Category(
                    category: category, status: "degraded", read: 0, copied: 0, verified: 0,
                    filesExpected: 0, filesPresent: 0, issues: ["\(error)"])
            }
            categories.append(result)
            state.categories[category.rawValue] = MigrationMarker.CategoryState(
                status: result.status, read: result.read, copied: result.copied,
                verified: result.verified, filesExpected: result.filesExpected,
                filesPresent: result.filesPresent, issues: result.issues, at: Date())
            await persist(state)
        }

        let report = MigrationReport(mode: .run, legacyFingerprint: fingerprint, categories: categories)
        if report.completed {
            state.completedAt = Date()
            await persist(state)
        }
        return report
    }

    private func migrate(_ category: DataCategory) async throws(AppFailure) -> MigrationReport.Category {
        let (data, facts) = try await readCategory(category)

        switch data {
        case .absent:
            return MigrationReport.Category(
                category: category, status: "ok", read: 0, copied: 0, verified: 0,
                filesExpected: facts.filesExpected, filesPresent: facts.filesPresent,
                issues: facts.issues)

        case .tracks(let tracks):
            guard let path = MigrationPaths.newFile(for: category) else {
                throw AppFailure.unknown("no-path")
            }
            try await store.save(tracks, to: path)
            let back: [Track]? = await readBack([Track].self, from: path)
            guard let verified = back?.count, verified == tracks.count else {
                throw AppFailure.verifyFailed
            }
            return MigrationReport.Category(
                category: category, status: "ok", read: facts.read, copied: tracks.count,
                verified: verified, filesExpected: facts.filesExpected,
                filesPresent: facts.filesPresent, issues: facts.issues)

        case .keywords(let keywords):
            guard let path = MigrationPaths.newFile(for: category) else {
                throw AppFailure.unknown("no-path")
            }
            try await store.save(keywords, to: path)
            let back: [String]? = await readBack([String].self, from: path)
            guard let verified = back?.count, verified == keywords.count else {
                throw AppFailure.verifyFailed
            }
            return MigrationReport.Category(
                category: category, status: "ok", read: facts.read, copied: keywords.count,
                verified: verified, filesExpected: facts.filesExpected,
                filesPresent: facts.filesPresent, issues: facts.issues)

        case .playlists(let playlists):
            guard let path = MigrationPaths.newFile(for: category) else {
                throw AppFailure.unknown("no-path")
            }
            try await store.save(playlists, to: path)
            let back: [PlaylistSnapshot]? = await readBack([PlaylistSnapshot].self, from: path)
            guard let verified = back?.count, verified == playlists.count else {
                throw AppFailure.verifyFailed
            }
            return MigrationReport.Category(
                category: category, status: "ok", read: facts.read, copied: playlists.count,
                verified: verified, filesExpected: facts.filesExpected,
                filesPresent: facts.filesPresent, issues: facts.issues)

        case .downloads(let records):
            guard let path = MigrationPaths.newFile(for: category) else {
                throw AppFailure.unknown("no-path")
            }
            let normalized = records.map { record -> DownloadRecord in
                var copy = record
                if let existing = copy.localPath {
                    copy.localPath = LegacyLayout.containerRelativePath(existing)
                }
                return copy
            }
            try await store.save(normalized, to: path)
            let back: [DownloadRecord]? = await readBack([DownloadRecord].self, from: path)
            guard let verified = back?.count, verified == normalized.count else {
                throw AppFailure.verifyFailed
            }
            return MigrationReport.Category(
                category: category, status: "ok", read: facts.read, copied: normalized.count,
                verified: verified, filesExpected: facts.filesExpected,
                filesPresent: facts.filesPresent, issues: facts.issues)

        case .settings(let values):
            if values.isEmpty {
                return MigrationReport.Category(
                    category: category, status: "ok", read: 0, copied: 0, verified: 0,
                    filesExpected: facts.filesExpected, filesPresent: facts.filesPresent,
                    issues: facts.issues)
            }
            try await store.save(values, to: MigrationPaths.settings)
            let back: [String: SettingValue]? = await readBack([String: SettingValue].self,
                                                              from: MigrationPaths.settings)
            guard let verified = back?.count, verified == values.count else {
                throw AppFailure.verifyFailed
            }
            return MigrationReport.Category(
                category: category, status: "ok", read: values.count, copied: values.count,
                verified: verified, filesExpected: facts.filesExpected,
                filesPresent: facts.filesPresent, issues: facts.issues)

        case .files(let count):
            return MigrationReport.Category(
                category: category, status: "ok", read: facts.read, copied: 0, verified: count,
                filesExpected: facts.filesExpected, filesPresent: facts.filesPresent,
                issues: facts.issues)
        }
    }

    private func readCategory(_ category: DataCategory) async throws(AppFailure) -> (CategoryData, Facts) {
        switch category {
        case .favorites:
            return try await readTracks(LegacyLayout.favorites)
        case .recentPlays:
            return try await readTracks(LegacyLayout.recentPlays)
        case .recognizeHistory:
            return try await readTracks(LegacyLayout.recognizeHistory)
        case .searchHistory:
            return try await readSearchHistory()
        case .importedPlaylists:
            return try await readPlaylists()
        case .downloadRecords:
            return try await readDownloads()
        case .settings:
            return await readSettings()
        case .companions:
            return await readCompanions()
        case .playbackCache:
            return await readPlaybackCache()
        }
    }

    private func readTracks(_ path: String) async throws(AppFailure) -> (CategoryData, Facts) {
        guard let data = try await readIfExists(path) else { return (.absent, Facts()) }
        do {
            let tracks = try JSONDecoder().decode([Track].self, from: data)
            return (.tracks(tracks), Facts(read: tracks.count))
        } catch {
            throw AppFailure.decodeFailed
        }
    }

    private func readSearchHistory() async throws(AppFailure) -> (CategoryData, Facts) {
        guard let data = try await readIfExists(LegacyLayout.searchHistory) else {
            return (.absent, Facts())
        }
        do {
            let keywords = try JSONDecoder().decode([String].self, from: data)
            return (.keywords(keywords), Facts(read: keywords.count))
        } catch {
            do {
                let items = try JSONDecoder().decode([SearchHistoryItem].self, from: data)
                let keywords = items.map(\.keyword)
                return (.keywords(keywords), Facts(read: keywords.count))
            } catch {
                throw AppFailure.decodeFailed
            }
        }
    }

    private func readPlaylists() async throws(AppFailure) -> (CategoryData, Facts) {
        // 一次性：`Data/ImportedPlaylists.json` 已存在（之前迁移过或用户已新导入）就不重导旧歌单，
        // 更不能用旧文件覆盖新文件里的新导入；坏的新文件也不静默回退旧源（与 PlaylistImportEngine 同口径）。
        if let newPath = MigrationPaths.newFile(for: .importedPlaylists) {
            do {
                _ = try await files.read(at: newPath)
                return (.absent, Facts())
            } catch let failure as AppFailure {
                // 仅"新文件不存在"继续走旧 → 新迁移；其它读错误上抛，不静默。
                guard failure == .fileMissing else { throw failure }
            } catch {
                throw AppFailure.unknown("migration-new-playlists-read")
            }
        }
        guard let data = try await readIfExists(LegacyLayout.importedPlaylists) else {
            return (.absent, Facts())
        }
        do {
            let playlists = try JSONDecoder().decode([PlaylistSnapshot].self, from: data)
            // 旧版 `importedAt` 是 Swift 2001 纪元秒；新格式统一 Unix 秒（与心动 reader 同口径）。
            let normalized = playlists.map { snapshot -> PlaylistSnapshot in
                var copy = snapshot
                copy.importedAt = ImportRules.normalizedImportedAt(snapshot.importedAt)
                return copy
            }
            return (.playlists(normalized), Facts(read: normalized.count))
        } catch {
            throw AppFailure.decodeFailed
        }
    }

    private func readDownloads() async throws(AppFailure) -> (CategoryData, Facts) {
        guard let data = try await readIfExists(LegacyLayout.downloadRecords) else {
            return (.absent, Facts())
        }
        let records: [DownloadRecord]
        do {
            records = try JSONDecoder().decode([DownloadRecord].self, from: data)
        } catch {
            throw AppFailure.decodeFailed
        }
        let current = Set((await legacy.list(LegacyLayout.downloadMusicDir)).map(\.name))
        let legacyMusic = Set((await legacy.list(LegacyLayout.legacyMusicDir)).map(\.name))
        let present = records.reduce(into: 0) { count, record in
            guard let path = record.localPath else { return }
            let name = (path as NSString).lastPathComponent
            if current.contains(name) || legacyMusic.contains(name) {
                count += 1
            }
        }
        let facts = Facts(read: records.count, filesExpected: records.count, filesPresent: present)
        return (.downloads(records), facts)
    }

    private func readSettings() async -> (CategoryData, Facts) {
        var values: [String: SettingValue] = [:]
        for key in SettingKey.allCases {
            if let value = await preferences.value(forKey: SettingsPolicies.legacyKey(for: key)) {
                values[key.rawValue] = SettingsPolicies.clamp(value, for: key)
            }
        }
        return (.settings(values), Facts(read: values.count))
    }

    private func readCompanions() async -> (CategoryData, Facts) {
        let cover = await legacy.list(LegacyLayout.companionCoverDir)
        let lyrics = await legacy.list(LegacyLayout.companionLyricsDir)
        let count = cover.count + lyrics.count
        return (.files(count), Facts(read: 0, filesExpected: count, filesPresent: count))
    }

    private func readPlaybackCache() async -> (CategoryData, Facts) {
        let entries = await legacy.list(LegacyLayout.playbackCacheDir)
        return (.files(entries.count),
                Facts(read: entries.count, filesExpected: entries.count, filesPresent: entries.count))
    }

    private func readIfExists(_ path: String) async throws(AppFailure) -> Data? {
        guard await legacy.exists(path) else { return nil }
        return try await legacy.read(path)
    }

    private func readBack<Payload: Codable & Sendable>(_ type: Payload.Type,
                                                       from path: String) async -> Payload? {
        switch await store.load(type, from: path) {
        case .loaded(let payload), .recoveredFromBackup(let payload):
            return payload
        case .empty, .unrecoverable:
            return nil
        }
    }

    private func fingerprint() async -> String {
        var parts: [String] = []
        for path in LegacyLayout.fingerprintPaths {
            if let size = await legacy.size(of: path) {
                parts.append("\(path):\(size)")
            }
        }
        for key in SettingKey.allCases {
            if let value = await preferences.value(forKey: SettingsPolicies.legacyKey(for: key)) {
                parts.append("\(key.rawValue)=\(stableText(value))")
            }
        }
        let directories = [
            LegacyLayout.downloadMusicDir, LegacyLayout.legacyMusicDir,
            LegacyLayout.companionCoverDir, LegacyLayout.companionLyricsDir,
            LegacyLayout.playbackCacheDir,
        ]
        for directory in directories {
            let entries = await legacy.list(directory)
            parts.append("\(directory):\(entries.count)")
        }
        return StableHash.fnv1a64(parts.sorted().joined(separator: "|"))
    }

    private func stableText(_ value: SettingValue) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        do {
            let data = try encoder.encode(value)
            return String(decoding: data, as: UTF8.self)
        } catch {
            return "unencodable"
        }
    }

    private func persist(_ marker: MigrationMarker) async {
        do {
            try await store.save(marker, to: MigrationPaths.marker)
        } catch {
            diagnostics?.record("migration-marker-save-failed", level: .error)
        }
    }
}
