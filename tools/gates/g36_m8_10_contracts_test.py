#!/usr/bin/env python3
"""G36 的考试：M8-10 交互整改契约逐条红/绿。"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g36_m8_10_contracts.py")

CORE = "ios-v3/Packages/JZCoreKit/Sources/JZCore"
DOMAIN = "ios-v3/Packages/JZCoreKit/Sources/JZDomain"
FEATURES = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures"
JZUI = "ios-v3/Packages/JZMusicUI/Sources/JZUI"

BASE: dict[str, str] = {
    f"{JZUI}/TapFeedback.swift": """
@MainActor
struct JZTapFlashBand: View {
    let trigger: Int
    let reduceMotion: Bool
    @State private var progress: CGFloat = 0
    @State private var alpha: Double = 0
    var body: some View {
        Rectangle()
            .scaleEffect(x: max(progress, 0.001), y: 1, anchor: .center)
            .opacity(alpha)
            .task(id: trigger) {
                await JZTapFlashDriver.drive(reduceMotion: reduceMotion,
                                             setProgress: { progress = CGFloat($0) },
                                             setAlpha: { alpha = $0 })
            }
    }
}
@MainActor
enum JZTapFlashDriver {
    static func drive(reduceMotion: Bool,
                      setProgress: @escaping @MainActor (Double) -> Void,
                      setAlpha: @escaping @MainActor (Double) -> Void) async {
        let sample = TapFlashTimeline.sample(elapsed: 0, reduceMotion: reduceMotion)
        setProgress(sample.progress)
        setAlpha(sample.alpha)
    }
}
""",
    f"{JZUI}/ButtonStyles.swift": """
struct JZPressButtonStyle: ButtonStyle {
    let scale = PressTiming.pressScale
    let dim = PressTiming.pressDim
    func body() { _ = PressTiming.holdAfterRelease(elapsed: 0) }
}
""",
    f"{JZUI}/RowButton.swift": """
enum JZRowFeedback { case diffuse; case standard }
struct Row {
    let feedback: JZRowFeedback = .standard
    @State private var flashToken = 0
    var band: some View {
        if feedback == .diffuse { JZTapFlashBand(trigger: flashToken, reduceMotion: reduceMotion) }
    }
    func handle() { flashToken &+= 1 }
}
""",
    f"{JZUI}/KeyboardDismiss.swift": """
final class Recognizer: UIGestureRecognizer {
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        _ = touches
    }
}
final class Installer {
    func install() { tap.cancelsTouchesInView = false }
    func check(_ view: UIView) {
        if view is UITextField || view is UITextView || isInsideTextInput(view) { return }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}
""",
    f"{JZUI}/DesignTokens.swift": """
enum Typography { static let discoverTitle = Font.largeTitle; static let discoverEyebrow = Font.caption }
enum Palette { static let floatingDarkSurface = Color.black }
""",
    f"{FEATURES}/Discover/Home/DiscoverScreen.swift": """
struct DiscoverScreen: View {
    var body: some View {
        HStack {
            Button(action: onOpenSidebar) { Text("菜单") }
                .accessibilityIdentifier("discover.sidebar.button")
            Spacer(minLength: 0)
        }
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text("发现").font(Typography.discoverTitle)
            Text("DISCOVER")
            Button(action: onOpenSearch) { Text("搜") }
        }
    }
}
""",
    f"{FEATURES}/Discover/Detail/PlaylistSquareScreen.swift": """
struct Square: View {
    var body: some View {
        DiscoverSortSegmentedControl(selection: sort,
            identifier: { "discover.square.sort.\\($0.rawValue)" }, onSelect: { _ in })
        Text(DiscoverCopy.squareNeteaseProgress(shown: 100, total: 676))
        Text(DiscoverCopy.squareNeteaseShown(676))
    }
}
""",
    f"{FEATURES}/Discover/Shared/DiscoverListControls.swift": """
struct DiscoverSortSegmentedControl: View {
    var body: some View { RoundedRectangle(cornerRadius: 12).matchedGeometryEffect(id: "x", in: ns) }
}
struct DiscoverListTitleHeader: View {
    let collapse: CGFloat
    init(title: String, screenIdentifier: String, meta: String, collapse: CGFloat = 0) {}
    var body: some View {
        HeaderCollapseTextBlock(collapse: collapse, compactHeight: 26, estimatedExpandedHeight: 60) {
            Text(title).accessibilityIdentifier(collapse < 0.5 ? screenIdentifier : "\\(screenIdentifier).expanded")
        } compact: {
            Text(title).accessibilityIdentifier(collapse >= 0.5 ? screenIdentifier : "\\(screenIdentifier).compact")
        }
    }
}
enum DiscoverListMetrics { static let compactArtworkSide: CGFloat = 28 }
""",
    f"{FEATURES}/Discover/Detail/ChartSongsScreen.swift": """
struct ChartSongsScreen: View {
    var body: some View {
        DiscoverListScaffold(hero: { collapse in
            DiscoverListTitleHeader(title: source.title, screenIdentifier: source.screenIdentifier,
                                    meta: metaText, collapse: collapse)
        })
    }
}
""",
    f"{FEATURES}/Discover/Detail/NewSongsScreen.swift": """
struct NewSongsScreen: View {
    var body: some View {
        DiscoverListScaffold(hero: { collapse in
            DiscoverListTitleHeader(title: t, screenIdentifier: "screen.newSongs", meta: m, collapse: collapse)
        })
    }
}
""",
    f"{FEATURES}/Discover/Detail/BiliChartScreen.swift": """
struct BiliChartScreen: View {
    var body: some View {
        DiscoverListScaffold(hero: { collapse in hero(collapse: collapse) })
    }
    func hero(collapse: CGFloat) -> some View {
        DiscoverListTitleHeader(title: t, screenIdentifier: "screen.biliChart", meta: m, collapse: collapse)
        let _ = kindTabs
        let _ = periodRow
    }
}
""",
    f"{FEATURES}/Discover/Detail/PlaylistDetailScreen.swift": """
struct PlaylistDetailScreen: View {
    var body: some View {
        DiscoverListScaffold(hero: { collapse in
            PlaylistDetailHero(name: n, metaText: m, collapse: collapse)
        })
    }
}
""",
    f"{FEATURES}/Discover/Detail/NeteasePlaylistDetailScreen.swift": """
struct NeteasePlaylistDetailScreen: View {
    var body: some View {
        DiscoverListScaffold(hero: { collapse in
            PlaylistDetailHero(name: n, metaText: m, collapse: collapse)
        })
    }
}
""",
    f"{FEATURES}/Discover/Detail/ArtistDetailScreen.swift": """
struct ArtistDetailScreen: View {
    var body: some View {
        DiscoverListScaffold(hero: { collapse in
            ArtistDetailHero(artist: a, meta: m, collapse: collapse)
        })
    }
}
""",
    f"{FEATURES}/Discover/Detail/PlaylistDetailHero.swift": """
struct PlaylistDetailHero: View {
    let collapse: CGFloat
    var body: some View {
        HeaderCollapseTextBlock(collapse: collapse, compactHeight: 26, estimatedExpandedHeight: 112) {
            Text("e").accessibilityIdentifier(collapse < 0.5 ? "a" : "\\("a").expanded")
        } compact: {
            Text("c").accessibilityIdentifier(collapse >= 0.5 ? "a" : "\\(a).compact")
        }
        let _ = DiscoverListMetrics.compactArtworkSide
        let _ = DownloadHeaderScrollPolicy.lerp(0, 1, collapse)
    }
}
""",
    f"{FEATURES}/Discover/Detail/ArtistDetailHero.swift": """
struct ArtistDetailHero: View {
    let collapse: CGFloat
    var body: some View {
        HeaderCollapseTextBlock(collapse: collapse, compactHeight: 26, estimatedExpandedHeight: 88) {
            Text("e").accessibilityIdentifier(collapse < 0.5 ? "a" : "\\(a).expanded")
        } compact: {
            Text("c").accessibilityIdentifier(collapse >= 0.5 ? "a" : "\\(a).compact")
        }
        let _ = DiscoverListMetrics.compactArtworkSide
        let _ = DownloadHeaderScrollPolicy.lerp(0, 1, collapse)
    }
}
""",
    f"{FEATURES}/Library/MyPlaylists/ImportedPlaylistDetailScreen.swift": """
struct ImportedPlaylistDetailScreen: View {
    var body: some View {
        DiscoverListScaffold(hero: { collapse in
            ImportedPlaylistHero(name: n, metaText: m, coverURL: u, collapse: collapse)
        })
    }
}
private struct ImportedPlaylistHero: View {
    let collapse: CGFloat
    var body: some View {
        HeaderCollapseTextBlock(collapse: collapse, compactHeight: 26, estimatedExpandedHeight: 96) {
            Text("e").accessibilityIdentifier(collapse < 0.5 ? "a" : "\\(a).expanded")
        } compact: {
            Text("c").accessibilityIdentifier(collapse >= 0.5 ? "a" : "\\(a).compact")
        }
        let _ = DiscoverListMetrics.compactArtworkSide
        let _ = DownloadHeaderScrollPolicy.lerp(0, 1, collapse)
    }
}
""",
    f"{FEATURES}/Library/FavoritesScreen.swift": """
struct FavoritesScreen: View {
    @State private var headerScroll = HeaderScrollCollapseState()
    var body: some View {
        FavoritesHeaderContainer(model: model, state: headerScroll)
        list.modifier(HeaderScrollCollapseObserver { offset in headerScroll.update(offset: offset) })
            .scrollBounceBehavior(.basedOnSize)
    }
}
private struct FavoritesHeaderContainer: View {
    private let state: HeaderScrollCollapseState
    private var headerCollapse: CGFloat { state.collapse }
    var body: some View {
        Text("我的收藏").accessibilityIdentifier(headerCollapse < 0.5 ? "screen.favorites" : "screen.favorites.expanded")
        let _ = DownloadHeaderScrollPolicy.smoothstep(headerCollapse, from: 0.7, to: 1.0)
        FavoritesBanner(model: model, collapse: headerCollapse)
        HeaderCollapseTextBlock(collapse: headerCollapse, compactHeight: 26, estimatedExpandedHeight: 96) {
            Text("e")
        } compact: {
            Text("c")
        }
        let _ = FavoritesHeaderMetrics.compactArtworkSide
        let _ = collapse >= 0.5 ? "screen.favorites" : "screen.favorites.compact"
        let _ = accessibilityElement(children: .contain)
    }
}
private enum FavoritesHeaderMetrics { static let compactArtworkSide: CGFloat = 28 }
""",
    f"{FEATURES}/Discover/Detail/NeteasePlaylistSquareModel.swift": """
final class NeteasePlaylistSquareModel {
    let hasMore = DiscoverSquarePaging.hasMore(loadedCount: 1, total: 2)
    func loadMore() {}
    func retryLoadMore() {}
}
""",
    f"{FEATURES}/Discover/Detail/ArtistDirectoryModel.swift": """
final class ArtistDirectoryModel {
    func search(_ raw: String) { _ = loadArtistSearch(keyword: raw) }
    func clearSearch() {}
    func perform() async { _ = await repository.loadArtistSearch(keyword: "x") }
}
""",
    f"{FEATURES}/Discover/Detail/ArtistDirectoryScreen.swift": """
struct Artists: View {
    var body: some View {
        TextField(DiscoverCopy.artistSearchPlaceholder, text: $text)
            .accessibilityIdentifier("discover.artists.search")
        let _ = "discover.artists.search.card"
    }
}
""",
    f"{FEATURES}/Download/DownloadHeader.swift": """
struct DownloadHeader: View {
    let collapse: CGFloat
    var body: some View {
        compactLine
        summaryLine
        expanded.accessibilityHidden(collapse >= 0.5)
        compactAccessibility.accessibilityHidden(collapse < 0.5)
        let _ = DownloadHeaderScrollPolicy.lerp(80, 28, collapse)
        let _ = DownloadHeaderScrollPolicy.smoothstep(collapse, from: 0.5, to: 1)
    }
}
struct DownloadActionBar: View {
    var body: some View {
        HStack(spacing: Spacing.s) {
            Button {} label: { Text("播放全部") }.accessibilityIdentifier("downloads.playAll")
            Button {} label: { Text("随机") }.accessibilityIdentifier("downloads.shuffle")
            Spacer(minLength: Spacing.s)
            Button {} label: { Text("定位") }.accessibilityIdentifier("downloads.locate")
        }
        .font(Typography.caption)
        let shape = Capsule()
    }
}
struct DownloadSearchRow: View {
    var body: some View {
        TextField("搜", text: $model.query).focused(focus).accessibilityIdentifier("downloads.search")
        Text(ByteText.text(10))
    }
}
""",
    f"{FEATURES}/Library/SongRow.swift": """
