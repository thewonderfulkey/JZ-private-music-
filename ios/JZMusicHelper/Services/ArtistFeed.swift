import Foundation
import Observation








@MainActor
@Observable
final class ArtistFeed {

    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case failed
    }

    private(set) var items: [KuwoArtist.Artist] = []
    private(set) var total = 0
    private(set) var state: LoadState = .idle


    private(set) var category = 0
    private(set) var prefix = ""

    private var page = 1
    private var day = -1
    private var loadingMore = false

    var hasMore: Bool { items.count < total }

    init() {
        if let cached = KuwoArtist.cachedAnyDay(category: 0) {
            items = cached.items
            total = cached.total
            state = .loaded
        }
    }


    func loadIfNeeded() async {
        if state == .loading { return }
        if day == DiscoverRules.today, !items.isEmpty, category == 0, prefix.isEmpty { return }
        if category == 0, prefix.isEmpty, let cached = KuwoArtist.cached(category: 0) {
            adopt(cached)
            day = DiscoverRules.today
            return
        }
        await load(category: category, prefix: prefix, force: false)
    }


    func select(category: Int, prefix: String) async {
        guard category != self.category || prefix != self.prefix else { return }
        self.category = category
        self.prefix = prefix
        items = []
        total = 0
        state = .loading
        page = 1


        if prefix.isEmpty, let cached = KuwoArtist.cached(category: category) {
            adopt(cached)
            day = DiscoverRules.today
            return
        }
        await load(category: category, prefix: prefix, force: true)
    }

    func refresh() async {
        await load(category: category, prefix: prefix, force: true)
    }

    func loadMore() async {
        guard !loadingMore, hasMore, state == .loaded else { return }
        loadingMore = true
        defer { loadingMore = false }
        let next = page + 1
        guard let result = try? await KuwoArtist.fetchDirectory(
            category: category, prefix: prefix, page: next) else { return }
        var seen = Set(items.map(\.id))
        var merged = items
        for artist in result.items where seen.insert(artist.id).inserted {
            merged.append(artist)
        }
        items = merged
        total = result.total
        page = next
    }





    private(set) var searchKeyword = ""
    private(set) var searchResults: [KuwoArtist.Artist] = []
    private(set) var searchState: LoadState = .idle

    private var searchTask: Task<Void, Never>?









    func search(_ raw: String) {
        let keyword = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        searchTask?.cancel()
        searchKeyword = keyword
        guard !keyword.isEmpty else {
            searchResults = []
            searchState = .idle
            return
        }
        searchState = .loading
        searchTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled, let self = self else { return }

            var results: [KuwoArtist.Artist] = []
            var attempts = 0
            var failures = 0


            attempts += 1
            do {
                let profiles = try await KuwoArtist.fetchArtistProfiles(
                    keyword: keyword, limit: KuwoArtist.searchLimit)
                results = KuwoArtist.rankProfiles(profiles, keyword: keyword)
            } catch {
                failures += 1
            }


            if results.isEmpty {
                attempts += 1
                do {
                    results = try await KuwoArtist.fetchArtists(keyword: keyword)
                } catch {
                    failures += 1
                }
            }

            guard !Task.isCancelled, self.searchKeyword == keyword else { return }
            self.searchResults = results

            self.searchState = (results.isEmpty && failures == attempts) ? .failed : .loaded
        }
    }


    func clearSearch() {
        searchTask?.cancel()
        searchTask = nil
        searchKeyword = ""
        searchResults = []
        searchState = .idle
    }



    private func load(category: Int, prefix: String, force: Bool) async {
        if state == .loading, !force { return }
        if items.isEmpty { state = .loading }
        do {
            let result = try await KuwoArtist.fetchDirectory(
                category: category, prefix: prefix, page: 1)
            adopt(result)
            day = DiscoverRules.today
            page = 1
        } catch {
            state = items.isEmpty ? .failed : .loaded
        }
    }

    private func adopt(_ page: KuwoArtist.Page) {
        items = page.items
        total = page.total
        state = .loaded
    }
}
