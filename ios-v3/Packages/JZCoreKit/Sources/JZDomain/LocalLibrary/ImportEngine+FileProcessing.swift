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
        let sourcePath = item.url.standardizedFileURL.path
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
