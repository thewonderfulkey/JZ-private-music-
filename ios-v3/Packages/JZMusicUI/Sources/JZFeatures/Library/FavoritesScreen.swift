import Foundation
import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 收藏页（FR-FAV-002）：固定 header（标题 / 首数 / 播放全部 / 随机 / 本页搜索 / 定位）+ 列表。
///
/// 搜索框必须放在 List 之外、且不能被 `if` 条件包住（G07：输入控件条件重建会丢焦点），
/// 本页搜索只过滤本页条目（歌名 / 歌手 / 专辑包含匹配），不发请求。
@MainActor
public struct FavoritesScreen: View {
    private let model: FavoriteModel
    private let downloads: DownloadModel?
    private let currentTrack: DisplayedTrack?
    private let onSelect: ([DisplayedTrack], TrackID) -> Void
    private let onPlayAll: ([DisplayedTrack]) -> Void
    private let onShuffle: ([DisplayedTrack]) -> Void

    @State private var query = ""
    @State private var locator = JZListLocator()
    /// T54：列表滚动驱动的头部收缩状态（与下载页/发现列表同一 `HeaderScrollCollapseState` 与策略）。
    /// 只有 `FavoritesHeaderContainer` 读 `collapse`；本页 body 不读，列表不随每帧滚动重算。
    @State private var headerScroll = HeaderScrollCollapseState()
    /// U52：滚动位置记忆（旧版 `LibraryView` 同款 `favorites.scroll.anchor` + `scrollPosition(id:)`）。
    @State private var scrollTarget: String?
    @SceneStorage("favorites.scroll.anchor") private var savedAnchor: String = ""
    @State private var didRestore = false

    public init(model: FavoriteModel,
                downloads: DownloadModel? = nil,
                currentTrack: DisplayedTrack? = nil,
                onSelect: @escaping ([DisplayedTrack], TrackID) -> Void,
                onPlayAll: @escaping ([DisplayedTrack]) -> Void,
                onShuffle: @escaping ([DisplayedTrack]) -> Void) {
        self.model = model
        self.downloads = downloads
        self.currentTrack = currentTrack
        self.onSelect = onSelect
        self.onPlayAll = onPlayAll
        self.onShuffle = onShuffle
    }

