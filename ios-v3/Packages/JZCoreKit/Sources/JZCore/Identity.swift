import Foundation

public enum VersionClass: String, Codable, CaseIterable, Equatable, Sendable {
    case studio
    case live
    case cover
    case instrumental
    case clip
    case remix
    case unknown
}

public struct RecordingRef: Equatable, Hashable, Sendable {
    public let title: String
    public let artists: [String]
    public let album: String
    public let duration: TimeInterval?
    public let versionClass: VersionClass

    public init(title: String, artists: [String], album: String = "",
                duration: TimeInterval? = nil, versionClass: VersionClass? = nil) {
        self.title = title
        self.artists = artists
        self.album = album
        self.duration = duration
        self.versionClass = versionClass ?? IdentityEngine.classifyVersion(title, album: album)
    }

    public var artistLine: String { artists.joined(separator: "/") }
}

public struct DurationTolerance: Equatable, Sendable {
    public static let sameRecording = 4.0
    public static let albumEvidence = 1.0
    public static let crossPlatformRescue = 12.0
    public static let recognizePrimary = 5.0
}

public enum IdentityEvidence: String, Codable, Equatable, Sendable {
    case exactTitle
    case containedTitle
    case similarTitle
    case albumDuration
}

public enum IdentityVerdict: Equatable, Sendable {
    case same(IdentityEvidence)
    case different

    public var isSame: Bool {
        if case .same = self { return true }
        return false
    }

    public var evidence: IdentityEvidence? {
        if case .same(let evidence) = self { return evidence }
        return nil
    }
}

public enum IdentityEngine {
    public static func normTitle(_ raw: String) -> String {
        var out = String()
        out.reserveCapacity(raw.count)
        var depth = 0
        for character in raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCompatibilityMapping.lowercased() {
            if openingBrackets.contains(character) {
                depth += 1
                continue
            }
            if closingBrackets.contains(character) {
                if depth > 0 { depth -= 1 }
                continue
            }
            if depth > 0 { continue }
            if character.isWhitespace || punctuation.contains(character) { continue }
            out.append(character)
        }
        return out
    }

    public static func identityKey(_ ref: RecordingRef) -> String {
        identityKey(title: ref.title)
    }

    public static func identityKey(title: String) -> String {
        let folded = TextFold.toSimplified(normTitle(title))
        return String(folded.filter { $0.isLetter || $0.isNumber })
    }

    public static func singerTokens(_ artists: [String]) -> Set<String> {
        var out = Set<String>()
        for artist in artists {
            let cleaned = TextFold.toSimplified(artist.trimmingCharacters(in: .whitespacesAndNewlines))
                .precomposedStringWithCanonicalMapping.lowercased()
            var buffer = String()
            var depth = 0
            func flush() {
                let token = buffer
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .filter { !punctuation.contains($0) && !$0.isWhitespace }
                if !token.isEmpty { out.insert(token) }
                buffer.removeAll(keepingCapacity: true)
            }
            for character in cleaned {
                if openingBrackets.contains(character) {
                    depth += 1
                    continue
                }
                if closingBrackets.contains(character) {
                    if depth > 0 { depth -= 1 }
                    continue
                }
                if depth > 0 { continue }
                if artistSeparators.contains(character) {
                    flush()
                } else {
                    buffer.append(character)
                }
            }
            flush()
        }
        return out
    }

    public static func singerMatches(_ a: [String], _ b: [String]) -> Bool {
        let ta = singerTokens(a)
        let tb = singerTokens(b)
        if ta.isEmpty || tb.isEmpty { return true }
        // T124（M8-26）：同一演唱者 = 两边歌手集合相等或一方包含另一方（合唱署名 vs 单人署名、
        // 企划名 vs 企划名+演唱者）。**不能只凭任意一个共享 token 就判同一演唱者**：两首同名歌
        // 共享作曲/企划名（如 "SawanoHiroyuki[nZk]"）但各自演唱者不同（瑞葵 vs たかはしほのか）时，
        // 是两首不同的录音；旧规则会让跨平台补源/缓存/下载换用另一歌手的音频（同名不同歌手串音 bug）。
        // T124 第二轮（老板 2027-01-02 13:25）：还要识别同一歌手的跨语言写法（たかはしほのか ↔
        // Honoka Takahashi）与括号别名（瑞葵(mizuki) → mizuki）；两类问题共用这一套歌手身份。
        if ta == tb { return true }
        let groupsA = singerGroups(a)
        let groupsB = singerGroups(b)
        guard !groupsA.isEmpty, !groupsB.isEmpty else { return true }
        return covers(groupsA, groupsB) || covers(groupsB, groupsA)
    }

