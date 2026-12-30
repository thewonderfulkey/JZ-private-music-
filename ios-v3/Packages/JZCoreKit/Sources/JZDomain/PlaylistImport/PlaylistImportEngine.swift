import Foundation
import JZCore

/// 歌单导入唯一引擎（IMP）：链接/短链 → 四平台适配器 → 校验/去重/截断 → 同平台同歌单替换 → 原子保存。
///
/// 唯一写入口：`Data/ImportedPlaylists.json`（`JSONFileStore` 信封 + 原子写 + `.bak`）。
/// - 不读旧 `Documents/my_playlists.json` 作为长期来源；仅在新文件不存在时做**一次性**迁移
///   （旧文件保持只读；`Data/ImportedPlaylists.json` 已存在不重导；旧 `importedAt` 2001→Unix）。
/// - 整次失败不落盘、不覆盖旧快照；保存成功后才更新内存/发布；写盘失败不假成功。
/// - 短链只跟白名单 host，`HTTPResponse.finalURL`（或 Location）落地后再按长链白名单识别。
/// - 单导入串行；导入中再导入/删除/清空 → busy；取消 → 当前导入 `.cancelled` 且不落盘。
/// - 不在 UI/Feature 层构造（G20/G33）；App 组合根构造并注入 fake/内存 FileStore 供 demo/测试。
///
/// 实现拆在 `PlaylistImportEngine+Import.swift`（导入/短链编排）与
/// `PlaylistImportEngine+Store.swift`（加载/一次性旧歌单迁移/落盘/发布），满足 G06 单类型 ≤400 行。
public actor PlaylistImportEngine: PlaylistImportServing {
    let files: any FileStore
    let transport: any HTTPTransport
    let adapters: [MusicPlatform: any PlaylistImportAdapting]
    let legacy: any LegacyPlaylistReading
    let diagnostics: (any DiagnosticsPort)?
    let budget: Duration
    let now: @Sendable () -> Date
    let store: JSONFileStore
    let path: String

    var snapshots: [ImportedPlaylist] = []
    var loaded = false
    var loadFailure: AppFailure?
    var loadTask: Task<Result<Void, AppFailure>, Never>?

    var updateContinuations: [UUID: AsyncStream<[ImportedPlaylist]>.Continuation] = [:]
    var progressContinuations: [UUID: AsyncStream<PlaylistImportProgress>.Continuation] = [:]
    var latestProgress: PlaylistImportProgress?

    var activeImport: Task<Result<PlaylistImportResult, AppFailure>, Never>?
    var activeImportToken: UUID?
    /// T80：只读取数（sleep piano）在途标记；与 importLink 互斥，不写用户导入库。
    var draftFetchActive = false

    public init(files: any FileStore,
                transport: any HTTPTransport,
                adapters: [any PlaylistImportAdapting],
                legacy: (any LegacyPlaylistReading)? = nil,
                diagnostics: (any DiagnosticsPort)? = nil,
                budget: Duration = TimeBudget.playlistImportTotal,
                now: @escaping @Sendable () -> Date = Date.init) {
        self.files = files
        self.transport = transport
        var byPlatform: [MusicPlatform: any PlaylistImportAdapting] = [:]
        for adapter in adapters { byPlatform[adapter.platform] = adapter }
        self.adapters = byPlatform
        self.legacy = legacy ?? FileStoreLegacyPlaylistReader(files: files)
        self.diagnostics = diagnostics
        self.budget = budget
        self.now = now
        self.store = JSONFileStore(files: files)
        self.path = MigrationPaths.newFile(for: .importedPlaylists) ?? "Data/ImportedPlaylists.json"
    }

    // MARK: - 生命周期 / 读取

    public func start() async {
        await loadIfNeeded()
    }

    public func playlists() async -> [ImportedPlaylist] {
        await loadIfNeeded()
        return snapshots
    }

    public func summaries() async -> [ImportedPlaylistSummary] {
        await loadIfNeeded()
        return snapshots.map(\.summary)
    }

    public func playlist(id: String) async -> ImportedPlaylist? {
        await loadIfNeeded()
        return snapshots.first { $0.id == id }
    }

    public func updates() async -> AsyncStream<[ImportedPlaylist]> {
        await loadIfNeeded()
        let (stream, continuation) = AsyncStream<[ImportedPlaylist]>.makeStream()
        let id = UUID()
        updateContinuations[id] = continuation
        continuation.yield(snapshots)
        continuation.onTermination = { [weak self] _ in
            Task { await self?.dropUpdateContinuation(id) }
        }
        return stream
    }

    public func importProgress() async -> AsyncStream<PlaylistImportProgress> {
        let (stream, continuation) = AsyncStream<PlaylistImportProgress>.makeStream()
        let id = UUID()
        progressContinuations[id] = continuation
        if let latestProgress { continuation.yield(latestProgress) }
        continuation.onTermination = { [weak self] _ in
            Task { await self?.dropProgressContinuation(id) }
        }
        return stream
    }

    // MARK: - 导入（唯一入口；编排在 +Import）

    public func importLink(_ text: String) async -> Result<PlaylistImportResult, AppFailure> {
        await loadIfNeeded()
        if activeImport != nil || draftFetchActive { return .failure(.unknown(ImportFailureCode.busy)) }
        if let loadFailure { return .failure(loadFailure) }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.unknown(ImportFailureCode.linkUnrecognized)) }

        let token = UUID()
        let task = Task<Result<PlaylistImportResult, AppFailure>, Never> { [weak self] in
            guard let self else { return .failure(.cancelled) }
            return await self.performImport(trimmed)
        }
        activeImport = task
        activeImportToken = token
        let result = await task.value
        if activeImportToken == token {
            activeImport = nil
            activeImportToken = nil
            latestProgress = nil
        }
        return result
    }

    public func cancelImport() async {
        activeImport?.cancel()
    }

    // MARK: - 只读取数（T80 助眠钢琴；不落库）

    /// 与 `importLink` 共用短链解析 + 平台适配器，但只返回草稿：不校验入库、不发进度、
    /// 不写 `Data/ImportedPlaylists.json`、不改内存/快照；与导入/删除互斥（busy）。
    public func fetchPublicDraft(_ text: String) async -> Result<PlaylistImportDraft, AppFailure> {
        if activeImport != nil || draftFetchActive { return .failure(.unknown(ImportFailureCode.busy)) }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.unknown(ImportFailureCode.linkUnrecognized)) }

        draftFetchActive = true
        defer { draftFetchActive = false }
        let totalDeadline = Deadline.after(budget)
        let link: PlaylistLink
        switch await resolveLink(from: trimmed, before: totalDeadline) {
        case .success(let resolved):
            link = resolved
        case .failure(let failure):
            return .failure(failure)
        }
        guard !Task.isCancelled else { return .failure(.cancelled) }
        guard let adapter = adapters[link.platform] else {
            return .failure(.unknown(ImportFailureCode.platformUnsupported))
        }
        let fetched = await adapter.fetch(link, before: totalDeadline, progress: { _ in })
        guard !Task.isCancelled else { return .failure(.cancelled) }
        switch fetched {
        case .failure(let failure):
            diagnostics?.record("playlist-draft-failed:\(link.platform.rawValue):\(failure)",
                                level: .warning)
            return .failure(failure)
        case .success(let draft):
            diagnostics?.record("playlist-draft:\(link.platform.rawValue):\(draft.songs.count)",
                                level: .info)
            return .success(draft)
        }
    }

    // MARK: - 删除 / 清空

    public func remove(id: String) async -> Result<Void, AppFailure> {
        await loadIfNeeded()
        if activeImport != nil { return .failure(.unknown(ImportFailureCode.busy)) }
        if let loadFailure { return .failure(loadFailure) }
        guard snapshots.contains(where: { $0.id == id }) else { return .success(()) }
        return await commit(snapshots.filter { $0.id != id })
    }

    public func removeAll() async -> Result<Void, AppFailure> {
        await loadIfNeeded()
        if activeImport != nil { return .failure(.unknown(ImportFailureCode.busy)) }
        if let loadFailure { return .failure(loadFailure) }
        guard !snapshots.isEmpty else { return .success(()) }
        return await commit([])
    }

    // MARK: - 发布（供 +Import/+Store 调用）

    func emitProgress(_ progress: PlaylistImportProgress) {
        latestProgress = progress
        for continuation in progressContinuations.values {
            continuation.yield(progress)
        }
    }

    func publishSnapshots() {
        for continuation in updateContinuations.values {
            continuation.yield(snapshots)
        }
    }

    func dropUpdateContinuation(_ id: UUID) {
        updateContinuations[id] = nil
    }

    func dropProgressContinuation(_ id: UUID) {
        progressContinuations[id] = nil
    }
}
