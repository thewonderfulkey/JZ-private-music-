import Foundation
import JZCore

/// 本地导入唯一入口（FR-LIB-001 / FR-LIB-002；M8-6 T4 重写）。
///
/// 一套引擎、两种来源语义，同一批处理/进度/报告：
/// - **库目录内**（`.inPlace`）：就地认领——不复制、不改名、不删源；只登记未认领文件；
///   回滚只删本轮新建的旁车，绝不删源文件。
/// - **库目录外**（`.externalStaged`）：文件夹选择器选中的库外音频走这条；
///   Platform 在 security scope 内逐首复制进 `Cache/ImportStaging`，引擎只在 staging 上读标/落盘；
///   目标同名冲突换唯一名，`commitNew` 禁止覆盖；回滚只删本轮新建。
///   选择器只返回一个文件夹 URL：`acquire` 递归展开后按库目录口径逐首给出 `.inPlace` / `.externalStaged`，
///   引擎统一按 ownership 分派（不另建导入循环）。
///
/// 不设单批数量上限：一次操作处理到完成或用户取消；进度按首更新，失败逐首隔离。
/// 命名集合 = 记录里的 fileName ∪ 库目录盘上文件名 ∪ 本批已用名；
/// 源 URL 的 security scope / 属性 / iCloud 判定全在 Platform `acquire`，引擎不直接摸源 URL。
public actor ImportEngine {
    let source: any LocalImportSourceing
    let tags: any TagReadingPort
    let files: any ImportFilePorting
    let records: any LocalRecordWriting
    let completion: any CompletionQueueing
    let duplicates: any LocalDuplicateJudging
    let diagnostics: (any DiagnosticsPort)?
    let log: any ImportLogging

    var cancelRequested = false
    private var importing = false
    private var continuations: [UUID: AsyncStream<ImportProgress>.Continuation] = [:]
    private var latestProgress: ImportProgress?

    public init(source: any LocalImportSourceing,
                tags: any TagReadingPort,
                files: any ImportFilePorting,
                records: any LocalRecordWriting,
                completion: any CompletionQueueing,
                duplicates: any LocalDuplicateJudging,
                diagnostics: (any DiagnosticsPort)? = nil,
                log: any ImportLogging = NoopImportLog()) {
        self.source = source
        self.tags = tags
        self.files = files
        self.records = records
        self.completion = completion
        self.duplicates = duplicates
        self.diagnostics = diagnostics
        self.log = log
    }

    // MARK: - App 目录（只列未认领）

    /// 只返回「记录里还没有认领」的 App 内音频候选；已认领的不再列出（可反复刷新/全选）。
    public func appFolderAudioFiles() async -> [LocalImportCandidate] {
        let existing = await records.records()
        let base = await files.baseDirectoryURL()
        var claimed = Set<String>()
        for item in existing {
            if let localPath = item.localPath {
                claimed.insert(canonicalPath(resolvedPath(localPath, base: base)))
            }
        }
        let extra = await extraLibraryDirectory(base: base)
        let candidates = await source.appFolderAudioFiles(extraDirectory: extra)
        var seen = Set<String>()
        return candidates.filter { candidate in
            let path = canonicalPath(candidate.url)
            guard !claimed.contains(path) else { return false }
            return seen.insert(path).inserted
        }
    }

    // MARK: - 进度 / 取消

    /// 导入进度流：订阅时补发最近一条（面板晚于导入打开也看得到进度）。
    public func progress() async -> AsyncStream<ImportProgress> {
        let (stream, continuation) = AsyncStream<ImportProgress>.makeStream()
        let id = UUID()
        continuations[id] = continuation
        if let latestProgress {
            continuation.yield(latestProgress)
        }
        continuation.onTermination = { [weak self] _ in
            Task { await self?.dropContinuation(id) }
        }
        return stream
    }

    public func cancelImport() async {
        cancelRequested = true
    }

    // MARK: - 导入（选择器 URL 与 App 内候选共用一套批量引擎）

    /// 选择器返回的文件夹 URL（或遗留的单文件 URL）统一入口：目录递归展开后按库目录口径分派
    /// `.inPlace` / `.externalStaged`，一次操作处理全部（不截断），同一套进度事件与同一份报告。
    public func importFiles(_ urls: [URL]) async -> ImportReport {
        guard !importing else {
            let failures = urls.map {
                ImportFailure(fileName: $0.lastPathComponent, reason: .busy, detail: "正在导入中")
            }
            await record("import.reentrant \(urls.count)")
            return ImportReport(failures: failures)
        }
        importing = true
        cancelRequested = false
        latestProgress = nil
        defer { importing = false }
        return await performPickedImport(urls)
    }

    /// App 内已有文件就地认领：不复制、不改名、不删源；同样一次处理全部。
    public func claimAppFolderFiles(_ candidates: [LocalImportCandidate]) async -> ImportReport {
        guard !importing else {
            let failures = candidates.map {
                ImportFailure(fileName: $0.fileName, reason: .busy, detail: "正在导入中")
            }
            await record("import.reentrant-inplace \(candidates.count)")
            return ImportReport(failures: failures)
        }
        importing = true
        cancelRequested = false
        latestProgress = nil
        defer { importing = false }
        return await performClaim(candidates)
    }

    // MARK: - 批量入库 / 回滚

    func commit(_ pending: [PendingDraft]) async -> ([DownloadID], [ImportFailure]) {
        guard !pending.isEmpty else { return ([], []) }
        let drafts = pending.map(\.draft)
        let ids = await records.insertImported(drafts)
        if ids.count == drafts.count {
            let missing = drafts.filter { !$0.facts.missingFields.isEmpty }.map(\.track.id)
            if !missing.isEmpty {
                await completion.enqueue(missing)
            }
            return (ids, [])
        }
        await record("import.insert-failed \(ids.count)/\(drafts.count)")
        // 回滚只删本轮新建（外部目的文件/新旁车；inPlace 只有新旁车）——绝不删 in-place 源文件。
        for item in pending {
            for path in item.cleanupPaths {
                await files.remove(at: path)
            }
        }
        let failures = drafts.map {
            ImportFailure(fileName: $0.fileName, reason: .storageFailed, detail: "写进列表失败，已回滚")
        }
        return ([], failures)
    }

    // MARK: - 路径/命名

    func isCancelled() -> Bool { cancelRequested }

    func extraLibraryDirectory(base: URL) async -> URL? {
        let location = await files.saveLocation()
        guard !location.isDefault else { return nil }
        if location.path.hasPrefix("/") { return URL(fileURLWithPath: location.path, isDirectory: true) }
        return base.appendingPathComponent(location.path, isDirectory: true)
    }

    func resolvedPath(_ path: String, base: URL) -> String {
        if path.hasPrefix("/") { return URL(fileURLWithPath: path).standardizedFileURL.path }
        return base.appendingPathComponent(path).standardizedFileURL.path
    }

    func libraryRelativePath(_ url: URL, base: URL) -> String {
        let docs = base.standardizedFileURL.path
        let full = url.standardizedFileURL.path
        if full == docs { return "" }
        if full.hasPrefix(docs + "/") { return String(full.dropFirst(docs.count + 1)) }
        return full
    }

    static func recordProjection(for draft: ImportedRecordDraft) -> DownloadItem {
        DownloadItem(track: draft.track, requestedQuality: .standard, container: draft.container,
                     status: .completed,
                     progress: DownloadProgress(receivedBytes: draft.bytes, expectedBytes: draft.bytes),
                     fileName: draft.fileName, localPath: draft.localPath,
                     origin: .localFile)
    }

    // MARK: - 进度广播 / 日志

    func emit(_ progress: ImportProgress) {
        latestProgress = progress
        for continuation in continuations.values {
            continuation.yield(progress)
        }
    }

    func record(_ event: String) async {
        diagnostics?.record(event, level: .info)
        await log.record(event)
    }

    private func dropContinuation(_ id: UUID) {
        continuations[id] = nil
    }
}
