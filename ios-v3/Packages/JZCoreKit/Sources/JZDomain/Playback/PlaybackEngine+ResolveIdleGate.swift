import Foundation
import JZCore

/// T91：解析空闲闸（后台标签网络让路取流）。
/// 从 `PlaybackEngine` 主文件拆出满足 G06；等待者存主类型（全部状态变更经 `publish()` 唤醒）。
extension PlaybackEngine {
    /// 等取流解析（当前曲 resolve 或下一首预取 resolve）空闲再返回；空闲时立即返回。
    /// 后台标签补全在每次外部查询前调用，保证标签网络不抢首播/预取的网络预算。
    public func waitUntilResolveIdle() async {
        guard resolveBusy else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            if resolveBusy {
                resolveIdleWaiters.append(continuation)
            } else {
                continuation.resume()
            }
        }
    }

    var resolveBusy: Bool {
        state.phase == .resolving || state.prefetch.phase == .resolving
    }

    func notifyResolveIdleIfNeeded() {
        guard !resolveBusy, !resolveIdleWaiters.isEmpty else { return }
        let waiters = resolveIdleWaiters
        resolveIdleWaiters.removeAll()
        for waiter in waiters { waiter.resume() }
    }
}
