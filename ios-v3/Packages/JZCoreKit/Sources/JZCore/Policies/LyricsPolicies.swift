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

    /// 对齐比例的可接受范围（超出说明来源根本不是这条录音）
    public static let alignmentMinimumRatio = 0.5
    public static let alignmentMaximumRatio = 2.0
    public static let alignmentEpsilon = 1e-9
    /// 对齐触发阈值：来源时长与实测差超过 4s 才换算（与身份闸同口径）
    public static let alignmentTolerance = DurationTolerance.sameRecording

    /// 每条词源本轮的硬截止（并行取词，谁也不许拖住整轮）
    public static let perSource = Duration.milliseconds(2500)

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
