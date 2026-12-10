import Foundation
import Observation
















@MainActor
@Observable
final class HeartbeatEngine {




    private(set) var reason: String = ""

    private(set) var notice: String?

    private(set) var isPlanning = false

    private(set) var upcoming: [Pick] = []

    var hasUpcoming: Bool { !upcoming.isEmpty }


    var isActive: Bool { active }


    var dislikedCount: Int { dislikedKeys.count }



    struct Pick {
        let song: Song
        let reason: String
        var localURL: URL?
        var streamURL: String?

        var streamFormat: String = ""
    }

    private let defaults = UserDefaults.standard
    private static let keyDisliked = "heartbeat_disliked_keys"
    private static let keyDislikedArtists = "heartbeat_disliked_artists"
    static let eventsFile = "heartbeat_events.json"


    static let maxEvents = 600










    private var events: [HeartbeatPlayEvent] = []
    private var dislikedKeys: Set<String> = []
    private var dislikedArtists: Set<String> = []


    private var hotPool: [Song] = []
    private var hotPoolDay = -1




    private var active = false
    private var seed: Song?
    private var sessionKeys: [String] = []
    private var artistWindow: [String] = []
    private var recentSongs: [Song] = []
    private var plannedCount = 0
    private var openEvent: HeartbeatPlayEvent?
    private var planTask: Task<Void, Never>?
    private var planning = false

    private var prefetchTasks: [String: Task<Void, Never>] = [:]


    private let cacheDir: URL

    init() {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Heartbeat", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        cacheDir = dir
        loadEvents()
        dislikedKeys = Set(defaults.stringArray(forKey: Self.keyDisliked) ?? [])
        dislikedArtists = Set(defaults.stringArray(forKey: Self.keyDislikedArtists) ?? [])
    }




    func activate(seed song: Song?) {
        active = true
        if let song { seed = song }
        sessionKeys = recentSongs.prefix(50).map { $0.id }
        artistWindow = recentSongs.prefix(6)
            .map { HeartbeatRules.primarySinger($0) }
            .filter { !$0.isEmpty }
        plannedCount = 0
        upcoming.removeAll()

        reason = "正在按你的口味选歌…"
        notice = nil
        schedulePlan(delay: 1.5)
    }


    func deactivate() {
        active = false
        planTask?.cancel()
        planTask = nil
        planning = false
        isPlanning = false
        for (_, task) in prefetchTasks { task.cancel() }
        prefetchTasks.removeAll()
        upcoming.removeAll()
    }


    func adoptSeed(_ song: Song) {
        seed = song
        reason = "正在按你的口味选歌…"
        notice = nil
        if active {
            upcoming.removeAll()
            schedulePlan(delay: 1.5)
        }
    }



    func trackStarted(_ song: Song) {
        if let open = openEvent, open.key == song.id { return }
        closeEvent(listened: 0, completed: false)

        openEvent = HeartbeatPlayEvent(song: song, startedAt: Date())
        sessionKeys.append(song.id)
        if sessionKeys.count > 200 { sessionKeys.removeFirst(sessionKeys.count - 200) }
        recentSongs.append(song)
        if recentSongs.count > 20 { recentSongs.removeFirst(recentSongs.count - 20) }
        let singer = HeartbeatRules.primarySinger(song)
        if !singer.isEmpty {
            artistWindow.append(singer)
            if artistWindow.count > 12 { artistWindow.removeFirst(artistWindow.count - 12) }
        }
        if active {
            if seed == nil { seed = song }
            schedulePlan(delay: 2.0)
        }
    }

    func trackEnded(listened: Double, completed: Bool) {
        closeEvent(listened: listened, completed: completed)
    }

    private func closeEvent(listened: Double, completed: Bool) {
        guard var e = openEvent else { return }
        openEvent = nil
        e.listenedSec = max(0, listened)
        e.completed = completed
        events.append(e)
        if events.count > Self.maxEvents {
            events.removeFirst(events.count - Self.maxEvents)
        }
        saveEvents()
    }




    func takeNext() -> Pick? {
        guard !upcoming.isEmpty else { return nil }
        let pick = upcoming.removeFirst()

        cancelPrefetch(pick.song.id)
        reason = pick.reason
        notice = nil
        return pick
    }