    public var body: some View {
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                header(proxy: proxy)
                content(proxy: proxy)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(Palette.background.ignoresSafeArea())
            // U53：定位失败 Toast 1.8s（旧版 SongLocator.flashToast）。
            .jzToast(locator.toast)
        }
        .task { await model.start() }
    }

    // MARK: - 固定 header（U51：大标题「我的收藏」+ 96 渐变头图内「我喜欢的音乐」+ 首数；旧版 LibraryView.header 同款）
    /// T54：头部收进 `FavoritesHeaderContainer`，只有它读 `headerScroll.collapse`；
    /// 大标题与头图卡片像下载 tab 一样随列表滚动逐帧收缩（240pt + ease-out），按钮行/搜索框保持可用。

    private func header(proxy: ScrollViewProxy) -> some View {
        FavoritesHeaderContainer(
            model: model,
            state: headerScroll,
            query: $query,
            onPlayAll: { onPlayAll(filtered) },
            onShuffle: { onShuffle(filtered) },
            onLocate: { locate(in: proxy) }
        )
    }

    // MARK: - 列表 / 空态

    @ViewBuilder
    private func content(proxy: ScrollViewProxy) -> some View {
        if model.entries.isEmpty {
            emptyState
        } else if filtered.isEmpty {
            noMatchState
        } else {
            songList(proxy: proxy, visible: filtered)
        }
    }

    /// 旧版 `LibraryView` 同款：`ScrollView + LazyVStack + scrollTargetLayout`（List 不支持
    /// `scrollPosition(id:)` 的读写回写），`.id(track.id.key)` 作为滚动锚点。
    private func songList(proxy: ScrollViewProxy, visible: [DisplayedTrack]) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(visible) { track in
                    SongRow(track: track,
                            identifier: "favorites.row",
                            isFavorite: model.isFavorite(track.id),
                            favoriteIdentifier: "favorites.row.favorite",
                            onToggleFavorite: { Task { await model.toggle(track) } },
                            onTap: { onSelect(visible, track.id) })
                        .jzLocatedFlash(active: locator.isHighlighted(track.id))
                        .contextMenu {
                            if let downloads {
                                Button("下载") { downloads.open(track: track) }
                                    .accessibilityIdentifier("favorites.row.download")
                            }
                        }
                        .id(track.id.key)
                }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        // T96：内容装得下（如 5 首收藏）时不回弹——否则上划只会在底部反复橡皮筋回弹，
        // 头部收缩又跟着回弹位移变，看起来一直抖。可滚动时保持系统默认回弹。
        .scrollBounceBehavior(.basedOnSize)
        .scrollPosition(id: $scrollTarget, anchor: .top)
        .modifier(HeaderScrollCollapseObserver { offset in
            headerScroll.update(offset: offset)
        })
        .onAppear { restoreScroll(in: visible, proxy: proxy) }
        .onChange(of: scrollTarget) { _, newValue in
            guard let newValue, !newValue.isEmpty else { return }
            savedAnchor = newValue
        }
    }

    /// U52：回到收藏页时把上次最上方那首滚回顶部；锚点已不在当前可见列（被搜索挡住/取消收藏）则不动。
    private func restoreScroll(in visible: [DisplayedTrack], proxy: ScrollViewProxy) {
        guard !didRestore else { return }
        didRestore = true
        let anchor = savedAnchor
        guard !anchor.isEmpty,
              visible.contains(where: { $0.id.key == anchor }) else { return }
        scrollTarget = anchor
        DispatchQueue.main.async {
            proxy.scrollTo(anchor, anchor: .top)
        }
    }

    private var emptyState: some View {
        VStack(spacing: Spacing.s) {
            Image(systemName: "heart")
                .font(Typography.largeSymbol)
                .foregroundStyle(Palette.accent)
            Text("还没有收藏")
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("favorites.empty")
            Text("在播放页或搜索结果点心形")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var noMatchState: some View {
        VStack(spacing: Spacing.s) {
            Text("没有匹配的歌")
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("favorites.search.empty")
            Text("换个关键词再试")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 本页搜索（只过滤，不发请求）

    /// 本页可见列：空关键词 = 全部收藏；否则按歌名 / 歌手 / 专辑包含匹配（小写比较）。
    private var filtered: [DisplayedTrack] {
        let tracks = model.entries.map(\.track)
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !keyword.isEmpty else { return tracks }
        return tracks.filter { track in
            containsKeyword(keyword, in: track.title)
                || containsKeyword(keyword, in: track.artistLine)
                || containsKeyword(keyword, in: track.album)
        }
    }

    /// 本页搜索的「包含」口径只在这里定义一次（小写后包含）；只过滤本页，不做身份判定、不发请求。
    private func containsKeyword(_ keyword: String, in text: String) -> Bool {
        text.lowercased().contains(keyword)
    }

    // MARK: - 定位当前播放

    /// 定位键（U53；旧版 `LibraryView` 同款，范围 = 当前可见列 `filtered`）：
    /// 在可见列 → 高亮 1.6s + 7 行预备跳 + 0.38s 滑行 + VoiceOver 播报；
    /// 不在（含被本页搜索挡住）→ Toast 1.8s「《X》不在这个列表里」（不再清空搜索）。
    private func locate(in proxy: ScrollViewProxy) {
        let all = model.entries.map(\.track)
        let rows = filtered
        locator.locate(all: all, visible: rows, current: currentTrack) { index in
            guard rows.indices.contains(index) else { return }
            proxy.scrollTo(rows[index].id.key, anchor: .center)
        }
    }
}

/// 收藏页 96 渐变头图（旧版 LibraryView.header：96×96、圆角 12、heart.fill 34pt 白）。
private enum FavoritesHeaderMetrics {
    static let artworkSide: CGFloat = 96
    /// T54：滚动收缩后的紧凑头图边长/单行高度（与下载页、发现列表同口径）。
    static let compactArtworkSide: CGFloat = 28
    static let compactTextHeight: CGFloat = 26
}

/// 收藏页固定头部容器（T54）：只在这里读 `state.collapse`，逐帧滚动只重算头部子视图。
/// 结构同 T49/T51：大标题「我的收藏」→ 96 头图卡片（我喜欢的音乐 + 首数）→ 胶囊按钮行 → 搜索框。
@MainActor
private struct FavoritesHeaderContainer: View {
    private let model: FavoriteModel
    private let state: HeaderScrollCollapseState
    @Binding private var query: String
    private let onPlayAll: () -> Void
    private let onShuffle: () -> Void
    private let onLocate: () -> Void
    /// 大标题「我的收藏」的自然行高（随动态字体缩放；用于随进度连续压缩其布局高度）。
    @ScaledMetric(relativeTo: .largeTitle) private var pageTitleHeight: CGFloat = 41

    init(model: FavoriteModel,
         state: HeaderScrollCollapseState,
         query: Binding<String>,
         onPlayAll: @escaping () -> Void,
         onShuffle: @escaping () -> Void,
         onLocate: @escaping () -> Void) {
        self.model = model
        self.state = state
        self._query = query
        self.onPlayAll = onPlayAll
        self.onShuffle = onShuffle
        self.onLocate = onLocate
    }

    private var headerCollapse: CGFloat {
        state.collapse
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if headerCollapse < 1 {
                collapsingPageTitle
            }
            FavoritesBanner(model: model, collapse: headerCollapse)
                .padding(.bottom, collapseSpacing(expanded: Spacing.s, compact: Spacing.xs))
            actionRow
                .padding(.bottom, Spacing.s)
            searchField
        }
        .padding(.horizontal, Spacing.l)
        .padding(.top, Spacing.s)
        .padding(.bottom, Spacing.s)
        .background(Palette.background)
    }

    /// 大标题随进度逐帧变小（高度按自然行高连续压缩、字号等比缩小、末段淡出）；到 1 时由外层移除。
    private var collapsingPageTitle: some View {
        Text("我的收藏")
            .font(Typography.pageTitle)
            .foregroundStyle(Palette.primaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .fixedSize(horizontal: true, vertical: true)
            .scaleEffect(titleScale, anchor: .bottomLeading)
            .opacity(titleOpacity)
            .frame(height: pageTitleHeight * (1 - headerCollapse), alignment: .bottomLeading)
            .clipped()
            .padding(.bottom, collapseSpacing(expanded: Spacing.s, compact: 0))
            .accessibilityIdentifier(headerCollapse < 0.5 ? "screen.favorites"
                                                           : "screen.favorites.expanded")
    }

    /// 与布局压缩同比例缩放（缩放后高度 = 剩余布局高度），避免被裁切；到 1 时正好缩没。
    private var titleScale: CGFloat {
        1 - headerCollapse
    }

    /// 标题先随滚动缩小，末段（0.7→1）再淡出：观感是“越滑越小，小到一定程度才变没”。
    private var titleOpacity: CGFloat {
        1 - CGFloat(DownloadHeaderScrollPolicy.smoothstep(Double(headerCollapse), from: 0.7, to: 1.0))
    }

    private func collapseSpacing(expanded: CGFloat, compact: CGFloat) -> CGFloat {
        CGFloat(DownloadHeaderScrollPolicy.lerp(Double(expanded), Double(compact), Double(headerCollapse)))
    }

    private var actionRow: some View {
        HStack(spacing: Spacing.s) {
            headerButton("播放全部", symbol: "play.fill",
                         identifier: "favorites.playAll", action: onPlayAll)
            headerButton("随机", symbol: "shuffle",
                         identifier: "favorites.shuffle", action: onShuffle)
            Spacer(minLength: Spacing.s)
            headerButton("定位", symbol: "location.fill",
                         identifier: "favorites.locate", action: onLocate)
        }
    }

    private func headerButton(_ title: String, symbol: String, identifier: String,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Spacing.xs) {
                Image(systemName: symbol)
                Text(title)
            }
            .font(Typography.caption)
            .foregroundStyle(Palette.primaryText)
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.s)
            .background(Palette.surface)
            .clipShape(Capsule())
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier(identifier)
    }

    private var searchField: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Palette.secondaryText)
            TextField("搜歌名、歌手、专辑", text: $query)
                .font(Typography.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("favorites.search")
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
    }
}

