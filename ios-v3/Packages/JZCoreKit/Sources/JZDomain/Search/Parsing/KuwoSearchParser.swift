import Foundation
import JZCore

public enum KuwoSearchParser {
    public static func parse(_ data: Data) -> Result<[SearchCandidate], AppFailure> {
        guard let text = String(data: data, encoding: .utf8) else { return .failure(.decodeFailed) }
        let records = records(from: text)
        guard !records.isEmpty else { return .failure(.decodeFailed) }

        var out: [SearchCandidate] = []
        for record in records {
            let title = record["SONGNAME"] ?? record["NAME"] ?? ""
            let identifier = (record["MUSICRID"] ?? "").replacingOccurrences(of: "MUSIC_", with: "")
            guard !title.isEmpty, !identifier.isEmpty else { continue }
            out.append(SearchCandidate(
                platform: .kuwo,
                platformID: identifier,
                title: SearchText.decodeEntities(title),
                artists: ArtistText.split(rawJoined: record["ARTIST"] ?? ""),
                album: SearchText.decodeEntities(record["ALBUM"] ?? ""),
                duration: SearchText.durationSeconds(record["DURATION"] ?? ""),
                coverURL: nil,
                platformRank: out.count,
                platformScore: nil))
        }
        return out.isEmpty ? .failure(.decodeFailed) : .success(out)
    }

    /// 提取 `ABS` 对象列表（酷我老接口的 `'abslist': [...]` 非标准 JSON；搜索与歌手搜索共用）。
    static func records(from text: String) -> [[String: String]] {
        guard let marker = text.range(of: "'abslist'"),
              let open = text[marker.upperBound...].firstIndex(of: "[") else { return [] }

        var depth = 0
        var inQuote = false
        var escaped = false
        var index = open
        var end: String.Index?
        while index < text.endIndex {
            let character = text[index]
            if inQuote {
                if escaped {
                    escaped = false
                } else if character == "\\" {
                    escaped = true
                } else if character == "'" {
                    inQuote = false
                }
            } else if character == "'" {
                inQuote = true
            } else if character == "[" {
                depth += 1
            } else if character == "]" {
                depth -= 1
                if depth == 0 {
                    end = index
                    break
                }
            }
            index = text.index(after: index)
        }
        guard let end else { return [] }

        let body = text[text.index(after: open)..<end]
        return splitTopLevel(String(body)).compactMap(parseDictionary)
    }

    private static func splitTopLevel(_ text: String) -> [String] {
        var chunks: [String] = []
        var current = String()
        var depth = 0
        var inQuote = false
        var escaped = false
        for character in text {
            if inQuote {
                current.append(character)
                if escaped {
                    escaped = false
                } else if character == "\\" {
                    escaped = true
                } else if character == "'" {
                    inQuote = false
                }
                continue
            }
            switch character {
            case "'":
                inQuote = true
                current.append(character)
            case "{", "[":
                depth += 1
                current.append(character)
            case "}", "]":
                depth -= 1
                current.append(character)
            case ",":
                if depth == 0 {
                    let trimmed = current.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty { chunks.append(trimmed) }
                    current.removeAll(keepingCapacity: true)
                } else {
                    current.append(character)
                }
            default:
                current.append(character)
            }
        }
        let trimmed = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { chunks.append(trimmed) }
        return chunks
    }

    private static func parseDictionary(_ text: String) -> [String: String]? {
        var inner = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard inner.hasPrefix("{"), inner.hasSuffix("}") else { return nil }
        inner.removeFirst()
        inner.removeLast()

        var out: [String: String] = [:]
        var index = inner.startIndex
        while index < inner.endIndex {
            guard let keyOpen = inner[index...].firstIndex(of: "'") else { break }
            guard let keyClose = inner[inner.index(after: keyOpen)...].firstIndex(of: "'") else { break }
            let key = String(inner[inner.index(after: keyOpen)..<keyClose])

            guard let colon = inner[keyClose...].firstIndex(of: ":") else { break }
            guard let valueOpen = inner[inner.index(after: colon)...].firstIndex(of: "'") else { break }

            var cursor = inner.index(after: valueOpen)
            var value = String()
            var escaped = false
            var closed = false
            while cursor < inner.endIndex {
                let character = inner[cursor]
                if escaped {
                    value.append(character)
                    escaped = false
                } else if character == "\\" {
                    escaped = true
                } else if character == "'" {
                    closed = true
                    break
                } else {
                    value.append(character)
                }
                cursor = inner.index(after: cursor)
            }
            guard closed else { break }
            out[key] = value
            index = inner.index(after: cursor)
        }
        return out.isEmpty ? nil : out
    }
}
