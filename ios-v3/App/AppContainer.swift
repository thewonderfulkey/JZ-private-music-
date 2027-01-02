import Foundation
import JZCore
import JZDomain
import JZUI
import JZFeatures
import JZNetwork
import JZPlatform
import JZAudio

enum DemoMode {
    /// M8-10 T4：`JZ_DEMO_MULTI_ARTIST=1`（仅 DEBUG UI 测试缝）把首曲改成双歌手，验证多歌手 chooser +
    /// 未收录歌手搜索兜底；默认队列与既有用例不变。
    static let tracks: [DisplayedTrack] = {
        var tracks = [
            DisplayedTrack(id: TrackID(platform: MusicPlatform.qq.rawValue, raw: "demo-1"),
                           title: "晴天", artists: ["周杰伦"], album: "叶惠美",
                           duration: 269, coverURL: nil, platform: .qq), // gate-g01-ok 演示数据
            DisplayedTrack(id: TrackID(platform: MusicPlatform.qq.rawValue, raw: "demo-2"),
                           title: "稻香", artists: ["周杰伦"], album: "魔杰座",
                           duration: 223, coverURL: nil, platform: .qq), // gate-g01-ok 演示数据
            DisplayedTrack(id: TrackID(platform: MusicPlatform.qq.rawValue, raw: "demo-3"),
                           title: "七里香", artists: ["周杰伦"], album: "七里香",
                           duration: 299, coverURL: nil, platform: .qq), // gate-g01-ok 演示数据
        ]
        #if DEBUG
        if ProcessInfo.processInfo.environment["JZ_DEMO_MULTI_ARTIST"] == "1", !tracks.isEmpty {
            tracks[0] = DisplayedTrack(id: tracks[0].id,
                                       title: tracks[0].title,
                                       artists: ["周杰伦", "方文山"],
                                       album: tracks[0].album,
                                       duration: tracks[0].duration,
                                       coverURL: tracks[0].coverURL,
                                       platform: tracks[0].platform)
        }
        #endif
        return tracks
    }()
}

