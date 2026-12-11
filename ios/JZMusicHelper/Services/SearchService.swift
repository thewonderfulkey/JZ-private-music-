import Foundation


enum SearchEvent {
    case started(MusicPlatform)
    case results(MusicPlatform, [Song])
    case failed(MusicPlatform, String)
    case finished
}




final class SearchService {

    static let shared = SearchService()

    private let adapters: [SearchAdapter] = SearchAdapters.all


    let perSourceTimeout: TimeInterval = NetTimeouts.standard

    private init() {}


    var platforms: [MusicPlatform] { adapters.map(\.platform) }


    struct PlatformResult: Sendable {
        let platform: MusicPlatform
        let songs: [Song]
        let error: String?
        let elapsedMs: Int

        var failed: Bool { error != nil }
    }


    func searchAll(keyword: String, limit: Int = 20, page: Int = 1,
                   forDownload: Bool = false) async -> [PlatformResult] {
        let timeout = perSourceTimeout
        return await withTaskGroup(of: PlatformResult.self) { group in
            for adapter in adapters {
                group.addTask {
                    let started = Date()
                    do {
                        let songs = try await withThrowingTaskGroup(of: [Song].self) { inner -> [Song] in
                            inner.addTask {
                                if forDownload {
                                    return try await adapter.searchForDownload(
                                        keyword: keyword, limit: limit, page: page)
                                }
                                return try await adapter.search(
                                    keyword: keyword, limit: limit, page: page)
                            }
                            inner.addTask {
                                try await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                                throw APIError.timeout
                            }
                            guard let first = try await inner.next() else { throw APIError.timeout }
                            inner.cancelAll()
                            return first
                        }



                        let clean = JunkAudioRules.filter(songs)
                        return PlatformResult(
                            platform: adapter.platform, songs: clean, error: nil,
                            elapsedMs: Int(Date().timeIntervalSince(started) * 1000))
                    } catch {
                        let msg = (error as? APIError) == APIError.timeout
                            ? "超时"
                            : (error.localizedDescription.isEmpty ? "失败" : error.localizedDescription)
                        return PlatformResult(
                            platform: adapter.platform, songs: [], error: msg,
                            elapsedMs: Int(Date().timeIntervalSince(started) * 1000))
                    }
                }
            }
            var out: [PlatformResult] = []
            for await r in group { out.append(r) }

            let order: [MusicPlatform: Int] = [.qq: 0, .netease: 1, .kuwo: 2, .kugou: 3]
            return out.sorted { (order[$0.platform] ?? 9) < (order[$1.platform] ?? 9) }
        }
    }











    func searchRanked(keyword: String, limit: Int = 20, page: Int = 1)
        async -> (songs: [Song], platforms: [PlatformResult]) {
        let results = await searchAll(keyword: keyword, limit: limit, page: page)
        let annotated = OriginalRules.refine(results.flatMap(\.songs))
        let ranked = SearchRanker.dedupe(SearchRanker.rank(keyword: keyword, songs: annotated))


        return (OriginalRules.promote(OriginalRules.rebalance(ranked)), results)
    }






    func suggest(keyword: String, limit: Int = SearchSuggestRules.maxSuggestions) async -> [Song] {
        let key = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard SearchSuggestRules.shouldSuggest(key) else { return [] }
        let fast: [SearchAdapter] = [KuwoSearchAdapter(), QQSearchAdapter()]
        let bucketLimit = max(limit * 2, 10)
        let collected = await withTaskGroup(of: [Song].self) { group in
            for adapter in fast {
                group.addTask {
                    let songs = await withTimeoutOrNil(2.5) {
                        try await adapter.search(keyword: key, limit: bucketLimit, page: 1)
                    } ?? []
                    return songs
                }
            }
            var out: [Song] = []
            for await songs in group { out.append(contentsOf: songs) }
            return out
        }
        return SearchSuggestRules.refine(collected, limit: limit)
    }


    func search(keyword: String, limit: Int = 20, page: Int = 1) -> AsyncStream<SearchEvent> {
        AsyncStream { continuation in
            let task = Task {
                for adapter in self.adapters {
                    continuation.yield(.started(adapter.platform))
                }
                let results = await self.searchAll(keyword: keyword, limit: limit, page: page)
                for r in results {
                    if let err = r.error {
                        continuation.yield(.failed(r.platform, err))
                    } else {
                        continuation.yield(.results(r.platform, r.songs))
                    }
                }
                continuation.yield(.finished)
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
