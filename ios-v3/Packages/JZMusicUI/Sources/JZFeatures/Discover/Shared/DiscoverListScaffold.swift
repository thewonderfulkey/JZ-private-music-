import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 发现页详情列表的共享骨架（酷我热歌整页 / 最新单曲整页 / 歌单详情 / 歌手页共用一套）：
/// 固定 header（hero + 播放全部/随机/定位 + 本页搜索 + 计数 + 提示）→ 内容（骨架 / 失败 / 空 / 无匹配 / 行列表）。
///
/// T54：`hero` 是 `(collapse) -> Hero` builder——列表滚动经共享 `HeaderScrollCollapseObserver`
/// → `HeaderScrollCollapseState`（240pt + ease-out，与下载页同一策略）只驱动 hero 连续收缩；
/// 播放全部/随机/定位、搜索框、计数与提示保持固定大小可用；`CollapsingHero` 是唯一读
/// `collapse` 的子视图，本骨架 body 与列表不随每帧滚动重算。
///
/// 约定：
/// - 输入框只在固定 header 里（`searchField` 是 header 的直接子视图，不进 List / 条件块 / Section header，G07）；
/// - 本页搜索只走 `DiscoverListFilter`（底层 `DiscoverListSearchPolicy`），不发请求；
/// - 点行 / 播放全部 / 随机全部走 `PlayerModel`（`play(from:tapped:origin:)` / `playAll` / `shuffleAll`），队列 = 当前可见列；
/// - 官方 rank 由 `ranks` 传入，搜索后仍显示原值（模型里按原始序号建映射）；
/// - 失败/空态文案只来自 `FailureCopy`，动作文案只来自 `DiscoverCopy`（G15）；
/// - `identifierPrefix` 默认 `"discover.list"`（S1 页面 identifier 逐字不变）；B 站整页传 `"discover.bili"`
///   → `discover.bili.search/playAll/shuffle/locate/count/noMatch/clearSearch/failure/retry/notice`；
/// - `rowTrailingText` / `rowAccessibilityLabel` 默认 nil（既有页面不变）：B 站整页用热度/含热度朗读。
/// - `usesVisibleOrdinalRanks`（M8-6 T6 导入歌单详情）：true 时行名次/朗读 rank = 当前可见列 index+1
///   （本页搜索后重排 1..N）；默认 false 用 `ranks` 官方映射（榜单搜索后仍显示官方原序）。
/// - `countText`（M8-6 T1/T6）：自定义计数行；返回 nil 则隐藏计数行。用于「header 已有总数不再重复」：
///   默认 nil = 原行为（`DiscoverCopy.listCount`）；榜单/歌单/歌手页仅在筛选时显示筛选后计数。
/// - `showsPlatformChip`（M8-6 T1）：B 站整页传 false（保留心形+热度，去「B站」平台胶囊）。
public typealias DiscoverListCountBuilder = (_ shown: Int, _ total: Int, _ isFiltering: Bool) -> String?

@MainActor
public struct DiscoverListScaffold<Hero: View>: View {
    private let hero: (CGFloat) -> Hero
    private let phase: DiscoverListPhase
    private let tracks: [DisplayedTrack]
    private let ranks: [TrackID: Int]
    private let notice: String?
    private let rowIdentifier: String
    private let favoriteIdentifier: String
    private let favorites: FavoriteModel
    private let player: PlayerModel
    private let origin: QueueOrigin
    private let identifierPrefix: String
    private let rowTrailingText: ((DisplayedTrack) -> String?)?
    private let rowAccessibilityLabel: ((DisplayedTrack, Int?) -> String?)?
    private let usesVisibleOrdinalRanks: Bool
    private let countText: DiscoverListCountBuilder?
    private let showsPlatformChip: Bool
    private let footer: AnyView?
    private let onRetry: () -> Void
    private let onRefresh: () async -> Void

    @State private var query = ""
    @State private var locator = JZListLocator()
    /// T54：列表滚动驱动的头部收缩状态（与下载页同一 `HeaderScrollCollapseState` 与策略）。
    /// 只有 `CollapsingHero` 读 `collapse`；本页 body 不读，列表/行不随每帧滚动重算。
    @State private var headerScroll = HeaderScrollCollapseState()

