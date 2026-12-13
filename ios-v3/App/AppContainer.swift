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

    init() {
        let files: FileStore = FileStoreLive(baseURL: URL.documentsDirectory)
        let diagnostics: DiagnosticsPort = DiagnosticsLive()
        let network: HTTPTransport = URLSessionHTTPClient()
        self.files = files
        self.diagnostics = diagnostics
        self.network = network
        self.audio = AudioPortLive()
        self.settings = SettingsStore(files: files, diagnostics: diagnostics)
        let library = LibraryStore(files: files, diagnostics: diagnostics)
        self.library = library
        let engine = SearchEngine(adapters: SearchAdapterRegistry(transport: network).all,
                                  history: library)
        self.searchEngine = engine
        let factory = FeatureFactory()
        self.features = factory
        self.rootViewModel = factory.makeRootViewModel()
        self.searchModel = factory.makeSearchModel(search: engine, library: library)
    }
}
