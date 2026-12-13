import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import JZCore
import JZDomain

/// 锁屏 / 控制中心：系统信息写入 + 远程命令转发（FR-SYS-001 / FR-PLAY-009）。
public final class NowPlayingCenter: NowPlayingPort, @unchecked Sendable {
    private let events = EventBroadcaster<NowPlayingCommand>()
    private let diagnostics: (any DiagnosticsPort)?
    private let system = NowPlayingSystem()
    private let lock = NSLock()
    private var artworkToken = UUID()
    private var artworkTask: Task<Void, Never>?
    private var artworkURL: URL?
    private var artworkData: Data?

    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
        let events = self.events
        let system = self.system
        Task { @MainActor in
            system.installRemoteHandlers { command in
                events.emit(command)
            }
        }
    }

    deinit {
        artworkTask?.cancel()
        let system = self.system
        Task { @MainActor in
            system.removeRemoteHandlers()
        }
    }

    public func update(_ item: NowPlayingItem) async {
        let cachedArtwork = lock.withLock { () -> Data? in
            if artworkURL != item.artworkURL {
                artworkURL = item.artworkURL
                artworkData = nil
                artworkTask?.cancel()
                artworkTask = nil
                if let url = item.artworkURL {
                    let token = UUID()
                    artworkToken = token
                    artworkTask = Task { [weak self] in
                        await self?.loadArtwork(url, token: token)
                    }
                } else {
                    artworkToken = UUID()
                }
            }
            return artworkData
        }
        await MainActor.run {
            system.apply(item, artworkData: cachedArtwork)
        }
    }

    public func clear() async {
        lock.withLock {
            artworkTask?.cancel()
            artworkTask = nil
            artworkURL = nil
            artworkData = nil
            artworkToken = UUID()
        }
        await MainActor.run {
            system.clear()
        }
    }

    public func commands() async -> AsyncStream<NowPlayingCommand> {
        events.stream()
    }

    private func loadArtwork(_ url: URL, token: UUID) async {
        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = TimeBudget.image.timeInterval
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse {
                let checked = HTTPResponse(status: http.statusCode, body: data)
                guard checked.isSuccess else { throw AppFailure.httpStatus(http.statusCode) }
            }
            guard !Task.isCancelled else { return }
            let accepted = lock.withLock { () -> Bool in
                guard artworkToken == token else { return false }
                artworkData = data
                return true
            }
            guard accepted else { return }
            await MainActor.run {
                system.applyArtwork(data)
            }
        } catch let failure as AppFailure {
            diagnostics?.record("nowplaying.artwork-failed:\(failure)", level: .warning)
        } catch is CancellationError {
            return
        } catch {
            diagnostics?.record("nowplaying.artwork-failed", level: .warning)
        }
    }
}