    /// 一个有歌手的录音被演唱的「身份集合」：每个歌手条目一组别名键。
    /// 例如 `SawanoHiroyuki[nZk]` 只保留主名；`瑞葵(mizuki)` 同时保留主名与圆括号别名。
    private static func singerGroups(_ artists: [String]) -> [Set<String>] {
        var groups: [Set<String>] = []
        for raw in artists {
            for segment in artistSegments(raw) {
                var keys = Set<String>()
                addNameKeys(stripBracketContents(segment), to: &keys)
                for content in roundBracketContents(segment) where !isRoleOrVersionAlias(content) {
                    addNameKeys(stripBracketContents(content), to: &keys)
                }
                if !keys.isEmpty { groups.append(keys) }
            }
        }
        return groups
    }

    private static func covers(_ lhs: [Set<String>], _ rhs: [Set<String>]) -> Bool {
        lhs.allSatisfy { left in
            rhs.contains { right in groupMatches(left, right) }
        }
    }

    private static func groupMatches(_ a: Set<String>, _ b: Set<String>) -> Bool {
        if !a.isDisjoint(with: b) { return true }
        // 保留旧版「单 token 罗马音包含」的正例（jaychou ↔ jay）；太短的名字不靠包含判同。
        for left in a {
            for right in b {
                let shorter = left.count <= right.count ? left : right
                let longer = left.count <= right.count ? right : left
                if shorter.count >= 3, longer.contains(shorter) { return true }
            }
        }
        return false
    }

    /// 一个歌手条目可比较的别名键：原文（繁→简、去符号）+ 拉丁转写（假名→罗马音、汉字→拼音），
    /// 以及最多 3 个词的姓名倒序/换序（たかはしほのか → takahashihonoka ↔ Honoka Takahashi）。
    private static func addNameKeys(_ raw: String, to out: inout Set<String>) {
        let simplified = TextFold.toSimplified(raw)
        let direct = String(simplified.lowercased().filter { $0.isLetter || $0.isNumber })
        if !direct.isEmpty { out.insert(direct) }
        let latin = simplified.applyingTransform(.toLatin, reverse: false) ?? simplified
        let plain = (latin.applyingTransform(.stripDiacritics, reverse: false) ?? latin).lowercased()
        let words = plain.split { !($0.isLetter || $0.isNumber) }.map(String.init).filter { !$0.isEmpty }
        guard !words.isEmpty else { return }
        out.insert(words.joined())
        guard words.count > 1 else { return }
        if words.count <= 3 {
            for permutation in permutations(words) { out.insert(permutation.joined()) }
        } else {
            out.insert(words.reversed().joined())
            out.insert(words.sorted().joined())
        }
    }

