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
}
