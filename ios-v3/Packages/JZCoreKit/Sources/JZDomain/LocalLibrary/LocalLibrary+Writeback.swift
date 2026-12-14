import Foundation
import JZCore

/// 写回 / 编辑 / 锁定 / 补全（M5-S3，拆文件满足 G06 类型行数上限）。
extension LocalLibrary {
    // MARK: - 对齐 / 写回

    public func alignment(for trackID: TrackID) async -> AlignmentReport? {
        guard let item = await records.record(for: trackID) else { return nil }
        return await report(for: item)
    }

    public func refreshFileFacts(for trackID: TrackID) async -> AlignmentReport? {
        guard let item = await records.record(for: trackID) else { return nil }
        let facts = await readFacts(for: item)
        if let facts {
            await records.updateLocalState(trackID, meta: item.trackMeta, facts: facts)
        }
        return AlignmentChecker.report(track: item.track, facts: facts,
                                       hasCoverSidecar: await hasCoverSidecar(for: item))
    }

    public func adoptFileTruth(for trackID: TrackID) async -> AlignmentReport? {
        guard let item = await records.record(for: trackID) else { return nil }
        guard let facts = await readFacts(for: item) else { return await report(for: item) }
        let nextTrack = AlignmentChecker.trackAdoptingFileTruth(item.track, facts: facts)
        await records.updateTrack(trackID, track: nextTrack)
        await records.updateLocalState(trackID, meta: item.trackMeta, facts: facts)
        return AlignmentChecker.report(track: nextTrack, facts: facts,
                                       hasCoverSidecar: await hasCoverSidecar(for: item))
    }

    public func writeback(_ trackIDs: [TrackID]) async -> WritebackReport {
        await start()
        writebackStopped = false
        var written: [TrackID] = []
        var sidecarOnly: [TrackID] = []
        var failed: [WritebackFailure] = []
        let total = trackIDs.count
        for (index, trackID) in trackIDs.enumerated() {
            if writebackStopped { break }
            guard let item = await records.record(for: trackID) else {
                failed.append(WritebackFailure(trackID: trackID, failure: .fileMissing))
                continue
            }
            broadcastWriteback(WritebackProgress(finished: index, total: total,
                                                 currentTitle: item.track.title))
            guard let localPath = item.localPath,
                  let url = await files.url(for: localPath) else {
                failed.append(WritebackFailure(trackID: trackID, failure: .fileMissing))
                continue
            }
            let fields = await tagFields(for: item)
            let outcome = await writer.write(fields, toPath: url.path)
            switch outcome {
            case .written:
                written.append(trackID)
                let facts = await tags.facts(atPath: url.path)
                await records.updateLocalState(trackID, meta: item.trackMeta, facts: facts)
            case .sidecarOnly:
                await writeSidecars(for: item, fields: fields)
                sidecarOnly.append(trackID)
            case .failed(let failure):
                failed.append(WritebackFailure(trackID: trackID, failure: failure))
                diagnostics.record("tag-writeback-failed", level: .warning)
            }
        }
        broadcastWriteback(WritebackProgress(finished: total, total: total,
                                             stopped: writebackStopped))
        return WritebackReport(written: written, sidecarOnly: sidecarOnly, failed: failed)
    }

