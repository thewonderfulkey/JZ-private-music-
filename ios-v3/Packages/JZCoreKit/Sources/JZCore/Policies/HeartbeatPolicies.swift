import Foundation

/// 心动模式参数唯一表（D-05：以实现口径为准；全部数字只在这里，G01）。
/// 口径见 `docs/dev/v3-M7-plan.md` §0.2（T1–T11）与 §8.3。
public enum HeartbeatPolicies {
    // MARK: 五路信号通道（权重 / 软饱和 knee / 半衰期天）

    public static let wDownload = 1.00
    public static let wFavorite = 0.80
    public static let wImport = 0.70
    public static let wSearch = 0.60
    public static let wPlay = 0.40

    public static let kneeDownload = 5.0
    public static let kneeFavorite = 8.0
    public static let kneeImport = 120.0
    public static let kneeSearch = 10.0
    public static let kneePlay = 30.0

    public static let halfLifeDownloadDays = 60.0
    public static let halfLifeFavoriteDays = 45.0
    public static let halfLifeImportDays = 30.0
    public static let halfLifeSearchDays = 10.0
    public static let halfLifePlayDays = 14.0

    // MARK: 打分七项（内容 / 种子 / 歌手亲和 / 已知 / 候选序 / 新鲜度 / 搜索命中）

    public static let weightContent = 0.34
    public static let weightSeed = 0.06
    public static let weightArtist = 0.26
    public static let weightKnown = 0.12
    public static let weightPrior = 0.08
    public static let weightFresh = 0.08
    public static let weightSearchHit = 0.06

    public static let knownDownload = 100.0
    public static let knownFavorite = 85.0
    public static let knownPlaylist = 72.0

    public static let priorBase = 60.0
    public static let priorStep = 6.0

    public static let freshUnplayed = 100.0
    public static let searchHitMultiplier = 2.5

    // MARK: 特征 / 通道内系数（旧版 HeartbeatRules 实现口径；2026-12-17 补入唯一表）

    public static let featureSingerWeight = 2.0
    public static let featureLanguageWeight = 1.0
    public static let featureTagWeight = 1.5
    public static let featureBigramWeight = 1.0
    /// 风格标签进画像的折算（旧 `tagShareFactor = 0.8`）。
    public static let tagShareFactor = 0.8
    /// 搜索词同时按歌手加权的系数（旧 `searchArtistShareFactor = 0.6`）。
    public static let searchArtistShareFactor = 0.6
    /// 搜索通道单条质量：关键词命中过已播放歌曲 1.0 / 未转化 0.5。
    public static let searchConvertedQuality = 1.0
    public static let searchUnconvertedQuality = 0.5
    /// `seen7d` 窗口（天）。
    public static let seen7dDays = 7.0
    /// 软饱和分母下限 `max(kneeFloor, knee)`（旧口径 0.5；现有 knee 均 ≥5，仅保持公式一致）。
    public static let kneeFloor = 0.5

    // MARK: 理由阈值（FR-HB-003）

    public static let reasonSearchHintThreshold = 0.12
    public static let reasonArtistAffinityThreshold = 35.0
    public static let reasonSeedSimilarityThreshold = 70.0

    // MARK: 去重 / 惩罚（T4）

    public static let dislikedArtistFactor = 0.15
    public static let sameArtistLastFactor = 0.30
    public static let seen7dFactor = 0.15
    public static let tagBreakFactor = 0.55
    public static let sameArtistWindowLimit = 3
    public static let sameArtistRecentWindow = 2
    public static let artistWindowSize = 20
    public static let tagWindowSize = 5
    public static let sessionPlayedLimit = 200

    // MARK: MMR 多样性

    public static let mmrPenaltyPerSim = 22.0
    public static let mmrRecentWindow = 5
    public static let shortlistPrefix = 14
    public static let shortlistLimit = 3

    // MARK: 播放质量 / 候选可播

    public static let playQualityFloor = 0.3
    public static let playQualityMax = 1.0
    public static let playQualityShortTrackSeconds = 1.0
    public static let playQualityShortCompleted = 1.0
    public static let playQualityShortIncomplete = 0.6
    public static let candidateMinSeconds = 45.0
    public static let candidateMaxSeconds = 1200.0

    // MARK: 召回 / 候选池

    public static let topArtistLimit = 4
    public static let topTagLimit = 3
    public static let recallQueryLimit = 3
    public static let recallSearchLimit = 20
    public static let recallPoolLimit = 40
    public static let keywordMinLength = 2
    public static let keywordMaxLength = 12
    public static let candidatePerArtistLimit = 2

    // MARK: 旧爱池 / 热榜（T3/T9）

    public static let oldChannelFreshnessHours = 48.0
    public static let stalenessMaxBonus = 18.0
    public static let stalenessPerDay = 0.6
    public static let hotSourceSize = 60
    public static let hotPoolLimit = 20
    public static let hotFreshnessDays = 7.0
    public static let hotBaseScore = 100.0
    public static let coldStartPlayThreshold = 3

    // MARK: 事件/落盘（T7）

    public static let maxPlayEvents = 600
    public static let playCompleteToleranceSeconds = 0.5
    public static let playCompletePositionRatio = 0.98
    public static let stateFilePath = "Data/HeartbeatState.json"

    // MARK: 时间换算与回填

    public static let secondsPerDay = 86_400.0
    public static let secondsPerHour = 3_600.0
    public static let searchBackfillStepDays = 1.5
    public static let searchBackfillMaxDays = 30.0
    public static let favoriteBackfillDays = 30.0
}

/// 规划/接续时序（标准 vs Demo 缩短；App 只选 timing，不写数字）。
public struct HeartbeatTiming: Equatable, Sendable {
    /// 起播后延迟多久开始规划（避开本曲首音频，T2）。
    public let planDelay: Duration
    /// 降级路径最多等正在进行的规划/预取多久（T2：10s）。
    public let fallbackWait: Duration
    /// 现场算一首的可等待预算。
    public let livePlanBudget: Duration
    /// 一次 lookahead 规划的总预算。
    public let lookaheadBudget: Duration
    /// 单个候选试流/预取的预算。
    public let candidateResolve: Duration
    /// 一次规划最多试几次候选（防死循环）。
    public let planAttempts: Int
    /// 提前算好几首（旧版 2）。
    public let lookahead: Int

    public init(planDelay: Duration, fallbackWait: Duration, livePlanBudget: Duration,
                lookaheadBudget: Duration, candidateResolve: Duration,
                planAttempts: Int, lookahead: Int) {
        self.planDelay = planDelay
        self.fallbackWait = fallbackWait
        self.livePlanBudget = livePlanBudget
        self.lookaheadBudget = lookaheadBudget
        self.candidateResolve = candidateResolve
        self.planAttempts = planAttempts
        self.lookahead = lookahead
    }

    public static let standard = HeartbeatTiming(
        planDelay: .seconds(2),
        fallbackWait: .seconds(10),
        livePlanBudget: .seconds(8),
        lookaheadBudget: .seconds(25),
        candidateResolve: .seconds(8),
        planAttempts: 4,
        lookahead: 2
    )

    /// 仅 DEBUG + `JZ_DEMO=1` + `JZ_HEARTBEAT_FAST=1` 使用；不改变产品稳态时序。
    public static let demo = HeartbeatTiming(
        planDelay: .milliseconds(60),
        fallbackWait: .seconds(1),
        livePlanBudget: .seconds(2),
        lookaheadBudget: .seconds(5),
        candidateResolve: .seconds(2),
        planAttempts: 4,
        lookahead: 2
    )
}
