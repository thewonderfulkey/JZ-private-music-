import Foundation
#if canImport(Network)
import Network
#endif
import JZDomain

/// 下载的蜂窝判定（`DownloadNetworkPort`）：只回答「当前走的接口是不是蜂窝」，
/// 「仅 Wi-Fi」的拦截在 `DownloadEngine` 里做（与播放的离线判定分开）。
public final class DownloadNetworkLive: DownloadNetworkPort, @unchecked Sendable {
    private let lock = NSLock()
    private var cellular = false

    #if canImport(Network)
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "jz.download-network")
    #endif

    public init() {
        #if canImport(Network)
        monitor.pathUpdateHandler = { [weak self] path in
            self?.apply(path)
        }
        monitor.start(queue: queue)
        #endif
    }

    deinit {
        #if canImport(Network)
        monitor.cancel()
        #endif
    }

    public func isCellular() async -> Bool {
        lock.withLock { cellular }
    }

    #if canImport(Network)
    private func apply(_ path: NWPath) {
        let value = path.usesInterfaceType(.cellular)
        lock.lock()
        cellular = value
        lock.unlock()
    }
    #endif
}