struct SongRow: View {
    var body: some View { JZRowShell(identifier: "x", feedback: .diffuse) { Text("x") } }
}
""",
    f"{FEATURES}/Library/MyPlaylists/MyPlaylistsScreen.swift": "struct MyPlaylistsScreen: View { var body: some View { EmptyView() } }\n",
    f"{FEATURES}/Search/SearchSuggestionsOverlay.swift": "struct SearchSuggestionsOverlay: View { var body: some View { EmptyView() } }\n",
    f"{FEATURES}/Discover/Detail/BiliPeriodSheet.swift": "struct BiliPeriodSheet: View { var body: some View { EmptyView() } }\n",
    f"{FEATURES}/Player/LyricsPane.swift": """
struct LyricsPane: View {
    var body: some View {
        switch model.lyricsPhase {
        case .empty(let reason):
            if reason == .instrumental || instrumentalEmpty {
                instrumentalPlaceholder()
            } else {
                placeholder(message: FailureCopy.lyricsEmpty(reason), identifier: "player.lyrics.empty")
            }
        }
    }
    private func instrumentalPlaceholder() -> some View {
        placeholder(message: FailureCopy.lyricsEmpty(.instrumental),
                    identifier: "player.lyrics.empty",
                    showsRetry: false,
                    showsIcon: false)
    }
    private func placeholder(message: String, identifier: String,
                             showsRetry: Bool = true,
                             showsIcon: Bool = true) -> some View {
        VStack(spacing: Spacing.m) {
            if showsIcon {
                Image(systemName: "quote.bubble")
            }
            Text(message)
        }
    }
}
""",
    f"{FEATURES}/Discover/Home/DiscoverHomeSections.swift": "struct DiscoverHomeSections: View { var body: some View { EmptyView() } }\n",
    f"{FEATURES}/Discover/Home/DiscoverBilibiliSection.swift": "struct DiscoverHomeBilibiliSection: View { var body: some View { EmptyView() } }\n",
    f"{FEATURES}/Discover/Shared/HeaderScrollCollapse.swift": """
enum HeaderCollapseMetrics { static let compactArtworkSide: CGFloat = 28 }
@MainActor
@Observable
final class HeaderScrollCollapseState {
    private(set) var collapse: CGFloat = 0
    func update(offset: CGFloat) {
        let next = CGFloat(DownloadHeaderScrollPolicy.progress(offset: Double(offset)))
        if next != collapse { collapse = next }
    }
}
struct HeaderScrollCollapseObserver: ViewModifier {
    let onOffset: (CGFloat) -> Void
    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollGeometryChange(for: CGFloat.self) { geometry in
                let distance = geometry.contentOffset.y + geometry.contentInsets.top
                return CGFloat(DownloadHeaderScrollPolicy.clampedOffset(
                    Double(distance), contentHeight: Double(geometry.contentSize.height),
                    containerHeight: Double(geometry.containerSize.height),
                    topInset: Double(geometry.contentInsets.top),
                    bottomInset: Double(geometry.contentInsets.bottom)))
            } action: { _, offset in onOffset(offset) }
        } else {
            content
        }
    }
}
struct HeaderCollapseTextBlock<Expanded: View, Compact: View>: View {
    let collapse: CGFloat
    let compactHeight: CGFloat
    let estimatedExpandedHeight: CGFloat
    var body: some View {
        expanded.onGeometryChange(for: CGFloat.self) { proxy in proxy.size.height } action: { _ in }
        let _ = DownloadHeaderScrollPolicy.lerp(0, 1, collapse)
        let _ = DownloadHeaderScrollPolicy.smoothstep(collapse, from: 0.5, to: 1)
    }
}
""",
    f"{FEATURES}/Discover/Shared/DiscoverListScaffold.swift": """
struct DiscoverListScaffold<Hero: View>: View {
    private let hero: (CGFloat) -> Hero
    @State private var headerScroll = HeaderScrollCollapseState()
    init(hero: @escaping (CGFloat) -> Hero) { self.hero = hero }
    var body: some View {
        CollapsingHero(state: headerScroll, builder: hero)
        list.modifier(HeaderScrollCollapseObserver { offset in headerScroll.update(offset: offset) })
    }
}
private struct CollapsingHero<Hero: View>: View {
    let state: HeaderScrollCollapseState
    let builder: (CGFloat) -> Hero
    var body: some View { builder(state.collapse) }
}
""",
    f"{FEATURES}/Download/DownloadsScreen.swift": """
struct DownloadsScreen: View {
    @State private var showsMoreMenu = false
    @State private var showsImport = false
    @State private var headerScroll = HeaderScrollCollapseState()
    var body: some View {
        Button { showsMoreMenu.toggle() } label: { Image(systemName: "ellipsis") }
            .accessibilityIdentifier("downloads.more")
        if showsMoreMenu { DownloadMoreMenu(writebackCount: 0, onImport: { showsImport = true }, onWriteback: {}, onDismiss: {}) }
        ImportSheet(model: library) { }
        let _ = ToolbarItemGroup(placement: .topBarLeading) { }
        let _ = ToolbarItemGroup(placement: .topBarTrailing) { }
        let _ = DownloadHeaderScrollPolicy.progress(offset: offset)
        if !model.hasListedItems {
            Text("还没有下载的歌")
        }
        header(proxy: proxy)
        DownloadHeader(model: model, collapse: headerCollapse)
        DownloadActionBar(onPlayAll: {}, onShuffle: {}, onLocate: {})
        DownloadSearchRow(model: model, focus: focus)
        if #available(iOS 18.0, *) { let _ = onScrollGeometryChange }
        func confirm() {
            asksDelete = false
            Task { await model.deleteSelected() }
        }
        func feed(_ offset: CGFloat) { headerScroll.update(offset: offset) }
        list.modifier(HeaderScrollCollapseObserver { offset in headerScroll.update(offset: offset) })
        DownloadHeaderContainer(model: model)
        let rows = DownloadListPaging.page(sorted, limit: visibleLimit)
        DownloadLoadMoreRow(shown: 0, total: 0, hidden: 0, onLoadMore: {})
            .accessibilityIdentifier("downloads.paging")
            .accessibilityIdentifier("downloads.loadMore")
        proxy.scrollTo(rows[index].id, anchor: .center)
    }
    private func listContent(proxy: ScrollViewProxy) -> some View {
        let ordered = sortedVisibleItems
        let paged = DownloadListPaging.page(ordered, limit: visibleLimit)
        let sections = DownloadListQuery.groups(paged)
        let hasMore = DownloadListPaging.hasMore(ordered, limit: visibleLimit)
        let rest = DownloadListPaging.restCount(visible: items)
        return emptyList
    }
    private var editButton: some View {
        Button {}.accessibilityIdentifier("downloads.edit")
    }
}
""",
    f"{FEATURES}/Download/DownloadHeaderContainer.swift": """
struct DownloadHeaderContainer: View {
    private let state: HeaderScrollCollapseState
    private var headerCollapse: CGFloat {
        state.collapse
    }
    var body: some View {
        DownloadHeader(model: model, collapse: headerCollapse)
        DownloadActionBar(onPlayAll: {}, onShuffle: {}, onLocate: {})
        DownloadSearchRow(model: model, focus: focus)
    }
}
""",
    f"{FEATURES}/Download/DownloadMoreMenu.swift": """
struct DownloadMoreMenu: View {
    var body: some View {
        Button("导入本地音乐") {}.accessibilityIdentifier("downloads.import")
        Button("写回所选") {}.accessibilityIdentifier("downloads.writebackSelected")
    }
}
""",
    f"{FEATURES}/Download/DownloadSupportViews.swift": """
struct DownloadLoadMoreRow: View {
    let shown: Int
    let total: Int
    let hidden: Int
    let onLoadMore: () -> Void
    var body: some View {
        Text("已显示 \(shown) / \(total) 首").accessibilityIdentifier("downloads.paging")
        Button {} label: { Text("继续加载") }.accessibilityIdentifier("downloads.loadMore")
    }
}
struct DownloadDeleteBar: View {
    var body: some View {
        Button {} label: {
            Label("全选", systemImage: "checkmark.circle").frame(minHeight: 44)
        }
        .accessibilityIdentifier("downloads.selectAll")
        ProgressView(value: progress.fraction)
            .accessibilityIdentifier("downloads.deleteProgress")
        Button {} label: { Text("删除所选") }
            .accessibilityIdentifier("downloads.deleteSelected")
    }
}
""",
    f"{FEATURES}/Download/DownloadModel.swift": """
struct DownloadDeleteProgress { let done: Int; let total: Int }
final class DownloadModel {
    var items: [DownloadItem] = []
    var deleteProgress: DownloadDeleteProgress?
    var isDeleting: Bool { deleteProgress != nil }
    var activeCount: Int { DownloadListQuery.activeCount(items) }
    var hasListedItems: Bool { DownloadListQuery.hasListed(items) }
    func deleteSelected() async {
        deleteProgress = DownloadDeleteProgress(done: 1, total: 1)
    }
}
""",
    f"{FEATURES}/Download/DownloadEntry.swift": """
struct DownloadEntry: View {
    var body: some View {
        ZStack(alignment: .bottom) {
            if isShown {
                Color.black.opacity(0.45)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { model.closePanel() }
            }
            if isShown {
                DownloadPanel(model: model)
                    .frame(maxWidth: .infinity)
            }
        }
    }
}
""",
    f"{FEATURES}/Download/DownloadPanel.swift": """
struct DownloadPanel: View {
    var body: some View {
        VStack { Text(FailureCopy.downloadChooseQuality) }
            .background {
                UnevenRoundedRectangle(
                    topLeadingRadius: Radius.sheet,
                    bottomLeadingRadius: 0,
                    bottomTrailingRadius: 0,
                    topTrailingRadius: Radius.sheet
                )
                .fill(Palette.background)
                .overlay {
                    UnevenRoundedRectangle()
                        .strokeBorder(Palette.primaryText.opacity(0.10), lineWidth: 0.5)
                }
                .ignoresSafeArea(edges: .bottom)
            }
        Text(tierBadge(tier))
        Text(FailureCopy.qualityHint(tier))
        Button {} label: { Text(tier.displayName) }
            .accessibilityIdentifier("sheet.download.tier.\\(tier.rawValue)")
    }
}
""",
    f"{FEATURES}/Download/ImportSheet.swift": """
struct ImportSheet: View {
    var body: some View {
        Text("选择文件")
        Button("追加") { Task { _ = await model.pickAndBeginImport() } }
        if model.isPicking {
            Text(LocalImportCopy.pickerWaitingText)
                .accessibilityIdentifier("import.picker.waiting")
        } else if model.pickerCancelled {
            Text(LocalImportCopy.pickerCancelledNotice)
                .accessibilityIdentifier("import.picker.cancelled")
        }
        ProgressView(value: progress.totalFraction)
        Button("选择文件") {}
            .disabled(model.isImporting || model.isPicking)
    }
}
""",
    f"{FEATURES}/Download/LocalLibraryModel.swift": """
final class LocalLibraryModel {
    public private(set) var isPicking = false
    public private(set) var pickerCancelled = false
    func pickFiles() async -> FilePickOutcome { .cancelled }
    func pickAndBeginImport() async -> FilePickOutcome { .cancelled }
    func beginImport(_ urls: [URL]) {
        prepareImport(initial: ImportProgress(phase: .acquiring, finished: 0, total: urls.count))
        Task { await service.importFiles(urls) }
    }
    func prepareImport(initial: ImportProgress) {}
    func finishImport(_ report: ImportReport) async {}
    func clearPickerNotice() {}
    func pick() async {
        isPicking = true
        defer { isPicking = false }
        switch outcome {
        case .cancelled:
            pickerCancelled = true
        default:
            break
        }
    }
}
""",
    f"{CORE}/Policies/DownloadHeaderScrollPolicy.swift": """
public enum DownloadHeaderScrollPolicy {
    public static let collapseDistance: Double = 240
    public static func progress(offset: Double) -> Double {
        return easeOut(min(max(offset / collapseDistance, 0), 1))
    }
    public static func easeOut(_ linear: Double) -> Double {
        let t = min(max(linear, 0), 1)
        return t * (2 - t)
    }
    public static func lerp(_ from: Double, _ to: Double, _ progress: Double) -> Double { from }
    public static func smoothstep(_ progress: Double, from: Double, to: Double) -> Double { 0 }
}
""",
    f"{DOMAIN}/LocalLibrary/LocalImportModels.swift": """