    func setNotice(_ text: String?) {
        notice = text
    }





    func planOneNow() async -> Pick? {
        guard active else { return nil }
        guard !planning else { return nil }
        planning = true
        defer { planning = false }
        let pick = await makePick(position: plannedCount + 1)
        if let pick {
            plannedCount += 1
            reason = pick.reason
        }
        return pick
    }


    func removeUpcoming(id: String) -> Pick? {
        guard let idx = upcoming.firstIndex(where: { $0.song.id == id }) else { return nil }
        let pick = upcoming.remove(at: idx)
        if active { schedulePlan(delay: 0.5) }
        return pick
    }



    private func schedulePlan(delay: TimeInterval) {
        planTask?.cancel()
        planTask = Task { [weak self] in
            if delay > 0 {
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
            guard !Task.isCancelled, let self else { return }
            await self.ensureLookahead(2)
        }
    }

    private func ensureLookahead(_ target: Int) async {
        guard active, !planning else { return }
        planning = true
        isPlanning = true
        let deadline = Date().addingTimeInterval(25)
        defer {
            planning = false
            isPlanning = false
        }

        var attempts = 0
        while upcoming.count < target, attempts < 4, !Task.isCancelled,
              Date() < deadline {
            attempts += 1
            let position = plannedCount + 1


            guard let pick = await makePick(position: position) else { break }
            guard !Task.isCancelled, active else { return }
            plannedCount += 1
            upcoming.append(pick)
            startPrefetch(pick)
            prunePrefetch()
        }
    }












    private func makePick(position: Int) async -> Pick? {
        let profile = currentProfile()
        let exclude = Set(sessionKeys + upcoming.map { $0.song.id })

        let deadline = Date().addingTimeInterval(20)


        var primary: [HeartbeatScored]
        if profile.isEmpty {

            primary = await recall(profile: profile, exclude: exclude)
        } else {
            let wantOld = HeartbeatRules.wantsOld(
                position: position,
                oldShare: SettingsStore.shared.heartbeatOldShare)
            if wantOld {

                primary = oldCandidates(profile: profile, exclude: exclude)
                    + playlistCandidates(profile: profile, exclude: exclude)
            } else {
                primary = await recall(profile: profile, exclude: exclude)
            }

            if primary.isEmpty {
                primary = wantOld
                    ? await recall(profile: profile, exclude: exclude)
                    : oldCandidates(profile: profile, exclude: exclude)
                        + playlistCandidates(profile: profile, exclude: exclude)
            }
        }
        if let pick = await pickFrom(primary, deadline: deadline) { return pick }


        let hot = await hotCandidates(profile: profile, exclude: exclude)
        if let pick = await pickFrom(hot, deadline: deadline) { return pick }


        if let pick = await pickFrom(libraryCandidates(profile: profile), deadline: deadline) {
            return pick
        }


        let catalog = await catalogCandidates()
        return await pickFrom(catalog, deadline: deadline)
    }




    private func pickFrom(_ candidates: [HeartbeatScored], deadline: Date) async -> Pick? {
        guard !candidates.isEmpty else { return nil }
        let shortlist = HeartbeatRules.diversify(
            Array(candidates.prefix(14)),
            limit: 3,
            recent: recentSongs)

        for scored in shortlist {
            guard !Task.isCancelled, Date() < deadline else { return nil }
            guard let source = await resolveSource(scored.song) else { continue }
            return Pick(song: scored.song,
                        reason: HeartbeatRules.reasonText(scored.reason, detail: scored.detail),
                        localURL: nil,
                        streamURL: source.url,
                        streamFormat: source.format)
        }
        return nil
    }



    private func currentProfile() -> HeartbeatProfile {
        let library = LibraryStore.shared
        let downloads = downloadSongs()
        let now = Date()

        let favDates = library.favoriteDates
        let favoritePairs = library.favorites.map { song -> (song: Song, at: Date) in
            (song: song, at: favDates[song.id] ?? now.addingTimeInterval(-30 * 86_400))
        }
        let downloadPairs = downloads.map { song -> (song: Song, at: Date) in
            let at = DownloadManager.shared.items
                .first(where: { $0.song.id == song.id })?.createdAt
                ?? now.addingTimeInterval(-30 * 86_400)
            return (song: song, at: at)
        }
        let searchDates = library.searchDates
        let searchPairs = library.searchHistory.map { keyword -> (keyword: String, at: Date) in
            (keyword: keyword, at: searchDates[keyword] ?? now.addingTimeInterval(-7 * 86_400))
        }




        var importSeen = Set<String>()
        var importPairs: [(song: Song, at: Date)] = []
        for playlist in MyPlaylistStore.shared.playlists {
            for song in playlist.songs where importSeen.insert(song.id).inserted {
                importPairs.append((song: song, at: playlist.importedAt))
            }
        }

        return HeartbeatRules.buildProfile(downloads: downloadPairs,
                                           favorites: favoritePairs,
                                           searches: searchPairs,
                                           plays: events,
                                           imports: importPairs,
                                           now: now)
    }

    private func downloadSongs() -> [Song] {
        DownloadManager.shared.items
            .filter { $0.status == .completed }
            .map(\.song)
    }




    private func recall(profile: HeartbeatProfile, exclude: Set<String>) async -> [HeartbeatScored] {
        var queries: [String] = []



        if profile.topArtists.isEmpty, let seed {
            let singer = HeartbeatRules.primarySinger(seed)
            if !singer.isEmpty { queries.append(singer) }
        }
        queries.append(contentsOf: profile.topArtists)
        if let hint = LibraryStore.shared.searchHistory.first(where: { kw in
            let n = kw.trimmingCharacters(in: .whitespacesAndNewlines).count
            return n >= 2 && n <= 12 && !kw.contains(" ")
        }) {
            queries.append(hint)
        }

        var unique: [String] = []
        for q in queries {
            let t = q.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty, !unique.contains(t) else { continue }
            unique.append(t)
        }
        let picked = Array(unique.prefix(3))
        guard !picked.isEmpty else { return [] }

        var pool: [Song] = []

        await withTaskGroup(of: [Song].self) { group in
            for q in picked {
                group.addTask {
                    let result = await SearchService.shared.searchRanked(keyword: q, limit: 20)
// search-pool-ok：心动候选池，结果原样进池后再打分
                    return result.songs
                }
            }
            for await songs in group {
                pool.append(contentsOf: songs)
            }
        }
        guard !pool.isEmpty else { return [] }


        let originals = DiscoverRules.pick(pool, limit: 40)
        let base = originals.isEmpty ? SearchRanker.dedupe(pool) : originals

        return scoreAll(base, profile: profile, exclude: exclude)
    }


    private func oldCandidates(profile: HeartbeatProfile, exclude: Set<String>) -> [HeartbeatScored] {
        let library = LibraryStore.shared
        let downloads = downloadSongs()
        let downloadIDs = Set(downloads.map(\.id))
        let favoriteIDs = Set(library.favorites.map(\.id))
        let now = Date()

        var seen = Set<String>()
        var pool: [Song] = []
        for song in library.favorites + downloads {
            guard seen.insert(song.id).inserted else { continue }
            guard !exclude.contains(song.id) else { continue }
            guard HeartbeatRules.isPlayableCandidate(song) else { continue }
            if let last = profile.lastPlayed[song.id],
               now.timeIntervalSince(last) < HeartbeatRules.oldChannelFreshnessHours * 3600 {
                continue
            }
            pool.append(song)
        }
        guard !pool.isEmpty else { return [] }

        var scored: [HeartbeatScored] = []
        for song in pool {
            let base = HeartbeatRules.score(song: song,
                                            profile: profile,
                                            seed: seed,
                                            downloaded: downloadIDs.contains(song.id),
                                            favorited: favoriteIDs.contains(song.id),
                                            priorIndex: 0,
                                            now: now)
            let bonus = HeartbeatRules.stalenessBonus(lastPlayed: profile.lastPlayed[song.id], now: now)
            scored.append(HeartbeatScored(song: base.song,
                                          score: base.score + bonus,
                                          reason: base.reason,
                                          detail: base.detail))
        }
        return scored.sorted { $0.score > $1.score }
    }








    private func playlistCandidates(profile: HeartbeatProfile, exclude: Set<String>) -> [HeartbeatScored] {
        let playlists = MyPlaylistStore.shared.playlists
        guard !playlists.isEmpty else { return [] }

        let now = Date()
        let session = Set(sessionKeys)
        let downloaded = Set(downloadSongs().map(\.id))
        let favorited = Set(LibraryStore.shared.favorites.map(\.id))

        var seen = Set<String>()
        var out: [HeartbeatScored] = []
        for playlist in playlists {
            for song in playlist.songs {
                guard seen.insert(song.id).inserted else { continue }
                guard !exclude.contains(song.id), !session.contains(song.id) else { continue }
                guard !dislikedKeys.contains(song.id) else { continue }
                guard HeartbeatRules.isPlayableCandidate(song) else { continue }
                if let last = profile.lastPlayed[song.id],
                   now.timeIntervalSince(last) < HeartbeatRules.oldChannelFreshnessHours * 3600 {
                    continue
                }
                out.append(HeartbeatRules.score(
                    song: song,
                    profile: profile,
                    seed: seed,
                    downloaded: downloaded.contains(song.id),
                    favorited: favorited.contains(song.id),
                    priorIndex: 0,
                    playlistName: playlist.name,
                    now: now))
            }
        }
        return out.sorted { $0.score > $1.score }
    }

    private func scoreAll(_ songs: [Song],
                          profile: HeartbeatProfile,
                          exclude: Set<String>) -> [HeartbeatScored] {
        let downloaded = Set(downloadSongs().map(\.id))
        let favorited = Set(LibraryStore.shared.favorites.map(\.id))
        let recentTags = recentSongs.suffix(5).reduce(into: Set<String>()) { acc, song in
            acc.formUnion(HeartbeatRules.tags(song))
        }

        var out: [HeartbeatScored] = []
        for (idx, song) in songs.enumerated() {
            guard !exclude.contains(song.id) else { continue }
            guard HeartbeatRules.isPlayableCandidate(song) else { continue }
            let base = HeartbeatRules.score(song: song,
                                            profile: profile,
                                            seed: seed,
                                            downloaded: downloaded.contains(song.id),
                                            favorited: favorited.contains(song.id),
                                            priorIndex: idx)
            let factor = HeartbeatRules.penalty(song: song,
                                                sessionKeys: Set(sessionKeys),
                                                seen7d: profile.seen7d,
                                                recentSongs: recentSongs,
                                                recentArtists: artistWindow,
                                                recentTags: recentTags,
                                                dislikedKeys: dislikedKeys,
                                                dislikedArtists: dislikedArtists)
            guard factor > 0 else { continue }
            out.append(HeartbeatScored(song: base.song,
                                       score: base.score * factor,
                                       reason: base.reason,
                                       detail: base.detail))
        }
        return out.sorted { $0.score > $1.score }
    }







    private func hotCandidates(profile: HeartbeatProfile,
                               exclude: Set<String>) async -> [HeartbeatScored] {
        let songs = await loadHotPool()
        guard !songs.isEmpty else { return [] }

        let session = Set(recentSongs.map { $0.id })
        let now = Date()
        var out: [HeartbeatScored] = []
        for (idx, song) in songs.enumerated() {
            guard !exclude.contains(song.id), !session.contains(song.id) else { continue }
            guard !dislikedKeys.contains(song.id) else { continue }
            guard HeartbeatRules.isPlayableCandidate(song) else { continue }
            if let last = profile.lastPlayed[song.id],
               now.timeIntervalSince(last) < 7 * 86_400 {
                continue
            }
            out.append(HeartbeatScored(song: song,
                                       score: 100 - Double(idx),
                                       reason: .hot,
                                       detail: "\(idx + 1)"))
        }
        return out
    }


    private func loadHotPool() async -> [Song] {
        let today = DiscoverRules.today
        if hotPoolDay == today, !hotPool.isEmpty { return hotPool }

        if let cached = KuwoChart.cachedPageAnyDay(.hot), !cached.songs.isEmpty {
            hotPool = DiscoverRules.pick(Array(cached.songs.prefix(HeartbeatRules.hotSourceSize)),
                                         limit: HeartbeatRules.hotPoolLimit)
            if !hotPool.isEmpty {
                hotPoolDay = today
                return hotPool
            }
        }

        if let page = try? await KuwoChart.fetchPage(.hot), !page.songs.isEmpty {
            hotPool = DiscoverRules.pick(Array(page.songs.prefix(HeartbeatRules.hotSourceSize)),
                                         limit: HeartbeatRules.hotPoolLimit)
            if !hotPool.isEmpty {
                hotPoolDay = today
                return hotPool
            }
        }
        return []
    }








    private func libraryCandidates(profile: HeartbeatProfile) -> [HeartbeatScored] {
        let library = LibraryStore.shared
        let downloads = downloadSongs()
        let downloadIDs = Set(downloads.map(\.id))
        let favoriteIDs = Set(library.favorites.map(\.id))
        let currentID = openEvent?.key ?? recentSongs.last?.id

        var seen = Set<String>()
        var songs: [Song] = []
        for song in library.favorites + downloads + library.recentSongs {
            guard seen.insert(song.id).inserted else { continue }
            guard song.id != currentID, !dislikedKeys.contains(song.id) else { continue }
            guard HeartbeatRules.isPlayableCandidate(song) else { continue }
            songs.append(song)
        }
        guard !songs.isEmpty else { return [] }


        let ordered = songs.sorted { a, b in
            let la = profile.lastPlayed[a.id] ?? .distantPast
            let lb = profile.lastPlayed[b.id] ?? .distantPast
            return la < lb
        }
        return ordered.enumerated().map { idx, song in
            let reason: HeartbeatReason = downloadIDs.contains(song.id)
                ? .download
                : (favoriteIDs.contains(song.id) ? .favorite : .explore)
            return HeartbeatScored(song: song,
                                   score: 90 - Double(idx) * 0.5,
                                   reason: reason,
                                   detail: HeartbeatRules.primarySinger(song))
        }
    }





    private func catalogCandidates() async -> [HeartbeatScored] {
        let words = DiscoverCatalog.hotSeedWords
        guard !words.isEmpty else { return [] }
        let day = DiscoverRules.today
        let queries = (0..<2).map { words[((day + $0) % words.count + words.count) % words.count] }

        var pool: [Song] = []
        await withTaskGroup(of: [Song].self) { group in
            for q in queries {
                group.addTask {
                    let result = await SearchService.shared.searchRanked(keyword: q, limit: 8)
// search-pool-ok：心动候选池（小批），结果原样进池后再打分
                    return result.songs
                }
            }
            for await songs in group {
                pool.append(contentsOf: songs)
            }
        }
        guard !pool.isEmpty else { return [] }

        let originals = DiscoverRules.pick(pool, limit: 10)
        let base = originals.isEmpty ? SearchRanker.dedupe(pool) : originals
        var out: [HeartbeatScored] = []
        for (idx, song) in base.enumerated() {
            guard !dislikedKeys.contains(song.id) else { continue }
            guard HeartbeatRules.isPlayableCandidate(song) else { continue }
            out.append(HeartbeatScored(song: song,
                                       score: 80 - Double(idx),
                                       reason: .hot,
                                       detail: ""))
        }
        return out
    }







    private func startPrefetch(_ pick: Pick) {
        guard let url = pick.streamURL, prefetchTasks[pick.song.id] == nil else { return }
        let song = pick.song
        let format = pick.streamFormat
        prefetchTasks[song.id] = Task { [weak self] in
            guard let self else { return }
            let local = await self.downloadToCache(urlString: url, format: format, song: song)
            guard !Task.isCancelled else { return }
            if let local, let idx = self.upcoming.firstIndex(where: { $0.song.id == song.id }) {
                self.upcoming[idx].localURL = local
            }
            self.prefetchTasks[song.id] = nil
            self.prunePrefetch()
        }
    }


    private func cancelPrefetch(_ songID: String) {
        prefetchTasks[songID]?.cancel()
        prefetchTasks[songID] = nil
    }


    private func resolveSource(_ song: Song) async -> StreamSource? {
        if let quick = await DownloadResolver.quickPick(song: song, want: .high) {
            return quick.source
        }
        let plan = await DownloadResolver.plan(song: song, want: .high, deadline: 8)
        return plan.picked?.source
    }

    private func downloadToCache(urlString: String, format: String, song: Song) async -> URL? {
        guard let url = URL(string: urlString), url.scheme?.hasPrefix("http") == true else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 90
        request.setValue(APIClient.mobileUA, forHTTPHeaderField: "User-Agent")
        request.setValue("https://music.qq.com/", forHTTPHeaderField: "Referer")
        do {
            let (tmp, response) = try await URLSession.shared.download(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            let attrs = try? FileManager.default.attributesOfItem(atPath: tmp.path)
            let size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
            guard size > 50_000, size < 80 * 1_024 * 1_024 else { return nil }
            let dest = cacheDir.appendingPathComponent("\(cachedFilePrefix(for: song)).\(audioExtension(format: format, url: urlString))")
            removeCachedFiles(prefix: cachedFilePrefix(for: song))
            try FileManager.default.moveItem(at: tmp, to: dest)
            return dest
        } catch {
            return nil
        }
    }


    private func cachedFilePrefix(for song: Song) -> String {
        "hb_" + sanitized(song.id)
    }

    private func sanitized(_ raw: String) -> String {
        let allowed = Set("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        var out = ""
        for c in raw where allowed.contains(c) { out.append(c) }
        let trimmed = String(out.prefix(48))
        return trimmed.isEmpty ? "song" : trimmed
    }


    private func audioExtension(format: String, url: String) -> String {
        let known: Set<String> = ["flac", "mp3", "m4a", "aac", "ogg", "wav"]
        let fmt = format.lowercased()
        if known.contains(fmt) { return fmt }
        let ext = URL(string: url)?.pathExtension.lowercased() ?? ""
        return known.contains(ext) ? ext : "mp3"
    }

    private func removeCachedFiles(prefix: String) {
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: cacheDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { return }
        for file in files where file.lastPathComponent.hasPrefix(prefix + ".") {
            try? FileManager.default.removeItem(at: file)
        }
    }





    private func prunePrefetch() {
        let keepPrefixes = upcoming.map { cachedFilePrefix(for: $0.song) }
            + [openEvent.map { cachedFilePrefix(for: $0.song) }].compactMap { $0 }
            + recentSongs.suffix(3).map { cachedFilePrefix(for: $0) }
        guard let files = try? FileManager.default.contentsOfDirectory(
            at: cacheDir, includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]) else { return }
        let now = Date()
        for file in files {
            let name = file.lastPathComponent
            if keepPrefixes.contains(where: { name.hasPrefix($0 + ".") }) { continue }
            let mtime = (try? file.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate) ?? now
            if now.timeIntervalSince(mtime) < 600 { continue }
            try? FileManager.default.removeItem(at: file)
        }
    }



    func dislike(_ song: Song) {
        dislikedKeys.insert(song.id)
        let singer = HeartbeatRules.primarySinger(song)
        if !singer.isEmpty { dislikedArtists.insert(singer) }
        persistDislikes()
        cancelPrefetch(song.id)
        upcoming.removeAll { $0.song.id == song.id }
        if active { schedulePlan(delay: 0.5) }
    }

    func clearDislikes() {
        dislikedKeys.removeAll()
        dislikedArtists.removeAll()
        persistDislikes()
        if active { schedulePlan(delay: 0.2) }
    }

    func isDisliked(_ song: Song) -> Bool { dislikedKeys.contains(song.id) }

    private func persistDislikes() {
        defaults.set(Array(dislikedKeys), forKey: Self.keyDisliked)
        defaults.set(Array(dislikedArtists), forKey: Self.keyDislikedArtists)
    }



    private var eventsURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent(Self.eventsFile)
    }

    private func loadEvents() {
        guard let data = try? Data(contentsOf: eventsURL),
              let list = try? JSONDecoder().decode([HeartbeatPlayEvent].self, from: data) else {
            return
        }
        events = Array(list.suffix(Self.maxEvents))
    }



    private func saveEvents() {
        let snapshot = events
        let url = eventsURL
        DispatchQueue.global(qos: .utility).async {
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: url, options: .atomic)
        }
    }
}