    public init(hero: @escaping (CGFloat) -> Hero,
                phase: DiscoverListPhase,
                tracks: [DisplayedTrack],
                ranks: [TrackID: Int] = [:],
                notice: String? = nil,
                rowIdentifier: String,
                favoriteIdentifier: String,
                favorites: FavoriteModel,
                player: PlayerModel,
                origin: QueueOrigin,
                identifierPrefix: String = "discover.list",
                showsPlatformChip: Bool = true,
                rowTrailingText: ((DisplayedTrack) -> String?)? = nil,
                rowAccessibilityLabel: ((DisplayedTrack, Int?) -> String?)? = nil,
                usesVisibleOrdinalRanks: Bool = false,
                countText: DiscoverListCountBuilder? = nil,
                footer: AnyView? = nil,
                onRetry: @escaping () -> Void,
                onRefresh: @escaping () async -> Void) {
        self.hero = hero
        self.phase = phase
        self.tracks = tracks
        self.ranks = ranks
        self.notice = notice
        self.rowIdentifier = rowIdentifier
        self.favoriteIdentifier = favoriteIdentifier
        self.favorites = favorites
        self.player = player
        self.origin = origin
        self.identifierPrefix = identifierPrefix
        self.rowTrailingText = rowTrailingText
        self.rowAccessibilityLabel = rowAccessibilityLabel
        self.usesVisibleOrdinalRanks = usesVisibleOrdinalRanks
        self.countText = countText
        self.showsPlatformChip = showsPlatformChip
        self.footer = footer
        self.onRetry = onRetry
        self.onRefresh = onRefresh
    }