    public func writebackProgress() async -> AsyncStream<WritebackProgress> {
        let (stream, continuation) = AsyncStream<WritebackProgress>.makeStream()
        let id = UUID()
        writebackContinuations[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.dropWritebackContinuation(id) }
        }
        return stream
    }

    public func stopWriteback() async {
        writebackStopped = true
    }

    func broadcastWriteback(_ progress: WritebackProgress) {
        for continuation in writebackContinuations.values {
            continuation.yield(progress)
        }
    }

    func dropWritebackContinuation(_ id: UUID) {
        writebackContinuations[id] = nil
    }

    // MARK: - 编辑 / 锁定

    public func editMetadata(for trackID: TrackID, title: String, artist: String, album: String,
                             lyrics: String?, cover: Data?) async -> AlignmentReport? {
        guard let item = await records.record(for: trackID) else { return nil }
        guard let edited = MetadataOverrides.applyingManualEdit(
            to: item.track, meta: item.trackMeta, title: title, artist: artist, album: album,
            coverChanged: cover != nil, lyricsChanged: lyrics != nil
        ) else {
            return await report(for: item)
        }
        if let cover, let fileName = item.fileName {
            let path = LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: fileName)
            do {
                _ = try await files.write(cover, path: path)
            } catch let failure {
                diagnostics.record("local-cover-sidecar-write-\(failure)", level: .warning)
            }
        }
        if let lyrics, let fileName = item.fileName {
            let path = LocalLibraryPolicies.Writeback.lyricsSidecarPath(forFileName: fileName)
            do {
                _ = try await files.write(Data(lyrics.utf8), path: path)
            } catch let failure {
                diagnostics.record("local-lyrics-sidecar-write-\(failure)", level: .warning)
            }
        }
        // 只有这次真的写入了新封面才落旁车路径；否则沿用原 coverURL（没有就保持 nil）。
        // 曾经无条件指向旁车路径，导致「只改歌名」也会把封面记录值伪造成 has（对齐误报缺失）。
        let nextCoverURL: String?
        if cover != nil, let fileName = item.fileName {
            nextCoverURL = LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: fileName)
        } else {
            nextCoverURL = item.track.coverURL
        }
        let nextTrack = DisplayedTrack(id: edited.track.id, title: edited.track.title,
                                       artists: edited.track.artists, album: edited.track.album,
                                       duration: edited.track.duration,
                                       coverURL: nextCoverURL, platform: edited.track.platform)
        await records.updateTrack(trackID, track: nextTrack)
        await records.updateLocalState(trackID, meta: edited.meta, facts: item.fileFacts)
        return AlignmentChecker.report(track: nextTrack, facts: item.fileFacts,
                                       hasCoverSidecar: await hasCoverSidecar(for: item))
    }

    public func lockedFields(for trackID: TrackID) async -> Set<MetadataField> {
        guard let item = await records.record(for: trackID) else { return [] }
        return Set((item.trackMeta?.locked ?? []).compactMap(MetadataField.init(rawValue:)))
    }

    public func setLocked(_ field: MetadataField, locked: Bool, for trackID: TrackID) async {
        guard let item = await records.record(for: trackID) else { return }
        var meta = item.trackMeta ?? TrackMeta(source: "local-import")
        if locked {
            if !meta.locked.contains(field.rawValue) { meta.locked.append(field.rawValue) }
        } else {
            meta.locked.removeAll { $0 == field.rawValue }
        }
        await records.updateLocalState(trackID, meta: meta, facts: item.fileFacts)
    }

    public func rematch(for trackID: TrackID) async -> AlignmentReport? {
        guard let item = await records.record(for: trackID) else { return nil }
        guard let facts = await readFacts(for: item) else { return await report(for: item) }
        guard let matched = await matching.match(for: facts) else {
            diagnostics.record("local-rematch-no-match", level: .info)
            return await report(for: item)
        }
        let merged = MetadataOverrides.merging(matched, into: item.track, meta: item.trackMeta)
        var meta = merged.meta
        meta.matchedPlatform = matched.platform.rawValue
        meta.matchedID = matched.id.raw
        meta.source = "auto-matched"
        await records.updateTrack(trackID, track: merged.track)
        await records.updateLocalState(trackID, meta: meta, facts: facts)
        return AlignmentChecker.report(track: merged.track, facts: facts,
                                       hasCoverSidecar: await hasCoverSidecar(for: item))
    }

    // MARK: - 补全

    public func completionStatus() async -> CompletionStatus {
        await queue.status()
    }

    public func runCompletion() async -> CompletionStatus {
        await start()
        let pending = await queue.pending(limit: LocalLibraryPolicies.Completion.perRunBudget)
        for trackID in pending {
            await queue.markProcessing(trackID)
            guard let item = await records.record(for: trackID),
                  let facts = await readFacts(for: item), !facts.unreadable else {
                await queue.markFailed(trackID, error: "unreadable")
                continue
            }
            guard let matched = await matching.match(for: facts) else {
                await queue.markFailed(trackID, error: "no-match")
                continue
            }
            let merged = MetadataOverrides.merging(matched, into: item.track, meta: item.trackMeta)
            var meta = merged.meta
            meta.matchedPlatform = matched.platform.rawValue
            meta.matchedID = matched.id.raw
            meta.source = "auto-matched"
            await records.updateTrack(trackID, track: merged.track)
            await records.updateLocalState(trackID, meta: meta, facts: facts)
            await queue.markDone(trackID)
        }
        return await queue.status()
    }

}