public struct ImportProgress {
    public var fraction: Double { 0 }
    public var totalFraction: Double {
        guard total > 0 else { return 0 }
        let done = min(1, max(0, Double(finished) / Double(total)))
        switch phase {
        case .acquiring: return 0.5 * done
        case .importing: return 0.5 + 0.5 * done
        }
    }
}
""",
    f"{CORE}/LocalImportCopy.swift": """
public enum LocalImportCopy {
    public static let pickerWaitingText = "正在等待系统选择文件…"
    public static let pickerWaitingHint = "文件多时，系统要先复制所选文件，可能要等几十秒，请稍候。"
    public static let pickerCancelledNotice = "已取消选择，未导入任何文件。"
}
""",
    f"{FEATURES}/Player/PlayerModel.swift": """
final class PlayerModel {
    func play(from visible: [DisplayedTrack], tapped: TrackID, origin: QueueOrigin) async {
        openPlayer()
        _ = await starter.play(from: visible, tapped: tapped, origin: origin)
    }
    func playAll(_ visible: [DisplayedTrack], origin: QueueOrigin) async {
        openPlayer()
        await starter.playAll(visible, origin: origin)
    }
}
""",
    f"{FEATURES}/Player/ProgressPane.swift": """
struct ProgressPane: View {
    var body: some View { EmptyView() }
}
""",
    f"{JZUI}/TransitionCompletion.swift": """
struct JZTransitionCompletionView: UIViewControllerRepresentable {
    func makeCoordinator() { _ = transitionCoordinator }
}
extension View {
    func jzOnTransitionCompleted(_ action: @escaping () -> Void) -> some View { self }
}
""",
    f"{FEATURES}/Search/SearchHeader.swift": """
struct SearchHeader: View {
    var body: some View {
        HStack {
            ForEach(SearchScope.allCases, id: \\.self) { scope in
                Text(scope.label).foregroundStyle(Palette.onAccent)
                    .frame(height: SearchLayout.hitTarget)
                    .accessibilityIdentifier("search.scope.\\(scope.rawValue)")
            }
        }
        .background(RoundedRectangle(cornerRadius: Radius.card).fill(Palette.accent))
    }
}
""",
    f"{CORE}/DownloadQueries.swift": """
enum ByteText {
    static func text(_ bytes: Int64) -> String {
        let units = ["TB", "GB", "MB", "KB", "B"]
        return ""
    }
}
enum DownloadListQuery {
    public static func listed(_ items: [DownloadItem]) -> [DownloadItem] {
        items.filter { $0.group != nil }
    }
    public static func hasListed(_ items: [DownloadItem]) -> Bool {
        items.contains { $0.group != nil }
    }
    public static func activeCount(_ items: [DownloadItem]) -> Int {
        items.filter { $0.group == .active }.count
    }
    public static func displayOrdered(_ items: [DownloadItem]) -> [DownloadItem] {
        items
    }
}
""",
    f"{CORE}/DownloadPaging.swift": """
enum DownloadListPaging {
    static let firstFrame = 8
    static let fillTarget = 80
    static let fillChunk = 4
    static let pageStep = 24
    static func page(_ ordered: [DownloadItem], limit: Int) -> [DownloadItem] { ordered }
    static func limitRevealing(index: Int, in ordered: [DownloadItem]) -> Int { 0 }
}
""",
    f"{CORE}/Download.swift": """
enum DownloadGroup {
    static func group(for status: DownloadStatus) -> DownloadGroup? {
        switch status {
        case .downloading, .verifying:
            return .active
        case .completed:
            return .completed
        case .failed:
            return .failed
        case .queued, .resolving, .awaitingConfirmation, .cancelled:
            return nil
        }
    }
}
""",
    f"{CORE}/StreamRules.swift": """
public enum QualityPicker {
    public static func score(_ audio: ResolvedAudio, want: QualityTier) -> Int {
        let score = want == .lossless ? StreamPolicies.tierBonus - StreamPolicies.losslessPenalty
                                      : StreamPolicies.tierBonus
        return score
    }
    public static func satisfies(_ audio: ResolvedAudio, want: QualityTier) -> Bool {
        tier(for: audio.facts.measuredKbps, container: audio.facts.container).rank >= want.rank
    }
}
""",
    f"{DOMAIN}/Download/DownloadEngine.swift": """
actor DownloadEngine {
    func resolve() async {
        _ = TimeBudget.downloadResolve
    }
}
""",
    f"{FEATURES}/Player/PlayerScreen.swift": """
struct PlayerScreen: View {
    let isResolvingArtist = false
    func openArtist(_ keyword: String) async {
        let names = ArtistSearchRules.uniqueNames(model.current?.artists ?? [])
        artistPrompt = PlayerArtistPrompt(names: names)
        if let discoverRepository { PlayerArtistSheet(names: names, repository: discoverRepository) }
        let found = await PlayerArtistResolver.resolve(name: names[0], repository: discoverRepository)
        PlayerArtistDetailSheet(artist: a, repository: r, player: p, favorites: f)
    }
    let pendingArtistSearch = names.first
    let pendingArtistDetail = names.first
    let artistDetail = names.first
}
""",
    f"{FEATURES}/Player/PlayerArtistSheet.swift": """
struct PlayerArtistSheet: View {
    var body: some View {
        Text(choice.name).accessibilityIdentifier("player.artist.choice.0")
        Palette.floatingDarkSurface
        onFound(match)
        onFallbackSearch(name)
        card.frame(maxWidth: .infinity).background {
            UnevenRoundedRectangle(
                topLeadingRadius: 24,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 24
            )
            .ignoresSafeArea(edges: .bottom)
        }
        card.accessibilityElement(children: .contain)
            .accessibilityIdentifier("player.artist.chooser.title")
            .accessibilityLabel("选择歌手")
    }
}
private enum ArtistChooserMetrics {
    static let rowHeight: CGFloat = 76
    static let maxVisibleRows = 4
    static let verticalPadding: CGFloat = 16
    static let topCornerRadius: CGFloat = 24
}
enum PlayerArtistResolver {
    static func resolve(name: String, repository: r) async -> ArtistSummary? {
        let outcome = await repository.loadArtistSearch(keyword: name)
        return DiscoverArtistSearchRank.bestMatch(items, for: name)
    }
}
struct PlayerArtistDetailSheet: View {
    var body: some View {
        ArtistDetailScreen(artist: a, repository: r, player: p, favorites: f,
                           rowIdentifier: "player.artist.row", navigationTitleText: "x")
            .accessibilityIdentifier("player.artist.sheet")
        Button("关闭") {}.accessibilityIdentifier("player.artist.close")
    }
}
""",
    f"{FEATURES}/Player/QueueSheet.swift": """
struct QueueSheet: View {
    let listHorizontalInset: CGFloat = 0
    @State private var positioned = false
    var body: some View {
        ScrollViewReader { proxy in
            queueList
                .opacity(positioned ? 1 : 0)
                .onAppear { position(proxy) }
            JZRowButton(identifier: "sheet.queue.row.0") { Text("x") }
            Capsule().animation(reduceMotion ? nil : .easeInOut(duration: MotionPolicies.queueBarDurationBase)
                .repeatForever(autoreverses: true), value: animate)
            var body: some View { EmptyView() }
        }
        .onDisappear { positioned = false }
    }
    func position(_ proxy: ScrollViewProxy) {
        proxy.scrollTo(target, anchor: .center)
    }
}
""",
    f"{FEATURES}/Player/LyricsList.swift": """
struct LyricsList: View {
    var body: some View {
        if LyricsHighlightPolicy.showsCenterPlate(manual: manual) {
            RoundedRectangle(cornerRadius: Radius.row).fill(Color.white.opacity(PlayerLayout.lyricHighlightFillOpacity))
            plate = lyricCenterPlate()
        }
        LyricLineRow()
    }
}
""",
    f"{CORE}/Policies/LyricsHighlightPolicy.swift": """
enum LyricsHighlightPolicy {
    static func showsCenterPlate(manual: Bool) -> Bool { manual }
}
""",
    f"{FEATURES}/Player/LyricLineRow.swift": """
struct LyricLineRow: View {
    var body: some View { Text("x") }
}
""",
    f"{FEATURES}/Player/PlayerStyle.swift": """
enum PlayerLayout { static let lyricHighlightFillOpacity: Double = 0.14 }
""",
    f"{FEATURES}/Settings/SettingsScreen.swift": "struct SettingsScreen: View { var body: some View { Color.clear } }\n",
    f"{FEATURES}/Shell/RootShellView.swift": """
struct RootShellView: View {
    var body: some View {
        Text("x").jzKeyboardDismissOnTapOutside()
            .sheet { onOpenSearch: { model.openSearch(keyword: nil, scope: .all) } }
        let x = case .playlistImport: ImportPlaylistScreen(model: playlistImport)
    }
}
""",
    f"{FEATURES}/Shell/RootViewModel.swift": """
enum DiscoverRoute { case playlistImport }
final class RootViewModel {
    func openPlaylistImportFromSidebar() {}
    func openSearch(keyword: String?, scope: SearchScope) { searchModel?.prepareInput(keyword, scope: scope) }
}
""",
    f"{FEATURES}/Shell/SidebarOverlay.swift": """
struct SidebarOverlay: View {
    var body: some View {
        Text(PlaylistImportCopy.sidebarSubtitle(count: 0)).accessibilityIdentifier("sidebar.playlistImport.entry")
    }
}
""",
    f"{FEATURES}/Search/SearchScreen.swift": """
struct SearchScreen: View {
    func task() async { _ = MotionPolicies.navigationFocusFallbackSeconds }
    func body() -> some View {
        let view = self.jzOnTransitionCompleted { }
        if let keyword = initialKeyword { focused = true }
        return view
    }
    func row(_ row: DisplayedTrack) -> SearchResultRow {
        SearchResultRow(row: row, artworkURL: model.displayCovers[row.id]) { }
    }
    let focused = true
}
""",
    f"{DOMAIN}/Search/Parsing/KuwoSearchParser.swift": """
public enum KuwoSearchParser {
    public static func parse(_ data: Data) -> Result<[SearchCandidate], AppFailure> {
        coverURL: albumCoverURL(record["web_albumpic_short"])
    }
    public static let albumCoverBase = "https://img2.kuwo.cn/star/albumcover/"
    public static func albumCoverURL(_ raw: String?) -> String? { nil }
}
""",
    f"{DOMAIN}/Search/SearchCoverBackfill.swift": """
public enum SearchCoverBackfill {
    public static func covers(songs: [DisplayedTrack],
                              alternates: [TrackID: [DisplayedTrack]]) -> [TrackID: String] {
        let candidates = pool.filter { $0.id != song.id && $0.platform != song.platform }
        if let url = CoverMatch.pickFirstCoverURL(from: candidates, for: song) {
            return [song.id: url]
        }
        return [:]
    }
}
""",
    f"{DOMAIN}/Search/SearchEngine.swift": """
public enum SearchMerge {
    public struct Merged {
        public let displayCoverURLs: [TrackID: String]
        public init() {
            let displayCovers = SearchCoverBackfill.covers(songs: songs, alternates: alternates)
            self.displayCoverURLs = displayCovers
        }
    }
}
""",
    f"{FEATURES}/Search/SearchResultRow.swift": """
public struct SearchResultRow: View {
    private let artworkURL: String?
    public init(row: DisplayedTrack, artworkURL: String? = nil) { self.artworkURL = artworkURL }
    public var body: some View { SongRow(track: row, artworkURL: artworkURL) }
}
""",
    f"{CORE}/Policies/DiscoverPolicies.swift": """
enum DiscoverLimits { static let neteasePlaylistLimit = 100 }
enum DiscoverCopy { static func squareNeteaseProgress(shown: Int, total: Int) -> String { "" } }
""",
    f"{CORE}/Playback.swift": """
public struct PrefetchState {
    var token: UInt64 = 0
    var index: Int?
}
public struct PlaybackState {
    var prefetchPlanSeq: UInt64 = 0
    var prefetch = PrefetchState()
    mutating func invalidatePrefetch() {
        prefetchPlanSeq &+= 1
        prefetch = PrefetchState()
    }
    func canAdoptQueue(for tapped: TrackID) -> Bool { true }
}
public enum PlaybackEvent {
    case adoptQueue(PlayQueue, index: Int)
    case prefetchReady(token: UInt64, index: Int, audio: ResolvedAudio)
    case prefetchFailed(token: UInt64, index: Int, failure: AppFailure)
}
""",
    f"{CORE}/PlaybackReducer.swift": """
