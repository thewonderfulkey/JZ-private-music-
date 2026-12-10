import SwiftUI












struct ArtistDirectoryView: View {

    @Environment(ArtistFeed.self) private var feed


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



    }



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

            Color.clear.frame(height: 1)
        }
    }
}
