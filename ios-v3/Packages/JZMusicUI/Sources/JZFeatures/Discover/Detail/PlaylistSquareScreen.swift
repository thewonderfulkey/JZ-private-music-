import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 歌单广场整页（S1-9）：热门/最新 chips（真实排序参数，无曲风筛选）+ 3 列封面墙 + 30/页滚动到底自动加载；
/// 点卡 → `PlaylistDetailScreen(summary:...)`；下拉刷新当前排序；失败/空态 + 重试；到底 `DiscoverCopy.squareEnd`。
@MainActor
public struct PlaylistSquareScreen: View {
    @State private var model: PlaylistSquareModel
    private let repository: any DiscoverRepositoryProtocol
    private let player: PlayerModel
    private let favorites: FavoriteModel

    public init(repository: any DiscoverRepositoryProtocol,
                player: PlayerModel,
                favorites: FavoriteModel) {
        _model = State(initialValue: PlaylistSquareModel(repository: repository))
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

    // MARK: - 固定 header（标题 + 元信息 + 热门/最新 chips + 刷新失败提示）

    private var header: some View {
        VStack(spacing: Spacing.s) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                Text(DiscoverCopy.playlistSquareTitle)
                    .font(Typography.title)
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier("screen.square")
                Spacer(minLength: Spacing.s)
                Text(metaText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier("discover.list.count")
            }
            HStack(spacing: Spacing.s) {
                ForEach(PlaylistSquareSort.allCases, id: \.rawValue) { sort in
                    DiscoverSelectableChip(title: sort.title,
                                           identifier: "discover.square.sort.\(sort.rawValue)",
                                           isSelected: model.sort == sort) {
                        Task { await model.selectSort(sort) }
                    }
                }
                Spacer(minLength: 0)
            }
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

    /// 加载/失败时只写真实来源；拿到结果后写「N 张 · 酷我歌单」。
    private var metaText: String {
        model.hasLoaded ? DiscoverCopy.squareMeta(model.total) : DiscoverCopy.squareSource
    }

    // MARK: - 内容：骨架 / 失败 / 空态 / 3 列网格

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ScrollView {
                DiscoverGridSkeleton(style: .cover)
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
                squareGrid
                footer
            }
            .padding(.vertical, Spacing.s)
        }
        .refreshable { await model.refresh() }
        .background(Palette.background)
    }

    /// 拆成独立属性/函数：单表达式过大时 Swift 类型检查会超时（CI ipa 首编译实测）。
    private var squareGrid: some View {
        LazyVGrid(columns: DiscoverGridLayout.columns, spacing: Spacing.m) {
            ForEach(model.items) { item in
                squareLink(item)
            }
        }
        .padding(.horizontal, Spacing.l)
    }

    private func squareLink(_ item: PlaylistSummary) -> some View {
        NavigationLink {
            PlaylistDetailScreen(summary: item,
                                 repository: repository,
                                 player: player,
                                 favorites: favorites)
        } label: {
            PlaylistSquareCard(item: item)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(PlaylistSquareCard.accessibilityLabel(for: item))
        .accessibilityIdentifier("discover.square.card")
    }

    private var footer: some View {
        DiscoverLoadMoreFooter(
            failureText: model.loadMoreFailure.map(FailureCopy.message(for:)),
            isLoadingMore: model.isLoadingMore,
            hasMore: model.hasMore,
            endText: model.hasMore ? nil : DiscoverCopy.squareEnd,
            endIdentifier: "discover.square.end",
            onMore: { Task { await model.loadMore() } },
            onRetry: { Task { await model.retryLoadMore() } }
        )
    }
}
