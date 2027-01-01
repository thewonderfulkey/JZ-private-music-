import Foundation
import SwiftUI
import JZCore
import JZDomain
import JZUI

@MainActor
public struct RootShellView: View {
    @State private var model: RootViewModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 调参存储：显式透传给 fullScreenCover 里的播放页（调参面板在播放页里读同一份）。
    @Environment(\.uiTuning) private var tuningStore: UITuningStore?
    private let searchModel: SearchModel
    private let player: PlayerModel
    private let favorites: FavoriteModel
    private let recent: any RecentPlayRecording
    private let downloads: DownloadModel
    private let genre: GenreModel
    private let localLibrary: LocalLibraryModel?
    private let engine: (any PlaybackControlling)?
    private let settingsModel: SettingsModel
    private let diagnosticsModel: PlaybackDiagnosticsModel
    private let discoverModel: DiscoverModel
    private let discoverRepository: DiscoverRepository
    /// T120：未收录歌手头像兜底（Domain 端口；按歌手名搜歌取挂名歌曲专辑封面）。
    private let artistCover: (any ArtistCoverServing)?
    private let recognizeModel: RecognizeModel
    private let sleepModel: SleepModel
    /// M8-6 IMP：歌单导入 / 我的歌单唯一视图模型（发现模块/整页/详情 + 设置 → 歌单 → 导入歌单共用同一份）。
    private let playlistImport: PlaylistImportModel
    /// T106：分享唯一视图模型（播放页「更多 → 分享」打开同一份；临时下载清理也归它）。
    private let shareModel: ShareModel
    private let onOpenPlayer: () -> Void
    private let initialDeepLink: URL?
    private let launchGate: LaunchGate?
    private let forceLight: Bool
    private let intentRouter: AppIntentRouter
    @State private var showsPlayer = false
    /// Tab 保活（U21）：已访问过的 Tab。纯视图状态（不是业务真值，不进 RootViewModel）；
    /// 初始只含启动选中的 Tab，当前 Tab 即使尚未入集也始终渲染，首次访问才建页。
    @State private var visitedTabs: Set<AppTab>
    /// 已访问 Tab 再切入的次数（U21 重入信号）：保活后 `.task` 不再随重建重跑，已 push 的详情页
    /// （如最近播放）经 `\.tabReentryTick` 观察它来重读数据源；纯视图事件，不存业务数据。
    @State private var tabReentryTick = 0

