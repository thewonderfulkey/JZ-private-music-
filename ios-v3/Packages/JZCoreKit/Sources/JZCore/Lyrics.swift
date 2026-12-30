import Foundation

/// 词源标识（字符串而不是 enum：新增一条词源 = 新增适配器 + 注册一行，不改业务层）。
public struct LyricsSourceID: RawRepresentable, Hashable, Codable, Sendable,
                                ExpressibleByStringLiteral, CustomStringConvertible {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.rawValue = value }

    public var description: String { rawValue }

    public static let kuwo: LyricsSourceID = "kuwo"
    public static let netease: LyricsSourceID = "netease"
    public static let qq: LyricsSourceID = "qq"
    public static let kugou: LyricsSourceID = "kugou"
    public static let lrclib: LyricsSourceID = "lrclib"
    public static let qqMusicu: LyricsSourceID = "qq-musicu"
    /// 本地旁车（`Download/Lyrics/<基名>.lrc`）：按曲目 id 精确读取，不走网络。
    public static let local: LyricsSourceID = "local"
}

/// 词源角色：官方词与名字搜源的门槛不同（D-02）。
public enum LyricsSourceRole: String, Codable, Sendable, Equatable, CaseIterable {
    /// 平台官方词：按平台 id 精确取，身份由 id 保证
    case official
    /// 按歌名/歌手搜到的词源（酷狗 KRC、QQ musicu）
    case nameSearch
    /// 公益库（LRCLIB）
    case community

    public var rank: Int {
        switch self {
        case .official: return 0
        case .nameSearch: return 1
        case .community: return 2
        }
    }
}

/// 逐字时间（整首绝对毫秒，和旧版一致）。
public struct LyricWord: Codable, Equatable, Sendable {
    public let text: String
    public let startMs: Int
    public let durationMs: Int

    public init(text: String, startMs: Int, durationMs: Int) {
        self.text = text
        self.startMs = startMs
        self.durationMs = durationMs
    }

    public var endMs: Int { startMs + durationMs }
}

/// 一行歌词。`words` 为空 = 只有行级时间。
public struct LyricLine: Codable, Equatable, Sendable {
    public let startMs: Int
    public let text: String
    public let words: [LyricWord]

    public init(startMs: Int, text: String, words: [LyricWord] = []) {
        self.startMs = startMs
        self.text = text
        self.words = words
    }

    public var start: TimeInterval { timeInterval(fromMs: startMs) }
    public var hasWordLevel: Bool { !words.isEmpty }
}

/// 时间轴对齐依据（FR-LYR-010）：来源声明的时长 vs 实测音频时长。
public struct AlignmentInfo: Codable, Equatable, Sendable {
    public let sourceDuration: TimeInterval
    public let audioDuration: TimeInterval
    public let ratio: Double

    public init(sourceDuration: TimeInterval, audioDuration: TimeInterval, ratio: Double) {
        self.sourceDuration = sourceDuration
        self.audioDuration = audioDuration
        self.ratio = ratio
    }

    public var isApplied: Bool {
        abs(ratio - 1) > LyricsPolicies.alignmentEpsilon
    }
}

/// 一份可渲染的歌词。
public struct LyricsDocument: Codable, Equatable, Sendable {
    public let lines: [LyricLine]
    public let source: LyricsSourceID
    public let alignment: AlignmentInfo?
    /// 词源自己声明的歌曲时长（对齐的唯一依据；nil = 没依据，不换算）
    public let declaredDuration: TimeInterval?

    public init(lines: [LyricLine], source: LyricsSourceID,
                alignment: AlignmentInfo? = nil, declaredDuration: TimeInterval? = nil) {
        self.lines = lines
        self.source = source
        self.alignment = alignment
        self.declaredDuration = declaredDuration
    }

    public var hasWordLevel: Bool { lines.contains(where: \.hasWordLevel) }

    public var isEmpty: Bool { lines.isEmpty }
}

