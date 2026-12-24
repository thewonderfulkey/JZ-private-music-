import Foundation
import JZCore
import JZDomain
import JZNetwork

/// `AppContainer` 的 M8-9 歌词装配（拆文件满足 G06；组合根仍在 App 层）。
extension AppContainer {
    /// 本地旁车词源与网络词源一起进同一个 `LyricsEngine`：本地导入歌词不再另起 UI 管道。
    @MainActor
    static func makeLyricsAdapters(downloads: any DownloadServing,
                                   files: any FileStore,
                                   network: any HTTPTransport,
                                   diagnostics: any DiagnosticsPort) -> [any LyricsAdapting] {
        let local = SidecarLocalLyricsProvider(downloads: downloads, files: files,
                                               diagnostics: diagnostics)
        return [LocalLyricsAdapter(provider: local)]
            + LyricsAdapterRegistry(transport: network).all
    }
}
