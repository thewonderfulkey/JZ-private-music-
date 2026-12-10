import SwiftUI

// MARK: - 外壳：5 个 Tab + 自绘底部栏
//
// 2026-11-16 第二轮（老板反馈 ⑤）：Tab = **发现 / 我的收藏 / 识曲 / 下载**
// （资料库那页整页换成"我的收藏"，并挪到发现与识曲之间）。
// 2026-11-16 第四轮（老板反馈 ③）：**设置从收藏页右上角挪出来，自己占一个 Tab**，
// 齿轮从 FavoritesView 撤掉，设置页就是第五个 Tab。
// 搜索不占 Tab，入口在发现页最上方（上一轮改的）。
//
// 第三十二轮（2026-11-18，老板发来 Light Player 录屏）：
// 系统 TabView 的选中态只是 tint 变色，做不出"胶囊滑过去 + 文字长出来"，
// 所以这里换成**自绘容器**：导航状态仍由 AppRouter.tab 持有，但五个 NavigationStack
// 放进一个 ZStack 里按 visited 懒加载、一直保活——切回来时滚动位置、push 栈都还在。
// 底部栏是 JZTabBar（见 JZTabBar.swift），不占内容安全区，内容底边正好停在栏上沿，
// 迷你条 overlay 因此仍然"贴住底层栏"，r78 修过的那道缝不会再出现。
struct RootTabView: View {

