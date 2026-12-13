import Foundation

/// 播放相关阈值（G01：数字只许出现在 Policies / TimeBudget）。
public enum PlaybackPolicies {
    /// 自动续播连续无源的上限：到这个数就停住并提示（FR-PLAY-006）
    public static let autoSkipLimit = 3
    /// 预取窗口：剩余 20–30 秒（FR-PLAY-007）
    public static let prefetchWindowSeconds: ClosedRange<Double> = 20...30
    /// 预取失败重试次数上限（FR-PLAY-007）
    public static let prefetchMaxAttempts = 2
    /// 预取失败后的重试间隔
    public static let prefetchRetryDelaySeconds: Double = 5
    /// 断点恢复：至少播过 3 秒（FR-PLAY-012）
    public static let resumeMinPositionSeconds: Double = 3
    /// 断点恢复：离结尾至少 8 秒（FR-PLAY-012）
    public static let resumeMinRemainingSeconds: Double = 8
    /// 快照里当前曲之后最多保留 50 首（FR-PLAY-012）
    public static let snapshotAheadLimit = 50
    /// seek 校验容差
    public static let seekToleranceSeconds: Double = 0.4
    /// seek 校验重试上限
    public static let seekRetryLimit = 2
    /// 判定"播到结尾"的容差
    public static let trackEndToleranceSeconds: Double = 0.05
    /// 播放进度回调间隔
    public static let tickIntervalSeconds: Double = 0.5
    /// 随机模式走完一轮后的重洗上限（防止无限重洗）
    public static let shuffleReshuffleLimit = 1
}
