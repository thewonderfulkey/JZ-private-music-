import Foundation








struct LyricsMeta: Equatable, Sendable {
    var title: String = ""
    var artist: String = ""
    var album: String = ""

    var durationMs: Int = 0

    var offsetMs: Int = 0


    var hasHeader: Bool { !title.isEmpty || !artist.isEmpty || durationMs > 0 }
}






enum LyricsCleaning {




    static func cleanArtist(_ singer: String) -> String {
        let parts = singer.split(whereSeparator: { "/／、,，;；".contains($0) })
        return parts.first.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
    }







    private static let metaTag = Pattern.make(
        "\\[([A-Za-z][A-Za-z0-9_]*)\\s*:\\s*([^\\]\\r\\n]*)\\]", options: [.caseInsensitive])





    static func meta(_ text: String) -> LyricsMeta {
        var out = LyricsMeta()
        guard !text.isEmpty else { return out }
        let ns = text as NSString
        for m in metaTag.matches(in: text, range: NSRange(location: 0, length: ns.length))
        where m.numberOfRanges >= 3 {
            let key = ns.substring(with: m.range(at: 1)).lowercased()
            let value = ns.substring(with: m.range(at: 2))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { continue }
            switch key {
            case "ti":
                if out.title.isEmpty { out.title = stripArtistSuffix(value) }
            case "ar":
                if out.artist.isEmpty { out.artist = value }
            case "al":
                if out.album.isEmpty { out.album = value }
            case "total", "length", "duration":

                if out.durationMs == 0 { out.durationMs = parseMetaDurationMs(value) }
            default:
                break
            }
        }
        out.offsetMs = lrcOffsetMs(text)
        return out
    }




    private static let titleArtistSeparators = [" - ", " – ", " — ", " － ", "－", "—"]

