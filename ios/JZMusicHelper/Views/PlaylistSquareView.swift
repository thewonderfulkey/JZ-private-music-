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

    /// 广场来源：酷我（`SquareFeed`）/ 网易（`DiscoverFeed.neteasePlaylists`）
    private enum Source: String, CaseIterable, Identifiable {
        case kuwo
        case netease

        var id: String { rawValue }
        var title: String { self == .kuwo ? "酷我" : "网易" }
    }

    @State private var source: Source = .kuwo
    @State private var sort: KuwoPlaylist.Sort = .hot

    private var items: [KuwoPlaylist.Summary] {
        sort == .hot ? feed.hot : feed.latest
    }

    private var state: SquareFeed.LoadState {
        sort == .hot ? feed.hotState : feed.latestState
    }

    private var hasMore: Bool {
        sort == .hot ? feed.hotHasMore : feed.latestHasMore
    }

    private var loadingMore: Bool {
        sort == .hot ? feed.loadingMoreHot : feed.loadingMoreLatest
    }

    private var total: Int {
        switch source {
        case .kuwo: return sort == .hot ? feed.hotTotal : feed.latestTotal
        case .netease: return discoverFeed.neteasePlaylists.count
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Tokens.Spacing.m) {
                sourceChips
                if source == .kuwo {
                    chips
                }
                content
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
            await feed.loadIfNeeded()
            await feed.loadLatestIfNeeded()
            await discoverFeed.loadNeteasePlaylistsIfNeeded()
        }
    }

    // MARK: 来源（酷我 / 网易）

    // 第六十六轮（老板："这按钮太丑了，可以做成 酷我 | 网易 这样滑动的 UI 切换模式吗，
    // 羽化一下边缘，柔化一下切换动画"）：两个来源改用**一个**分段滑块（`SlidingSegmentedControl`），
    // 和下面那排「热门 / 最新」筛选胶囊区分开——前者是"换一家内容"，后者是"排序"。
    private var sourceChips: some View {
        SlidingSegmentedControl(options: Source.allCases,
                                title: { $0.title },
                                selection: $source)
            .padding(.horizontal, Tokens.Spacing.pageMargin)
            .onChange(of: source) { _, newValue in
                // 网易那份是当天缓存（`DiscoverFeed`），切过去时只"确保有数据"，
                // 不每次都打网络；要最新就下拉刷新。
                if newValue == .netease {
                    Task { await discoverFeed.loadNeteasePlaylistsIfNeeded() }
                }
            }
    }

    // MARK: 筛选

    private var chips: some View {
        HStack(spacing: Tokens.Spacing.xs) {
            ForEach(KuwoPlaylist.Sort.allCases) { option in
                FilterPill(title: option.title, isSelected: sort == option) {
                    guard sort != option else { return }
                    sort = option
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

    // MARK: 内容

    @ViewBuilder
    private var content: some View {
        switch source {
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

    private var columns: [GridItem] {
        [GridItem(.flexible(), spacing: Tokens.Spacing.m),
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
                    if item.id == items.last?.id {
                        Task { await feed.loadMore(sort) }
                    }
                }
            }
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
    }

    private var skeleton: some View {
        LazyVGrid(columns: columns, spacing: Tokens.Spacing.l) {
            ForEach(0..<6, id: \.self) { _ in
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