    @Environment(PlayerEngine.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(SettingsStore.self) private var settings
    @Environment(DownloadFlow.self) private var downloadFlow
    @Environment(DiscoverFeed.self) private var discoverFeed
    @Environment(AppRouter.self) private var router
    @Environment(\.scenePhase) private var scenePhase
    /// 减弱动效：Tab 内容不做交叉淡变，直接换（与底栏胶囊的降级保持一致）
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 底栏那个「正在下载几首」的角标。
    ///
    /// 2026-12-01（老板："下载过程中页面不管干什么都卡"）：这里原来订的是整个
    /// `DownloadManager`，只为了算这个数字——于是**每来一次下载进度，整个 App 外壳
    /// （5 个常驻 Tab + 底栏 + 侧栏）就重绘一遍**。现在只订阅一个只装 Int 的小对象。
    @ObservedObject private var activity = DownloadActivity.shared

    /// 只在第一次进某个 Tab 时才建它的 NavigationStack：
    /// 识曲页里挂着一个跑 wasm 的 WKWebView，启动时不该被顺手建出来。
    @State private var visited: Set<AppRouter.Tab> = [.discover]
    /// **真正在显示的页**（第 42 轮）：与 `router.tab` 分开。
    /// 点 Tab 时 `router.tab` 立刻变（底部栏动画先走），`shownTab` 晚一拍才跟 —— 见 `reveal(_:)`。
    @State private var shownTab: AppRouter.Tab = .discover

    /// 角标计数由 `DownloadManager` 在**结构变化**时写进 `DownloadActivity`；
    /// 这里不再自己扫 `items`（那是每个进度回调都要 O(N) 一次的老路）。
    private var activeDownloads: Int { activity.activeCount }

    private var openPlayer: () -> Void {
        { router.showPlayer = true }
    }

    private var tabBinding: Binding<AppRouter.Tab> {
        Binding(get: { router.tab }, set: { newValue in
            if router.tab != newValue { router.tab = newValue }
        })
    }

    var body: some View {
        ZStack(alignment: .leading) {
            VStack(spacing: 0) {
                tabPages
                JZTabBar(selection: tabBinding, downloadBadge: activeDownloads)
            }
            // 侧边栏：盖在 Tab 之上、全屏播放页之下
            SidebarOverlay(isOpen: Binding(get: { router.showSidebar },
                                           set: { router.showSidebar = $0 }),
                           onSleep: { router.pendingSleep = true })
        }
        .tint(Tokens.Palette.vermilion)
        // 全局默认按压：普通按钮统一 LP 手感；列表行用 .rowPress 覆盖成整行亮带。
        .buttonStyle(.press)
        .background(Tokens.Palette.paper.ignoresSafeArea())
        .fullScreenCover(isPresented: Binding(get: { router.showPlayer },
                                             set: { router.showPlayer = $0 })) {
            NowPlayingView()
                .environment(player)
                .environment(library)
                .environment(settings)
                .environment(downloadFlow)
                .environment(router)
        }
        // 下载面板挂在根外壳上：搜索结果、资料库、下载页都往这里送一首歌，
        // 任何一处都不要自己弹 sheet（否则同一时刻能出现两个音质选择）。
        // `!router.showPlayer` 是闸门：播放页是全屏 cover，盖着根视图的时候根视图弹不出 sheet，
        // 那种情况下由播放页自己的 sheet 负责（见 NowPlayingView），两边共用同一个 isPresented。
        .sheet(isPresented: Binding(get: { downloadFlow.isPresented && !router.showPlayer },
                                    set: { downloadFlow.isPresented = $0 }),
               onDismiss: { downloadFlow.dismiss() }) {
            DownloadSheet()
                .environment(downloadFlow)
                .environment(settings)
                .environment(player)
                .environment(router)
                .environmentObject(DownloadManager.shared)
        }
        .onAppear {
            // 助眠要开口时先把歌停掉（进助眠页那半边在下面 onChange 里）
            let music = player
            SleepAudioEngine.shared.onWillStart = { [weak music] in
                if music?.isPlaying == true { music?.toggle() }
            }
            visited.insert(router.tab)
            drainIntents()
            // 车载自动播放：连上车机 / 车载蓝牙就自动接着放（见 CarAudioAutoPlay）
            // 2026-11-22：`attach` 会配并**激活**音频会话（setActive），那一下会占主线程几十毫秒。
            // 开屏动画只有 1.7 秒，先让它走完再挂 —— 晚 1.4 秒连车机也一样来得及。
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                CarAudioAutoPlay.shared.attach(player: player, feed: discoverFeed, library: library)
            }
        }
        // 2026-12-10（老板 22:53：「切 tab 非常的卡」）：
        // 点 tab 之后那一帧被"建页"占住（下载页最重，几百毫秒），底栏的弹簧就被冻住。
        // 这里在**开屏退场之后、用户还在发现页浏览的时候**，把还没访问过的页逐个建好：
        // 之后不管切哪一页都是"已建好"路径 —— 不建页、不卡，和识曲完全一样。
        //
        // 几个约束：
        //   · 2.5s 后再开始（开屏 0.54s + 发现页首屏要抢主线程）；
        //   · 每建一页歇 600ms，把成本摊开，不连续卡；
        //   · 用户正在切页（`router.tab != shownTab`）时让开，那一拍优先给动画；
        //   · 只预热其余的页，发现页本来就在。
        .task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            for tab in AppRouter.Tab.allCases where tab != .discover {
                guard !Task.isCancelled else { return }
                if visited.contains(tab) { continue }
                if router.tab != shownTab {
                    // 正在切换：让路，稍后再来
                    try? await Task.sleep(nanoseconds: 800_000_000)
                    continue
                }
                visited.insert(tab)
                try? await Task.sleep(nanoseconds: 600_000_000)
            }
        }
        .onChange(of: router.tab) { _, newValue in
            // tA（第 42 轮打点）：选中态提交，页面还没插 —— "点下去 App 有没有反应"只看这个数
            PerfProbe.tabSelected(newValue.rawValue)
            reveal(newValue)
        }
        .onChange(of: scenePhase) { _, phase in
            // App Intent 会把 App 拉到前台；回到 active 时消费一次
            if phase == .active {
                drainIntents()
                // B3（老板 2026-11-20）：回前台自愈。后台被挂起后取源任务可能已经死了，
                // 只靠"任务自己恢复"不够——应该出声却没出声时补一脚（用户自己暂停/来电打断不碰）。
                player.recoverIfStalled()
                // 第 55 轮：补全队列也可能被挂起（13:43 那次 56 首只跑了 3 秒）。
                // `resumeCompanionBackfill` 以前只有定义、没人调，等于断点续抓从来没生效过。
                DownloadManager.shared.resumeCompanionBackfill()
                // r121：回前台顺便核对一下热歌榜换没换。
                // 发现页的 Tab 是保活的（`RootTabView` 只建一次），`DiscoverView.task` 不会再跑，
                // 所以"App 在后台挂了两天"时榜单会一直停在旧日期——这里补一次（内部有 10 分钟节流）。
                Task { await discoverFeed.loadHotIfNeeded() }
            }
            // 退到后台先落一次播放断点：这时进程随时可能被系统收走，
            // 下次车载连上要靠它"接着上次没播完的接着放"。
            if phase == .background { player.flushSnapshot(force: true) }
            // r65：实时活动已下线，"退出后台还挂着灵动岛"这件事不会再发生，这里不再需要收尾
        }
    }

    // MARK: 五个 Tab 的页面

    /// 五个页面。**单独抽成 `Equatable` 子视图**，理由见文件末尾 `TabPagesContainer`。
    private var tabPages: some View {
        TabPagesContainer(visited: visited, shownTab: shownTab, onOpenPlayer: openPlayer)
            .equatable()
    }

    /// 第 42 轮：**页面插入推迟一拍**。
    ///
    /// 点 Tab 只改选中态（底部栏的胶囊/图标立刻走），先把这一帧提交出去；
    /// 下一拍再 `visited.insert` + `shownTab = tab`，让"建页"发生在用户已经看到栏动之后。
    /// 已经访问过的页不用建，直接切（保活路径，理应接近 0）。
    ///
    /// 2026-12-10（老板："底层栏的动画继续"）：**已建好的页**这一笔补一次很短的交叉淡变。
    /// 以前 `shownTab` 是裸赋值 -> 页面是"啪"一下硬切，而底栏的胶囊要用 0.36s 弹簧滑过去，
    /// 两件事节奏对不上，看起来就是"栏动了、内容生硬地跳了一下"（切识曲这种一屏浅色的页面尤其不显，
    /// 所以老板说"切识曲丝滑，切别的生涩"）。
    ///
    /// **动画只能开在"已建好"这条路上**：首次插入那一笔必须留在动画事务外，
    /// 否则重页（下载）会在动画第一帧之前被整页建出来，底栏的弹簧跟着冻住——
    /// 这正是第 41 轮撤掉 `.animation(_:value: router.tab)` 的原因。
    private func reveal(_ tab: AppRouter.Tab) {
        if visited.contains(tab) {
            if reduceMotion {
                shownTab = tab
            } else {
                withAnimation(Tokens.Motion.tabContent) { shownTab = tab }
            }
            PerfProbe.tabCommitted(tab.rawValue)
            return
        }
        // 2026-12-10（老板 21:49：「解决底层栏滑动的问题，向切换到听歌识曲看齐」）：
        // 首次建页从"下一拍"（16ms）改成"**100ms 之后**"。
        //
        // 识曲那一页之所以最顺，是因为它最轻：建页几乎不占主线程，点下去栏在动、页面也在同一拍出现。
        // 别的页建得慢，这 100ms 的意义是：让底栏的胶囊先把最"重"的那一小段弹簧跑完
        // （response 0.36s，前 100ms 走掉约 60% 的距离），然后再开始建页 ——
        // 用户看到的是"栏先滑过去，页面随后出现"，而不是"栏卡住、页面啪地跳出来"。
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) {
            // 这 100ms 里又切走了就不插（避免"插了又切走"的瞬时构建）
            guard router.tab == tab else { return }
            visited.insert(tab)
            shownTab = tab
            // 建页发生在这次状态提交里；下一拍才等于"首屏行建完"
            DispatchQueue.main.async {
                PerfProbe.tabCommitted(tab.rawValue)
            }
        }
    }

    // MARK: App Intents

    private func drainIntents() {
        for request in IntentInbox.shared.takeAll() {
            handle(request)
        }
    }

    private func handle(_ request: IntentInbox.Request) {
        switch request {
        case .playFavorites:
            let favorites = library.favorites
            guard !favorites.isEmpty else {
                router.tab = .favorites
                return
            }
            player.replaceQueue(favorites, shuffle: true)
            // 抽到的可能是任意一首：记"听了哪首"要记真正起播的那首，不能写死第一首
            if let song = player.currentSong { library.recordPlayed(song) }
            router.tab = .favorites
            router.showPlayer = true
        case .startRecognition:
            router.tab = .recognize
            router.pendingRecognize = true
        case .search(let keyword):
            router.pendingSearch = keyword
            router.tab = .discover
        }
    }
}

