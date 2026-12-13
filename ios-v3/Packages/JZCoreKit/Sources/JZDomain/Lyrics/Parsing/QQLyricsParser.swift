import Foundation
import JZCore

public enum QQLyricsParser {
    public static func parse(_ data: Data, song: DisplayedTrack) -> LyricsFetchResult {
        guard let root = LyricsSourceJSON.object(data),
              LyricsSourceJSON.int(root["retcode"]) == 0,
              let lyric = LyricsSourceJSON.string(root["lyric"]),
              let document = LyricsParsing.lrc(lyric, source: .qq) else {
            return LyricsSourceDocument.empty()
        }
        return LyricsSourceDocument.result(document, role: .official, claimedIdentity: nil)
    }
}
