import Foundation
import Network






@MainActor
final class NetworkReachability {

    static let shared = NetworkReachability()
    private init() {}

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.jz.network.reachability")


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
