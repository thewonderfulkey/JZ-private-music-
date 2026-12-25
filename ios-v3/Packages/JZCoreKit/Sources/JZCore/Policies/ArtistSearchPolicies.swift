import Foundation

/// 歌手搜索匹配规则（唯一口径；歌手大全搜索与播放页歌手解析共用）。
///
/// 评分越小越靠前：
/// - 0：全名/别名完全相等；
/// - 1：全名/别名前缀；
/// - 2：全名/别名包含；
/// - 3：字符按顺序出现（模糊子序列，如「周伦」→「周杰伦」）；
/// - nil：不匹配。
///
/// 归一化用 `TextFold.toSimplified` + 小写 + 只留字母/数字（忽略空格、全半角、繁简、大小写）。
public enum ArtistSearchRules {
    public static func fold(_ raw: String) -> String {
        TextFold.toSimplified(raw)
            .lowercased()
            .filter { $0.isLetter || $0.isNumber }
    }

    public static func matchScore(name: String, alias: String?, query: String) -> Int? {
        let q = fold(query)
        guard !q.isEmpty else { return nil }
        let names = [name, alias ?? ""].map(fold).filter { !$0.isEmpty }
        guard !names.isEmpty else { return nil }
        if names.contains(q) { return 0 }
        if names.contains(where: { $0.hasPrefix(q) }) { return 1 }
        if names.contains(where: { $0.contains(q) }) { return 2 }
        if names.contains(where: { isSubsequence(q, of: $0) }) { return 3 }
        return nil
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
    /// `/`、`&`、`、` 分隔，按归一化名去重；空名丢弃；最多 12 位。
    public static func uniqueNames(_ raw: [String], limit: Int = 12) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        let separators = CharacterSet(charactersIn: "/&、")
        for item in raw {
            let pieces = item.components(separatedBy: separators)
            for piece in pieces {
                let name = piece.trimmingCharacters(in: .whitespacesAndNewlines)
                let key = fold(name)
                guard !key.isEmpty, seen.insert(key).inserted else { continue }
                out.append(name)
                if out.count >= max(1, limit) { return out }
            }
        }
        return out
    }
}
