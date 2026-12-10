import Foundation

















@MainActor
final class LaunchGate {

    static let shared = LaunchGate()

    private(set) var splashFinished = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    private init() {}


    func markSplashFinished() {
        guard !splashFinished else { return }
        splashFinished = true
        let pending = waiters
        waiters.removeAll()
        for cont in pending { cont.resume() }
    }


    func waitForSplash(timeout: Double = 3) async {
        if splashFinished { return }
        let timeoutTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(max(0.1, timeout) * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.markSplashFinished()
        }
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            if splashFinished {
                cont.resume()
            } else {
                waiters.append(cont)
            }
        }
        timeoutTask.cancel()
    }


    func resetForTesting() {
        splashFinished = false
    }
}