enum PlaybackReducer {
    static func reduce(_ state: inout PlaybackState, _ event: PlaybackEvent) -> [PlaybackEffect] {
        switch event {
        case .adoptQueue(let queue, let index):
            state.invalidatePrefetch()
            return [.updateNowPlaying, .persistSnapshot]
        case .prefetchReady(let token, let index, let audio):
            guard state.prefetch.token == token, state.prefetch.index == index,
                  state.prefetch.phase == .resolving else { return [] }
            state.prefetch.audio = audio
            return []
        case .prefetchFailed(let token, let index, _):
            guard state.prefetch.token == token, state.prefetch.phase == .resolving else { return [] }
            return []
        default:
            return []
        }
    }
}
""",
    f"{CORE}/PlaybackReducer+Prefetch.swift": """
extension PlaybackReducer {
    static func startWithPrefetchedAudio(_ state: inout PlaybackState, queue: PlayQueue,
                                         index: Int, audio: ResolvedAudio) -> [PlaybackEffect] {
        state.resolved = audio
        return [.load(audio, position: 0, generation: state.generation),
                .updateNowPlaying, .persistSnapshot]
    }
    static func shufflePrefetchPlan(_ state: PlaybackState, count: Int) -> Int? { nil }
    static func tickPrefetch(_ state: inout PlaybackState) -> [PlaybackEffect] { [] }
}
""",
    f"{CORE}/Policies/PlaybackPolicies.swift": """
public enum PlaybackPolicies {
    public static let prefetchWindowSeconds: ClosedRange<Double> = 1...20
    public static let prefetchMaxAttempts = 2
}
""",
    f"{DOMAIN}/Playback/QueueStarter.swift": """
public actor QueueStarter {
    public func play(from visible: [DisplayedTrack], tapped: TrackID,
                     origin: QueueOrigin) async -> Bool {
        let queue = QueueFactory.make(visible: visible, tapped: tapped, origin: origin)!
        let index = queue.index(of: tapped)!
        if await engine.snapshot().canAdoptQueue(for: tapped) {
            await engine.send(.adoptQueue(queue, index: index))
            return true
        }
        await engine.send(.startQueue(queue, index: index, intent: .userTap))
        return true
    }
}
""",
    f"{CORE}/ArtistText.swift": """
public enum ArtistText {
    public static func decodeEntities(_ raw: String) -> String { raw }
    public static func decodeUnicodeEscapes(_ raw: String) -> String {
        let escape = escapeCode(scalars, startingAt: 0)
        return raw
    }
    private static func escapeCode(_ scalars: [Unicode.Scalar], startingAt start: Int)
        -> (code: UInt32, next: Int)? { nil }
    public static func decode(_ raw: String) -> String { raw }
    public static func split(rawJoined raw: String) -> [String] { [] }
    public static func sanitize(_ raw: String) -> String { raw }
    public static func sanitizedArray(_ raw: [String]) -> [String] { raw }
}
""",
    f"{CORE}/Time.swift": """
enum TimeBudget {
    public static let artistMoreRequest = Duration.seconds(20)
    public static let artistMoreAttempt = Duration.seconds(6)
    public static let kuwoArtistMusicMinInterval = Duration.seconds(2)
    public static let downloadResolve = Duration.seconds(25)
    public static let downloadRescueSearch = Duration.seconds(8)
    public static let downloadStreamPerBackend = Duration.seconds(5)
    public static let downloadStreamAdapterAttempt = Duration.seconds(4)
    public static let downloadStreamSniff = Duration.seconds(5)
    public static let downloadStreamSniffAttempt = Duration.seconds(4)
}
public struct StreamTimingProfile {
    public static let playback = StreamTimingProfile(perBackend: TimeBudget.streamPerBackend)
    public static let download = StreamTimingProfile(perBackend: TimeBudget.downloadStreamPerBackend)
}
""",
    f"{CORE}/Stream.swift": """
public struct StreamCapabilities {
    public let searchesByMetadata: Bool
    public init(platforms: Set<MusicPlatform>, maxQuality: QualityTier,
                searchesByMetadata: Bool = false) {
        self.searchesByMetadata = searchesByMetadata
    }
}
public struct TrackSeed {
    public func metadataSeed(on platform: MusicPlatform) -> TrackSeed {
        TrackSeed(platform: platform, platformID: "", title: title, artists: artists,
                  album: album, duration: duration, coverURL: coverURL)
    }
}
public protocol StreamAdapting: Sendable {
    var backend: BackendID { get }
    var capabilities: StreamCapabilities { get }
    func candidates(for seed: TrackSeed, quality: QualityTier,
                    before deadline: Deadline,
                    attemptBudget: Duration) async -> [StreamCandidate]
}
""",
    "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Stream/KuwoKugouAdapters.swift": """
public struct YaohuKuwoAdapter: StreamAdapting {
    public let backend: BackendID = "kuwo.yaohu"
    public let capabilities = StreamCapabilities(platforms: [.kuwo], maxQuality: .lossless,
                                                 searchesByMetadata: true)
    public func candidates(for seed: TrackSeed, quality: QualityTier,
                           before deadline: Deadline,
                           attemptBudget: Duration) async -> [StreamCandidate] {
        let title = StreamAdapterSupport.string(data, "name") ?? ""
        _ = title
        return []
    }
}
""",
    f"{CORE}/Policies/RequestPacing.swift": """
public actor RequestPacingGate {
    public func waitTurn() async throws -> Duration { .zero }
}
""",
    f"{DOMAIN}/Discover/ArtistDetailModel.swift": """
final class ArtistDetailModel {
    func loadMore() async {
        moreFailure = failure
    }
}
""",
    "ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform/DocumentPickerLive.swift": """
@MainActor
final class DocumentPickerLive {
    private var dismissingPick = false
    func pick() async {
        await clearPickerInbox()
        self.present(controller, on: host, triesLeft: 3)
    }
    private func clearPickerInbox() async {
        let removed = LocalLibraryPolicies.Import.clearPickerInboxes(
            temporaryURL: fm.temporaryDirectory, documentsURL: documents)
        await importLog.record("picker.inbox-cleanup removed=\\(removed)")
    }
    func didPick() {
        guard !dismissingPick else { return }
        dismissingPick = true
        controller.dismiss(animated: true) {
            Task { @MainActor in
                self.finish(.picked(picked))
            }
        }
    }
}
""",
    f"{CORE}/Policies/LocalLibraryPolicies.swift": """
public enum LocalLibraryPolicies {
    public enum Import {
        public static func pickerInboxDirectories(temporaryURL: URL, documentsURL: URL) -> [URL] {
            entries.filter { $0.lastPathComponent.hasSuffix("-Inbox") }
        }
        public static func clearPickerInboxes(temporaryURL: URL, documentsURL: URL) -> Int {
            for dir in pickerInboxDirectories(temporaryURL: temporaryURL, documentsURL: documentsURL) {}
            return 0
        }
    }
}
""",
    f"{DOMAIN}/Search/Parsing/SearchParsingSupport.swift": """
enum SearchText {
    static func decodeEntities(_ raw: String) -> String { ArtistText.decodeEntities(raw) }
    static func splitArtists(_ raw: String) -> [String] { ArtistText.split(rawJoined: raw) }
}
""",
    f"{DOMAIN}/Discover/Parsing/DiscoverParsingSupport.swift": """
enum DiscoverText {
    static func clean(_ raw: String?) -> String { ArtistText.decode(raw ?? "") }
    static func splitArtists(_ raw: String?) -> [String] { ArtistText.split(rawJoined: clean(raw)) }
}
""",
    f"{CORE}/Policies/RetryPolicies.swift": """
enum RetryPolicies {
    static let maxAutomaticRetries = 1
    static func isRetryable(_ failure: AppFailure) -> Bool {
        switch failure {
        case .offline, .timeout, .decodeFailed: return true
        case .httpStatus(let status): return status == 408
        default: return false
        }
    }
    static func policy(attemptBudget: Duration? = nil) -> RetryPolicy { RetryPolicy() }
}
enum RetryRunner {
    static func run() async -> Result<Int, AppFailure> { .success(0) }
}
""",
    f"{DOMAIN}/Stream/SearchRescue.swift": """
struct SearchRescue {
    func rescueTargets() async {
        let request = SearchRequest(text: "x", scope: .all, page: 1, limit: 1, recordHistory: false)
        let alternates = outcome.alternates.keys.map { outcome.alternates[$0] ?? [] }
        _ = request
        _ = alternates
    }
}
""",
    f"{DOMAIN}/Stream/StreamEngine.swift": """
actor StreamEngine {
    func resolve(_ target: PlaybackTarget, quality: QualityTier) async {
        await resolve(target, quality: quality, upgradeForRequestedQuality: true)
    }
    func resolve(_ target: PlaybackTarget, quality: QualityTier,
                 upgradeForRequestedQuality: Bool) async {
        if !upgradeForRequestedQuality || QualityPicker.satisfies(ownSourced, want: quality) {
            return
        }
        if !upgradeForRequestedQuality || QualityPicker.satisfies(localAudio, want: quality) {
            return
        }
        if !upgradeForRequestedQuality || QualityPicker.satisfies(cacheAudio, want: quality) {
            return
        }
        diagnostics.record("stream.quality-below target=\\(target.trackID.key)")
        diagnostics.record("stream.cache-below-quality target=\\(target.trackID.key)")
        await resolveParallel(requireSatisfying: upgradeForRequestedQuality)
    }
    func rescueSearchBudget() -> Duration { TimeBudget.downloadRescueSearch }
    func rescueTargetsBuild() {
        let rescueTargets = targets + metadataSearchTargets(for: target, already: targets)
        _ = rescueTargets
    }
    func metadataSearchTargets(for target: PlaybackTarget, already: [PlaybackTarget]) -> [PlaybackTarget] {
        _ = adapters.contains(where: { $0.capabilities.searchesByMetadata })
        let seed = target.seed.metadataSeed(on: platform)
        _ = seed
        return []
    }
    func parallelTiming() {
        let timing: StreamTimingProfile = requireSatisfying ? .download : .playback
        _ = Self.race(adapter, seed: seed, quality: quality,
                      deadline: deadline, attemptBudget: timing.adapterAttempt)
        _ = RetryPolicies.policy(attemptBudget: timing.sniffAttempt)
        _ = timing
    }
    func resolveRescue() async {}
    func resolveParallel(requireSatisfying: Bool = false) async {
        let limit = min(candidates.count, 3)
        let rest = Array(candidates.dropFirst(limit))
        _ = await verify(rest)
        if let bestFirst = QualityPicker.best(verified, want: quality),
           !requireSatisfying || QualityPicker.satisfies(bestFirst, want: quality) {
            _ = bestFirst
        }
        _ = QualityPicker.best(verified + fallback, want: quality)
        _ = await RetryRunner.run()
        if let chosen = QualityPicker.best(rescued, want: quality) { _ = chosen }
    }
    func rescueBranch() async {
        if upgradeForRequestedQuality {
            _ = await resolveRescue()
        } else {
            for alternate in targets {
                _ = await resolveParallel(requireSatisfying: false)
            }
        }
    }
}
""",
    "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Search/SearchAdapters.swift": """
enum SearchAdapterRunner {
    static func run() async {
        _ = await RetryRunner.run(policy: RetryPolicies.policy(attemptBudget: TimeBudget.searchAttempt))
    }
}
""",
    "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Stream/StreamAdapterSupport.swift": """
enum StreamAdapterSupport {
    static func send(attemptBudget: Duration) async {
        _ = await RetryRunner.run(policy: RetryPolicies.policy(attemptBudget: attemptBudget))
    }
}
""",
    f"{CORE}/Policies/AppearancePolicies.swift": """
enum AppearanceTheme { static let light = Palette(background: AppearanceColor(red: 0.957, green: 0.937, blue: 0.898)) }
""",
    "ios-v3/App/Resources/LaunchScreen.storyboard": """
<color red="0.95686274509803915" green="0.93725490196078431" blue="0.89803921568627454" alpha="1" colorSpace="custom" customColorSpace="sRGB"/>
""",
    "ios-v3/App/Resources/Assets.xcassets/LaunchPaper.colorset/Contents.json": """
{ "colors": [ { "color": { "components": { "blue" : "0.898", "green" : "0.937", "red" : "0.957" } } } ] }
""",
    f"{CORE}/PlaylistImportCopy.swift": """
