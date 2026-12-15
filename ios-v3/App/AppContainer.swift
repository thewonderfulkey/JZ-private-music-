import Foundation
import JZCore
import JZDomain
import JZUI
import JZFeatures
import JZNetwork
import JZPlatform
import JZAudio

enum DemoMode {
    static let tracks: [DisplayedTrack] = [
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
}

#if DEBUG
/// UI 用例专用：离线搜索，只从演示队列里过滤（不发任何网络请求）。
private struct DemoSearch: SearchServing {
    private let tracks: [DisplayedTrack]

    init(tracks: [DisplayedTrack] = DemoMode.tracks) {
        self.tracks = tracks
    }

    func search(_ request: SearchRequest) async -> SearchOutcome {
        let keyword = request.trimmedText
        let matched = tracks.filter {
            SearchScopeFilter.matches(title: $0.title, artists: $0.artists, album: $0.album,
                                      scope: request.scope, keyword: keyword)
        }
        return SearchOutcome(request: request, songs: matched, platformStatus: [],
                             mergedCount: matched.count, dedupedCount: 0, hasMore: false)
    }

    func suggest(_ prefix: String) async -> [Suggestion] {
        let trimmed = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return tracks
            .filter { $0.title.localizedCaseInsensitiveContains(trimmed) }
            .map { Suggestion(text: $0.title, platform: $0.platform) }
    }
}
#endif

@MainActor
final class AppContainer {
    let files: FileStore
    let diagnostics: DiagnosticsPort
    let network: HTTPTransport
    let audio: AudioPlayerPort
    let settings: SettingsStore
    let library: LibraryStore
    let searchEngine: any SearchServing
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
    /// M5-S3：下载文件端口（下载与导入共用一份）+ 本地导入/写回唯一入口
    let downloadFiles: DownloadFileWriter
    let localLibraryService: any LocalLibraryServing
    let localLibrary: LocalLibraryModel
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
    let discoverRepository: DiscoverRepository
    let discoverEngine: DiscoverFeedEngine
    let discoverModel: DiscoverModel
    let isDemo: Bool
    private var libraryTasksStarted = false

    /// 演示模式只在 DEBUG（UI 用例）里可用；Release 恒 false。
    private static var demoEnabled: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.environment["JZ_DEMO"] == "1"
        #else
        return false
        #endif
    }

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

        // ── M3 取流 + 播放（demo 只换音频与取流，链路仍是同一套）──
        let audio = Self.makeAudio(demo: demo, diagnostics: diagnostics)
        let nowPlaying = NowPlayingCenter(diagnostics: diagnostics)
        let session = AudioSessionLive(diagnostics: diagnostics)
        let snapshots = PlaybackSnapshotStore(files: files, diagnostics: diagnostics)
        let playbackSettings = PlaybackSettingsAdapter(settings: settings,
                                                       diagnostics: diagnostics)
        let mediaCache = MediaCacheLive(settings: settings, diagnostics: diagnostics)
        self.mediaCache = mediaCache
        let localAudio = LocalAudioLocator(files: files, diagnostics: diagnostics)
        let networkStatus = NetworkStatusLive()
        self.audio = audio

        let (qualityStreams, playbackStreams) = Self.makeStreams(
            demo: demo, network: network, cache: mediaCache, networkStatus: networkStatus,
            local: localAudio, rescue: SearchRescue(search: search), diagnostics: diagnostics
        )
        self.streamEngine = qualityStreams

        // ── M4 歌词 + 下载 ──
        let lyricsCache = LyricsCacheStore(files: files, settings: settings,
                                           diagnostics: diagnostics)
        let lyricsEngine = LyricsEngine(adapters: LyricsAdapterRegistry(transport: network).all,
                                        cache: lyricsCache, diagnostics: diagnostics)
        let offsets = LyricsOffsetStore(settings: settings)
        self.lyricsCache = lyricsCache
        self.lyricsEngine = lyricsEngine
        self.lyricsOffsets = offsets

        let downloadFiles = DownloadFileWriter(settings: settings, diagnostics: diagnostics)
        self.downloadFiles = downloadFiles
        let (downloadService, downloadRecords) = Self.makeDownloadService(
            demo: demo, settings: settings, files: files, downloadFiles: downloadFiles,
            streams: qualityStreams, diagnostics: diagnostics
        )
        self.downloadService = downloadService

