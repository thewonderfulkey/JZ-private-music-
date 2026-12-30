import Foundation
import JZCore
import JZDomain
import JZFeatures
import JZNetwork
import JZPlatform

/// T81/T82/T84 曲风装配：`GenreStore` 是唯一真值源（落盘 `Data/GenreStore.json`），
/// 本地 GENRE/年份读取复用下载库的 `LocalAudioLocator` 与唯一 `TagReadingLive`；
/// 外部补全按 Last.fm（有 key 才启用）→ iTunes → QQ 音乐 → 酷狗 → 网易云顺序按需补缺
/// （Store 内达到目标线或“曲风+语种+年代”覆盖即停，不批量刷库）。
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
        factory: FeatureFactory,
        network: any HTTPTransport,
        externalLookups: Bool
    ) -> GenreServices {
        let lastFMKey = (Bundle.main.object(forInfoDictionaryKey: "LastFMAPIKey") as? String) ?? ""
        // demo/UI 测试环境不访问外部网络（与 demo 替换搜索/取流一致，保证确定性）。
        let lookups: [any GenreLookupProviding] = externalLookups ? [
            LastFMGenreLookup(transport: network, diagnostics: diagnostics, apiKey: lastFMKey),
            ITunesGenreLookup(transport: network, diagnostics: diagnostics),
            QQGenreLookup(transport: network, diagnostics: diagnostics),
            KugouGenreLookup(transport: network, diagnostics: diagnostics),
            NeteaseGenreLookup(transport: network, diagnostics: diagnostics),
        ] : []
        let store = GenreStore(files: files, reader: TagReadingLive(), locator: local,
                               diagnostics: diagnostics, lookups: lookups)
        return GenreServices(store: store, model: factory.makeGenreModel(store: store))
    }
}
