import Foundation

/// 播放相关阈值（G01：数字只许出现在 Policies / TimeBudget）。
public enum PlaybackPolicies {
    /// 自动续播连续无源的上限：到这个数就停住并提示（FR-PLAY-006）
    public static let autoSkipLimit = 3
    /// 解析阶段（还没拿到音频）瞬态失败自动重试上限（T87）：用户主动点的歌也不先弹“重试”。
    public static let maxResolveRetries = 1
    /// 解析阶段自动重试前的短退避：等瞬时网络抖动过去再试同一首。
    public static let resolveRetryDelay: Duration = .milliseconds(800)

    /// 解析阶段失败是否值得自动重试（403/429/离线/取消/身份拒绝不重试，不绕红线）。
    public static func isResolveRetryable(_ failure: AppFailure) -> Bool {
        switch failure {
        case .noSource, .timeout, .decodeFailed:
            return true
        case .offline, .cancelled, .identityRejected, .placeholderRejected, .encryptedRejected:
            return false
        case .httpStatus(let status):
            return RetryPolicies.isRetryable(status: status)
        case .unknown(let code):
            return RetryPolicies.transientUnknownCodes.contains(code)
        default:
            return false
        }
    }
    /// 预取窗口：最后 20 秒内（1...20s；含 seek 后落入末尾；FR-PLAY-007 / T33）
    public static let prefetchWindowSeconds: ClosedRange<Double> = 1...20
    /// 预取失败重试次数上限（FR-PLAY-007）
    public static let prefetchMaxAttempts = 2
    /// 预取失败后的重试间隔
    public static let prefetchRetryDelaySeconds: Double = 5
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
