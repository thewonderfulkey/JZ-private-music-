import Foundation
import JZCore

/// `ImportEngine` 的单文件处理（外部先抢后解析 / App 内就地认领）与命名/错误映射辅助。
/// 拆出本文件以满足 G06 单类型 400 行上限；批量循环、commit 与进度仍在 `ImportEngine.swift`。
extension ImportEngine {
    // MARK: - 单文件

    // 供 `ImportEngine.swift` 的批量循环/入库使用（同模块可见，不对包外公开）。
    enum FileOutcome: Sendable {
        case imported(PendingDraft)
        case duplicate
        case failed(ImportFailureReason, String?)
        case cancelled
    }

    /// 本轮新建、可回滚删除的路径（外部：目的文件 + 新旁车；inPlace：只含新旁车，绝不含源文件）。
    struct PendingDraft: Sendable {
        let draft: ImportedRecordDraft
        let cleanupPaths: [String]
    }

    func processExternal(_ item: AcquiredFile, existing: [DownloadItem],
                                 usedNames: Set<String>) async -> FileOutcome {
        let container = item.container
        guard let readFacts = await tags.facts(atPath: item.url.path) else {
            // 读标返回 nil：保留文件、标不可读（v3 既有口径；是否改为拒绝见报告“待拍板”）。
            return await finishExternal(item, facts: LocalFileFacts(container: container, unreadable: true),
                                        existing: existing, usedNames: usedNames)
        }
        return await finishExternal(item, facts: readFacts, existing: existing, usedNames: usedNames)
    }

    func finishExternal(_ item: AcquiredFile, facts rawFacts: LocalFileFacts,
                                existing: [DownloadItem], usedNames: Set<String>) async -> FileOutcome {
        let sourceName = item.originalName
        let guessed = LocalLibraryPolicies.Import.parseFileName(sourceName)
        let title = Self.nonEmpty(rawFacts.title) ?? Self.nonEmpty(guessed.title) ?? (sourceName as NSString).deletingPathExtension
        let artistRaw = Self.nonEmpty(rawFacts.artist) ?? Self.nonEmpty(guessed.artist)
        let artists = LocalLibraryPolicies.Import.importedArtists(artistRaw)
        let album = rawFacts.album ?? ""
        let duration = rawFacts.duration ?? 0
        let container = (rawFacts.container.flatMap { $0 == .unknown ? nil : $0 }) ?? item.container

        let provisional = DisplayedTrack(id: TrackID(platform: MusicPlatform.local.rawValue, raw: sourceName),
                                         title: title, artists: artists, album: album,
                                         duration: duration, coverURL: nil, platform: .local)
        let baseName = DownloadFileNaming.fileName(for: provisional, container: container)
        let provisionalName = uniqueFileName(baseName, used: usedNames)
        let dedupeTrack = DisplayedTrack(id: TrackID(platform: MusicPlatform.local.rawValue, raw: provisionalName),
                                         title: title, artists: artists, album: album,
                                         duration: duration, coverURL: nil, platform: .local)
        if await duplicates.duplicateID(for: dedupeTrack, in: existing) != nil {
            await source.discardStaged(item)
            return .duplicate
        }
        if cancelRequested {
            await source.discardStaged(item)
            return .cancelled
        }

        // 1) 先落目的文件（同名冲突 → 换唯一名，绝不覆盖；commitNew 不做 remove）
        var used = usedNames
        var chosenName = provisionalName
        var destination = await files.destinationPath(for: chosenName)
        var attempt = 0
        var committed = false
        while !committed {
            do {
                _ = try await files.commitNew(tempURL: item.url, path: destination)
                committed = true
            } catch let failure as AppFailure {
                if case .unknown(let code) = failure, code == "destination-exists", attempt < 5 {
                    used.insert(chosenName)
                    chosenName = uniqueFileName(baseName, used: used)
                    destination = await files.destinationPath(for: chosenName)
                    attempt += 1
                    continue
                }
                let mapped = Self.storageFailure(failure)
                await record("import.commit-failed \(sourceName) \(failure.importLogCode) dest=\(destination)")
                await source.discardStaged(item)
                return .failed(mapped.reason, mapped.detail)
            }
        }

        // 2) 封面 / 歌词旁车（只创建/记录本轮新建）
        let coverPath = LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: chosenName)
        let lyricsPath = LocalLibraryPolicies.Writeback.lyricsSidecarPath(forFileName: chosenName)
        var coverURL: String?
        var created: [String] = []
        var facts = rawFacts
        if facts.hasCover, let data = await tags.coverData(atPath: item.url.path) {
            do {
                _ = try await files.write(data, path: coverPath)
                coverURL = coverPath
                created.append(coverPath)
            } catch {
                await record("import.cover-write-failed \(chosenName) \(error.importLogCode)")
            }
        } else if facts.hasCover {
            await record("import.cover-data-missing \(chosenName)")
        }
        if let lyrics = Self.nonEmpty(facts.lyrics) {
            do {
                _ = try await files.write(Data(lyrics.utf8), path: lyricsPath)
                created.append(lyricsPath)
            } catch {
                await record("import.lyrics-write-failed \(chosenName) \(error.importLogCode)")
            }
        }
        facts.container = container
        facts.hasCover = coverURL != nil
        facts.lyrics = Self.nonEmpty(facts.lyrics)

