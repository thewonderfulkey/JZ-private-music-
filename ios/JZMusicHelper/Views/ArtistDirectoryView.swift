import SwiftUI

// MARK: - 歌手大全整页（发现页「歌手大全 → 查看全部」）
//
// 分类 chips（全部 / 华语 / 欧美 / 组合 / 日韩男 / 日韩女 / 日韩组合）+ A–Z 字母条 + 三列头像墙。
//
// 一个必须先说清的实话：默认排序是**粉丝数**（接口就这样），不是字母序；点字母才是该字母下
// 按粉丝排。所以 meta 写「按粉丝排序」，不冒充 A-Z 全表。
//
// 2026-12-02（老板）：8,766 位歌手却没有搜索 → 顶部加搜索框。
// 搜索走的是**酷我搜歌反推歌手**（酷我没有可用的「按名字查歌手」接口，两条都实测判死，
// 证据在 `docs/ios/references/channels-and-evidence.md`）。所以搜出来的也是**酷我歌手 id**，
// 点进去复用同一个 `ArtistDetailView`——拿到的是完整曲库，不是搜到的那几十首。
struct ArtistDirectoryView: View {

    @Environment(ArtistFeed.self) private var feed

    /// 本页搜索（实时；300ms 防抖在 `ArtistFeed.search` 里，这里只管把字递进去）
    @State private var search = ListSearchState()

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Tokens.Spacing.m,
                       pinnedViews: [.sectionHeaders]) {
                Section {
                    if search.isFiltering {
                        searchMeta
                        searchContent
                    } else {
                        categoryChips
                        letterBar
                        meta
                        content
                    }
                    MiniPlayerSpacer()
                } header: {
                    searchField
                }
            }
            .padding(.top, Tokens.Spacing.xs)
            .readableWidth()
        }
        .scrollIndicators(.hidden)
        .background(Tokens.Palette.paper.ignoresSafeArea())
        .navigationTitle("歌手大全")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await feed.refresh() }
        .task { await feed.loadIfNeeded() }
        .onChange(of: search.typed) { _, value in
            feed.search(value)
        }
        // 这里**故意不写** `.onDisappear { search.clear() }`（其他列表页都写）：
        // 从搜索结果点进歌手页再返回时，onDisappear 也会触发——清掉的话搜索词和结果全没了，
        // 用户得重新搜一遍。本页是 NavigationStack 里的推入页，真正退出去时 @State 本来就会销毁。
    }

    // MARK: 搜索框（吸顶）

    private var searchField: some View {
        ListSearchField(state: $search, placeholder: "搜索歌手名字或拼音")
            .padding(.horizontal, Tokens.Spacing.pageMargin)
            .padding(.vertical, Tokens.Spacing.xs)
            .background(Tokens.Palette.paper)
    }

    private var searchMeta: some View {
        Text(searchMetaText)
            .font(.caption)
            .foregroundStyle(.tertiary)
            .padding(.horizontal, Tokens.Spacing.pageMargin)
    }

    private var searchMetaText: String {
        switch feed.searchState {
        case .loading:
            return "正在找…"
        case .loaded:
            return "找到 \(feed.searchResults.count) 位歌手 · 点进去是完整曲库"
        case .failed:
            return "这次没搜成"
        case .idle:
            return ""
        }
    }

    // MARK: 分类

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Spacing.xs) {
                ForEach(KuwoArtist.categories) { category in
                    FilterPill(title: category.title,
                               isSelected: feed.category == category.id && feed.prefix.isEmpty) {
                        Task { await feed.select(category: category.id, prefix: "") }
                    }
                }
            }
            .padding(.horizontal, Tokens.Spacing.pageMargin)
        }
    }

    // MARK: A–Z

    private var letterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Spacing.s) {
                ForEach(KuwoArtist.letters, id: \.self) { letter in
                    let prefix = letter == "热门" ? "" : letter
                    Button {
                        Task { await feed.select(category: feed.category, prefix: prefix) }
                    } label: {
                        Text(letter)
                            .font(.caption.weight(feed.prefix == prefix ? .bold : .regular))
                            .foregroundStyle(feed.prefix == prefix ? Color.primary : Color.secondary)
                            .padding(.bottom, 2)
                            .overlay(alignment: .bottom) {
                                Rectangle()
                                    .fill(feed.prefix == prefix ? Tokens.Palette.vermilion : .clear)
                                    .frame(height: 2)
                            }
                            .frame(minWidth: 20, minHeight: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.press)
                    .accessibilityAddTraits(feed.prefix == prefix ? .isSelected : [])
                }
            }
            .padding(.horizontal, Tokens.Spacing.pageMargin)
        }
    }

    private var meta: some View {
        Text("\(feed.total) 位 · 按粉丝排序")
            .font(.caption)
            .foregroundStyle(.tertiary)
            .padding(.horizontal, Tokens.Spacing.pageMargin)
    }

    // MARK: 内容

    @ViewBuilder
    private var content: some View {
        if feed.items.isEmpty {
            if feed.state == .failed {
                EmptyStateView(title: "歌手暂时取不到",
                               systemImage: "person.2",
                               description: "换个网络或稍后再试",
                               actionTitle: "重试") {
                    Task { await feed.refresh() }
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

    /// 搜索态的内容区：失败 / 加载中 / 没命中 / 头像墙，四种情况各说各的
    @ViewBuilder
    private var searchContent: some View {
        if feed.searchState == .failed {
            EmptyStateView(title: "搜索没成功",
                           systemImage: "wifi.exclamationmark",
                           description: "换个网络或稍后再试",
                           actionTitle: "重试") {
                feed.search(search.typed)
            }
            .padding(.top, Tokens.Spacing.l)
        } else if feed.searchState == .loading, feed.searchResults.isEmpty {
            skeleton
        } else if feed.searchResults.isEmpty {
            EmptyStateView(title: "没找到这位歌手",
                           systemImage: "person.crop.circle.badge.questionmark",
                           description: "试试全名、别名或拼音（如 jay）；也可以清空后用分类 / 字母找",
                           actionTitle: "清空搜索") {
                search.clear()
                feed.clearSearch()
            }
            .padding(.top, Tokens.Spacing.l)
        } else {
            searchGrid
        }
    }

    private var columns: [GridItem] {
        [GridItem(.flexible(), spacing: Tokens.Spacing.xs),
         GridItem(.flexible(), spacing: Tokens.Spacing.xs),
         GridItem(.flexible())]
    }

    private var grid: some View {
        LazyVGrid(columns: columns, spacing: Tokens.Spacing.m) {
            ForEach(feed.items) { artist in
                NavigationLink {
                    ArtistDetailView(artist: artist)
                } label: {
                    ArtistGridCell(artist: artist)
                }
                .buttonStyle(.pressSubtle)
                .onAppear {
                    if artist.id == feed.items.last?.id {
                        Task { await feed.loadMore() }
                    }
                }
            }
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
    }

    /// 搜索结果的头像墙。
    ///
    /// 2026-12-05：搜索改用歌手档案（`ft=artist`）后，**曲目数是真值**了，副标题优先用它
    /// （"642 首"），没有外文名也没有曲目数时才退回"歌手"。以前这里恒显示"歌手"，
    /// 就是因为搜歌反推拿不到 `musicNum`。
    private var searchGrid: some View {
        LazyVGrid(columns: columns, spacing: Tokens.Spacing.m) {
            ForEach(feed.searchResults) { artist in
                NavigationLink {
                    ArtistDetailView(artist: artist)
                } label: {
                    ArtistGridCell(artist: artist, subtitle: searchSubtitle(artist))
                }
                .buttonStyle(.pressSubtle)
            }
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
    }

    /// 搜索结果的副标题：外文名 > 曲目数 > "歌手"（外文名更像"这是谁"，曲目数更像"对不对"）
    private func searchSubtitle(_ artist: KuwoArtist.Artist) -> String {
        if !artist.alias.isEmpty { return artist.alias }
        if artist.songCount > 0 { return "\(artist.songCount) 首" }
        return "歌手"
    }

    private var skeleton: some View {
        LazyVGrid(columns: columns, spacing: Tokens.Spacing.m) {
            ForEach(0..<9, id: \.self) { _ in
                VStack(spacing: Tokens.Spacing.xs) {
                    Circle()
                        .fill(Color.primary.opacity(0.06))
                        .frame(width: 88, height: 88)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.primary.opacity(0.06))
                        .frame(width: 56, height: 10)
                }
            }
        }
        .padding(.horizontal, Tokens.Spacing.pageMargin)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var footer: some View {
        if feed.hasMore {
            // 滚动到底自动取下一页；这里只在"还没到底"时留一点高度，避免内容贴着迷你条
            Color.clear.frame(height: 1)
        }
    }
}