    private static func stripArtistSuffix(_ title: String) -> String {
        for separator in titleArtistSeparators {
            guard let range = title.range(of: separator) else { continue }
            let head = String(title[..<range.lowerBound])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let tail = String(title[range.upperBound...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !head.isEmpty && !tail.isEmpty { return head }
        }
        return title
    }






    private static func parseMetaDurationMs(_ raw: String) -> Int {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return 0 }
        if text.contains(":") {
            let parts = text.split(separator: ":")
                .map { String($0).trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2 || parts.count == 3 else { return 0 }
            var seconds = 0.0
            for part in parts {

                guard let value = Double(part.replacingOccurrences(of: ",", with: ".")),
                      value >= 0 else { return 0 }
                seconds = seconds * 60 + value
            }
            return seconds > 0 ? Int((seconds * 1000).rounded()) : 0
        }
        guard let value = Double(text), value > 0 else { return 0 }
        return value > 10_000 ? Int(value.rounded()) : Int((value * 1000).rounded())
    }










    static func isBroken(_ text: String) -> Bool {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        var hasBad = false
        var hasCJK = false
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if v >= 0x4E00 && v <= 0x9FFF { hasCJK = true }
            if isBadScalar(v) { hasBad = true }
            if hasBad && hasCJK { return true }
        }
        return false
    }

    private static func isBadScalar(_ v: UInt32) -> Bool {
        switch v {
        case 0x3F, 0xFF1F, 0xFFFD, 0xFF3F, 0xFE56, 0xFE16, 0x2047, 0xFEFF,
             0xFFFE, 0xFFFF:
            return true
        case 0x25A0...0x25FF, 0xE000...0xF8FF, 0xFFF0...0xFFFD, 0xD800...0xDFFF:
            return true
        default:
            return false
        }
    }





    static func cleanLine(_ raw: String) -> String {
        let simp = TradToSimpMap.toSimplified(raw)
        var out = String()
        out.reserveCapacity(simp.count)
        for scalar in simp.unicodeScalars {
            let v = scalar.value
            if isBadScalar(v) { continue }
            if v < 0x20 || v == 0x7F { continue }
            out.unicodeScalars.append(scalar)
        }

        if out.contains("<") { return "" }

        if out.unicodeScalars.contains(where: { $0.value >= 0x4E00 && $0.value <= 0x9FFF }) {
            out = out.replacingOccurrences(of: "?", with: "").replacingOccurrences(of: "？", with: " ")
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }



    private static let timeTag = Pattern.make(
        "\\[(\\d{1,2}):(\\d{1,2})(?:\\.(\\d{1,3}))?\\]")





    private static let offsetTag = Pattern.make(
        "\\[offset:\\s*([+-]?\\d+)\\s*\\]", options: [.caseInsensitive])

    static func lrcOffsetMs(_ lrc: String) -> Int {
        let ns = lrc as NSString
        guard let m = offsetTag.firstMatch(in: lrc, range: NSRange(location: 0, length: ns.length)),
              m.numberOfRanges >= 2 else { return 0 }
        return Int(ns.substring(with: m.range(at: 1))) ?? 0
    }



    static func seekTargetMs(lineMs: Int, userOffsetMs: Int) -> Int {
        max(0, lineMs - userOffsetMs)
    }










    enum LyricSeekHold: Equatable {
        case hold
        case release
    }






    static func lyricSeekHoldDecision(positionMs: Int,
                                      lineMs: Int,
                                      toleranceMs: Int) -> LyricSeekHold {
        guard positionMs < lineMs else { return .release }
        return (lineMs - positionMs) <= max(0, toleranceMs) ? .hold : .release
    }









    static func parseYrc(_ text: String) -> [LyricLine] {
        var out: [LyricLine] = []
        for rawSub in text.split(separator: "\n") {
            let raw = rawSub.trimmingCharacters(in: .whitespaces)
            guard raw.hasPrefix("["), let close = raw.firstIndex(of: "]") else { continue }
            var body = raw[raw.index(after: close)...]
            var words: [LyricWord] = []
            while let open = body.firstIndex(of: "(") {
                guard let closeParen = body[open...].firstIndex(of: ")") else { break }
                let nums = body[body.index(after: open)..<closeParen]
                    .split(separator: ",").compactMap { Int($0) }
                let nextStart = body.index(after: closeParen)
                let nextOpen = body[nextStart...].firstIndex(of: "(") ?? body.endIndex
                let wordText = String(body[nextStart..<nextOpen])
                if nums.count >= 2, !wordText.isEmpty {
                    words.append(LyricWord(text: wordText, startMs: nums[0], durMs: nums[1]))
                }
                body = body[nextOpen...]
            }
            guard !words.isEmpty else { continue }
            let lineText = words.map(\.text).joined()
                .trimmingCharacters(in: .whitespaces)
            guard !lineText.isEmpty else { continue }
            out.append(LyricLine(timeMs: words[0].startMs, text: lineText, words: words))
        }
        return out
    }

    static func parseLrc(_ lrc: String) -> [LyricLine] {
        guard !lrc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        let offset = lrcOffsetMs(lrc)
        var out: [LyricLine] = []
        for raw in lrc.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(raw)
            let ns = line as NSString
            let matches = timeTag.matches(in: line, range: NSRange(location: 0, length: ns.length))
            guard !matches.isEmpty else { continue }
            var times: [Int] = []
            for m in matches where m.numberOfRanges >= 3 {
                let minStr = ns.substring(with: m.range(at: 1))
                let secStr = ns.substring(with: m.range(at: 2))
                var fracStr = ""
                if m.numberOfRanges > 3, m.range(at: 3).location != NSNotFound {
                    fracStr = ns.substring(with: m.range(at: 3))
                }
                let minutes = Int(minStr) ?? 0
                let seconds = Int(secStr) ?? 0

                let frac = Int(fracStr.padding(toLength: 3, withPad: "0", startingAt: 0).prefix(3)) ?? 0
                times.append(minutes * 60_000 + seconds * 1000 + frac)
            }

            guard let closeBracket = line.lastIndex(of: "]") else { continue }
            let text = String(line[line.index(after: closeBracket)...])
            let cleaned = cleanLine(text)
            guard !cleaned.isEmpty else { continue }
            for t in times {

                out.append(LyricLine(timeMs: max(0, t - offset), text: cleaned))
            }
        }
        return out.sorted { $0.timeMs < $1.timeMs }
    }










    static func alignedToAudio(_ lines: [LyricLine], declaredMs: Int, audioSec: Int)
        -> (lines: [LyricLine], ratio: Double) {
        (lines, 1)
    }






    static func lineCountsCompatible(_ reference: Int, _ candidate: Int) -> Bool {
        guard reference > 0, candidate > 0 else { return false }
        let ratio = Double(candidate) / Double(reference)
        return ratio >= 0.75 && ratio <= 1.25
    }







    static func contentVersionRejection(lines: [LyricLine], queryTitle: String) -> String? {
        for line in lines.prefix(2) {
            let text = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            if LddcMatch.versionPenalty(queryTitle: queryTitle, candidateTitle: text) > 0 {
                return "正文首行「\(text)」带查询没有的版本标签"
            }
        }
        return nil
    }







    private static let commentaryMarkers = [
        "本字幕由", "字幕技术生成", "AI字幕", "本视频", "本节目由", "点击订阅",
        "关注我们的频道", "感谢观看", "未经授权禁止", "版权所有",
    ]

    static func commentaryReason(lines: [LyricLine]) -> String? {
        for line in lines.prefix(12) {
            let text = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            if let hit = commentaryMarkers.first(where: { text.localizedCaseInsensitiveContains($0) }) {
                return "正文是字幕/文案而不是歌词（命中「\(hit)」）"
            }
        }
        return nil
    }



    static func foreignVersionReason(lines: [LyricLine], queryTitle: String) -> String? {
        commentaryReason(lines: lines) ?? contentVersionRejection(lines: lines, queryTitle: queryTitle)
    }









    static func coreTitle(_ title: String) -> String {
        let stripped = title.replacingOccurrences(of: "[（(][^）)]*[）)]", with: "",
                                                  options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return stripped.isEmpty ? title : stripped
    }

    static func selfReportReason(meta: LyricsMeta, firstLine: String?,
                                 songTitle: String, songArtist: String) -> String? {
        let title = songTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = songArtist.trimmingCharacters(in: .whitespacesAndNewlines)
        if !meta.artist.isEmpty, !artist.isEmpty {
            let a = LddcMatch.artistScore(artist, meta.artist)
            if a < LddcMatch.artistGateScore {
                return "词头 [ar:\(meta.artist)] 与播放歌手对不上（\(Int(a)) 分）"
            }
        }
        if !meta.title.isEmpty, !title.isEmpty {


            let t = max(LddcMatch.titleScore(title, meta.title),
                        LddcMatch.titleScore(title, coreTitle(meta.title)))
            if t < LddcMatch.artistGateScore {
                return "词头 [ti:\(meta.title)] 与播放歌名对不上（\(Int(t)) 分）"
            }
            if LddcMatch.versionClass(meta.title, languageCounts: false)
                != LddcMatch.versionClass(title, languageCounts: false) {
                return "词头 [ti:\(meta.title)] 是另一个版本类"
            }
            return nil
        }

        guard let firstLine, !firstLine.isEmpty else { return nil }
        let separators = [" - ", " – ", " — ", "－", "-"]
        for sep in separators {
            guard let range = firstLine.range(of: sep) else { continue }
            let head = String(firstLine[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let tail = String(firstLine[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !head.isEmpty, !tail.isEmpty else { continue }
            if !title.isEmpty,
               max(LddcMatch.titleScore(title, head),
                   LddcMatch.titleScore(title, coreTitle(head))) < LddcMatch.artistGateScore {
                return "首行「\(head)」与播放歌名对不上"
            }
            if !artist.isEmpty, LddcMatch.artistScore(artist, tail) < LddcMatch.artistGateScore {
                return "首行「\(tail)」与播放歌手对不上"
            }
            if LddcMatch.versionClass(head, languageCounts: false)
                != LddcMatch.versionClass(title, languageCounts: false) {
                return "首行「\(head)」是另一个版本类"
            }
            return nil
        }
        return nil
    }










    static func indexAt(_ lines: [LyricLine], positionMs: Int) -> Int {
        guard !lines.isEmpty else { return -1 }
        var idx = -1
        for (i, line) in lines.enumerated() {
            if line.timeMs <= positionMs { idx = i } else { break }
        }
        return idx
    }






    static func scrollAnchorIndex(_ lines: [LyricLine], positionMs: Int, leadMs: Int) -> Int {
        guard !lines.isEmpty else { return -1 }
        let lead = max(0, leadMs)
        return indexAt(lines, positionMs: positionMs + lead)
    }
}










enum LyricSearchQuery {


    static func apply(title: String, singer: String) -> (title: String, artist: String, changed: Bool) {
        let rawTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawSinger = singer.trimmingCharacters(in: .whitespacesAndNewlines)
        var t = rawTitle
        var a = rawSinger
        let hyphenSegments = t.split(whereSeparator: { "-–—".contains($0) }).count


        t = t.replacingOccurrences(of: "Converted with FlexClip", with: "",
                                   options: [.regularExpression, .caseInsensitive])
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)


        if let m = capture(#"^\s*(.+?)\s*[-–—]\s*([^-–—]+?)\s*[-_]\s*wy[_-]?\d+\s*$"#, in: t),
           m.count >= 3 {
            t = m[1]
            if a.isEmpty { a = m[2] }
        }


        t = t.replacingOccurrences(of: #"\s*[-_]\s*wy[_-]?\d+\s*$"#, with: "",
                                   options: [.regularExpression, .caseInsensitive])



        if a.isEmpty, hyphenSegments >= 3,
           let m = capture(#"^\s*(.+?)\s*[-–—]\s*([^-–—]+?)\s*[-–—]\s*([A-Za-z][A-Za-z0-9_.]*\d[A-Za-z0-9_.]*)\s*$"#, in: t),
           m.count >= 4, !isVersionTag(m[3]) {
            t = m[1]
            a = m[2]
        }


        if !a.isEmpty {
            for name in artistNames(a) {
                let esc = NSRegularExpression.escapedPattern(for: name)
                t = t.replacingOccurrences(of: "\\s*[-–—]\\s*" + esc + "\\s*[-–—]\\s*",
                                           with: "-", options: [.regularExpression, .caseInsensitive])
                t = t.replacingOccurrences(of: "\\s*[-–—]\\s*" + esc + "\\s*$",
                                           with: "", options: [.regularExpression, .caseInsensitive])
            }
        }



        if hyphenSegments >= 3, containsCJK(t),
           let m = capture(#"^(.+?)\s*[-–—]\s*([A-Za-z][A-Za-z0-9_.]*\d[A-Za-z0-9_.]*)\s*$"#, in: t),
           m.count >= 3, !isVersionTag(m[2]) {
            t = m[1]
        }


        t = t.replacingOccurrences(of: #"^[\s\-–—]+|[\s\-–—]+$"#, with: "", options: .regularExpression)
        t = t.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { t = rawTitle }
        return (t, a, t != rawTitle || a != rawSinger)
    }


    static func artistNames(_ singer: String) -> [String] {
        var out: [String] = []
        let whole = singer.trimmingCharacters(in: .whitespacesAndNewlines)
        if !whole.isEmpty { out.append(whole) }
        for part in singer.split(whereSeparator: { "/／、,，;；&".contains($0) }) {
            let s = part.trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty && !out.contains(s) { out.append(s) }
        }
        return out
    }

    private static func containsCJK(_ s: String) -> Bool {
        s.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
    }


    private static func isVersionTag(_ s: String) -> Bool {
        let low = s.lowercased()
        for tag in ["remix", "live", "inst", "dj", "demo", "cover", "acoustic", "remaster"] {
            if low.contains(tag) { return true }
        }
        return false
    }


    private static func capture(_ pattern: String, in text: String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let m = re.firstMatch(in: text, range: range) else { return nil }
        var out: [String] = []
        for i in 0..<m.numberOfRanges {
            if let r = Range(m.range(at: i), in: text) {
                out.append(String(text[r]).trimmingCharacters(in: .whitespaces))
            } else {
                out.append("")
            }
        }
        return out
    }
}
