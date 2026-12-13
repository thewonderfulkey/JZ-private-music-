import Foundation
import JZCore
import JZDomain
import JZUI
import JZFeatures
import JZNetwork
import JZPlatform
import JZAudio

enum DemoMode {
    static var isOn: Bool {
        ProcessInfo.processInfo.environment["JZ_DEMO"] == "1"
    }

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

@MainActor
final class AppContainer {
    let files: FileStore
    let diagnostics: DiagnosticsPort
    let network: HTTPTransport
    let audio: AudioPlayerPort
    let settings: SettingsStore
    let library: LibraryStore
    let searchEngine: SearchEngine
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
    let isDemo: Bool

    init(demo: Bool = DemoMode.isOn) {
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
        self.searchEngine = engine

        // ── M3 取流 + 播放（demo 模式换掉取流与音频，链路仍是同一套）──
        let audio: AudioPlayerPort = demo ? AudioPortDemo() : AudioPortLive(diagnostics: diagnostics)
        let nowPlaying = NowPlayingCenter(diagnostics: diagnostics)
        let session = AudioSessionLive(diagnostics: diagnostics)
        let snapshots = PlaybackSnapshotStore(files: files, diagnostics: diagnostics)
        let playbackSettings = PlaybackSettingsAdapter(settings: settings,
                                                       diagnostics: diagnostics)
        let mediaCache = MediaCacheLive(settings: settings, diagnostics: diagnostics)
        let localAudio = LocalAudioLocator(files: files, diagnostics: diagnostics)
        let networkStatus = NetworkStatusLive()
        self.audio = audio

        let streams: any QualityStreamServing
        let playbackStreams: any StreamServing
        if demo {
            let stream = DemoStream()
            streams = stream
            playbackStreams = stream
        } else {
            let engineStream = StreamEngine(adapters: StreamAdapterRegistry(transport: network).all,
                                            transport: network,
                                            cache: mediaCache,
                                            network: networkStatus,
                                            local: localAudio,
                                            rescue: SearchRescue(search: engine),
                                            diagnostics: diagnostics)
            streams = engineStream
            playbackStreams = engineStream
        }
        self.streamEngine = streams

        // ── M4 歌词 + 下载 ──
        let lyricsCache = LyricsCacheStore(files: files, settings: settings,
                                           diagnostics: diagnostics)
        let lyricsEngine = demo
            ? LyricsEngine(adapters: [], cache: lyricsCache, diagnostics: diagnostics)
            : LyricsEngine(adapters: LyricsAdapterRegistry(transport: network).all,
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
            downloadEngine = DownloadEngine(streams: streams, transport: network,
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
        self.searchModel = factory.makeSearchModel(search: engine, library: library)
        self.playerModel = factory.makePlayerModel(engine: playback, starter: starter,
                                                   lyrics: demo ? DemoLyrics() : lyricsEngine,
                                                   offsets: offsets,
                                                   download: downloadEngine)
    }

    /// demo 模式给 UI 用例一条确定的队列（不经网络、不碰真实数据）。
    func seedDemoQueueIfNeeded() async {
        guard isDemo, let queue = QueueFactory.all(DemoMode.tracks, origin: .discover) else {
            return
        }
        await playback.send(.startQueue(queue, index: 0, intent: .userTap))
    }
}
