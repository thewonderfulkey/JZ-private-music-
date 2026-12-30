import Foundation
import JZCore
import JZDomain
import JZFeatures
import JZPlatform

/// T81 曲风装配：`GenreStore` 是唯一真值源（落盘 `Data/GenreStore.json`），
/// 本地 GENRE 读取复用下载库的 `LocalAudioLocator` 与唯一 `TagReadingLive`。
struct GenreServices {
    let store: GenreStore
    let model: GenreModel
}

extension AppContainer {
    /// 构造曲风唯一仓库 + 视图模型；`AppContainer` 只存结果并注入 `RootShellView`。
    @MainActor
    static func makeGenreServices(
        files: any FileStore,
        local: any LocalAudioLocating,
        diagnostics: any DiagnosticsPort,
        factory: FeatureFactory
    ) -> GenreServices {
        let store = GenreStore(files: files, reader: TagReadingLive(), locator: local,
                               diagnostics: diagnostics)
        return GenreServices(store: store, model: factory.makeGenreModel(store: store))
    }
}
