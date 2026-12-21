import Foundation
import JZCore
import JZDomain
import JZAudio
import JZPlatform
import JZNetwork

/// `AppContainer` 的 M8-6 T7 封面兜底装配（拆文件满足 G06；组合根唯一在 App 层）。
///
/// 唯一 `CoverResolverLive`（JZNetwork）同时服务两处读取：
/// 1. `TrackArtwork`（SWIFTUI 环境 `.coverResolver(...)`，任务 T7 接入各封面视图）；
/// 2. 锁屏/控制中心 Now Playing 封面：`NowPlayingCenter.configureArtworkSources` 的 provider 用同一 resolver
///    + 当前 `DisplayedTrack`（`playback.snapshot().currentItem`，含本地旁车路径），loader 用同一个
///    `RemoteImageLoaderLive`（同一缓存/下采样/并发闸；不另开 URLSession、不重复缓存）。
/// 未注入时 NowPlayingCenter 保持旧行为；这里显式注入真实实现（Release 与 DEBUG 同一路径）。
extension AppContainer {
    /// 构造唯一封面解析器并把 Now Playing 封面来源接到它（provider 只读当前曲，loader 复用图片管线）。
    @MainActor
    static func makeCoverResolver(network: any HTTPTransport,
                                  diagnostics: any DiagnosticsPort,
                                  networkStatus: any NetworkStatusPort,
                                  nowPlaying: NowPlayingCenter,
                                  playback: PlaybackEngine,
                                  imageLoader: RemoteImageLoaderLive,
                                  downloads: any DownloadServing,
                                  downloadFiles: DownloadFileWriter) -> CoverResolverLive {
        let resolver = CoverResolverLive(
            transport: network,
            diagnostics: diagnostics,
            networkStatus: networkStatus,
            localCoverLocator: { track in
                // 下载/旧曲库旁车：记录里没写 coverURL 时，按文件名查 `Download/Cover/<基名>.jpg`；
                // 文件确实存在才返回（resolver 返回 .local 后 TrackArtwork 直读，不存在会占用位）。
                let items = await downloads.items()
                guard let item = items.first(where: { $0.track.id == track.id }),
                      let fileName = item.fileName else { return nil }
                let path = LocalLibraryPolicies.Writeback.coverSidecarPath(forFileName: fileName)
                return await downloadFiles.exists(at: path) ? path : nil
            }
        )
        nowPlaying.configureArtworkSources(
            provider: { item in
                // 只给「当前音乐项」解析封面：助眠/识曲等非音乐 Now Playing 不得借用暂停中的音乐封面
                // （尤其助眠 title="助眠模式"/artworkURL=nil 时 currentItem 仍在，忽略 item 会串图）。
                guard let current = await playback.snapshot().currentItem,
                      let track = NowPlayingArtworkPolicy.musicTrack(for: item, current: current) else {
                    return nil
                }
                let resolution = await resolver.cover(for: CoverQuery(track: track,
                                                                     existingURL: track.coverURL))
                return resolution.imageURLString
            },
            loader: { source, maxPixel in
                if case .data(let data) = await imageLoader.load(urlString: source, maxPixel: maxPixel) {
                    return data
                }
                return nil
            }
        )
        return resolver
    }
}
