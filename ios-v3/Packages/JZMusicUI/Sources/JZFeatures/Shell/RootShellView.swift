import SwiftUI
import JZUI

@MainActor
public struct RootShellView: View {
    @State private var model: RootViewModel

    public init(model: RootViewModel) {
        _model = State(initialValue: model)
    }

    public var body: some View {
        VStack(spacing: 0) {
            PlaceholderScreen(tab: model.selectedTab)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            JZTabBar(items: AppTab.barItems, selection: tabSelection)
        }
        .background(Palette.background.ignoresSafeArea())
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
