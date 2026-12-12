import Observation

@MainActor
@Observable
public final class RootViewModel {
    public var selectedTab: AppTab

    public init(selectedTab: AppTab = .discover) {
        self.selectedTab = selectedTab
    }
}
