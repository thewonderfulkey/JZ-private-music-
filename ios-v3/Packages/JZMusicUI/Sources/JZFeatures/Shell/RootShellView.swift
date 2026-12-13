import SwiftUI
import JZCore
import JZDomain
import JZUI

@MainActor
public struct RootShellView: View {
    @State private var model: RootViewModel
    @Environment(\.scenePhase) private var scenePhase
    private let searchModel: SearchModel
    private let player: PlayerModel
    private let engine: (any PlaybackControlling)?
    private let onOpenPlayer: () -> Void
    @State private var showsPlayer = false

    public init(model: RootViewModel, searchModel: SearchModel, player: PlayerModel,
                engine: (any PlaybackControlling)? = nil,
                onOpenPlayer: @escaping () -> Void = {}) {
        _model = State(initialValue: model)
        self.searchModel = searchModel
        self.player = player
        self.engine = engine
        self.onOpenPlayer = onOpenPlayer
    }

    public var body: some View {
        VStack(spacing: 0) {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            MiniPlayerBar(player: player, onOpenPlayer: openPlayer)
            JZTabBar(items: AppTab.barItems, selection: tabSelection)
        }
        .background(Palette.background.ignoresSafeArea())
        .fullScreenCover(isPresented: $showsPlayer) {
            PlayerScreen(model: player, onOpenArtist: openArtist)
        }
        .onChange(of: player.isPresented) { _, presented in
            showsPlayer = presented
        }
        .task { await player.observe() }
        .onChange(of: scenePhase) { _, phase in
            // 生命周期必须进 reducer：退后台要落断点快照（FR-PLAY-012），回前台不打断播放
            guard let engine else { return }
            switch phase {
            case .background:
                Task { await engine.send(.enterBackground) }
            case .active:
                Task { await engine.send(.enterForeground) }
            case .inactive:
                break
            @unknown default:
                break
            }
        }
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

    private func openPlayer() {
        player.openPlayer()
        showsPlayer = true
    }

    private func openArtist(_ keyword: String) {
        model.selectedTab = .discover
        searchModel.scope = .artist
        searchModel.input = keyword
    }
}
