import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 歌单广场整页（S1-9 + S2 来源切换）：
/// - 三条独立数据 lane：酷我热门、酷我最新（各一个 `PlaylistSquareModel`）、网易；进页并发预加载，
///   切 lane 不清空其他 lane；
/// - 来源文字分段 tab「酷我 / 网易」（`discover.square.source.kuwo/netease`，旧版 `TextSegmentedTabs`）；
/// - 酷我：热门/最新分段控件（M8-10 T2，真实排序参数）+ 3 列封面墙 + 30/页滚动到底自动加载 + 到底「没有更多了」；
/// - 网易：隐藏排序（旧版一致，不渲染）+ 100/页 3 列卡 + 服务端 total 自动翻页 + 页尾「已显示 X / 总数」→
///   「已显示全部 N 张 · 网易歌单」+ 失败重试；点卡进网易歌单详情；
/// - 请求目的地（chips、排序 pill）与已呈现目的地（内容身份、转场、meta、notice、刷新）分离：
///   只有目标 lane 已落地（ready/empty/failed）才提交呈现并做一次方向滑动；`.loading` 永不成为转场目标，
///   目标加载中保留当前内容（不闪骨架）；
/// - 来源/排序切换按 lane 顺序做左右滑动 + 淡入（Reduce Motion 只淡入）；下拉刷新已呈现 lane；
///   切源保留各自已加载状态；失败/空/notice 文案只来自 `FailureCopy`。
@MainActor
public struct PlaylistSquareScreen: View {
    @State private var kuwoHot: PlaylistSquareModel
    @State private var kuwoNew: PlaylistSquareModel
    @State private var netease: NeteasePlaylistSquareModel
    @State private var requestedSource: PlaylistSquareSource = .kuwo
    @State private var requestedSort: PlaylistSquareSort = .hot
    @State private var presentedLane: PlaylistSquareLane = .kuwoHot
    @State private var slideForward = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let repository: any DiscoverRepositoryProtocol
    private let player: PlayerModel
    private let favorites: FavoriteModel

