import Foundation
import SwiftUI
import JZCore
import JZDomain
import JZUI

@MainActor
public struct RootShellView: View {
    @State private var model: RootViewModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 调参存储：显式透传给 fullScreenCover 里的播放页（调参面板在播放页里读同一份）。
    @Environment(\.uiTuning) private var tuningStore: UITuningStore?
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
    private let initialDeepLink: URL?
    private let launchGate: LaunchGate?
    private let forceLight: Bool
    private let intentRouter: AppIntentRouter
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
                onOpenPlayer: @escaping () -> Void = {},
                initialDeepLink: URL? = nil,
                launchGate: LaunchGate? = nil,
                forceLight: Bool = false) {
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
        self.initialDeepLink = initialDeepLink
        self.launchGate = launchGate
        self.forceLight = forceLight
        // 系统面统一路由器（K4/K5）：构造时把 `searchModel` 绑给 `RootViewModel`（`openSearch` 的唯一接线）。
        // `launchGate` 传进路由器：冷启动 Intent/深链要等 App 启动任务（playback.start 等）完成后才执行。
        self.intentRouter = AppIntentRouter(root: model, search: searchModel,
                                            recognize: recognizeModel,
                                            player: player, favorites: favorites,
                                            launchGate: launchGate)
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
                JZTabBar(items: AppTab.barItems, selection: tabSelection,
                         badgeCount: downloads.activeCount)
            }
            SidebarOverlay(isOpen: sidebarBinding) {
                model.openSleepFromSidebar()
            }
        }
        .background(Palette.background.ignoresSafeArea())
        // 根层主色（旧版 RootTabView `.tint(vermilion)`）：所有页面/系统控件统一朱砂。
        .tint(Palette.accent)
        // 根层按压反馈（旧版 RootTabView `.buttonStyle(.press)`）：显式 `.plain` / 自定义 ButtonStyle 不受影响。
        .buttonStyle(.jzPress)
        // 深链落点提示（K4）：贴在 ZStack 顶部、不占布局；只有 `linkNotice` 非空时出现（未知链接，可关闭）。
        .overlay(alignment: .top) {
            if let notice = model.linkNotice {
                linkNoticeBar(notice)
            }
        }
        // 迷你条进场/退场 + 内容让位动画（旧版 `Tokens.Motion.miniPlayer = spring(0.34, 0.86)`；Reduce Motion 只淡入）。
        .animation(miniAnimation, value: player.current != nil)
        // 开屏期间强制浅色（旧版 `JZMusicHelperApp` 同款）；平时跟随设置；splash 退出后恢复。
        .preferredColorScheme(forceLight ? .light : settingsModel.appearance.colorScheme)
        .fullScreenCover(isPresented: $showsPlayer) {
            PlayerScreen(model: player, favorites: favorites, downloads: downloads,
                         onOpenArtist: openArtist)
                .uiTuning(tuningStore)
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
        // 系统面路由（K4/K16）：先订阅 wakeup 再首轮 drain（启动前投递的意图不丢），再处理启动深链；
        // 之后每次 wakeup 再 drain。独立 `.task` 不阻塞 `player.observe()` 与 App 启动任务。
        .task { await runSystemRouting() }
        // 深链唯一入口（G28 R5）：Widget / 外部 URL 与启动深链走同一个 `AppIntentRouter.handle(_:)`。
        .onOpenURL { url in
            Task { await intentRouter.handle(url) }
        }
        .onChange(of: scenePhase) { _, phase in
            // 生命周期必须进 reducer：退后台要落断点快照（FR-PLAY-012），回前台不打断播放
            guard let engine else { return }
            switch phase {
            case .background:
                Task { await engine.send(.enterBackground) }
            case .active:
                Task { await engine.send(.enterForeground) }
                // K4：回前台只在这一处 drain（启动/唤醒已消费的请求由 Inbox 取空兜底，不重复执行）。
                Task { await intentRouter.drain() }
            case .inactive:
                break
            @unknown default:
                break
            }
        }
    }

    /// 系统面路由（K4/K16）：先订阅 wakeup 再首轮 drain（先 post 后订阅也不丢），再处理启动深链；
    /// 之后每次 wakeup 再 drain。启动深链与 Intent 走同一个 `AppIntentRouter`（信箱只在路由器里出现）。
    private func runSystemRouting() async {
        let wakes = await intentRouter.wakeups()
        await intentRouter.drain()
        if let initialDeepLink {
            await intentRouter.handle(initialDeepLink)
        }
        for await _ in wakes {
            await intentRouter.drain()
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
                        case .search(let keyword, let scope):
                            // 程序化搜索（Intent / 深链 / 播放页歌手）与搜索入口共用同一目的地：
                            // 带关键词时由 SearchScreen 的 `.task(id:)` 提交一次出结果；nil 为初始态。
                            SearchScreen(
                                model: searchModel,
                                favorites: favorites,
                                downloads: downloads,
                                initialKeyword: keyword,
                                initialScope: scope,
                                currentTrack: player.current,
                                onSelect: { visible, tapped in
                                    // 点行 = 当前结果列整列队列（FR-PLAY-003）；取整列，不取单曲
                                    Task { await player.play(from: visible, tapped: tapped, origin: .search) }
                                }
                            )
                        }
                    }
            }
        case .favorites:
            NavigationStack {
                FavoritesScreen(
                    model: favorites,
                    downloads: downloads,
                    currentTrack: player.current,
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
                RecognizeScreen(model: recognizeModel, onOpenPlayer: openPlayer)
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

    /// 迷你条进场/退场动画（与 `MiniPlayerBar` 的 `.transition` 配套；Reduce Motion 退化为短淡入）。
    private var miniAnimation: Animation {
        if reduceMotion {
            return .easeOut(duration: ShellMotion.reduceFade)
        }
        return .spring(response: MotionPolicies.miniPlayerResponse,
                       dampingFraction: MotionPolicies.miniPlayerDamping)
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
        // FR-SRCH-014：播放页「查看歌手」→ 关播放页 → 切发现页 → 搜索页已填词并出结果
        // （与 Intent / 深链共用 `RootViewModel.openSearch(keyword:scope:)`，由搜索页自己提交）。
        player.closePlayer()
        model.openSearch(keyword: keyword, scope: .artist)
    }

    /// 未知深链提示条（K4）：`deeplink.notice` 文案 + `deeplink.notice.close` 关闭；overlay 呈现、不占布局。
    private func linkNoticeBar(_ notice: String) -> some View {
        HStack(spacing: Spacing.s) {
            Text(notice)
                .font(Typography.caption)
                .foregroundStyle(Palette.primaryText)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("deeplink.notice")
            Spacer(minLength: 0)
            Button {
                model.clearLinkNotice()
            } label: {
                Image(systemName: "xmark")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭提示")
            .accessibilityIdentifier("deeplink.notice.close")
        }
        .padding(.leading, Spacing.m)
        .padding(.trailing, Spacing.xs)
        .background(Palette.surface)
        .clipShape(Capsule())
        .padding(.horizontal, Spacing.l)
        .padding(.top, Spacing.s)
    }
}

private enum ShellMotion {
    static let reduceFade: Double = 0.15
}
