import SwiftUI

// MARK: - 歌单广场整页（发现页「歌单广场 → 查看全部」）
//
// 热门 / 最新 两个排序，双列封面墙。数据来自 `SquareFeed`：
// 第一页按本地日落盘（当天只拉一次），第 2 页起翻页只在内存。
//
// 第六十五轮（老板："歌单广场第一行是酷我的，第二行是网易的，然而查看全部似乎只能展示酷我的，
// 无法展示网易的……我希望点进去查看全部，在歌单广场和热门/最新之间加一个选项，酷我/网易，
// 这样用户可以自己替换"）：
// 顶部多一排**来源**选择（酷我 / 网易）。网易那份数据在 `DiscoverFeed.neteasePlaylists`（30 张，
// 当天只拉一次），点进去落到通用歌单页 `NeteasePlaylistView`；酷我保持原来的热门/最新两档。
struct PlaylistSquareView: View {

    @Environment(SquareFeed.self) private var feed
    @Environment(DiscoverFeed.self) private var discoverFeed
    /// 减弱动效：切页只做一次很短的位置切换，不做长距离滑动
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 广场来源：酷我（`SquareFeed`）/ 网易（`DiscoverFeed.neteasePlaylists`）
    private enum Source: String, CaseIterable, Identifiable {
        case kuwo
        case netease

        var id: String { rawValue }
        var title: String { self == .kuwo ? "酷我" : "网易" }
    }

    @State private var source: Source = .kuwo
    @State private var sort: KuwoPlaylist.Sort = .hot

    // MARK: 切页滑动（2026-12-10 17:44 录屏后重做）
    //
    // 上一版用的是 `.id(...)` + `.transition(.asymmetric(...))`。它有个说不过去的毛病：
    // SwiftUI 的 **removal 用的是旧视图上一次 body 求值时的 transition**，
    // 而 `slideForward` 是在这次点击里才改的 —— 所以旧内容永远按"切换前的方向"退场。
    // 结果：酷我→网易（正着切）正常的"旧的往左退、新的从右进"；
    //       网易→酷我（反着切）变成 **旧的往左退、新的也从左边进**，两片同向追尾
    //       ——老板说的"从网易到酷我那一个动画不对"就是这个。
    //
    // 现在改成"选中态立即、内容晚一拍"的手动滑动：方向由这次点击自己算，
    // 旧内容先退、新内容再进，和 B站榜共用 `SlideSwitchMetrics` / `Tokens.Motion.pageOut/pageIn`。
    /// 屏幕上**正在显示**的那一份（比选中态晚 `holdSeconds` 换）
    @State private var shownSource: Source = .kuwo
    @State private var shownSort: KuwoPlaylist.Sort = .hot
    /// 内容横向偏移
    @State private var slideX: CGFloat = 0
    /// 内容透明度：换内容的缝隙由它盖住，不做"整块空白"
    @State private var contentOpacity: Double = 1
    /// 连点只认最后一次
    @State private var slideToken = 0

    private var items: [KuwoPlaylist.Summary] {
        shownSort == .hot ? feed.hot : feed.latest
    }

    private var state: SquareFeed.LoadState {
        shownSort == .hot ? feed.hotState : feed.latestState
    }

    private var hasMore: Bool {
        shownSort == .hot ? feed.hotHasMore : feed.latestHasMore
    }

    private var loadingMore: Bool {
        shownSort == .hot ? feed.loadingMoreHot : feed.loadingMoreLatest
    }

