import Foundation
import JZCore

public enum LrclibLyricsParser {
    public static func parseGet(_ data: Data, song: DisplayedTrack) -> LyricsFetchResult {
        guard let root = LyricsSourceJSON.object(data), let track = track(root) else {
            return LyricsSourceDocument.empty()
        }
        return result(for: track)
    }

    public static func parseSearch(_ data: Data, song: DisplayedTrack) -> LyricsFetchResult {
        guard let list = LyricsSourceJSON.array(data) else {
            return LyricsSourceDocument.empty()
        }
        let tracks = list.compactMap(track)
        guard let best = best(tracks, song: song) else {
            return LyricsSourceDocument.empty()
        }
        return result(for: best)
    }

    private struct Track {
        let title: String
        let artist: String
        let album: String
        let duration: TimeInterval
        let syncedLyrics: String
        let instrumental: Bool
    }

    private static func track(_ json: [String: Any]) -> Track? {
        guard let title = LyricsSourceJSON.string(json["trackName"]),
              let synced = LyricsSourceJSON.string(json["syncedLyrics"]) else { return nil }
        let duration = max(LyricsSourceJSON.double(json["duration"]) ?? 0, 0)
        return Track(title: title,
                     artist: LyricsSourceJSON.string(json["artistName"]) ?? "",
                     album: LyricsSourceJSON.string(json["albumName"]) ?? "",
                     duration: duration,
                     syncedLyrics: synced,
                     instrumental: (json["instrumental"] as? Bool) ?? false)
    }

    private static func best(_ tracks: [Track], song: DisplayedTrack) -> Track? {
        var picked: Track?
        var pickedDelta = Double.greatestFiniteMagnitude
        for track in tracks where !track.instrumental {
            guard LyricsSourceIdentity.admits(claimed(track), role: .community,
                                              song: song) else { continue }
            let delta = timeDelta(track, song: song)
            if picked == nil || delta < pickedDelta {
                picked = track
                pickedDelta = delta
            }
        }
        return picked
    }

    private static func result(for track: Track) -> LyricsFetchResult {
        guard !track.instrumental,
              let document = LyricsParsing.lrc(track.syncedLyrics, source: .lrclib) else {
            return LyricsSourceDocument.empty()
        }
        let declared = track.duration > 0 ? track.duration : nil
        let sanitized = LyricsCleaning.sanitize(
            LyricsDocument(lines: document.lines, source: .lrclib,
                           declaredDuration: declared))
        guard !sanitized.isEmpty else { return LyricsSourceDocument.empty() }
        return LyricsSourceDocument.result(sanitized, role: .community,
                                           claimedIdentity: claimed(track))
    }

    private static func claimed(_ track: Track) -> RecordingRef {
        LyricsSourceIdentity.reference(title: track.title,
                                       artists: SearchText.splitArtists(track.artist),
                                       album: track.album,
                                       duration: track.duration > 0 ? track.duration : nil)
    }

    private static func timeDelta(_ track: Track, song: DisplayedTrack) -> Double {
        guard track.duration > 0, song.duration > 0 else {
            return .greatestFiniteMagnitude
        }
        return abs(track.duration - song.duration)
    }
}
