import Foundation

/// 歌词规则里的数字只在这里出现一次（G01：阈值不许散落在业务文件里）。
public enum LyricsPolicies {
    /// 官方词最少行数（D-02）
    public static let officialMinimumLines = 3
    /// 名字搜源最少行数（D-02）
    public static let nameSearchMinimumLines = 6
    /// 公益库与名字搜源同门槛
    public static let communityMinimumLines = 6

    /// 缓存 TTL：4 小时（FR-LYR-006）
    public static let cacheTTL: TimeInterval = 4 * 60 * 60
    /// 缓存条数默认值与上下限（FR-LYR-006：默认 200，范围 50–1000）
    public static let cacheDefaultLimit = 200
    public static let cacheMinimumLimit = 50
    public static let cacheMaximumLimit = 1000

    /// 对齐信息展示用（旧缓存仍可能带 alignment 字段）
    public static let alignmentEpsilon = 1e-9
    /// 同录音时长门：来源声明时长与实测差超过 4s（与身份闸同口径）→ 判版本不同、拒词（宁缺勿错，不拉伸）
    public static let alignmentTolerance = DurationTolerance.sameRecording

    /// 内容质量闸阈值（2026-12-29 真机 662 首有词库实测：三条规则只命中 3 首坏词、0 首正常词误杀）
    /// 连续相同非空行 ≥ 20 行 = 旧版逐字展开坏 LRC（空壳 63 行）
    public static let qualityMaxRepeatedRun = 20
    /// 相邻同文行间隔 ≤ 300ms 的重复 ≥ 5 次 = 逐字展开的爆发重复
    public static let qualityRapidRepeatGapMs = 300
    public static let qualityRapidRepeatCount = 5
    /// 非空行 ≥ 16 且不同文本 ≤ max(3, 行数/8) = 大段复读
    public static let qualityDistinctMinimumLines = 16
    public static let qualityDistinctFloor = 3
    public static let qualityDistinctDivisor = 8

    /// 歌词写回文本的展示单位（ms/分钟；行级 LRC 渲染唯一口径）
    public static let millisecondsPerMinute = 60_000
    public static let millisecondsPerSecond = 1_000
    public static let centisecondsPerSecond = 100

    /// 每条词源本轮的硬截止（并行取词，谁也不许拖住整轮）
    public static let perSource = Duration.milliseconds(2500)

    /// 纯音乐声明/制作名单文档（T94）：平台把「纯音乐，请欣赏」+ 制作名单当成歌词返回；
    /// 只对短文档识别，避免误伤长歌词里偶然出现“纯音乐”的句子。
    public static let instrumentalNoticeMaxLines = 12

    /// 歌词缓存文件（唯一一份；带身份，复用前复核）
    public static let cachePath = "Data/LyricsCache.json"

    /// 一条缓存是否还在 TTL 内（FR-LYR-006：4 小时）
    public static func isFresh(_ savedAt: Date, now: Date = Date()) -> Bool {
        let age = now.timeIntervalSince(savedAt)
        return age >= 0 && age < cacheTTL
    }

    public static func minimumLines(for role: LyricsSourceRole) -> Int {
        switch role {
        case .official: return officialMinimumLines
        case .nameSearch: return nameSearchMinimumLines
        case .community: return communityMinimumLines
        }
    }

    public static let inflateMaximumOutputBytes = 8 * 1024 * 1024
    public static let krcHeaderBytes = 4
    public static let tripleDESBlockBytes = 8
    public static let tripleDESKeyBytes = 24
}