        let playback = PlaybackEngine(audio: audio, streams: playbackStreams,
                                      nowPlaying: nowPlaying, session: session,
                                      snapshots: snapshots, settings: playbackSettings,
                                      diagnostics: diagnostics)
        self.playback = playback
        let starter = QueueStarter(engine: playback)
        self.queueStarter = starter

        // ── M6-S1 发现页：图片管线 + 缓存 + 仓库 + 引擎（首帧 prime 在 FeatureFactory 之前算出）──
        let imageLoader = RemoteImageLoaderLive(transport: network, diagnostics: diagnostics)
        self.imageLoader = imageLoader
        // UI 用例（JZ_DEMO）：发现页缓存用内存实现（每次启动空缓存，避免同一模拟器跨用例残留今日缓存）；
        // 真实磁盘缓存由 DiscoverCacheTests + 真机证据验证；Release 恒走磁盘 DiscoverCacheLive。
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
        let loaderIDs = Self.discoverLoaderIDs
        let discoverPrimed: DiscoverPrimedCache
        let discoverLoaders: [DiscoverSectionLoader]
        #if DEBUG
        let cachedDemoScenario = demo
            && ProcessInfo.processInfo.environment["JZ_DISCOVER_CACHED"] == "1"
        #else
        let cachedDemoScenario = false
        #endif
        if cachedDemoScenario {
            #if DEBUG
            discoverPrimed = DemoDiscoverFixtures.primedContent(day: LocalDay.today())
            discoverLoaders = loaderIDs.map { id in
                DiscoverSectionLoader(id: id) { _ in await Self.holdDiscoverLoad() }
            }
            #else
            discoverPrimed = [:]
            discoverLoaders = []
            #endif
        } else {
            let codec = DiscoverCacheCodec(backing: discoverBacking, diagnostics: diagnostics)
            discoverPrimed = codec.primeSections()
            discoverLoaders = Self.makeDiscoverLoaders(loaderIDs: loaderIDs,
                                                       repository: discoverRepository,
                                                       recent: library)
        }
        let discoverEngine = DiscoverFeedEngine(loaders: discoverLoaders, primed: discoverPrimed)
        self.discoverEngine = discoverEngine
        let initialDiscover = DiscoverFeedEngine.initialSnapshot(loaderIDs: loaderIDs,
                                                                 primed: discoverPrimed)
            .visibleSections

        let factory = FeatureFactory()
        self.features = factory
        self.rootViewModel = factory.makeRootViewModel()
        self.searchModel = factory.makeSearchModel(search: search, library: library)
        self.playerModel = factory.makePlayerModel(
            engine: playback, starter: starter,
            lyrics: Self.makeLyricsServing(demo: demo, fallback: lyricsEngine),
            offsets: offsets,
            settings: settings
        )
        self.downloads = factory.makeDownloadModel(serving: downloadService)

        // ── M5 收藏域 ──
        self.favorites = factory.makeFavoriteModel(store: library)
        // recentRecorder 在 discoverModel 之后创建（M6：最近播放写入后触发发现页最近模块重读）

        // ── M5-S3 本地导入/写回/补全/存储自检 ──
        let localLibraryService = LocalLibrary(
            source: LocalImportSourceLive(),
            tags: TagReadingLive(),
            writer: TagWritingLive(diagnostics: diagnostics),
            store: files,
            files: downloadFiles,
            records: downloadRecords,
            queue: MetadataCompletionQueue(files: files, diagnostics: diagnostics),
            duplicates: LocalDedupe(),
            matching: MetadataMatchingLive(search: search, diagnostics: diagnostics),
            storage: LocalStorageAuditLive(),
            diagnostics: diagnostics
        )
        self.localLibraryService = localLibraryService
        self.localLibrary = factory.makeLocalLibraryModel(serving: localLibraryService)

        // ── M5-S4 设置页（唯一 SettingsStore + 各域管理端口）──
        let settingsModel = factory.makeSettingsModel(
            settings: settings,
            lyricsCache: lyricsCache,
            mediaCache: mediaCache,
            library: library,
            exporter: FavoritesExporter(files: files),
            appVersion: BundleVersionLive(),
            backup: BackupExclusionLive(diagnostics: diagnostics)
        )
        self.settingsModel = settingsModel
        self.diagnosticsModel = factory.makePlaybackDiagnosticsModel(
            reader: diagnosticsLive,
            launchState: launchState,
            clipboard: PasteboardClipboardLive()
        )
        self.discoverModel = factory.makeDiscoverModel(engine: discoverEngine,
                                                       initial: initialDiscover)

