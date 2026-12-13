import Foundation
import JZCore

public actor LibraryStore: SearchHistoryRecording {
    private let store: JSONFileStore
    private let path: String
    private let diagnostics: DiagnosticsPort?
    private var history: [String] = []
    private var loaded = false

    public init(files: FileStore,
                path: String = MigrationPaths.newFile(for: .searchHistory) ?? "Data/SearchHistory.json",
                diagnostics: DiagnosticsPort? = nil) {
        self.store = JSONFileStore(files: files)
        self.path = path
        self.diagnostics = diagnostics
    }

    public func load() async {
        guard !loaded else { return }
        let outcome = await store.load([String].self, from: path)
        switch outcome {
        case .loaded(let stored), .recoveredFromBackup(let stored):
            history = Array(stored.prefix(SearchPagingPolicy.historyLimit))
        case .empty:
            history = []
        case .unrecoverable(let failure):
            history = []
            diagnostics?.record("search-history-load-failed-\(failure)", level: .warning)
        }
        loaded = true
    }

    public func recordSearch(_ keyword: String) async {
        await ensureLoaded()
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        history.removeAll { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        history.insert(trimmed, at: 0)
        if history.count > SearchPagingPolicy.historyLimit {
            history = Array(history.prefix(SearchPagingPolicy.historyLimit))
        }
        await persist()
    }

    public func searchHistory() async -> [String] {
        await ensureLoaded()
        return history
    }

    public func clearSearchHistory() async {
        await ensureLoaded()
        history = []
        await persist()
    }

    private func ensureLoaded() async {
        if !loaded { await load() }
    }

    private func persist() async {
        do {
            try await store.save(history, to: path)
        } catch {
            diagnostics?.record("search-history-save-failed", level: .warning)
        }
    }
}
