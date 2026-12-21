import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import JZCore
import JZDomain

/// 锁屏 / 控制中心：系统信息写入 + 远程命令转发（FR-SYS-001 / FR-PLAY-009）。
///
/// M8-6 T7（锁屏封面尽量与 App 内同一张图；不改 `PlaybackEngine`/`NowPlayingPort` 契约）：
/// - 可选注入 `artworkSourceProvider`：按当前 `NowPlayingItem` 解析封面来源（远程 URL 或本地旁车路径），
///   App 组合根用 `CoverResolverLive` + 当前 `DisplayedTrack` 实现（含兜底封面；B 站行只认行内封面）；
/// - 可选注入 `artworkDataLoader`：用 `RemoteImageLoaderLive` 同一缓存/下采样/并发闸取字节（避免 `URLSession.shared` 第二次请求与 `Cache.db`）；
/// - 两者都不注入时保持旧行为：只用 `NowPlayingItem.artworkURL`（现有源 URL），http(s) 走 `URLSession.shared`、本地路径读文件；
/// - 封面解析失败/为空只是无图，不影响标题/歌手/进度/命令；切歌 token 防迟到图覆盖新歌。
public final class NowPlayingCenter: NowPlayingPort, @unchecked Sendable {
    private let events = EventBroadcaster<NowPlayingCommand>()
    private let diagnostics: (any DiagnosticsPort)?
    private let system = NowPlayingSystem()
    private let lock = NSLock()
    private var artworkToken = UUID()
    private var artworkTask: Task<Void, Never>?
    private var artworkKey: String?
    private var artworkData: Data?
    private var artworkSourceProvider: (@Sendable (NowPlayingItem) async -> String?)?
    private var artworkDataLoader: (@Sendable (String, Int) async -> Data?)?

    public init(diagnostics: (any DiagnosticsPort)? = nil,
                artworkSourceProvider: (@Sendable (NowPlayingItem) async -> String?)? = nil,
                artworkDataLoader: (@Sendable (String, Int) async -> Data?)? = nil) {
        self.diagnostics = diagnostics
        self.artworkSourceProvider = artworkSourceProvider
        self.artworkDataLoader = artworkDataLoader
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

    /// App 组合根在 `imageLoader` / `coverResolver` / `playback` 建好后接线（可在 `NowPlayingCenter.init` 之后调用）。
    /// `provider` 返回远程 URL 或本地旁车路径；`loader` 建议传 `imageLoader.load(urlString:maxPixel:)` 的闭包。
    public func configureArtworkSources(
        provider: (@Sendable (NowPlayingItem) async -> String?)?,
        loader: (@Sendable (String, Int) async -> Data?)?) {
        lock.withLock {
            artworkSourceProvider = provider
            artworkDataLoader = loader
            artworkKey = nil
            artworkData = nil
            artworkTask?.cancel()
            artworkTask = nil
            artworkToken = UUID()
        }
    }

    public func update(_ item: NowPlayingItem) async {
        let cachedArtwork = lock.withLock { () -> Data? in
            let key = Self.cacheKey(for: item)
            if artworkKey != key {
                artworkKey = key
                artworkData = nil
                artworkTask?.cancel()
                artworkTask = nil
                let token = UUID()
                artworkToken = token
                let provider = artworkSourceProvider
                let loader = artworkDataLoader
                let hasDirectURL = item.artworkURL != nil
                if provider != nil || hasDirectURL {
                    artworkTask = Task { [weak self] in
                        await self?.loadArtwork(item: item, provider: provider,
                                                loader: loader, token: token)
                    }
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
            artworkKey = nil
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

    // MARK: - 封面字节

    private func loadArtwork(item: NowPlayingItem,
                             provider: (@Sendable (NowPlayingItem) async -> String?)?,
                             loader: (@Sendable (String, Int) async -> Data?)?,
                             token: UUID) async {
        let source: String?
        if let provider {
            source = await provider(item)
        } else {
            source = item.artworkURL?.absoluteString
        }
        guard !Task.isCancelled else { return }
        guard let raw = source?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return
        }
        let data: Data?
        if let loader {
            data = await loader(raw, Self.artworkMaxPixel)
        } else {
            data = await loadLegacy(source: raw)
        }
        guard !Task.isCancelled else { return }
        guard let data, !data.isEmpty else {
            diagnostics?.record("nowplaying.artwork-unavailable", level: .warning)
            return
        }
        let accepted = lock.withLock { () -> Bool in
            guard artworkToken == token else { return false }
            artworkData = data
            return true
        }
        guard accepted else { return }
        await MainActor.run {
            system.applyArtwork(data)
        }
    }

    /// 未注入 `CoverResolverLive`/`RemoteImageLoaderLive` 时的旧路径：只用已有 `artworkURL` 直读。
    /// 远程走 `URLSession.shared`（兼容期），本地路径读 Documents；注入后不再走这里。
    private func loadLegacy(source: String) async -> Data? {
        guard let parsed = ImagePolicy.source(for: source) else {
            diagnostics?.record("nowplaying.artwork-invalid", level: .warning)
            return nil
        }
        switch parsed {
        case .local(let path):
            let url: URL
            if path.hasPrefix("/") {
                url = URL(fileURLWithPath: path)
            } else {
                let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
                    ?? FileManager.default.temporaryDirectory
                url = base.appendingPathComponent(path)
            }
            return try? Data(contentsOf: url)
        case .remote(let normalized):
            guard let url = URL(string: normalized) else { return nil }
            do {
                var request = URLRequest(url: url)
                request.timeoutInterval = TimeBudget.image.timeInterval
                let (data, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                    diagnostics?.record("nowplaying.artwork-http:\(http.statusCode)", level: .warning)
                    return nil
                }
                return data
            } catch is CancellationError {
                return nil
            } catch {
                diagnostics?.record("nowplaying.artwork-failed", level: .warning)
                return nil
            }
        }
    }

    /// 切歌/元数据/已有 URL 变化时重取；同一首歌的进度更新不触发重取。
    private static func cacheKey(for item: NowPlayingItem) -> String {
        "\(item.title)|\(item.artist)|\(item.album)|\(item.artworkURL?.absoluteString ?? "-")"
    }

    /// 锁屏/控制中心封面边长上限（与 App 播放页同源图；下采样由加载器执行）。
    private static let artworkMaxPixel = 600
}