        if cancelRequested {
            for path in [destination] + created { await files.remove(at: path) }
            await source.discardStaged(item)
            return .cancelled
        }

        let trackID = TrackID(platform: MusicPlatform.local.rawValue, raw: chosenName)
        let track = DisplayedTrack(id: trackID, title: title, artists: artists, album: album,
                                   duration: duration, coverURL: coverURL, platform: .local)
        let draft = ImportedRecordDraft(track: track, fileName: chosenName,
                                        localPath: destination, bytes: item.bytes,
                                        container: container, facts: facts)
        return .imported(PendingDraft(draft: draft, cleanupPaths: [destination] + created))
    }

    func processInPlace(_ item: AcquiredFile, existing: [DownloadItem],
                                claimedPaths: Set<String>, usedTrackIDs: Set<String>,
                                base: URL) async -> FileOutcome {
        let fileName = item.originalName
        let sourcePath = canonicalPath(item.url)
        guard !claimedPaths.contains(sourcePath) else { return .duplicate }
        let localPath = libraryRelativePath(item.url, base: base)
        guard await files.exists(at: localPath) else {
            return .failed(.unreadable, "文件已不在原位置")
        }
        let rawFacts = await tags.facts(atPath: sourcePath)
            ?? LocalFileFacts(container: item.container, unreadable: true)
        let guessed = LocalLibraryPolicies.Import.parseFileName(fileName)
        let title = Self.nonEmpty(rawFacts.title) ?? Self.nonEmpty(guessed.title) ?? (fileName as NSString).deletingPathExtension
        let artistRaw = Self.nonEmpty(rawFacts.artist) ?? Self.nonEmpty(guessed.artist)
        let artists = LocalLibraryPolicies.Import.importedArtists(artistRaw)
        let album = rawFacts.album ?? ""
        let duration = rawFacts.duration ?? 0
        let container = (rawFacts.container.flatMap { $0 == .unknown ? nil : $0 }) ?? item.container

        // 就地认领：TrackID 用文件名；同批/记录里撞 key 时退回相对路径，避免同一 TrackID 两条记录。
        let baseTrackID = TrackID(platform: MusicPlatform.local.rawValue, raw: fileName)
        let trackID = usedTrackIDs.contains(baseTrackID.key)
            ? TrackID(platform: MusicPlatform.local.rawValue, raw: localPath)
            : baseTrackID
        let dedupeTrack = DisplayedTrack(id: trackID, title: title, artists: artists, album: album,
                                         duration: duration, coverURL: nil, platform: .local)
        if await duplicates.duplicateID(for: dedupeTrack, in: existing) != nil {
            return .duplicate
        }
        if cancelRequested { return .cancelled }

        // 旁车：已有就保留（不覆盖用户旧旁车）；缺的且文件里有才补写；只记录本轮新建用于回滚。
        let coverPath = LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: fileName)
        let lyricsPath = LocalLibraryPolicies.Writeback.lyricsSidecarPath(forFileName: fileName)
        let hadCover = await files.exists(at: coverPath)
        let hadLyrics = await files.exists(at: lyricsPath)
        var coverURL: String? = hadCover ? coverPath : nil
        var created: [String] = []
        var facts = rawFacts
        var lyricsValue = Self.nonEmpty(rawFacts.lyrics)
        if hadLyrics, let data = await files.read(at: lyricsPath) {
            if let text = String(data: data, encoding: .utf8), !text.isEmpty {
                lyricsValue = text
            }
        } else if !hadLyrics, let lyrics = lyricsValue {
            do {
                _ = try await files.write(Data(lyrics.utf8), path: lyricsPath)
                created.append(lyricsPath)
            } catch {
                await record("import.lyrics-write-failed \(fileName) \(error.importLogCode)")
            }
        }
        if !hadCover, facts.hasCover, let data = await tags.coverData(atPath: sourcePath) {
            do {
                _ = try await files.write(data, path: coverPath)
                coverURL = coverPath
                created.append(coverPath)
            } catch {
                await record("import.cover-write-failed \(fileName) \(error.importLogCode)")
            }
        } else if !hadCover, facts.hasCover {
            await record("import.cover-data-missing \(fileName)")
        }
        facts.container = container
        facts.hasCover = coverURL != nil
        facts.lyrics = lyricsValue

        let track = DisplayedTrack(id: trackID, title: title, artists: artists, album: album,
                                   duration: duration, coverURL: coverURL, platform: .local)
        let draft = ImportedRecordDraft(track: track, fileName: fileName,
                                        localPath: localPath, bytes: item.bytes,
                                        container: container, facts: facts)
        return .imported(PendingDraft(draft: draft, cleanupPaths: created))
    }

    private func uniqueFileName(_ fileName: String, used: Set<String>) -> String {
        guard used.contains(fileName) else { return fileName }
        var index = LocalLibraryPolicies.Import.duplicateNameStartIndex
        while true {
            let candidate = LocalLibraryPolicies.Import.indexedFileName(fileName, index: index)
            if !used.contains(candidate) { return candidate }
            index += 1
        }
    }

    private static func nonEmpty(_ value: String?) -> String? {
        let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func storageFailure(_ failure: AppFailure) -> (reason: ImportFailureReason, detail: String?) {
        switch failure {
        case .diskFull: return (.diskFull, "存储空间不足")
        case .permissionDenied: return (.permissionDenied, "没有写入权限")
        case .fileMissing: return (.storageFailed, "暂存文件不见了")
        default: return (.storageFailed, nil)
        }
    }
}

