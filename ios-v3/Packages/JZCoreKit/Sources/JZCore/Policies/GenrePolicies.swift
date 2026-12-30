import Foundation

/// 曲风标签存储与配额口径（T81 / T82）：唯一落盘路径、来源优先级与每类上限。
public enum GenrePolicies {
    /// GenreStore 落盘路径（唯一真源；不复制到下载/收藏记录）。
    public static let storePath = "Data/GenreStore.json"

    /// 每首歌最多保留的标签数（T82：五类合计 8）。
    public static let maxTagsPerTrack = 8
    /// 老板口径“每首最少 5 个”的目标线：可靠来源不足时只显示已有，不猜。
    public static let targetMinimumTags = 5
    /// 外部补全（Last.fm/iTunes）同一首歌的复查间隔。
    public static let externalRefreshInterval: TimeInterval = 30 * 24 * 60 * 60

    /// iTunes Search 店面（2026-12-30 单次只读探针：CN 对《晴天》返回 0 结果，TW 返回
    /// 「晴天 / 周杰倫 / 華語流行樂 / 2003」；故用 TW 兜底）。
    public static let iTunesStorefront = "TW"
    /// Last.fm `getTopTags` 取前若干个候选标签（归一化后仍受每类上限约束）。
    public static let lastFMCandidateTagCount = 8

    /// 平台标签查询（QQ/酷狗/网易）每次搜索候选数；与封面/搜索同一量级，只用于身份闸。
    public static let platformSearchLimit = 10

    /// 毫秒 → 秒换算（iTunes `trackTimeMillis` → 时长；阈值集中，G01）。
    public static let millisecondsPerSecond: TimeInterval = 1000

    /// 限流红线状态：403/429 立即停，不改方法重试。
    public static let rateLimitedStatuses: Set<Int> = [403, 429]
    public static func isRateLimited(status: Int) -> Bool { rateLimitedStatuses.contains(status) }
    public static func isRateLimited(_ failure: AppFailure) -> Bool {
        if case .httpStatus(let status) = failure { return rateLimitedStatuses.contains(status) }
        return false
    }

    /// 后台标签预取：逐首串行，首与首之间短暂让出（避免连续打外部接口）。
    public static let prefetchSongPause: Duration = .milliseconds(300)
    /// 后台标签预取：每完成多少首记一次汇总诊断。
    public static let prefetchLogEvery = 25

    /// 每类上限（T82：曲风 3、语言/地区 1、年代 1、情绪/场景 2、乐器 1）。
    public static func maxCount(for category: GenreCategory) -> Int {
        switch category {
        case .genre: return 3
        case .language: return 1
        case .era: return 1
        case .mood: return 2
        case .instrument: return 1
        }
    }
}
