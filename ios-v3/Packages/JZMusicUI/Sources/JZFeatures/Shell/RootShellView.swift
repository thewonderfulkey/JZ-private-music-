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
    private let favorites: FavoriteModel
    private let recent: any RecentPlayRecording
    private let downloads: DownloadModel
    private let localLibrary: LocalLibraryModel?
    private let engine: (any PlaybackControlling)?
    private let settingsModel: SettingsModel
    private let diagnosticsModel: PlaybackDiagnosticsModel
    private let discoverModel: DiscoverModel
    private let discoverRepository: DiscoverRepository
    private let recognizeModel: RecognizeModel
    private let sleepModel: SleepModel
    private let onOpenPlayer: () -> Void
    @State private var showsPlayer = false

    public init(model: RootViewModel, searchModel: SearchModel, player: PlayerModel,
                favorites: FavoriteModel,
                recent: any RecentPlayRecording,
                downloads: DownloadModel,
                localLibrary: LocalLibraryModel? = nil,
                engine: (any PlaybackControlling)? = nil,
                settingsModel: SettingsModel,
                diagnosticsModel: PlaybackDiagnosticsModel,
                discoverModel: DiscoverModel,
                discoverRepository: DiscoverRepository,
                recognizeModel: RecognizeModel,
                sleepModel: SleepModel,
                onOpenPlayer: @escaping () -> Void = {}) {
        _model = State(initialValue: model)
        self.searchModel = searchModel
        self.player = player
        self.favorites = favorites
        self.recent = recent
        self.downloads = downloads
        self.localLibrary = localLibrary
        self.engine = engine
        self.settingsModel = settingsModel
        self.diagnosticsModel = diagnosticsModel
        self.discoverModel = discoverModel
        self.discoverRepository = discoverRepository
        self.recognizeModel = recognizeModel
        self.sleepModel = sleepModel
        self.onOpenPlayer = onOpenPlayer
    }

    public var body: some View {
        // 抽屉是整屏覆盖（含底栏）：外层 ZStack 放 content + 迷你条 + TabBar 与 SidebarOverlay。
        ZStack(alignment: .leading) {
            VStack(spacing: 0) {
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .downloadOverlay(model: downloads, isEnabled: !showsPlayer)
                if !hidesMiniPlayer {
                    MiniPlayerBar(player: player, favorites: favorites, onOpenPlayer: openPlayer)
                }
                JZTabBar(items: AppTab.barItems, selection: tabSelection)
            }
            SidebarOverlay(isOpen: sidebarBinding) {
                model.openSleepFromSidebar()
            }
        }
        .background(Palette.background.ignoresSafeArea())
        .preferredColorScheme(settingsModel.appearance.colorScheme)
        .fullScreenCover(isPresented: $showsPlayer) {
            PlayerScreen(model: player, favorites: favorites, downloads: downloads,
                         onOpenArtist: openArtist)
        }
        .onChange(of: player.isPresented) { _, presented in
            showsPlayer = presented
        }
        .onChange(of: model.selectedTab) { old, new in
            // 切离识曲 Tab：只取消进行中的聆听/辨认（FR-REC-002）；已出的结果保留。
            if old == .recognize, new != .recognize {
                Task { await recognizeModel.leave() }
            }
        }
        .onChange(of: showsPlayer) { _, showing in
            // 打开播放页：只取消进行中的聆听/辨认；结果态为空操作（不把结果清掉）。
            if showing {
                Task { await recognizeModel.leave() }
            }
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
            // 路径驱动（M7-S3）：助眠页是发现栈内的 push；切 Tab 重建栈后按 discoverPath 稳定推回，
            // 底栏五格保留、系统返回把路径弹空（`sleepPresented` 由路径派生）。
            NavigationStack(path: discoverPathBinding) {
                DiscoverScreen(model: discoverModel,
                               searchModel: searchModel,
                               player: player,
                               favorites: favorites,
                               downloads: downloads,
                               recent: recent,
                               repository: discoverRepository,
                               onOpenSidebar: { model.openSidebar() },
                               onOpenSleep: { model.openSleep() })
                    .navigationDestination(for: DiscoverRoute.self) { route in
                        switch route {
                        case .sleep:
                            SleepScreen(model: sleepModel)
                        }
                    }
            }
        case .favorites:
            NavigationStack {
                FavoritesScreen(
                    model: favorites,
                    downloads: downloads,
                    currentTrackID: player.current?.id,
                    onSelect: { visible, tapped in
                        Task { await player.play(from: visible, tapped: tapped, origin: .favorites) }
                    },
                    onPlayAll: { visible in
                        Task { await player.playAll(visible, origin: .favorites) }
                    },
                    onShuffle: { visible in
                        Task { await player.shuffleAll(visible, origin: .favorites) }
                    }
                )
            }
        case .downloads:
            NavigationStack {
                DownloadsScreen(
                    model: downloads,
                    library: localLibrary,
                    onSelect: { visible, tapped in
                        Task { await player.play(from: visible, tapped: tapped, origin: .downloads) }
                    },
                    onPlayAll: { visible in
                        Task { await player.playAll(visible, origin: .downloads) }
                    },
                    onShuffle: { visible in
                        Task { await player.shuffleAll(visible, origin: .downloads) }
                    }
                )
            }
        case .recognize:
            NavigationStack {
                RecognizeScreen(model: recognizeModel)
            }
        case .settings:
            NavigationStack {
                SettingsScreen(model: settingsModel, diagnostics: diagnosticsModel,
                               downloads: downloads)
            }
        }
    }

    /// 助眠页内隐藏歌曲迷你条（只隐藏显示，不改 `MiniPlayerBar` 自身；切到其它 Tab 仍显示）。
    private var hidesMiniPlayer: Bool {
        model.selectedTab == .discover && model.sleepPresented
    }

    private var sidebarBinding: Binding<Bool> {
        Binding(get: { model.showsSidebar }, set: { model.showsSidebar = $0 })
    }

    private var discoverPathBinding: Binding<[DiscoverRoute]> {
        Binding(get: { model.discoverPath }, set: { model.discoverPath = $0 })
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
