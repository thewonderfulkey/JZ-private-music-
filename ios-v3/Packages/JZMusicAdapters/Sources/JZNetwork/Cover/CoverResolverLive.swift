import Foundation
import JZCore
import JZDomain

/// 封面解析的 live 装配（JZNetwork）：`CoverResolver`（JZDomain 编排/规则）+ `NetworkCoverFetcher`（四源/网易 detail）
/// + `CoverCacheFileStore`（`Library/Caches/Covers/resolutions.json`）。
///
/// App 根注入示例（lead/T6）：
/// ```swift
/// // AppContainer
/// let coverResolver = CoverResolverLive(transport: network, diagnostics: diagnostics,
///                                       networkStatus: networkStatus,
///                                       localCoverLocator: { track in ... }) // 可选：下载旁车定位
/// // JZMusicApp 根层（与 `.remoteImageLoader(container.imageLoader)` 并列）
/// .coverResolver(container.coverResolver)
/// ```
/// 不持账号/cookie；不写记录；只读公开接口，所有请求走同一 `HTTPTransport`（与搜索/榜单同网络层）。
public actor CoverResolverLive: CoverResolving {
    private let core: CoverResolver

    public init(transport: any HTTPTransport,
                diagnostics: any DiagnosticsPort,
                networkStatus: (any NetworkStatusPort)? = nil,
                localCoverLocator: (@Sendable (DisplayedTrack) async -> String?)? = nil,
                cacheDirectory: URL? = nil,
                fileManager: FileManager = .default) {
        let fetcher = NetworkCoverFetcher(transport: transport,
                                          diagnostics: diagnostics,
                                          networkStatus: networkStatus,
                                          localCoverLocator: localCoverLocator)
        let store = CoverCacheFileStore(directory: cacheDirectory ?? Self.defaultCacheDirectory(fileManager: fileManager),
                                        fileManager: fileManager)
        self.core = CoverResolver(fetcher: fetcher, persisting: store)
    }

    public func cover(for query: CoverQuery) async -> CoverResolution {
        await core.cover(for: query)
    }

    public func reportImageFailure(urlString: String, for query: CoverQuery) async {
        await core.reportImageFailure(urlString: urlString, for: query)
    }

    public func isKnownDeadURL(_ urlString: String) async -> Bool {
        await core.isKnownDeadURL(urlString)
    }

    /// 解析缓存目录：`Library/Caches/Covers`（系统可清、存储自检可统计；与 `Caches/Images` 并列）。
    public static func defaultCacheDirectory(fileManager: FileManager = .default) -> URL {
        let base = fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        return base.appendingPathComponent("Covers", isDirectory: true)
    }
}

/// 解析缓存落盘（`Covers/resolutions.json`）：损坏/缺失 → 空状态；写失败静默（缓存可丢，不影响展示）。
/// 注意：`CoverCacheState` 只存 `key → URL/失败/deadURL`，不存 `DisplayedTrack`、不写收藏/最近/下载记录。
actor CoverCacheFileStore: CoverCachePersisting {
    private let fileURL: URL
    private let fileManager: FileManager

    init(directory: URL, fileManager: FileManager = .default) {
        self.fileURL = directory.appendingPathComponent("resolutions.json", isDirectory: false)
        self.fileManager = fileManager
    }

    func loadState() async -> CoverCacheState {
        guard let data = try? Data(contentsOf: fileURL) else { return .empty }
        return (try? JSONDecoder().decode(CoverCacheState.self, from: data)) ?? .empty
    }

    func saveState(_ state: CoverCacheState) async {
        do {
            try fileManager.createDirectory(at: fileURL.deletingLastPathComponent(),
                                            withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(state)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // 缓存写失败不阻塞、不影响本次解析结果；下次仍可重算。
        }
    }
}
