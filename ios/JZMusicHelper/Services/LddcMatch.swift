import Foundation











enum LddcMatch {





    private static let titleTagPattern = Pattern.make(
        "[-<(\\[～]([～\\]^)>-]*)|([\\p{L}\\p{N}_]+ ?(?:(?:solo |size )?ver(?:sion)?\\.?|size|style|mix(?:ed)?|edit(?:ed)?|版|solo))|(纯音乐|inst\\.?(?:rumental)|off ?vocal(?: ?[Vv]er.))"
    )

    private static let tagSymbolClass = "[-><)(\\]\\[～]"


    static func titleTags(_ notSame: String) -> (tags: [String], other: String) {
        var tags: [String] = []
        for groups in titleTagPattern.allMatches(notSame) {
            for g in groups where !g.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                tags.append(g.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }

        var other = notSame
        if !tags.isEmpty {
            let pattern = tags.joined(separator: "|") + "|" + tagSymbolClass
            if let re = try? NSRegularExpression(pattern: pattern) {
                other = re.stringByReplacingMatches(
                    in: notSame, range: NSRange(notSame.startIndex..<notSame.endIndex, in: notSame),
                    withTemplate: "")
            }
        }

        let verPattern = Pattern.make("ver(?:sion)?\\.?|伴奏|纯音乐|inst\\.?(?:rumental)|off ?vocal(?: ?[Vv]er.)?")
        let verOnly = Pattern.make("ver(?:sion)?\\.?")
        let suffixVer = Pattern.make("(solo|mix|edit|style|size) ver")
        let tvPattern = Pattern.make("(?:tv|anime) ?(?:サイズ|size)?(?: ?edit)?(?: ?ver)?")
        for i in tags.indices {
            var t = tags[i]
            if t.contains("ver") || t == "伴奏" || t == "纯音乐" {
                t = verPattern.stringByReplacingMatches(
                    in: t, range: NSRange(t.startIndex..<t.endIndex, in: t), withTemplate: "inst")
            }
            if t.contains("ver") {
                t = verOnly.stringByReplacingMatches(
                    in: t, range: NSRange(t.startIndex..<t.endIndex, in: t), withTemplate: "ver")
            }
            t = t.replacingOccurrences(of: "mixed", with: "mix")
                .replacingOccurrences(of: "edited", with: "edit")
            if t.contains("solo") || t.contains("mix") || t.contains("edit")
                || t.contains("style") || t.contains("size") {
                t = suffixVer.stringByReplacingMatches(
                    in: t, range: NSRange(t.startIndex..<t.endIndex, in: t), withTemplate: "$1")
            }
            if t.contains("tv") || t.contains("anime") {
                t = tvPattern.stringByReplacingMatches(
                    in: t, range: NSRange(t.startIndex..<t.endIndex, in: t), withTemplate: "tv size")
            }
            tags[i] = t
        }
        return (tags, other)
    }

    private static let tagSuffix = Pattern.make("(?:solo|mix|edit|style|size|edit|inst)$")


    static func titleScore(_ title1: String, _ title2: String) -> Double {
        let t1 = unifiedSymbol(title1).lowercased()
        let t2 = unifiedSymbol(title2).lowercased()
        if t1 == t2 { return 100 }
        let score0 = max(textDifference(t1, t2), 0) * 100


        var sameBegin = ""
        for (c1, c2) in zip(t1, t2) {
            if c1 == c2 { sameBegin.append(c1) } else { break }
        }
        if sameBegin == t1 || sameBegin == t2 || sameBegin.isEmpty { return score0 }

        let (tags1, other1) = titleTags(String(t1.dropFirst(sameBegin.count)))
        let (tags2, other2) = titleTags(String(t2.dropFirst(sameBegin.count)))

        var tag1NoMatch: [String] = []
        var tag2NoMatch = tags2
        var other1Adj = other1
        var other2Adj = other2

        for tag1 in tags1 {
            if let idx = tag2NoMatch.firstIndex(of: tag1) {
                tag2NoMatch.remove(at: idx)
            } else if tagSuffix.match(tag1) != nil {
                tag1NoMatch.append(tag1)
            } else if other2Adj.contains(tag1) {
                other1Adj += tag1
            }
        }
        var remove2: [String] = []
        for tag2 in tag2NoMatch where tagSuffix.match(tag2) == nil && other1Adj.contains(tag2) {
            other2Adj += tag2
            remove2.append(tag2)
        }
        tag2NoMatch.removeAll { remove2.contains($0) }

        let kp = Double(sameBegin.count)
            / (((Double(other1Adj.count) + Double(other2Adj.count)) / 2) + Double(sameBegin.count))
        let score1 = 100 * kp + max(textDifference(other1Adj, other2Adj), 0) * (1 - kp)

        if tag1NoMatch.isEmpty && tag2NoMatch.isEmpty {
            return max(score1 * 0.7 + 30, score0)
        }
        var score2 = 0.0
        var score3 = 0.0
        if !tag1NoMatch.isEmpty && !tag2NoMatch.isEmpty {
            for tag1 in tag1NoMatch {
                var best = 0.0
                for tag2 in tag2NoMatch { best = max(best, textDifference(tag1, tag2)) }
                score2 += best * (30 / Double(tag1NoMatch.count))
            }
            for tag2 in tag2NoMatch {
                var best = 0.0
                for tag1 in tag1NoMatch { best = max(best, textDifference(tag1, tag2)) }
                score3 += best * (30 / Double(tag2NoMatch.count))
            }
        }
        return max(score1 * 0.7 + max(score2, score3), score0)
    }




    static func unifiedSymbol(_ text: String) -> String {
        let map: [Character: Character] = [
            "（": "(", "）": ")", "：": ":", "！": "!", "？": "?", "／": "/", "＆": "&",
            "＊": "*", "＠": "@", "＃": "#", "＄": "$", "％": "%", "＼": "\\", "｜": "|",
            "＝": "=", "＋": "+", "－": "-", "＜": "<", "＞": ">", "［": "[", "］": "]",
            "｛": "{", "｝": "}",
        ]
        var out = String()
        out.reserveCapacity(text.count)
        for ch in text.trimmingCharacters(in: .whitespacesAndNewlines) {
            out.append(map[ch] ?? ch)
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    }


    static func textDifference(_ a: String, _ b: String) -> Double {
        if a == b { return 1 }
        if a.isEmpty || b.isEmpty { return 0 }
        let n = a.count
        let m = b.count
        let aa = Array(a)
        let bb = Array(b)
        var dp = [[Int]](repeating: [Int](repeating: 0, count: m + 1), count: n + 1)
        for i in 1...n {
            for j in 1...m {
                dp[i][j] = aa[i - 1] == bb[j - 1]
                    ? dp[i - 1][j - 1] + 1
                    : max(dp[i - 1][j], dp[i][j - 1])
            }
        }
        return 2 * Double(dp[n][m]) / Double(n + m)
    }

    private static let bracketAlias = Pattern.make("^(.*?)\\s?\\(([^()]*)\\)$")


    static func artistStr2List(_ artist: String) -> [[String]] {
        let unified = artist.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "·", with: "・")
            .replacingOccurrences(of: "（", with: "(")
            .replacingOccurrences(of: "）", with: ")")
            .replacingOccurrences(of: "：", with: ":")
        let parts = unified
            .split(whereSeparator: { ",、/\\&".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if parts.isEmpty { return [] }
        var result: [[String]] = []
        for p in parts {
            if let m = bracketAlias.match(p), m.count >= 2 {
                let name1 = m[0].trimmingCharacters(in: .whitespacesAndNewlines)
                var name2 = m[1].trimmingCharacters(in: .whitespacesAndNewlines)
                for prefix in ["CV:", "CV：", "VO:"] where name2.hasPrefix(prefix) {
                    name2 = String(name2.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                }
                if !name1.isEmpty {
                    var names = [name1]
                    if !name2.isEmpty && name2 != name1 { names.append(name2) }
                    result.append(names)
                } else if !name2.isEmpty {
                    result.append([name2])
                }
            } else {
                result.append([p])
            }
        }
        return result
    }


    static func listMaxDifference(_ list1: [[String]], _ list2: [[String]]) -> Double {
        let l1 = list1.map { $0.filter { !$0.isEmpty } }.filter { !$0.isEmpty }
        let l2 = list2.map { $0.filter { !$0.isEmpty } }.filter { !$0.isEmpty }
        if l1.isEmpty || l2.isEmpty { return 0 }
        var scores: [(Int, Int, Double)] = []
        for i1 in l1.indices {
            for i2 in l2.indices {
                var best = 0.0
                for s1 in l1[i1] { for s2 in l2[i2] { best = max(best, textDifference(s1, s2)) } }
                scores.append((i1, i2, best))
            }
        }
        scores.sort { $0.2 > $1.2 }
        var used1 = Set<Int>()
        var used2 = Set<Int>()
        var total = 0.0
        for (i1, i2, s) in scores {
            if used1.contains(i1) || used2.contains(i2) { continue }
            used1.insert(i1)
            used2.insert(i2)
            total += s
            if used1.count == l1.count || used2.count == l2.count { break }
        }
        return total / Double(max(l1.count, l2.count))
    }


    static func artistScore(_ artist1: String, _ artist2: String) -> Double {
        if artist1.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || artist2.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return 0 }
        let flat1 = artistStr2List(artist1).compactMap { $0.first }.filter { !$0.isEmpty }
        let flat2 = artistStr2List(artist2).compactMap { $0.first }.filter { !$0.isEmpty }
        if flat1.count == 1, flat2.count == 1,
           flat1[0].compare(flat2[0], options: .caseInsensitive) == .orderedSame {
            return 100
        }
        let listScore = listMaxDifference(artistStr2List(artist1), artistStr2List(artist2))
        let joined = textDifference(flat1.joined(), flat2.joined())
        return max(listScore, joined) * 100
    }









    static let versionTags: [[String]] = [
        ["live", "现场", "演唱会"],
        ["cover", "翻唱"],
        ["remix", "dj", "混音"],
        ["inst", "伴奏", "纯音乐", "instrumental", "off vocal", "offvocal"],
        ["karaoke", "卡拉ok"],
        ["片段", "clip"],
        ["demo"],
        ["acoustic", "unplugged"],



        ["花絮", "拍摄花絮", "访谈", "幕后", "彩排", "清唱", "口播", "纪录片"],



        ["粤语版", "粤语", "国语版", "国语", "日语版", "英语版", "韩语版", "台语版"],



        ["醇享版", "醇享", "纯享", "臻品", "母带", "master", "mastered"],
        ["remaster", "remastered", "重制", "重制版"],
        ["hi-res", "hires", "高解析", "无损", "sq", "hq"],
        ["杜比", "dolby", "全景声", "atmos", "空间音频", "spatial"],
        ["24bit", "32bit", "dsd"],
        ["tv版", "tv size", "tvsize", "片头版", "片尾版"],
    ]



    private static let versionTagRegexes: [(canonical: String, regex: NSRegularExpression)] =
        versionTags.map { (group) -> (canonical: String, regex: NSRegularExpression) in
            let canonical = group.first ?? ""
            let alternatives = group.map { (alias) -> String in
                let body = alias.split(separator: " ")
                    .map { NSRegularExpression.escapedPattern(for: String($0)) }
                    .joined(separator: "\\s*")

                let ascii = alias.unicodeScalars.allSatisfy { $0.isASCII }
                return ascii ? "(?<![a-z0-9])\(body)(?![a-z0-9])" : body
            }
            return (canonical: canonical, regex: Pattern.make(alternatives.joined(separator: "|")))
        }


    static func variantTags(_ title: String) -> Set<String> {
        let normalized = unifiedSymbol(title).lowercased()
        guard !normalized.isEmpty else { return [] }
        let range = NSRange(normalized.startIndex..<normalized.endIndex, in: normalized)
        var found = Set<String>()
        for entry in versionTagRegexes
        where entry.regex.firstMatch(in: normalized, range: range) != nil {
            found.insert(entry.canonical)
        }
        return found
    }







    static func extraVariantTags(queryTitle: String, candidateTitle: String) -> Set<String> {
        variantTags(candidateTitle).subtracting(variantTags(queryTitle))
    }


    static func isVariant(_ title: String) -> Bool { !variantTags(title).isEmpty }









    enum VersionClass: String, Sendable {
        case plain, live, cover, instrumental, remix, other
    }




    private static let languageTagNames: Set<String> = ["粤语版"]

    static func versionClass(_ title: String, languageCounts: Bool = true) -> VersionClass {
        var tags = variantTags(title)
        if !languageCounts { tags.subtract(languageTagNames) }
        if tags.isEmpty { return .plain }
        if tags.contains("inst") { return .instrumental }
        if tags.contains("live") { return .live }
        if tags.contains("cover") { return .cover }
        if tags.contains("remix") { return .remix }
        return .other
    }


    static let artistGateScore: Double = 90




    static func identityRejection(queryTitle: String, queryArtist: String,
                                  candidateTitle: String, candidateArtist: String,
                                  targetSec: Int, candidateSec: Int) -> String? {
        guard durationOK(targetSec: targetSec, candidateSec: candidateSec) else {
            return "时长差 \(abs(targetSec - candidateSec))s > 4s"
        }
        if !queryArtist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           !candidateArtist.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let a = artistScore(queryArtist, candidateArtist)
            guard a >= artistGateScore else {
                return "歌手对不上（\(Int(a)) 分 < \(Int(artistGateScore))）：\(candidateArtist)"
            }
        }
        let q = versionClass(queryTitle)
        let c = versionClass(candidateTitle)
        guard q == c else {
            return "版本类不同（播放 \(q.rawValue) / 候选 \(c.rawValue)）：\(candidateTitle)"
        }
        return nil
    }





    static func versionPenalty(queryTitle: String, candidateTitle: String) -> Double {
        extraVariantTags(queryTitle: queryTitle, candidateTitle: candidateTitle).isEmpty ? 0 : 35
    }











    static func score(title: String, candidateTitle: String,
                      artist: String, candidateArtist: String) -> Double {
        let ts = titleScore(title, candidateTitle)
        let artistTrimmed = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        var total = ts
        if !artistTrimmed.isEmpty {
            total = ts * 0.5 + artistScore(artistTrimmed, candidateArtist) * 0.5
        }
        if ts < 30 { total = max(0, total - 35) }
        return total
    }


    static let minScore: Double = 55


    static let durationToleranceSec: Int = 4



    static func durationOK(targetSec: Int, candidateSec: Int) -> Bool {
        guard targetSec > 0, candidateSec > 0 else { return true }
        return abs(targetSec - candidateSec) <= durationToleranceSec
    }












    static let headerDurationRatioTolerance: Double = 0.08


    static func headerDurationOK(targetSec: Int, declaredSec: Int) -> Bool {
        guard targetSec > 0, declaredSec > 0 else { return false }
        return Double(abs(declaredSec - targetSec)) / Double(targetSec) <= headerDurationRatioTolerance
    }






    static func nearMissPool(queryTitle: String, targetSec: Int,
                             candidates: [(title: String, durationSec: Int)]) -> [Int] {
        guard targetSec > 0 else { return [] }
        let limit = max(15, Int(Double(targetSec) * 0.25))
        var out: [Int] = []
        for (i, c) in candidates.enumerated() {
            guard versionClass(queryTitle) == versionClass(c.title) else { continue }
            guard titleScore(queryTitle, c.title) >= 90 else { continue }
            guard c.durationSec > 0 else { continue }
            let diff = abs(targetSec - c.durationSec)
            guard diff <= limit else { continue }
            out.append(i)
        }
        return out
    }





    static func closestIsInstrumental(queryTitle: String, targetSec: Int,
                                      candidates: [(title: String, durationSec: Int)]) -> Bool {
        guard targetSec > 0 else { return false }
        let matched = candidates.filter {
            guard $0.durationSec > 0 else { return false }


            return max(titleScore(queryTitle, $0.title),
                       titleScore(queryTitle, coreTitle($0.title))) >= 90
        }
        guard !matched.isEmpty else { return false }
        let closest = matched.min { abs(targetSec - $0.durationSec) < abs(targetSec - $1.durationSec) }
        guard let closest else { return false }
        return versionClass(closest.title) == .instrumental
    }


    private static func coreTitle(_ text: String) -> String {
        text.replacingOccurrences(of: #"[(（\[【][^)）\]】]*[)）\]】]"#, with: "",
                                  options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
