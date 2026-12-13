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
    let download: DownloadEngine?
    /// M5：收藏域（唯一写入口是 library）+ 最近播放记录
    let favorites: FavoriteModel
    let recentRecorder: RecentPlayRecorder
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
        let diagnostics: DiagnosticsPort = DiagnosticsLive()
        let network: HTTPTransport = URLSessionHTTPClient()
        self.files = files
        self.diagnostics = diagnostics
        self.network = network
        self.isDemo = demo

        let settings = SettingsStore(files: files, diagnostics: diagnostics)
        let library = LibraryStore(files: files, diagnostics: diagnostics)
        self.settings = settings
        self.library = library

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

        let downloadEngine: DownloadEngine?
        if demo {
            downloadEngine = nil
        } else {
            let writer = DownloadFileWriter(
                directory: URL.documentsDirectory
                    .appendingPathComponent(DownloadPolicies.directoryName),
                diagnostics: diagnostics
            )
            downloadEngine = DownloadEngine(streams: qualityStreams, transport: network,
                                            files: writer, recordsFiles: files,
                                            diagnostics: diagnostics)
        }
        self.download = downloadEngine

        let playback = PlaybackEngine(audio: audio, streams: playbackStreams,
                                      nowPlaying: nowPlaying, session: session,
                                      snapshots: snapshots, settings: playbackSettings,
                                      diagnostics: diagnostics)
        self.playback = playback
        let starter = QueueStarter(engine: playback)
        self.queueStarter = starter

        let factory = FeatureFactory()
        self.features = factory
        self.rootViewModel = factory.makeRootViewModel()
        self.searchModel = factory.makeSearchModel(search: search, library: library)
        self.playerModel = factory.makePlayerModel(
            engine: playback, starter: starter,
            lyrics: Self.makeLyricsServing(demo: demo, fallback: lyricsEngine),
            offsets: offsets, download: downloadEngine
        )

        // ── M5 收藏域 ──
        self.favorites = factory.makeFavoriteModel(store: library)
        self.recentRecorder = RecentPlayRecorder(playback: playback, store: library)
    }

    /// 收藏投影订阅 + 最近播放记录，只启动一次。
    func startLibraryTasks() async {
        guard !libraryTasksStarted else { return }
        libraryTasksStarted = true
        await favorites.start()
        Task { await recentRecorder.start() }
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