    public init(repository: any DiscoverRepositoryProtocol,
                player: PlayerModel,
                favorites: FavoriteModel) {
        _kuwoHot = State(initialValue: PlaylistSquareModel(repository: repository, sort: .hot))
        _kuwoNew = State(initialValue: PlaylistSquareModel(repository: repository, sort: .new))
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
                .id(contentIdentity)
                .transition(contentTransition)
        }
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .task { await preloadLanes() }
        .onChange(of: kuwoHot.phase) { _, _ in reconcilePresentedLane() }
        .onChange(of: kuwoNew.phase) { _, _ in reconcilePresentedLane() }
        .onChange(of: netease.phase) { _, _ in reconcilePresentedLane() }
    }

    // MARK: - 固定 header（标题 + 元信息 + 来源分段 tab + 酷我排序 pill + 刷新失败提示）

    private var header: some View {
        VStack(spacing: Spacing.s) {
            titleRow
            sourceTabs
            if requestedLane.isKuwo {
                sortPills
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

    private var sourceTabs: some View {
        DiscoverTextSegmentedTabs(options: PlaylistSquareSource.allCases,
                                  title: { $0.title },
                                  identifier: { $0.chipIdentifier },
                                  selection: Binding(
                                    get: { requestedSource },
                                    set: { selectSource($0) }
                                  ))
    }

    /// 酷我排序分段控件（热门/最新，M8-10 T2）：全宽等分、滑动选中底；请求目的地为网易时整行不渲染
    /// （不是 opacity 0/hitTesting false，UI 可断言不存在）。
    private var sortPills: some View {
        DiscoverSortSegmentedControl(selection: requestedSort,
                                     identifier: { "discover.square.sort.\($0.rawValue)" },
                                     onSelect: { selectSort($0) })
    }

    /// 加载/失败时只写真实来源；拿到结果后按已呈现来源写「N 张 · 酷我歌单」/「N 张 · 网易歌单」。
    /// 目标 lane 还在加载时，meta 继续跟随已呈现 lane，保证文字与屏幕内容一致。
    private var metaText: String {
        switch presentedLane {
        case .kuwoHot:
            return kuwoMeta(kuwoHot)
        case .kuwoNew:
            return kuwoMeta(kuwoNew)
        case .netease:
            let total = max(netease.total, netease.items.count)
            return netease.items.isEmpty
                ? DiscoverCopy.neteaseSquareMetaSuffix
                : DiscoverCopy.squareNeteaseMeta(total)
        }
    }

    private func kuwoMeta(_ model: PlaylistSquareModel) -> String {
        model.hasLoaded ? DiscoverCopy.squareMeta(model.total) : DiscoverCopy.squareSource
    }

    private var currentNotice: String? {
        switch presentedLane {
        case .kuwoHot: return kuwoHot.notice
        case .kuwoNew: return kuwoNew.notice
        case .netease: return netease.notice
        }
    }

    /// 请求目的地：chips 选中与排序 pill 只反映它；切源/切排序不改已呈现内容。
    private var requestedLane: PlaylistSquareLane {
        .requested(source: requestedSource, sort: requestedSort)
    }

    private func selectSource(_ next: PlaylistSquareSource) {
        guard next != requestedSource else { return }
        requestedSource = next
        reconcilePresentedLane()
    }

    private func selectSort(_ next: PlaylistSquareSort) {
        guard requestedSource == .kuwo, next != requestedSort else { return }
        requestedSort = next
        reconcilePresentedLane()
    }

    /// 只有请求的 lane 已落地（ready/empty/failed）才提交为已呈现并触发一次方向转场；
    /// `.loading` 绝不作为转场目标（目标加载中保留当前内容，不闪骨架）。
    private func reconcilePresentedLane() {
        let target = requestedLane
        guard target != presentedLane, isSettled(target) else { return }
        slideForward = target.order > presentedLane.order
        withAnimation(reduceMotion ? nil : pageSwapAnimation) {
            presentedLane = target
        }
    }

    private func isSettled(_ lane: PlaylistSquareLane) -> Bool {
        switch phase(for: lane) {
        case .loading: return false
        case .ready, .empty, .failed: return true
        }
    }

    private func phase(for lane: PlaylistSquareLane) -> DiscoverListPhase {
        switch lane {
        case .kuwoHot: return kuwoHot.phase
        case .kuwoNew: return kuwoNew.phase
        case .netease: return netease.phase
        }
    }

    /// 内容切换动画：旧版 `pageSwap` 等价（easeInOut 0.26，走 `MotionPolicies` 令牌）。
    private var pageSwapAnimation: Animation {
        .easeInOut(duration: MotionPolicies.stateChangeDuration)
    }

    /// 内容身份：只跟随已呈现 lane；只有提交时才改变并触发转场。
    private var contentIdentity: String {
        presentedLane.rawValue
    }

    /// 方向感知转场：向右选则新内容从右侧进、旧内容向左出；Reduce Motion 只做淡入淡出。
    private var contentTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .move(edge: slideForward ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: slideForward ? .leading : .trailing).combined(with: .opacity)
        )
    }

    /// 进页并发预加载三条 lane；是否已加载只看各 lane 的 phase（`start()` 幂等，返回不代表加载完成）。
    private func preloadLanes() async {
        async let hot: Void = kuwoHot.start()
        async let fresh: Void = kuwoNew.start()
        async let neteaseLoad: Void = netease.start()
        _ = await (hot, fresh, neteaseLoad)
    }

    private func refreshCurrent() async {
        switch presentedLane {
        case .kuwoHot: await kuwoHot.refresh()
        case .kuwoNew: await kuwoNew.refresh()
        case .netease: await netease.refresh()
        }
    }

    // MARK: - 内容（按来源）

    @ViewBuilder
    private var content: some View {
        switch presentedLane {
        case .kuwoHot:
            kuwoContent(kuwoHot)
        case .kuwoNew:
            kuwoContent(kuwoNew)
        case .netease:
            neteaseContent
        }
    }

    // MARK: - 酷我（S1 原逻辑；热门/最新各一条 lane）

    @ViewBuilder
    private func kuwoContent(_ model: PlaylistSquareModel) -> some View {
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
            kuwoReady(model)
        }
    }

    private func kuwoReady(_ model: PlaylistSquareModel) -> some View {
        ScrollView {
            LazyVStack(spacing: Spacing.m) {
                kuwoGrid(model)
                kuwoFooter(model)
            }
            .padding(.vertical, Spacing.s)
        }
        .refreshable { await model.refresh() }
        .background(Palette.background)
    }

    /// 拆成独立函数：单表达式过大时 Swift 类型检查会超时（CI ipa 首编译实测）。
    private func kuwoGrid(_ model: PlaylistSquareModel) -> some View {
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
        .buttonStyle(.jzPress)
        .accessibilityLabel(PlaylistSquareCard.accessibilityLabel(for: item))
        .accessibilityIdentifier("discover.square.card")
    }

    private func kuwoFooter(_ model: PlaylistSquareModel) -> some View {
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

    // MARK: - 网易（M8-10 T3：100/页 + 服务端 total 分页；无排序；页尾进度/到底）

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

    // MARK: - 网易分页页尾（M8-10 T3：100/页自动翻到底，显示已显示/总数）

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
        .buttonStyle(.jzPress)
        .accessibilityLabel(NeteasePlaylistGridCard.accessibilityLabel(for: item))
        .accessibilityIdentifier("discover.square.netease.card")
    }

    /// 网易来源底部：还有下一页时显示「已显示 X / 总数 张 · 网易歌单」+ 自动加载 spinner；
    /// 全部显示完显示「已显示全部 N 张 · 网易歌单」（N 来自接口真实 total，不再固定 30）。
    private var neteaseFooter: some View {
        let total = max(netease.total, netease.items.count)
        return DiscoverLoadMoreFooter(
            progressText: netease.hasMore
                ? DiscoverCopy.squareNeteaseProgress(shown: netease.items.count, total: total)
                : nil,
            progressIdentifier: "discover.square.netease.progress",
            failureText: netease.loadMoreFailure.map(FailureCopy.message(for:)),
            isLoadingMore: netease.isLoadingMore,
            hasMore: netease.hasMore,
            endText: netease.hasMore ? nil : DiscoverCopy.squareNeteaseShown(netease.items.count),
            endIdentifier: "discover.square.netease.end",
            onMore: { Task { await netease.loadMore() } },
            onRetry: { Task { await netease.retryLoadMore() } }
        )
    }
}
