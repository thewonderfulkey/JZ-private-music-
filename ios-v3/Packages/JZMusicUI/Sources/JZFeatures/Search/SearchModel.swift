import Foundation
import Observation
import JZCore
import JZDomain

@MainActor
@Observable
public final class SearchModel {
    public enum Phase: Equatable {
        case idle
        case searching
        case results
        case empty
        case failed(String)
    }

    public var input: String = "" {
        didSet {
            guard input != oldValue, !suppressAutoTriggers else { return }
            inputDidChange()
        }
    }

    public var scope: SearchScope = .all {
        didSet {
            guard scope != oldValue, !suppressAutoTriggers else { return }
            scopeDidChange()
        }
    }

    public private(set) var submitted = ""
    public private(set) var phase: Phase = .idle
    public private(set) var rows: [DisplayedTrack] = []
    /// 展示用跨源封面回填（T42；只给缺封面行；不改 `rows` 里的记录）。
    public private(set) var displayCovers: [TrackID: String] = [:]
    public private(set) var history: [String] = []
    public private(set) var suggestions: [Suggestion] = []
    /// 最近一次提交的四平台状态（旧版四家短名 + 条数 / 失败显式；见 `SearchStatusLine`）。
    public private(set) var statuses: [PlatformStatus] = []
    public private(set) var canLoadMore = false
    /// 程序化路由请求序号（每次 `prepareInput` +1；`SearchScreen` 把它计入 `.task(id:)`）：
    /// 同一路由（同关键词/范围）在当前搜索页再次触发时也要重新提交一次，不能留着用户后来改搜的旧结果。
    public private(set) var routeRequest = 0

    private let search: any SearchServing
    private let library: any SearchHistoryRecording
    private var generation = 0
    private var page = 1
    private var suggestionTask: Task<Void, Never>?
    /// 程序化路由（Intent/深链/播放页歌手）落 `input`/`scope` 时置 true：不触发联想/自动重搜，
    /// 由 `submit(keyword:scope:)` 或 `SearchScreen` 的 `.task(id:)` 显式提交一次。
    @ObservationIgnored private var suppressAutoTriggers = false

    public init(search: any SearchServing, library: any SearchHistoryRecording) {
        self.search = search
        self.library = library
    }

