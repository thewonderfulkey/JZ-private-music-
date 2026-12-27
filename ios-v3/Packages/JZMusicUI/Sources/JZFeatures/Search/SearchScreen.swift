import SwiftUI
import JZCore
import JZDomain
import JZUI

@MainActor
public struct SearchScreen: View {
    @State private var model: SearchModel
    @FocusState private var focused: Bool
    private let favorites: FavoriteModel
    private let downloads: DownloadModel?
    private let initialKeyword: String?
    private let initialScope: SearchScope?
    private let currentTrack: DisplayedTrack?
    private let onSelect: ([DisplayedTrack], TrackID) -> Void

    @State private var locator = JZListLocator()
    @State private var didCompleteTransition = false
    @State private var wantsAutoFocus = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(model: SearchModel,
                favorites: FavoriteModel,
                downloads: DownloadModel? = nil,
                initialKeyword: String? = nil,
                initialScope: SearchScope? = nil,
                currentTrack: DisplayedTrack? = nil,
                onSelect: @escaping ([DisplayedTrack], TrackID) -> Void = { _, _ in }) {
        _model = State(initialValue: model)
        self.favorites = favorites
        self.downloads = downloads
        self.initialKeyword = initialKeyword
        self.initialScope = initialScope
        self.currentTrack = currentTrack
        self.onSelect = onSelect
    }

    public var body: some View {
        // U34：结果态定位要滚到行（ScrollViewReader 包住 header + content，proxy 给 header 的定位按钮用）。
        ScrollViewReader { proxy in
            VStack(spacing: 0) {
                SearchHeader(model: model,
                             focused: $focused,
                             showsLocate: model.phase == .results,
                             onLocate: { locate(proxy: proxy) })
                // B-1：联想浮层覆盖在历史/结果之上（旧版 ZStack(alignment: .top) 同款），不替换底层内容。
                ZStack(alignment: .top) {
                    content(proxy: proxy)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    if model.showsSuggestions {
                        SearchSuggestionsOverlay(suggestions: model.suggestions) { suggestion in
                            focused = false
                            model.chooseSuggestion(suggestion)
                        }
                        // 旧版 `suggestionPanel`：锚点在浮层顶部（向下展开），不再从上方滑入；Reduce Motion 只淡入。
                        .transition(reduceMotion
                                    ? .opacity
                                    : .opacity.combined(with: .scale(scale: SearchLayout.suggestionPopScale,
                                                                    anchor: .top)))
                        .zIndex(1)
                    }
                }
                .animation(reduceMotion ? .easeOut(duration: MotionPolicies.reduceMotionFade)
                                        : .spring(response: MotionPolicies.suggestionPopResponse,
                                                  dampingFraction: MotionPolicies.suggestionPopDamping),
                           value: model.showsSuggestions)
            }
            .background(Palette.background.ignoresSafeArea())
            // U53：定位失败 Toast 1.8s（旧版 SongLocator.flashToast）。
            .jzToast(locator.toast)
        }
        .navigationTitle("搜索")
        .navigationBarTitleDisplayMode(.inline)
        // 程序化搜索（Intent/深链/播放页歌手）：路由带上关键词时由搜索页提交一次（空词不提交；
        // 落值期间的联想/自动重搜已被 `SearchModel` 抑制，避免重复搜）。首次 nil（搜索入口）只读历史。
        .task(id: taskIdentity) {
            await model.loadHistory()
            if let keyword = initialKeyword, !keyword.isEmpty {
                await model.submit(keyword: keyword, scope: initialScope)
            } else {
                // M8-10 T14：从发现页搜索入口进入（无关键词/无程序化路由）自动聚焦弹键盘；
                // 带关键词的程序化搜索/深链不抢焦点，避免结果被键盘挡住。
                // 聚焦等页面 push 转场结束（见 jzOnTransitionCompleted），避免键盘和转场抢帧造成卡顿；
                // 兜底：若当前环境没有上报转场结束，短暂等待后仍聚焦，保证入口始终能直接输入。
                wantsAutoFocus = true
                try? await Task.sleep(nanoseconds: UInt64(MotionPolicies.navigationFocusFallbackSeconds * 1_000_000_000))
                guard !Task.isCancelled else { return }
                didCompleteTransition = true
            }
        }
        .jzOnTransitionCompleted { didCompleteTransition = true }
        .onChange(of: didCompleteTransition) { _, _ in applyAutoFocusIfReady() }
        .onChange(of: wantsAutoFocus) { _, _ in applyAutoFocusIfReady() }
    }

    private func applyAutoFocusIfReady() {
        guard wantsAutoFocus, didCompleteTransition else { return }
        wantsAutoFocus = false
        focused = true
    }

    /// `.task(id:)` 的身份：路由关键词/范围 + 路由请求序号。只随程序化路由变化，不随用户输入变化
    /// （输入仍由搜索框自己提交）；同一路由在页面已打开时再次触发，序号变化也会重新提交一次。
    private var taskIdentity: String {
        "\(initialKeyword ?? "")|\(initialScope?.rawValue ?? "")|\(model.routeRequest)"
    }

    @ViewBuilder
    private func content(proxy: ScrollViewProxy) -> some View {
        switch model.phase {
        case .idle:
            idleContent
        case .searching:
            searchSkeleton
        case .results:
            resultsList(proxy: proxy)
        case .empty:
            emptyState
        case .failed(let reason):
            failedState(reason)
        }
    }

