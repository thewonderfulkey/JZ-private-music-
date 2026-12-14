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
            guard input != oldValue else { return }
            inputDidChange()
        }
    }

    public var scope: SearchScope = .all {
        didSet {
            guard scope != oldValue else { return }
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

    private let search: any SearchServing
    private let library: any SearchHistoryRecording
    private var generation = 0
    private var page = 1
    private var suggestionTask: Task<Void, Never>?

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
