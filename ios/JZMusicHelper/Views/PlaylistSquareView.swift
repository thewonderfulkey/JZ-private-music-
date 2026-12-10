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

    // MARK: 切页（2026-12-10 18:10 录屏后回到 v2.4.214 的幅度，只修方向）
    //
    // 上一轮我把这里改成"先滑出 430pt、等 180ms、再滑入 430pt"。老板的反馈是
    // 「每一个切换幅度都太大了，上一版幅度刚好，只是从网易到酷我时网易的歌单消失方向反了」。
    // 量下来确实如此：滑出 0.18s + 空等 0.18s + 滑入 0.26s = 0.44s（上一版 0.26s），
    // 而且那 180ms 里内容是全透明的 —— 录屏 71s 那一帧就是：只剩"酷我/网易"和"1,757 张"，
    // 卡片墙整片空白。所以现在回到 `.transition(.move + .opacity)` 的**同步**过渡。
    //
    // 上一版唯一的问题是方向：`.transition` 的 removal 读的是**旧视图上一次 body 求值时**的配置，
    // 而 `slideForward` 是在这次点击里才改的 → 反向切换时旧的还按老方向退。
    // 解法见 `choose(source:sort:)`：**先改方向、下一拍再换内容**。
    /// 屏幕上**正在显示**的那一份（比选中态晚一拍换）
    @State private var shownSource: Source = .kuwo
    @State private var shownSort: KuwoPlaylist.Sort = .hot
    /// 这一次切页的方向：true = 新的从右边进（往前走），false = 从左边进（往回走）
    @State private var slideForward = true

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
                // 现在它永远占着位置，只跟着**实际显示的内容**淡入淡出。
                chips
                    .opacity(shownSource == .kuwo ? 1 : 0)
                    .allowsHitTesting(source == .kuwo)
                // 老板 2026-12-10（16:44 / 18:10）：切「酷我/网易」「热门/最新」要**滑动**换内容，
                // 幅度与 v2.4.214 一致（0.26s，旧的滑出与新的滑入同时进行）。
                // 方向由 `slideForward` 决定，它在 `choose(source:sort:)` 里**先于内容**更新。
                content
                    .id("\(shownSource.rawValue)-\(shownSort.rawValue)")
                    .transition(.asymmetric(
                        insertion: .move(edge: slideForward ? .trailing : .leading)
                            .combined(with: .opacity),
                        removal: .move(edge: slideForward ? .leading : .trailing)
                            .combined(with: .opacity)))
                MiniPlayerSpacer()
            }
            .padding(.top, Tokens.Spacing.xs)
            .readableWidth()
            .animation(reduceMotion ? nil : Tokens.Motion.pageSwap, value: shownSource)
            .animation(reduceMotion ? nil : Tokens.Motion.pageSwap, value: shownSort)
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
        // 切换动作统一走 `choose(source:sort:)`，不直接写 `source`
        // （那样旧内容会来不及拿到这次的方向，反向切换就退错边）。
        TextSegmentedTabs(options: Source.allCases,
                          title: { $0.title },
                          selection: Binding(
                            get: { source },
                            set: { newValue in
                                guard newValue != source else { return }
                                choose(source: newValue, sort: sort)
                            }))
            .padding(.horizontal, Tokens.Spacing.pageMargin)
    }

    // MARK: 筛选

    private var chips: some View {
        HStack(spacing: Tokens.Spacing.xs) {
            ForEach(KuwoPlaylist.Sort.allCases) { option in
                FilterPill(title: option.title, isSelected: sort == option) {
                    guard sort != option else { return }
                    choose(source: source, sort: option)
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

    // MARK: 切页

    /// 换「来源 / 排序」。
    ///
    /// 顺序是固定的三步，**第三步必须晚一拍**：
    /// ① 先定方向（`slideForward`，不带动画）——这一刻 body 会重算一次，旧内容虽然还在，
    ///    但它的 `.transition` 已经换成这次的方向；
    /// ② 选中态立刻变（下划线/胶囊先动，手指才有反馈）；
    /// ③ 下一拍才换内容 —— 这时旧视图带着**新方向**被移除，新的从反方向进来。
    ///
    /// 如果把 ①③ 塞进同一拍，`.transition` 的 removal 读到的还是上一次的方向，
    /// 反向切换（网易→酷我）就会变成"旧的往左退、新的也从左边进"，两片同向追尾。
    private func choose(source newSource: Source, sort newSort: KuwoPlaylist.Sort) {
        guard newSource != source || newSort != sort else { return }

        // 换了来源看来源的顺序；只换排序看排序的顺序
        let forward: Bool
        if newSource != shownSource {
            let old = Source.allCases.firstIndex(of: shownSource) ?? 0
            let new = Source.allCases.firstIndex(of: newSource) ?? 0
            forward = new >= old
        } else {
            let old = KuwoPlaylist.Sort.allCases.firstIndex(of: shownSort) ?? 0
            let new = KuwoPlaylist.Sort.allCases.firstIndex(of: newSort) ?? 0
            forward = new >= old
        }

        slideForward = forward
        source = newSource
        sort = newSort

        DispatchQueue.main.async {
            if reduceMotion {
                shownSource = newSource
                shownSort = newSort
            } else {
                withAnimation(Tokens.Motion.pageSwap) {
                    shownSource = newSource
                    shownSort = newSort
                }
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
