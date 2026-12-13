import Foundation
import JZCore

/// 歌词缓存：一个文件、带身份、按条数淘汰（FR-LYR-006/009）。
public actor LyricsCacheStore: LyricsCachePort {
    private let json: JSONFileStore
    private let path: String
    private let settings: SettingsStore?
    private let diagnostics: (any DiagnosticsPort)?
    private var entries: [String: LyricsCacheEntry]?

    public init(files: any FileStore,
                path: String = LyricsPolicies.cachePath,
                settings: SettingsStore? = nil,
                diagnostics: (any DiagnosticsPort)? = nil) {
        self.json = JSONFileStore(files: files)
        self.path = path
        self.settings = settings
        self.diagnostics = diagnostics
    }

    public func entry(for track: TrackID) async -> LyricsCacheEntry? {
        let all = await loadAll()
        return all[track.key]
    }

    public func store(_ entry: LyricsCacheEntry, for track: TrackID) async {
        var all = await loadAll()
        all[track.key] = entry
        let limit = currentLimit()
        if all.count > limit {
            let keep = all.sorted { $0.value.savedAt > $1.value.savedAt }.prefix(limit)
            all = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        }
        entries = all
        do {
            try await json.save(all, to: path)
        } catch {
            diagnostics?.record("lyrics-cache-save-failed", level: .error)
        }
    }

    public func count() async -> Int {
        await loadAll().count
    }

    public func clear() async {
        entries = [:]
        do {
            try await json.save([String: LyricsCacheEntry](), to: path)
        } catch {
            diagnostics?.record("lyrics-cache-clear-failed", level: .error)
        }
    }

    public func limit() async -> Int {
        currentLimit()
    }

    private func currentLimit() -> Int {
        guard let settings else { return LyricsPolicies.cacheDefaultLimit }
        let raw = settings.int(.lyricsCacheLimit)
        return min(max(raw, LyricsPolicies.cacheMinimumLimit), LyricsPolicies.cacheMaximumLimit)
    }

    private func loadAll() async -> [String: LyricsCacheEntry] {
        if let entries { return entries }
        switch await json.load([String: LyricsCacheEntry].self, from: path) {
        case .loaded(let value), .recoveredFromBackup(let value):
            entries = value
            return value
        case .empty:
            entries = [:]
            return [:]
        case .unrecoverable(let failure):
            diagnostics?.record("lyrics-cache-unreadable:\(failure)", level: .warning)
            entries = [:]
            return [:]
        }
    }
}