    private var total: Int {
        switch shownSource {
        case .kuwo: return shownSort == .hot ? feed.hotTotal : feed.latestTotal
        case .netease: return discoverFeed.neteasePlaylists.count
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Tokens.Spacing.m) {
                sourceChips
                // 2026-12-10（17:44 录屏）：这一行在网易名下没有内容，原来切过去会**整行消失**，
                // 下面卡片墙跟着往上跳 40pt —— 一边横滑一边纵向抽一下，就是"切换不对"的一半来源。
                // 现在它永远占着位置，只跟着**实际显示的内容**淡入淡出（`shownSource` 与内容同步变），
                // 所以不会出现"标签已经说网易、卡片还是酷我"的那一拍。
                chips
                    .opacity(shownSource == .kuwo ? 1 : 0)
                    .allowsHitTesting(source == .kuwo)
                    .animation(reduceMotion ? nil : Tokens.Motion.pageIn, value: shownSource)
                // 老板 2026-12-10（16:44）：切「酷我/网易」「热门/最新」要**滑动**切换，不要渐变。
                // 位移/透明度由 `slide(to:sort:)` 驱动（见上面的说明：不能用 `.transition`）。
                content
                    .offset(x: slideX)
                    .opacity(contentOpacity)
                MiniPlayerSpacer()
            }
            .padding(.top, Tokens.Spacing.xs)
            .readableWidth()
        }
        .scrollIndicators(.hidden)
        .background(Tokens.Palette.paper.ignoresSafeArea())
        .navigationTitle("歌单广场")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            switch source {
            case .kuwo: await feed.refresh(sort)
            case .netease: await discoverFeed.refreshNeteasePlaylists()
            }
        }
        .task {
            LaunchBreadcrumbs.markPage("歌单广场")
            reportSourceFact()
            await feed.loadIfNeeded()
            await feed.loadLatestIfNeeded()
            await discoverFeed.loadNeteasePlaylistsIfNeeded()
        }
        .onChange(of: source) { _, newValue in
            reportSourceFact()
            // 网易那份是当天缓存（`DiscoverFeed`），切过去时只"确保有数据"，
            // 不每次都打网络；要最新就下拉刷新。
            if newValue == .netease {
                Task { await discoverFeed.loadNeteasePlaylistsIfNeeded() }
            }
        }
        .onChange(of: sort) { _, _ in reportSourceFact() }
    }

    /// 把"现在看的是哪一家 / 哪一档"写进现场快照（崩了之后能立刻知道当时停在哪个组合）
    private func reportSourceFact() {
        LaunchBreadcrumbs.setFact("来源",
                                  source == .kuwo ? "酷我/\(sort.title)" : "网易/全部")
    }

    // MARK: 来源（酷我 / 网易）

    // 第六十七轮（老板："酷我和网易切换要居中……做成类似关注/推荐那样的切换形式，
    // 只不过需要在中间加个 | ，UI 样式美化一下，切换动画不变"）：
    // 改成纯文字标签 + 选中短下划线 + 中间细竖线，整排**居中**。
    private var sourceChips: some View {
        // 切换后的动作统一挂在 `body` 的 `.onChange(of: source)` 上（这里再挂一份会触发两次）
        //
        // 2026-12-10（老板 17:15）：滑动方向要跟着"往前走/往回走"变——
        // 酷我→网易 = 新的从右边进来；网易→酷我 = 新的从左边进来。
        // 2026-12-10（17:44 录屏）：方向本身没错，错在"旧内容退场的方向"是上一次的
        // （`.transition` 的 removal 读的是旧视图的旧值），所以这里改成显式调 `slide(to:sort:)`。
        TextSegmentedTabs(options: Source.allCases,
                          title: { $0.title },
                          selection: Binding(
                            get: { source },
                            set: { newValue in
                                guard newValue != source else { return }
                                slide(to: newValue, sort: sort)
                            }))
            .padding(.horizontal, Tokens.Spacing.pageMargin)
    }

    // MARK: 筛选

    private var chips: some View {
        HStack(spacing: Tokens.Spacing.xs) {
            ForEach(KuwoPlaylist.Sort.allCases) { option in
                FilterPill(title: option.title, isSelected: sort == option) {
                    guard sort != option else { return }
                    // 同来源切换：往前（热门→最新）新的从右边进，往回则相反
                    slide(to: source, sort: option)
                    Task {
                        if option == .new { await feed.loadLatestIfNeeded() }
                    }
                }
            }
            Spacer(minLength: 0)
            if total > 0 {
                Text("\(total) 张")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
    }

    // MARK: 切页滑动

    /// 换「来源 / 排序」，并把这一次的滑动放完。
    ///
    /// 顺序是固定的三步（B站榜 `switchKind` 同一套）：
    /// ① 选中态**立刻**变（下划线/胶囊先动，手指才有反馈）
    /// ② 旧内容往"来的反方向"退走并淡出
    /// ③ 换内容、从另一侧滑回来
    ///
    /// 方向只由**这一次点击**决定（`dir` 现算），不存"上一次的方向"——
    /// 存下来的那个值正是上一版反向切换出错的原因。
    private func slide(to newSource: Source, sort newSort: KuwoPlaylist.Sort) {
        let oldSourceIndex = Source.allCases.firstIndex(of: shownSource) ?? 0
        let newSourceIndex = Source.allCases.firstIndex(of: newSource) ?? 0
        let oldSortIndex = KuwoPlaylist.Sort.allCases.firstIndex(of: shownSort) ?? 0
        let newSortIndex = KuwoPlaylist.Sort.allCases.firstIndex(of: newSort) ?? 0
        // 换了来源就看来源的顺序；只换排序就看排序的顺序
        let forward = newSource != shownSource
            ? newSourceIndex >= oldSourceIndex
            : newSortIndex >= oldSortIndex
        let dir: CGFloat = forward ? 1 : -1

        source = newSource
        sort = newSort
        slideToken += 1
        let token = slideToken

        // ① 旧的退走
        withAnimation(reduceMotion ? .easeOut(duration: 0.1) : Tokens.Motion.pageOut) {
            slideX = -dir * SlideSwitchMetrics.pageShift
            contentOpacity = 0
        }
        Task { @MainActor in
            if !reduceMotion {
                try? await Task.sleep(nanoseconds: UInt64(SlideSwitchMetrics.holdSeconds * 1_000_000_000))
            }
            guard token == slideToken else { return }
            // ② 换内容，放到反侧（此刻旧的已经透明，看不到这次瞬移）
            slideX = dir * SlideSwitchMetrics.pageShift
            contentOpacity = 0
            shownSource = newSource
            shownSort = newSort
            // ③ 新的滑进来
            withAnimation(reduceMotion ? .easeOut(duration: 0.1) : Tokens.Motion.pageIn) {
                slideX = 0
                contentOpacity = 1
            }
        }
    }

    // MARK: 内容

    @ViewBuilder
    private var content: some View {
        switch shownSource {
        case .kuwo: kuwoContent
        case .netease: neteaseContent
        }
    }

    @ViewBuilder
    private var kuwoContent: some View {
        if items.isEmpty {
            if state == .failed {
                EmptyStateView(title: "歌单广场暂时取不到",
                               systemImage: "music.note.list",
                               description: "换个网络或稍后再试",
                               actionTitle: "重试") {
                    Task { await feed.refresh(sort) }
                }
                .padding(.top, Tokens.Spacing.xl)
            } else {
                skeleton
            }
        } else {
            grid
            footer
        }
    }

    /// 网易歌单（30 张，当天只拉一次）。网易没有「热门 / 最新」两档，所以不显示那一排筛选。
    @ViewBuilder
    private var neteaseContent: some View {
        if discoverFeed.neteasePlaylists.isEmpty {
            if discoverFeed.neteasePlaylistState == .failed {
                EmptyStateView(title: "网易歌单暂时取不到",
                               systemImage: "music.note.list",
                               description: discoverFeed.neteasePlaylistFailure ?? "换个网络或稍后再试",
                               actionTitle: "重试") {
                    Task { await discoverFeed.refreshNeteasePlaylists() }
                }
                .padding(.top, Tokens.Spacing.xl)
            } else {
                skeleton
            }
        } else {
            LazyVGrid(columns: columns, spacing: Tokens.Spacing.l) {
                ForEach(discoverFeed.neteasePlaylists, id: \.id) { brief in
                    NavigationLink {
                        NeteasePlaylistView(playlistID: brief.id, fallbackTitle: brief.name)
                    } label: {
                        NeteasePlaylistGridCard(brief: brief)
                    }
                    .buttonStyle(.pressSubtle)
                }
            }
            .padding(.horizontal, Tokens.Spacing.pageMargin)
        }
    }

    /// 老板 2026-12-09：「现在是一行 2 个歌单……太大了，变成一行 3 个」。
    /// 与「歌手大全」同款三列；卡片变窄后标题/副行各降一档字号（见两张 GridCard）。
    private var columns: [GridItem] {
        [GridItem(.flexible(), spacing: Tokens.Spacing.m),
         GridItem(.flexible(), spacing: Tokens.Spacing.m),
         GridItem(.flexible())]
    }

    private var grid: some View {
        LazyVGrid(columns: columns, spacing: Tokens.Spacing.l) {
            ForEach(items) { item in
                NavigationLink {
                    PlaylistDetailView(summary: item)
                } label: {
                    PlaylistGridCard(summary: item)
                }
                .buttonStyle(.pressSubtle)
                .onAppear {
                    // 滚到最后一个时取下一页（不打断滚动，失败就停在这）
                    // 用 `shownSort`：屏幕上这一列是哪一份，就翻哪一份
                    if item.id == items.last?.id {
                        Task { await feed.loadMore(shownSort) }
                    }
                }
            }
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
    }

    private var skeleton: some View {
        LazyVGrid(columns: columns, spacing: Tokens.Spacing.l) {
            // 3 列 → 骨架也给 9 格（正好铺满三行），空态观感与真数据一致
            ForEach(0..<9, id: \.self) { _ in
                RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
                    .fill(Color.primary.opacity(0.06))
                    .aspectRatio(1, contentMode: .fit)
            }
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var footer: some View {
        if loadingMore {
            HStack {
                Spacer()
                ProgressView().scaleEffect(0.8)
                Spacer()
            }
            .padding(.vertical, Tokens.Spacing.s)
        } else if !hasMore, items.count > 0 {
            Text("没有更多了")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Tokens.Spacing.s)
        }
    }
}
