import Foundation

/// 曲风受控词表（T81 / 需求 2026-12-29-播放页曲风标签）：规范名、别名映射、ID3 数字流派码、
/// 归一化上限的唯一实现。UI / 存储 / 外部来源适配器都只调这里；未命中一律丢弃（未知=未分类），不猜。
public enum GenreVocabulary {
    /// 未知 / 无可靠来源时的展示名（不猜）。
    public static let unknown = "未分类"
    /// 每首歌最多保留的曲风标签数。
    public static let maxTagsPerTrack = 3

    /// 受控词表（规范名）。
    public static let canonicalTags: [String] = [
        "流行", "摇滚", "蓝调", "爵士", "古典", "民谣", "国风", "古风",
        "电子", "嘻哈", "R&B", "OST", "金属", "雷鬼", "乡村", "世界音乐",
    ]

    private static let aliases: [String: String] = {
        var map: [String: String] = [:]
        for tag in canonicalTags { map[tag.lowercased()] = tag }
        let table: [(String, [String])] = [
            ("流行", ["pop", "top 40", "pop/funk"]),
            ("摇滚", ["rock", "classic rock", "hard rock", "rock & roll", "rock and roll",
                     "alternative", "alternative rock", "indie rock", "punk", "grunge",
                     "alternrock", "southern rock", "psychedelic", "psychadelic",
                     "acid punk", "instrumental rock"]),
            ("蓝调", ["blues", "布鲁斯"]),
            ("爵士", ["jazz", "acid jazz", "fusion", "jazz+funk", "爵士乐"]),
            ("古典", ["classical", "古典音乐"]),
            ("民谣", ["folk", "folk rock", "pop-folk", "乡村民谣"]),
            ("国风", ["国风", "中国风", "chinese traditional", "guofeng"]),
            ("古风", ["古风", "ancient style"]),
            ("电子", ["electronic", "electronica", "edm", "dance", "disco", "techno", "house",
                     "trance", "ambient", "euro-techno", "techno-industrial", "acid", "house",
                     "eurodance", "jungle", "rave", "synthpop", "电音", "电子音乐"]),
            ("嘻哈", ["hip-hop", "hip hop", "hiphop", "rap", "gangsta", "christian rap",
                     "trip-hop", "说唱"]),
            ("R&B", ["r&b", "rhythm and blues", "rnb", "节奏布鲁斯"]),
            ("OST", ["ost", "soundtrack", "original soundtrack", "原声", "原声带", "影视原声"]),
            ("金属", ["metal", "heavy metal", "death metal", "重金属"]),
            ("雷鬼", ["reggae"]),
            ("乡村", ["country", "乡村音乐"]),
            ("世界音乐", ["world", "world music", "ethnic", "native american", "tribal",
                       "民族音乐"]),
        ]
        for (canonical, raws) in table {
            for raw in raws { map[raw.lowercased()] = canonical }
        }
        return map
    }()

    /// ID3v1 数字流派（TCON 数字码 / MP4 gnre）对应的英文流派名；0..79。
    private static let id3Genres: [String] = [
        "Blues", "Classic Rock", "Country", "Dance", "Disco", "Funk", "Grunge", "Hip-Hop",
        "Jazz", "Metal", "New Age", "Oldies", "Other", "Pop", "R&B", "Rap", "Reggae", "Rock",
        "Techno", "Industrial", "Alternative", "Ska", "Death Metal", "Pranks", "Soundtrack",
        "Euro-Techno", "Ambient", "Trip-Hop", "Vocal", "Jazz+Funk", "Fusion", "Trance",
        "Classical", "Instrumental", "Acid", "House", "Game", "Sound Clip", "Gospel", "Noise",
        "AlternRock", "Bass", "Soul", "Punk", "Space", "Meditative", "Instrumental Pop",
        "Instrumental Rock", "Ethnic", "Gothic", "Darkwave", "Techno-Industrial", "Electronic",
        "Pop-Folk", "Eurodance", "Dream", "Southern Rock", "Comedy", "Cult", "Gangsta",
        "Top 40", "Christian Rap", "Pop/Funk", "Jungle", "Native American", "Cabaret",
        "New Wave", "Psychadelic", "Rave", "Showtunes", "Trailer", "Lo-Fi", "Tribal",
        "Acid Punk", "Acid Jazz", "Polka", "Retro", "Musical", "Rock & Roll", "Hard Rock",
    ]

    /// 把原始标签（用户输入 / 本地标签 / 外部标签）归一化为受控词：去重、最多 3 个、未知丢弃。
    public static func normalize(_ rawTags: [String]) -> [String] {
        var out: [String] = []
        for raw in rawTags {
            for piece in pieces(from: raw) {
                guard let canonical = canonical(for: piece) else { continue }
                guard !out.contains(canonical) else { continue }
                out.append(canonical)
                if out.count >= maxTagsPerTrack { return out }
            }
        }
        return out
    }

    /// 展示用标签：没有可靠来源时显示「未分类」。
    public static func display(_ tags: [String]) -> [String] {
        tags.isEmpty ? [unknown] : Array(tags.prefix(maxTagsPerTrack))
    }

    private static func canonical(for piece: String) -> String? {
        let trimmed = piece.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let code = numericCode(trimmed) {
            guard code >= 0, code < id3Genres.count else { return nil }
            return aliases[id3Genres[code].lowercased()]
        }
        return aliases[trimmed.lowercased()]
    }

    private static func numericCode(_ text: String) -> Int? {
        var inner = text
        if inner.hasPrefix("("), let close = inner.firstIndex(of: ")") {
            inner = String(inner[inner.index(after: inner.startIndex)..<close])
        }
        guard !inner.isEmpty, inner.allSatisfy(\.isNumber) else { return nil }
        return Int(inner)
    }

    private static func pieces(from raw: String) -> [String] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        // ID3 的 "(17)Rock"：先出带码原串（映射数字码），再出后缀文本。
        if trimmed.hasPrefix("("), let close = trimmed.firstIndex(of: ")") {
            let rest = trimmed[trimmed.index(after: close)...]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return rest.isEmpty ? [trimmed] : [trimmed, rest]
        }
        let separators = CharacterSet(charactersIn: "/,、;|")
        let parts = trimmed.components(separatedBy: separators)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? [trimmed] : parts
    }
}