    public init(model: RootViewModel, searchModel: SearchModel, player: PlayerModel,
                favorites: FavoriteModel,
                recent: any RecentPlayRecording,
                downloads: DownloadModel,
                genre: GenreModel,
                localLibrary: LocalLibraryModel? = nil,
                engine: (any PlaybackControlling)? = nil,
                settingsModel: SettingsModel,
                diagnosticsModel: PlaybackDiagnosticsModel,
                discoverModel: DiscoverModel,
                discoverRepository: DiscoverRepository,
                artistCover: (any ArtistCoverServing)? = nil,
                recognizeModel: RecognizeModel,
                sleepModel: SleepModel,
                playlistImport: PlaylistImportModel,
                shareModel: ShareModel,
                onOpenPlayer: @escaping () -> Void = {},
                initialDeepLink: URL? = nil,
                launchGate: LaunchGate? = nil,
                forceLight: Bool = false) {
        _model = State(initialValue: model)
        _visitedTabs = State(initialValue: [model.selectedTab])
        self.searchModel = searchModel
        self.player = player
        self.favorites = favorites
        self.recent = recent
        self.downloads = downloads
        self.genre = genre
        self.localLibrary = localLibrary
        self.engine = engine
        self.settingsModel = settingsModel
        self.diagnosticsModel = diagnosticsModel
        self.discoverModel = discoverModel
        self.discoverRepository = discoverRepository
        self.artistCover = artistCover
        self.recognizeModel = recognizeModel
        self.sleepModel = sleepModel
        self.playlistImport = playlistImport
        self.shareModel = shareModel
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
        // 抽屉是整屏覆盖（含底栏）：外层 ZStack 放 Tab 页容器 + 迷你条 + TabBar 与 SidebarOverlay。
        ZStack(alignment: .leading) {
            VStack(spacing: 0) {
                tabPages
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .downloadOverlay(model: downloads, isEnabled: !showsPlayer)
                if !hidesMiniPlayer {
                    MiniPlayerBar(player: player, favorites: favorites, onOpenPlayer: openPlayer)
                }
                JZTabBar(items: AppTab.barItems, selection: tabSelection,
                         badgeCount: downloads.activeCount)
            }
            SidebarOverlay(isOpen: sidebarBinding,
                           importedPlaylistCount: playlistImport.summaries.count,
                           onImportPlaylist: { model.openPlaylistImportFromSidebar() },
                           onSleep: { model.openSleepFromSidebar() })
        }
        .background(Palette.background.ignoresSafeArea())
        // M8-10 T5：点键盘外自动收起（窗口级手势，不吞点击；输入框/键盘本身不触发）。
        .jzKeyboardDismissOnTapOutside()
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
            PlayerScreen(model: player, favorites: favorites, downloads: downloads, genre: genre,
                         discoverRepository: discoverRepository,
                         artistCover: artistCover,
                         sheetColorScheme: settingsModel.appearance.colorScheme ?? colorScheme,
                         onOpenArtist: openArtist,
                         shareModel: shareModel)
                .uiTuning(tuningStore)
        }
        .onChange(of: player.isPresented) { _, presented in
            showsPlayer = presented
        }
        .onChange(of: model.selectedTab) { _, new in
            // Tab 保活（U21）：把新 Tab 记入已访问集合；已访问过的 Tab 再切回时补一次旧版靠页面重建
            // 触发的重入同步（见 `syncTabOnReentry(_:)`）。当前 Tab 始终渲染，不依赖本回调先跑。
            let wasVisited = visitedTabs.contains(new)
            visitedTabs.insert(new)
            if wasVisited {
                tabReentryTick &+= 1
                syncTabOnReentry(new)
            }
            // T107（FR-REC-002 口径变更）：切离识曲 Tab / 打开播放页不再停止进行中的识别；
            // 会话由 RecognizeModel 持续到结果或用户取消。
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
            // T107：识曲小卡只在 App 非 active 时显示（切到别的 App / 锁屏）；回 App 立即结束活动。
            recognizeModel.setAppActive(phase == .active)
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

    /// Tab 页容器（旧版 `TabPagesContainer` 同款）：已访问的 Tab 首次访问才建页、之后保活；
    /// 非当前页只切换可见性/命中/无障碍，不销毁 → 滚动位置、输入、导航栈都保留。
    private var tabPages: some View {
        ZStack {
            ForEach(AppTab.allCases, id: \.rawValue) { tab in
                if visitedTabs.contains(tab) || tab == model.selectedTab {
                    TabPageSlot(tab: tab, currentTrack: player.current, content: tabPage(tab))
                        .equatable()
                        .opacity(tab == model.selectedTab ? 1 : 0)
                        // 已访问 Tab 再切换：旧版 `Tokens.Motion.tabContent` 交叉淡变（Reduce Motion 直切）。
                        .animation(tabContentAnimation, value: model.selectedTab)
                        .allowsHitTesting(tab == model.selectedTab)
                        // 隐藏 Tab 对无障碍不可见：整树折叠（`.ignore`）+ 隐藏；当前页 `.contain` 保持子节点可查。
                        // 注意：XCUITest 对 SwiftUI 隐藏树不敏感（与 JZMusicApp 开屏折叠同一限制），隐藏页节点
                        // 仍可能被 `exists` 查到，但一定不可点（`.allowsHitTesting(false)`）。
                        .accessibilityElement(children: tab == model.selectedTab ? .contain : .ignore)
                        .accessibilityHidden(tab != model.selectedTab)
                        // 首访淡入放在交叉淡变作用域之外：easeOut 0.22s，不被切换弹簧覆盖（Reduce Motion 直显）。
                        .modifier(FirstVisitReveal())
                        .zIndex(tab == model.selectedTab ? 1 : 0)
                }
            }
        }
        // 重入信号经环境下发到各保活页及其已 push 的详情页（旧版靠重建重跑 `.task`；保活后按信号重读）。
        .environment(\.tabReentryTick, tabReentryTick)
    }

    /// 已访问 Tab 再切换的交叉淡变（旧版 `Tokens.Motion.tabContent` = spring(0.26, 0.94)）；Reduce Motion 直切。
    private var tabContentAnimation: Animation? {
        reduceMotion ? nil : .spring(response: MotionPolicies.tabContentResponse,
                                     dampingFraction: MotionPolicies.tabContentDamping)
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
            .buttonStyle(.jzPress)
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

// MARK: - Tab 页面树（按 tab 构建；每页独立 `@ViewBuilder`，避免一个大 body 让编译器类型检查超时）

private extension RootShellView {
    @ViewBuilder
    func tabPage(_ tab: AppTab) -> some View {
        switch tab {
        case .discover: discoverPage
        case .favorites: favoritesPage
        case .downloads: downloadsPage
        case .recognize: recognizePage
        case .settings: settingsPage
        }
    }

    /// 发现 Tab（M7-S3 路径驱动）：助眠页/搜索页是发现栈内的 push。
    /// 整页保活后栈不再随切 Tab 重建；`discoverPath` 仍是唯一路径真值，切 Tab 不丢 sleep/search，
    /// 系统返回只把路径弹空（`sleepPresented` 由路径派生）。
    @ViewBuilder
    var discoverPage: some View {
        NavigationStack(path: discoverPathBinding) {
            DiscoverScreen(model: discoverModel,
                           searchModel: searchModel,
                           player: player,
                           favorites: favorites,
                           downloads: downloads,
                           recent: recent,
                           repository: discoverRepository,
                           playlistImport: playlistImport,
                           onOpenSidebar: { model.openSidebar() },
                           onOpenSearch: { model.openSearch(keyword: nil, scope: .all) })
                .navigationDestination(for: DiscoverRoute.self) { route in
                    switch route {
                    case .sleep:
                        SleepScreen(model: sleepModel)
                    case .playlistImport:
                        ImportPlaylistScreen(model: playlistImport)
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
    }

    @ViewBuilder
    var favoritesPage: some View {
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
    }

    @ViewBuilder
    var downloadsPage: some View {
        NavigationStack {
            DownloadsScreen(
                model: downloads,
                library: localLibrary,
                favorites: favorites,
                currentTrack: player.current,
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
    }

    @ViewBuilder
    var recognizePage: some View {
        NavigationStack {
            RecognizeScreen(model: recognizeModel, onOpenPlayer: openPlayer)
        }
    }

    @ViewBuilder
    var settingsPage: some View {
        NavigationStack {
            SettingsScreen(model: settingsModel, diagnostics: diagnosticsModel,
                           downloads: downloads)
        }
    }

    /// 保活后的「重入」补位：旧版每次切 Tab 重建页面，页面的 `.task` / `.onAppear` 随重建重跑；
    /// 保活后页面只建一次，切回已访问 Tab 时由外壳显式做同一件页面级同步。
    /// 只调各模型既有入口（不另存状态、不做第二套逻辑）；首次访问仍由页面自己的 `.task`/`.onAppear` 负责。
    func syncTabOnReentry(_ tab: AppTab) {
        switch tab {
        case .discover:
            // 旧 `DiscoverScreen.task { model.start() }`：本地 section 重读（最近播放等）；远程当天已取过则跳过。
            Task { await discoverModel.start() }
        case .downloads:
            // 旧 `DownloadsScreen.task` 的 `refreshFilePresence()`：对账已完成文件是否还在（FR-DL-015）。
            Task { await downloads.refreshFilePresence() }
        case .recognize:
            // 旧 `RecognizeScreen.onAppear { loadHistory() }`：重读最近识过（如在设置页清空历史后回来）。
            Task { await recognizeModel.loadHistory() }
        case .settings:
            // 旧 `SettingsScreen.task` 的 `refresh()`：重读各数据计数（识曲/搜索/最近/缓存/备份回读）。
            Task { await settingsModel.refresh() }
        case .favorites:
            // `FavoriteModel.start()` 只订阅一次且变化流实时更新；滚动位置由保活保留，无需补位。
            break
        }
    }
}

/// 单页保活槽（旧版 `TabPageBody.equatable()` 同款）：页面只由「tab + 当前曲」两个值输入决定，
/// 其余依赖都是模型引用（模型自己发变更）。相等时跳过页面体求值：切 Tab 只由外层改可见性/命中/无障碍，
/// 不重建其它已访问页面的视图描述（旧版底栏弹簧被整棵页面重算吃掉的教训）。
private struct TabPageSlot<Content: View>: View, Equatable {
    let tab: AppTab
    let currentTrack: DisplayedTrack?
    let content: Content

    static func == (a: TabPageSlot<Content>, b: TabPageSlot<Content>) -> Bool {
        a.tab == b.tab && a.currentTrack == b.currentTrack
    }

    var body: some View { content }
}

private enum ShellMotion {
    static let reduceFade: Double = 0.15
}
