import Foundation
import JZDomain

/// 助眠定时与节拍的唯一真实实现（`SleepScheduling`；引擎/视图不 sleep、不 Timer）。
///
/// - 一次性定时：`ContinuousClock().sleep(for:)` 到点后调用一次 handler；取消即 `Task.cancel()`，
///   被取消时直接返回、不触发 handler。
/// - 周期节拍：按 `interval` 循环调用 handler（层包络 / 30s 淡出）；取消后退出循环。
/// - 两者都只创建 `Task`，不阻塞、不占启动路径；不碰 `Timer`/`asyncAfter`。
///   节拍从「睡完一个 interval」开始回调（与旧版 `Timer` 首次触发时机一致）。
public struct SleepSchedulerLive: SleepScheduling {
    public init() {}

    public func schedule(after delay: Duration,
                         _ handler: @escaping @Sendable () async -> Void) -> SleepScheduledTask {
        let task = Task {
            do {
                try await ContinuousClock().sleep(for: delay)
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            await handler()
        }
        return SleepTaskHandle(task: task)
    }

    public func startTicker(interval: Duration,
                            _ handler: @escaping @Sendable () async -> Void) -> SleepScheduledTask {
        let task = Task {
            while !Task.isCancelled {
                do {
                    try await ContinuousClock().sleep(for: interval)
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                await handler()
            }
        }
        return SleepTaskHandle(task: task)
    }
}

/// `SleepScheduledTask` 的 Task 包装：只暴露取消（取消后睡眠抛 `CancellationError` 即退出）。
struct SleepTaskHandle: SleepScheduledTask {
    private let task: Task<Void, Never>

    init(task: Task<Void, Never>) {
        self.task = task
    }

    func cancel() {
        task.cancel()
    }
}
