import Foundation
import JZCore
import JZDomain
import JZUI
import JZFeatures
import JZNetwork
import JZPlatform
import JZAudio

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
    let streamEngine: StreamEngine
    let playback: PlaybackEngine
    let queueStarter: QueueStarter
    let playerModel: PlayerModel

    init() {
        let files: FileStore = FileStoreLive(baseURL: URL.documentsDirectory)
        let diagnostics: DiagnosticsPort = DiagnosticsLive()
        let network: HTTPTransport = URLSessionHTTPClient()
        self.files = files
        self.diagnostics = diagnostics
        self.network = network

        let settings = SettingsStore(files: files, diagnostics: diagnostics)
        let library = LibraryStore(files: files, diagnostics: diagnostics)
        self.settings = settings
        self.library = library

        let engine = SearchEngine(adapters: SearchAdapterRegistry(transport: network).all,
                                  history: library)
        self.searchEngine = engine

        // ── M3 取流 + 播放 ──
        let audio = AudioPortLive(diagnostics: diagnostics)
        let nowPlaying = NowPlayingCenter(diagnostics: diagnostics)
        let session = AudioSessionLive(diagnostics: diagnostics)
        let snapshots = PlaybackSnapshotStore(files: files, diagnostics: diagnostics)
        let playbackSettings = PlaybackSettingsAdapter(settings: settings,
                                                       diagnostics: diagnostics)
        let mediaCache = MediaCacheLive(settings: settings, diagnostics: diagnostics)
        let localAudio = LocalAudioLocator(files: files, diagnostics: diagnostics)
        let networkStatus = NetworkStatusLive()
        self.audio = audio

        let streams = StreamEngine(adapters: StreamAdapterRegistry(transport: network).all,
                                   transport: network,
                                   cache: mediaCache,
                                   network: networkStatus,
                                   local: localAudio,
                                   rescue: SearchRescue(search: engine),
                                   diagnostics: diagnostics)
        self.streamEngine = streams

        let playback = PlaybackEngine(audio: audio, streams: streams,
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
        self.playerModel = factory.makePlayerModel(engine: playback, starter: starter)
    }
}
