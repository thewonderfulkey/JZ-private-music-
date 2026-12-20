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

    private func header(proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("我的收藏")
                .font(Typography.pageTitle)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityIdentifier("screen.favorites")

            HStack(spacing: Spacing.m) {
                ZStack {
                    RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                        .fill(
                            LinearGradient(colors: [Palette.accent.opacity(0.85),
                                                    Palette.accent.opacity(0.45)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                    Image(systemName: "heart.fill")
                        .font(Typography.largeSymbol)
                        .foregroundStyle(Color.white)
                }
                .frame(width: FavoritesHeaderMetrics.artworkSide,
                       height: FavoritesHeaderMetrics.artworkSide)
                .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("我喜欢的音乐")
                        .font(Typography.sectionTitle.weight(.bold))
                        .foregroundStyle(Palette.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .accessibilityIdentifier("favorites.banner.title")
                    Text("\(model.entries.count) 首 · 收藏即得")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .accessibilityIdentifier("favorites.count")
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: Spacing.s) {
                headerButton("播放全部", symbol: "play.fill",
                             identifier: "favorites.playAll") {
                    onPlayAll(filtered)
                }
                headerButton("随机", symbol: "shuffle",
                             identifier: "favorites.shuffle") {
                    onShuffle(filtered)
                }
                Spacer(minLength: Spacing.s)
                headerButton("定位", symbol: "location.fill",
                             identifier: "favorites.locate") {
                    locate(in: proxy)
                }
            }

            searchField
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .background(Palette.background)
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
                        .padding(.horizontal, Spacing.l)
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
        .scrollPosition(id: $scrollTarget, anchor: .top)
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
}
