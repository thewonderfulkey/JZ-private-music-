import Foundation

// MARK: - 识曲同歌分组：baseTitle（剥括号 + 版本后缀；保留正常标点空格）

extension IdentityEngine {
    /// 基础歌名：去掉括号内容、整句引号、尾部版本后缀（Live/现场/翻唱/cover/伴奏/片段/剪辑/remix/DJ/加速/降速…）。
    ///
    /// 与 `normTitle` 的分工：`normTitle` 是身份键的强归一化（去所有标点空格）；
    /// `baseTitle` 只回答"这首歌叫什么名字"（识曲「同歌」分组 / 兜底 / 其他版本用），
    /// 保留正常标点与空格（如 `5:20AM`、`夜曲 - A35`）。**不是第二套身份判定**：
    /// 同录音/版本闸仍走 `identityKey`/`verdict`；本函数只做"基础标题"文本清理。
    public static func baseTitle(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        var text = stripBracketContents(trimmed)
        text = collapseWhitespace(text)
        text = unwrapWholeQuotes(text)
        guard !text.isEmpty else { return "" }
        let stripped = stripVersionSuffix(text)
        let collapsed = collapseWhitespace(stripped)
        return collapsed.isEmpty ? text : collapsed
    }

    /// 括号内容整段丢弃（支持嵌套与全/半角混用；落单的右括号当普通标点保留）。
    static func stripBracketContents(_ raw: String) -> String {
        var out = String()
        out.reserveCapacity(raw.count)
        var depth = 0
        for character in raw {
            if openingBrackets.contains(character) {
                depth += 1
                continue
            }
            if closingBrackets.contains(character) {
                if depth > 0 {
                    depth -= 1
                    continue
                }
                out.append(character)
                continue
            }
            if depth > 0 { continue }
            out.append(character)
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 空白折叠为单个空格并去掉首尾空白。
    private static func collapseWhitespace(_ raw: String) -> String {
        var out = String()
        out.reserveCapacity(raw.count)
        var pendingSpace = false
        for character in raw {
            if character.isWhitespace {
                pendingSpace = !out.isEmpty
                continue
            }
            if pendingSpace {
                out.append(" ")
                pendingSpace = false
            }
            out.append(character)
        }
        return out
    }

    /// 整句被成对引号包住时取内层（`「晴天」` → `晴天`）；句中引号保留。
    private static func unwrapWholeQuotes(_ raw: String) -> String {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count >= 2, let first = text.first, let last = text.last,
              let expectedClose = baseQuotePairs[first], expectedClose == last else { return text }
        let inner = String(text.dropFirst().dropLast())
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return inner.isEmpty ? text : inner
    }

    /// 尾部版本后缀截断：`晴天 Live` → `晴天`；`晴天 - Live 2024` → `晴天`；`夜曲 - A35` 不动。
    private static func stripVersionSuffix(_ raw: String) -> String {
        let chars = Array(raw)
        guard let marker = firstVersionMarkerIndex(in: chars), marker > 0 else {
            return trimTrailingJoiners(raw, trimListSeparators: false)
        }
        var cut = marker
        var cursor = marker - 1
        while cursor >= 0, chars[cursor].isWhitespace { cursor -= 1 }
        if cursor >= 0, versionSuffixSeparators.contains(chars[cursor]) { cut = cursor }
        let kept = String(chars[..<cut])
        return trimTrailingJoiners(kept, trimListSeparators: true)
    }

    /// 最早的版本词起点（必须在首字符之后；ASCII 词按词边界匹配，避免 Alive/Delivery/Discover 误伤）。
    private static func firstVersionMarkerIndex(in chars: [Character]) -> Int? {
        guard chars.count > 1 else { return nil }
        for index in 1..<chars.count {
            for marker in versionSuffixMarkers where matchesVersionMarker(marker, in: chars, at: index) {
                return index
            }
        }
        return nil
    }

    private static func matchesVersionMarker(_ marker: [Character], in chars: [Character],
                                             at index: Int) -> Bool {
        guard index + marker.count <= chars.count else { return false }
        for offset in 0..<marker.count where !markerCharEquals(chars[index + offset], marker[offset]) {
            return false
        }
        guard let first = marker.first, first.isASCII, first.isLetter else { return true }
        if index > 0, isASCIIAlphanumeric(chars[index - 1]) { return false }
        let after = index + marker.count
        if after < chars.count, isASCIIAlphanumeric(chars[after]) { return false }
        return true
    }

    private static func markerCharEquals(_ raw: Character, _ expected: Character) -> Bool {
        if expected.isASCII, expected.isLetter { return String(raw).lowercased() == String(expected) }
        return raw == expected
    }

    private static func isASCIIAlphanumeric(_ character: Character) -> Bool {
        character.isASCII && (character.isLetter || character.isNumber)
    }

    private static func trimTrailingJoiners(_ raw: String, trimListSeparators: Bool) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var trimSet: Set<Character> = ["-", "—", "–", "·", "~", "|", "/"]
        if trimListSeparators { trimSet.formUnion([",", "，", "、", "&"]) }
        while let last = text.last, trimSet.contains(last) || last.isWhitespace {
            text.removeLast()
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let baseQuotePairs: [Character: Character] = [
        "“": "”", "‘": "’", "「": "」", "『": "』", "\"": "\"", "'": "'",
    ]

    /// 版本后缀分隔符：`晴天 - Live` / `晴天 · 现场` 从分隔符处截断。
    private static let versionSuffixSeparators: Set<Character> = ["-", "—", "–", "·", "~", "|"]

    /// 版本后缀词表（长词在前，避免 `inst` 抢 `instrumental`、`现场` 等被截半）。
    /// 只用于剥尾；`classifyVersion` 的词表仍是版本归类的唯一口径。
    private static let versionSuffixMarkers: [[Character]] = {
        let raw = [
            "instrumental", "off vocal", "offvocal", "unplugged", "acoustic", "karaoke",
            "version", "remix", "cover", "live", "inst", "ktv", "dj", "ver",
            "演唱会", "音乐会", "八音盒", "纯音乐", "现场", "春晚", "晚会", "颁奖", "综艺",
            "翻唱", "伴奏", "钢琴", "吉他", "古筝", "消音", "学唱", "合唱", "对唱", "说唱",
            "片段", "剪辑", "加速", "降速", "慢速", "电音", "咚鼓", "混音", "重制", "串烧",
            "童声", "版本",
        ]
        return raw.map { Array($0.lowercased()) }
            .sorted { $0.count > $1.count }
    }()
}
