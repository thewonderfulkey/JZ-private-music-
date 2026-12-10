import Foundation














enum LrclibLyrics {

    private static let timeout: TimeInterval = NetTimeouts.standard
    private static let minLines = 6


    struct Track: Sendable {
        let title: String
        let artist: String
        let durationSec: Int
        let syncedLyrics: String?
        let instrumental: Bool
    }


    static func fetch(_ song: Song, audioSec: Int = 0) async -> LyricsResult? {
        let title = song.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = LyricsCleaning.cleanArtist(song.singer)
        guard !title.isEmpty else { return nil }
        let target = audioSec > 0 ? audioSec : song.durationSec

        if let track = await get(title: title, artist: artist, durationSec: target),
           let result = adopt(track, song: song, target: target) {
            return result
        }
        let tracks = await search(title: title, artist: artist)
        guard let best = pickBest(tracks, queryTitle: song.name, queryArtist: song.singer,
                                 targetSec: target) else { return nil }
        return adopt(best, song: song, target: target)
    }









    static func pickBest(_ tracks: [Track], queryTitle: String, queryArtist: String,
                         targetSec: Int) -> Track? {
        var best: (track: Track, score: Double, delta: Int)?
        for track in tracks {
            guard !track.instrumental else { continue }
            guard let synced = track.syncedLyrics, !synced.isEmpty else { continue }
            guard LddcMatch.identityRejection(queryTitle: queryTitle, queryArtist: queryArtist,
                                              candidateTitle: track.title,
                                              candidateArtist: track.artist,
                                              targetSec: targetSec,
                                              candidateSec: track.durationSec) == nil else { continue }
            let score = LddcMatch.score(title: queryTitle, candidateTitle: track.title,
                                        artist: queryArtist, candidateArtist: track.artist)
            guard score > LddcMatch.minScore else { continue }
            let delta = (track.durationSec > 0 && targetSec > 0)
                ? abs(track.durationSec - targetSec) : Int.max
            let better = best == nil || score > best!.score
                || (score == best!.score && delta < best!.delta)
            if better { best = (track, score, delta) }
        }
        return best?.track
    }


    static func adopt(_ track: Track, song: Song, target: Int) -> LyricsResult? {
        let score = LddcMatch.score(title: song.name, candidateTitle: track.title,
                                    artist: song.singer, candidateArtist: track.artist)
        guard score > LddcMatch.minScore,
              LddcMatch.identityRejection(queryTitle: song.name, queryArtist: song.singer,
                                          candidateTitle: track.title,
                                          candidateArtist: track.artist,
                                          targetSec: target,
                                          candidateSec: track.durationSec) == nil else {
            return nil
        }
        guard let synced = track.syncedLyrics, !synced.isEmpty else { return nil }
        let lines = LyricsCleaning.parseLrc(synced)
        guard lines.count >= minLines else { return nil }
        guard LyricsCleaning.foreignVersionReason(lines: lines, queryTitle: song.name) == nil else {
            return nil
        }
        let note = "《\(track.title)》· LRCLIB · 候选 \(track.durationSec)s / 目标 \(target)s"
            + " · 合计 \(Int(score))"
        let aligned = LyricsCleaning.alignedToAudio(lines, declaredMs: 0, audioSec: song.durationSec)
        return LyricsResult(lines: aligned.lines, source: "LRCLIB", matchNote: note)
    }



    private static func get(title: String, artist: String, durationSec: Int) async -> Track? {
        var url = "https://lrclib.net/api/get?"
            + "track_name=" + APIClient.encode(title)
            + "&artist_name=" + APIClient.encode(artist)
        if durationSec > 0 { url += "&duration=\(durationSec)" }
        guard let json = try? await APIClient.shared.getJSON(
            url, headers: ["Accept": "application/json"], timeout: timeout) else { return nil }
        return track(json)
    }

    private static func search(title: String, artist: String) async -> [Track] {
        let url = "https://lrclib.net/api/search?q=" + APIClient.encode("\(title) \(artist)")
        guard let list = try? await APIClient.shared.getJSONArray(
            url, headers: ["Accept": "application/json"], timeout: timeout) else { return [] }
        return list.compactMap { $0 as? [String: Any] }.compactMap(track)
    }

    private static func track(_ json: [String: Any]) -> Track? {
        let title = (json["trackName"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }
        let artist = json["artistName"] as? String ?? ""
        let duration = (json["duration"] as? Double) ?? Double(json["duration"] as? Int ?? 0)
        return Track(title: title,
                     artist: artist,
                     durationSec: Int(duration.rounded()),
                     syncedLyrics: json["syncedLyrics"] as? String,
                     instrumental: json["instrumental"] as? Bool ?? false)
    }
}