// MARK: - 选择器分类 / 统一批量（无数量截断）

extension ImportEngine {
    /// 选择器文件夹 URL 唯一入口：库内候选（防御性保留）就地处理；文件夹/库外 URL 交给
    /// `LocalImportSourceing.acquire` 递归展开并按库目录口径逐首给出 ownership，
    /// 再与 App 内认领共用 `runBatch` 的同一套处理/进度/报告；分类只认 `LocalImportSourceing`
    /// 的库目录口径，不在引擎里写第二份路径规则。
    func performPickedImport(_ urls: [URL]) async -> ImportReport {
        let existing = await records.records()
        let base = await files.baseDirectoryURL()
        let extra = await extraLibraryDirectory(base: base)
        let library = await source.appFolderAudioFiles(extraDirectory: extra)
        var inPlaceByPath: [String: LocalImportCandidate] = [:]
        for candidate in library {
            inPlaceByPath[canonicalPath(candidate.url)] = candidate
        }
        var inPlace: [LocalImportCandidate] = []
        var external: [URL] = []
        var seen = Set<String>()
        for url in urls {
            let key = canonicalPath(url)
            guard seen.insert(key).inserted else { continue }
            if let candidate = inPlaceByPath[key] {
                inPlace.append(candidate)
            } else {
                external.append(url)
            }
        }
        await record("import.classify total=\(urls.count) inPlace=\(inPlace.count) external=\(external.count)")
        return await runBatch(inPlace: inPlace, externalURLs: external, existing: existing, base: base)
    }

    /// App 内已有音乐认领：同样一次处理全部，无数量截断。
    func performClaim(_ candidates: [LocalImportCandidate]) async -> ImportReport {
        let existing = await records.records()
        let base = await files.baseDirectoryURL()
        return await runBatch(inPlace: candidates, externalURLs: [], existing: existing, base: base)
    }

