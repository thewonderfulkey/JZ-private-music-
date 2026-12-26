import Foundation

/// 源返回歌手文本的唯一清洗引擎（T29）。
///
/// 口径：
/// - 文本归一：先解 `\uXXXX`（酷我常把 `&` 写成 `\u0026` 甚至多重转义 `\\u0026`，支持 UTF-16 代理对），
///   再解 HTML 实体 / NBSP / 零宽字符并去首尾空白；这是全项目唯一实现，
///   `SearchText.decodeEntities` / `DiscoverText.clean` 都委托到这里。
/// - 原始 joined 串（酷我 `ARTIST`、酷狗 `singername`）：`split(rawJoined:)` 按
///   `/ ／ & 、 ， , ; ； |` 全分隔符拆开（保留既有 `&` 分词，避免回归）。
/// - 单个歌手名 / 来源展示串：`sanitize(_:)` 只按斜杠类（`/`、`／`）处理，把连续斜杠与空白包围折叠成
///   单个 `/`，去首尾分隔符与空白；**不拆 `&` 与逗号**（B 站榜单行 singer 原文口径要保留 `A, B`）。
/// - 数组：`sanitizedArray(_:)` 将每个元素按非 `&` 分隔符（`/ ／ 、 ， , ; ； |`）拆成多位歌手并扁平化；
///   不拆 `&`（"Simon & Garfunkel" 保持一位），QQ 返回的 `周杰伦;费玉清` 会拆成两位。
/// - 所有返回项都是非空清洗文本；`DisplayedTrack.artistLine = artists.joined(separator: "/")`
///   因此不会出现 "//"。
public enum ArtistText {
    /// 原始 joined 串的完整分隔符集（与旧 `SearchText.splitArtists` 一致）。
    private static let joinedSeparators: Set<Character> = [
        "/", "／", "&", "、", "，", ",", ";", "；", "|",
    ]

    /// 解 HTML 实体 / NBSP / 零宽字符并去首尾空白（全项目唯一实体解码实现）。
    public static func decodeEntities(_ raw: String) -> String {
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

    /// 解 `\uXXXX`（支持 UTF-16 代理对与多重反斜杠转义）；非法转义原样保留（全项目唯一实现）。
    ///
    /// 酷我常把 `&` 写成 `\\\\u0026` 这种双重/多重转义：上游解析器先折掉 JSON 一层，剩下 `\\u0026`。
    /// 这里必须把 `uXXXX` 前面连续的任意层反斜杠都当作转义层消费掉，否则会残留一个 `\`，
    /// 到显示层和 `/` 拼成 `\/`（看起来就是一个 V 形分隔符）。
    public static func decodeUnicodeEscapes(_ raw: String) -> String {
        let scalars = Array(raw.unicodeScalars)
        var out = String.UnicodeScalarView()
        var index = 0
        while index < scalars.count {
            if scalars[index] == "\\" {
                if let escape = escapeCode(scalars, startingAt: index) {
                    if isHighSurrogate(escape.code),
                       let low = escapeCode(scalars, startingAt: escape.next),
                       isLowSurrogate(low.code),
                       let combined = Unicode.Scalar(0x10000 + ((escape.code - 0xD800) << 10)
                                                     + (low.code - 0xDC00)) {
                        out.append(combined)
                        index = low.next
                        continue
                    }
                    if let decoded = Unicode.Scalar(escape.code) {
                        out.append(decoded)
                        index = escape.next
                        continue
                    }
                }
            }
            out.append(scalars[index])
            index += 1
        }
        return String(out)
    }

    /// 源文本统一解码：`\uXXXX` → HTML 实体 / 空白归一。
    public static func decode(_ raw: String) -> String {
        let unescaped = raw.contains("\\u") ? decodeUnicodeEscapes(raw) : raw
        return decodeEntities(unescaped)
    }

    /// 原始 joined 歌手串 → 歌手数组（全分隔符含 `&`，保持既有 `&` 分词口径）。
    public static func split(rawJoined raw: String) -> [String] {
        let text = decode(raw)
        var out: [String] = []
        var buffer = String()
        func flush() {
            let token = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
            if !token.isEmpty { out.append(token) }
            buffer.removeAll(keepingCapacity: true)
        }
        for character in text {
            if joinedSeparators.contains(character) {
                flush()
            } else {
                buffer.append(character)
            }
        }
        flush()
        return out
    }

    /// 单个歌手名 / 来源展示串 → 折叠连续斜杠后的名字（只按斜杠类；去首尾分隔符与空白）。
    public static func sanitize(_ raw: String) -> String {
        slashTokens(raw).joined(separator: "/")
    }

    /// 数组元素按非 `&` 分隔符拆开并扁平化（不拆 `&`；空项丢弃）。
    public static func sanitizedArray(_ raw: [String]) -> [String] {
        raw.flatMap { arrayTokens($0) }
    }

    /// 只按斜杠类分隔符（`/`、`／`）切分：连续斜杠、空白包围、首尾分隔符产生的空项全部丢弃。
    private static func slashTokens(_ raw: String) -> [String] {
        let normalized = decode(raw).replacingOccurrences(of: "／", with: "/")
        return normalized.split(separator: "/", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// 数组元素按「非 `&` 分隔符」切分：保留组合名里的 `&`，拆开分号/顿号/逗号等源返回的合唱分隔。
    private static func arrayTokens(_ raw: String) -> [String] {
        let normalized = decode(raw).replacingOccurrences(of: "／", with: "/")
        let separators = joinedSeparators.subtracting(["&"])
        return normalized.split(whereSeparator: { separators.contains($0) })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    /// 读取 `\<一层或多层反斜杠>uXXXX` 的码点与下一个扫描位置。
    private static func escapeCode(_ scalars: [Unicode.Scalar], startingAt start: Int)
        -> (code: UInt32, next: Int)? {
        var cursor = start
        while cursor < scalars.count, scalars[cursor] == "\\" { cursor += 1 }
        guard cursor > start, cursor < scalars.count, scalars[cursor] == "u",
              let code = hexValue(scalars, start: cursor + 1, count: 4) else { return nil }
        return (code, cursor + 5)
    }

    private static func hexValue(_ scalars: [Unicode.Scalar], start: Int, count: Int) -> UInt32? {
        guard start >= 0, start + count <= scalars.count else { return nil }
        var hex = ""
        for offset in 0..<count {
            hex.append(Character(scalars[start + offset]))
        }
        return UInt32(hex, radix: 16)
    }

    private static func isHighSurrogate(_ code: UInt32) -> Bool {
        (0xD800...0xDBFF).contains(code)
    }

    private static func isLowSurrogate(_ code: UInt32) -> Bool {
        (0xDC00...0xDFFF).contains(code)
    }
}