        // M6-S1：真的开始播一首 → 最近播放落盘后，通知发现页最近模块重读（FR-HOME-013）。
        // 不轮询、不在视图里定时器：回调在 recordPlay 完成之后触发，避免「播了但模块没出现」的竞态。
        let discoverModel = self.discoverModel
        self.recentRecorder = RecentPlayRecorder(playback: playback, store: library,
                                                 onRecorded: {
            Task { @MainActor in
                await discoverModel.retry(.recentPlays)
            }
        })
    }

    // MARK: - M6-S1 发现页装配

    private static let discoverLoaderIDs: [DiscoverSectionID] = [
        .artists, .recentPlays, .newReleases, .kuwoHot, .playlistSquare,
    ]

    private static func makeDiscoverSource(demo: Bool,
                                           network: any HTTPTransport) -> any DiscoverRemoteSourcing {
        #if DEBUG
        if demo { return DemoDiscoverSource() }
        #endif
        return DiscoverAdapterRegistry(transport: network).source
    }

    private static func makeDiscoverLoaders(loaderIDs: [DiscoverSectionID],
                                            repository: DiscoverRepository,
                                            recent: any RecentPlayRecording) -> [DiscoverSectionLoader] {
        loaderIDs.map { id in
            if id == .recentPlays {
                return DiscoverSectionLoader(id: id) { _ in
                    let tracks = await recent.recentPlays()
                    return .success(.recentPlays(tracks))
                }
            }
            return DiscoverSectionLoader(id: id) { force in
                await repository.loadSection(id, force: force)
            }
        }
    }

    /// cached 首帧场景（仅 DEBUG + JZ_DISCOVER_CACHED=1）：挂起 loader，只靠 prime 内容渲染。
    private static func holdDiscoverLoad() async -> Result<DiscoverSectionContent, AppFailure> {
        do {
            try await Task.sleep(for: .seconds(3600)) // gate-g01-ok 仅 DEBUG cached UI 用例挂起 loader：页面由 prime 缓存渲染，不参与产品时序
        } catch {
            return .failure(.cancelled)
        }
        return .failure(.timeout)
    }

    /// 设置加载完成后把歌词字号同步进播放模型（唯一来源是 SettingsStore）。
    func syncPlayerSettings() async {
        playerModel.syncSettings()
    }

    /// 收藏投影订阅 + 最近播放记录，只启动一次。
    func startLibraryTasks() async {
        guard !libraryTasksStarted else { return }
        libraryTasksStarted = true
        await favorites.start()
        Task { await recentRecorder.start() }
    }

    /// 下载引擎启动：读回记录、把在途任务标中断、接后台会话、对账文件是否存在。
    func startDownloadTasks() async {
        await downloadService.start()
        await localLibraryService.start()
    }

    /// demo 模式给 UI 用例一条确定的队列（不经网络、不碰真实数据）。
    func seedDemoQueueIfNeeded() async {
        guard isDemo, let queue = QueueFactory.all(DemoMode.tracks, origin: .discover) else {
            return
        }
        await playback.send(.startQueue(queue, index: 0, intent: .userTap))
    }

    private static func makeSearch(demo: Bool, fallback: any SearchServing) -> any SearchServing {
        #if DEBUG
        if demo { return DemoSearch() }
        #endif
        return fallback
    }

    private static func makeDownloadService(demo: Bool, settings: SettingsStore,
                                            files: any FileStore,
                                            downloadFiles: DownloadFileWriter,
                                            streams: any QualityStreamServing,
                                            diagnostics: any DiagnosticsPort)
        -> (any DownloadServing, any LocalRecordWriting) {
        #if DEBUG
        if demo {
            let demoService = DemoDownloadServing()
            return (demoService, demoService)
        }
        #endif
        let records = DownloadRecordStore(files: files, diagnostics: diagnostics)
        let engine = DownloadEngine(
            streams: streams,
            transport: BackgroundDownloadTransfer.shared,
            files: downloadFiles,
            records: records,
            network: DownloadNetworkLive(),
            settings: DownloadSettingsAdapter(settings: settings, diagnostics: diagnostics),
            notifier: DownloadNotifierLive(diagnostics: diagnostics),
            diagnostics: diagnostics
        )
        return (engine, engine)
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
}
