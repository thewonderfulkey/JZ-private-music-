import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 歌手大全整页（S1-11 + M8-10 T6）：顶部模糊搜索框（名字/别名/拼音片段，仓库统一评分）+ 7 分类 chips
/// + 热门/A–Z 字母条（真实传 category/prefix，切筛选重置分页）+ 三列头像墙（88 头像 + 名字 + 粉丝）
/// + 30/页自动加载；点歌手 → `ArtistDetailScreen(artist:...)`；搜索空/失败/加载三态；下拉刷新；
/// 失败/空态 + 重试；到底 `DiscoverCopy.artistsEnd`；清空搜索恢复分类/字母列表。
@MainActor
public struct ArtistDirectoryScreen: View {
    @State private var model: ArtistDirectoryModel
    @State private var searchText = ""
    private let repository: any DiscoverRepositoryProtocol
    private let player: PlayerModel
    private let favorites: FavoriteModel

    public init(repository: any DiscoverRepositoryProtocol,
                player: PlayerModel,
                favorites: FavoriteModel) {
        _model = State(initialValue: ArtistDirectoryModel(repository: repository))
        self.repository = repository
        self.player = player
        self.favorites = favorites
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.start() }
    }

    // MARK: - 固定 header（标题 + 总数 meta + 分类 chips + 字母条 + 刷新失败提示）

    private var header: some View {
        VStack(spacing: Spacing.s) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                Text(DiscoverCopy.artistsTitle)
                    .font(Typography.title)
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier("screen.artists")
                Spacer(minLength: Spacing.s)
                Text(metaText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier("discover.list.count")
            }
            searchField
            if !model.isSearching {
                categoryChips
                letterChips
            }
            if let notice = model.notice, !model.isSearching {
                DiscoverListNoticeRow(message: notice, showsRetry: true) {
                    Task { await model.refresh() }
                }
            }
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .background(Palette.background)
    }

    // MARK: - M8-10 T6 模糊搜索框

    private var searchField: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            TextField(DiscoverCopy.artistSearchPlaceholder, text: $searchText)
                .font(Typography.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onChange(of: searchText) { _, value in
                    model.search(value)
                }
                .accessibilityIdentifier("discover.artists.search")
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                    model.clearSearch()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Palette.secondaryText)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.jzPress)
                .accessibilityLabel("清空搜索")
                .accessibilityIdentifier("discover.artists.search.clear")
            }
        }
        .padding(.horizontal, Spacing.m)
        .frame(minHeight: 44)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.row)
                .strokeBorder(Palette.primaryText.opacity(0.08), lineWidth: 0.5)
        }
    }

    private var categoryChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.s) {
                ForEach(DiscoverArtistDirectory.categories) { category in
                    DiscoverSelectableChip(title: category.title,
                                           identifier: "discover.artists.category.\(category.id)",
                                           isSelected: model.categoryID == category.id) {
                        Task { await model.selectCategory(category.id) }
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        // 先声明为「容器元素」再挂 id：否则 SwiftUI 会把容器 id 继承给每个 chip，盖掉 chip 自己的标识。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("discover.artists.categories")
    }

    private var letterChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.xs) {
                ForEach(DiscoverArtistDirectory.letters, id: \.self) { value in
                    DiscoverSelectableChip(title: value,
                                           identifier: letterIdentifier(value),
                                           isSelected: model.letter == value) {
                        Task { await model.selectLetter(value) }
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        // 同上：容器 id 只挂在容器元素上，chip 的 `discover.artists.letter.<hot|A..Z>` 保持独立可点。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("discover.artists.letters")
    }

    private func letterIdentifier(_ value: String) -> String {
        if value == DiscoverArtistDirectory.hotLetter {
            return "discover.artists.letter.hot"
        }
        return "discover.artists.letter.\(value)"
    }

    /// 加载/失败时只写真实来源；拿到结果后只写真实总数（不写「按粉丝排序」，D8）。
    /// 搜索态显示搜索命中数（空结果交给内容区空态）。
    private var metaText: String {
        if model.isSearching {
            switch model.searchPhase {
            case .loading: return "正在找…"
            case .ready: return DiscoverCopy.artistSearchCount(model.searchResults.count)
            case .empty, .failed: return DiscoverCopy.artistsTitle
            }
        }
        return model.hasLoaded ? DiscoverCopy.artistCount(model.total) : DiscoverCopy.artistsSource
    }

    // MARK: - 内容：搜索态 / 骨架 / 失败 / 空态 / 3 列头像墙

    @ViewBuilder
    private var content: some View {
        if model.isSearching {
            searchContent
        } else {
            directoryContent
        }
    }

    @ViewBuilder
    private var directoryContent: some View {
        switch model.phase {
        case .loading:
            ScrollView {
                DiscoverGridSkeleton(style: .avatar)
            }
            .background(Palette.background)
        case .failed(let failure):
            DiscoverListFailureView(reason: FailureCopy.message(for: failure)) {
                Task { await model.retry() }
            }
        case .empty:
            DiscoverListFailureView(reason: FailureCopy.discoverEmpty, symbol: "tray") {
                Task { await model.retry() }
            }
        case .ready:
            grid
        }
    }

    @ViewBuilder
    private var searchContent: some View {
        switch model.searchPhase {
        case .loading:
            ScrollView {
                DiscoverGridSkeleton(style: .avatar)
            }
            .background(Palette.background)
        case .failed(let failure):
            DiscoverListFailureView(reason: FailureCopy.message(for: failure),
                                    identifierPrefix: "discover.artists.search") {
                model.retrySearch()
            }
        case .empty:
            searchEmpty
        case .ready:
            searchGrid
        }
    }

    private var searchEmpty: some View {
        VStack(spacing: Spacing.m) {
            Image(systemName: "person.crop.circle.badge.questionmark")
                .font(Typography.largeSymbol)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            Text(DiscoverCopy.artistSearchEmpty)
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("discover.artists.search.empty")
            Text(DiscoverCopy.artistSearchHint)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Spacing.l)
            Button {
                searchText = ""
                model.clearSearch()
            } label: {
                Text("清空搜索")
                    .font(Typography.body.weight(.semibold))
                    .foregroundStyle(Palette.onAccent)
                    .padding(.horizontal, Spacing.l)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(Palette.accentFill))
                    .contentShape(Capsule())
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("discover.artists.search.empty.clear")
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var searchGrid: some View {
        ScrollView {
            LazyVGrid(columns: DiscoverGridLayout.columns, spacing: Spacing.m) {
                ForEach(model.searchResults) { artist in
                    artistLink(artist,
                               identifier: "discover.artists.search.card",
                               subtitle: searchSubtitle(for: artist))
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.s)
        }
        .background(Palette.background)
    }

    /// 搜索档案接口不返回粉丝数（旧版口径）：别名优先，其次曲数，再次「歌手」；绝不显示「0 粉丝」。
    private func searchSubtitle(for artist: ArtistSummary) -> String {
        if let alias = artist.alias, !alias.isEmpty { return alias }
        if artist.songCount > 0 { return "\(artist.songCount) 首" }
        return "歌手"
    }

    private var grid: some View {
        ScrollView {
            LazyVStack(spacing: Spacing.m) {
                artistGrid
                footer
            }
            .padding(.vertical, Spacing.s)
        }
        .refreshable { await model.refresh() }
        .background(Palette.background)
    }

    /// 拆成独立属性/函数：单表达式过大时 Swift 类型检查会超时（CI ipa 首编译实测）。
    private var artistGrid: some View {
        LazyVGrid(columns: DiscoverGridLayout.columns, spacing: Spacing.m) {
            ForEach(model.items) { artist in
                artistLink(artist)
            }
        }
        .padding(.horizontal, Spacing.l)
    }

    private func artistLink(_ artist: ArtistSummary,
                            identifier: String = "discover.artists.card",
                            subtitle: String? = nil) -> some View {
        NavigationLink {
            ArtistDetailScreen(artist: artist,
                               repository: repository,
                               player: player,
                               favorites: favorites)
        } label: {
            ArtistDirectoryCard(artist: artist, subtitle: subtitle)
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel(ArtistDirectoryCard.accessibilityLabel(for: artist, subtitle: subtitle))
        .accessibilityIdentifier(identifier)
    }

    private var footer: some View {
        DiscoverLoadMoreFooter(
            failureText: model.loadMoreFailure.map(FailureCopy.message(for:)),
            isLoadingMore: model.isLoadingMore,
            hasMore: model.hasMore,
            endText: model.hasMore ? nil : DiscoverCopy.artistsEnd,
            endIdentifier: "discover.artists.end",
            onMore: { Task { await model.loadMore() } },
            onRetry: { Task { await model.retryLoadMore() } }
        )
    }
}