    /// 去首尾空白后的输入（联想门槛/是否与已提交词相同都按它判）。
    public var trimmedInput: String {
        input.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 建议浮层是否显示（B-1）：输入非空、过旧版门槛（CJK≥1/拉丁≥2）、与已提交词不同、且已有结果。
    /// 浮层覆盖在历史/结果之上，不改写 `phase`；提交/清空/选建议后自然收起。
    public var showsSuggestions: Bool {
        let text = trimmedInput
        return !suggestions.isEmpty
            && !text.isEmpty
            && text != submitted
            && SearchSuggestionPolicy.shouldSuggest(text)
    }

    public func loadHistory() async {
        history = await library.searchHistory()
    }

    public func submit() async {
        let text = trimmedInput
        guard !text.isEmpty else {
            clear()
            return
        }
        generation += 1
        let token = generation
        submitted = text
        page = 1
        phase = .searching
        suggestions = []
        suggestionTask?.cancel()
        let outcome = await search.search(SearchRequest(text: text, scope: scope, page: 1))
        guard token == generation else { return }
        apply(outcome)
        history = await library.searchHistory()
    }

    /// 程序化路由只落输入/范围（`RootViewModel.openSearch`）：不触发联想与自动重搜，真正出结果由
    /// `SearchScreen` 的 `.task(id:)` 调 `submit(keyword:scope:)`。
    /// `keyword == nil` 时清掉上一次的输入/结果回到搜索页初始态（idle；深链 `search` 无关键词）。
    public func prepareInput(_ keyword: String?, scope: SearchScope) {
        suggestionTask?.cancel()
        suggestions = []
        suppressAutoTriggers = true
        if let keyword {
            input = keyword
            self.scope = scope
        } else {
            input = ""
            self.scope = scope
            clear()
        }
        suppressAutoTriggers = false
        routeRequest += 1
    }

    /// 程序化搜索（FR-SRCH-014 / Intent「搜索歌曲」/ 深链 search）：一次性落范围与关键词后只提交一次；
    /// 空词不搜（保持现状）；落值期间不触发 `input`/`scope` 的联想与自动重搜。
    public func submit(keyword: String, scope: SearchScope? = nil) async {
        let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        suggestTaskCancelAndClear()
        suppressAutoTriggers = true
        if let scope { self.scope = scope }
        input = text
        suppressAutoTriggers = false
        await submit()
    }

    public func loadMore() async {
        guard canLoadMore, !submitted.isEmpty else { return }
        generation += 1
        let token = generation
        page += 1
        let outcome = await search.search(SearchRequest(text: submitted, scope: scope, page: page))
        guard token == generation else { return }
        rows.append(contentsOf: outcome.songs)
        displayCovers.merge(outcome.displayCoverURLs) { _, new in new }
        canLoadMore = outcome.hasMore
    }

    public func clearInput() {
        input = ""
        clear()
    }

    public func chooseHistory(_ keyword: String) {
        input = keyword
        Task { await submit() }
    }

    /// 点联想建议（S-2）：立即按「综合」提交搜索并写历史（引擎 `recordHistory` 默认 true），
    /// 同时清空建议（浮层收起）；`scope` 回「综合」保证建议标题一定能出结果。
    public func chooseSuggestion(_ suggestion: Suggestion) {
        let text = suggestion.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        suggestTaskCancelAndClear()
        suppressAutoTriggers = true
        input = text
        scope = .all
        suppressAutoTriggers = false
        Task { await submit() }
    }

    public func clearHistory() async {
        await library.clearSearchHistory()
        history = []
    }

    private func clear() {
        generation += 1
        submitted = ""
        rows = []
        displayCovers = [:]
        statuses = []
        canLoadMore = false
        suggestions = []
        suggestionTask?.cancel()
        phase = .idle
    }

    private func suggestTaskCancelAndClear() {
        suggestionTask?.cancel()
        suggestionTask = nil
        suggestions = []
    }

    private func apply(_ outcome: SearchOutcome) {
        rows = outcome.songs
        displayCovers = outcome.displayCoverURLs
        statuses = outcome.platformStatus
        canLoadMore = outcome.hasMore
        if !outcome.songs.isEmpty {
            phase = .results
            return
        }
        let failures = outcome.platformStatus.filter { $0.failure != nil }
        if !outcome.platformStatus.isEmpty, failures.count == outcome.platformStatus.count {
            phase = .failed(FailureCopy.allPlatformsFailed)
        } else {
            phase = .empty
        }
    }

    /// B-1 状态机：不再依赖 `.typing` 阶段；只要输入非空、过门槛、且与已提交词不同，就按 280ms
    /// 单源防抖拉建议（从空搜索页 idle 输入亦然）。建议浮层覆盖内容，底层历史/结果保持不变。
    private func inputDidChange() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        suggestionTask?.cancel()
        suggestionTask = nil
        guard !text.isEmpty,
              text != submitted,
              SearchSuggestionPolicy.shouldSuggest(text) else {
            suggestions = []
            return
        }
        suggestionTask = Task { [weak self] in
            do {
                try await Task.sleep(for: SearchPagingPolicy.suggestionDebounce)
            } catch {
                return
            }
            guard let self, !Task.isCancelled else { return }
            let items = await self.search.suggest(text)
            guard !Task.isCancelled else { return }
            let current = self.input.trimmingCharacters(in: .whitespacesAndNewlines)
            guard current == text, current != self.submitted else { return }
            self.suggestions = Array(items.prefix(SearchPagingPolicy.suggestionLimit))
        }
    }

    private func scopeDidChange() {
        guard !submitted.isEmpty else { return }
        Task { await submit() }
    }
}
