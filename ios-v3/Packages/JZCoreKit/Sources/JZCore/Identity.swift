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
        self.versionClass = versionClass ?? IdentityEngine.classifyVersion(title)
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
        if ta == tb { return true }
        if ta.isSubset(of: tb) || tb.isSubset(of: ta) { return true }
        let sa = ta.sorted().joined()
        let sb = tb.sorted().joined()
        return sa.contains(sb) || sb.contains(sa)
    }

    public static func classifyVersion(_ title: String) -> VersionClass {
        let lowered = title.trimmingCharacters(in: .whitespacesAndNewlines)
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

        let hasSingers = !singerTokens(a.artists).isEmpty && !singerTokens(b.artists).isEmpty
        if hasSingers {
            let matched = singerMatches(a.artists, b.artists)
            let bridged = !matched && bridgedByTitleAndAlbum(a, b)
            guard matched || bridged else { return .different }
        }

        guard let evidence = titleEvidence(a, b) else { return .different }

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

    private static func bridgedByTitleAndAlbum(_ a: RecordingRef, _ b: RecordingRef) -> Bool {
        let keyA = identityKey(a)
        let keyB = identityKey(b)
        guard !keyA.isEmpty, keyA == keyB else { return false }
        return albumMatches(a.album, b.album)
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

    private static let openingBrackets: Set<Character> = ["（", "(", "[", "【", "〔", "{"]
    private static let closingBrackets: Set<Character> = ["）", ")", "]", "】", "〕", "}"]
    private static let punctuation = Set("·・-—_.,，、'\"“”‘’!！?？:：/\\&*+|~～^`<>《》")
    private static let artistSeparators = Set("/&、,，;；|\\")

    // MARK: - 识曲同歌分组：baseTitle（剥括号 + 版本后缀；保留正常标点空格）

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
    private static func stripBracketContents(_ raw: String) -> String {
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
