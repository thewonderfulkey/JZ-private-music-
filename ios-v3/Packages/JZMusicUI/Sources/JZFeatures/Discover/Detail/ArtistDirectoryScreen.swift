import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 歌手大全整页（S1-11）：7 分类 chips + 热门/A–Z 字母条（真实传 category/prefix，切筛选重置分页）
/// + 三列头像墙（88 头像 + 名字 + 粉丝）+ 30/页自动加载；点歌手 → `ArtistDetailScreen(artist:...)`；
/// 下拉刷新；失败/空态 + 重试；到底 `DiscoverCopy.artistsEnd`；不造假筛选/无搜索歌手占位。
@MainActor
public struct ArtistDirectoryScreen: View {
    @State private var model: ArtistDirectoryModel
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
            categoryChips
            letterChips
            if let notice = model.notice {
                DiscoverListNoticeRow(message: notice, showsRetry: true) {
                    Task { await model.refresh() }
                }
            }
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .background(Palette.background)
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
    private var metaText: String {
        model.hasLoaded ? DiscoverCopy.artistCount(model.total) : DiscoverCopy.artistsSource
    }

    // MARK: - 内容：骨架 / 失败 / 空态 / 3 列头像墙

    @ViewBuilder
    private var content: some View {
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

    private func artistLink(_ artist: ArtistSummary) -> some View {
        NavigationLink {
            ArtistDetailScreen(artist: artist,
                               repository: repository,
                               player: player,
                               favorites: favorites)
        } label: {
            ArtistDirectoryCard(artist: artist)
        }
        .buttonStyle(.jzPressSubtle)
        .accessibilityLabel(ArtistDirectoryCard.accessibilityLabel(for: artist))
        .accessibilityIdentifier("discover.artists.card")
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
