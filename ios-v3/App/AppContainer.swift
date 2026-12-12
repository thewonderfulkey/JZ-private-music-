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
    let features: FeatureFactory
    let rootViewModel: RootViewModel

    init() {
        files = FileStoreLive(baseURL: URL.documentsDirectory)
        diagnostics = DiagnosticsLive()
        network = URLSessionHTTPClient()
        audio = AudioPortLive()
        features = FeatureFactory()
        rootViewModel = features.makeRootViewModel()
    }
}
