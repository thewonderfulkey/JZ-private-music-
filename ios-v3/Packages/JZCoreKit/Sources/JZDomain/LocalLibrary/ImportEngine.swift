import Foundation
import JZCore

/// 本地导入唯一入口（FR-LIB-001 / FR-LIB-002；S3-1 / S3-2）。
///
/// 一批文件的固定顺序：校验 → 拷进暂存 → 读标签 → 组展示字段 → 去重 → 落盘 → 一次批量进记录 → 缺字段入补全队列。
/// 规则只读 `LocalLibraryPolicies`；列表只经 `LocalRecordWriting` 写（下载记录是唯一列表真值源），
/// 文件只经 `DownloadFilePort` 动（引擎自己不碰 FileManager）。失败进 `ImportReport.failures`，不抛。
///
/// 不残留的三条出口：
/// - 失败/跳过：`discardStaged` 当场删暂存那份；
/// - 取消：删掉本轮已 adopt 但还没进记录的文件（含旁车），再 `clearStagingArea`；
/// - 批量进记录失败：把这一批已 adopt 的文件与旁车全部删掉，报告 `storageFailed`，不留半条。
public actor ImportEngine {
    private let source: any LocalImportSourceing
    private let tags: any TagReadingPort
    private let files: any DownloadFilePort
    private let records: any LocalRecordWriting
    private let completion: any CompletionQueueing
    private let duplicates: any LocalDuplicateJudging
    private let diagnostics: (any DiagnosticsPort)?

    private var cancelRequested = false
    private var importing = false
    private var continuations: [UUID: AsyncStream<ImportProgress>.Continuation] = [:]
    private var latestProgress: ImportProgress?

    public init(source: any LocalImportSourceing,
                tags: any TagReadingPort,
                files: any DownloadFilePort,
                records: any LocalRecordWriting,
                completion: any CompletionQueueing,
                duplicates: any LocalDuplicateJudging,
                diagnostics: (any DiagnosticsPort)? = nil) {
        self.source = source
        self.tags = tags
        self.files = files
        self.records = records
        self.completion = completion
        self.duplicates = duplicates
        self.diagnostics = diagnostics
    }

    // MARK: - App 目录浏览

    public func appFolderAudioFiles() async -> [LocalImportCandidate] {
        await source.appFolderAudioFiles()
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

    // MARK: - 导入

    public func importFiles(_ urls: [URL]) async -> ImportReport {
        guard !importing else {
            diagnostics?.record("import.reentrant \(urls.count)", level: .warning)
            return ImportReport(failures: urls.map {
                ImportFailure(fileName: $0.lastPathComponent, reason: .storageFailed)
            })
        }
        importing = true
        cancelRequested = false
        latestProgress = nil
        defer { importing = false }

        var finished = 0
        var cancelled = false
        var failures: [ImportFailure] = []
        var duplicateNames: [String] = []
        var drafts: [ImportedRecordDraft] = []

        let existing = await records.records()
        var usedNames = Set(existing.compactMap(\.fileName))

        let batch = Array(urls.prefix(LocalLibraryPolicies.Import.maxFilesPerBatch))
        let overflow = urls.dropFirst(LocalLibraryPolicies.Import.maxFilesPerBatch)
        let total = batch.count
        if !overflow.isEmpty {
            diagnostics?.record("import.batch-over-limit \(overflow.count)/\(urls.count)", level: .warning)
            failures.append(contentsOf: overflow.map {
                ImportFailure(fileName: $0.lastPathComponent, reason: .storageFailed)
            })
        }

        for url in batch {
            if cancelRequested {
                cancelled = true
                break
            }
            let outcome = await processFile(url, usedNames: usedNames, existing: existing)
            switch outcome {
            case .imported(let draft):
                drafts.append(draft)
                usedNames.insert(draft.fileName)
                finished += 1
                emitProgress(finished: finished, total: total, fileName: url.lastPathComponent)
            case .duplicate:
                duplicateNames.append(url.lastPathComponent)
                finished += 1
                emitProgress(finished: finished, total: total, fileName: url.lastPathComponent)
            case .failed(let reason):
                failures.append(ImportFailure(fileName: url.lastPathComponent, reason: reason))
                finished += 1
                emitProgress(finished: finished, total: total, fileName: url.lastPathComponent)
            case .cancelled:
                cancelled = true
            }
            if cancelled {
                break
            }
        }

        var importedIDs: [DownloadID] = []
        if !drafts.isEmpty {
            let ids = await records.insertImported(drafts)
            if ids.count == drafts.count {
                importedIDs = ids
                let pending = drafts.filter { !$0.facts.missingFields.isEmpty }.map(\.track.id)
                if !pending.isEmpty {
                    await completion.enqueue(pending)
                }
            } else {
                diagnostics?.record("import.insert-failed \(ids.count)/\(drafts.count)", level: .error)
                for draft in drafts {
                    await files.remove(at: draft.localPath)
                    if let coverURL = draft.track.coverURL {
                        await files.remove(at: coverURL)
                    }
                }
                failures.append(contentsOf: drafts.map {
                    ImportFailure(fileName: $0.fileName, reason: .storageFailed)
                })
            }
        }
        await source.clearStagingArea()
        return ImportReport(importedIDs: importedIDs, duplicates: duplicateNames,
                            failures: failures, cancelled: cancelled)
    }

    // MARK: - 单个文件

    private enum FileOutcome: Sendable {
        case imported(ImportedRecordDraft)
        case duplicate
        case failed(ImportFailureReason)
        case cancelled
    }

    /// 校验 → 暂存 → 读标 → 去重 → 落盘；返回结果自带清理（取消/失败时暂存与已落盘的文件都在返回前删掉）。
    private func processFile(_ url: URL, usedNames: Set<String>,
                             existing: [DownloadItem]) async -> FileOutcome {
        let sourceName = url.lastPathComponent
        guard let extensionContainer = LocalLibraryPolicies.Import.container(forFileName: sourceName) else {
            return .failed(.unsupportedType)
        }
        guard await files.exists(at: url.path) else {
            return .failed(.unreadable)
        }
        guard let bytes = await files.size(at: url.path) else {
            return .failed(.unreadable)
        }
        guard bytes <= LocalLibraryPolicies.Import.maxFileBytes else {
            return .failed(.tooLarge)
        }

        let staged: StagedImport
        do {
            staged = try await source.stage(url)
        } catch {
            diagnostics?.record("import.stage-failed \(sourceName) \(error)", level: .error)
            return .failed(.storageFailed)
        }
        if cancelRequested {
            await source.discardStaged(staged)
            return .cancelled
        }

        let readFacts = await tags.facts(atPath: staged.url.path)
        if readFacts == nil {
            diagnostics?.record("import.facts-missing \(sourceName)", level: .warning)
        }
        let facts = readFacts ?? LocalFileFacts(container: staged.container, unreadable: true)
        let container = facts.container ?? extensionContainer
        let title = Self.nonEmpty(facts.title) ?? (sourceName as NSString).deletingPathExtension
        let artists = LocalLibraryPolicies.Import.importedArtists(facts.artist)
        let album = facts.album ?? ""
        let duration = facts.duration ?? 0

        let provisional = DisplayedTrack(id: TrackID(platform: MusicPlatform.local.rawValue,
                                                     raw: sourceName),
                                         title: title, artists: artists, album: album,
                                         duration: duration, coverURL: nil, platform: .local)
        let fileName = uniqueFileName(DownloadFileNaming.fileName(for: provisional, container: container),
                                      used: usedNames)
        let trackID = TrackID(platform: MusicPlatform.local.rawValue, raw: fileName)
        let dedupeTrack = DisplayedTrack(id: trackID, title: title, artists: artists, album: album,
                                         duration: duration, coverURL: nil, platform: .local)
        if await duplicates.duplicateID(for: dedupeTrack, in: existing) != nil {
            await source.discardStaged(staged)
            return .duplicate
        }
        if cancelRequested {
            await source.discardStaged(staged)
            return .cancelled
        }

        var coverURL: String?
        if facts.hasCover {
            if let coverData = await tags.coverData(atPath: staged.url.path) {
                let coverPath = LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: fileName)
                do {
                    coverURL = try await files.write(coverData, path: coverPath)
                } catch {
                    diagnostics?.record("import.cover-write-failed \(fileName) \(error)", level: .error)
                }
            } else {
                diagnostics?.record("import.cover-data-missing \(fileName)", level: .warning)
            }
        }

        let track = DisplayedTrack(id: trackID, title: title, artists: artists, album: album,
                                   duration: duration, coverURL: coverURL, platform: .local)
        let destination = await files.destinationPath(for: fileName)
        do {
            _ = try await files.adopt(tempURL: staged.url, path: destination)
        } catch {
            diagnostics?.record("import.adopt-failed \(fileName) \(error)", level: .error)
            await files.remove(at: destination)
            if let coverURL {
                await files.remove(at: coverURL)
            }
            await source.discardStaged(staged)
            return .failed(.storageFailed)
        }
        if cancelRequested {
            await files.remove(at: destination)
            if let coverURL {
                await files.remove(at: coverURL)
            }
            return .cancelled
        }

        var storedFacts = facts
        storedFacts.hasCover = coverURL != nil
        return .imported(ImportedRecordDraft(track: track, fileName: fileName,
                                             localPath: destination, bytes: staged.bytes,
                                             container: container, facts: storedFacts))
    }

    private func uniqueFileName(_ fileName: String, used: Set<String>) -> String {
        guard used.contains(fileName) else { return fileName }
        var index = LocalLibraryPolicies.Import.duplicateNameStartIndex
        while true {
            let candidate = LocalLibraryPolicies.Import.indexedFileName(fileName, index: index)
            if !used.contains(candidate) {
                return candidate
            }
            index += 1
        }
    }

    private static func nonEmpty(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - 进度广播

    private func emitProgress(finished: Int, total: Int, fileName: String) {
        let progress = ImportProgress(finished: finished, total: total, currentFileName: fileName)
        latestProgress = progress
        for continuation in continuations.values {
            continuation.yield(progress)
        }
    }

    private func dropContinuation(_ id: UUID) {
        continuations[id] = nil
    }
}
