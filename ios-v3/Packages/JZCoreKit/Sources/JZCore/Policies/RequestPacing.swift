import Foundation

/// 同一端点连续请求的最小间隔闸（T40）。
///
/// 用途：歌手页「显示更多」每点一次就是一次酷我 `artistMusic` 请求；用户连点时请求会在
/// 10 秒内发出 8 次以上，触发服务端按 IP 的频率限制（HTTP 429「超过阈值」），此后所有翻页都失败。
/// 这里把同一端点的请求串行排队并拉开最小间隔，**从源头避免触发限流**；它不是重试——
/// 429/403/cancelled 仍由 `RetryPolicies.isRetryable` 硬拒绝（老板红线）。
///
/// 闸只负责“排队到槽位”；等待时长可注入（测试用假 sleeper 确定性验证），生产用 ContinuousClock。
public actor RequestPacingGate {
    private let minInterval: Duration
    private let sleeper: @Sendable (Duration) async throws -> Void
    private let now: @Sendable () -> ContinuousClock.Instant
    /// 下一个可用请求槽位；nil = 还没有请求。
    private var nextFree: ContinuousClock.Instant?

    public init(minInterval: Duration,
                sleeper: @escaping @Sendable (Duration) async throws -> Void = {
                    try await ContinuousClock().sleep(for: $0)
                },
                now: @escaping @Sendable () -> ContinuousClock.Instant = { ContinuousClock().now }) {
        self.minInterval = minInterval
        self.sleeper = sleeper
        self.now = now
    }

    /// 等到自己的请求槽位（按调用顺序排队）；返回本次实际等待时长（测试/诊断用）。
    /// 等待被取消时把错误抛回调用方（适配器映射为 `AppFailure.cancelled`，不带着取消状态发请求）。
    @discardableResult
    public func waitTurn() async throws -> Duration {
        let current = now()
        let slot: ContinuousClock.Instant
        if let nextFree, nextFree > current {
            slot = nextFree
        } else {
            slot = current
        }
        nextFree = slot.advanced(by: minInterval)
        let delay = current.duration(to: slot)
        if delay > .zero {
            try await sleeper(delay)
        }
        return delay
    }
}
