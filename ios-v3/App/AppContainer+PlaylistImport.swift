import Foundation
import JZCore
import JZDomain
import JZFeatures
import JZNetwork
import JZPlatform

/// `AppContainer` 的 M8-6 歌单导入装配（拆文件满足 G06；组合根唯一在 App 层）。
///
/// - 真实路径：`PlaylistImportEngine`（JZDomain，唯一写 `Data/ImportedPlaylists.json`）+ 四平台适配器
///   `PlaylistImportAdapterRegistry(transport: network).all`（JZNetwork）+ `PasteboardClipboardLive`（只读剪贴板）；
/// - demo 路径（仅 DEBUG + `JZ_DEMO=1` + `JZ_DEMO_PLAYLIST_IMPORT`）：`DemoPlaylistImport` 实现同一
///   `PlaylistImportServing` 接口（App 层内存假服务，不落盘、不联网；Release 不编译）；默认不带该环境变量时
///   仍走真实引擎（空盘 → 无导入 → 发现页“我的歌单”隐藏，既有 UI 用例不变）。
extension AppContainer {
    /// 唯一歌单导入引擎（或 demo 假服务）：只构造一次，同时交给发现 loader 与唯一视图模型。
    static func makePlaylistImportService(demo: Bool,
                                          files: any FileStore,
                                          network: any HTTPTransport,
                                          diagnostics: any DiagnosticsPort) -> any PlaylistImportServing {
        #if DEBUG
        if demo, let demoService = DemoPlaylistImport.fromEnvironment() {
            return demoService
        }
        #endif
        return PlaylistImportEngine(
            files: files,
            transport: network,
            adapters: PlaylistImportAdapterRegistry(transport: network).all,
            diagnostics: diagnostics
        )
    }

    /// 唯一视图模型：只注入引擎端口 + 剪贴板读口 + 数据变更回调。
    /// 回调在引擎写成功后触发，经 `DiscoverModel.retry(.myPlaylists)` 重读本地 section（不轮询）。
    @MainActor
    static func makePlaylistImportModel(service: any PlaylistImportServing,
                                        discoverModel: DiscoverModel,
                                        factory: FeatureFactory) -> PlaylistImportModel {
        factory.makePlaylistImportModel(
            serving: service,
            clipboard: PasteboardClipboardLive(),
            onChanged: { [weak discoverModel] in
                guard let discoverModel else { return }
                Task { @MainActor in
                    await discoverModel.retry(.myPlaylists)
                }
            }
        )
    }
}