@MainActor
final class AppContainer {
    let files: FileStore
    let diagnostics: DiagnosticsPort
    let network: HTTPTransport
    let audio: AudioPlayerPort
    let settings: SettingsStore
    let library: LibraryStore
    let searchEngine: any SearchServing
    /// T120：播放页多歌手弹层未收录/无头像歌手的头像兜底（走唯一搜索入口的唯一装配）。
    let artistCover: any ArtistCoverServing
    let features: FeatureFactory
    let rootViewModel: RootViewModel
    let searchModel: SearchModel
    /// M3：取流 + 播放
    let streamEngine: any QualityStreamServing
    let playback: PlaybackEngine
    let queueStarter: QueueStarter
    let playerModel: PlayerModel
    /// M4：歌词 + 下载
    let lyricsEngine: LyricsEngine
    let lyricsOffsets: LyricsOffsetStore
    let lyricsCache: LyricsCacheStore
    /// M5-S2：下载唯一入口（引擎）与 Feature 侧唯一模型
    let downloadService: any DownloadServing
    let downloads: DownloadModel
    let genre: GenreServices
    /// 下载完成通知唯一真值源（设置页开关 + 系统权限；Settings 与 DownloadNotifierLive 共用同一份）
    let downloadNotifications: DownloadNotificationCenter
    /// M5-S3：下载文件端口（下载与导入共用一份）+ 本地导入/写回唯一入口
    let downloadFiles: DownloadFileWriter
    let downloadMetadataAutoFill: DownloadMetadataAutoFill
    let localLibraryService: any LocalLibraryServing
    let localLibrary: LocalLibraryModel
    /// T106：分享唯一视图模型（卡片 + 歌曲；装配见本文件；makeShareModel 由 FeatureFactory 提供）。
    let shareModel: ShareModel
    /// M5：收藏域（唯一写入口是 library）+ 最近播放记录
    let favorites: FavoriteModel
    let recentRecorder: RecentPlayRecorder
    /// M5-S4：设置页唯一模型 + 播放诊断模型 + 启动阶段持久化
    let mediaCache: MediaCacheLive
    let launchState: LaunchStateStore
    let settingsModel: SettingsModel
    let diagnosticsModel: PlaybackDiagnosticsModel
    /// M6-S1：发现页（缓存/仓库/引擎/主屏模型）+ 图片管线
    let imageLoader: RemoteImageLoaderLive
    /// M8-6 T7：封面兜底唯一解析器（TrackArtwork 环境注入 + Now Playing 封面来源；装配见 AppContainer+Cover）。
    let coverResolver: CoverResolverLive
    let discoverRepository: DiscoverRepository
    let discoverEngine: DiscoverFeedEngine
    let discoverModel: DiscoverModel
    let playlistImportModel: PlaylistImportModel // M8-6 IMP：歌单导入/我的歌单唯一视图模型（装配见 AppContainer+PlaylistImport）
    /// M7-S1：识曲（引擎 + 唯一视图模型）
    let recognizeEngine: any RecognizeControlling
    let recognizeModel: RecognizeModel
    let heartbeat: HeartbeatServices // M7-S2 心动引擎 + 事件记录器（装配见 AppContainer+Heartbeat.swift）
    /// M7-S3：三 owner 音频会话仲裁 + Now Playing 路由（唯一实现；装配见 AppContainer+Sleep.swift）
    let audioOwners: AudioSessionArbiter
    /// M7-S3：助眠引擎 + 唯一视图模型（装配见 AppContainer+Sleep.swift）
    let sleep: SleepServices
    /// M8-S1：一键导出诊断（唯一入口；About 页 CTA 调它）+ 车载自动播放协调器（只响应连接事件）。
    let diagnosticsExporter: any DiagnosticsExporting
    let carAudio: CarAudioCoordinator
    /// M8-S1：启动就绪闸（Intent/深链在 `playback.start()` 与 demo 种子之后才执行；见 JZCore `LaunchGate`）。
    let launchGate = LaunchGate()
    /// UI 对齐片：调参存储（测试包 `JZ_UI_TUNING` 下读写 `Documents/ui-tuning.json`；正式包恒默认值、不落盘）。
    let tuning: UITuningStore
    /// 启动闸状态（K17 + 开屏）：启动任务与开屏都结束后才放行冷启动 Intent/深链（旧版 waitForSplash 同款）。
    private var launchGateState: (tasks: Bool, splash: Bool, opened: Bool) = (false, false, false)
    let isDemo: Bool
    private var libraryTasksStarted = false

