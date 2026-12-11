import Foundation
import Observation








@Observable
final class LibraryStore {

    static let shared = LibraryStore()

    private enum Limits {
        static let recent = 50
        static let search = 20
        static let recognize = 50
    }

    private(set) var favorites: [Song] = []
    private(set) var recentSongs: [Song] = []
    private(set) var searchHistory: [String] = []
    private(set) var recognizeHistory: [Song] = []





    private(set) var favoriteDates: [String: Date] = [:]
    private(set) var searchDates: [String: Date] = [:]


    private(set) var fingerprints: [String: FavoriteFingerprint] = [:]


    private(set) var aliases: [String: [String]] = [:]

    private let favoritesURL = LibraryStore.docURL("favorites.json")
    private let fingerprintsURL = LibraryStore.docURL("favorite_fingerprints.json")
    private let aliasesURL = LibraryStore.docURL("favorite_aliases.json")
    private let recentURL = LibraryStore.docURL("recent_songs.json")
    private let searchURL = LibraryStore.docURL("search_history.json")
    private let recognizeURL = LibraryStore.docURL("recognize_history.json")
    private let favoriteDatesURL = LibraryStore.docURL("favorite_dates.json")
    private let searchDatesURL = LibraryStore.docURL("search_dates.json")

    private init() {
        load()
    }










    private(set) var favoriteNotice: String?


    enum FavoriteChange: Equatable {
        case added
        case removed
        case merged(into: Song)
    }







    @ObservationIgnored
    private var favoriteMatchCache: [String: Bool] = [:]

