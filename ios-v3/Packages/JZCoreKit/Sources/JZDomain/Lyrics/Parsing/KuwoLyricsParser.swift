import Foundation
import JZCore

public enum KuwoLyricsParser {
    public static func parse(_ data: Data, song: DisplayedTrack) -> LyricsFetchResult {
        guard let root = LyricsSourceJSON.object(data),
              LyricsSourceJSON.int(root["code"]) == 200,
              let payload = root["data"] as? [String: Any],
              let list = payload["lrclist"] as? [[String: Any]] else {
            return LyricsSourceDocument.empty()
        }
        var lines: [LyricLine] = []
        for item in list {
            guard let text = item["lineLyric"] as? String,
                  let start = startMilliseconds(item["time"]) else { continue }
            let cleaned = LyricsCleaning.cleanLine(text)
            guard !cleaned.isEmpty else { continue }
            lines.append(LyricLine(startMs: start, text: cleaned))
        }
        guard let document = LyricsSourceDocument.make(lines, source: .kuwo,
                                                       declaredDuration: nil) else {
            return LyricsSourceDocument.empty()
        }
        return LyricsSourceDocument.result(document, role: .official, claimedIdentity: nil)
    }

    private static func startMilliseconds(_ raw: Any?) -> Int? {
        let value: Double
        if let number = raw as? NSNumber {
            value = number.doubleValue
        } else if let text = raw as? String,
                  let parsed = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)) {
            value = parsed
        } else {
            return nil
        }
        guard value.isFinite, value >= 0 else { return nil }
        return milliseconds(fromTimeInterval: value)
    }
}
