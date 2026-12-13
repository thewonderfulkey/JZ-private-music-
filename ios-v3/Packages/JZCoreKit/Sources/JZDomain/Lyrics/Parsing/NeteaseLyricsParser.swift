import Foundation
import JZCore

public enum NeteaseLyricsParser {
    public static func parse(_ data: Data, song: DisplayedTrack) -> LyricsFetchResult {
        guard let root = LyricsSourceJSON.object(data),
              LyricsSourceJSON.int(root["code"]) == 200 else {
            return LyricsSourceDocument.empty()
        }
        if let yrc = LyricsSourceJSON.nestedString(root, "yrc", "lyric") {
            let lines = wordLines(yrc)
            if let document = LyricsSourceDocument.make(lines, source: .netease,
                                                         declaredDuration: nil) {
                return LyricsSourceDocument.result(document, role: .official,
                                                   claimedIdentity: nil)
            }
        }
        guard let lrc = LyricsSourceJSON.nestedString(root, "lrc", "lyric"),
              let document = LyricsParsing.lrc(lrc, source: .netease) else {
            return LyricsSourceDocument.empty()
        }
        return LyricsSourceDocument.result(document, role: .official, claimedIdentity: nil)
    }

    private static func wordLines(_ text: String) -> [LyricLine] {
        var lines: [LyricLine] = []
        for raw in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("["), let closing = line.firstIndex(of: "]") else { continue }
            let body = line[line.index(after: closing)...]
            var words: [LyricWord] = []
            var cursor = body.startIndex
            while let open = body[cursor...].firstIndex(of: "(") {
                guard let close = body[open...].firstIndex(of: ")") else { break }
                guard let stamp = wordStamp(body[body.index(after: open)..<close]) else {
                    cursor = body.index(after: open)
                    continue
                }
                let textStart = body.index(after: close)
                let nextOpen = body[textStart...].firstIndex(of: "(") ?? body.endIndex
                if textStart < nextOpen {
                    words.append(LyricWord(text: String(body[textStart..<nextOpen]),
                                           startMs: stamp.start, durationMs: stamp.duration))
                }
                cursor = nextOpen
            }
            guard !words.isEmpty else { continue }
            let joined = words.map(\.text).joined()
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !joined.isEmpty else { continue }
            lines.append(LyricLine(startMs: words[0].startMs, text: joined, words: words))
        }
        return lines
    }

    private static func wordStamp(_ raw: Substring) -> (start: Int, duration: Int)? {
        let parts = raw.split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count >= 2, let start = Int(parts[0]), let duration = Int(parts[1]),
              start >= 0, duration >= 0 else { return nil }
        return (start, duration)
    }
}
