import Foundation

/// T124/T127 歌手别名的通用规则（拆文件满足 G06 规模上限）：
/// 别名键归一、跨语言写法、日文系统词典读音键、罗马音近似（单 token 不近似）。
extension IdentityEngine {
    /// T127：系统词典读音与官方罗马音可能只差一个字母（非标准读法）。
    /// 只对**拉丁多词名**做紧约束：词数相同、至少一个词完全相等、其余词长度 ≥4 且编辑距离 ≤1。
    /// 单 token 名不参与（避免只靠相似度放宽歌手身份）；T124 的共享企划/不同演唱者反例不受影响。
    static func matchesRomajiVariant(_ a: Set<String>, _ b: Set<String>) -> Bool {
        func latinTokens(_ keys: Set<String>) -> [[String]] {
            keys.compactMap { key in
                guard key.contains(" "),
                      key.allSatisfy({ $0.isASCII && ($0.isLetter || $0 == " ") }) else { return nil }
                let tokens = key.split(separator: " ").map(String.init)
                return tokens.count >= 2 ? tokens : nil
            }
        }
        let left = latinTokens(a)
        let right = latinTokens(b)
        guard !left.isEmpty, !right.isEmpty else { return false }
        for l in left {
            for r in right where r.count == l.count {
                let ls = l.sorted()
                let rs = r.sorted()
                var exact = false
                var ok = true
                for index in ls.indices {
                    if ls[index] == rs[index] {
                        exact = true
                        continue
                    }
                    guard min(ls[index].count, rs[index].count) >= 4,
                          isOneEditApart(ls[index], rs[index]) else {
                        ok = false
                        break
                    }
                }
                if ok && exact { return true }
            }
        }
        return false
    }

    /// 两个拉丁词是否编辑距离 ≤1（单次替换/插入/删除）。
    static func isOneEditApart(_ lhs: String, _ rhs: String) -> Bool {
        let a = Array(lhs), b = Array(rhs)
        guard abs(a.count - b.count) <= 1 else { return false }
        if a.count == b.count {
            var diff = 0
            for index in a.indices where a[index] != b[index] {
                diff += 1
                if diff > 1 { return false }
            }
            return diff == 1
        }
        let longer = a.count > b.count ? a : b
        let shorter = a.count > b.count ? b : a
        var i = 0, j = 0, skipped = false
        while i < longer.count && j < shorter.count {
            if longer[i] == shorter[j] {
                i += 1
                j += 1
            } else if skipped {
                return false
            } else {
                skipped = true
                i += 1
            }
        }
        return true
    }

    /// 最多 3 个词的姓名倒序/换序都作为别名键（たかはしほのか → takahashihonoka ↔ Honoka Takahashi）。
    static func addWordKeys(_ words: [String], to out: inout Set<String>) {
        guard !words.isEmpty else { return }
        out.insert(words.joined())
        out.insert(words.joined(separator: " "))
        guard words.count > 1 else { return }
        if words.count <= 3 {
            for permutation in permutations(words) {
                out.insert(permutation.joined())
                out.insert(permutation.joined(separator: " "))
            }
        } else {
            out.insert(words.reversed().joined())
            out.insert(words.sorted().joined())
            out.insert(words.reversed().joined(separator: " "))
            out.insert(words.sorted().joined(separator: " "))
        }
    }

    static func permutations(_ words: [String]) -> [[String]] {
        guard !words.isEmpty else { return [] }
        guard words.count > 1 else { return [words] }
        var result: [[String]] = []
        for (index, word) in words.enumerated() {
            var rest = words
            rest.remove(at: index)
            for tail in permutations(rest) { result.append([word] + tail) }
        }
        return result
    }

    /// 按艺术家分隔符拆段（括号里的 `/`、`&` 不拆；保留括号内容供别名提取）。
    static func artistSegments(_ raw: String) -> [String] {
        var out: [String] = []
        var buffer = ""
        var depth = 0
        for character in raw {
            if openingBrackets.contains(character) {
                depth += 1
                buffer.append(character)
            } else if closingBrackets.contains(character) {
                if depth > 0 { depth -= 1 }
                buffer.append(character)
            } else if depth == 0, artistSeparators.contains(character) {
                let trimmed = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { out.append(trimmed) }
                buffer.removeAll(keepingCapacity: true)
            } else {
                buffer.append(character)
            }
        }
        let last = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        if !last.isEmpty { out.append(last) }
        return out
    }

    /// 圆括号别名（只认 `()` / `（）`；`SawanoHiroyuki[nZk]` 的方括号是艺名本体，不拆成别名）。
    static func roundBracketContents(_ raw: String) -> [String] {
        var out: [String] = []
        var buffer = ""
        var depth = 0
        for character in raw {
            if character == "(" || character == "（" {
                if depth > 0 { buffer.append(character) }
                depth += 1
            } else if character == ")" || character == "）" {
                if depth > 0 {
                    depth -= 1
                    if depth == 0 {
                        out.append(buffer)
                        buffer.removeAll(keepingCapacity: true)
                    } else {
                        buffer.append(character)
                    }
                }
            } else if depth > 0 {
                buffer.append(character)
            }
        }
        return out
    }

    static func isRoleOrVersionAlias(_ raw: String) -> Bool {
        let lower = TextFold.toSimplified(raw).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty else { return true }
        let markers = ["feat", "ft.", "ft ", "featuring", "with ", "prod", "produced",
                       "live", "现场", "伴奏", "纯音乐", "cover", "翻唱", "remix", "dj",
                       "inst", "instrumental", "ktv", "karaoke", "合唱", "对唱", "演奏",
                       "official", "version", "版", "mv"]
        return markers.contains { lower.hasPrefix($0) }
    }
}