    init(demo requestedDemo: Bool? = nil) {
        let demo = requestedDemo ?? Self.demoEnabled
        let files: FileStore = FileStoreLive(baseURL: URL.documentsDirectory)
        let diagnosticsLive = DiagnosticsLive()
        let diagnostics: DiagnosticsPort = diagnosticsLive
        let network: HTTPTransport = URLSessionHTTPClient()
        self.files = files
        self.diagnostics = diagnostics
        self.network = network
        self.isDemo = demo

        let settings = SettingsStore(files: files, diagnostics: diagnostics)
        let library = LibraryStore(files: files, diagnostics: diagnostics)
        let launchState = LaunchStateStore(files: files, diagnostics: diagnostics)
        self.settings = settings
        self.library = library
        self.launchState = launchState

        let engine = SearchEngine(adapters: SearchAdapterRegistry(transport: network).all,
                                  history: library)
        let search = Self.makeSearch(demo: demo, fallback: engine)
        self.searchEngine = search
        self.artistCover = ArtistCoverLookup(search: search)

        // ── M3 取流 + 播放（demo 只换音频与取流，链路仍是同一套）──
        let audio = Self.makeAudio(demo: demo, diagnostics: diagnostics)
        let nowPlaying = NowPlayingCenter(diagnostics: diagnostics)
        let session = AudioSessionLive(diagnostics: diagnostics)
        // M7-S3：会话/锁屏只经一个 owner 仲裁；PlaybackEngine 用 music scoped NowPlaying + arbiter 作 session 端口。
        let arbiter = AudioSessionArbiter(session: session, capture: session,
                                          nowPlaying: nowPlaying, diagnostics: diagnostics)
        self.audioOwners = arbiter
        let snapshots = PlaybackSnapshotStore(files: files, diagnostics: diagnostics)
        let playbackSettings = PlaybackSettingsAdapter(settings: settings,
                                                       diagnostics: diagnostics)
        let mediaCache = MediaCacheLive(settings: settings, diagnostics: diagnostics)
        self.mediaCache = mediaCache
        let localAudio = LocalAudioLocator(files: files, diagnostics: diagnostics)
        let networkStatus = NetworkStatusLive()
        self.audio = audio

        // ── M6-S2 取流种子解析（B 站榜行 → 四平台 seed；普通记录透传；demo 用确定性假 seed）──
        // 注入 local/cache 早退：已下载/已缓存的 B 站行断网也能播（不因 seed 解析失败卡在离线）。
        let seedProvider: any TrackSeedProviding
        #if DEBUG
        if demo {
            seedProvider = DemoBiliSeedProvider()
        } else {
            seedProvider = BilibiliSeedResolver(search: search, diagnostics: diagnostics,
                                               local: localAudio, cache: mediaCache)
        }
        #else
        seedProvider = BilibiliSeedResolver(search: search, diagnostics: diagnostics,
                                           local: localAudio, cache: mediaCache)
        #endif

        let (qualityStreams, playbackStreams) = Self.makeStreams(
            demo: demo, network: network, cache: mediaCache, networkStatus: networkStatus,
            local: localAudio, rescue: SearchRescue(search: search), diagnostics: diagnostics
        )
        self.streamEngine = qualityStreams

        // ── M4 歌词 + 下载 ──
        let downloadFiles = DownloadFileWriter(settings: settings, diagnostics: diagnostics)
        self.downloadFiles = downloadFiles
        let downloadNotifications = Self.makeDownloadNotifications(
            demo: demo, settings: settings, diagnostics: diagnostics)
        self.downloadNotifications = downloadNotifications
        let (downloadService, downloadRecords, losslessUpgradeService, shareService) = Self.makeDownloadService(
            demo: demo, settings: settings, files: files, downloadFiles: downloadFiles,
            notifications: downloadNotifications,
            streams: qualityStreams, diagnostics: diagnostics, seeds: seedProvider
        )
        self.downloadService = downloadService

        let lyricsCache = LyricsCacheStore(files: files, settings: settings, diagnostics: diagnostics)
        let lyricsEngine = LyricsEngine(
            adapters: Self.makeLyricsAdapters(downloads: downloadService, files: files,
                                              network: network, diagnostics: diagnostics),
            cache: lyricsCache, diagnostics: diagnostics)
        let offsets = LyricsOffsetStore(settings: settings)
        self.lyricsCache = lyricsCache
        self.lyricsEngine = lyricsEngine
        self.lyricsOffsets = offsets

        // ── M8-S1 一键导出诊断（FR-MULTI-004/FR-DATA-007）：诊断/版本/设备/设置/启动/收藏/最近/下载未解决 ──
        // 唯一诊断读点在 DiagnosticsExporter 内（同行 diagnostics-read-ok）；App 这里只装配。
        let diagnosticsExporter = DiagnosticsExporter(
            files: files, diagnostics: diagnosticsLive,
            version: BundleVersionLive(), device: DeviceInfoLive(),
            settings: settings, launchState: launchState,
            favorites: { await library.favorites() },
            recentPlays: { await library.recentPlays() },
            downloadItems: { await downloadService.items() },
            events: diagnosticsLive)
        self.diagnosticsExporter = diagnosticsExporter

        let playback = PlaybackEngine(audio: audio, streams: playbackStreams,
                                      nowPlaying: arbiter.nowPlayingPort(for: .music), session: arbiter,
                                      snapshots: snapshots, settings: playbackSettings,
                                      diagnostics: diagnostics, seeds: seedProvider, network: networkStatus)
        self.playback = playback
        let starter = QueueStarter(engine: playback)
        self.queueStarter = starter

        // ── M6-S1 发现页：图片管线 + 缓存 + 仓库 + 引擎（首帧 prime 在 FeatureFactory 之前算出）──
        let imageLoader = RemoteImageLoaderLive(transport: network, diagnostics: diagnostics)
        self.imageLoader = imageLoader
        let coverResolver = Self.makeCoverResolver(network: network, diagnostics: diagnostics, networkStatus: networkStatus, nowPlaying: nowPlaying, playback: playback, imageLoader: imageLoader, downloads: downloadService, downloadFiles: downloadFiles) // M8-6 T7：封面兜底 + 旁车定位 + Now Playing 封面来源
        self.coverResolver = coverResolver
        // UI 用例（JZ_DEMO）发现页缓存用内存实现（避免跨用例残留今日缓存）；真实路径/Release 恒走磁盘 DiscoverCacheLive。
        let discoverBacking: any DiscoverCacheBacking
        #if DEBUG
        discoverBacking = demo ? DemoDiscoverMemoryCache() : DiscoverCacheLive()
        #else
        discoverBacking = DiscoverCacheLive()
        #endif
        let discoverSource = Self.makeDiscoverSource(demo: demo, network: network)
        let discoverRepository = DiscoverRepository(source: discoverSource,
                                                    backing: discoverBacking,
                                                    diagnostics: diagnostics)
        self.discoverRepository = discoverRepository
        // M8-S1 车载自动播放：路由事件只来自 CarAudioRouteMonitorLive；热门复用 loadChartSongs；起播只走 QueueStarter/PlaybackEngine。
        let carAudio = CarAudioCoordinator(
            playback: playback, starter: starter, snapshots: snapshots,
            charts: discoverRepository, settings: settings,
            routes: CarAudioRouteMonitorLive(diagnostics: diagnostics),
            diagnostics: diagnostics)
        self.carAudio = carAudio
        let loaderIDs = Self.discoverLoaderIDs
        let playlistImportService = Self.makePlaylistImportService(demo: demo, files: files, network: network, diagnostics: diagnostics) // M8-6 歌单导入唯一引擎（demo 可注入同接口假服务）
        let subRowLoaders = Self.makeDiscoverSubRowLoaders(repository: discoverRepository)
        let discoverPrimed: DiscoverPrimedCache
        let discoverLoaders: [DiscoverSectionLoader]
        let primedSubRows: DiscoverPrimedSubRows
        let effectiveSubRowLoaders: [DiscoverSubRowLoader]
        #if DEBUG
        let cachedDemoScenario = demo
            && ProcessInfo.processInfo.environment["JZ_DISCOVER_CACHED"] == "1"
        let staleDemoScenario = demo
            && ProcessInfo.processInfo.environment["JZ_DISCOVER_STALE"] == "1"
        #else
        let cachedDemoScenario = false
        let staleDemoScenario = false
        #endif
        if staleDemoScenario {
            #if DEBUG
            // 旧日缓存 + 全部 loader 失败：首帧先显示旧内容，自动取数失败后 → 旧内容 + stale 提示（不切骨架/不清空）。
            let yesterday = LocalDay.today(now: Date().addingTimeInterval(-86_400))
            discoverPrimed = DemoDiscoverFixtures.primedContent(day: yesterday)
            discoverLoaders = loaderIDs.map { id in
                DiscoverSectionLoader(id: id) { _ in .failure(.offline) }
            }
            primedSubRows = DemoDiscoverFixtures.primedSubRows(day: yesterday)
            effectiveSubRowLoaders = subRowLoaders.map { loader in
                DiscoverSubRowLoader(id: loader.id) { _ in .failure(.offline) }
            }
            #else
            discoverPrimed = [:]
            discoverLoaders = []
            primedSubRows = [:]
            effectiveSubRowLoaders = []
            #endif
        } else if cachedDemoScenario {
            #if DEBUG
            discoverPrimed = DemoDiscoverFixtures.primedContent(day: LocalDay.today())
            discoverLoaders = loaderIDs.map { id in
                DiscoverSectionLoader(id: id) { _ in await Self.holdDiscoverLoad() }
            }
            primedSubRows = DemoDiscoverFixtures.primedSubRows(day: LocalDay.today())
            effectiveSubRowLoaders = subRowLoaders.map { loader in
                DiscoverSubRowLoader(id: loader.id) { _ in await Self.holdDiscoverSubRowLoad() }
            }
            #else
            discoverPrimed = [:]
            discoverLoaders = []
            primedSubRows = [:]
            effectiveSubRowLoaders = []
            #endif
        } else {
            let codec = DiscoverCacheCodec(backing: discoverBacking, diagnostics: diagnostics)
            discoverPrimed = codec.primeSections()
            primedSubRows = codec.primeSubRows()
            effectiveSubRowLoaders = subRowLoaders
            discoverLoaders = Self.makeDiscoverLoaders(loaderIDs: loaderIDs,
                                                       repository: discoverRepository,
                                                       recent: library,
                                                       playlists: playlistImportService)
        }
        let discoverEngine = DiscoverFeedEngine(loaders: discoverLoaders, primed: discoverPrimed,
                                                subRowLoaders: effectiveSubRowLoaders,
                                                primedSubRows: primedSubRows)
        self.discoverEngine = discoverEngine
        let initialFeed = DiscoverFeedEngine.initialSnapshot(loaderIDs: loaderIDs,
                                                             primed: discoverPrimed,
                                                             subRowIDs: effectiveSubRowLoaders.map(\.id),
                                                             primedSubRows: primedSubRows)
        let initialDiscover = initialFeed.visibleSections
        let initialDiscoverSubRows = initialFeed.visibleSubRows

        let heartbeat = Self.makeHeartbeatServices(
            demo: demo, files: files, library: library, downloads: downloadService,
            search: search, hot: discoverRepository, streams: playbackStreams,
            settings: settings, playback: playback, diagnostics: diagnostics)
        self.heartbeat = heartbeat

        let factory = FeatureFactory()
        self.features = factory
        self.rootViewModel = factory.makeRootViewModel()
        self.searchModel = factory.makeSearchModel(search: search, library: library)
        self.playerModel = factory.makePlayerModel(
            engine: playback, starter: starter,
            lyrics: Self.makeLyricsServing(demo: demo, fallback: lyricsEngine),
            offsets: offsets,
            settings: settings, heartbeat: heartbeat.engine
        )
        let autoLoadsNextPage: Bool
        #if DEBUG
        autoLoadsNextPage = !(demo && ProcessInfo.processInfo.environment["JZ_DEMO_DOWNLOAD_PAGING_NO_AUTO"] == "1")
        #else
        autoLoadsNextPage = true
        #endif
        self.downloads = factory.makeDownloadModel(serving: downloadService,
                                                  losslessUpgrade: losslessUpgradeService,
                                                  autoLoadsNextPage: autoLoadsNextPage)
        self.genre = Self.makeGenreServices(
            files: files, local: localAudio, diagnostics: diagnostics, factory: factory,
            network: network, externalLookups: !demo, playback: playback,
            favorites: library, recentPlays: library, downloads: downloadService)

        // ── M7-S3 助眠（装配在 AppContainer+Sleep；demo 只换混音/资产/源，引擎/规则/仲裁不换）──
        self.sleep = Self.makeSleepServices(
            demo: demo, files: files, network: network, networkStatus: networkStatus,
            arbiter: arbiter, diagnostics: diagnostics, factory: factory,
            streams: playbackStreams, playlistImport: playlistImportService)

        // ── M5 收藏域（移到识曲之前：T110 识曲结果卡/小卡复用同一个 FavoriteModel）──
        let favoritesModel = factory.makeFavoriteModel(store: library)
        self.favorites = favoritesModel

        // ── M7-S1 识曲（装配在 AppContainerRecognize；demo 只换采集/通道/搜索/节拍）──
        // 采集会话经 arbiter：识曲 acquire(.recognize) 会暂停音乐/让助眠让位并切 .playAndRecord。
        let recognize = Self.makeRecognizeServices(
            demo: demo, settings: settings, library: library, search: search,
            network: network, session: arbiter, playback: playback, starter: starter,
            diagnostics: diagnostics, factory: factory, favorites: favoritesModel)
        self.recognizeEngine = recognize.engine
        self.recognizeModel = recognize.model

        // ── M5-S3 本地导入/写回/补全/存储自检 ──
        let importLog = ImportLogLive(diagnostics: diagnostics) // M8-6 T4：picker/acquire/fail 落盘 `诊断/import.log`
        let localLibraryService = LocalLibrary(
            source: LocalImportSourceLive(importLog: importLog),
            tags: TagReadingLive(),
            writer: TagWritingLive(diagnostics: diagnostics),
            store: files,
            files: downloadFiles,
            records: downloadRecords,
            queue: MetadataCompletionQueue(files: files, diagnostics: diagnostics),
            duplicates: LocalDedupe(),
            matching: MetadataMatchingLive(search: search, diagnostics: diagnostics),
            storage: LocalStorageAuditLive(),
            diagnostics: diagnostics, picker: DocumentPickerLive(importLog: importLog), importLog: importLog,
            lyrics: lyricsEngine, coverResolver: coverResolver, images: imageLoader
        )
        self.localLibraryService = localLibraryService
        // T77/T79：下载完成自动内嵌/回填（只补缺；唯一 LyricsEngine/CoverResolver/TagWriteback）
        self.downloadMetadataAutoFill = DownloadMetadataAutoFill(
            downloads: downloadService, filler: localLibraryService, diagnostics: diagnostics)
        self.localLibrary = factory.makeLocalLibraryModel(serving: localLibraryService)

        // ── T106 分享（真实：DownloadEngine 分享临时下载 + LocalLibrary 内嵌标签 + UIKit presenter；
        //    demo：内存假服务/假元数据/假 presenter，系统分享面板不会真的弹出）──
        self.shareModel = Self.makeShareModel(demo: demo, factory: factory, shareService: shareService,
                                              localLibrary: localLibraryService, covers: coverResolver,
                                              images: imageLoader, diagnostics: diagnostics)

        // ── M5-S4 设置页（唯一 SettingsStore + 各域管理端口）──
        let settingsModel = factory.makeSettingsModel(
            settings: settings,
            lyricsCache: lyricsCache,
            mediaCache: mediaCache,
            library: library,
            exporter: FavoritesExporter(files: files),
            appVersion: BundleVersionLive(),
            backup: BackupExclusionLive(diagnostics: diagnostics),
            heartbeat: heartbeat.engine,
            downloadNotifications: downloadNotifications,
            diagnosticsExporter: diagnosticsExporter
        )
        self.settingsModel = settingsModel
        self.diagnosticsModel = factory.makePlaybackDiagnosticsModel(
            reader: diagnosticsLive,
            launchState: launchState,
            clipboard: PasteboardClipboardLive()
        )
        self.discoverModel = factory.makeDiscoverModel(engine: discoverEngine,
                                                       initial: initialDiscover,
                                                       initialSubRows: initialDiscoverSubRows)

        // M6-S1：真的开始播一首 → 最近播放落盘后，通知发现页最近模块重读（FR-HOME-013）。
        // 不轮询、不在视图里定时器：回调在 recordPlay 完成之后触发，避免「播了但模块没出现」的竞态。
        let discoverModel = self.discoverModel
        self.recentRecorder = RecentPlayRecorder(playback: playback, store: library,
                                                 onRecorded: {
            Task { @MainActor in
                await discoverModel.retry(.recentPlays)
            }
        })

        self.playlistImportModel = Self.makePlaylistImportModel(service: playlistImportService, discoverModel: discoverModel, factory: factory) // 导入/删除/清空后回调 → 发现页 myPlaylists 重读（不轮询）

        // UI 对齐片：调参存储（测试包才读写 ui-tuning.json；正式包恒默认；demo 时序缝见 makeTuning）。
        self.tuning = Self.makeTuning(demo: demo)
    }