enum PlaylistImportCopy {
    static func sidebarSubtitle(count: Int) -> String { "" }
    static let emptyDescription = "在「发现页侧边栏 → 导入歌单」里粘贴分享链接"
}
""",
    f"{DOMAIN}/Discover/DiscoverPorts.swift": """
protocol DiscoverRepositoryProtocol {
    func neteasePlaylists(limit: Int, offset: Int) async -> Result<PlaylistSquarePage, Failure>
    func loadArtistSearch(keyword: String) async -> Result<[ArtistSummary], Failure>
    func artistSearch(keyword: String, limit: Int) async -> Result<[ArtistSummary], Failure>
}
extension DiscoverLimits {
    public static let neteasePlaylistDetailSongs = ImportPolicies.maxSongs
}
""",
    "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/PlaylistImport/NeteasePlaylistRemote.swift": """
enum NeteasePlaylistRemote {
    static func fetch(id: String, maxSongs: Int = ImportPolicies.maxSongs) async {
        _ = NeteasePlaylistParser.merge(page: page, fetched: [])
        _ = PlaylistImportEndpoints.neteaseSongDetail(ids: chunk)
    }
}
""",
    "ios-v3/App/DemoDiscoverS2.swift": """
enum DemoDiscoverFixturesS2 {
    static let neteaseDetailLoadedCount = 120
    static let neteaseDetailTotal = 120
}
""",
    f"{DOMAIN}/Discover/DiscoverEndpoints.swift": """
enum Endpoints {
    static func a() { _ = neteasePlaylistList(limit: 100, offset: 0); _ = kuwoArtistSearch(keyword: "x") }
}
""",
    f"{DOMAIN}/Discover/DiscoverRepository.swift": """
actor DiscoverRepository {
    func loadArtistSearch(keyword: String) async { _ = DiscoverArtistSearchRank.rank([], query: keyword) }
    func loadNeteasePlaylistSquare(page: Int) async {
        let offset = (pageNumber - 1) * 100
        let key = DiscoverCacheKey.neteaseSquare(page: pageNumber)
    }
    func loadNeteasePlaylistDetail(id: String) async {
        _ = await source.neteasePlaylistDetail(id: id, limit: DiscoverLimits.neteasePlaylistDetailSongs)
    }
    func loadArtistSongs(artistID: String, page: Int, force: Bool) async {
        let pageNumber = clampPage(page)
        let key = DiscoverCacheKey.artistSongs(artistID: artistID, page: pageNumber)
        if case .failure(let failure) = result {
            diagnostics.record("discover.artistSongs.fail artist=\\(artistID) page=\\(pageNumber)")
        }
    }
}
""",
    f"{DOMAIN}/Discover/Parsing/NeteaseDiscoverParser.swift": """
enum NeteaseDiscoverParser {
    static func parsePlaylistList() { let total = max(DiscoverJSON.number(root["total"]) ?? 0, items.count) }
    static func page() -> PlaylistSquarePage { PlaylistSquarePage(total: total, items: []) }
}
""",
    f"{DOMAIN}/Discover/Parsing/KuwoArtistParser.swift": """
enum KuwoArtistParser {
    static func parseSearchProfiles(_ data: Data) { let records = KuwoSearchParser.records(from: text) }
}
""",
    f"{DOMAIN}/Discover/DiscoverCache.swift": """
enum DiscoverCacheKey {
    static func file(page: Int) -> String { "square-netease-v2-p\\(page).json" }
    static func detail(id: String) -> String { "netease-playlist-v2-\\(id).json" }
}
""",
    "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Discover/NeteaseDiscoverAdapter.swift": """
struct NeteaseDiscoverAdapter {
    func neteasePlaylists(limit: Int, offset: Int) async {
        let clamped = min(max(limit, 1), 100)
        _ = DiscoverEndpoints.neteasePlaylistList(limit: clamped, offset: max(offset, 0))
        _ = DiscoverEndpoints.kuwoArtistSearch(keyword: "x")
    }
    func neteasePlaylistDetail(id: String, limit: Int) async {
        let outcome = await NeteasePlaylistRemote.fetch(id: id, maxSongs: limit)
    }
}
""",
    "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Discover/DiscoverAdapters.swift": """
struct Kuwo {
    let artistSongsGate: RequestPacingGate
    func artistSearch(keyword: String, limit: Int) async {
        _ = DiscoverEndpoints.kuwoArtistSearch(keyword: keyword)
    }
    func artistSongs() async {
        await artistSongsGate.waitTurn()
        let outcome = await DiscoverAdapterRunner.fetch(
            before: Deadline.after(TimeBudget.artistMoreRequest),
            policy: RetryPolicies.policy(attemptBudget: TimeBudget.artistMoreAttempt))
    }
}
enum DiscoverAdapterRunner {
    static func fetch() async {
        _ = await RetryRunner.run(policy: RetryPolicies.policy(attemptBudget: TimeBudget.discoverAttempt))
    }
}
""",
    "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/AppearanceThemeTests.swift": """
enum AppearanceThemeTests { static let x = AppearanceColor(red: 0.957, green: 0.937, blue: 0.898) }
""",
    "ios-v3/Packages/JZMusicAdapters/Tests/JZNetworkTests/RetryAdaptersTests.swift": """