// MARK: - 首次进入时的淡入

/// 第一次插进 ZStack 的 Tab：从 0 淡到 1（后面的切换由外层交叉淡变负责）。
/// 不套这一层的话，首个渲染就是 opacity 1，"切过去"会显得硬。
///
/// `duration` 可调：下载页最重，用 0.18s（比默认 0.22s 短一点），淡入结束后页面已经能交互。
private struct FirstVisitReveal: ViewModifier {

    var duration: Double = 0.22

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var revealed = false

    func body(content: Content) -> some View {
        content
            .opacity(revealed ? 1 : 0)
            .onAppear {
                if reduceMotion {
                    revealed = true
                } else {
                    withAnimation(.easeOut(duration: duration)) { revealed = true }
                }
            }
    }
}

// MARK: - 五个 Tab 的页面容器

/// 五个 Tab 的页面。
///
/// 2026-12-10（老板 22:53：「切 tab 非常的卡」）：
/// 这块原来直接写在 `RootTabView.body` 里，而 body 依赖 `router.tab` ——
/// **点一下底栏，整棵 body 就要重算，5 个页面的视图描述（含 `DiscoverView()` 的 init）全部重建一遍**。
/// 那一帧被这几百毫秒的活占满，底栏胶囊的弹簧第一帧就被吃掉，
/// 录屏里表现为"点了之后胶囊 1.36 秒没动，然后页面和胶囊一起跳"。
///
/// 抽成独立子视图 + `Equatable`（只认 `visited` / `shownTab`）之后：
/// 点底栏时 `router.tab` 变了，但这两个输入没变 → SwiftUI 直接跳过这一整棵，
/// 这一帧只剩底栏自己要重画 → 胶囊立刻开始滑。
/// 页面内部的 `@State` / `@Environment` 变化仍由各页自己驱动，不受这层比较影响。
private struct TabPagesContainer: View, Equatable {

