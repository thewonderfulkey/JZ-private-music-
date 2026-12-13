import SwiftUI
import JZUI

@MainActor
public struct RootShellView: View {
    @State private var model: RootViewModel
    private let searchModel: SearchModel
    private let player: PlayerModel
    private let onOpenPlayer: () -> Void

    public init(model: RootViewModel, searchModel: SearchModel, player: PlayerModel,
                onOpenPlayer: @escaping () -> Void = {}) {
        _model = State(initialValue: model)
        self.searchModel = searchModel
        self.player = player
        self.onOpenPlayer = onOpenPlayer
    }

    public var body: some View {
        VStack(spacing: 0) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            MiniPlayerBar(player: player, onOpenPlayer: onOpenPlayer)
            JZTabBar(items: AppTab.barItems, selection: tabSelection)
        }
        .background(Palette.background.ignoresSafeArea())
        .task { await player.observe() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.selectedTab {
        case .discover:
            NavigationStack {
                DiscoverPlaceholder(searchModel: searchModel, player: player)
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
