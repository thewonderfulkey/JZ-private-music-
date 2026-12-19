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
    private let onSelect: ([DisplayedTrack], TrackID) -> Void

    public init(model: SearchModel,
                favorites: FavoriteModel,
                downloads: DownloadModel? = nil,
                initialKeyword: String? = nil,
                initialScope: SearchScope? = nil,
                onSelect: @escaping ([DisplayedTrack], TrackID) -> Void = { _, _ in }) {
        _model = State(initialValue: model)
        self.favorites = favorites
        self.downloads = downloads
        self.initialKeyword = initialKeyword
        self.initialScope = initialScope
        self.onSelect = onSelect
    }

    public var body: some View {
        VStack(spacing: 0) {
            SearchHeader(model: model, focused: $focused)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Palette.background.ignoresSafeArea())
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
    private var content: some View {
        switch model.phase {
        case .idle:
            idleContent
        case .typing:
            typingContent
        case .searching:
            ProgressView()
                .controlSize(.large)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .results:
            resultsList
        case .empty:
            emptyState
        case .failed(let reason):
            failedState(reason)
        }
    }

    @ViewBuilder
    private var idleContent: some View {
        if model.history.isEmpty {
            VStack(spacing: Spacing.s) {
                Image(systemName: "magnifyingglass")
                    .font(Typography.largeSymbol)
                    .foregroundStyle(Palette.accent)
                Text("搜歌名、歌手或专辑")
                    .font(Typography.body)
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

    @ViewBuilder
    private var typingContent: some View {
        if model.suggestions.isEmpty {
            VStack {
                Text("输入完按「搜索」")
                    .font(Typography.body)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier("search.hint")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(model.suggestions) { suggestion in
                Button {
                    model.chooseHistory(suggestion.text)
                } label: {
                    Text(suggestion.text)
                        .font(Typography.body)
                        .foregroundStyle(Palette.primaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("search.suggestion")
            }
            .listStyle(.plain)
            .jzListBackground()
        }
    }

    private var resultsList: some View {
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
                    .contextMenu {
                        if let downloads {
                            Button("下载") { downloads.open(track: row) }
                                .accessibilityIdentifier("search.result.download")
                        }
                    }
                }
                if model.canLoadMore {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .onAppear { Task { await model.loadMore() } }
                } else if !model.rows.isEmpty {
                    Text("已经到底了")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .frame(maxWidth: .infinity)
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
            Button(FailureCopy.retry) {
                Task { await model.submit() }
            }
            .jzPrimaryButton()
            .accessibilityIdentifier("search.retry")
        }
        .padding(Spacing.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