    public var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                header(proxy: proxy)
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(Palette.background.ignoresSafeArea())
            // U53：定位失败 Toast 1.8s（旧版 SongLocator.flashToast；不再占 header 内联提示行）。
            .jzToast(locator.toast)
        }
    }

    // MARK: - 固定 header

    private func header(proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            CollapsingHero(state: headerScroll, builder: hero)
            actionRow(proxy: proxy)
            searchField
            countRow
            noticeRow
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .background(Palette.background)
    }

    private func actionRow(proxy: ScrollViewProxy) -> some View {
        HStack(spacing: Spacing.s) {
            DiscoverActionButton(title: DiscoverCopy.playAll,
                                 symbol: "play.fill",
                                 identifier: "\(identifierPrefix).playAll",
                                 style: .primary,
                                 isEnabled: !visible.isEmpty) {
                playAll()
            }
            DiscoverActionButton(title: DiscoverCopy.shuffle,
                                 symbol: "shuffle",
                                 identifier: "\(identifierPrefix).shuffle",
                                 style: .secondary,
                                 isEnabled: !visible.isEmpty) {
                shuffle()
            }
            Spacer(minLength: Spacing.s)
            DiscoverActionButton(title: DiscoverCopy.locate,
                                 symbol: "location.fill",
                                 identifier: "\(identifierPrefix).locate",
                                 style: .secondary) {
                locate(proxy: proxy)
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "magnifyingglass")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            TextField(DiscoverCopy.listSearchPlaceholder, text: $query)
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .accessibilityIdentifier("\(identifierPrefix).search")
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
    }

    /// 计数行（M8-6 T1）：默认沿用 `DiscoverCopy.listCount`；页面可传 `countText` 返回 nil 隐藏
    /// （header 已有总数时不再重复），仅在筛选时显示「筛选后 · 全部 N 首」。
    @ViewBuilder
    private var countRow: some View {
        if let text = countTextValue {
            HStack(spacing: Spacing.s) {
                Text(text)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier("\(identifierPrefix).count")
                Spacer(minLength: 0)
            }
            .frame(minHeight: Spacing.l)
        }
    }

    private var countTextValue: String? {
        if let countText {
            return countText(visible.count, tracks.count, isFiltering)
        }
        return DiscoverCopy.listCount(shown: visible.count, total: tracks.count)
    }

    private var isFiltering: Bool {
        !trimmedQuery.isEmpty
    }

    @ViewBuilder
    private var noticeRow: some View {
        if let notice {
            DiscoverListNoticeRow(message: notice,
                                  showsRetry: true,
                                  identifierPrefix: identifierPrefix) {
                onRetry()
            }
        }
    }

    // MARK: - 内容

    @ViewBuilder
    private var content: some View {
        switch phase {
        case .loading:
            loadingSkeleton
        case .failed(let failure):
            DiscoverListFailureView(reason: FailureCopy.message(for: failure),
                                    identifierPrefix: identifierPrefix) {
                onRetry()
            }
        case .empty:
            DiscoverListFailureView(reason: FailureCopy.discoverEmpty, symbol: "tray",
                                    identifierPrefix: identifierPrefix) {
                onRetry()
            }
        case .ready:
            if tracks.isEmpty {
                DiscoverListFailureView(reason: FailureCopy.discoverEmpty, symbol: "tray",
                                        identifierPrefix: identifierPrefix) {
                    onRetry()
                }
            } else if visible.isEmpty {
                noMatchView
            } else {
                songList(visible: visible)
            }
        }
    }

    private func songList(visible: [DisplayedTrack]) -> some View {
        List {
            ForEach(Array(visible.enumerated()), id: \.offset) { index, track in
                let displayRank = usesVisibleOrdinalRanks ? index + 1 : ranks[track.id]
                SongRow(track: track,
                        identifier: rowIdentifier,
                        isFavorite: favorites.isFavorite(track.id),
                        favoriteIdentifier: favoriteIdentifier,
                        onToggleFavorite: {
                            Task { await favorites.toggle(track) }
                        },
                        onTap: {
                            Task { await player.play(from: visible, tapped: track.id, origin: origin) }
                        },
                        rank: displayRank,
                        artworkURL: track.coverURL,
                        trailingText: rowTrailingText?(track),
                        accessibilityLabel: rowAccessibilityLabel?(track, displayRank),
                        showsPlatformChip: showsPlatformChip)
                    .jzLocatedFlash(active: locator.isHighlighted(track.id))
                    // 行契约双保险：List 行 inset 清零 + 隐藏分隔线（SongRow 内也设了一次，ScrollView 是 no-op）。
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .id(track.id.key)
            }
            if let footer {
                footer
            }
        }
        .listStyle(.plain)
        .jzListBackground()
        .refreshable { await onRefresh() }
        .modifier(HeaderScrollCollapseObserver { offset in
            headerScroll.update(offset: offset)
        })
    }

    private var loadingSkeleton: some View {
        List {
            ForEach(0..<DiscoverListMetrics.skeletonRowCount, id: \.self) { _ in
                HStack(spacing: Spacing.m) {
                    RoundedRectangle(cornerRadius: Radius.row)
                        .fill(skeletonFill)
                        .frame(width: DiscoverListMetrics.artworkSide,
                               height: DiscoverListMetrics.artworkSide)
                    VStack(alignment: .leading, spacing: Spacing.s) {
                        RoundedRectangle(cornerRadius: Spacing.xs)
                            .fill(skeletonFill)
                            .frame(height: DiscoverListMetrics.skeletonBarHeight)
                        RoundedRectangle(cornerRadius: Spacing.xs)
                            .fill(skeletonFill)
                            .frame(width: DiscoverListMetrics.skeletonSubtitleWidth,
                                   height: DiscoverListMetrics.skeletonBarThinHeight)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, Spacing.xs)
                .accessibilityHidden(true)
            }
        }
        .listStyle(.plain)
        .jzListBackground()
        .modifier(HeaderScrollCollapseObserver { offset in
            headerScroll.update(offset: offset)
        })
    }

    /// 骨架块填充：与 Home 骨架同一观感（secondaryText 16%），浅/深色都可见。
    private var skeletonFill: Color {
        Palette.secondaryText.opacity(DiscoverListMetrics.skeletonFillOpacity)
    }

    private var noMatchView: some View {
        VStack(spacing: Spacing.m) {
            Image(systemName: "magnifyingglass")
                .font(Typography.largeSymbol)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            Text(DiscoverCopy.noMatch(trimmedQuery))
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("\(identifierPrefix).noMatch")
            Button {
                query = ""
            } label: {
                Text(DiscoverCopy.clearSearch)
                    .font(Typography.body)
                    .foregroundStyle(Palette.onAccent)
                    .padding(.horizontal, Spacing.l)
                    .padding(.vertical, Spacing.s)
                    .background(Palette.accentFill)
                    .clipShape(Capsule())
                    .frame(minHeight: DiscoverListMetrics.minimumHitSide)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("\(identifierPrefix).clearSearch")
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 本页搜索 / 定位 / 起播

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 当前可见列：空关键词 = 原列；否则只按 `DiscoverListSearchPolicy` 过滤（过滤后队列/计数都跟它）。
    private var visible: [DisplayedTrack] {
        DiscoverListFilter.filter(tracks, query: query)
    }

    private func locate(proxy: ScrollViewProxy) {
        // U53：定位唯一引擎（ListLocate）：不在列 → Toast；在列 → 高亮 1.6s + 7 行预备跳 + 0.38s 滑行 + VoiceOver 播报。
        let rows = visible
        locator.locate(all: tracks, visible: rows, current: player.current) { index in
            guard rows.indices.contains(index) else { return }
            proxy.scrollTo(rows[index].id.key, anchor: .center)
        }
    }

    private func playAll() {
        let target = visible
        guard !target.isEmpty else { return }
        Task { await player.playAll(target, origin: origin) }
    }

    private func shuffle() {
        let target = visible
        guard !target.isEmpty else { return }
        Task { await player.shuffleAll(target, origin: origin) }
    }
}

/// T54：唯一读取 `HeaderScrollCollapseState.collapse` 的头部子视图。
/// `DiscoverListScaffold` body 只把状态对象和 hero builder 传进来（不读 collapse），
/// 所以每帧滚动只重算 hero 本身；列表和行不跟着重算。
private struct CollapsingHero<Hero: View>: View {
    let state: HeaderScrollCollapseState
    let builder: (CGFloat) -> Hero

    var body: some View {
        builder(state.collapse)
    }
}
