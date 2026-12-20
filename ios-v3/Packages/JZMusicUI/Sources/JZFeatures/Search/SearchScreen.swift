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
                content(proxy: proxy)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(Palette.background.ignoresSafeArea())
            // U53：定位失败 Toast 1.8s（旧版 SongLocator.flashToast）。
            .jzToast(locator.toast)
            // U16：联想浮层弹出/收起（旧版 0.34/0.90；Reduce Motion 只淡）。
            .animation(reduceMotion ? .easeOut(duration: MotionPolicies.reduceMotionFade)
                                    : .spring(response: MotionPolicies.suggestionPopResponse,
                                              dampingFraction: MotionPolicies.suggestionPopDamping),
                       value: model.suggestions.count)
        }
        .navigationTitle("搜索")
        .navigationBarTitleDisplayMode(.inline)
        // 程序化搜索（Intent/深链/播放页歌手）：路由带上关键词时由搜索页提交一次（空词不提交；
        // 落值期间的联想/自动重搜已被 `SearchModel` 抑制，避免重复搜）。首次 nil（搜索入口）只读历史。
        .task(id: taskIdentity) {
            await model.loadHistory()
            if let keyword = initialKeyword, !keyword.isEmpty {
                await model.submit(keyword: keyword, scope: initialScope)
            }
        }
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
        case .typing:
            typingContent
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
                               onPick: { model.chooseHistory($0) },
                               onClear: { Task { await model.clearHistory() } })
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    // MARK: - 输入中：联想浮层（从框下展开；最多 8 条、高 ≤330）或提示

    @ViewBuilder
    private var typingContent: some View {
        let items = Array(model.suggestions.prefix(SearchPagingPolicy.suggestionLimit))
        if items.isEmpty {
            VStack {
                Text("输入完按「搜索」")
                    .font(Typography.body)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier("search.hint")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 0) {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.offset) { index, suggestion in
                            Button {
                                model.chooseHistory(suggestion.text)
                            } label: {
                                HStack(spacing: Spacing.s) {
                                    Image(systemName: "magnifyingglass")
                                        .font(Typography.caption)
                                        .foregroundStyle(Palette.secondaryText)
                                        .accessibilityHidden(true)
                                    Text(suggestion.text)
                                        .font(Typography.body)
                                        .foregroundStyle(Palette.primaryText)
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, Spacing.m)
                                .frame(minHeight: SearchLayout.rowHeight)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.jzPress)
                            .accessibilityHint("用这个词搜索")
                            .accessibilityIdentifier("search.suggestion")
                            if index < items.count - 1 {
                                Divider()
                                    .padding(.leading, Spacing.m)
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
                .frame(maxHeight: SearchLayout.suggestionMaxHeight)
                .accessibilityIdentifier("search.suggestions")
            }
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Radius.panel, style: .continuous)
                .strokeBorder(Palette.primaryText.opacity(0.08), lineWidth: 0.5))
            .shadow(color: Color.black.opacity(0.10), radius: 10, y: 4)
            .padding(.horizontal, Spacing.m)
            .padding(.top, Spacing.xs)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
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
                                    }) {
                        onSelect(model.rows, row.id)
                    }
                    .jzLocatedFlash(active: locator.isHighlighted(row.id))
                    .contextMenu {
                        if let downloads {
                            Button("下载") { downloads.open(track: row) }
                                .accessibilityIdentifier("search.result.download")
                        }
                    }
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
                SearchStatusLine(text: model.statusText)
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
    static let rowHeight: CGFloat = 44
    static let hitTarget: CGFloat = 44
    static let skeletonRows = 5
}
