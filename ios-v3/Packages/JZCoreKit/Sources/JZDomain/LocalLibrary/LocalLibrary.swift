import Foundation
import JZCore

/// 本地导入唯一入口（FR-LIB-001）：UI / 集成层只调这一个协议实现；
/// 列表仍只有下载记录一处真值源，本 actor 只负责标签、补全、编辑、写回、对齐、存储自检。
public actor LocalLibrary: LocalLibraryServing {
    let source: any LocalImportSourceing
    let tags: any TagReadingPort
    let writer: any TagWritingPort
    let store: any FileStore
    let files: any ImportFilePorting
    let records: any LocalRecordWriting
    let queue: MetadataCompletionQueue
    let matching: any MetadataMatching
    let storage: any LocalStorageAuditing
    let diagnostics: any DiagnosticsPort
    let picker: any FilePicking
    let importLog: any ImportLogging
    let importer: ImportEngine
    /// 自动元数据回填依赖（下载完成/回填只补缺；全部走唯一引擎，不另造取词取图）
    let lyrics: (any LyricsServing)?
    let coverResolver: (any CoverResolving)?
    let images: (any RemoteImageLoading)?
    var autoFillInFlight: Set<TrackID> = []

    var importContinuations: [UUID: AsyncStream<ImportProgress>.Continuation] = [:]
    var writebackContinuations: [UUID: AsyncStream<WritebackProgress>.Continuation] = [:]
    var started = false
    var writebackStopped = false
    var progressTask: Task<Void, Never>?

    /// M8-6 T4：`picker` / `importLog` 放末尾并给默认值（旧接线仍可编译；
    /// 真机由组合根注入 `DocumentPickerLive` / `ImportLogLive`，未注入时选择器明确失败、不静默）。
    public init(source: any LocalImportSourceing,
                tags: any TagReadingPort,
                writer: any TagWritingPort,
                store: any FileStore,
                files: any ImportFilePorting,
                records: any LocalRecordWriting,
                queue: MetadataCompletionQueue,
                duplicates: any LocalDuplicateJudging,
                matching: any MetadataMatching,
                storage: any LocalStorageAuditing,
                diagnostics: any DiagnosticsPort,
                picker: any FilePicking = UnavailableFilePicking(),
                importLog: any ImportLogging = NoopImportLog(),
                lyrics: (any LyricsServing)? = nil,
                coverResolver: (any CoverResolving)? = nil,
                images: (any RemoteImageLoading)? = nil) {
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
        self.picker = picker
        self.importLog = importLog
        self.lyrics = lyrics
        self.coverResolver = coverResolver
        self.images = images
        self.importer = ImportEngine(source: source, tags: tags, files: files,
                                     records: records, completion: queue,
                                     duplicates: duplicates, diagnostics: diagnostics,
                                     log: importLog)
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

    /// 系统多选文件选择器（唯一导入入口）：Platform 的 UIKit `[.audio, .item]` + `asCopy: true`
    /// 适配器返回选中的多个文件临时副本；先抢进 staging 与解析由导入引擎统一处理。
    public func pickFiles() async -> FilePickOutcome {
        let outcome = await picker.pickAudioFiles()
        switch outcome {
        case .picked(let urls):
            await importLog.record("picker.outcome picked \(urls.count)")
        case .cancelled:
            await importLog.record("picker.outcome cancelled")
        case .failed(let failure):
            await importLog.record("picker.outcome failed \(failure.importLogCode)")
        }
        return outcome
    }

    /// 选择器 URL 统一导入：所有 picker URL 先抢进 staging，再解析/落库，一次处理全部（无数量截断）。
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
        guard var facts = await tags.facts(atPath: url.path) else { return nil }
        // 旧版/就地认领的歌词可能只在 `Lyrics/<基名>.lrc` 旁车里：读取时合并，避免对齐/补全误报缺歌词。
        if (facts.lyrics ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let fileName = item.fileName {
            let path = LocalLibraryPolicies.Writeback.lyricsSidecarPath(forFileName: fileName)
            if let data = await files.read(at: path),
               let text = String(data: data, encoding: .utf8),
               !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                facts.lyrics = text
            }
        }
        return facts
    }

    func tagFields(for item: DownloadItem) async -> TagFieldSet {
        var coverData: Data?
        // 封面真值优先取本地旁车（记录 coverURL 可能是远端 URL；旁车才是离线可用的那份）
        if let fileName = item.fileName {
            let sidecar = LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: fileName)
            do {
                coverData = try await store.read(at: sidecar)
            } catch let failure {
                diagnostics.record("local-cover-sidecar-read-\(failure)", level: .info)
            }
        }
        if coverData == nil, let coverURL = item.track.coverURL, !coverURL.hasPrefix("http") {
            do {
                coverData = try await store.read(at: coverURL)
            } catch let failure {
                diagnostics.record("local-cover-sidecar-read-\(failure)", level: .info)
            }
        }
        var lyricsText: String?
        if let fileName = item.fileName {
            let path = LocalLibraryPolicies.Writeback.lyricsSidecarPath(forFileName: fileName)
            do {
                let data = try await store.read(at: path)
                lyricsText = sanitizedLyrics(String(data: data, encoding: .utf8))
            } catch let failure {
                diagnostics.record("local-lyrics-sidecar-read-\(failure)", level: .info)
            }
        }
        return TagFieldSet(title: item.track.title, artist: item.track.artistLine,
                           album: item.track.album, lyrics: lyricsText, coverData: coverData,
                           container: item.container ?? .unknown,
                           duration: item.track.duration)
    }

    /// 写回前的唯一歌词质量闸：一字一行展开/大段同文的坏词不写进文件（宁缺勿错）。
    /// 唯一封面取字节路径（自动回填与分享内嵌共用）：CoverResolver 解析 → RemoteImageLoading 取字节。
    func fetchCoverData(for track: DisplayedTrack, maxPixel: Int) async -> Data? {
        guard let resolver = coverResolver, let loader = images else { return nil }
        let resolution = await resolver.cover(
            for: CoverQuery(track: track, existingURL: track.coverURL))
        guard let imageURL = resolution.imageURLString else { return nil }
        if case .data(let data) = await loader.load(urlString: imageURL, maxPixel: maxPixel) {
            return data
        }
        return nil
    }

    func sanitizedLyrics(_ text: String?) -> String? {
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let document = LyricsParsing.lrc(text, source: .local),
              LyricsPolicy.qualityIssue(document) == nil else { return nil }
        return text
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
