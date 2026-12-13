import Foundation
import JZCore

enum SearchText {
    static func decodeEntities(_ raw: String) -> String {
        var text = raw
        let pairs: [(String, String)] = [
            ("&nbsp;", " "), ("&amp;", "&"), ("&quot;", "\""), ("&#39;", "'"),
            ("&lt;", "<"), ("&gt;", ">"), ("\u{00A0}", " "), ("\u{200B}", ""), ("\u{FEFF}", ""),
        ]
        for (from, to) in pairs {
            if text.contains(from) { text = text.replacingOccurrences(of: from, with: to) }
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func splitArtists(_ raw: String) -> [String] {
        let text = decodeEntities(raw)
            .replacingOccurrences(of: "／", with: "/")
        var out: [String] = []
        var buffer = String()
        func flush() {
            let token = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
            if !token.isEmpty { out.append(token) }
            buffer.removeAll(keepingCapacity: true)
        }
        for character in text {
            if character == "/" || character == "&" || character == "、" || character == "，"
                || character == "," || character == ";" || character == "；" || character == "|" {
                flush()
            } else {
                buffer.append(character)
            }
        }
        flush()
        return out
    }

    static func durationSeconds(_ raw: String) -> TimeInterval {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return 0 }
        if let value = Int(text), value > 0 { return TimeInterval(value) }
        let parts = text.split(separator: ":").compactMap { Int($0) }
        switch parts.count {
        case 2: return TimeInterval(parts[0] * 60 + parts[1])
        case 3: return TimeInterval(parts[0] * 3600 + parts[1] * 60 + parts[2])
        default: return 0
        }
    }
}

enum SearchJSON {
    static func object(_ data: Data) -> Result<[String: Any], AppFailure> {
        let parsed: Any
        do {
            parsed = try JSONSerialization.jsonObject(with: data)
        } catch {
            return .failure(.decodeFailed)
        }
        guard let root = parsed as? [String: Any] else { return .failure(.decodeFailed) }
        return .success(root)
    }

    static func nested(_ root: [String: Any], _ path: [String]) -> Any? {
        var current: Any = root
        for key in path {
            guard let dict = current as? [String: Any], let next = dict[key] else { return nil }
            current = next
        }
        return current
    }
}
