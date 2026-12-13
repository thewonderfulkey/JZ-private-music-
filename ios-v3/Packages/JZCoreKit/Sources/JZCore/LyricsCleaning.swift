import Foundation

public enum LyricsCleaning {
    public static func isCorrupted(_ text: String) -> Bool {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        var hasBad = false
        var hasCJK = false
        for scalar in text.unicodeScalars {
            if cjkRange.contains(scalar.value) { hasCJK = true }
            if isBadScalar(scalar.value) { hasBad = true }
            if hasBad && hasCJK { return true }
        }
        return false
    }

    public static func cleanLine(_ text: String) -> String {
        let simplified = TextFold.toSimplified(text)
        var output = String()
        output.reserveCapacity(simplified.count)
        for scalar in simplified.unicodeScalars {
            let value = scalar.value
            if isBadScalar(value) { continue }
            if value < 0x20 || value == 0x7F { continue }
            output.unicodeScalars.append(scalar)
        }
        if output.contains("<") { return "" }
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func cleanArtist(_ raw: String) -> String {
        let parts = raw.split(whereSeparator: { artistSeparators.contains($0) })
        return parts.first.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
    }

    public static func sanitize(_ document: LyricsDocument) -> LyricsDocument {
        var entries: [(order: Int, line: LyricLine)] = []
        for (order, line) in document.lines.enumerated() {
            guard let cleaned = sanitizedLine(line) else { continue }
            entries.append((order, cleaned))
        }
        entries.sort { lhs, rhs in
            if lhs.line.startMs != rhs.line.startMs { return lhs.line.startMs < rhs.line.startMs }
            return lhs.order < rhs.order
        }
        return LyricsDocument(lines: entries.map(\.line), source: document.source,
                              alignment: document.alignment,
                              declaredDuration: document.declaredDuration)
    }

    private static func sanitizedLine(_ line: LyricLine) -> LyricLine? {
        guard !line.words.isEmpty else {
            let text = cleanLine(line.text)
            guard !text.isEmpty, !isCorrupted(text) else { return nil }
            return LyricLine(startMs: max(0, line.startMs), text: text)
        }
        var parts: [LyricWord] = []
        parts.reserveCapacity(line.words.count)
        for word in line.words {
            let text = filteredWordText(word.text)
            guard !text.isEmpty else { continue }
            parts.append(LyricWord(text: text, startMs: max(0, word.startMs),
                                   durationMs: max(0, word.durationMs)))
        }
        trimLineEdges(&parts)
        guard !parts.isEmpty else { return nil }
        let text = parts.map(\.text).joined()
        guard !text.contains("<") else { return nil }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !isCorrupted(text) else { return nil }
        return LyricLine(startMs: max(0, line.startMs), text: text, words: parts)
    }

    private static func filteredWordText(_ text: String) -> String {
        let simplified = TextFold.toSimplified(text)
        var output = String()
        output.reserveCapacity(simplified.count)
        for scalar in simplified.unicodeScalars {
            let value = scalar.value
            if isBadScalar(value) { continue }
            if value < 0x20 || value == 0x7F { continue }
            output.unicodeScalars.append(scalar)
        }
        return output
    }

    private static func trimLineEdges(_ words: inout [LyricWord]) {
        while let first = words.first {
            let trimmed = String(first.text.drop(while: { $0.isWhitespace }))
            if trimmed.isEmpty {
                words.removeFirst()
                continue
            }
            if trimmed != first.text {
                words[0] = LyricWord(text: trimmed, startMs: first.startMs,
                                     durationMs: first.durationMs)
            }
            break
        }
        while let last = words.last {
            let trimmed = String(last.text.reversed().drop(while: { $0.isWhitespace }).reversed())
            if trimmed.isEmpty {
                words.removeLast()
                continue
            }
            if trimmed != last.text {
                words[words.count - 1] = LyricWord(text: trimmed, startMs: last.startMs,
                                                   durationMs: last.durationMs)
            }
            break
        }
    }

    private static let cjkRange: ClosedRange<UInt32> = 0x4E00...0x9FFF

    private static let artistSeparators = Set(Array("/／、,，;；"))

    private static func isBadScalar(_ value: UInt32) -> Bool {
        switch value {
        case 0x3F, 0xFF1F, 0xFFFD, 0xFF3F, 0xFE56, 0xFE16, 0x2047, 0xFEFF,
             0xFFFE, 0xFFFF:
            return true
        case 0x25A0...0x25FF, 0xE000...0xF8FF, 0xFFF0...0xFFFD, 0xD800...0xDFFF:
            return true
        default:
            return false
        }
    }
}
