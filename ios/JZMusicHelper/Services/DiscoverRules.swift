import Foundation








enum DiscoverRules {


    static let maxPerSinger = 2






    static var today: Int {
        let start = Calendar.current.startOfDay(for: Date())
        return Int(start.timeIntervalSince1970 / 86_400)
    }


    static let hotModuleLimit = 21






    static let hotRevalidateIntervalSec: TimeInterval = 600







    static func needsHotRevalidate(lastCheckAt: Date?, lastCheckDay: Int, today: Int,
                                   now: Date = Date(),
                                   interval: TimeInterval = hotRevalidateIntervalSec) -> Bool {
        if lastCheckDay != today { return true }
        guard let lastCheckAt else { return true }
        return now.timeIntervalSince(lastCheckAt) >= interval
    }





    static let guessLimit = 12


    static let guessSingerCount = 4







    static func guessSignature(_ recent: [Song]) -> String {
        recent.prefix(3).map(\.id).joined(separator: ",")
    }






    static func hotModuleSongs(_ songs: [Song], limit: Int = hotModuleLimit) -> [Song]? {
        let head = Array(songs.prefix(limit))
        return head.isEmpty ? nil : head
    }




    static func rotate<T>(_ pool: [T], day: Int, take: Int) -> [T] {
        guard !pool.isEmpty, take > 0 else { return [] }
        let start = ((day % pool.count) + pool.count) % pool.count
        let n = min(take, pool.count)
        return (0..<n).map { pool[(start + $0) % pool.count] }
    }





    static func coreName(_ raw: String) -> String {
        var n = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return "" }


        n = replace(#"[(（\[【][^)）\]】]*[)）\]】]"#, in: n)

        n = replace(#"\s+"#, in: n, with: " ")

        if let quoted = firstGroup(#"["'“”‘’「」『』]([^"'“”‘’「」『』]*)[\"'“”‘’「」『』]"#, in: n),
           !quoted.trimmingCharacters(in: .whitespaces).isEmpty {
            n = quoted
        }

        let suffixes = "(伴奏|钢琴版|吉他版|翻唱|Cover|Live|现场|Remix|DJ版|DJ|电音|串烧|合唱版|纯音乐|钢琴|混音|重制|beat|hip-hop|hip-pop|instrumental|Rap|说唱|KTV|对唱|合唱|remix)"
        n = replace("(?i)\(suffixes).*$", in: n)

        n = replace(#"\s*[-—–·]\s*$"#, in: n)
        return n.trimmingCharacters(in: .whitespacesAndNewlines)
    }


    static func plainScore(_ name: String) -> Int {
        let n = name.trimmingCharacters(in: .whitespaces)
        var score = 0
        if n == coreName(n) { score += 100 }
        if !n.contains("(") && !n.contains("（") { score += 30 }
        if !n.contains("-") { score += 10 }
        score -= n.count / 6
        return score
    }




    static func singerKey(_ singer: String) -> String {
        let s = singer.trimmingCharacters(in: .whitespaces)
        let separators: Set<Character> = ["/", "、", "&", "，", ";", "；"]
        let head = String(s.prefix { !separators.contains($0) })
            .trimmingCharacters(in: .whitespaces)
        return head.isEmpty ? s : head
    }


    static func pick(_ candidates: [Song], limit: Int, excluding: Set<String> = []) -> [Song] {
        guard limit > 0 else { return [] }

        var best: [String: Song] = [:]
        var order: [String] = []
        for s in candidates {
            let core = coreName(s.name)
            guard !core.isEmpty else { continue }
            guard !s.singer.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
            guard !excluding.contains(core) else { continue }

            guard s.name.trimmingCharacters(in: .whitespaces) == core else { continue }
            if let prev = best[core] {
                if plainScore(s.name) > plainScore(prev.name) { best[core] = s }
            } else {
                best[core] = s
                order.append(core)
            }
        }

        var picked: [Song] = []
        var used = Set<String>()
        var singerCount: [String: Int] = [:]
        for allowAdjacent in [false, true] {
            for core in order {
                if picked.count >= limit { break }
                guard !used.contains(core), let s = best[core] else { continue }
                let key = singerKey(s.singer)
                if singerCount[key, default: 0] >= maxPerSinger { continue }
                if !allowAdjacent, let last = picked.last, singerKey(last.singer) == key { continue }
                picked.append(s)
                singerCount[key, default: 0] += 1
                used.insert(core)
            }
            if picked.count >= limit { break }
        }
        return picked
    }


    static func guessKeywords(from recent: [Song], limit: Int) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for s in recent {
            let key = singerKey(s.singer)
            guard !key.isEmpty, !seen.contains(key) else { continue }
            seen.insert(key)
            out.append(key)
            if out.count >= limit { break }
        }
        return out
    }



    private static func replace(_ pattern: String, in text: String, with template: String = "") -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
    }

    private static func firstGroup(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let m = regex.firstMatch(in: text, range: range), m.numberOfRanges > 1,
              let r = Range(m.range(at: 1), in: text) else { return nil }
        return String(text[r])
    }
}