    // M6-S1/S2 发现页装配（discoverLoaderIDs / makeDiscoverSource / makeDiscoverLoaders /
    // makeDiscoverSubRowLoaders / holdDiscoverLoad / makeSearch）拆到 `AppContainer+Discover.swift`，
    // 以满足 G06 单类型 ≤400 行；组合根仍唯一在 App 层。

    /// 收藏投影订阅 + 最近播放记录，只启动一次。
    func startLibraryTasks() async {
        guard !libraryTasksStarted else { return }
        libraryTasksStarted = true
        await favorites.start()
        Task { await recentRecorder.start() }
    }
}

// M7-S3：静态装配辅助移到同文件 extension，给 `AppContainer` 主类体（G06 ≤400 行）腾出 Sleep/arbiter 接线位置。
extension AppContainer {

/// 设置加载完成后把歌词字号同步进播放模型（唯一来源是 SettingsStore）。
func syncPlayerSettings() async {
    playerModel.syncSettings()
}

/// M8-S1：订阅车机/蓝牙「新设备接入」事件（幂等；由 App 启动 task 在 playback.start() 后调用一次）。
/// r2：同时建立混音路由观察会话（不占 owner/不播声音），保证重开暂停后连蓝牙/车机仍能收到事件。
func startCarAudio() async {
    await carAudio.start()
    await audioOwners.activateForRouteObservation()
}

/// demo 模式给 UI 用例一条确定的队列（不经网络、不碰真实数据）。
func seedDemoQueueIfNeeded() async {
    await seedDemoFavoritesIfRequested()
    guard isDemo, let queue = QueueFactory.all(DemoMode.tracks, origin: .discover) else {
        return
    }
    await playback.send(.startQueue(queue, index: 0, intent: .userTap))
}

/// 下载引擎启动：读回记录、把在途任务标中断、接后台会话、对账文件是否存在。
func startDownloadTasks() async {
    await downloadService.start()
    // 启动即订阅下载模型：底栏「下载进行中」角标冷启动就准（不必先进下载/设置页）；幂等。
    await downloads.start()
    await localLibraryService.start()
    if !isDemo {
        // 启动只补缺回填 + 订阅新下载完成（不阻塞启动；demo 不碰真实元数据网络）
        await downloadMetadataAutoFill.start()
    }
    // T90：本地库标签后台预取（幂等、非阻塞；逐首串行 + 播放解析让路 + 403/429 立即停）。
    await genre.prefetch.start()
}

/// M8-S1：App 启动任务完成（playback.start + 车机监听 + 库/下载/心动 + demo 种子 + 测试缝投递）。
/// 与 `noteSplashFinished()` 两者都完成后才打开 `launchGate`，此后 Intent/深链才被 `AppIntentRouter` 消费
/// （FR-SYS-004/FR-APP-012 冷启动；旧版 `waitForSplash` 同款：冷启动 `/player` 不会盖在开屏上）。
/// G06：从主类体移到 extension（与 demoEnabled 同因）。
func noteLaunchTasksFinished() async {
    launchGateState.tasks = true
    await openLaunchGateIfReady()
}

/// 开屏结束（自然退场 / 点击跳过 / Reduce Motion 淡出）或本次启动没有开屏（`JZ_SKIP_SPLASH=1`）。
func noteSplashFinished() async {
    launchGateState.splash = true
    await openLaunchGateIfReady()
}

private func openLaunchGateIfReady() async {
    guard launchGateState.tasks, launchGateState.splash, !launchGateState.opened else { return }
    launchGateState.opened = true
    await launchGate.markReady()
}

/// UI 用例专用收藏种子/清理（仅 DEBUG + JZ_DEMO；Release 空实现，不读环境变量）：
/// - `JZ_DEMO_FAVORITES_RESET=1`：先清空收藏；
/// - `JZ_DEMO_FAVORITES_SEED=N`：用发现页演示曲前 N 首填收藏（滚动位置记忆用例，30 行可滚动）。
private func seedDemoFavoritesIfRequested() async {
    #if DEBUG
    guard isDemo else { return }
    let env = ProcessInfo.processInfo.environment
    guard env["JZ_DEMO_FAVORITES_RESET"] == "1" || env["JZ_DEMO_FAVORITES_SEED"] != nil else { return }
    if env["JZ_DEMO_FAVORITES_RESET"] == "1" {
        let existing = await library.favorites()
        for entry in existing {
            await library.removeFavorite(entry.track.id)
        }
    }
    if let raw = env["JZ_DEMO_FAVORITES_SEED"], let count = Int(raw), count > 0 {
        for track in DemoDiscoverFixtures.kuwoHotTracks(limit: count) {
            await library.addFavorite(track)
        }
    }
    #endif
}

/// 演示模式只在 DEBUG（UI 用例）里可用；Release 恒 false（G06：从主类体移到 extension）。
private static var demoEnabled: Bool {
    #if DEBUG
    return ProcessInfo.processInfo.environment["JZ_DEMO"] == "1"
    #else
    return false
    #endif
}

private static func makeAudio(demo: Bool,
                              diagnostics: any DiagnosticsPort) -> AudioPlayerPort {
    #if DEBUG
    if demo { return AudioPortDemo() }
    #endif
    return AudioPortLive(diagnostics: diagnostics)
}

private static func makeStreams(demo: Bool, network: any HTTPTransport,
                                cache: any MediaCachePort,
                                networkStatus: any NetworkStatusPort,
                                local: any LocalAudioLocating,
                                rescue: any CrossPlatformRescuing,
                                diagnostics: any DiagnosticsPort)
    -> (any QualityStreamServing, any StreamServing) {
    #if DEBUG
    if demo {
        let stream = DemoStream()
        return (stream, stream)
    }
    #endif
    let engine = StreamEngine(adapters: StreamAdapterRegistry(transport: network).all,
                              transport: network, cache: cache, network: networkStatus,
                              local: local, rescue: rescue, diagnostics: diagnostics)
    return (engine, engine)
}

private static func makeLyricsServing(demo: Bool,
                                      fallback: any LyricsServing) -> any LyricsServing {
    #if DEBUG
    if demo { return DemoLyrics() }
    #endif
    return fallback
}

private static func makeTuning(demo: Bool) -> UITuningStore {
    // 文件端口只在 App 层；测试包编译才读写 ui-tuning.json，正式包恒默认。
    let persistence = UITuningFilePersistence()
    let tuning = UITuningStore(persistence: persistence,
                               appVersion: persistence.appVersion,
                               build: persistence.build)
    #if DEBUG
    // UI 测试时序缝（同 JZ_RECOGNIZE_TICK_MS，仅 demo）：歌词手动浏览默认 4s 自动回位，
    // 慢 runner 上 XCUITest 一次查询就可能超过 4s（KB-0057）；测试用环境变量延长窗口，
    // 仍走同一个 UITuningStore 值，不改正式包默认行为（正式包无此读取）。
    if demo, let raw = ProcessInfo.processInfo.environment["JZ_LYRIC_AUTO_RETURN_SECONDS"],
       let seconds = Double(raw), seconds > 0 {
        tuning.values.lyrics.autoReturnSeconds = seconds
    }
    #endif
    return tuning
}
}
