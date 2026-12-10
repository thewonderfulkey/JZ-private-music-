import Foundation












enum Pattern {
    static func make(_ pattern: String,
                     options: NSRegularExpression.Options = []) -> NSRegularExpression {
        do {
            return try NSRegularExpression(pattern: pattern, options: options)
        } catch {
            fatalError("非法正则表达式：\(pattern)")
        }
    }
}
enum KuwoParser {


    static func extractAbsList(from text: String) -> [[String: String]] {
        guard let absRange = text.range(of: "'abslist'") else { return [] }
        let rest = String(text[absRange.lowerBound...])
        guard let open = rest.firstIndex(of: "["), let close = rest.lastIndex(of: "]"),
              open < close else { return [] }
        let listText = String(rest[open...close])
        return splitTopLevel(listText).compactMap { parseSingleQuotedDict($0) }
    }


    static func splitTopLevel(_ s: String) -> [String] {
        var inner = s
        if inner.hasPrefix("[") { inner.removeFirst() }
        if inner.hasSuffix("]") { inner.removeLast() }

        var depth = 0
        var inQuote = false
        var escaped = false
        var current = ""
        var chunks: [String] = []

        for ch in inner {
            if inQuote {
                current.append(ch)
                if escaped {
                    escaped = false
                } else if ch == "\\" {
                    escaped = true
                } else if ch == "'" {
                    inQuote = false
                }
                continue
            }
            switch ch {
            case "'":
                inQuote = true
                current.append(ch)
            case "[", "{":
                depth += 1
                current.append(ch)
            case "]", "}":
                depth -= 1
                current.append(ch)
            case ",":
                if depth == 0 {
                    if !current.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        chunks.append(current)
                    }
                    current = ""
                } else {
                    current.append(ch)
                }
            default:
                current.append(ch)
            }
        }
        if !current.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            chunks.append(current)
        }
        return chunks
    }

    private static let dictEntry = Pattern.make("'([^']*)':\\s*'((?:[^'\\\\]|\\\\.)*)'")


    static func parseSingleQuotedDict(_ text: String) -> [String: String]? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("{"), trimmed.hasSuffix("}") else { return nil }
        var inner = trimmed
        inner.removeFirst()
        inner.removeLast()

        var out: [String: String] = [:]
        let ns = inner as NSString
        let matches = dictEntry.matches(in: inner, range: NSRange(location: 0, length: ns.length))
        for m in matches where m.numberOfRanges >= 3 {
            let key = ns.substring(with: m.range(at: 1))
            let raw = ns.substring(with: m.range(at: 2))
            out[key] = decodeEntities(raw.replacingOccurrences(of: "\\'", with: "'"))
        }
        return out.isEmpty ? nil : out
    }

    static func decodeEntities(_ s: String) -> String {
        s.replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
    }


    static func parseDuration(_ raw: String) -> Int {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return 0 }
        if let v = Int(t) { return (1...36000).contains(v) ? v : 0 }
        let parts = t.split(separator: ":").map(String.init)
        let nums = parts.compactMap { Int($0) }
        switch parts.count {
        case 2 where nums.count == 2: return nums[0] * 60 + nums[1]
        case 3 where nums.count == 3: return nums[0] * 3600 + nums[1] * 60 + nums[2]
        default: return 0
        }
    }


    static let variantMarkers: [String] = [
        "伴奏", "ktv", "现场", "dj", "live", "翻唱", "纯音乐", "钢琴",
        "remix", "串烧", "mv版", "合唱", "网友改编", "咚鼓",
    ]

    static func isVariant(_ name: String) -> Bool {
        let s = name.lowercased()
        return variantMarkers.contains { s.contains($0) }
    }


    static func loose(_ s: String) -> String {
        s.lowercased()
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }










    static func relevantRecords(_ records: [[String: String]], keyword: String) -> [[String: String]] {
        let tokens = loose(keyword).split(separator: " ").map(String.init).filter { !$0.isEmpty }
        guard !tokens.isEmpty else { return records }

        func haystack(_ r: [String: String]) -> String {
            let name = r["SONGNAME"] ?? r["NAME"] ?? ""
            let artist = r["ARTIST"] ?? ""
            return loose(name + " " + artist)
        }

        let allTokens = records.filter { r in
            let h = haystack(r)
            return tokens.allSatisfy { h.contains($0) }
        }
        if !allTokens.isEmpty { return allTokens }

        let anyToken = records.filter { r in
            let h = haystack(r)
            return tokens.contains { h.contains($0) }
        }
        return anyToken
    }
}

extension NSRegularExpression {

    func match(_ s: String) -> [String]? {
        let ns = s as NSString
        guard let m = firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        guard m.numberOfRanges > 1 else { return [] }
        var out: [String] = []
        for i in 1..<m.numberOfRanges {
            let r = m.range(at: i)
            out.append(r.location == NSNotFound ? "" : ns.substring(with: r))
        }
        return out
    }


    func allMatches(_ s: String) -> [[String]] {
        let ns = s as NSString
        let matches = matches(in: s, range: NSRange(location: 0, length: ns.length))
        return matches.map { m in
            guard m.numberOfRanges > 1 else { return [] }
            return (1..<m.numberOfRanges).map { i in
                let r = m.range(at: i)
                return r.location == NSNotFound ? "" : ns.substring(with: r)
            }
        }
    }
}