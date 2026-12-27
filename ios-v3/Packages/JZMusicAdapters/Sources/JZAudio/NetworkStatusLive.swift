import Foundation
#if canImport(Network)
import Network
#endif
import JZDomain

/// 网络可达性：NWPathMonitor 只维护最新状态，查询同步返回（FR-SRC-008）。
/// T46：同时广播状态变化，播放引擎在离线失败后网恢复时自动续播同一首（不再要求用户点重试）。
public final class NetworkStatusLive: NetworkStatusPort, NetworkReachabilityObserving,
                                      @unchecked Sendable {
    private let lock = NSLock()
    private var offline = false
    private let broadcaster = EventBroadcaster<Bool>()

    #if canImport(Network)
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "jz.network-status")
    #endif

    public init() {
        #if canImport(Network)
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let next = path.status != .satisfied
            self.lock.lock()
            let changed = self.offline != next
            self.offline = next
            self.lock.unlock()
            if changed { self.broadcaster.emit(next) }
        }
        monitor.start(queue: queue)
        #endif
    }

    deinit {
        #if canImport(Network)
        monitor.cancel()
        #endif
    }

    public func isOffline() async -> Bool {
        lock.withLock { offline }
    }

    public func offlineChanges() -> AsyncStream<Bool> {
        let initial = lock.withLock { offline }
        let base = broadcaster.stream()
        return AsyncStream { continuation in
            continuation.yield(initial)
            let forwarding = Task {
                for await value in base {
                    continuation.yield(value)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in forwarding.cancel() }
        }
    }
}
