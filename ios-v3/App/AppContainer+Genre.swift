import Foundation
import JZCore
import JZDomain
import JZFeatures
import JZNetwork
import JZPlatform

/// T81/T82/T89/T90 曲风装配：`GenreStore` 是唯一真值源（落盘 `Data/GenreStore.json`），
/// 本地 GENRE/年份读取复用下载库的 `LocalAudioLocator` 与唯一 `TagReadingLive`；
/// 外部补全按 Last.fm（有 key 才启用）→ iTunes → QQ 音乐 → 酷狗 → 网易云顺序补齐，
/// 唯一入口是后台 `GenrePrefetchEngine`（逐首串行、播放解析让路、403/429 立即停、T90）。
struct GenreServices {
    let store: GenreStore
    let model: GenreModel
    let prefetch: GenrePrefetchEngine
}

/// 本地库标签预取目标：收藏 + 最近播放 + 已完成下载（按 TrackID 去重；最近可见的优先）。
struct LibraryGenreTargetSource: GenrePrefetchTargetProviding {
    let favorites: any FavoriteReading
    let recentPlays: any RecentPlayRecording
    let downloads: any DownloadServing

    func genrePrefetchTargets() async -> [GenrePrefetchTarget] {
        let favoriteTracks = await favorites.favorites().map(\.track)
        let recentTracks = await recentPlays.recentPlays()
        let downloadedTracks = await downloads.items()
            .filter { $0.status == .completed }
            .map(\.track)
        var seen = Set<TrackID>()
        var targets: [GenrePrefetchTarget] = []
        for track in favoriteTracks + recentTracks + downloadedTracks {
            guard seen.insert(track.id).inserted else { continue }
            let title = track.title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty else { continue }
            targets.append(GenrePrefetchTarget(track: track))
        }
        return targets
    }
}

extension AppContainer {
    /// 构造曲风唯一仓库 + 视图模型 + 后台预取队列；`AppContainer` 只存结果并注入 `RootShellView`。
    @MainActor
    static func makeGenreServices(
        files: any FileStore,
        local: any LocalAudioLocating,
        diagnostics: any DiagnosticsPort,
        factory: FeatureFactory,
        network: any HTTPTransport,
        externalLookups: Bool,
        playback: PlaybackEngine,
        favorites: any FavoriteReading,
        recentPlays: any RecentPlayRecording,
        downloads: any DownloadServing
    ) -> GenreServices {
        let lastFMKey = (Bundle.main.object(forInfoDictionaryKey: "LastFMAPIKey") as? String) ?? ""
        // demo/UI 测试环境不访问外部网络（与 demo 替换搜索/取流一致，保证确定性）。
        let lookups: [any GenreLookupProviding] = externalLookups ? [
            LastFMGenreLookup(transport: network, diagnostics: diagnostics, apiKey: lastFMKey),
            ITunesGenreLookup(transport: network, diagnostics: diagnostics),
            QQGenreLookup(transport: network, diagnostics: diagnostics),
            KugouGenreLookup(transport: network, diagnostics: diagnostics),
            NeteaseGenreLookup(transport: network, diagnostics: diagnostics),
        ] : []
        let waitForPlaybackIdle: @Sendable () async -> Void = { await playback.waitUntilResolveIdle() }
        let store = GenreStore(files: files, reader: TagReadingLive(), locator: local,
                               diagnostics: diagnostics, lookups: lookups,
                               waitForExternalClearance: waitForPlaybackIdle)
        let source = LibraryGenreTargetSource(favorites: favorites, recentPlays: recentPlays,
                                              downloads: downloads)
        let prefetch = GenrePrefetchEngine(store: store, source: source,
                                           diagnostics: diagnostics,
                                           waitForPlaybackIdle: waitForPlaybackIdle)
        return GenreServices(store: store,
                             model: factory.makeGenreModel(store: store, prefetcher: prefetch),
                             prefetch: prefetch)
    }
}
