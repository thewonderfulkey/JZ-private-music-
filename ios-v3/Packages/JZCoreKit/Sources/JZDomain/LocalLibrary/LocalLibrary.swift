import Foundation
import JZCore

/// 本地导入唯一入口（FR-LIB-001）：UI / 集成层只调这一个协议实现；
/// 列表仍只有下载记录一处真值源，本 actor 只负责标签、补全、编辑、写回、对齐、存储自检。
public actor LocalLibrary: LocalLibraryServing {
    let source: any LocalImportSourceing
    let tags: any TagReadingPort
    let writer: any TagWritingPort
    let store: any FileStore
    let files: any DownloadFilePort
    let records: any LocalRecordWriting
    let queue: MetadataCompletionQueue
    let matching: any MetadataMatching
    let storage: any LocalStorageAuditing
    let diagnostics: any DiagnosticsPort
    let importer: ImportEngine

    var importContinuations: [UUID: AsyncStream<ImportProgress>.Continuation] = [:]
    var writebackContinuations: [UUID: AsyncStream<WritebackProgress>.Continuation] = [:]
    var started = false
    var writebackStopped = false
    var progressTask: Task<Void, Never>?

    public init(source: any LocalImportSourceing,
                tags: any TagReadingPort,
                writer: any TagWritingPort,
                store: any FileStore,
                files: any DownloadFilePort,
                records: any LocalRecordWriting,
                queue: MetadataCompletionQueue,
                duplicates: any LocalDuplicateJudging,
                matching: any MetadataMatching,
                storage: any LocalStorageAuditing,
                diagnostics: any DiagnosticsPort) {
        self.source = source
        self.tags = tags
        self.writer = writer
        self.store = store
        self.files = files
        self.records = records
        self.queue = queue
        self.matching = matching
        self.storage = storage
        self.diagnostics = diagnostics
        self.importer = ImportEngine(source: source, tags: tags, files: files,
                                     records: records, completion: queue,
                                     duplicates: duplicates, diagnostics: diagnostics)
    }

    // MARK: - 生命周期

    public func start() async {
        guard !started else { return }
        started = true
        await queue.load()
        let progress = await importer.progress()
        progressTask = Task { [weak self] in
            for await next in progress {
                await self?.broadcastImport(next)
            }
        }
    }

    // MARK: - 导入

    public func appFolderAudioFiles() async -> [LocalImportCandidate] {
        await source.appFolderAudioFiles()
    }

    public func importFiles(_ urls: [URL]) async -> ImportReport {
        await start()
        return await importer.importFiles(urls)
    }

    public func importProgress() async -> AsyncStream<ImportProgress> {
        let (stream, continuation) = AsyncStream<ImportProgress>.makeStream()
        let id = UUID()
        importContinuations[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.dropImportContinuation(id) }
        }
        return stream
    }

    public func cancelImport() async {
        await importer.cancelImport()
    }

    func broadcastImport(_ progress: ImportProgress) {
        for continuation in importContinuations.values {
            continuation.yield(progress)
        }
    }

    func dropImportContinuation(_ id: UUID) {
        importContinuations[id] = nil
    }

    // MARK: - 存储自检

    public func storageAudit() async -> StorageAuditReport {
        let entries = await storage.entries()
        let (known, includeOrphans) = await auditKnownPaths()
        var items: [StorageAuditItem] = []
        for entry in entries {
            guard let category = StorageAuditRules.category(relativePath: entry.relativePath,
                                                            bytes: entry.bytes,
                                                            knownPaths: known,
                                                            includeOrphans: includeOrphans) else { continue }
            items.append(StorageAuditItem(category: category, path: entry.relativePath,
                                          bytes: entry.bytes))
        }
        return StorageAuditReport(directoryBytes: await storage.directoryBytes(), items: items)
    }

    public func cleanStorage(_ categories: Set<StorageAuditCategory>) async -> StorageAuditReport {
        let report = await storageAudit()
        let paths = report.items.filter { categories.contains($0.category) }.map(\.path)
        if !paths.isEmpty {
            await storage.remove(relativePaths: paths)
        }
        return await storageAudit()
    }

    // MARK: - 内部

    func report(for item: DownloadItem) async -> AlignmentReport {
        let facts: LocalFileFacts?
        if let cached = item.fileFacts {
            facts = cached
        } else {
            facts = await readFacts(for: item)
        }
        return AlignmentChecker.report(track: item.track, facts: facts,
                                       hasCoverSidecar: await hasCoverSidecar(for: item))
    }

    func readFacts(for item: DownloadItem) async -> LocalFileFacts? {
        guard let localPath = item.localPath, let url = await files.url(for: localPath) else {
            return nil
        }
        return await tags.facts(atPath: url.path)
    }

    func tagFields(for item: DownloadItem) async -> TagFieldSet {
        var coverData: Data?
        if let coverURL = item.track.coverURL, !coverURL.hasPrefix("http") {
            do {
                coverData = try await store.read(at: coverURL)
            } catch let failure {
                diagnostics.record("local-cover-sidecar-read-\(failure)", level: .info)
            }
        }
        var lyrics: String?
        if let fileName = item.fileName {
            let path = LocalLibraryPolicies.Writeback.lyricsSidecarPath(forFileName: fileName)
            do {
                let data = try await store.read(at: path)
                lyrics = String(data: data, encoding: .utf8)
            } catch let failure {
                diagnostics.record("local-lyrics-sidecar-read-\(failure)", level: .info)
            }
        }
        return TagFieldSet(title: item.track.title, artist: item.track.artistLine,
                           album: item.track.album, lyrics: lyrics, coverData: coverData,
                           container: item.container ?? .unknown,
                           duration: item.track.duration)
    }

    func writeSidecars(for item: DownloadItem, fields: TagFieldSet) async {
        guard let fileName = item.fileName else { return }
        if let coverData = fields.coverData {
            let path = LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: fileName)
            do {
                _ = try await files.write(coverData, path: path)
            } catch let failure {
                diagnostics.record("local-cover-sidecar-write-\(failure)", level: .warning)
            }
        }
        if let lyrics = fields.lyrics, !lyrics.isEmpty {
            let path = LocalLibraryPolicies.Writeback.lyricsSidecarPath(forFileName: fileName)
            do {
                _ = try await files.write(Data(lyrics.utf8), path: path)
            } catch let failure {
                diagnostics.record("local-lyrics-sidecar-write-\(failure)", level: .warning)
            }
        }
    }

    func coverURL(for item: DownloadItem) -> String? {
        guard let fileName = item.fileName else { return item.track.coverURL }
        return LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: fileName)
    }

    func hasCoverSidecar(for item: DownloadItem) async -> Bool {
        guard let fileName = item.fileName else { return false }
        let path = LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: fileName)
        return await files.exists(at: path)
    }

    /// 有人认领的文件（新版记录 + 旧版未迁移记录）以及是否允许判孤儿。
    ///
    /// 旧版 `downloads.json` 存在却读不了/解析不了时，无法证明哪些音频没人认领 → 保守跳过孤儿判定，
    /// 只清暂存/临时/废纸篓，绝不冒误删用户音乐的风险。
    func auditKnownPaths() async -> (known: Set<String>, includeOrphans: Bool) {
        var known = StorageAuditRules.recordKnownPaths(await records.records())
        let legacyPath = LegacyLayout.containerRelativePath(LegacyLayout.downloadRecords)
        do {
            let data = try await store.read(at: legacyPath)
            let references = try StorageAuditRules.legacyReferences(from: data)
            known.formUnion(StorageAuditRules.legacyKnownPaths(references))
            return (known, true)
        } catch let failure {
            if failure == .fileMissing {
                return (known, true)
            }
            diagnostics.record("storage-audit-legacy-unreadable-\(failure)", level: .warning)
            return (known, false)
        }
    }
}