    /// 一批导入的唯一循环：校验/暂存得到同构条目，逐首处理、按首发进度、最后一次入库。
    /// 失败逐首隔离；取消立即停（已处理的保留，外部暂存由 clearStagingArea 清掉）；
    /// 回滚只删本轮新建（`PendingDraft.cleanupPaths`），in-place 源文件永不删除。
    func runBatch(inPlace: [LocalImportCandidate], externalURLs: [URL],
                  existing: [DownloadItem], base: URL) async -> ImportReport {
        var claimedPaths = Set<String>()
        for item in existing {
            if let localPath = item.localPath {
                claimedPaths.insert(canonicalPath(resolvedPath(localPath, base: base)))
            }
        }
        var known = existing
        var usedTrackIDs = Set(existing.map(\.track.id.key))

        var initialFailures: [ImportFailure] = []
        var filesToProcess: [AcquiredFile] = []
        var seen = Set<String>()
        for candidate in inPlace {
            let path = canonicalPath(candidate.url)
            guard seen.insert(path).inserted else { continue }
            // 已认领路径也留在批内：processInPlace 第一步直接判重（不读标签、不写盘），
            // 选择器全选（含已认领）时报告明确显示「跳过重复」，不静默丢。
            guard !claimedPaths.contains(path) else {
                filesToProcess.append(AcquiredFile(url: candidate.url, originalName: candidate.fileName,
                                                   bytes: candidate.bytes, container: candidate.container,
                                                   ownership: .inPlace, origin: .appFolder))
                continue
            }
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
            filesToProcess.append(AcquiredFile(url: candidate.url, originalName: candidate.fileName,
                                               bytes: candidate.bytes, container: candidate.container,
                                               ownership: .inPlace, origin: .appFolder))
        }

        var acquiredMissed = 0
        var acquiredAborted = false
        let hasExternal = !externalURLs.isEmpty
        let extra = await extraLibraryDirectory(base: base)
        if hasExternal {
            await record("import.acquire.start \(externalURLs.count)")
            let acquired = await source.acquire(externalURLs, extraDirectory: extra, onProgress: { [weak self] progress in
                await self?.emit(progress)
            }, isCancelled: { [weak self] in
                await self?.isCancelled() ?? true
            })
            acquiredMissed = acquired.missedCount
            acquiredAborted = acquired.abortedEarly
            await record("import.acquire.done files=\(acquired.files.count) fail=\(acquired.failures.count) missed=\(acquired.missedCount) early=\(acquired.abortedEarly)")
            initialFailures.append(contentsOf: acquired.failures)
            filesToProcess.append(contentsOf: acquired.files)
        }

        let total = initialFailures.count + filesToProcess.count
        var failures = initialFailures
        for failure in initialFailures {
            await record("import.fail \(failure.fileName) \(failure.reason.rawValue) \(failure.detail ?? "")")
        }
        var finished = initialFailures.count
        if total > 0 {
            emit(ImportProgress(phase: .importing, finished: finished, total: total))
        }

        var taken = Set(existing.compactMap(\.fileName))
        if hasExternal {
            let diskNames = await source.existingLibraryFileNames(extraDirectory: extra)
            taken.formUnion(diskNames)
        }

        var pending: [PendingDraft] = []
        var duplicateNames: [String] = []
        var cancelled = false
        for item in filesToProcess {
            if cancelRequested {
                cancelled = true
                break
            }
            let outcome: FileOutcome
            switch item.ownership {
            case .inPlace:
                outcome = await processInPlace(item, existing: known, claimedPaths: claimedPaths,
                                               usedTrackIDs: usedTrackIDs, base: base)
            case .externalStaged:
                outcome = await processExternal(item, existing: known, usedNames: taken)
            }
            switch outcome {
            case .imported(let draft):
                pending.append(draft)
                if item.ownership == .inPlace {
                    claimedPaths.insert(canonicalPath(item.url))
                } else {
                    taken.insert(draft.draft.fileName)
                }
                usedTrackIDs.insert(draft.draft.track.id.key)
                known.append(Self.recordProjection(for: draft.draft))
            case .duplicate:
                duplicateNames.append(item.originalName)
            case .failed(let reason, let detail):
                failures.append(ImportFailure(fileName: item.originalName, reason: reason, detail: detail))
                await record("import.fail \(item.originalName) \(reason.rawValue) \(detail ?? "")")
            case .cancelled:
                cancelled = true
            }
            finished += 1
            emit(ImportProgress(phase: .importing, finished: finished, total: total,
                                currentFileName: item.originalName))
            if cancelled { break }
        }
        if cancelRequested { cancelled = true }

        let (ids, insertFailures) = await commit(pending)
        failures.append(contentsOf: insertFailures)
        if hasExternal {
            await source.clearStagingArea()
        }
        let report = ImportReport(importedIDs: ids, duplicates: duplicateNames,
                                  failures: failures, cancelled: cancelled,
                                  missedCount: acquiredMissed,
                                  abortedEarly: acquiredAborted,
                                  overflowCount: 0)
        await record("import.done imported=\(ids.count) dup=\(duplicateNames.count) fail=\(failures.count) cancelled=\(cancelled) missed=\(acquiredMissed) overflow=0")
        return report
    }

    /// 路径比较统一口径：解析符号链接（`/var` ↔ `/private/var`）后再比，避免同一文件被认成两份。
    func canonicalPath(_ url: URL) -> String {
        url.resolvingSymlinksInPath().standardizedFileURL.path
    }

    func canonicalPath(_ path: String) -> String {
        canonicalPath(URL(fileURLWithPath: path))
    }
}
