import Foundation
import Observation
import JZCore
import JZDomain

@MainActor
@Observable
public final class SearchModel {
    public enum Phase: Equatable {
        case idle
        case typing
        case searching
        case results
        case empty
        case failed(String)

        var showsOutcome: Bool {
            switch self {
            case .results, .empty, .failed: return true
            case .idle, .typing, .searching: return false
            }
        }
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
    public private(set) var history: [String] = []
    public private(set) var suggestions: [Suggestion] = []
    public private(set) var statusText = ""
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

    public func loadHistory() async {
        history = await library.searchHistory()
    }

    public func submit() async {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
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

    public func clearHistory() async {
        await library.clearSearchHistory()
        history = []
    }

    private func clear() {
        generation += 1
        submitted = ""
        rows = []
        statusText = ""
        canLoadMore = false
        suggestions = []
        phase = .idle
        suggestionTask?.cancel()
    }

    private func apply(_ outcome: SearchOutcome) {
        rows = outcome.songs
        statusText = Self.statusText(outcome)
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

    private func inputDidChange() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text != submitted, phase.showsOutcome {
            phase = .typing
        }
        suggestionTask?.cancel()
        guard !text.isEmpty, text != submitted else {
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
            self.suggestions = items
        }
    }

    private func scopeDidChange() {
        guard !submitted.isEmpty else { return }
        Task { await submit() }
    }

    private static func statusText(_ outcome: SearchOutcome) -> String {
        let parts = outcome.platformStatus.map { status -> String in
            let name = shortName(status.platform)
            guard status.failure != nil else {
                return "\(name) \(status.resultCount ?? 0)"
            }
            return FailureCopy.platformStatus(name, resultCount: nil)
        }
        let merged = "合并 \(outcome.mergedCount) 条 · 去重 \(outcome.dedupedCount) 条"
        return parts.isEmpty ? merged : parts.joined(separator: " · ") + " · " + merged
    }

    static func shortName(_ platform: MusicPlatform) -> String {
        switch platform {
        case .qq: return "QQ"
        case .netease: return "网易"
        case .kuwo: return "酷我"
        case .kugou: return "酷狗"
        case .local: return "本地"
        }
    }
}
