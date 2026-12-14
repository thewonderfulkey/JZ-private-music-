import Foundation
import JZCore

/// 库数据唯一写入口（FR-FAV-001/004/006/008）：
/// 搜索历史 + 收藏 + 最近播放 + 识曲历史，四个域各存一个文件、各自懒加载。
///
/// 写：统一走 `JSONFileStore.save`（原子写 + 上一份留存为 `.bak`）；
/// 收藏不另存第二份状态，任何界面都只读同一份 `FavoriteState`（FR-FAV-001）。
/// 读坏 → 空数据 + 一条诊断，不崩；写坏 → 诊断记录，不抛不崩。
public actor LibraryStore: SearchHistoryRecording, FavoriteStoring,
                           RecentPlayRecording, RecognizeHistoryRecording,
                           LibraryDataAdmin {
    private let store: JSONFileStore
    private let searchHistoryPath: String
    private let favoritesPath: String
    private let recentPlaysPath: String
    private let recognizeHistoryPath: String
    private let diagnostics: DiagnosticsPort?

    private var searchKeywords: [String] = []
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
    public init(
        files: FileStore,
        path: String = MigrationPaths.newFile(for: .searchHistory) ?? "Data/SearchHistory.json",
        favoritesPath: String = MigrationPaths.newFile(for: .favorites) ?? "Data/Favorites.json",
        recentPath: String = MigrationPaths.newFile(for: .recentPlays) ?? "Data/RecentPlays.json",
        recognizePath: String = MigrationPaths.newFile(for: .recognizeHistory) ?? "Data/RecognizeHistory.json",
        diagnostics: DiagnosticsPort? = nil
    ) {
        self.store = JSONFileStore(files: files)
        self.searchHistoryPath = path
        self.favoritesPath = favoritesPath
        self.recentPlaysPath = recentPath
        self.recognizeHistoryPath = recognizePath
        self.diagnostics = diagnostics
    }

    // MARK: - 搜索历史（既有行为不变，FR-FAV-005）

    /// 预热搜索历史；其它域仍按首次访问懒加载。
    public func load() async {
        await ensureSearchHistoryLoaded()
    }

    public func recordSearch(_ keyword: String) async {
        await ensureSearchHistoryLoaded()
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        searchKeywords.removeAll { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        searchKeywords.insert(trimmed, at: 0)
        if searchKeywords.count > SearchPagingPolicy.historyLimit {
            searchKeywords = Array(searchKeywords.prefix(SearchPagingPolicy.historyLimit))
        }
        await persistSearchHistory()
    }

    public func searchHistory() async -> [String] {
        await ensureSearchHistoryLoaded()
        return searchKeywords
    }

    public func clearSearchHistory() async {
        await ensureSearchHistoryLoaded()
        searchKeywords = []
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
        return searchKeywords.count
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
        let outcome = await store.load([String].self, from: searchHistoryPath)
        guard !searchHistoryLoaded else { return }
        switch outcome {
        case .loaded(let stored), .recoveredFromBackup(let stored):
            searchKeywords = Array(stored.prefix(SearchPagingPolicy.historyLimit))
        case .empty:
            searchKeywords = []
        case .unrecoverable(let failure):
            searchKeywords = []
            // 既有诊断文案沿用 M1 口径（既有测试与日志按它匹配），不随新域改名。
            diagnostics?.record("search-history-load-failed-\(failure)", level: .warning)
        }
        searchHistoryLoaded = true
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
            try await store.save(searchKeywords, to: searchHistoryPath)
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