    private func note(_ text: String) {
        favoriteNotice = text
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.4))
            if favoriteNotice == text { favoriteNotice = nil }
        }
    }

    func isFavorite(_ song: Song) -> Bool {








        if let hit = FavoriteObservation.cached(favoriteMatchCache[song.id],
                                                favoritesCount: favorites.count) {
            return hit
        }
        var hit = FavoriteRules.duplicateIndex(of: song, in: favorites) != nil
        if !hit {

            hit = favorites.contains { fav in
                fav.id == song.id || (aliases[fav.id]?.contains(song.id) ?? false)
            }
        }
        favoriteMatchCache[song.id] = hit
        return hit
    }

    @discardableResult
    func toggleFavorite(_ song: Song) -> FavoriteChange {
        if let idx = FavoriteRules.duplicateIndex(of: song, in: favorites) {
            let removed = favorites.remove(at: idx)
            favoriteDates.removeValue(forKey: removed.id)
            forgetIdentity(of: removed)
            persistFavorites()
            mergeUndo = nil
            refreshDuplicateGroups()
            return .removed
        }
        return addFavorite(song)
    }



    private func forgetIdentity(of song: Song) {
        var ids = Set([song.id])
        ids.formUnion(aliases[song.id] ?? [])
        aliases.removeValue(forKey: song.id)
        for id in ids { fingerprints.removeValue(forKey: id) }

        let affected = aliases.filter { $0.value.contains(song.id) }.map(\.key)
        for canonical in affected {
            aliases[canonical] = aliases[canonical]?.filter { $0 != song.id }
        }
        save(fingerprints, to: fingerprintsURL)
        save(aliases, to: aliasesURL)
    }


    @discardableResult
    func addFavorite(_ song: Song) -> FavoriteChange {
        if let idx = FavoriteRules.duplicateIndex(of: song, in: favorites) {
            let merged = FavoriteRules.merge(existing: favorites[idx], incoming: song)
            if merged != favorites[idx] {
                favorites[idx] = merged
                persistFavorites()
            }
            note("已在收藏里：《\(favorites[idx].name)》")
            return .merged(into: favorites[idx])
        }
        favorites.insert(song, at: 0)
        favoriteDates[song.id] = Date()
        persistFavorites()

        Task { @MainActor in FavoriteDedupeService.shared.captureAfterAdd() }
        mergeUndo = nil
        refreshDuplicateGroups()
        return .added
    }

    func removeFavorite(_ song: Song) {
        favorites.removeAll { $0.id == song.id }
        favoriteDates.removeValue(forKey: song.id)
        forgetIdentity(of: song)
        persistFavorites()
        mergeUndo = nil
        refreshDuplicateGroups()
    }






    func applySongMetadata(_ song: Song) {
        guard let idx = favorites.firstIndex(where: { $0.id == song.id }) else { return }
        let current = favorites[idx]
        guard current.name != song.name || current.singer != song.singer
            || current.album != song.album || current.picURL != song.picURL
            || current.meta != song.meta else { return }
        favorites[idx] = song
        persistFavorites()
        refreshDuplicateGroups()
    }


    private func persistFavorites() {
        favoriteMatchCache.removeAll()
        save(favorites, to: favoritesURL)
        save(favoriteDates, to: favoriteDatesURL)
    }



    func recordPlayed(_ song: Song) {
        recentSongs.removeAll { $0.id == song.id }
        recentSongs.insert(song, at: 0)
        if recentSongs.count > Limits.recent {
            recentSongs = Array(recentSongs.prefix(Limits.recent))
        }
        save(recentSongs, to: recentURL)
    }

    func clearRecent() {
        recentSongs.removeAll()
        save(recentSongs, to: recentURL)
    }



    func recordSearch(_ keyword: String) {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        searchHistory.removeAll { $0 == trimmed }
        searchHistory.insert(trimmed, at: 0)
        if searchHistory.count > Limits.search {
            searchHistory = Array(searchHistory.prefix(Limits.search))
        }
        searchDates[trimmed] = Date()
        save(searchHistory, to: searchURL)
        save(searchDates, to: searchDatesURL)
    }

    func clearSearchHistory() {
        searchHistory.removeAll()
        searchDates.removeAll()
        save(searchHistory, to: searchURL)
        save(searchDates, to: searchDatesURL)
    }



    func recordRecognized(_ song: Song) {
        recognizeHistory.removeAll { $0.id == song.id }
        recognizeHistory.insert(song, at: 0)
        if recognizeHistory.count > Limits.recognize {
            recognizeHistory = Array(recognizeHistory.prefix(Limits.recognize))
        }
        save(recognizeHistory, to: recognizeURL)
    }

    func clearRecognizeHistory() {
        recognizeHistory.removeAll()
        save(recognizeHistory, to: recognizeURL)
    }



    fileprivate static func docURL(_ name: String) -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent(name)
    }






    func remapDedupedSongs(_ map: [String: Song]) {
        guard !map.isEmpty else { return }
        var changed = false

        func mapped(_ list: [Song]) -> [Song] {
            var out: [Song] = []
            var seen = Set<String>()
            out.reserveCapacity(list.count)
            for song in list {
                let next = map[song.id] ?? song
                if next.id != song.id { changed = true }
                if seen.insert(next.id).inserted {
                    out.append(next)
                } else {
                    changed = true
                }
            }
            return out
        }

        favorites = mapped(favorites)
        recentSongs = mapped(recentSongs)
        recognizeHistory = mapped(recognizeHistory)
        guard changed else { return }
        favoriteMatchCache.removeAll()
        save(favorites, to: favoritesURL)
        save(recentSongs, to: recentURL)
        save(recognizeHistory, to: recognizeURL)
    }

    private func save<T: Encodable>(_ value: T, to url: URL) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: url, options: .atomic)
    }

    private func load() {
        if let data = try? Data(contentsOf: favoritesURL),
           let list = try? JSONDecoder().decode([Song].self, from: data) {
            favorites = list
        }
        if let data = try? Data(contentsOf: recentURL),
           let list = try? JSONDecoder().decode([Song].self, from: data) {
            recentSongs = Array(list.prefix(Limits.recent))
        }

        if let data = try? Data(contentsOf: searchURL) {
            if let list = try? JSONDecoder().decode([String].self, from: data) {
                searchHistory = Array(list.prefix(Limits.search))
            } else if let items = try? JSONDecoder().decode([SearchHistoryItem].self, from: data) {
                searchHistory = Array(items.map(\.keyword).prefix(Limits.search))
            }
        }
        if let data = try? Data(contentsOf: recognizeURL),
           let list = try? JSONDecoder().decode([Song].self, from: data) {
            recognizeHistory = Array(list.prefix(Limits.recognize))
        }
        if let data = try? Data(contentsOf: favoriteDatesURL),
           let map = try? JSONDecoder().decode([String: Date].self, from: data) {
            favoriteDates = map
        }
        if let data = try? Data(contentsOf: searchDatesURL),
           let map = try? JSONDecoder().decode([String: Date].self, from: data) {
            searchDates = map
        }
        if let data = try? Data(contentsOf: fingerprintsURL),
           let map = try? JSONDecoder().decode([String: FavoriteFingerprint].self, from: data) {
            fingerprints = map
        }
        if let data = try? Data(contentsOf: aliasesURL),
           let map = try? JSONDecoder().decode([String: [String]].self, from: data) {
            aliases = map
        }
        if let data = try? Data(contentsOf: dismissedURL),
           let list = try? JSONDecoder().decode([String].self, from: data) {
            dismissedPairs = Set(list)
        }
        backfillMissingDates()
        dedupeExistingFavorites()
        refreshDuplicateGroups()
    }





    private func dedupeExistingFavorites() {
        let result = FavoriteRules.dedupe(favorites)
        guard result.merged > 0 else { return }
        favorites = result.songs
        let kept = Set(favorites.map(\.id))
        favoriteDates = favoriteDates.filter { kept.contains($0.key) }
        save(favorites, to: favoritesURL)
        save(favoriteDates, to: favoriteDatesURL)
        note("收藏已自动去重：合并 \(result.merged) 条重复")
    }







    @discardableResult
    func recordFingerprint(of song: Song, bytes: Int64, durationSec: Int, kbps: Int64) -> Bool {
        guard FavoriteIdentity.isUsable(bytes: bytes, durationSec: durationSec) else { return false }
        fingerprints[song.id] = FavoriteFingerprint(bytes: bytes, durationSec: durationSec,
                                                    kbps: kbps, capturedAt: Date())
        save(fingerprints, to: fingerprintsURL)
        return mergeByContentFingerprint() > 0
    }





    @discardableResult
    func mergeByContentFingerprint() -> Int {
        guard fingerprints.count >= 2, favorites.count >= 2 else { return 0 }
        var kept: [(song: Song, fp: FavoriteFingerprint)] = []
        var survivors: [Song] = []
        var mergedInto: [String] = []
        var merged = 0

        for song in favorites {
            guard let fp = fingerprints[song.id] else { survivors.append(song); continue }
            if let hit = kept.firstIndex(where: { FavoriteIdentity.isSameFile($0.fp, fp) }) {
                let keeper = kept[hit].song
                if let idx = survivors.firstIndex(where: { $0.id == keeper.id }) {
                    survivors[idx] = FavoriteRules.merge(existing: survivors[idx], incoming: song)
                }
                var list = aliases[keeper.id] ?? []
                list.append(song.id)
                list.append(contentsOf: aliases[song.id] ?? [])
                aliases[keeper.id] = Array(Set(list.filter { $0 != keeper.id }))
                aliases.removeValue(forKey: song.id)
                mergedInto.append(keeper.id)
                merged += 1
            } else {
                kept.append((song, fp))
                survivors.append(song)
            }
        }

        guard merged > 0 else { return 0 }
        favorites = survivors
        let alive = Set(favorites.map(\.id)).union(aliases.values.flatMap { $0 })
        fingerprints = fingerprints.filter { alive.contains($0.key) }
        favoriteDates = favoriteDates.filter { alive.contains($0.key) }
        persistFavorites()
        save(fingerprints, to: fingerprintsURL)
        save(aliases, to: aliasesURL)
        note("已合并「同一个文件」的 \(merged) 首重复")
        upgradeCoversToAlbum(ids: Array(Set(mergedInto)))
        return merged
    }



    private func upgradeCoversToAlbum(ids: [String]) {
        guard !ids.isEmpty else { return }
        Task { @MainActor in
            for id in ids {

                guard let snapshot = favorites.first(where: { $0.id == id }) else { continue }
                guard let url = await CoverResolver.shared.coverURLIgnoringOriginal(for: snapshot),
                      !url.isEmpty, url != snapshot.picURL else { continue }


                guard let idx = favorites.firstIndex(where: { $0.id == id }) else { continue }
                let current = favorites[idx]
                guard url != current.picURL else { continue }
                favorites[idx] = Song(platform: current.platform, platformID: current.platformID,
                                      name: current.name, singer: current.singer, album: current.album,
                                      duration: current.duration, picURL: url)
                persistFavorites()
            }
        }
    }







    private(set) var duplicateGroups: [[Song]] = []

    @ObservationIgnored
    private var dismissedPairs: Set<String> = []

    @ObservationIgnored
    private var mergeUndo: (favorites: [Song], dates: [String: Date],
                            fingerprints: [String: FavoriteFingerprint],
                            aliases: [String: [String]])?
    var canUndoMerge: Bool { mergeUndo != nil }

    private let dismissedURL = LibraryStore.docURL("favorite_review_dismissed.json")


    @discardableResult
    func exportDiagnosticsCopy() -> Bool {
        let dir = CrashReporter.directory()
        let stamp = ISO8601DateFormatter().string(from: Date())
            .replacingOccurrences(of: ":", with: "-")
        var ok = false
        let pairs: [(URL, String)] = [
            (favoritesURL, "favorites-\(stamp).json"),
            (aliasesURL, "favorite-aliases-\(stamp).json"),
            (fingerprintsURL, "favorite-fingerprints-\(stamp).json")
        ]
        for (src, name) in pairs {
            guard let data = try? Data(contentsOf: src) else { continue }
            let dest = dir.appendingPathComponent(name)
            if (try? data.write(to: dest, options: .atomic)) != nil { ok = true }
        }
        return ok
    }


    func refreshDuplicateGroups() {
        guard favorites.count >= 2 else {
            if !duplicateGroups.isEmpty { duplicateGroups = [] }
            return
        }
        var buckets: [Character: [(song: Song, key: String)]] = [:]
        for song in favorites {
            let key = FavoriteRules.titleKey(song.name)
            guard let c = key.first else { continue }
            buckets[c, default: []].append((song, key))
        }
        var groups: [[Song]] = []
        var used = Set<String>()
        for (_, list) in buckets where list.count >= 2 {
            for i in 0..<list.count {
                let a = list[i]
                if used.contains(a.song.id) { continue }
                for j in (i + 1)..<list.count {
                    let b = list[j]
                    if used.contains(b.song.id) { continue }
                    guard FavoriteReview.isGreyPair(a.song, b.song,
                                                    keyA: a.key, keyB: b.key) else { continue }
                    guard !dismissedPairs.contains(FavoriteReview.pairKey(a.song, b.song)) else {
                        continue
                    }
                    used.insert(a.song.id)
                    used.insert(b.song.id)
                    groups.append([a.song, b.song])
                    break
                }
            }
        }
        duplicateGroups = Array(groups.prefix(30))
    }


    func dismissAsDifferent(_ a: Song, _ b: Song) {
        dismissedPairs.insert(FavoriteReview.pairKey(a, b))
        save(Array(dismissedPairs), to: dismissedURL)
        refreshDuplicateGroups()
    }


    @discardableResult
    func mergeGroup(_ group: [Song]) -> Bool {
        guard group.count >= 2 else { return false }
        let a = group[0]
        let b = group[1]
        let keeper = FavoriteReview.preferred(a, b, fingerprints: fingerprints)
        let loser = keeper.id == a.id ? b : a
        guard keeper.id != loser.id else { return false }

        mergeUndo = (favorites, favoriteDates, fingerprints, aliases)

        let merged = FavoriteRules.merge(existing: keeper, incoming: loser)

        var list = aliases[keeper.id] ?? []
        list.append(loser.id)
        list.append(contentsOf: aliases[loser.id] ?? [])
        aliases[keeper.id] = Array(Set(list.filter { $0 != keeper.id }))
        aliases.removeValue(forKey: loser.id)

        if fingerprints[keeper.id] == nil, let fp = fingerprints[loser.id] {
            fingerprints[keeper.id] = fp
        }
        fingerprints.removeValue(forKey: loser.id)

        let earliest = min(favoriteDates[a.id] ?? Date(), favoriteDates[b.id] ?? Date())
        favoriteDates[keeper.id] = earliest
        favoriteDates.removeValue(forKey: loser.id)

        favorites = favorites.compactMap { song in
            if song.id == keeper.id { return merged }
            if song.id == loser.id { return nil }
            return song
        }
        persistFavorites()
        save(fingerprints, to: fingerprintsURL)
        save(aliases, to: aliasesURL)
        upgradeCoversToAlbum(ids: [keeper.id])
        note("已合并，保留音质更好的那条（可撤销）")
        refreshDuplicateGroups()
        return true
    }


    func undoLastMerge() {
        guard let snap = mergeUndo else { return }
        favorites = snap.favorites
        favoriteDates = snap.dates
        fingerprints = snap.fingerprints
        aliases = snap.aliases
        mergeUndo = nil
        persistFavorites()
        save(fingerprints, to: fingerprintsURL)
        save(aliases, to: aliasesURL)
        favoriteMatchCache.removeAll()
        refreshDuplicateGroups()
        note("已撤销合并")
    }





    private func backfillMissingDates() {
        let now = Date()
        for (index, song) in favorites.enumerated() where favoriteDates[song.id] == nil {
            let days = min(90.0, Double(index) * 3.0)
            favoriteDates[song.id] = now.addingTimeInterval(-days * 86_400)
        }
        for (index, keyword) in searchHistory.enumerated() where searchDates[keyword] == nil {
            let days = min(30.0, Double(index) * 1.5)
            searchDates[keyword] = now.addingTimeInterval(-days * 86_400)
        }
        if !favoriteDates.isEmpty { save(favoriteDates, to: favoriteDatesURL) }
        if !searchDates.isEmpty { save(searchDates, to: searchDatesURL) }
    }
}