/// 一条词源候选（还没过身份闸）。
public struct LyricsCandidate: Equatable, Sendable {
    public let document: LyricsDocument
    public let role: LyricsSourceRole
    /// 词源自己声明的身份（搜源时来自搜索结果；官方按 id 取时可为 nil，按 id 视为同一条）
    public let claimedIdentity: RecordingRef?

    public init(document: LyricsDocument, role: LyricsSourceRole,
                claimedIdentity: RecordingRef? = nil) {
        self.document = document
        self.role = role
        self.claimedIdentity = claimedIdentity
    }

    public var source: LyricsSourceID { document.source }
    public var lineCount: Int { document.lines.count }
}

/// 词源这一轮的返回：要么给候选，要么明确说这条源不可用（超时/网络/限流）。
public enum LyricsFetchResult: Equatable, Sendable {
    case candidates([LyricsCandidate])
    case unavailable(AppFailure)

    public var candidates: [LyricsCandidate] {
        if case .candidates(let list) = self { return list }
        return []
    }
}

/// 空态原因（FR-LYR-007：暂无歌词要带原因）。
public enum LyricsEmptyReason: String, Codable, Sendable, Equatable, CaseIterable {
    case noCandidate
    case tooFewLines
    case rejectedByIdentity
    /// 词源内容质量闸拦截（一字一行展开/大段同文/0.1s 级重复等坏词）
    case rejectedByQuality
    /// 词源声明的时长与实际音频相差超过同录音容差（版本对不上，宁缺勿错）
    case rejectedByDuration
    /// 显式声明为纯音乐（标题/专辑版本词或曲风标签），没有歌词属于正常状态
    case instrumental
}

/// 歌词内容质量闸的拦截原因（纯函数判定，全部词源统一过闸）。
public enum LyricsQualityIssue: String, Codable, Sendable, Equatable, CaseIterable {
    /// 连续相同行过长（旧版逐字展开的坏 LRC：眉南边 70 行/平凡的一天 51 行/空壳 63 行）
    case longRepeatedRun
    /// 相邻同文行间隔 ≤300ms 的爆发重复（逐字展开的典型形态）
    case rapidRepeatedLines
    /// 非空行够多但不同文本极少（大段复读）
    case tooFewDistinctLines
}

/// 取词结果（UI 只认这三态）。
public enum LyricsOutcome: Equatable, Sendable {
    case loaded(LyricsDocument)
    case empty(LyricsEmptyReason)
    case failed(AppFailure)

    public var document: LyricsDocument? {
        if case .loaded(let document) = self { return document }
        return nil
    }
}

/// 单曲歌词偏移（毫秒；正值 = 歌词比声音慢，需要提前）。
public struct LyricsOffset: Codable, Equatable, Sendable {
    public let milliseconds: Int

    public init(milliseconds: Int) {
        self.milliseconds = milliseconds
    }

    public static let zero = LyricsOffset(milliseconds: 0)

    public var seconds: TimeInterval { timeInterval(fromMs: milliseconds) }
}

/// 缓存条目：必须带身份，复用前复核（FR-LYR-009）。
public struct LyricsCacheEntry: Codable, Equatable, Sendable {
    public let title: String
    public let artists: [String]
    public let album: String
    public let duration: TimeInterval?
    public let versionClass: VersionClass
    public let document: LyricsDocument
    public let savedAt: Date

    public init(identity: RecordingRef, document: LyricsDocument, savedAt: Date) {
        self.title = identity.title
        self.artists = identity.artists
        self.album = identity.album
        self.duration = identity.duration
        self.versionClass = identity.versionClass
        self.document = document
        self.savedAt = savedAt
    }

    public var identity: RecordingRef {
        RecordingRef(title: title, artists: artists, album: album,
                     duration: duration, versionClass: versionClass)
    }
}

public func timeInterval(fromMs milliseconds: Int) -> TimeInterval {
    TimeInterval(milliseconds) / 1000
}

public func milliseconds(fromTimeInterval interval: TimeInterval) -> Int {
    Int((interval * 1000).rounded())
}