    private static func permutations(_ words: [String]) -> [[String]] {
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
    private static func artistSegments(_ raw: String) -> [String] {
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
    private static func roundBracketContents(_ raw: String) -> [String] {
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

    private static func isRoleOrVersionAlias(_ raw: String) -> Bool {
        let lower = TextFold.toSimplified(raw).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty else { return true }
        let markers = ["feat", "ft.", "ft ", "featuring", "with ", "prod", "produced",
                       "live", "现场", "伴奏", "纯音乐", "cover", "翻唱", "remix", "dj",
                       "inst", "instrumental", "ktv", "karaoke", "合唱", "对唱", "演奏",
                       "official", "version", "版", "mv"]
        return markers.contains { lower.hasPrefix($0) }
    }

    /// 版本类：歌名优先，歌名没有版本标记时再看专辑（如 `SawanoHiroyuki Billboard Live 2023`）。
    /// 只按歌名判会把「专辑是现场、歌名只写 LilaS」的现场录音误判成 studio，进而与录音室版串源。
    public static func classifyVersion(_ title: String, album: String = "") -> VersionClass {
        let titleClass = classifyVersionText(title)
        if titleClass != .studio && titleClass != .unknown { return titleClass }
        let albumClass = classifyVersionText(album)
        if albumClass != .studio && albumClass != .unknown { return albumClass }
        return titleClass
    }

    private static func classifyVersionText(_ raw: String) -> VersionClass {
        let lowered = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping.lowercased()
        guard !lowered.isEmpty else { return .unknown }
        for bucket in versionBuckets where bucket.words.contains(where: { matchWord(lowered, $0) }) {
            return bucket.versionClass
        }
        return .studio
    }

    public static func titleSimilarity(_ a: String, _ b: String) -> Double {
        let x = Array(identityKey(title: a))
        let y = Array(identityKey(title: b))
        guard !x.isEmpty, !y.isEmpty else { return 0 }
        var previous = [Int](repeating: 0, count: y.count + 1)
        var current = previous
        for i in 1...x.count {
            current[0] = 0
            for j in 1...y.count {
                current[j] = x[i - 1] == y[j - 1] ? previous[j - 1] + 1 : max(previous[j], current[j - 1])
            }
            swap(&previous, &current)
        }
        return Double(previous[y.count]) / Double(max(x.count, y.count))
    }

    public static func verdict(_ a: RecordingRef, _ b: RecordingRef,
                               tolerance: Double = DurationTolerance.sameRecording) -> IdentityVerdict {
        guard versionAllows(candidate: b.versionClass, under: a.versionClass) else { return .different }

        // 先做便宜的歌名证据闸：不同歌名直接拒绝，避免对大量无关歌曲做歌手转写（性能）。
        guard let evidence = titleEvidence(a, b) else { return .different }

        let hasSingers = !singerTokens(a.artists).isEmpty && !singerTokens(b.artists).isEmpty
        if hasSingers, !singerMatches(a.artists, b.artists) {
            // T124（M8-26）：两边都有歌手且判定冲突时，同标题 + 同专辑也不能桥接成同一录音 ——
            // 「同名同专辑、不同演唱者」在真实平台存在（86 系 Avid/LilaS 一带），旧版桥接会让
            // 跨平台补源/缓存/下载换用另一演唱者的音频。不确定性一律判不同（宁可补源失败不播错歌）。
            return .different
        }

        if let da = a.duration, let db = b.duration, da > 0, db > 0 {
            let limit = evidence == .albumDuration ? DurationTolerance.albumEvidence : tolerance
            return abs(da - db) <= limit ? .same(evidence) : .different
        }

        switch evidence {
        case .exactTitle, .containedTitle:
            return .same(evidence)
        case .albumDuration:
            return .different
        case .similarTitle:
            return titleSimilarity(a.title, b.title) >= IdentityPolicies.similarityWithoutDuration ? .same(evidence) : .different
        }
    }

    /// 同一条录音（对称）：两个方向的 verdict 都必须为 same。
    /// 单向 verdict 在「源是 live、候选是 studio」时故意允许（识曲找原唱候选的口径），
    /// 但播放缓存、跨平台补源、下载选档、搜索/收藏去重必须用这个对称口径，live 与 studio 不得互相替换。
    public static func sameRecording(_ a: RecordingRef, _ b: RecordingRef,
                                     tolerance: Double = DurationTolerance.sameRecording) -> Bool {
        verdict(a, b, tolerance: tolerance).isSame && verdict(b, a, tolerance: tolerance).isSame
    }

    /// 搜索/收藏去重用的严格同录音：歌名核心必须完全相等、版本类必须相等、歌手按别名身份匹配、
    /// 时长在容差内；不做「包含歌名/相似歌名」合并（避免把只是歌名相似的不同歌并掉）。
    public static func sameRecordingExactTitle(_ a: RecordingRef, _ b: RecordingRef,
                                               tolerance: Double = DurationTolerance.sameRecording) -> Bool {
        let keyA = identityKey(a)
        guard !keyA.isEmpty, keyA == identityKey(b) else { return false }
        guard a.versionClass == b.versionClass else { return false }
        let hasSingers = !singerTokens(a.artists).isEmpty && !singerTokens(b.artists).isEmpty
        if hasSingers, !singerMatches(a.artists, b.artists) { return false }
        if let da = a.duration, let db = b.duration, da > 0, db > 0 {
            return abs(da - db) <= tolerance
        }
        return true
    }

    static func versionAllows(candidate: VersionClass, under source: VersionClass) -> Bool {
        if candidate == .studio || candidate == .unknown { return true }
        if source == .studio || source == .unknown { return false }
        return candidate == source
    }

    static func titleEvidence(_ a: RecordingRef, _ b: RecordingRef) -> IdentityEvidence? {
        let keyA = identityKey(a)
        let keyB = identityKey(b)
        if !keyA.isEmpty, !keyB.isEmpty {
            if keyA == keyB { return .exactTitle }
            let shorter = keyA.count <= keyB.count ? keyA : keyB
            let longer = keyA.count <= keyB.count ? keyB : keyA
            if shorter.count >= IdentityPolicies.containmentMinLength,
               longer.count - shorter.count >= IdentityPolicies.containmentMinExtra,
               longer.contains(shorter) {
                return .containedTitle
            }
        }
        if !keyA.isEmpty, !keyB.isEmpty,
           titleSimilarity(a.title, b.title) >= IdentityPolicies.similarityFloor {
            return .similarTitle
        }
        guard let da = a.duration, let db = b.duration, da > 0, db > 0,
              abs(da - db) <= DurationTolerance.albumEvidence,
              albumMatches(a.album, b.album) else { return nil }
        return .albumDuration
    }

    /// 专辑包含匹配（唯一口径；B 站 seed 择优复用，不另写一套相似度）。
    public static func albumMatches(_ a: String, _ b: String) -> Bool {
        let x = identityKey(title: a)
        let y = identityKey(title: b)
        guard !x.isEmpty, !y.isEmpty else { return false }
        if x == y { return true }
        let shorter = x.count <= y.count ? x : y
        let longer = x.count <= y.count ? y : x
        return shorter.count >= IdentityPolicies.albumContainmentMinLength && longer.contains(shorter)
    }

    private static func matchWord(_ text: String, _ word: String) -> Bool {
        if word.unicodeScalars.allSatisfy({ $0.isASCII }) {
            var searchRange = text.startIndex..<text.endIndex
            while let found = text.range(of: word, range: searchRange) {
                let before = found.lowerBound == text.startIndex ? nil : text[text.index(before: found.lowerBound)]
                let after = found.upperBound == text.endIndex ? nil : text[found.upperBound]
                let beforeIsWord = before.map { $0.isLetter || $0.isNumber } ?? false
                let afterIsWord = after.map { $0.isLetter || $0.isNumber } ?? false
                if !beforeIsWord && !afterIsWord { return true }
                guard found.upperBound < text.endIndex else { break }
                searchRange = found.upperBound..<text.endIndex
            }
            return false
        }
        return text.contains(word)
    }

    private struct VersionBucket {
        let versionClass: VersionClass
        let words: [String]
    }

    private static let versionBuckets: [VersionBucket] = [
        VersionBucket(versionClass: .clip,
                      words: ["片段", "剪辑", "加速", "降速", "慢速"]),
        VersionBucket(versionClass: .instrumental,
                      words: ["伴奏", "消音", "纯音乐", "钢琴", "吉他", "古筝", "童声",
                              "八音盒", "学唱", "inst", "instrumental", "ktv", "karaoke",
                              "off vocal", "offvocal"]),
        VersionBucket(versionClass: .live,
                      words: ["现场", "演唱会", "音乐会", "春晚", "晚会", "颁奖", "综艺",
                              "live", "acoustic", "unplugged"]),
        VersionBucket(versionClass: .cover,
                      words: ["翻唱", "cover"]),
        VersionBucket(versionClass: .remix,
                      words: ["电音", "咚鼓", "混音", "重制", "串烧", "dj版", "remix", "dj"]),
    ]

    static let openingBrackets: Set<Character> = ["（", "(", "[", "【", "〔", "{"]
    static let closingBrackets: Set<Character> = ["）", ")", "]", "】", "〕", "}"]
    private static let punctuation = Set("·・-—_.,，、'\"“”‘’!！?？:：/\\&*+|~～^`<>《》")
    private static let artistSeparators = Set("/&、,，;；|\\")
}
