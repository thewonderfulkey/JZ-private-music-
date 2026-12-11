import Foundation




























actor CoverResolver {

    static let shared = CoverResolver()

    private let cacheKey = "cover_qq_cache"
    private let cacheLimit = 300
    private let maxConcurrent = 3
    private let timeout: TimeInterval = NetTimeouts.cover
    private let searchLimit = 10

    private var memory: [String: String] = [:]
    private var inFlight: [String: Task<String?, Never>] = [:]


    private var deadURLs: [String: String] = [:]

    private var deadAt: [String: Double] = [:]
    private static let deadCacheKey = "cover_dead_urls_v1"
    private static let deadAtKey = "cover_dead_at_v1"

    private static let deadTTL: TimeInterval = 24 * 3600
    private var permits: Int
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var loaded = false

    private init() {
        permits = 3

    }




    func coverURL(for song: Song) async -> String? {
        loadIfNeeded()
        if let pic = song.picURL, !pic.isEmpty, !Self.isLegacyDeadCover(song) {
            return pic
        }
        return await resolveIgnoringPic(song)
    }


    func coverURLIgnoringOriginal(for song: Song) async -> String? {
        loadIfNeeded()
        return await resolveIgnoringPic(song)
    }



    private func resolveIgnoringPic(_ song: Song) async -> String? {
        let key = Self.cacheKeyFor(song)
        if let hit = memory[key] { return hit }
        if let running = inFlight[key] { return await running.value }


        let limit = searchLimit
        let timeout = self.timeout
        let task = Task<String?, Never> { [weak self] in
            guard let self else { return nil }
            await self.acquire()






            var url: String?
            if let cand = await Self.lookupQQCover(song: song, limit: limit, timeout: timeout),
               await !self.isDead(cand, key: key) {
                url = cand
            }
            if url == nil,
               let cand = await Self.lookupKugouCover(song: song, limit: limit, timeout: timeout),
               await !self.isDead(cand, key: key) {
                url = cand
            }
            if url == nil,
               let cand = await Self.lookupNeteaseCover(song: song, limit: limit, timeout: timeout),
               await !self.isDead(cand, key: key) {
                url = cand
            }
            if url == nil {
                if let cand = await ITunesCover.fetch(song: song, timeout: timeout),
                   await !self.isDead(cand, key: key) {
                    url = cand
                }
            }



            if url == nil {
                if let cand = await Self.lookupQQCoverByBaseTitle(song: song, limit: limit,
                                                                 timeout: timeout),
                   await !self.isDead(cand, key: key) {
                    url = cand
                }
            }
            await self.release()
            if let url {
                await self.store(url, for: key)
            }
            return url
        }
        inFlight[key] = task
        let result = await task.value
        inFlight[key] = nil
        return result
    }















    static func lookupKugouCover(song: Song, limit: Int = 10,
                                 timeout: TimeInterval = NetTimeouts.cover) async -> String? {
        let keyword = song.searchKeyword
        guard !keyword.isEmpty else { return nil }
        let candidates = await withTimeoutOrNil(timeout) {
            try await KugouSearchAdapter().search(keyword: keyword, limit: limit)
        } ?? []
        return pickStrict(candidates, for: song, rejectSingerArt: true)
    }





    static func lookupNeteaseCover(song: Song, limit: Int = 10,
                                   timeout: TimeInterval = NetTimeouts.cover) async -> String? {
        let keyword = song.searchKeyword
        guard !keyword.isEmpty else { return nil }
        let candidates = await withTimeoutOrNil(timeout) {
            try await NeteaseSearchAdapter().search(keyword: keyword, limit: limit)
        } ?? []
        return pickStrict(candidates, for: song, rejectSingerArt: false)
    }


    static func pickStrict(_ candidates: [Song], for song: Song,
                                   rejectSingerArt: Bool) -> String? {
        for candidate in candidates {
            guard let pic = candidate.picURL, !pic.isEmpty else { continue }
            if rejectSingerArt {
                let low = pic.lowercased()
                if low.contains("singerimg") || low.contains("softhead") || low.contains("imgessl") {
                    continue
                }
            }
            if isStrictMatch(name: song.name, singer: song.singer,
                             candidateName: candidate.name, candidateSinger: candidate.singer) {
                return pic
            }
        }
        return nil
    }


    static func lookupQQCover(song: Song, limit: Int = 10,
                              timeout: TimeInterval = NetTimeouts.cover) async -> String? {
        let keyword = song.searchKeyword
        guard !keyword.isEmpty else { return nil }
        let candidates = await withTimeoutOrNil(timeout) {
            try await QQSearchAdapter().search(keyword: keyword, limit: limit)
        } ?? []
        for candidate in candidates {
            guard let pic = candidate.picURL, !pic.isEmpty else { continue }
            if isStrictMatch(name: song.name, singer: song.singer,
                             candidateName: candidate.name, candidateSinger: candidate.singer) {
                return pic
            }
        }
        return nil
    }




    static func lookupQQCoverByBaseTitle(song: Song, limit: Int = 10,
                                        timeout: TimeInterval = NetTimeouts.cover) async -> String? {
        let base = CoverFallbackRules.baseTitle(song.name)
        guard !base.isEmpty, base != song.name else { return nil }
        let candidates = await withTimeoutOrNil(timeout) {
            try await QQSearchAdapter().search(keyword: base, limit: limit)
        } ?? []
        for candidate in candidates {
            guard let pic = candidate.picURL, !pic.isEmpty else { continue }
            if CoverFallbackRules.acceptsBaseCover(originalName: song.name,
                                                   candidateName: candidate.name) {
                return pic
            }
        }
        return nil
    }











    static func isStrictMatch(name: String, singer: String,
                              candidateName: String, candidateSinger: String) -> Bool {
        guard let evidence = NameMatch.titleEvidence(name, candidateName),
              evidence == .exact || evidence == .contained else { return false }
        if !NameMatch.versionClass(candidateName).isSubset(of: NameMatch.versionClass(name)) {
            return false
        }
        let hint = SearchQueryVariants.artistHint(from: name)
        return NameMatch.singerMatches(singer, candidateSinger)
            || singerLooseContains(singer, candidateSinger)
            || (hint.map { NameMatch.singerMatches($0, candidateSinger) } ?? false)
    }






    private static func singerLooseContains(_ a: String, _ b: String) -> Bool {
        func norm(_ s: String) -> String {
            s.lowercased()
                .replacingOccurrences(of: " ", with: "")
                .trimmingCharacters(in: CharacterSet(charactersIn: "()（）[]【】/&、,，-—"))
        }
        let x = norm(a), y = norm(b)
        guard !x.isEmpty, !y.isEmpty, min(x.count, y.count) >= 2 else { return false }
        return x.contains(y) || y.contains(x)
    }


    static func singerParts(_ singer: String) -> [String] {
        singer.split(separator: "/")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
    }





    static func isLegacyDeadCover(_ song: Song) -> Bool {
        guard song.platform == .kugou, let pic = song.picURL else { return false }
        let low = pic.lowercased()
        return low.contains("imgessl") || low.contains("singerimg") || low.contains("/softhead")
    }

    static func cacheKeyFor(_ song: Song) -> String {
        "\(song.name)|\(song.singer)"
    }




    func isDead(_ url: String, key: String) -> Bool {
        guard deadURLs[key] == url else { return false }
        let at = deadAt[key] ?? 0
        if at > 0, Date().timeIntervalSince1970 - at > Self.deadTTL {
            deadURLs[key] = nil
            deadAt[key] = nil
            persistDead()
            return false
        }
        return true
    }



    func markDead(_ url: String, for song: Song) {
        let key = Self.cacheKeyFor(song)
        if deadURLs[key] != url {
            deadURLs[key] = url
            deadAt[key] = Date().timeIntervalSince1970
            persistDead()
        }
        if memory[key] == url {
            memory[key] = nil
            persist()
        }
    }

    private func persistDead() {
        UserDefaults.standard.set(deadURLs, forKey: Self.deadCacheKey)
        UserDefaults.standard.set(deadAt, forKey: Self.deadAtKey)
    }

    private func loadDeadIfNeeded() {
        guard let saved = UserDefaults.standard.dictionary(forKey: Self.deadCacheKey) as? [String: String] else {
            return
        }
        deadURLs = saved
        if let stamps = UserDefaults.standard.dictionary(forKey: Self.deadAtKey) as? [String: Double] {
            deadAt = stamps
        }
    }



    private func store(_ url: String, for key: String) {
        memory[key] = url
        persist()
    }

    private func persist() {
        let entries = memory.suffix(cacheLimit).map { ["k": $0.key, "v": $0.value] }
        UserDefaults.standard.set(entries, forKey: cacheKey)
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        loadDeadIfNeeded()
        guard let raw = UserDefaults.standard.array(forKey: cacheKey) as? [[String: String]] else { return }
        for entry in raw {
            if let k = entry["k"], let v = entry["v"], !k.isEmpty, !v.isEmpty {
                memory[k] = v
            }
        }
    }


    private func acquire() async {
        if permits > 0 {
            permits -= 1
            return
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            waiters.append(continuation)
        }
    }

    private func release() {
        if let next = waiters.first {
            waiters.removeFirst()
            next.resume()
        } else {
            permits = min(permits + 1, maxConcurrent)
        }
    }
}
