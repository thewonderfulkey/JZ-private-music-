import Foundation
import Network

/// 全 App 唯一的「现在有没有网」真值源。
///
/// 取流失败分两种：**这首歌没有源**（版权/曲库）和**此刻整条链路没网**。
/// 两件事的处理完全不同：前一种可以换下一首，后一种换多少首都一样，只能等网回来。
/// 以前没有这个区分，7 首歌连着各等 22 秒、然后被自动跳过，就是把它当成了「这首歌没源」。
@MainActor
final class NetworkReachability {

    static let shared = NetworkReachability()
    private init() {}

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.jz.network.reachability")

    /// 先当有网；第一次 path 回调会纠正。宁可多试一次，也不要开机就误判离线。
    private(set) var isOnline = true

    private var onlineWaiters: [CheckedContinuation<Void, Never>] = []
    private var installed = false

    func install() {
        guard !installed else { return }
        installed = true
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in
                self?.apply(online: online)
            }
        }
        monitor.start(queue: queue)
    }

    /// 等到网络恢复（已经在线则立即返回）。调用方负责超时与次数上限。
    func waitUntilOnline() async {
        guard !isOnline else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            onlineWaiters.append(continuation)
        }
    }

    private func apply(online: Bool) {
        let wasOnline = isOnline
        isOnline = online
        guard online, !wasOnline else { return }
        let waiters = onlineWaiters
        onlineWaiters.removeAll()
        for waiter in waiters { waiter.resume() }
    }
}
