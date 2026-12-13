import SwiftUI
import JZUI

@MainActor
public struct RootShellView: View {
    @State private var model: RootViewModel
    private let searchModel: SearchModel

    public init(model: RootViewModel, searchModel: SearchModel) {
        _model = State(initialValue: model)
        self.searchModel = searchModel
    }

    public var body: some View {
        VStack(spacing: 0) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            JZTabBar(items: AppTab.barItems, selection: tabSelection)
        }
        .background(Palette.background.ignoresSafeArea())
    }

    @ViewBuilder
    private var content: some View {
        switch model.selectedTab {
        case .discover:
            NavigationStack {
                DiscoverPlaceholder(searchModel: searchModel)
            }
        default:
            PlaceholderScreen(tab: model.selectedTab)
        }
    }

    private var tabSelection: Binding<String> {
        Binding(
            get: { model.selectedTab.rawValue },
            set: { rawValue in
                guard let tab = AppTab(rawValue: rawValue) else { return }
                model.selectedTab = tab
            }
        )
    }
}
