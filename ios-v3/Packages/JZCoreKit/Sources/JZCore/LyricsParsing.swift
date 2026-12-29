import Foundation

public enum LyricsParsing {
    /// 已过闸的歌词文档 → 可写入旁车/标签的行级 LRC 文本（唯一渲染口径）。
    /// 逐字时间不写入 LRC（LRC 只有行级时间戳）；行按时间升序，空文本行跳过。
    public static func lrcText(_ document: LyricsDocument) -> String {
        document.lines
            .filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { $0.startMs < $1.startMs }
            .map { line in
                let ms = max(0, line.startMs)
                let minutes = ms / LyricsPolicies.millisecondsPerMinute
                let seconds = (ms % LyricsPolicies.millisecondsPerMinute)
                    / LyricsPolicies.millisecondsPerSecond
                let centiseconds = (ms % LyricsPolicies.millisecondsPerSecond)
                    / (LyricsPolicies.millisecondsPerSecond
                       / LyricsPolicies.centisecondsPerSecond)
                return String(format: "[%02d:%02d.%02d]%@",
                              minutes, seconds, centiseconds, line.text)
            }
            .joined(separator: "\n")
    }

    public static func lrc(_ text: String, source: LyricsSourceID) -> LyricsDocument? {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let offset = lrcOffsetMilliseconds(text)
        var lines: [LyricLine] = []
        for raw in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(raw)
            let stamps = timeStamps(line)
            guard !stamps.isEmpty, let closing = line.lastIndex(of: "]") else { continue }
            let content = String(line[line.index(after: closing)...])
            let cleaned = LyricsCleaning.cleanLine(content)
            guard !cleaned.isEmpty else { continue }
            for stamp in stamps {
                lines.append(LyricLine(startMs: max(0, stamp - offset), text: cleaned))
            }
        }
        guard !lines.isEmpty else { return nil }
        let document = LyricsCleaning.sanitize(LyricsDocument(lines: lines, source: source))
        return document.isEmpty ? nil : document
    }

    public static func krc(_ cipher: Data, source: LyricsSourceID) throws(AppFailure) -> LyricsDocument {
        let plain = try LyricsCrypto.krcDecrypt(cipher)
        guard let text = String(data: plain, encoding: .utf8) else { throw AppFailure.decodeFailed }
        var lines = krcLines(text)
        if lines.isEmpty { lines = fallbackLines(text, style: .angle) }
        return try document(lines, source: source)
    }

    public static func qrc(_ hex: String, source: LyricsSourceID) throws(AppFailure) -> LyricsDocument {
        let plain = try LyricsCrypto.qrcDecrypt(hex: hex)
        guard let text = String(data: plain, encoding: .utf8) else { throw AppFailure.decodeFailed }
        guard let content = qrcLyricContent(text) else { throw AppFailure.decodeFailed }
        var lines = qrcLines(content)
        if lines.isEmpty { lines = fallbackLines(content, style: .parenthesis) }
        return try document(lines, source: source)
    }

    private static func document(_ lines: [LyricLine],
                                 source: LyricsSourceID) throws(AppFailure) -> LyricsDocument {
        let sanitized = LyricsCleaning.sanitize(LyricsDocument(lines: lines, source: source))
        guard !sanitized.isEmpty else { throw AppFailure.decodeFailed }
        return sanitized
    }

    private static func krcLines(_ text: String) -> [LyricLine] {
        var lines: [LyricLine] = []
        for raw in text.split(separator: "\n", omittingEmptySubsequences: false) {
            guard let timed = timedLine(raw) else { continue }
            let words = krcWords(timed.content, lineStart: timed.startMs)
            guard !words.isEmpty else { continue }
            let text = LyricsCleaning.cleanLine(words.map(\.text).joined())
            guard !text.isEmpty else { continue }
            lines.append(LyricLine(startMs: timed.startMs, text: text, words: words))
        }
        return lines
    }

    private static func qrcLines(_ content: String) -> [LyricLine] {
        var lines: [LyricLine] = []
        for raw in content.split(separator: "\n", omittingEmptySubsequences: false) {
            guard let timed = timedLine(raw) else { continue }
            let words = qrcWords(timed.content, lineStart: timed.startMs)
            guard !words.isEmpty else { continue }
            let text = LyricsCleaning.cleanLine(words.map(\.text).joined())
            guard !text.isEmpty else { continue }
            lines.append(LyricLine(startMs: timed.startMs, text: text, words: words))
        }
        return lines
    }

    private enum TagStyle {
        case angle
        case parenthesis
    }

    private static func fallbackLines(_ text: String, style: TagStyle) -> [LyricLine] {
        var lines: [LyricLine] = []
        for raw in text.split(separator: "\n", omittingEmptySubsequences: false) {
            guard let timed = timedLine(raw) else { continue }
            let content: String
            switch style {
            case .angle:
                content = removingAngleTags(timed.content)
            case .parenthesis:
                content = removingParenTags(timed.content)
            }
            let cleaned = LyricsCleaning.cleanLine(content)
            guard !cleaned.isEmpty else { continue }
            lines.append(LyricLine(startMs: timed.startMs, text: cleaned))
        }
        return lines
    }

    private struct TimedLine {
        let startMs: Int
        let content: String
    }

    private static func timedLine(_ raw: Substring) -> TimedLine? {
        let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard line.hasPrefix("["), let closing = line.firstIndex(of: "]") else { return nil }
        let header = line[line.index(after: line.startIndex)..<closing]
        let parts = header.split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count >= 2, let start = Int(parts[0]), Int(parts[1]) != nil,
              start >= 0 else { return nil }
        return TimedLine(startMs: start, content: String(line[line.index(after: closing)...]))
    }

    private static func krcWords(_ content: String, lineStart: Int) -> [LyricWord] {
        var words: [LyricWord] = []
        var searchStart = content.startIndex
        while let open = content[searchStart...].firstIndex(of: "<") {
            guard let close = content[open...].firstIndex(of: ">") else { break }
            let header = content[content.index(after: open)..<close]
            let parts = header.split(separator: ",", omittingEmptySubsequences: false)
            guard parts.count >= 2, let relative = Int(parts[0]),
                  let duration = Int(parts[1]) else {
                searchStart = content.index(after: open)
                continue
            }
            let textStart = content.index(after: close)
            let nextOpen = content[textStart...].firstIndex(of: "<") ?? content.endIndex
            let text = String(content[textStart..<nextOpen])
            if !text.isEmpty {
                words.append(LyricWord(text: text, startMs: lineStart + relative,
                                       durationMs: duration))
            }
            searchStart = nextOpen
        }
        return words
    }

    private static func qrcWords(_ content: String, lineStart: Int) -> [LyricWord] {
        var raw: [(text: String, start: Int, duration: Int)] = []
        var cursor = content.startIndex
        while let open = content[cursor...].firstIndex(of: "(") {
            guard let close = content[open...].firstIndex(of: ")") else { break }
            let inside = content[content.index(after: open)..<close]
            let parts = inside.split(separator: ",", omittingEmptySubsequences: false)
            if parts.count >= 2, let start = Int(parts[0]), let duration = Int(parts[1]) {
                let text = String(content[cursor..<open])
                if !text.isEmpty, text != "\r" {
                    raw.append((text, start, duration))
                }
                cursor = content.index(after: close)
            } else {
                cursor = content.index(after: open)
            }
        }
        guard let first = raw.first else { return [] }
        let base = first.start < lineStart ? lineStart : 0
        return raw.map {
            LyricWord(text: $0.text, startMs: base + $0.start, durationMs: $0.duration)
        }
    }

    private static func qrcLyricContent(_ text: String) -> String? {
        guard let marker = text.range(of: "LyricContent=\"") else { return nil }
        let start = marker.upperBound
        guard let closing = text[start...].firstIndex(of: "\"") else { return nil }
        return String(text[start..<closing])
    }

    private static func removingAngleTags(_ text: String) -> String {
        var output = String()
        var inside = false
        for character in text {
            if character == "<" {
                inside = true
                continue
            }
            if character == ">" {
                inside = false
                continue
            }
            if !inside { output.append(character) }
        }
        return output
    }

    private static func removingParenTags(_ text: String) -> String {
        let characters = Array(text)
        var output = String()
        var index = 0
        while index < characters.count {
            guard characters[index] == "(" else {
                output.append(characters[index])
                index += 1
                continue
            }
            guard let closing = characters[(index + 1)...].firstIndex(of: ")") else {
                output.append(characters[index])
                index += 1
                continue
            }
            let inside = String(characters[(index + 1)..<closing])
            let parts = inside.split(separator: ",", omittingEmptySubsequences: false)
            if parts.count >= 2, Int(parts[0]) != nil, Int(parts[1]) != nil {
                index = closing + 1
            } else {
                output.append(characters[index])
                index += 1
            }
        }
        return output
    }

    private static func timeStamps(_ line: String) -> [Int] {
        let characters = Array(line)
        var result: [Int] = []
        var index = 0
        while index < characters.count {
            guard characters[index] == "[" else {
                index += 1
                continue
            }
            var cursor = index + 1
            var minutes = 0
            var minuteDigits = 0
            while cursor < characters.count, let digit = characters[cursor].wholeNumberValue,
                  minuteDigits < 2 {
                minutes = minutes * 10 + digit
                cursor += 1
                minuteDigits += 1
            }
            guard minuteDigits > 0, cursor < characters.count,
                  characters[cursor] == ":" else {
                index += 1
                continue
            }
            cursor += 1
            var seconds = 0
            var secondDigits = 0
            while cursor < characters.count, let digit = characters[cursor].wholeNumberValue,
                  secondDigits < 2 {
                seconds = seconds * 10 + digit
                cursor += 1
                secondDigits += 1
            }
            guard secondDigits > 0 else {
                index += 1
                continue
            }
            var fraction = 0
            var fractionDigits = 0
            if cursor < characters.count, characters[cursor] == "." {
                cursor += 1
                while cursor < characters.count,
                      let digit = characters[cursor].wholeNumberValue, fractionDigits < 3 {
                    fraction = fraction * 10 + digit
                    cursor += 1
                    fractionDigits += 1
                }
                guard fractionDigits > 0 else {
                    index += 1
                    continue
                }
                while fractionDigits < 3 {
                    fraction *= 10
                    fractionDigits += 1
                }
            }
            guard cursor < characters.count, characters[cursor] == "]" else {
                index += 1
                continue
            }
            result.append(minutes * 60_000 + seconds * 1_000 + fraction)
            index = cursor + 1
        }
        return result
    }

    private static func lrcOffsetMilliseconds(_ text: String) -> Int {
        guard let tag = text.range(of: "[offset:", options: .caseInsensitive) else { return 0 }
        let characters = Array(text[tag.upperBound...])
        var index = 0
        while index < characters.count, characters[index] == " " || characters[index] == "\t" {
            index += 1
        }
        var sign = 1
        if index < characters.count, characters[index] == "+" {
            index += 1
        } else if index < characters.count, characters[index] == "-" {
            sign = -1
            index += 1
        }
        var value = 0
        var digits = 0
        while index < characters.count, let digit = characters[index].wholeNumberValue {
            value = value * 10 + digit
            index += 1
            digits += 1
        }
        guard digits > 0 else { return 0 }
        while index < characters.count, characters[index] == " " || characters[index] == "\t" {
            index += 1
        }
        guard index < characters.count, characters[index] == "]" else { return 0 }
        return sign * value
    }
}
