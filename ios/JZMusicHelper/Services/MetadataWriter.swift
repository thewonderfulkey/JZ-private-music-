import Foundation















extension Notification.Name {

    static let songMetadataUpdated = Notification.Name("jz.songMetadataUpdated")
}

@MainActor
enum MetadataWriter {


    static func apply(_ song: Song) {
        DownloadManager.shared.applySongMetadata(song)
        LibraryStore.shared.applySongMetadata(song)
        MyPlaylistStore.shared.applySongMetadata(song)
        NotificationCenter.default.post(name: .songMetadataUpdated, object: song)
        CrashReporter.logMetadata(
            "write | \(song.platformID) | \(song.meta?.logTag ?? "-") "
            + "| \(song.name) | \(song.singer) | \(song.album) "
            + "| locked=\(song.meta?.locked.map(\.rawValue).joined(separator: ",") ?? "-") "
            + "| cover r\(song.coverRevision)\(song.meta?.coverStale == true ? " stale" : "")")
    }



    @discardableResult
    static func applyManualEdit(to current: Song, name: String, singer: String, album: String,
                                coverPicked: Bool) async -> MatchOutcome {
        let edited = MetadataMatcher.applyingManualEdit(to: current, name: name, singer: singer,
                                                        album: album,
                                                        cover: coverPicked ? .cover : nil)
        apply(edited)
        return await rematch(edited, force: false)
    }



    @discardableResult
    static func rematch(_ song: Song, force: Bool) async -> MatchOutcome {
        var working = song
        if force {
            var meta = working.meta ?? MetaProvenance()
            meta.unlock(.cover)
            working = working.with(meta: meta)
        }

        let outcome = await MetadataIQ.match(working)
        switch outcome.verdict {
        case .auto:
            if let best = outcome.best {
                let merged = MetadataMatcher.merge(into: working, matched: best)
                apply(merged)
                await DownloadManager.shared.fillCompanionsAfterMatch(song: merged,
                                                                      preferCoverURL: best.picURL)
                return outcome
            }
            return outcome
        case .confirm:

            if let best = outcome.best {
                let suggestion = working.with(name: best.name, singer: best.singer,
                                              album: best.album, picURL: best.picURL)
                await DownloadManager.shared.setMatchSuggestion(suggestion, for: working)
            }
            CrashReporter.logMetadata(
                "confirm | \(working.platformID) | \(outcome.query) | \(String(format: "%.2f", outcome.best?.score ?? 0)) | \(outcome.detail)")
            return outcome
        case .reject:
            CrashReporter.logMetadata(
                "unmatched | \(working.platformID) | \(outcome.query) | \(outcome.candidateCount) | \(outcome.detail)")
            return outcome
        }
    }


    static func acceptSuggestion(_ suggestion: Song, for current: Song) {
        var meta = current.meta ?? MetaProvenance()
        meta.matchedID = suggestion.meta?.matchedID ?? meta.matchedID
        meta.matchedPlatform = suggestion.meta?.matchedPlatform ?? meta.matchedPlatform
        meta.score = suggestion.meta?.score ?? meta.score
        let merged = current.with(name: suggestion.name, singer: suggestion.singer,
                                  album: suggestion.album, picURL: suggestion.picURL, meta: meta)
        apply(merged)
    }


    @discardableResult
    static func resetToAuto(_ song: Song) async -> MatchOutcome {
        let reset = MetadataMatcher.resettingToAuto(song)
        apply(reset)
        return await rematch(reset, force: true)
    }



    static func coverLanded(_ song: Song) -> Song {
        let next = MetadataMatcher.markingCoverLanded(song)
        apply(next)
        return next
    }


    static func coverChanged(_ song: Song, picURL: String?) -> Song {
        var meta = song.meta ?? MetaProvenance()
        meta.coverRevision += 1
        meta.coverStale = false
        meta.lock(.cover)
        if meta.source != .manual { meta.source = .manual }
        let next = song.with(picURL: picURL ?? song.picURL, meta: meta)
        apply(next)
        return next
    }
}
