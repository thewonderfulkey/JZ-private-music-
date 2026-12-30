import Foundation
import JZCore

/// T80 精选钢琴歌单快照仓库（唯一落盘 `Data/SleepPiano.json`）。
///
/// - 读取顺序：本地快照（不联网）→ TTL 过期或源配置指纹变化才经唯一歌单引擎取数刷新；
/// - 多源：按 `SleepPianoCatalog.sources` 顺序串行取数（不并发、不重试），每源各自过滤后按录音身份合并去重；
/// - 刷新失败 / 空 / 过滤后为空：保留上次快照，不落盘、不覆盖；
/// - 任一源 403/429 立即中止本轮（不换方法重试）；全失败后冷却期内不自动重试；
/// - 部分源失败：跳过该源，其余成功源照常刷新（源配置指纹仍记录完整配置，TTL 内不反复打）；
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
        let fingerprint = SleepPianoCatalog.fingerprint
        if current.sourceID == fingerprint,
           let fetchedAt = current.fetchedAt,
           now.timeIntervalSince(fetchedAt) < SleepPianoPolicies.refreshInterval {
            return current
        }
        if let lastFailureAt,
           now.timeIntervalSince(lastFailureAt) < SleepPianoPolicies.failureCooldown {
            diagnostics?.record("sleep.piano:refresh-cooldown", level: .info)
            return current
        }
        guard !SleepPianoCatalog.sources.isEmpty else { return current }

        var groups: [[Track]] = []
        var names: [String] = []
        var failedSources = 0
        for source in SleepPianoCatalog.sources {
            if Task.isCancelled {
                diagnostics?.record("sleep.piano:refresh-aborted:cancelled", level: .info)
                return current
            }
            switch await fetcher.fetch(source) {
            case .failure(let failure):
                diagnostics?.record("sleep.piano:source-failed:\(source.id):\(failure)", level: .warning)
                // 本地互斥 busy / 主动取消不是源失败：整轮中止、不进冷却，下次触发可重试。
                if failure == .cancelled || failure == .unknown(ImportFailureCode.busy) {
                    diagnostics?.record("sleep.piano:refresh-aborted:\(failure)", level: .info)
                    return current
                }
                // 403/429：立即停后续源，不换方法重试；整轮失败进冷却。
                if isRateLimited(failure) {
                    lastFailureAt = now
                    diagnostics?.record("sleep.piano:refresh-rate-limited:\(source.id)", level: .warning)
                    return current
                }
                failedSources += 1
            case .success(let raw):
                let filtered = SleepPianoRules.filter(raw, curated: source.curated)
                guard !filtered.isEmpty else {
                    failedSources += 1
                    diagnostics?.record("sleep.piano:source-empty:\(source.id):raw=\(raw.count)",
                                        level: .warning)
                    continue
                }
                groups.append(filtered)
                names.append(source.displayName)
            }
        }

        let merged = SleepPianoRules.merge(groups)
        guard !merged.isEmpty else {
            lastFailureAt = now
            diagnostics?.record("sleep.piano:refresh-failed:all-sources:\(failedSources)/\(SleepPianoCatalog.sources.count)",
                                level: .warning)
            return current
        }
        let fresh = SleepPianoSnapshot(tracks: merged, fetchedAt: now,
                                       sourceID: fingerprint,
                                       sourceName: names.joined(separator: " / "))
        do {
            try await json.save(fresh, to: path)
        } catch let failure {
            lastFailureAt = now
            diagnostics?.record("sleep.piano:save-failed:\(failure)", level: .error)
            return current
        }
        snapshot = fresh
        diagnostics?.record("sleep.piano:refresh-ok:count=\(merged.count)"
                            + ",sources=\(groups.count)/\(SleepPianoCatalog.sources.count)"
                            + ",failed=\(failedSources)", level: .info)
        return fresh
    }

    private func isRateLimited(_ failure: AppFailure) -> Bool {
        switch failure {
        case .httpStatus(let status): return ImportPolicies.rateLimitStatuses.contains(status)
        case .unknown(let code): return code == ImportFailureCode.rateLimited
        default: return false
        }
    }
}
