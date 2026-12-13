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
                                starter: any QueueStarting) -> PlayerModel {
        PlayerModel(engine: engine, starter: starter)
    }
}
