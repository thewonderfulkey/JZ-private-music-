import Foundation
import JZCore

/// 下载完成 / 启动回填：自动把缺的歌词/封面/歌手/专辑写进旁车与文件（老板 2026-12-29 T77/T79 拍板）。
/// - 只补缺：已有好词/好封面不动，手动写回入口保留（仍走 `LocalLibrary.writeback`）；
/// - 唯一引擎：歌词走 `LyricsEngine`（过质量闸/时长闸），封面走 `CoverResolver` + 图片管线；
/// - 唯一写回：`TagWritingPort`（TagWriteback 的音频体逐字节/回读闸在平台实现里）；
/// - 宁缺勿错：坏词/版本对不上的词不写、坏词不写进文件。
extension LocalLibrary: MetadataAutoFilling {
    public func autoFillMetadata(for trackID: TrackID) async {
        guard !autoFillInFlight.contains(trackID) else { return }
        autoFillInFlight.insert(trackID)
        defer { autoFillInFlight.remove(trackID) }
        await start()
        guard var item = await records.record(for: trackID),
              item.status == .completed, item.fileMissing != true else { return }
        guard let localPath = item.localPath,
              let url = await files.url(for: localPath),
              let fileName = item.fileName else { return }
        let facts = await readFacts(for: item)
        if facts?.unreadable == true { return }
        let duration = item.track.duration > 0
            ? item.track.duration
            : (item.fileFacts?.duration ?? facts?.duration ?? 0)

        // ── 歌词：已有好词（内嵌或旁车）不动；坏/缺词才经唯一 LyricsEngine 取 ──
        let lyricsPath = LocalLibraryPolicies.Writeback.lyricsSidecarPath(forFileName: fileName)
        var sidecarLyrics: String?
        do {
            let data = try await store.read(at: lyricsPath)
            sidecarLyrics = String(data: data, encoding: .utf8)
        } catch let failure {
            if failure != .fileMissing {
                diagnostics.record("metadata.auto-lyrics-read-failed \(trackID.key) \(failure)",
                                   level: .info)
            }
        }
        let existingGoodLyrics = [facts?.lyrics, sidecarLyrics]
            .compactMap { sanitizedLyrics($0) }
            .first
        var lyricsText = existingGoodLyrics
        var fetchedLyrics = false
        if existingGoodLyrics == nil, let engine = lyrics, duration > 0 {
            let outcome = await engine.lyrics(for: item.track, audioDuration: duration)
            if case .loaded(let document) = outcome,
               LyricsPolicy.isTrustworthy(document, audioDuration: duration) {
                let rendered = LyricsParsing.lrcText(document)
                if !rendered.isEmpty {
                    do {
                        _ = try await files.write(Data(rendered.utf8), path: lyricsPath)
                        lyricsText = rendered
                        fetchedLyrics = true
                    } catch {
                        diagnostics.record("metadata.auto-lyrics-write-failed \(trackID.key)",
                                           level: .warning)
                    }
                }
            }
        }

        // ── 封面：内嵌或旁车缺一个就经唯一 CoverResolver + 图片管线取本地字节 ──
        let coverPath = LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: fileName)
        let hasCoverSidecar = await files.exists(at: coverPath)
        var coverData: Data?
        if hasCoverSidecar {
            do {
                coverData = try await store.read(at: coverPath)
            } catch let failure {
                diagnostics.record("metadata.auto-cover-read-failed \(trackID.key) \(failure)",
                                   level: .info)
            }
        }
        let hasEmbeddedCover = facts?.hasCover == true
        var fetchedCover = false
        if (!hasEmbeddedCover || !hasCoverSidecar || coverData == nil),
           let resolver = coverResolver, let loader = images {
            let resolution = await resolver.cover(
                for: CoverQuery(track: item.track, existingURL: item.track.coverURL))
            if let imageURL = resolution.imageURLString,
               case .data(let data) = await loader.load(
                urlString: imageURL,
                maxPixel: LocalLibraryPolicies.Writeback.autoFillCoverMaxPixel) {
                coverData = data
                if !hasCoverSidecar {
                    do {
                        _ = try await files.write(data, path: coverPath)
                        fetchedCover = true
                    } catch {
                        diagnostics.record("metadata.auto-cover-write-failed \(trackID.key)",
                                           level: .warning)
                    }
                }
            }
        }
        if fetchedCover {
            diagnostics.record("metadata.auto-cover \(trackID.key)", level: .info)
        }

        // 记录里的封面地址指向本地旁车（离线可见；播放页/列表不再依赖远端 URL）。
        if await files.exists(at: coverPath), item.track.coverURL != coverPath {
            let updated = DisplayedTrack(id: item.track.id, title: item.track.title,
                                         artists: item.track.artists, album: item.track.album,
                                         duration: item.track.duration, coverURL: coverPath,
                                         platform: item.track.platform)
            await records.updateTrack(trackID, track: updated)
            item.track = updated
        }

        // ── 写坏词闸：只有好词才允许进标签；坏/缺词宁可不写 ──
        let lyricsForTags = sanitizedLyrics(lyricsText)
        let missingTag = facts == nil
            || (facts?.title ?? "").isEmpty || (facts?.artist ?? "").isEmpty
            || (facts?.album ?? "").isEmpty
        let coverNeedsEmbed = !hasEmbeddedCover && coverData != nil
        guard fetchedLyrics || fetchedCover || missingTag || coverNeedsEmbed else { return }

        let fields = TagFieldSet(title: item.track.title, artist: item.track.artistLine,
                                 album: item.track.album, lyrics: lyricsForTags,
                                 coverData: coverData,
                                 container: item.container ?? facts?.container ?? .unknown,
                                 duration: item.track.duration)
        let outcome = await writer.write(fields, toPath: url.path)
        switch outcome {
        case .written:
            diagnostics.record("metadata.auto-written \(trackID.key)", level: .info)
        case .sidecarOnly:
            await writeSidecars(for: item, fields: fields)
        case .failed(let failure):
            diagnostics.record("metadata.auto-write-failed \(trackID.key) \(failure)",
                               level: .warning)
        }
        if let refreshed = await records.record(for: trackID) {
            let newFacts = await readFacts(for: refreshed)
            await records.updateLocalState(trackID, meta: nil, facts: newFacts)
        }
    }

    /// 启动回填只挑「确实缺项/坏词」的记录（用缓存的文件真值筛，避免启动时重读 680 个大文件）。
    public func autoFillMissingMetadata() async {
        await start()
        let items = await records.records()
        var filled = 0
        for item in items where needsAutoFill(item) {
            await autoFillMetadata(for: item.track.id)
            filled += 1
        }
        diagnostics.record("metadata.backfill-done selected=\(filled)", level: .info)
    }

    private func needsAutoFill(_ item: DownloadItem) -> Bool {
        guard item.status == .completed, item.fileMissing != true,
              item.localPath != nil, item.fileName != nil else { return false }
        guard let facts = item.fileFacts else { return true }
        if facts.unreadable { return false }
        if (facts.title ?? "").isEmpty, !item.track.title.isEmpty { return true }
        if (facts.artist ?? "").isEmpty, !item.track.artists.isEmpty { return true }
        if (facts.album ?? "").isEmpty, !item.track.album.isEmpty { return true }
        if !facts.hasCover { return true }
        guard let lyrics = facts.lyrics, !lyrics.isEmpty else { return true }
        guard let document = LyricsParsing.lrc(lyrics, source: .local) else { return true }
        if LyricsPolicy.qualityIssue(document) != nil { return true }
        return false
    }
}
