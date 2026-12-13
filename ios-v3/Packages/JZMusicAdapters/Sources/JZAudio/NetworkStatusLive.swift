import Foundation
#if canImport(Network)
import Network
#endif
import JZDomain

/// 网络可达性：NWPathMonitor 只维护最新状态，查询同步返回（FR-SRC-008）。
public final class NetworkStatusLive: NetworkStatusPort, @unchecked Sendable {
    private let lock = NSLock()
    private var offline = false

    #if canImport(Network)
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "jz.network-status")
    #endif

    public init() {
        #if canImport(Network)
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            self.lock.lock()
            self.offline = path.status != .satisfied
            self.lock.unlock()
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
}
