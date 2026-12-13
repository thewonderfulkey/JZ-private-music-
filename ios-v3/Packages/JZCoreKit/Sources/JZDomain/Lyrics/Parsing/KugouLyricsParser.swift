import Foundation
import JZCore

public struct KugouLyricsCandidate: Equatable, Sendable {
    public let id: String
    public let accessKey: String
    public let song: String
    public let singer: String
    public let duration: TimeInterval

    public init(id: String, accessKey: String, song: String, singer: String,
                duration: TimeInterval) {
        self.id = id
        self.accessKey = accessKey
        self.song = song
        self.singer = singer
        self.duration = duration
    }
}

public enum KugouLyricsSearchParser {
    public static func candidates(_ data: Data) -> [KugouLyricsCandidate] {
        guard let root = LyricsSourceJSON.object(data),
              let list = root["candidates"] as? [[String: Any]] else { return [] }
        return list.compactMap { item in
            guard let id = LyricsSourceJSON.string(item["id"]),
                  let accessKey = LyricsSourceJSON.string(item["accesskey"]),
                  let song = LyricsSourceJSON.string(item["song"]) else { return nil }
            let durationMs = LyricsSourceJSON.double(item["duration"]) ?? 0
            return KugouLyricsCandidate(id: id, accessKey: accessKey, song: song,
                                        singer: LyricsSourceJSON.string(item["singer"]) ?? "",
                                        duration: durationMs > 0 ? durationMs / 1000 : 0)
        }
    }

    public static func best(_ candidates: [KugouLyricsCandidate],
                            song: DisplayedTrack) -> KugouLyricsCandidate? {
        var picked: KugouLyricsCandidate?
        var pickedDelta = Double.greatestFiniteMagnitude
        for candidate in candidates {
            let reference = RecordingRef(
                title: candidate.song,
                artists: SearchText.splitArtists(candidate.singer),
                duration: candidate.duration > 0 ? candidate.duration : nil
            )
            guard LyricsSourceIdentity.admits(reference, role: .nameSearch, song: song) else {
                continue
            }
            let delta = abs(candidate.duration - song.duration)
            if picked == nil || delta < pickedDelta {
                picked = candidate
                pickedDelta = delta
            }
        }
        return picked
    }
}

public enum KugouLyricsDownloadParser {
    public static func parse(_ data: Data, candidate: KugouLyricsCandidate,
                             song: DisplayedTrack) -> LyricsFetchResult {
        guard let root = LyricsSourceJSON.object(data),
              let content = LyricsSourceJSON.string(root["content"]),
              let cipher = Data(base64Encoded: content) else {
            return LyricsSourceDocument.empty()
        }
        let document: LyricsDocument
        do {
            document = try LyricsParsing.krc(cipher, source: .kugou)
        } catch {
            return LyricsSourceDocument.empty()
        }
        let declared = candidate.duration > 0 ? candidate.duration : nil
        let sanitized = LyricsCleaning.sanitize(
            LyricsDocument(lines: document.lines, source: .kugou,
                           declaredDuration: declared)
        )
        guard !sanitized.isEmpty else { return LyricsSourceDocument.empty() }
        let reference = RecordingRef(title: candidate.song,
                                     artists: SearchText.splitArtists(candidate.singer),
                                     duration: declared)
        return LyricsSourceDocument.result(sanitized, role: .nameSearch,
                                           claimedIdentity: reference)
    }
}
