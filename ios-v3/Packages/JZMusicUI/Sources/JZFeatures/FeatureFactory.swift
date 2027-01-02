import JZCore
import JZDomain

@MainActor
public struct FeatureFactory {
    public init() {}

    public func makeRootViewModel() -> RootViewModel {
        RootViewModel()
    }

    public func makeSearchModel(search: any SearchServing,
                                library: any SearchHistoryRecording) -> SearchModel {
        SearchModel(search: search, library: library)
    }

    /// M6-S1/S2 发现页主屏模型：首帧初值由 AppContainer 用缓存 prime 同步算出（含 S2 子行）。
    public func makeDiscoverModel(engine: DiscoverFeedEngine,
                                  initial: [DiscoverSectionSnapshot],
                                  initialSubRows: [DiscoverSubRowSnapshot] = []) -> DiscoverModel {
        DiscoverModel(engine: engine, initial: initial, initialSubRows: initialSubRows)
    }

    /// M7-S2：`heartbeat` 放参数末尾默认 nil，既有调用/旧用例保持可编译；App 组合根注入引擎。
    public func makePlayerModel(engine: any PlaybackControlling,
                                starter: any QueueStarting,
                                lyrics: any LyricsServing,
                                offsets: any LyricsOffsetStoring,
                                settings: SettingsStore,
                                heartbeat: (any HeartbeatServing)? = nil) -> PlayerModel {
        PlayerModel(engine: engine, starter: starter, lyrics: lyrics,
                    offsets: offsets, settings: settings, heartbeat: heartbeat)
    }

    /// M8-S1：`diagnosticsExporter` 放末尾且不给默认值 —— 导出诊断是产品主入口，
    /// 组合根必须显式注入真实实现（测试/预览用 fake 也走同一参数，不靠隐式空实现）。
    /// 下载完成通知中心同样不给默认值：设置页与 `DownloadNotifierLive` 必须共用 AppContainer 的同一份真值源。
    public func makeSettingsModel(settings: SettingsStore,
                                  lyricsCache: any LyricsCachePort,
                                  mediaCache: any MediaCacheAdmin,
                                  library: any LibraryDataAdmin,
                                  exporter: any FavoritesExporting,
                                  appVersion: any AppVersionReading,
                                  backup: any BackupExclusionPort,
                                  heartbeat: (any HeartbeatAdmin)? = nil,
                                  downloadNotifications: DownloadNotificationCenter,
                                  diagnosticsExporter: any DiagnosticsExporting) -> SettingsModel {
        SettingsModel(settings: settings, lyricsCache: lyricsCache, mediaCache: mediaCache,
                      library: library, exporter: exporter,
                      diagnosticsExporter: diagnosticsExporter,
                      appVersion: appVersion, backup: backup, heartbeat: heartbeat,
                      downloadNotifications: downloadNotifications)
    }

    public func makePlaybackDiagnosticsModel(reader: any DiagnosticsReading,
                                             launchState: any LaunchStateReading,
                                             clipboard: any ClipboardWriting)
        -> PlaybackDiagnosticsModel {
        PlaybackDiagnosticsModel(reader: reader, launchState: launchState, clipboard: clipboard)
    }

    public func makeFavoriteModel(store: any FavoriteStoring) -> FavoriteModel {
        FavoriteModel(store: store)
    }

    public func makeDownloadModel(serving: any DownloadServing,
                                  losslessUpgrade: (any LosslessUpgradeServing)? = nil,
                                  autoLoadsNextPage: Bool = true) -> DownloadModel {
        DownloadModel(service: serving, losslessUpgrade: losslessUpgrade,
                      autoLoadsNextPage: autoLoadsNextPage)
    }

    /// T81/T90 曲风视图模型：唯一真值源 `GenreStore` 与后台预取队列由 App 组合根构造后注入。
    public func makeGenreModel(store: GenreStore,
                               prefetcher: (any GenrePrefetchEnqueuing)? = nil) -> GenreModel {
        GenreModel(store: store, prefetcher: prefetcher)
    }

    /// M7-S1 识曲页模型：引擎 / 唯一队列入口 / 设置 / 「去设置」端口全部由 AppContainer 组合根注入。
    public func makeRecognizeModel(engine: any RecognizeControlling,
                                   starter: any QueueStarting,
                                   settings: SettingsStore,
                                   settingsOpener: any SystemSettingsOpening,
                                   activity: (any RecognitionActivityPublishing)? = nil,
                                   favorites: FavoriteModel? = nil) -> RecognizeModel {
        RecognizeModel(engine: engine, starter: starter, settings: settings,
                       settingsOpener: settingsOpener, activity: activity,
                       favorites: favorites)
    }

    /// T106 分享唯一视图模型（卡片 + 歌曲）：系统分享/临时下载/元数据内嵌/封面/取图全部由组合根注入。
    public func makeShareModel(share: any ShareSongServing,
                               metadata: any ShareMetadataEmbedding,
                               covers: any CoverResolving,
                               images: any RemoteImageLoading,
                               presenter: any SharePresenting) -> ShareModel {
        ShareModel(share: share, metadata: metadata, covers: covers,
                   images: images, presenter: presenter)
    }

    /// M7-S3 助眠页模型：只注入引擎端口（`SleepServing`）；目录/组合/下载实现由 App 组合根构造后传入。
    public func makeSleepModel(serving: any SleepServing) -> SleepModel {
        SleepModel(serving: serving)
    }

    /// 本地导入 / 编辑 / 写回 / 补全 / 存储自检的唯一状态入口（M5-S3）。
    public func makeLocalLibraryModel(serving: any LocalLibraryServing) -> LocalLibraryModel {
        LocalLibraryModel(service: serving) // gate-g20-ok 这里造的是视图状态模型，不是导入实现（实现只由 App 组合根构造）
    }

    /// 歌单导入 / 我的歌单唯一视图状态模型（M8-6 IMP）：只注入引擎端口 `PlaylistImportServing` +
    /// 只读剪贴板端口 + 数据变更回调（App 组合根接到 `DiscoverModel.retry(.myPlaylists)`）。
    /// 引擎、适配器、存储都由 App 组合根构造；Features 不造引擎/不读文件（G20/G22/G33）。
    public func makePlaylistImportModel(serving: any PlaylistImportServing,
                                        clipboard: any ClipboardReading,
                                        onChanged: @escaping () -> Void = {})
        -> PlaylistImportModel {
        PlaylistImportModel(serving: serving, clipboard: clipboard, onChanged: onChanged)
    }
}
