import Foundation
import JZCore

/// 本地导入唯一入口（FR-LIB-001 / FR-LIB-002；M8-6 T4 重写）。
///
/// 一套引擎、两种来源语义：
/// - **外部选择器**（`.externalStaged`）：Platform 先全抢进 `Cache/ImportStaging`（40s 预算/连续 5 ENOENT），
///   引擎只在 staging 上读标/落盘；目标同名冲突换唯一名，`commitNew` 禁止覆盖；回滚只删本轮新建。
/// - **App 内已有文件**（`.inPlace`）：就地认领——不复制、不改名、不删源；只登记未认领文件；
///   回滚只删本轮新建的旁车，绝不删源文件。
///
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
        let claimed = Set(existing.compactMap { item in item.localPath.map { resolvedPath($0, base: base) } })
        let extra = await extraLibraryDirectory(base: base)
        let candidates = await source.appFolderAudioFiles(extraDirectory: extra)
        var seen = Set<String>()
        return candidates.filter { candidate in
            let path = candidate.url.standardizedFileURL.path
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

    // MARK: - 外部选择器导入

    /// 外部 URL 导入：先全抢进 staging，再逐首校验/读标/落盘。
    /// 一次最多 `LocalLibraryPolicies.Import.maxFilesPerBatch` 首；超出部分计入 `overflowCount`（不参与抢取）。
    public func importFiles(_ urls: [URL]) async -> ImportReport {
        guard !importing else {
            let failures = urls.prefix(LocalLibraryPolicies.Import.maxFilesPerBatch).map {
                ImportFailure(fileName: $0.lastPathComponent, reason: .busy, detail: "正在导入中")
            }
            await record("import.reentrant \(urls.count)")
            return ImportReport(failures: failures)
        }
        importing = true
        cancelRequested = false
        latestProgress = nil
        defer { importing = false }

        let existing = await records.records()
        let base = await files.baseDirectoryURL()
        let extra = await extraLibraryDirectory(base: base)
        let diskNames = await source.existingLibraryFileNames(extraDirectory: extra)
        var taken = Set(existing.compactMap(\.fileName)).union(diskNames)
        var known = existing
        var usedTrackIDs = Set(existing.map(\.track.id.key))

        let batch = Array(urls.prefix(LocalLibraryPolicies.Import.maxFilesPerBatch))
        let overflowCount = max(0, urls.count - batch.count)
        await record("import.acquire.start \(batch.count) overflow=\(overflowCount)")
        let acquired = await source.acquire(batch, onProgress: { [weak self] progress in
            await self?.emit(progress)
        }, isCancelled: { [weak self] in
            await self?.isCancelled() ?? true
        })
        await record("import.acquire.done files=\(acquired.files.count) fail=\(acquired.failures.count) missed=\(acquired.missedCount) early=\(acquired.abortedEarly)")

        var failures = acquired.failures
        for failure in acquired.failures {
            await record("import.fail \(failure.fileName) \(failure.reason.rawValue) \(failure.detail ?? "")")
        }

        if cancelRequested {
            for item in acquired.files where item.ownership == .externalStaged {
                await source.discardStaged(item)
            }
            await source.clearStagingArea()
            let report = ImportReport(failures: failures, cancelled: true,
                                      missedCount: acquired.missedCount,
                                      abortedEarly: acquired.abortedEarly,
                                      overflowCount: overflowCount)
            await record("import.done cancelled acquired=\(acquired.files.count)")
            return report
        }

        var pending: [PendingDraft] = []
        var duplicateNames: [String] = []
        var cancelled = false
        let total = acquired.files.count
        var finished = 0

        for item in acquired.files {
            if cancelRequested {
                cancelled = true
                await source.discardStaged(item)
                break
            }
            let outcome = await processExternal(item, existing: known, usedNames: taken)
            switch outcome {
            case .imported(let draft):
                pending.append(draft)
                taken.insert(draft.draft.fileName)
                usedTrackIDs.insert(draft.draft.track.id.key)
                known.append(Self.recordProjection(for: draft.draft))
            case .duplicate:
                duplicateNames.append(item.originalName)
            case .failed(let reason, let detail):
                failures.append(ImportFailure(fileName: item.originalName, reason: reason, detail: detail))
                await record("import.fail \(item.originalName) \(reason.rawValue) \(detail ?? "")")
            case .cancelled:
                cancelled = true
                break
            }
            finished += 1
            emit(ImportProgress(phase: .importing, finished: finished, total: total,
                                currentFileName: item.originalName))
        }

        let (ids, insertFailures) = await commit(pending)
        failures.append(contentsOf: insertFailures)

        await source.clearStagingArea()
        let report = ImportReport(importedIDs: ids, duplicates: duplicateNames,
                                  failures: failures, cancelled: cancelled,
                                  missedCount: acquired.missedCount,
                                  abortedEarly: acquired.abortedEarly,
                                  overflowCount: overflowCount)
        await record("import.done imported=\(ids.count) dup=\(duplicateNames.count) fail=\(failures.count) cancelled=\(cancelled) missed=\(acquired.missedCount) overflow=\(overflowCount)")
        return report
    }

    // MARK: - App 内就地认领

    /// App 内已有文件就地认领：不复制、不改名、不删源；只登记未认领文件。
    public func claimAppFolderFiles(_ candidates: [LocalImportCandidate]) async -> ImportReport {
        guard !importing else {
            let failures = candidates.prefix(200).map {
                ImportFailure(fileName: $0.fileName, reason: .busy, detail: "正在导入中")
            }
            await record("import.reentrant-inplace \(candidates.count)")
            return ImportReport(failures: failures)
        }
        importing = true
        cancelRequested = false
        latestProgress = nil
        defer { importing = false }

        let existing = await records.records()
        let base = await files.baseDirectoryURL()
        var claimedPaths = Set(existing.compactMap { item in item.localPath.map { resolvedPath($0, base: base) } })
        let trimmed = Array(candidates.prefix(LocalLibraryPolicies.Import.maxInPlacePerBatch))
        let overflowCount = max(0, candidates.count - trimmed.count)
        var known = existing
        var usedTrackIDs = Set(existing.map(\.track.id.key))

        var acquiredFiles: [AcquiredFile] = []
        var initialFailures: [ImportFailure] = []
        var seen = Set<String>()
        for candidate in trimmed {
            let path = candidate.url.standardizedFileURL.path
            guard seen.insert(path).inserted else { continue }
            guard !claimedPaths.contains(path) else { continue }
            guard LocalLibraryPolicies.Import.container(forFileName: candidate.fileName) != nil else {
                initialFailures.append(ImportFailure(fileName: candidate.fileName, reason: .unsupportedType,
                                                     detail: LocalLibraryPolicies.Import.unsupportedDetail(forFileName: candidate.fileName)))
                continue
            }
            guard candidate.bytes > 0 else {
                initialFailures.append(ImportFailure(fileName: candidate.fileName, reason: .unreadable,
                                                     detail: "文件是空的"))
                continue
            }
            guard candidate.bytes <= LocalLibraryPolicies.Import.maxFileBytes else {
                initialFailures.append(ImportFailure(fileName: candidate.fileName, reason: .tooLarge,
                                                     detail: "超过 200MB"))
                continue
            }
            acquiredFiles.append(AcquiredFile(url: candidate.url, originalName: candidate.fileName,
                                              bytes: candidate.bytes, container: candidate.container,
                                              ownership: .inPlace, origin: .appFolder))
        }
        await record("import.claim.start candidates=\(trimmed.count) toClaim=\(acquiredFiles.count) fail=\(initialFailures.count) overflow=\(overflowCount)")

        var failures = initialFailures
        for failure in initialFailures {
            await record("import.fail \(failure.fileName) \(failure.reason.rawValue) \(failure.detail ?? "")")
        }
        var pending: [PendingDraft] = []
        var duplicateNames: [String] = []
        var cancelled = false
        let total = acquiredFiles.count
        var finished = 0

        for item in acquiredFiles {
            if cancelRequested {
                cancelled = true
                break
            }
            let outcome = await processInPlace(item, existing: known,
                                               claimedPaths: claimedPaths,
                                               usedTrackIDs: usedTrackIDs, base: base)
            switch outcome {
            case .imported(let draft):
                pending.append(draft)
                claimedPaths.insert(item.url.standardizedFileURL.path)
                usedTrackIDs.insert(draft.draft.track.id.key)
                known.append(Self.recordProjection(for: draft.draft))
            case .duplicate:
                duplicateNames.append(item.originalName)
            case .failed(let reason, let detail):
                failures.append(ImportFailure(fileName: item.originalName, reason: reason, detail: detail))
                await record("import.fail \(item.originalName) \(reason.rawValue) \(detail ?? "")")
            case .cancelled:
                cancelled = true
                break
            }
            finished += 1
            emit(ImportProgress(phase: .importing, finished: finished, total: total,
                                currentFileName: item.originalName))
        }

        let (ids, insertFailures) = await commit(pending)
        failures.append(contentsOf: insertFailures)
        let report = ImportReport(importedIDs: ids, duplicates: duplicateNames,
                                  failures: failures, cancelled: cancelled,
                                  overflowCount: overflowCount)
        await record("import.done imported=\(ids.count) dup=\(duplicateNames.count) fail=\(failures.count) cancelled=\(cancelled) overflow=\(overflowCount)")
        return report
    }

    // MARK: - 批量入库 / 回滚

    private func commit(_ pending: [PendingDraft]) async -> ([DownloadID], [ImportFailure]) {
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

    private func isCancelled() -> Bool { cancelRequested }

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

    private static func recordProjection(for draft: ImportedRecordDraft) -> DownloadItem {
        DownloadItem(track: draft.track, requestedQuality: .standard, container: draft.container,
                     status: .completed,
                     progress: DownloadProgress(receivedBytes: draft.bytes, expectedBytes: draft.bytes),
                     fileName: draft.fileName, localPath: draft.localPath,
                     origin: .localFile)
    }

    // MARK: - 进度广播 / 日志

    private func emit(_ progress: ImportProgress) {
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
