import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 歌单广场整页（S1-9 + S2 来源切换）：
/// - 来源 chips「酷我 / 网易」（`discover.square.source.kuwo/netease`）；
/// - 酷我：热门/最新 chips（真实排序参数，无曲风筛选）+ 3 列封面墙 + 30/页滚动到底自动加载 + 到底「没有更多了」；
/// - 网易：隐藏排序 chips（旧版一致，不渲染）+ 单页 30 张 3 列卡 + 诚实汇总「已显示 N 张 · 网易歌单」
///   （无分页、无「没有更多了」）+ 失败行/重试；点卡进网易歌单详情；
/// - 下拉刷新当前来源；切源保留各自已加载状态；失败/空/notice 文案只来自 `FailureCopy`。
@MainActor
public struct PlaylistSquareScreen: View {
    @State private var model: PlaylistSquareModel
    @State private var netease: NeteasePlaylistSquareModel
    @State private var source: PlaylistSquareSource = .kuwo
    private let repository: any DiscoverRepositoryProtocol
    private let player: PlayerModel
    private let favorites: FavoriteModel

    public init(repository: any DiscoverRepositoryProtocol,
                player: PlayerModel,
                favorites: FavoriteModel) {
        _model = State(initialValue: PlaylistSquareModel(repository: repository))
        _netease = State(initialValue: NeteasePlaylistSquareModel(repository: repository))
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

    // MARK: - 固定 header（标题 + 元信息 + 来源 chips + 酷我排序 chips + 刷新失败提示）

    private var header: some View {
        VStack(spacing: Spacing.s) {
            titleRow
            sourceChips
            if source == .kuwo {
                sortChips
            }
            if let notice = currentNotice {
                DiscoverListNoticeRow(message: notice, showsRetry: true) {
                    Task { await refreshCurrent() }
                }
            }
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .background(Palette.background)
    }

    private var titleRow: some View {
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
    }

    private var sourceChips: some View {
        HStack(spacing: Spacing.s) {
            ForEach(PlaylistSquareSource.allCases) { item in
                DiscoverSelectableChip(title: item.title,
                                       identifier: item.chipIdentifier,
                                       isSelected: source == item) {
                    selectSource(item)
                }
            }
            Spacer(minLength: 0)
        }
    }

    /// 酷我排序 chips（热门/最新）；网易来源时整行不渲染（不是 opacity 0/hitTesting false，UI 可断言不存在）。
    private var sortChips: some View {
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
    }

    /// 加载/失败时只写真实来源；拿到结果后按当前来源写「N 张 · 酷我歌单」/「N 张 · 网易歌单」。
    private var metaText: String {
        switch source {
        case .kuwo:
            return model.hasLoaded ? DiscoverCopy.squareMeta(model.total) : DiscoverCopy.squareSource
        case .netease:
            return netease.items.isEmpty
                ? DiscoverCopy.neteaseSquareMetaSuffix
                : DiscoverCopy.squareNeteaseMeta(netease.items.count)
        }
    }

    private var currentNotice: String? {
        switch source {
        case .kuwo: return model.notice
        case .netease: return netease.notice
        }
    }

    private func selectSource(_ next: PlaylistSquareSource) {
        guard next != source else { return }
        source = next
        if next == .netease {
            // started 幂等：首次切网易加载；再次切回保留已加载内容（状态保持）。
            Task { await netease.start() }
        }
    }

    private func refreshCurrent() async {
        switch source {
        case .kuwo: await model.refresh()
        case .netease: await netease.refresh()
        }
    }

    // MARK: - 内容（按来源）

    @ViewBuilder
    private var content: some View {
        switch source {
        case .kuwo:
            kuwoContent
        case .netease:
            neteaseContent
        }
    }

    // MARK: - 酷我（S1 原逻辑）

    @ViewBuilder
    private var kuwoContent: some View {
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
            kuwoReady
        }
    }

    private var kuwoReady: some View {
        ScrollView {
            LazyVStack(spacing: Spacing.m) {
                kuwoGrid
                kuwoFooter
            }
            .padding(.vertical, Spacing.s)
        }
        .refreshable { await model.refresh() }
        .background(Palette.background)
    }

    /// 拆成独立属性/函数：单表达式过大时 Swift 类型检查会超时（CI ipa 首编译实测）。
    private var kuwoGrid: some View {
        LazyVGrid(columns: DiscoverGridLayout.columns, spacing: Spacing.m) {
            ForEach(model.items) { item in
                kuwoLink(item)
            }
        }
        .padding(.horizontal, Spacing.l)
    }

    private func kuwoLink(_ item: PlaylistSummary) -> some View {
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

    private var kuwoFooter: some View {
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

    // MARK: - 网易（S2：单页 30 张；无排序/无分页；诚实汇总）

    @ViewBuilder
    private var neteaseContent: some View {
        switch netease.phase {
        case .loading:
            ScrollView {
                DiscoverGridSkeleton(style: .cover)
            }
            .background(Palette.background)
        case .failed(let failure):
            DiscoverListFailureView(reason: FailureCopy.message(for: failure)) {
                Task { await netease.retry() }
            }
        case .empty:
            DiscoverListFailureView(reason: FailureCopy.discoverEmpty, symbol: "tray") {
                Task { await netease.retry() }
            }
        case .ready:
            neteaseReady
        }
    }

    private var neteaseReady: some View {
        ScrollView {
            LazyVStack(spacing: Spacing.m) {
                neteaseGrid
                neteaseFooter
            }
            .padding(.vertical, Spacing.s)
        }
        .refreshable { await netease.refresh() }
        .background(Palette.background)
    }

    private var neteaseGrid: some View {
        LazyVGrid(columns: DiscoverGridLayout.columns, spacing: Spacing.m) {
            ForEach(netease.items) { item in
                neteaseLink(item)
            }
        }
        .padding(.horizontal, Spacing.l)
    }

    private func neteaseLink(_ item: PlaylistSummary) -> some View {
        NavigationLink {
            NeteasePlaylistDetailScreen(playlistID: item.id,
                                        fallbackName: item.name,
                                        fallbackCoverURL: item.coverURL,
                                        fallbackSongCount: item.songCount,
                                        fallbackCreator: item.creator,
                                        repository: repository,
                                        player: player,
                                        favorites: favorites)
        } label: {
            NeteasePlaylistGridCard(item: item)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(NeteasePlaylistGridCard.accessibilityLabel(for: item))
        .accessibilityIdentifier("discover.square.netease.card")
    }

    /// 网易来源底部：只声明已显示张数（接口无 total/不分页，不声称「没有更多了」）。
    private var neteaseFooter: some View {
        Text(DiscoverCopy.squareNeteaseShown(netease.items.count))
            .font(Typography.caption)
            .foregroundStyle(Palette.secondaryText)
            .frame(maxWidth: .infinity)
            .padding(.vertical, Spacing.m)
            .accessibilityIdentifier("discover.square.netease.end")
    }
}
