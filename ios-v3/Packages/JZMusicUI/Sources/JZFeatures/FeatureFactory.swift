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
                                offsets: any LyricsOffsetStoring,
                                download: (any DownloadServing)?) -> PlayerModel {
        PlayerModel(engine: engine, starter: starter, lyrics: lyrics,
                    offsets: offsets, download: download)
    }

    public func makeFavoriteModel(store: any FavoriteStoring) -> FavoriteModel {
        FavoriteModel(store: store)
    }
}