@MainActor
final class FavoriteDedupeService {

    static let shared = FavoriteDedupeService()

    private var state: FavoriteBackfillState
    private var passRunning = false

    private static var stateURL: URL {
        LibraryStore.docURL("favorite_backfill_state.json")
    }

    private init() {
        if let data = try? Data(contentsOf: Self.stateURL),
           let saved = try? JSONDecoder().decode(FavoriteBackfillState.self, from: data) {
            state = saved
        } else {
            state = FavoriteBackfillState()
        }
    }

    func captureAfterAdd() {
        Task { @MainActor in await runPass() }
    }

    func startLaunchPass() {
        Task { @MainActor in await runPass() }
    }

    private func runPass() async {
        guard !passRunning else { return }
        passRunning = true
        defer { passRunning = false }

        await LaunchGate.shared.waitForSplash()
        let started = Date()
        state.lastRunAt = started
        saveState()

        var consecutiveMissing = 0
        while true {
            let lib = LibraryStore.shared
            let pending = FavoriteBackfillRules.pendingSongs(favorites: lib.favorites,
                                                             fingerprints: lib.fingerprints,
                                                             attempts: state.attempts)
            guard let song = pending.first else {
                if state.completedAt == nil {
                    state.completedAt = Date()
                    saveState()
                    logProgress("指纹补齐完成")
                }
                return
            }
            if FavoriteBackfillRules.passExpired(startedAt: started, now: Date()) {
                saveState()
                logProgress("本轮预算用完")
                return
            }
            if await capture(song) {
                consecutiveMissing = 0
                state.attempts.removeValue(forKey: song.id)
            } else {
                consecutiveMissing += 1
                state.attempts = FavoriteBackfillRules.recordFailure(state.attempts, songID: song.id)
                state.completedAt = nil
            }
            saveState()
            if FavoriteBackfillRules.shouldStop(consecutiveMissing: consecutiveMissing) {
                logProgress("连续 \(consecutiveMissing) 首拿不到，先停")
                return
            }
        }
    }

    private func capture(_ song: Song) async -> Bool {
        guard LibraryStore.shared.isFavorite(song) else { return false }
        guard let cand = await DownloadResolver.firstPlayable(song: song, want: .high) else {
            return false
        }
        let src = cand.source
        guard FavoriteIdentity.isUsable(bytes: src.totalBytes, durationSec: song.durationSec) else {
            return false
        }
        LibraryStore.shared.recordFingerprint(of: song, bytes: src.totalBytes,
                                              durationSec: song.durationSec, kbps: src.kbps)
        return true
    }

    private func logProgress(_ reason: String) {
        let lib = LibraryStore.shared
        LaunchBreadcrumbs.event("收藏", "\(reason)：指纹 \(lib.fingerprints.count)/\(lib.favorites.count)")
    }

    private func saveState() {
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? data.write(to: Self.stateURL, options: .atomic)
    }
}
