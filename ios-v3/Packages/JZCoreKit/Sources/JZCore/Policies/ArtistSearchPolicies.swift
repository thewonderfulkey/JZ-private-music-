import Foundation

/// 歌手搜索匹配规则（唯一口径；歌手大全搜索与播放页歌手解析共用）。
///
/// 评分越小越靠前：
/// - 0：全名/别名完全相等；
/// - 1：全名/别名前缀；
/// - 2：全名/别名包含；
/// - 3：字符按顺序出现（模糊子序列，如「周伦」→「周杰伦」）。
///
/// 归一化键同时包含：原文（全角转半角、繁转简、忽略大小写/空格）、整段拼音（去声调）、
/// 汉字名拼音首字母（如「周杰伦」→ `zjl`）；别名同样参与。拼音用系统 `StringTransform.toLatin`。
/// 预归一化的查询键（一次归一化，多个候选复用；歌手搜索与下载筛选共用同一引擎）。
public struct ArtistSearchQuery: Sendable, Equatable {
    fileprivate let keys: [String]
}

/// 预归一化的歌手目标键（下载筛选索引/歌手列表一次构建，逐键输入只做字符串比较）。
public struct ArtistSearchTarget: Sendable, Equatable {
    public let keys: [String]

    public init(name: String, alias: String? = nil) {
        self.keys = ArtistSearchRules.targetKeys(name: name, alias: alias)
    }

    public func matchScore(_ query: ArtistSearchQuery) -> Int? {
        ArtistSearchRules.score(targetKeys: keys, queryKeys: query.keys)
    }
}

public enum ArtistSearchRules {
    public static func fold(_ raw: String) -> String {
        directFold(raw)
    }

    public static func prepareQuery(_ raw: String) -> ArtistSearchQuery? {
        let keys = queryKeys(raw)
        return keys.isEmpty ? nil : ArtistSearchQuery(keys: keys)
    }

    public static func prepareTarget(name: String, alias: String? = nil) -> ArtistSearchTarget {
        ArtistSearchTarget(name: name, alias: alias)
    }

    public static func matchScore(name: String, alias: String?, query: String) -> Int? {
        guard let prepared = prepareQuery(query) else { return nil }
        return ArtistSearchTarget(name: name, alias: alias).matchScore(prepared)
    }

    fileprivate static func score(targetKeys: [String], queryKeys: [String]) -> Int? {
        guard !queryKeys.isEmpty, !targetKeys.isEmpty else { return nil }
        var best: Int?
        for q in queryKeys {
            for target in targetKeys {
                let score: Int
                if target == q {
                    return 0
                } else if target.hasPrefix(q) {
                    score = 1
                } else if target.contains(q) {
                    score = 2
                } else if allowsSubsequence(query: q), isSubsequence(q, of: target) {
                    score = 3
                } else {
                    continue
                }
                best = min(best ?? score, score)
            }
        }
        return best
    }

    /// 子序列模糊只给「中文查询」或「4 键以上的整段拼音」；3 键以内的拉丁片段（如 jay）
    /// 只走精确/前缀/包含，避免把 pinyin 里散落 j…a…y 的无关歌手全当结果（老板 2026-12-25 反馈）。
    private static func allowsSubsequence(query: String) -> Bool {
        containsCJK(query) || query.count >= 4
    }

    /// 查询侧归一化键：原文 + 拼音；不生成首字母（用户输入首字母时走目标侧首字母键）。
    fileprivate static func queryKeys(_ raw: String) -> [String] {
        uniqueKeys([directFold(raw), pinyinFold(raw)])
    }

    /// 目标侧归一化键：名字/别名的原文 + 整段拼音 + 拼音首字母（去重）。
    fileprivate static func targetKeys(name: String, alias: String? = nil) -> [String] {
        var keys: [String] = []
        for raw in [name, alias ?? ""] where !raw.isEmpty {
            keys.append(contentsOf: searchKeys(raw))
        }
        return uniqueKeys(keys)
    }

    /// 目标侧归一化键：原文 + 整段拼音 + 汉字名的拼音首字母。
    private static func searchKeys(_ raw: String) -> [String] {
        var keys = [directFold(raw), pinyinFold(raw)]
        if containsCJK(raw), let initials = pinyinInitials(raw), !initials.isEmpty {
            keys.append(initials)
        }
        return uniqueKeys(keys)
    }

    private static func uniqueKeys(_ keys: [String]) -> [String] {
        var seen = Set<String>()
        return keys.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// 全角→半角、繁→简（不转拼音、去符号、小写）。
    static func directFold(_ raw: String) -> String {
        let half = halfwidthForm(raw)
        let simplified = TextFold.toSimplified(half)
        return simplified.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// 整段拼音（去声调、只留字母数字）：中文转拼音，拉丁文沿用原文。
    static func pinyinFold(_ raw: String) -> String {
        let half = halfwidthForm(raw)
        let simplified = TextFold.toSimplified(half)
        let latin = simplified.applyingTransform(.toLatin, reverse: false) ?? simplified
        let plain = latin.applyingTransform(.stripDiacritics, reverse: false) ?? latin
        return plain.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// 汉字名拼音首字母：按拼音音节取首字母（周杰伦 → zjl）。仅对含汉字的名字生成。
    private static func pinyinInitials(_ raw: String) -> String? {
        guard containsCJK(raw) else { return nil }
        let half = halfwidthForm(raw)
        let simplified = TextFold.toSimplified(half)
        let latin = simplified.applyingTransform(.toLatin, reverse: false) ?? simplified
        let plain = latin.applyingTransform(.stripDiacritics, reverse: false) ?? latin
        let parts = plain.lowercased().split {
            !($0.isLetter || $0.isNumber)
        }
        let initials = parts.compactMap { $0.first }.map(String.init).joined()
        return initials.isEmpty ? nil : initials
    }

    private static func halfwidthForm(_ raw: String) -> String {
        raw.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? raw
    }

    private static func containsCJK(_ raw: String) -> Bool {
        raw.unicodeScalars.contains { scalar in
            (0x4E00...0x9FFF).contains(scalar.value)
                || (0x3400...0x4DBF).contains(scalar.value)
                || (0xF900...0xFAFF).contains(scalar.value)
        }
    }

    /// 子序列匹配（按字符顺序出现即可，允许中间夹别的字）。
    public static func isSubsequence(_ query: String, of candidate: String) -> Bool {
        var iterator = candidate.makeIterator()
        for wanted in query {
            var found = false
            while let current = iterator.next() {
                if current == wanted {
                    found = true
                    break
                }
            }
            if !found { return false }
        }
        return true
    }

    /// 从歌曲的歌手数组/歌手串拆出唯一歌手名（旧版 `ArtistSearchRules.uniqueTapNames` 口径）：
    /// `/`、`&`、`、`、`／`、`＆` 分隔，按归一化名去重；空名丢弃；最多 12 位。
    public static func uniqueNames(_ raw: [String], limit: Int = 12) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        let separators = CharacterSet(charactersIn: "/&、／＆､，,")
        for item in raw {
            let pieces = halfwidthForm(item).components(separatedBy: separators)
            for piece in pieces {
                let name = piece.trimmingCharacters(in: .whitespacesAndNewlines)
                let key = directFold(name)
                guard !key.isEmpty, seen.insert(key).inserted else { continue }
                out.append(name)
                if out.count >= max(1, limit) { return out }
            }
        }
        return out
    }
}
