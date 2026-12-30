import Foundation
import JZCore

/// T80 精选钢琴歌单快照仓库（唯一落盘 `Data/SleepPiano.json`）。
///
/// - 读取顺序：本地快照（不联网）→ TTL 过期才经唯一歌单引擎取数刷新；
/// - 刷新失败 / 空 / 过滤后为空：保留上次快照，不落盘、不覆盖；
/// - 失败后冷却期内不自动重试（串行、无并发、无自动重试）；
/// - 只读公开歌单（`SleepPianoPlaylistFetching` 由 App 用 `PlaylistImportEngine.fetchPublicDraft` 实现）。
public actor SleepPianoCatalogStore: SleepPianoCatalogProviding {
    private let json: JSONFileStore
    private let path: String
    private let fetcher: any SleepPianoPlaylistFetching
    private let diagnostics: (any DiagnosticsPort)?
    private var snapshot: SleepPianoSnapshot?
    private var lastFailureAt: Date?

    public init(files: any FileStore,
                fetcher: any SleepPianoPlaylistFetching,
                path: String = SleepPianoPolicies.storePath,
                diagnostics: (any DiagnosticsPort)? = nil) {
        self.json = JSONFileStore(files: files)
        self.path = path
        self.fetcher = fetcher
        self.diagnostics = diagnostics
    }

    public func load() async -> SleepPianoSnapshot {
        if let snapshot { return snapshot }
        let loaded: SleepPianoSnapshot
        switch await json.load(SleepPianoSnapshot.self, from: path) {
        case .loaded(let value), .recoveredFromBackup(let value):
            loaded = value
        case .empty:
            loaded = .empty
        case .unrecoverable(let failure):
            diagnostics?.record("sleep.piano:store-unreadable:\(failure)", level: .warning)
            loaded = .empty
        }
        snapshot = loaded
        return loaded
    }

    public func refreshIfNeeded(now: Date) async -> SleepPianoSnapshot {
        let current = await load()
        if let fetchedAt = current.fetchedAt,
           now.timeIntervalSince(fetchedAt) < SleepPianoPolicies.refreshInterval {
            return current
        }
        if let lastFailureAt,
           now.timeIntervalSince(lastFailureAt) < SleepPianoPolicies.failureCooldown {
            diagnostics?.record("sleep.piano:refresh-cooldown", level: .info)
            return current
        }
        guard let source = SleepPianoCatalog.sources.first else { return current }
        let result = await fetcher.fetch(source)
        switch result {
        case .failure(let failure):
            // 本地互斥 busy / 主动取消不是源失败：不进入冷却，下次触发可重试。
            let transient = failure == .cancelled
                || failure == .unknown(ImportFailureCode.busy)
            if !transient { lastFailureAt = now }
            diagnostics?.record("sleep.piano:refresh-failed:\(failure)", level: .warning)
            return current
        case .success(let raw):
            let filtered = SleepPianoRules.filter(raw, curated: source.curated)
            guard !filtered.isEmpty else {
                lastFailureAt = now
                diagnostics?.record("sleep.piano:refresh-empty:raw=\(raw.count)", level: .warning)
                return current
            }
            let fresh = SleepPianoSnapshot(tracks: filtered, fetchedAt: now,
                                           sourceID: source.id, sourceName: source.displayName)
            do {
                try await json.save(fresh, to: path)
            } catch let failure {
                lastFailureAt = now
                diagnostics?.record("sleep.piano:save-failed:\(failure)", level: .error)
                return current
            }
            snapshot = fresh
            diagnostics?.record("sleep.piano:refresh-ok:count=\(filtered.count)"
                                + ",raw=\(raw.count),source=\(source.id)", level: .info)
            return fresh
        }
    }
}