final class RetryAdaptersTests {
    func testArtistMoreRetries503OnceThenSucceeds() async {}
    func testArtistMoreDoesNotRetry429Or403() async {}
    func testYaohuKuwoAdapterAcceptsSongTitleContainingTrackAndReturnsCandidate() async {}
}
""",
    "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/AllM810Tests.swift": "\n".join(
        f"func {name}() {{}}" for name in (
            "testArtistSearchRulesMatchFuzzyAliasAndSubsequence",
            "testSquareNeteaseProgressCopyDoesNotPretend30IsAll",
            "testRankOrdersExactPrefixContainThenSubsequence",
            "testRankDropsAliasLikeNoiseAndKeepsOnlyBestGroup",
            "testPreparedArtistSearchMatchesLegacyMatchScore",
            "testBestMatchUsesAliasAndFallsBackToNil",
            "testKuwoArtistProfileABSParser",
            "testNeteaseSquarePageTwoUsesOffsetAndCachesPerPage",
            "testArtistSearchRanksFuzzyResultsAndDoesNotCache",
            "testFilterArtistsUsesFuzzyNameEngine",
            "testArtistFilterIndexMatchesLegacyFilterAndSortsByCount",
            "testArtistDirectoryFuzzySearchByAlias",
            "testNeteaseSquareLoadsAllPages",
            "testSearchFiltersByArtistAndRemovedDownloadEntriesAreAbsent",
            "testMoreMenuImportOpensImportSheetAndLegacyEntriesAreAbsent",
            "testBannerPlaylistDetailLoadsAllSongs",
            "testSidebarImportEntryOpensImportPlaylistScreen",
            "testReentryClearsPreviousQueryAndAutoFocusesKeyboard",
            "testTapOutsideKeyboardDismissesKeyboard",
            "testDragOutsideKeyboardDismissesKeyboard",
            "testLocateButtonIsAvailableAndFindsCurrentDownload",
            "testOnlyManualLyricBrowsingShowsFixedCenterPlate",
            "testTapFlashTimelineExpandsThenFades",
            "testOpenArtistOpensArtistSongSheet",
            "testMultiArtistChooserMissingFallsBackToSearch",
            "testMultiArtistChooserPicksFoundArtistAndOpensDetail",
            "testArtistMoreRetries503OnceThenSucceeds",
            "testArtistMoreDoesNotRetry429Or403",
            "testSplitRawJoinedCollapsesSlashRunsAndKeepsLegacyAmpersandSplitting",
            "testSanitizeFoldsSlashRunsAndTrimsEdges",
            "testAdoptQueueReplacesWholeQueueAndKeepsCurrentPlayback",
            "testPrefetchReadyIsConsumedOnItemEndedWithoutResolve",
            "testTappingCurrentSongAdoptsNewQueueWithoutReloading",
            "testPrefetchTargetsActualShuffleNextIncludingReshuffle",
            "testStalePrefetchTokenAfterAdoptQueueSameIndexIsDropped",
            "testLoadMoreSuccessAppendsPageImmediately",
            "testDecodeUnicodeEscapesConsumesNestedBackslashLayers",
            "testKuwoSearchRealFixtureCleansNestedEscapedAmpersandToSlashLine",
            "testLoadMoreFailureIsImmediateWithoutArtificialWait",
            "testArtistMoreUsesDefaultOneRetryOnTransientFailure",
            "testKuwoArtistSongsPacesConsecutiveRequests",
            "testPacingGateSpacesConsecutiveTurnsByMinInterval",
            "testArtistSongsCachesEveryPageWithinDay",
            "testKuwoParsesAlbumCoverFromWebAlbumpicShort",
            "testBackfillsMissingCoverFromOtherPlatformSameSong",
            "testClearPickerInboxesRemovesOnlyPickerCopies",
            "testHeaderActionsAndSearchSitBelowBanner",
            "testHeaderCollapsesWhileScrollingAndKeepsControls",
            "testImportSheetChooseFileOpensSystemPicker",
            "testSearchKeepsHeaderBannerAndActionBarLikeFavorites",
            "testDownloadQualityUpgradeUsesCrossPlatformLossless",
            "testDownloadQualityRescueIsSkippedWhenOwnPlatformMeetsRequestedTier",
            "testDownloadQualityRescueKeepsOwnAudioWhenNoBetterTierExists",
            "testDownloadQualityRescuePicksBestAcrossAlternates",
            "testPlaybackResolveDoesNotWaitForCrossPlatformQualityUpgrade",
            "testResolveBudgetUsesDownloadResolveWindow",
            "testOnlyStartedOrFinishedDownloadsAreListed",
            "testOnlyUnstartedDownloadsHaveNoListedItems",
            "testSatisfiesRequiresRequestedTier",
            "testLosslessBeatsHighForLosslessRequestInAnyOrder",
            "testIsActiveStillCoversPreStartStatesForStateMachine",
            "testDownloadQualityResolveSkipsLowerTierPlaybackCacheAndFindsLossless",
            "testDownloadQualityResolveReusesCacheWhenItMeetsRequestedTier",
            "testPlaybackStillReusesLowerTierCache",
            "testDownloadQualityRescueSearchUsesEightSecondBudget",
            "testDownloadQualityRescueUsesMetadataSearchForPlatformsMissingFromSearch",
            "testPlaybackRescueDoesNotScanMetadataOnlyLegs",
            "testDownloadQualityLegUsesDownloadTimingProfileWhilePlaybackKeepsPlaybackProfile",
            "testStreamTimingProfilesKeepPlaybackAndDownloadSeparate",
            "testYaohuKuwoAdapterAcceptsSongTitleContainingTrackAndReturnsCandidate",
        )
    ) + "\n",
}


def _fixture(root: Path) -> None:
    (root / "ios-v3").mkdir(parents=True, exist_ok=True)
    for rel, text in BASE.items():
        path = root / rel
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")


def _replace(root: Path, rel: str, old: str, new: str) -> None:
    path = root / rel
    text = path.read_text(encoding="utf-8")
    if old not in text:
        raise SystemExit(f"夹具错误：{rel} 找不到 {old!r}")
    path.write_text(text.replace(old, new, 1), encoding="utf-8")


def _append(root: Path, rel: str, extra: str) -> None:
    path = root / rel
    path.write_text(path.read_text(encoding="utf-8") + extra, encoding="utf-8")


def _replace_all(root: Path, rel: str, old: str, new: str) -> None:
    """替换文件内全���出现（T52 后同一锚点在主视图与头部容器里各出现一次）。"""
    path = root / rel
    text = path.read_text(encoding="utf-8")
    if old not in text:
        raise SystemExit(f"夹具错误：{rel} 找不到 {old!r}")
    path.write_text(text.replace(old, new), encoding="utf-8")


def _write(root: Path, rel: str, text: str) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _remove(root: Path, rel: str) -> None:
    (root / rel).unlink()


def _remove_ios(root: Path) -> None:
    import shutil
    shutil.rmtree(root / "ios-v3")


def _run(root: Path) -> tuple[int, str]:
    proc = subprocess.run([sys.executable, str(GATE), "--root", str(root)],
                          capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=120)
    return proc.returncode, proc.stdout + proc.stderr


def _case(name: str, mutate, expect_red: bool = True) -> None:
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        _fixture(root)
        mutate(root)
        code, out = _run(root)
        if expect_red and code == 0:
            raise SystemExit(f"✘ {name}：应红但绿了\n{out}")
        if not expect_red and code != 0:
            raise SystemExit(f"✘ {name}：应绿但红了\n{out}")


def main() -> int:
    _case("T123 下载页回退全量 ForEach(model.sections)", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadsScreen.swift",
        "DownloadListPaging.page(sorted, limit: visibleLimit)",
        "ForEach(model.sections)"))
    _case("T126 listContent 多次重算 sortedVisibleItems", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadsScreen.swift",
        "let ordered = sortedVisibleItems",
        "let ordered = sortedVisibleItems\n        let again = sortedVisibleItems"))
    _case("T126 restCount 回退为每拍重排 sorted", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadsScreen.swift",
        "DownloadListPaging.restCount(visible: items)",
        "DownloadListPaging.restCount(ordered)"))
    _case("T126 下载页定位回退 sortedAll（顺序错位）", lambda r: _append(
        r, f"{FEATURES}/Download/DownloadsScreen.swift",
        "\nfunc locateRegression() { _ = DownloadListQuery.sortedAll(items) }\n"))
    _case("T123 分页策略删掉首屏 8 常量", lambda r: _replace(
        r, f"{CORE}/DownloadPaging.swift",
        "static let firstFrame = 8", "static let firstFrame = 80"))
    _case("T123 分页策略删掉 limitRevealing（定位扩窗）", lambda r: _replace(
        r, f"{CORE}/DownloadPaging.swift",
        "static func limitRevealing(index: Int, in ordered: [DownloadItem]) -> Int { 0 }", ""))
    _case("T123 展示顺序删掉 displayOrdered", lambda r: _replace(
        r, f"{CORE}/DownloadQueries.swift",
        "public static func displayOrdered(_ items: [DownloadItem]) -> [DownloadItem] {\n        items\n    }", ""))
    _case("齐全（M8-10 交互契约全部满足）", lambda r: None, expect_red=False)
    _case("无 ios-v3 跳过", _remove_ios, expect_red=False)

    _case("R1 普通按钮回退扩散亮带", lambda r: _append(
        r, f"{JZUI}/ButtonStyles.swift", "\nlet leaked = JZTapFlashBand(progress: 0, alpha: 0)\n"))
    _case("R1 行壳默认改成扩散", lambda r: _replace(
        r, f"{JZUI}/RowButton.swift", "feedback: JZRowFeedback = .standard",
        "feedback: JZRowFeedback = .diffuse"))
    _case("R1 行壳丢扩散亮带", lambda r: _replace(
        r, f"{JZUI}/RowButton.swift",
        "JZTapFlashBand(trigger: flashToken, reduceMotion: reduceMotion)", "EmptyView()"))
    _case("R1 亮带退回 SwiftUI 隐式动画", lambda r: _append(
        r, f"{JZUI}/TapFeedback.swift",
        "\nfunc leak() { withAnimation(.easeInOut(duration: 0.16)) {} }\n"))
    _case("R1 行壳自己用隐式动画驱动亮带", lambda r: _append(
        r, f"{JZUI}/RowButton.swift", "\nfunc leak() { withAnimation { flashToken += 1 } }\n"))
    _case("R1 亮带不按时间线采样", lambda r: _replace(
        r, f"{JZUI}/TapFeedback.swift",
        "TapFlashTimeline.sample(elapsed: 0, reduceMotion: reduceMotion)", "(1, 0.18)"))
    _case("R1 亮带不随触发标记重播", lambda r: _replace(
        r, f"{JZUI}/TapFeedback.swift", ".task(id: trigger)", ".task(id: 0)"))
    _case("R1 歌曲行回退普通按压", lambda r: _replace(
        r, f"{FEATURES}/Library/SongRow.swift", "feedback: .diffuse", "feedback: .standard"))
    _case("R1 歌手选择弹层套扩散亮带", lambda r: _append(
        r, f"{FEATURES}/Player/PlayerArtistSheet.swift", "\nlet x = JZRowShell(feedback: .diffuse) { EmptyView() }\n"))
    _case("R2 排序回退 FilterPill", lambda r: _replace(
        r, f"{FEATURES}/Discover/Detail/PlaylistSquareScreen.swift",
        "DiscoverSortSegmentedControl", "DiscoverFilterPill"))
    _case("R3 仓库回退只允许 p1", lambda r: _append(
        r, f"{DOMAIN}/Discover/DiscoverRepository.swift", "\nlet e = \"netease-square-page-unsupported\"\n"))
    _case("R3 缓存不升 v2", lambda r: _replace(
        r, f"{DOMAIN}/Discover/DiscoverCache.swift", "square-netease-v2-p", "square-netease-p"))
    _case("R3 适配器丢 offset", lambda r: _replace(
        r, "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Discover/NeteaseDiscoverAdapter.swift",
        "neteasePlaylistList(limit: clamped, offset: max(offset, 0))", "neteasePlaylistList(limit: clamped)"))
    _case("R4 歌手弹层不再查歌手大全", lambda r: _replace(
        r, f"{FEATURES}/Player/PlayerArtistSheet.swift", "loadArtistSearch(keyword: name)", "nil"))
    _case("R4/T27 多歌手 chooser 恢复可见标题头", lambda r: _append(
        r, f"{FEATURES}/Player/PlayerArtistSheet.swift", "\nlet header = Text(\"选择歌手\")\n"))
    _case("R4/T27 多歌手 chooser 丢旧版尺寸口径", lambda r: _replace(
        r, f"{FEATURES}/Player/PlayerArtistSheet.swift", "ArtistChooserMetrics", "ChooserSizes"))
    _case("R4 单歌手又走透明解析弹层", lambda r: _replace(
        r, f"{FEATURES}/Player/PlayerScreen.swift",
        "PlayerArtistResolver.resolve", "nil"))
    _case("R4 解析又分裂成第二份实现", lambda r: _replace(
        r, f"{FEATURES}/Player/PlayerArtistSheet.swift",
        "enum PlayerArtistResolver", "enum ArtistResolverCopy"))
    _case("R5 手势吞掉点击", lambda r: _replace(
        r, f"{JZUI}/KeyboardDismiss.swift", "cancelsTouchesInView = false", "cancelsTouchesInView = true"))
    _case("R6 音波不再 autoreverse", lambda r: _replace(
        r, f"{FEATURES}/Player/QueueSheet.swift", "repeatForever(autoreverses: true)",
        "repeatForever(autoreverses: false)"))
    _case("R7 歌词行挂回白色背景", lambda r: _append(
        r, f"{FEATURES}/Player/LyricLineRow.swift",
        "\nlet highlight = PlayerLayout.lyricHighlightFillOpacity\n"))
    _case("R7 自动跟随也显示中央白底", lambda r: _replace(
        r, f"{FEATURES}/Player/LyricsList.swift",
        "LyricsHighlightPolicy.showsCenterPlate(manual: manual)",
        "LyricsHighlightPolicy.showsCenterPlate(manual: true)"))
    _case("R7 歌词中央固定白底丢失", lambda r: _replace(
        r, f"{FEATURES}/Player/LyricsList.swift", "lyricCenterPlate()", "EmptyView()"))
    _case("R7 策略改成非手动也显示白底", lambda r: _replace(
        r, f"{CORE}/Policies/LyricsHighlightPolicy.swift",
        "showsCenterPlate(manual: Bool) -> Bool { manual }",
        "showsCenterPlate(manual: Bool) -> Bool { true }"))
    _case("R8 米纸底回退亮白", lambda r: _replace(
        r, f"{CORE}/Policies/AppearancePolicies.swift", "0.957", "0.980"))
    _case("R9 设置页恢复导入入口", lambda r: _append(
        r, f"{FEATURES}/Settings/SettingsScreen.swift", "\nstruct SettingsPlaylistSection { let playlistImport: Int }\n"))
    _case("R9 侧栏丢导入入口", lambda r: _replace(
        r, f"{FEATURES}/Shell/SidebarOverlay.swift", "sidebar.playlistImport.entry", "sidebar.import"))
    _case("R10 搜索入口回退 NavigationLink", lambda r: _replace(
        r, f"{FEATURES}/Discover/Home/DiscoverScreen.swift", "Button(action: onOpenSearch)",
        "NavigationLink(value: DiscoverRoute.search(keyword: nil, scope: .all))"))
    _case("R10 发现标题丢 DISCOVER", lambda r: _replace(
        r, f"{FEATURES}/Discover/Home/DiscoverScreen.swift", 'Text("DISCOVER")', 'Text("发现")'))
    _case("R11 下载页头回退歌手筛选入口", lambda r: _append(
        r, f"{FEATURES}/Download/DownloadHeader.swift",
        "\nfunc artistBar() { Button(\"全部歌手\") {} }\n"))
    _case("R11 下载页回退保存位置", lambda r: _append(
        r, f"{FEATURES}/Download/DownloadsScreen.swift",
        "\nlet legacy = \"downloads.saveLocation\"\n"))
    _case("R11 下载页回退左侧导入按钮", lambda r: _append(
        r, f"{FEATURES}/Download/DownloadsScreen.swift",
        "\nlet legacy = \"downloads.importEntry\"\n"))
    _case("R11 恢复已删的歌手筛选弹层文件", lambda r: _write(
        r, f"{FEATURES}/Download/DownloadArtistPickerSheet.swift",
        "struct DownloadArtistPickerSheet {}\n"))
    _case("R13 点行先等起播再开播放页", lambda r: _replace(
        r, f"{FEATURES}/Player/PlayerModel.swift",
        "openPlayer()\n        _ = await starter.play", "_ = await starter.play"))
    _case("R13 队列弹层不再居中当前曲", lambda r: _replace(
        r, f"{FEATURES}/Player/QueueSheet.swift", "anchor: .center", "anchor: .top"))
    _case("R13 播放页回退加载小字", lambda r: _append(
        r, f"{FEATURES}/Player/ProgressPane.swift",
        "\nlet legacy = \"player.resolving\"\n"))
    _case("R13 搜索页转场同帧聚焦", lambda r: _append(
        r, f"{FEATURES}/Search/SearchScreen.swift",
        "\nfunc legacy() async { await Task.yield()\n focused = true }\n"))
    _case("R13 搜索范围容器挂回 search.scope 标识", lambda r: _append(
        r, f"{FEATURES}/Search/SearchHeader.swift",
        "\nlet legacy = Text(\"x\").accessibilityIdentifier(\"search.scope\")\n"))
    _case("R13 体积文案回退 megabytes", lambda r: _append(
        r, f"{CORE}/DownloadQueries.swift",
        "\nextension ByteText { static func megabytes(_ b: Int64) -> String { \"\" } }\n"))
    _case("R13 网易歌单详情回退只读 tracks 的旧 parser", lambda r: _replace(
        r, "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Discover/NeteaseDiscoverAdapter.swift",
        "NeteasePlaylistRemote.fetch(id: id, maxSongs: limit)",
        "NeteaseDiscoverParser.parsePlaylistDetail(data, requestedID: id, limit: limit)"))
    _case("R13 网易歌单详情 limit 回退 100", lambda r: _replace(
        r, f"{DOMAIN}/Discover/DiscoverPorts.swift",
        "neteasePlaylistDetailSongs = ImportPolicies.maxSongs",
        "neteasePlaylistDetailSongs = 100"))
    _case("R13 Demo 网易详情夹具回退 100", lambda r: _replace(
        r, "ios-v3/App/DemoDiscoverS2.swift",
        "neteaseDetailLoadedCount = 120", "neteaseDetailLoadedCount = 100"))
    _case("R13 网易歌单详情缓存键回退 v1", lambda r: _replace(
        r, f"{DOMAIN}/Discover/DiscoverCache.swift",
        "netease-playlist-v2-", "netease-playlist-"))
    _case("R13 自动重试上限改成 3 次", lambda r: _replace(
        r, f"{CORE}/Policies/RetryPolicies.swift",
        "maxAutomaticRetries = 1", "maxAutomaticRetries = 3"))
    _case("R13 补源忽略 alternates", lambda r: _replace(
        r, f"{DOMAIN}/Stream/SearchRescue.swift",
        "outcome.alternates.keys.map { outcome.alternates[$0] ?? [] }", "[]"))
    _case("R13 取流只验前 3 条不兜底", lambda r: _replace(
        r, f"{DOMAIN}/Stream/StreamEngine.swift", "dropFirst(limit)", "dropFirst(candidates.count)"))
    _case("R13 发现页请求绕过 RetryRunner", lambda r: _replace(
        r, "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Discover/DiscoverAdapters.swift",
        "RetryRunner.run(policy: RetryPolicies.policy(attemptBudget: TimeBudget.discoverAttempt))",
        "transport.send(request)"))
    _case("R13 搜索请求绕过 RetryRunner", lambda r: _replace(
        r, "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Search/SearchAdapters.swift",
        "RetryRunner.run(policy: RetryPolicies.policy(attemptBudget: TimeBudget.searchAttempt))",
        "transport.send(request)"))
    _case("R13 取流腿绕过 RetryRunner", lambda r: _replace(
        r, "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Stream/StreamAdapterSupport.swift",
        "RetryRunner.run(policy: RetryPolicies.policy(attemptBudget: attemptBudget))",
        "transport.send(request)"))
    _case("R14/T40 显示更多重新加档重试", lambda r: _append(
        r, f"{CORE}/Policies/RetryPolicies.swift",
        "\nlet legacy = artistMorePolicy()\n"))
    _case("R14/T28 全选留回 toolbar", lambda r: _append(
        r, f"{FEATURES}/Download/DownloadsScreen.swift",
        "\nlet legacy = \"downloads.selectAll\"\n"))
    _case("R14/T29 搜索解析自带第二套清洗", lambda r: _append(
        r, f"{DOMAIN}/Search/Parsing/SearchParsingSupport.swift",
        "\nlet legacy = \"x\".replacingOccurrences(of: \"//\", with: \"/\")\n"))
    _case("R14/T29 清洗引擎缺失", lambda r: _remove(
        r, f"{CORE}/ArtistText.swift"))
    _case("R14/T30 确认层等删除完才关", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadsScreen.swift",
        "asksDelete = false\n            Task { await model.deleteSelected() }",
        "Task {\n                await model.deleteSelected()\n                asksDelete = false\n            }"))
    _case("R14/T30 删除没有进度投影", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadModel.swift",
        "deleteProgress = DownloadDeleteProgress", "ignored = DownloadDeleteProgress"))
    _case("R15/T40 显示更多重新加回 10s 假窗口", lambda r: _append(
        r, f"{DOMAIN}/Discover/ArtistDetailModel.swift",
        "\nlet legacy = failureVisibilityWindow\n"))
    _case("R15/T40 显示更多重新加档重试", lambda r: _append(
        r, f"{CORE}/Policies/RetryPolicies.swift",
        "\nlet legacy = artistMoreRetries\n"))
    _case("R15/T40 酷我显示更多绕过节流闸", lambda r: _replace(
        r, "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Discover/DiscoverAdapters.swift",
        "await artistSongsGate.waitTurn()", "await Task.yield()"))
    _case("R15/T40 歌手歌曲只缓存第 1 页", lambda r: _replace(
        r, f"{DOMAIN}/Discover/DiscoverRepository.swift",
        "DiscoverCacheKey.artistSongs(artistID: artistID, page: pageNumber)",
        "DiscoverCacheKey.artistSongs(artistID: artistID, page: 1)"))
    _case("R15/T35 歌手弹层恢复底部留白", lambda r: _append(
        r, f"{FEATURES}/Player/PlayerArtistSheet.swift", "\nlet legacy = card.padding(.bottom, 24)\n"))
    _case("R15/T41 歌手弹层底色回退 0.86", lambda r: _replace(
        r, f"{JZUI}/DesignTokens.swift",
        "floatingDarkSurface = Color.black",
        "floatingDarkSurface = Color.black.opacity(0.86)"))
    _case("R15/T35 歌手弹层去掉显式全宽", lambda r: _replace(
        r, f"{FEATURES}/Player/PlayerArtistSheet.swift",
        "card.frame(maxWidth: .infinity).background", "card.background"))
    _case("R15/T49 下载页回退 autoPick 入口", lambda r: _append(
        r, f"{FEATURES}/Download/DownloadsScreen.swift",
        "\nlet legacy = ImportSheet(model: library, autoPick: true) { }\n"))
    _case("R15/T49 下载页入口又直接 pick（不先开导入页）", lambda r: _append(
        r, f"{FEATURES}/Download/DownloadsScreen.swift",
        "\nfunc directPick(_ library: LocalLibraryModel) { Task { _ = await library.pickAndBeginImport() } }\n"))
    _case("R15/T49 导入页又自动弹选择器", lambda r: _append(
        r, f"{FEATURES}/Download/ImportSheet.swift", "\nlet legacy = autoPick\n"))
    _case("R15/T49 下载页入口丢掉 ImportSheet", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadsScreen.swift",
        "ImportSheet(model: library) { }", ""))
    _case("R15/T49 下载页导入入口不走 showsImport", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadsScreen.swift",
        "showsImport = true", "showsImport = false"))
    _case("R15/T49 头部搜索框不在固定头部", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadHeaderContainer.swift",
        "DownloadSearchRow(model: model, focus: focus)", ""))
    _case("R15/T51 胶囊行丢定位标识", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadHeader.swift",
        "downloads.locate", "downloads.jump"))
    _case("R15/T51 胶囊行回退成非收藏页样式", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadHeader.swift",
        "Capsule()", "RoundedRectangle(cornerRadius: 12)"))
    _case("R15/T51 多选塞回头图下方操作行", lambda r: _append(
        r, f"{FEATURES}/Download/DownloadHeader.swift",
        '\nlet legacyEdit = "downloads.edit"\n'))
    _case("R15/T51 多选不在导航栏右上", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadsScreen.swift",
        "ToolbarItemGroup(placement: .topBarTrailing)", "ToolbarItemGroup(placement: .topBarLeading)"))
    _case("R15/T51 丢掉操作行容器", lambda r: _replace_all(
        r, f"{FEATURES}/Download/DownloadHeaderContainer.swift",
        "DownloadActionBar(", "DownloadButtons("))
    _case("R15/T60 下载页搜索聚焦又条件隐藏头部", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadHeaderContainer.swift",
        "DownloadSearchRow(model: model, focus: focus)",
        "if !focus.wrappedValue { DownloadSearchRow(model: model, focus: focus) }"))
    _case("R15/T60 下载页搜索框丢掉焦点绑定", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadHeader.swift",
        ".focused(focus)", ".focused(nil)"))
    _case("R15/T50 头部不再随滚动驱动", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadsScreen.swift",
        "HeaderScrollCollapseObserver", "LegacyObserver"))
    _case("R15/T50 头部收缩写死（不随滚动）", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadHeaderContainer.swift",
        "DownloadHeader(model: model, collapse: headerCollapse)", "DownloadHeader(model: model, collapse: 1)"))
    _case("R15/T50 头部退回阈值布尔开关", lambda r: _append(
        r, f"{FEATURES}/Download/DownloadsScreen.swift",
        "\nlet headerCollapsed = false\n"))
    _case("R15/T50 头部用 withAnimation 跳变", lambda r: _append(
        r, f"{FEATURES}/Download/DownloadsScreen.swift",
        "\nfunc legacyJump() { withAnimation { headerCollapse = 1 } }\n"))
    _case("R15/T50 DownloadHeader 退回布尔 compact", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadHeader.swift",
        "collapse: CGFloat", "compact: Bool"))
    _case("R15/T50 紧凑摘要条丢失", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadHeader.swift",
        "compactLine", "hiddenBar"))
    _case("R15/T50 展开/紧凑两套文字重复暴露无障碍", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadHeader.swift",
        "accessibilityHidden(collapse < 0.5)", "accessibilityHidden(false)"))
    _case("R15/T50 丢掉滚动进度策略", lambda r: _replace(
        r, f"{FEATURES}/Discover/Shared/HeaderScrollCollapse.swift",
        "DownloadHeaderScrollPolicy.progress", "legacyProgress"))
    _case("R15/T52 回退整页 @State headerCollapse 每帧重算", lambda r: _append(
        r, f"{FEATURES}/Download/DownloadsScreen.swift",
        "\n@State private var headerCollapse: CGFloat = 0\n"))
    _case("R15/T52 回退线性 120pt 短行程", lambda r: _replace(
        r, f"{CORE}/Policies/DownloadHeaderScrollPolicy.swift",
        "public static let collapseDistance: Double = 240",
        "public static let collapseDistance: Double = 120"))
    _case("R15/T52 丢掉可观察状态（退回普通类）", lambda r: _replace(
        r, f"{FEATURES}/Discover/Shared/HeaderScrollCollapse.swift",
        "@Observable\nfinal class HeaderScrollCollapseState",
        "final class HeaderScrollCollapseState"))
    _case("R15/T54 下载页回退自带第二套观察器", lambda r: _append(
        r, f"{FEATURES}/Download/DownloadsScreen.swift",
        "\nprivate struct DownloadsScrollCollapseObserver: ViewModifier {}\n"))
    _case("R15/T54 发现列表骨架回退整页 @State headerCollapse", lambda r: _append(
        r, f"{FEATURES}/Discover/Shared/DiscoverListScaffold.swift",
        "\n@State private var headerCollapse: CGFloat = 0\n"))
    _case("R15/T54 发现列表骨架在 body 直接读 collapse（整页重算）", lambda r: _replace(
        r, f"{FEATURES}/Discover/Shared/DiscoverListScaffold.swift",
        "CollapsingHero(state: headerScroll, builder: hero)",
        "hero(state.collapse)"))
    _case("R15/T54 榜单页不再把 collapse 传给标题", lambda r: _replace(
        r, f"{FEATURES}/Discover/Detail/ChartSongsScreen.swift",
        "collapse: collapse", "collapse: 0"))
    _case("R15/T54 网易歌单详情不再把 collapse 传给 hero", lambda r: _replace(
        r, f"{FEATURES}/Discover/Detail/NeteasePlaylistDetailScreen.swift",
        "collapse: collapse", "collapse: 0"))
    _case("R15/T54 B 站页不再把 collapse 传给标题", lambda r: _replace_all(
        r, f"{FEATURES}/Discover/Detail/BiliChartScreen.swift",
        "collapse: collapse", "collapse: 0"))
    _case("R15/T54 最新单曲页不再把 collapse 传给标题", lambda r: _replace(
        r, f"{FEATURES}/Discover/Detail/NewSongsScreen.swift",
        "collapse: collapse", "collapse: 0"))
    _case("R15/T54 酷我歌单详情不再把 collapse 传给 hero", lambda r: _replace(
        r, f"{FEATURES}/Discover/Detail/PlaylistDetailScreen.swift",
        "collapse: collapse", "collapse: 0"))
    _case("R15/T54 歌手页不再把 collapse 传给 hero", lambda r: _replace(
        r, f"{FEATURES}/Discover/Detail/ArtistDetailScreen.swift",
        "collapse: collapse", "collapse: 0"))
    _case("R15/T54 已导入歌单详情不再把 collapse 传给 hero", lambda r: _replace(
        r, f"{FEATURES}/Library/MyPlaylists/ImportedPlaylistDetailScreen.swift",
        "collapse: collapse", "collapse: 0"))
    _case("R15/T54 歌单详情头图不再缩封面", lambda r: _replace_all(
        r, f"{FEATURES}/Discover/Detail/PlaylistDetailHero.swift",
        "compactArtworkSide", "playlistCoverSide"))
    _case("R15/T54 歌手页头像不再缩", lambda r: _replace_all(
        r, f"{FEATURES}/Discover/Detail/ArtistDetailHero.swift",
        "compactArtworkSide", "artistAvatarSide"))
    _case("R15/T54 收藏页回退整页 @State headerCollapse", lambda r: _replace(
        r, f"{FEATURES}/Library/FavoritesScreen.swift",
        "@State private var headerScroll = HeaderScrollCollapseState()",
        "@State private var headerCollapse: CGFloat = 0\n    @State private var headerScroll = HeaderScrollCollapseState()"))
    _case("R15/T54 收藏页不再走共享观察器", lambda r: _replace(
        r, f"{FEATURES}/Library/FavoritesScreen.swift",
        "HeaderScrollCollapseObserver", "LegacyObserver"))
    _case("R15/T54 收藏页收起后丢掉 screen.favorites", lambda r: _replace(
        r, f"{FEATURES}/Library/FavoritesScreen.swift",
        'collapse >= 0.5 ? "screen.favorites"', 'collapse >= 0.5 ? "favorites.collapsed"'))
    _case("R15/T96 收藏页短列表回退成会回弹", lambda r: _replace(
        r, f"{FEATURES}/Library/FavoritesScreen.swift",
        ".scrollBounceBehavior(.basedOnSize)", ""))
    _case("R15/T96 头部收缩又直接跟回弹位移", lambda r: _replace(
        r, f"{FEATURES}/Discover/Shared/HeaderScrollCollapse.swift",
        "DownloadHeaderScrollPolicy.clampedOffset(", "DownloadHeaderScrollPolicy.easeOut("))
    _case("R15/T97 纯音乐空态又显示留言框图标", lambda r: _replace(
        r, f"{FEATURES}/Player/LyricsPane.swift",
        "showsIcon: false", "showsIcon: true"))
    _case("R15/T97 留言框图标不受 showsIcon 控制", lambda r: _replace(
        r, f"{FEATURES}/Player/LyricsPane.swift",
        "if showsIcon {", "if true {"))
    _case("R15/T52 滚动更新不再走状态对象", lambda r: _replace_all(
        r, f"{FEATURES}/Download/DownloadsScreen.swift",
        "headerScroll.update(offset: offset)", "legacyOffset(offset)"))
    _case("R15/T52 滚动策略去掉 ease-out", lambda r: _replace(
        r, f"{CORE}/Policies/DownloadHeaderScrollPolicy.swift",
        "return t * (2 - t)", "return t"))
    _case("R15/T53 导入页等待态丢掉", lambda r: _replace(
        r, f"{FEATURES}/Download/ImportSheet.swift",
        "if model.isPicking {", "if false {"))
    _case("R15/T53 导入页取消提示丢掉", lambda r: _replace(
        r, f"{FEATURES}/Download/ImportSheet.swift",
        "else if model.pickerCancelled {", "else if false {"))
    _case("R15/T53 导入进度条退回单阶段归零", lambda r: _replace(
        r, f"{FEATURES}/Download/ImportSheet.swift",
        "ProgressView(value: progress.totalFraction)", "ProgressView(value: progress.fraction)"))
    _case("R15/T53 选择器在途按钮未禁用", lambda r: _replace(
        r, f"{FEATURES}/Download/ImportSheet.swift",
        ".disabled(model.isImporting || model.isPicking)", ".disabled(model.isImporting)"))
    _case("R15/T53 首帧回退 importing", lambda r: _replace(
        r, f"{FEATURES}/Download/LocalLibraryModel.swift",
        "ImportProgress(phase: .acquiring, finished: 0, total: urls.count)",
        "ImportProgress(phase: .importing, finished: 0, total: urls.count)"))
    _case("R15/T53 isPicking 又藏回 @ObservationIgnored", lambda r: _append(
        r, f"{FEATURES}/Download/LocalLibraryModel.swift",
        "\n@ObservationIgnored private var isPicking = false\n"))
    _case("R15/T53 取消不记取消提示", lambda r: _replace(
        r, f"{FEATURES}/Download/LocalLibraryModel.swift",
        "case .cancelled:\n            pickerCancelled = true",
        "case .cancelled:\n            break"))
    _case("R15/T53 totalFraction 丢掉 acquiring 前半段", lambda r: _replace(
        r, f"{DOMAIN}/LocalLibrary/LocalImportModels.swift",
        "case .acquiring: return 0.5 * done", "case .acquiring: return done"))
    _case("R15/T36 选择器退场前就回调 picked", lambda r: _replace(
        r, "ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform/DocumentPickerLive.swift",
        "self.finish(.picked(picked))", "self.finish(.cancelled)"))
    _case("R15/T43 选择器重新加回高层窗口等待（延迟根因）", lambda r: _append(
        r, "ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform/DocumentPickerLive.swift",
        "\nfunc legacyWait() { let _ = scene.windows.contains { $0.windowLevel > .normal } }\n"))
    _case("R15/T43 present 前不清理 picker Inbox", lambda r: _replace(
        r, "ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform/DocumentPickerLive.swift",
        "await clearPickerInbox()", "await Task.yield()"))
    _case("R15/T43 下载页重新用 SwiftUI Menu", lambda r: _append(
        r, f"{FEATURES}/Download/DownloadsScreen.swift",
        "\nfunc legacyMenu() { let _ = Menu { Button(\"x\") {} } }\n"))
    _case("R15/T43 清理策略函数丢失", lambda r: _replace(
        r, f"{CORE}/Policies/LocalLibraryPolicies.swift",
        "hasSuffix(\"-Inbox\")", "hasSuffix(\"-Other\")"))
    _case("R15/T42 酷我搜索重新丢弃封面字段", lambda r: _replace(
        r, f"{DOMAIN}/Search/Parsing/KuwoSearchParser.swift",
        'coverURL: albumCoverURL(record["web_albumpic_short"])', "coverURL: nil"))
    _case("R15/T42 酷我搜索改用横图字段当封面", lambda r: _append(
        r, f"{DOMAIN}/Search/Parsing/KuwoSearchParser.swift",
        '\nlet legacy = record["MVPIC"]\n'))
    _case("R15/T42 搜索页不再传展示封面", lambda r: _replace(
        r, f"{FEATURES}/Search/SearchScreen.swift",
        "artworkURL: model.displayCovers[row.id]", "artworkURL: nil"))
    _case("R15/T42 回填不再过身份闸", lambda r: _replace(
        r, f"{DOMAIN}/Search/SearchCoverBackfill.swift",
        "CoverMatch.pickFirstCoverURL(from: candidates, for: song)", "candidates.first?.coverURL"))
    _case("R15/T37 多重转义解码回退单层", lambda r: _replace(
        r, f"{CORE}/ArtistText.swift",
        "let escape = escapeCode(scalars, startingAt: 0)", "let escape = nil"))
    _case("R14/T32 同曲再点又走 startQueue", lambda r: _replace(
        r, f"{DOMAIN}/Playback/QueueStarter.swift",
        "if await engine.snapshot().canAdoptQueue(for: tapped) {", "if false {"))
    _case("R14/T33 预取窗口回退 20-30 秒", lambda r: _replace(
        r, f"{CORE}/Policies/PlaybackPolicies.swift",
        "prefetchWindowSeconds: ClosedRange<Double> = 1...20",
        "prefetchWindowSeconds: ClosedRange<Double> = 20...30"))
    _case("R14/T33 预取结果不再被消费", lambda r: _replace(
        r, f"{CORE}/PlaybackReducer+Prefetch.swift",
        "func startWithPrefetchedAudio", "func startWithFreshResolve"))
    _case("R14/T33 预取结果不再校验 token", lambda r: _replace(
        r, f"{CORE}/PlaybackReducer.swift",
        "guard state.prefetch.token == token, state.prefetch.index == index,",
        "guard true, state.prefetch.index == index,"))
    _case("R12 丢回归测试", lambda r: _replace(
        r, "ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/AllM810Tests.swift",
        "testNeteaseSquareLoadsAllPages", "testNeteaseSquareOnly30"))

    # R16 T67/T68/T69（2026-12-29 下载三项反馈）
    _case("R16/T67 下载弹窗回退整屏不透明盖住页面", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadEntry.swift",
        "                Color.black.opacity(0.45)\n", "                Palette.background\n"))
    _case("R16/T67 下载弹窗回退左右/底部留白浮卡", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadEntry.swift",
        ".frame(maxWidth: .infinity)", ".frame(maxWidth: .infinity).padding(.horizontal, Spacing.l)"))
    _case("R16/T67 下载三档回退旧的三块大按钮", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadPanel.swift",
        "Text(FailureCopy.qualityHint(tier))", "Text(tier.displayName)"))
    _case("R16/T67 下载面板回退四周圆角浮卡", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadPanel.swift",
        "bottomLeadingRadius: 0", "bottomLeadingRadius: Radius.sheet"))
    _case("R16/T67 下载面板丢底部安全区", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadPanel.swift",
        ".ignoresSafeArea(edges: .bottom)", ".padding(.bottom, Spacing.l)"))
    _case("R16/T68 下载链档位不足不再跨平台补源", lambda r: _replace(
        r, f"{DOMAIN}/Stream/StreamEngine.swift",
        "upgradeForRequestedQuality: true", "upgradeForRequestedQuality: false"))
    _case("R16/T68 下载链不看是否满足所选档", lambda r: _replace(
        r, f"{DOMAIN}/Stream/StreamEngine.swift",
        "QualityPicker.satisfies(ownSourced, want: quality)", "true"))
    _case("R16/T68 下载链复用低于所选档的播放缓存", lambda r: _replace(
        r, f"{DOMAIN}/Stream/StreamEngine.swift",
        "QualityPicker.satisfies(cacheAudio, want: quality)", "true"))
    _case("R16/T68 选无损时 320k 与无损打平", lambda r: _replace(
        r, f"{CORE}/StreamRules.swift",
        "want == .lossless ? StreamPolicies.tierBonus - StreamPolicies.losslessPenalty",
        "StreamPolicies.tierBonus"))
    _case("R16/T68 下载解析退回播放 8s 预算", lambda r: _replace(
        r, f"{CORE}/Time.swift",
        "downloadResolve = Duration.seconds(25)", "downloadResolve = Duration.seconds(8)"))
    _case("R16/T68 DownloadEngine 不用 downloadResolve", lambda r: _replace(
        r, f"{DOMAIN}/Download/DownloadEngine.swift",
        "TimeBudget.downloadResolve", "TimeBudget.firstAudio"))
    _case("R16/T68 下载选档前 3 条未达所选档不再验剩余候选", lambda r: _replace_all(
        r, f"{DOMAIN}/Stream/StreamEngine.swift",
        "requireSatisfying: upgradeForRequestedQuality", "requireSatisfying: false"))
    _case("R16/T68 在线播放补源改成等全部候选（F1 回退）", lambda r: _replace(
        r, f"{DOMAIN}/Stream/StreamEngine.swift",
        "if upgradeForRequestedQuality {", "if true {"))
    _case("R16/T69 等确认也算进行中", lambda r: _replace(
        r, f"{CORE}/Download.swift",
        "case .downloading, .verifying:", "case .downloading, .verifying, .awaitingConfirmation:"))
    _case("R16/T69 下载角标退回 isActive 口径", lambda r: _append(
        r, f"{FEATURES}/Download/DownloadModel.swift",
        "\nlet legacyBadge = items.filter { $0.status.isActive }.count\n"))
    _case("R16/T69 下载页空态退回未过滤 items", lambda r: _replace(
        r, f"{FEATURES}/Download/DownloadsScreen.swift",
        "if !model.hasListedItems", "if model.items.isEmpty"))

    # R17 T74（2026-12-29 老板 14:26）：下载选档查全所有可查音源 + 下载专用时间档案
    _case("R17/T74 下载选档不再补查按元数据找歌的腿", lambda r: _replace(
        r, f"{DOMAIN}/Stream/StreamEngine.swift",
        "targets + metadataSearchTargets(for: target, already: targets)", "targets"))
    _case("R17/T74 补查不走元数据空 id 种子工厂", lambda r: _replace(
        r, f"{DOMAIN}/Stream/StreamEngine.swift",
        "metadataSeed(on: platform)", "TrackSeed(platform: platform, platformID: \"\")"))
    _case("R17/T74 妖狐腿不再声明按元数据找歌", lambda r: _replace(
        r, "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Stream/KuwoKugouAdapters.swift",
        "searchesByMetadata: true", "searchesByMetadata: false"))
    _case("R17/T74 妖狐腿身份标题退回长展示串 songtitle", lambda r: _replace(
        r, "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Stream/KuwoKugouAdapters.swift",
        'string(data, "name")', 'string(data, "songtitle")'))
    _case("R17/T74 下载选档退回播放的时间档案", lambda r: _replace(
        r, f"{DOMAIN}/Stream/StreamEngine.swift",
        "let timing: StreamTimingProfile = requireSatisfying ? .download : .playback",
        "let timing: StreamTimingProfile = .playback"))
    _case("R17/T74 下载选档单次尝试退回播放预算", lambda r: _replace(
        r, "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Stream/StreamAdapterSupport.swift",
        "RetryPolicies.policy(attemptBudget: attemptBudget)",
        "RetryPolicies.policy(attemptBudget: TimeBudget.streamAdapterAttempt)"))
    _case("R17/T74 下载解析退回 15s", lambda r: _replace(
        r, f"{CORE}/Time.swift",
        "downloadResolve = Duration.seconds(25)", "downloadResolve = Duration.seconds(15)"))

    print("G36 考试：全部通过")
    return 0


if __name__ == "__main__":
    sys.exit(main())
