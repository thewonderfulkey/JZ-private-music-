import Foundation

/// 「App 启动就绪」闸（M8-S1，FR-SYS-004 / FR-APP-012 冷启动）：
///
/// 为什么需要：快捷指令冷启动时 `perform()` 可能早于 `PlaybackEngine.start()` 把请求投进 `IntentInbox`；
/// 若路由在启动任务完成前 drain，`playFavorites` 的 `shuffleAll` 会被随后的快照 restore 覆盖，识曲自动开始
/// 也可能被 restore 的音乐打断。所有 Intent/深链执行都必须等这个闸打开（App 启动 task 在
/// `playback.start()` 与 `seedDemoQueueIfNeeded()` 之后 `markReady()`）。
///
/// 纯并发原语：无 I/O、无时钟、无业务状态；`markReady` 幂等；`waitUntilReady` 可多等待者并发；
/// 先 `markReady` 后 `waitUntilReady` 立即返回。
public actor LaunchGate {
    private var ready = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    public init() {}

    /// 打开闸；幂等（重复调用不重复唤醒）。
    public func markReady() {
        guard !ready else { return }
        ready = true
        let pending = waiters
        waiters.removeAll()
        for waiter in pending {
            waiter.resume()
        }
    }

    /// 等闸打开；已打开立即返回。可多等待者并发，不会被取消语义影响（调用方任务取消时仍由 resume 收尾）。
    public func waitUntilReady() async {
        if ready { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            if ready {
                continuation.resume()
            } else {
                waiters.append(continuation)
            }
        }
    }

    /// 当前是否已就绪（只读；测试/诊断用，不参与业务判断）。
    public var isReady: Bool { ready }

    /// 等待中的任务数（只读；测试用，防 continuation 泄漏）。
    var waiterCount: Int { waiters.count }
}