    // MARK: - U34：定位当前播放（范围 = 当前结果列）

    private func locate(proxy: ScrollViewProxy) {
        let rows = model.rows
        locator.locate(all: rows, visible: rows, current: currentTrack) { index in
            guard rows.indices.contains(index) else { return }
            proxy.scrollTo(rows[index].id.key, anchor: .center)
        }
    }

    // MARK: - 空闲态 / 历史

    @ViewBuilder
    private var idleContent: some View {
        if model.history.isEmpty {
            VStack(spacing: Spacing.s) {
                Image(systemName: "magnifyingglass")
                    .font(Typography.largeSymbol)
                    .foregroundStyle(Palette.accent)
                    .accessibilityHidden(true)
                Text("搜歌名、歌手或专辑")
                    .font(Typography.body)
                    .foregroundStyle(Palette.secondaryText)
                Text("四家平台一起找")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            SearchHistoryChips(history: model.history,
                               onPick: {
                                   focused = false
                                   model.chooseHistory($0)
                               },
                               onClear: { Task { await model.clearHistory() } })
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    // MARK: - 搜索中：5 行静态骨架（旧版同款占位，不转整屏圈）

    private var searchSkeleton: some View {
        VStack(spacing: Spacing.s) {
            ForEach(0..<SearchLayout.skeletonRows, id: \.self) { _ in
                HStack(spacing: Spacing.m) {
                    RoundedRectangle(cornerRadius: Radius.artwork, style: .continuous)
                        .fill(Palette.primaryText.opacity(0.08))
                        .frame(width: 52, height: 52)
                    VStack(alignment: .leading, spacing: Spacing.s) {
                        Capsule()
                            .fill(Palette.primaryText.opacity(0.08))
                            .frame(width: 150, height: 12)
                        Capsule()
                            .fill(Palette.primaryText.opacity(0.06))
                            .frame(width: 100, height: 10)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, Spacing.xs)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Spacing.l)
        .padding(.top, Spacing.s)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .accessibilityHidden(true)
        .accessibilityIdentifier("search.skeleton")
    }

    // MARK: - 结果列表

    private func resultsList(proxy: ScrollViewProxy) -> some View {
        List {
            Section {
                ForEach(model.rows) { row in
                    SearchResultRow(row: row,
                                    isFavorite: favorites.isFavorite(row.id),
                                    favoriteIdentifier: "search.result.favorite",
                                    onToggleFavorite: {
                                        Task { await favorites.toggle(row) }
                                    },
                                    artworkURL: model.displayCovers[row.id]) {
                        onSelect(model.rows, row.id)
                    }
                    .jzLocatedFlash(active: locator.isHighlighted(row.id))
                    .contextMenu {
                        if let downloads {
                            Button("下载") { downloads.open(track: row) }
                                .accessibilityIdentifier("search.result.download")
                        }
                    }
                    // T1 行契约（总高 80 / inset 20 / 整行亮带）：在 Search 的 List 行上显式清零 List 默认 inset
                    // 并隐藏系统分隔线，避免外层 `.contextMenu`/`.id` 包一层后行被撑高（不改 SongRow 自身）。
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                    .id(row.id.key)
                }
                if model.canLoadMore {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .onAppear { Task { await model.loadMore() } }
                } else if !model.rows.isEmpty {
                    Text("已经到底了 · 共 \(model.rows.count) 首")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .frame(maxWidth: .infinity)
                        .accessibilityIdentifier("search.end")
                }
            } header: {
                SearchStatusLine(statuses: model.statuses, fallbackTotal: model.rows.count)
            }
        }
        .listStyle(.plain)
        .jzListBackground()
    }

    private var emptyState: some View {
        VStack(spacing: Spacing.s) {
            Image(systemName: "magnifyingglass")
                .font(Typography.sectionTitle)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            Text("没有找到「\(model.submitted)」")
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("search.empty")
            Text("换个关键词，或切到「综合」看看")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func failedState(_ reason: String) -> some View {
        VStack(spacing: Spacing.m) {
            Text(reason)
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("search.failed")
            // U12：重试按钮 44pt 命中区（视觉与主按钮同款；`JZPrimaryButtonStyle` 本身约 38pt，不在此处改共享样式）。
            Button {
                Task { await model.submit() }
            } label: {
                Text(FailureCopy.retry)
                    .font(Typography.body.weight(.semibold))
                    .foregroundStyle(Palette.onAccent)
                    .padding(.horizontal, Spacing.l)
                    .frame(minHeight: SearchLayout.hitTarget)
                    .background(Palette.accentFill)
                    .clipShape(Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.jzPress)
            .accessibilityHint("重新搜索")
            .accessibilityIdentifier("search.retry")
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 搜索页布局常量（U32：联想浮层高 ≤330；搜索中 5 行骨架；条数上限复用 `SearchPagingPolicy.suggestionLimit`）。
/// `hitTarget` 供搜索头/历史胶囊复用（U12：可点控件 44pt 命中区）。
enum SearchLayout {
    static let suggestionMaxHeight: CGFloat = 330
    /// 联想浮层入场缩放（旧版 `suggestionPanel` = 0.94，锚点顶部 → 从搜索头下沿向下展开）。
    static let suggestionPopScale: CGFloat = 0.94
    static let rowHeight: CGFloat = 44
    static let hitTarget: CGFloat = 44
    static let skeletonRows = 5
}