    let visited: Set<AppRouter.Tab>
    let shownTab: AppRouter.Tab
    let onOpenPlayer: () -> Void

    /// 只比较这两个输入：`onOpenPlayer` 是同义闭包，换了实例也不需要重算
    static func == (a: Self, b: Self) -> Bool {
        a.visited == b.visited && a.shownTab == b.shownTab
    }

    var body: some View {
        ZStack {
            ForEach(AppRouter.Tab.allCases, id: \.self) { tab in
                // 只看 `visited`（页面真的建好了才显示），不再用 `router.tab == tab` 兜底。
                if visited.contains(tab) {
                    // 页面本体再包一层 `Equatable`：`shownTab` 变化时只有"显隐"要改，
                    // 页面本身（`DiscoverView()` 这些）不需要重新描述 —— 切页那一帧也能省下来。
                    TabPageBody(tab: tab, onOpenPlayer: onOpenPlayer)
                        .equatable()
                        .opacity(tab == shownTab ? 1 : 0)
                        .allowsHitTesting(tab == shownTab)
                        .accessibilityHidden(tab != shownTab)
                        .zIndex(tab == shownTab ? 1 : 0)
                }
            }
        }
    }
}

// MARK: - 单个页面的本体

/// 一个 Tab 的页面本体。
///
/// 再包一层 `Equatable`（只比较 `tab`）：切页时 `TabPagesContainer` 会重算（`shownTab` 变了），
/// 但这一层的输入没变 → SwiftUI 跳过它的 `body`，不会重新构造 `DiscoverView()` / `DownloadsTabView()`
/// 这些页面描述。切页那一帧只剩"改两个修饰符"，胶囊和页面的过渡都不会被打断。
private struct TabPageBody: View, Equatable {

    let tab: AppRouter.Tab
    let onOpenPlayer: () -> Void

    static func == (a: Self, b: Self) -> Bool { a.tab == b.tab }

    var body: some View {
                switch tab {
                case .discover:
                    NavigationStack {
                        DiscoverView()
                            .paperBackground()
                            .navigationTitle("发现")
                    }
                    .miniPlayerBar(onTap: onOpenPlayer)
                    .modifier(FirstVisitReveal())

                case .favorites:
                    NavigationStack {
                        FavoritesView()
                            .paperBackground()
                    }
                    .miniPlayerBar(onTap: onOpenPlayer)
                    .modifier(FirstVisitReveal())

                case .recognize:
                    NavigationStack {
                        RecognizeView()
                            .paperBackground()
                            .navigationTitle("识曲")
                    }
                    .miniPlayerBar(onTap: onOpenPlayer)
                    .modifier(FirstVisitReveal())

                case .downloads:
                    NavigationStack {
                        DownloadsTabView()
                            .paperBackground()
                            .navigationTitle("下载")
                    }
                    .miniPlayerBar(onTap: onOpenPlayer)
                    // 2026-12-10（老板：「向切换到听歌识曲看齐」）：这一页以前**不做**首次淡入
                    // （第 42 轮的理由：0.22s 的 opacity 动画会让重页逐帧重算）。
                    // 现在建页本身已经延后 100ms、栏的弹簧先跑完大半，再叠这一层 0.18s 淡入，
                    // 动画期间的帧主要花在"已经建好的页重绘"上，不会再拖住底栏。
                    // 这样五页的"第一次切过去"是同一个观感：栏滑 → 页面淡进。
                    .modifier(FirstVisitReveal(duration: 0.18))

                case .settings:
                    NavigationStack {
                        SettingsView()
                    }
                    .miniPlayerBar(onTap: onOpenPlayer)
                    .modifier(FirstVisitReveal())
                }
    }
}
