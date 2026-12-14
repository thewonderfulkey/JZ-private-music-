import JZCore
import JZDomain

@MainActor
public struct FeatureFactory {
    public init() {}

    public func makeRootViewModel() -> RootViewModel {
        RootViewModel()
    }

    public func makeSearchModel(search: any SearchServing,
                                library: any SearchHistoryRecording) -> SearchModel {
        SearchModel(search: search, library: library)
    }

    public func makePlayerModel(engine: any PlaybackControlling,
                                starter: any QueueStarting,
                                lyrics: any LyricsServing,
                                offsets: any LyricsOffsetStoring) -> PlayerModel {
        PlayerModel(engine: engine, starter: starter, lyrics: lyrics,
                    offsets: offsets)
    }

    public func makeFavoriteModel(store: any FavoriteStoring) -> FavoriteModel {
        FavoriteModel(store: store)
    }

    public func makeDownloadModel(serving: any DownloadServing) -> DownloadModel {
        DownloadModel(service: serving)
    }

    /// 本地导入 / 编辑 / 写回 / 补全 / 存储自检的唯一状态入口（M5-S3）。
    public func makeLocalLibraryModel(serving: any LocalLibraryServing) -> LocalLibraryModel {
        LocalLibraryModel(service: serving) // gate-g20-ok 这里造的是视图状态模型，不是导入实现（实现只由 App 组合根构造）
    }
}