/// 收藏页头图卡片（T54）：96 渐变头图随进度缩到 28、圆角 12→8；
/// 文字两态交叉淡变（展开两行 / 紧凑「我喜欢的音乐 · N 首 · 收藏即得」单行）。
/// 两套文字同时渲染，标识只在激活层暴露正式 id（另一层带 `.expanded`/`.compact` 后缀）。
@MainActor
private struct FavoritesBanner: View {
    private let model: FavoriteModel
    private let collapse: CGFloat

    init(model: FavoriteModel, collapse: CGFloat) {
        self.model = model
        self.collapse = min(max(collapse, 0), 1)
    }

    private func lerp(_ from: CGFloat, _ to: CGFloat) -> CGFloat {
        CGFloat(DownloadHeaderScrollPolicy.lerp(Double(from), Double(to), Double(collapse)))
    }

    private var artworkSide: CGFloat {
        lerp(FavoritesHeaderMetrics.artworkSide, FavoritesHeaderMetrics.compactArtworkSide)
    }

    private var artworkRadius: CGFloat {
        lerp(Radius.card, Radius.artwork)
    }

    private var countText: String {
        "\(model.entries.count) 首 · 收藏即得"
    }

    var body: some View {
        HStack(spacing: lerp(Spacing.m, Spacing.s)) {
            ZStack {
                RoundedRectangle(cornerRadius: artworkRadius, style: .continuous)
                    .fill(
                        LinearGradient(colors: [Palette.accent.opacity(0.85),
                                                Palette.accent.opacity(0.45)],
                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                    )
                Image(systemName: "heart.fill")
                    .font(Typography.largeSymbol)
                    .foregroundStyle(Color.white)
                    .scaleEffect(artworkSide / FavoritesHeaderMetrics.artworkSide)
            }
            .frame(width: artworkSide, height: artworkSide)
            .accessibilityHidden(true)

            HeaderCollapseTextBlock(
                collapse: collapse,
                compactHeight: FavoritesHeaderMetrics.compactTextHeight,
                estimatedExpandedHeight: FavoritesHeaderMetrics.artworkSide,
                expanded: { expandedText },
                compact: { compactLine }
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var expandedText: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("我喜欢的音乐")
                .font(Typography.sectionTitle.weight(.bold))
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityIdentifier(collapse < 0.5 ? "favorites.banner.title"
                                                          : "favorites.banner.title.expanded")
            Text(countText)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
                .accessibilityIdentifier(collapse < 0.5 ? "favorites.count"
                                                          : "favorites.count.expanded")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var compactLine: some View {
        HStack(alignment: .firstTextBaseline, spacing: Spacing.xs) {
            Text("我喜欢的音乐")
                .font(Typography.subtitle.weight(.semibold))
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
                .layoutPriority(1)
                .accessibilityIdentifier(collapse >= 0.5 ? "favorites.banner.title"
                                                           : "favorites.banner.title.compact")
            Text("·")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            Text(countText)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
                .accessibilityIdentifier(collapse >= 0.5 ? "favorites.count"
                                                           : "favorites.count.compact")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // T54/R5：紧凑态仍暴露页面标识 `screen.favorites`（与榜单/详情/下载页同款两态）；
        // 非激活层用 `.compact` / `.expanded` 后缀，避免出现两个同名标识。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(collapse >= 0.5 ? "screen.favorites"
                                                   : "screen.favorites.compact")
    }
}
