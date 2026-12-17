import Foundation
import JZCore

/// 库数据唯一写入口（FR-FAV-001/004/006/008）：
/// 搜索历史 + 收藏 + 最近播放 + 识曲历史，四个域各存一个文件、各自懒加载。
///
/// 写：统一走 `JSONFileStore.save`（原子写 + 上一份留存为 `.bak`）；
/// 收藏不另存第二份状态，任何界面都只读同一份 `FavoriteState`（FR-FAV-001）。
/// 读坏 → 空数据 + 一条诊断，不崩；写坏 → 诊断记录，不抛不崩。
public actor LibraryStore: SearchHistoryRecording, SearchHistoryEntryReading, FavoriteStoring,
                           RecentPlayRecording, RecognizeHistoryRecording,
                           LibraryDataAdmin {
    private let store: JSONFileStore
    private let searchHistoryPath: String
    private let favoritesPath: String
    private let recentPlaysPath: String
    private let recognizeHistoryPath: String
    private let diagnostics: DiagnosticsPort?
    private let now: @Sendable () -> Date

    /// 搜索历史带日期（M7-S2）：新载荷 `[SearchHistoryEntry]`；旧 `[String]` 读入时按列表序回填。
    private var searchEntries: [SearchHistoryEntry] = []
    private var searchHistoryLoaded = false

    private var favoriteEntries: [FavoriteEntry] = []
    private var favoriteRevision = 0
    private var favoritesLoaded = false
    private var favoriteStreams: [UUID: AsyncStream<FavoriteState>.Continuation] = [:]

    private var recentTracks: [DisplayedTrack] = []
    private var recentPlaysLoaded = false

    private var recognizedTracks: [DisplayedTrack] = []
    private var recognizeHistoryLoaded = false

    /// 既有调用点只传 `files:path:`；其余路径按迁移后的默认位置补齐（M5-S1 向后兼容）。
    /// `now` 可注入（M7-S2：搜索日期/旧 `[String]` 回填用），默认 `Date.init`。
    public init(
        files: FileStore,
        path: String = MigrationPaths.newFile(for: .searchHistory) ?? "Data/SearchHistory.json",
        favoritesPath: String = MigrationPaths.newFile(for: .favorites) ?? "Data/Favorites.json",
        recentPath: String = MigrationPaths.newFile(for: .recentPlays) ?? "Data/RecentPlays.json",
        recognizePath: String = MigrationPaths.newFile(for: .recognizeHistory) ?? "Data/RecognizeHistory.json",
        diagnostics: DiagnosticsPort? = nil,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.store = JSONFileStore(files: files)
        self.searchHistoryPath = path
        self.favoritesPath = favoritesPath
        self.recentPlaysPath = recentPath
        self.recognizeHistoryPath = recognizePath
        self.diagnostics = diagnostics
        self.now = now
    }

    // MARK: - 搜索历史（既有行为不变，FR-FAV-005；M7-S2 起带日期，旧 [String] 兼容）

    /// 预热搜索历史；其它域仍按首次访问懒加载。
    public func load() async {
        await ensureSearchHistoryLoaded()
    }

    public func recordSearch(_ keyword: String) async {
        await ensureSearchHistoryLoaded()
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        searchEntries = LibraryRules.upsertSearchHistory(searchEntries, keyword: trimmed, at: now())
        await persistSearchHistory()
    }

    public func searchHistory() async -> [String] {
        await ensureSearchHistoryLoaded()
        return searchEntries.map(\.keyword)
    }

    /// 心动信号用的带日期搜索历史（最新在前；旧 `[String]` 已按列表序回填）。
    public func searchHistoryEntries() async -> [SearchHistoryEntry] {
        await ensureSearchHistoryLoaded()
        return searchEntries
    }

    public func clearSearchHistory() async {
        await ensureSearchHistoryLoaded()
        searchEntries = []
        await persistSearchHistory()
    }

    // MARK: - 收藏（FR-FAV-001/007：唯一状态源 + 展示快照）

    public func favorites() async -> [FavoriteEntry] {
        await ensureFavoritesLoaded()
        return favoriteEntries
    }

    public func favoriteState() async -> FavoriteState {
        await ensureFavoritesLoaded()
        return currentFavoriteState
    }

    /// 新订阅先收到一次当前状态，之后每次写再收到新状态；
    /// 终止时把 continuation 从表里摘掉（不残留、不泄漏）。
    public func favoriteChanges() async -> AsyncStream<FavoriteState> {
        await ensureFavoritesLoaded()
        let (stream, continuation) = AsyncStream<FavoriteState>.makeStream()
        let id = UUID()
        favoriteStreams[id] = continuation
        continuation.yield(currentFavoriteState)
        continuation.onTermination = { [weak self] _ in
            Task { await self?.dropFavoriteStream(id) }
        }
        return stream
    }

    public func addFavorite(_ track: DisplayedTrack) async {
        await ensureFavoritesLoaded()
        favoriteEntries = LibraryRules.upsertFavorite(favoriteEntries, with: track)
        await commitFavoriteChange()
    }

    public func removeFavorite(_ id: TrackID) async {
        await ensureFavoritesLoaded()
        favoriteEntries = LibraryRules.removingFavorite(favoriteEntries, id: id)
        await commitFavoriteChange()
    }

    @discardableResult
    public func toggleFavorite(_ track: DisplayedTrack) async -> Bool {
        await ensureFavoritesLoaded()
        if favoriteEntries.contains(where: { $0.track.id == track.id }) {
            favoriteEntries = LibraryRules.removingFavorite(favoriteEntries, id: track.id)
            await commitFavoriteChange()
            return false
        }
        favoriteEntries = LibraryRules.upsertFavorite(favoriteEntries, with: track)
        await commitFavoriteChange()
        return true
    }

    /// 每次写 +1 revision（只增不减），并把新投影推给所有订阅者。
    private func commitFavoriteChange() async {
        favoriteRevision += 1
        let state = currentFavoriteState
        for continuation in favoriteStreams.values {
            continuation.yield(state)
        }
        await persistFavorites()
    }

    private var currentFavoriteState: FavoriteState {
        FavoriteState(ids: Set(favoriteEntries.map(\.track.id)), revision: favoriteRevision)
    }

    /// 测试观测点：当前存活订阅数（验证终止后 continuation 被清理）。
    var favoriteSubscriberCount: Int { favoriteStreams.count }

    private func dropFavoriteStream(_ id: UUID) {
        favoriteStreams[id] = nil
    }

    // MARK: - 最近播放（FR-FAV-004）

    public func recordPlay(_ track: DisplayedTrack) async {
        await ensureRecentPlaysLoaded()
        recentTracks = LibraryRules.mergedRecent(recentTracks, adding: track)
        await persistRecentPlays()
    }

    public func recentPlays() async -> [DisplayedTrack] {
        await ensureRecentPlaysLoaded()
        return recentTracks
    }

    public func clearRecentPlays() async {
        await ensureRecentPlaysLoaded()
        recentTracks = []
        await persistRecentPlays()
    }

    // MARK: - 识曲历史（FR-FAV-006，UI 由 M7 接）

    public func recordRecognized(_ track: DisplayedTrack) async {
        await ensureRecognizeHistoryLoaded()
        recognizedTracks = LibraryRules.insertingRecognized(recognizedTracks, track: track)
        await persistRecognizeHistory()
    }

    public func recognizeHistory() async -> [DisplayedTrack] {
        await ensureRecognizeHistoryLoaded()
        return recognizedTracks
    }

    public func clearRecognizeHistory() async {
        await ensureRecognizeHistoryLoaded()
        recognizedTracks = []
        await persistRecognizeHistory()
    }

    // MARK: - 设置页数据清理（FR-SET-007）：计数复用各域懒加载状态

    public func searchHistoryCount() async -> Int {
        await ensureSearchHistoryLoaded()
        return searchEntries.count
    }

    public func recentPlayCount() async -> Int {
        await ensureRecentPlaysLoaded()
        return recentTracks.count
    }

    public func recognizeHistoryCount() async -> Int {
        await ensureRecognizeHistoryLoaded()
        return recognizedTracks.count
    }

    // MARK: - 懒加载（每个域首次访问读盘；读坏 → 空 + 诊断，不崩）
    //
    // 每条 `ensure*` 在 await 之后还有一次 `guard !loaded else { return }`：
    // 并发首次访问可能同时读盘，晚完成的一路不许再赋值 —— 否则会把另一路
    // 已提交的写入回滚掉（同进程里只剩旧的落盘快照）。

    private func ensureSearchHistoryLoaded() async {
        guard !searchHistoryLoaded else { return }
        let outcome = await loadSearchHistory()
        guard !searchHistoryLoaded else { return }
        switch outcome {
        case .entries(let stored):
            searchEntries = Array(stored.prefix(SearchPagingPolicy.historyLimit))
        case .keywords(let stored):
            // 旧 `[String]`（迁移器/旧版）：按列表序回填日期（最新 = now，越旧每项 -1.5 天，封顶 30 天）。
            let keywords = Array(stored.prefix(SearchPagingPolicy.historyLimit))
            searchEntries = LibraryRules.backfilledSearchHistory(keywords, now: now())
        case .empty:
            searchEntries = []
        case .unrecoverable(let failure):
            searchEntries = []
            // 既有诊断文案沿用 M1 口径（既有测试与日志按它匹配），不随新域改名。
            diagnostics?.record("search-history-load-failed-\(failure)", level: .warning)
        }
        searchHistoryLoaded = true
    }

    private enum SearchHistoryLoadOutcome: Sendable {
        case entries([SearchHistoryEntry])
        case keywords([String])
        case empty
        case unrecoverable(AppFailure)
    }

    /// 新载荷 `[SearchHistoryEntry]` 优先；旧 `[String]`（`MigrationEngine`/旧版）仍可读并回填日期。
    private func loadSearchHistory() async -> SearchHistoryLoadOutcome {
        let modern = await store.load([SearchHistoryEntry].self, from: searchHistoryPath)
        switch modern {
        case .loaded(let entries), .recoveredFromBackup(let entries):
            return .entries(entries)
        case .unrecoverable(let failure):
            return await loadLegacySearchHistory(after: failure)
        case .empty:
            return await loadLegacySearchHistory(after: nil)
        }
    }

    private func loadLegacySearchHistory(after modernFailure: AppFailure?) async -> SearchHistoryLoadOutcome {
        let legacy = await store.load([String].self, from: searchHistoryPath)
        switch legacy {
        case .loaded(let keywords), .recoveredFromBackup(let keywords):
            return .keywords(keywords)
        case .empty:
            // 新格式解不开、旧格式又没有 → 保留新格式的失败原因作为诊断。
            if let modernFailure { return .unrecoverable(modernFailure) }
            return .empty
        case .unrecoverable(let failure):
            return .unrecoverable(failure)
        }
    }

    private func ensureFavoritesLoaded() async {
        guard !favoritesLoaded else { return }
        let outcome = await store.load([FavoriteEntry].self, from: favoritesPath)
        guard !favoritesLoaded else { return }
        switch outcome {
        case .loaded(let stored), .recoveredFromBackup(let stored):
            favoriteEntries = sanitizedFavorites(stored)
        case .empty:
            favoriteEntries = []
        case .unrecoverable(let failure):
            favoriteEntries = []
            diagnostics?.record("library-favorites-unreadable:\(failure)", level: .warning)
        }
        favoritesLoaded = true
    }

    private func ensureRecentPlaysLoaded() async {
        guard !recentPlaysLoaded else { return }
        let outcome = await store.load([DisplayedTrack].self, from: recentPlaysPath)
        guard !recentPlaysLoaded else { return }
        switch outcome {
        case .loaded(let stored), .recoveredFromBackup(let stored):
            recentTracks = LibraryRules.deduped(stored, limit: LibraryLimits.recentPlays)
        case .empty:
            recentTracks = []
        case .unrecoverable(let failure):
            recentTracks = []
            diagnostics?.record("library-recent-unreadable:\(failure)", level: .warning)
        }
        recentPlaysLoaded = true
    }

    private func ensureRecognizeHistoryLoaded() async {
        guard !recognizeHistoryLoaded else { return }
        let outcome = await store.load([DisplayedTrack].self, from: recognizeHistoryPath)
        guard !recognizeHistoryLoaded else { return }
        switch outcome {
        case .loaded(let stored), .recoveredFromBackup(let stored):
            recognizedTracks = LibraryRules.deduped(stored, limit: LibraryLimits.recognizeHistory)
        case .empty:
            recognizedTracks = []
        case .unrecoverable(let failure):
            recognizedTracks = []
            diagnostics?.record("library-recognize-unreadable:\(failure)", level: .warning)
        }
        recognizeHistoryLoaded = true
    }

    /// 落盘数据可能来自旧版本或被手改：去重 + 截断，保证内存不变量
    /// （同 TrackID 只留一条、最新在前、不超过 `LibraryLimits.favorites`）。
    private func sanitizedFavorites(_ stored: [FavoriteEntry]) -> [FavoriteEntry] {
        var seen = Set<TrackID>()
        var unique: [FavoriteEntry] = []
        for entry in stored where seen.insert(entry.track.id).inserted {
            unique.append(entry)
        }
        return Array(unique.prefix(LibraryLimits.favorites))
    }

    // MARK: - 落盘（只走 JSONFileStore 原子写；失败只记诊断，不抛不崩）

    private func persistSearchHistory() async {
        do {
            try await store.save(searchEntries, to: searchHistoryPath)
        } catch {
            diagnostics?.record("search-history-save-failed", level: .warning)
        }
    }

    private func persistFavorites() async {
        do {
            try await store.save(favoriteEntries, to: favoritesPath)
        } catch let failure {
            diagnostics?.record("library-favorites-save-failed:\(failure)", level: .error)
        }
    }

    private func persistRecentPlays() async {
        do {
            try await store.save(recentTracks, to: recentPlaysPath)
        } catch let failure {
            diagnostics?.record("library-recent-save-failed:\(failure)", level: .error)
        }
    }

    private func persistRecognizeHistory() async {
        do {
            try await store.save(recognizedTracks, to: recognizeHistoryPath)
        } catch let failure {
            diagnostics?.record("library-recognize-save-failed:\(failure)", level: .error)
        }
    }
}
