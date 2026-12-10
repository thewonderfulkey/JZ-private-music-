import Foundation




















enum KuwoPlaylist {



    struct Playlist: Hashable {
        let pid: String
        let name: String


        static let newSongs = Playlist(pid: "1082685104", name: "每日最新单曲推荐")
    }


    struct Release: Identifiable, Codable, Hashable {
        let song: Song
        let releaseDate: String

        var id: String { song.id }


        var shortDate: String {
            let parts = releaseDate.split(separator: "-")
            guard parts.count == 3 else { return releaseDate }
            return "\(parts[1])-\(parts[2])"
        }



        var albumLine: String {
            song.album.isEmpty ? "" : "收录于《\(song.album)》"
        }
    }



    static let moduleCards = 12




    struct Summary: Identifiable, Codable, Hashable {
        let id: String
        let name: String
        let cover: String
        let creator: String
        let songCount: Int
        let playCount: Int
    }


    struct SquarePage: Codable, Hashable {
        let total: Int
        let items: [Summary]
    }




    struct Detail: Codable {
        let summary: Summary
        let releases: [Release]
    }


    enum Sort: String, CaseIterable, Identifiable {
        case hot
        case new

        var id: String { rawValue }
        var title: String { self == .hot ? "热门" : "最新" }
    }


    static let pageSize = 100


    static let squarePageSize = 30


    static let headers = ["Referer": "https://www.kuwo.cn/"]

    static var today: Int { DiscoverRules.today }



    static func url(pid: String, page: Int = 0, rn: Int = pageSize) -> String {
        "https://wapi.kuwo.cn/api/www/playlist/playListInfo"
            + "?pid=\(pid)&pn=\(page)&rn=\(rn)&httpsStatus=1"
    }


    static func squareURL(sort: Sort, page: Int = 1, rn: Int = squarePageSize) -> String {
        "https://wapi.kuwo.cn/api/pc/classify/playlist/getRcmPlayList"
            + "?pn=\(page)&rn=\(rn)&order=\(sort.rawValue)&pay=0&pow=0&kbps=0"
    }





    static func fetch(_ playlist: Playlist,
                      page: Int = 0,
                      rn: Int = pageSize,
                      day: Int = KuwoPlaylist.today) async throws -> [Release] {
        let json = try await APIClient.shared.getJSON(
            url(pid: playlist.pid, page: page, rn: rn),
            headers: headers,
            timeout: 20
        )
        guard let releases = parse(json) else {
            throw APIError.parse("歌单解析失败（\(playlist.name)）")
        }
        save(releases, for: playlist, day: day)
        return releases
    }


    static func fetchSquare(sort: Sort,
                            page: Int = 1,
                            rn: Int = squarePageSize,
                            day: Int = KuwoPlaylist.today) async throws -> SquarePage {
        let json = try await APIClient.shared.getJSON(
            squareURL(sort: sort, page: page, rn: rn),
            headers: headers,
            timeout: 20
        )
        guard let result = parseSquare(json) else {
            throw APIError.parse("歌单广场解析失败（\(sort.title)）")
        }
        if page == 1 { saveSquare(result, sort: sort, day: day) }
        return result
    }



    static func latestNewPlaylistID() async -> String? {
        guard let json = try? await APIClient.shared.getJSON(
            squareURL(sort: .new, page: 1, rn: 1),
            headers: headers, timeout: 12),
            let page = parseSquare(json),
            let first = page.items.first else { return nil }
        return first.id
    }



    static func fetchDetail(pid: String,
                            page: Int = 0,
                            rn: Int = pageSize) async throws -> Detail {
        detailNetworkCalls += 1
        let json = try await APIClient.shared.getJSON(
            url(pid: pid, page: page, rn: rn),
            headers: headers,
            timeout: 20
        )
        guard let detail = parseDetail(json) else {
            throw APIError.parse("歌单详情解析失败")
        }
        return detail
    }





    static func parse(_ json: [String: Any]) -> [Release]? {
        guard let releases = rawReleases(json) else { return nil }
        return ordered(releases)
    }



    static func rawReleases(_ json: [String: Any]) -> [Release]? {
        if let code = number(json["code"]), code != 200 { return nil }
        guard let data = json["data"] as? [String: Any] else { return nil }


        let list = (data["musicList"] as? [[String: Any]])
            ?? (json["musiclist"] as? [[String: Any]])
            ?? []

        let releases = JunkAudioRules.filterReleases(list.compactMap(release(from:)))
        guard !releases.isEmpty else { return nil }
        return releases
    }



    static func parseSquare(_ json: [String: Any]) -> SquarePage? {
        if let code = number(json["code"]), code != 200 { return nil }
        guard let data = json["data"] as? [String: Any] else { return nil }
        let list = data["data"] as? [[String: Any]] ?? []
        let items = list.compactMap(summary(from:))
        guard !items.isEmpty else { return nil }
        return SquarePage(total: number(data["total"]) ?? items.count, items: items)
    }

    static func summary(from item: [String: Any]) -> Summary? {
        guard let id = text(item["id"]), !id.isEmpty else { return nil }
        guard let name = text(item["name"]), !name.isEmpty else { return nil }
        return Summary(
            id: id,
            name: TextClean.text(name),
            cover: https(text(item["img"]) ?? text(item["img1"]) ?? ""),
            creator: TextClean.text(text(item["uname"]) ?? ""),
            songCount: number(item["total"]) ?? 0,
            playCount: number(item["listencnt"]) ?? 0
        )
    }












    enum SquareMerge {


        static func dedup(_ items: [Summary]) -> [Summary] {
            var seen = Set<String>()
            var out: [Summary] = []
            out.reserveCapacity(items.count)
            for item in items where seen.insert(item.id).inserted {
                out.append(item)
            }
            return out
        }


        static func merge(_ old: [Summary], _ new: [Summary]) -> [Summary] {
            var seen = Set(old.map(\.id))
            var out = old
            for item in new where seen.insert(item.id).inserted {
                out.append(item)
            }
            return out
        }


        static func shouldRequest(page: Int,
                                  requested: Set<Int>,
                                  hasMore: Bool,
                                  loading: Bool) -> Bool {
            guard hasMore, !loading else { return false }
            return !requested.contains(page)
        }
    }

    static func parseDetail(_ json: [String: Any]) -> Detail? {

        guard let releases = rawReleases(json) else { return nil }
        guard let data = json["data"] as? [String: Any] else { return nil }
        let summary = Summary(
            id: text(data["id"]) ?? "",
            name: TextClean.text(text(data["name"]) ?? ""),
            cover: https(text(data["img"]) ?? ""),

            creator: TextClean.text(text(data["userName"]) ?? text(data["uname"]) ?? ""),
            songCount: number(data["total"]) ?? releases.count,
            playCount: number(data["listencnt"]) ?? 0
        )
        return Detail(summary: summary, releases: releases)
    }


    static func https(_ url: String) -> String {
        guard url.hasPrefix("http://") else { return url }
        return "https://" + url.dropFirst("http://".count)
    }

    static func release(from item: [String: Any]) -> Release? {

        guard let rid = text(item["rid"]), !rid.isEmpty, rid != "0" else { return nil }
        guard let rawName = text(item["name"]), !rawName.isEmpty else { return nil }




        let seconds = number(item["duration"])
        let duration = durationSec(seconds: seconds, minutes: text(item["songTimeMinutes"]))

        let song = Song(
            platform: .kuwo,
            platformID: rid,
            name: TextClean.text(rawName),
            singer: TextClean.text(text(item["artist"]) ?? ""),
            album: TextClean.text(text(item["album"]) ?? ""),
            duration: TimeInterval(duration),
            picURL: nil
        )
        return Release(song: song, releaseDate: text(item["releaseDate"]) ?? "")
    }




    static func durationSec(seconds: Int?, minutes: String?) -> Int {
        let bySeconds = max(0, seconds ?? 0)
        let byMinutes = parseMMSS(minutes)
        if bySeconds <= 0 { return byMinutes }
        if byMinutes > 0 && abs(bySeconds - byMinutes) > 5 { return byMinutes }
        return bySeconds
    }

    static func parseMMSS(_ text: String?) -> Int {
        guard let text else { return 0 }
        let parts = text.split(separator: ":")
        guard parts.count == 2,
              let m = Int(parts[0]), let s = Int(parts[1]), m >= 0, s >= 0, s < 60 else { return 0 }
        return m * 60 + s
    }





    static func ordered(_ releases: [Release]) -> [Release] {
        var seen = Set<String>()
        let unique = releases.filter { seen.insert($0.song.id).inserted }
        return unique.enumerated().sorted { a, b in
            let da = a.element.releaseDate
            let db = b.element.releaseDate
            if da != db {
                if da.isEmpty { return false }
                if db.isEmpty { return true }
                return da > db
            }
            return a.offset < b.offset
        }.map(\.element)
    }



    private static func cacheKey(_ playlist: Playlist) -> String {
        "kw_playlist_cache_v1_\(playlist.pid)"
    }

    private struct CachedReleases: Codable {
        let day: Int
        let releases: [Release]
    }


    static func cachedAnyDay(_ playlist: Playlist) -> [Release]? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey(playlist)),
              let cached = try? JSONDecoder().decode(CachedReleases.self, from: data),
              !cached.releases.isEmpty else { return nil }
        return cached.releases
    }


    static func cached(_ playlist: Playlist, day: Int = KuwoPlaylist.today) -> [Release]? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey(playlist)),
              let cached = try? JSONDecoder().decode(CachedReleases.self, from: data),
              cached.day == day,
              !cached.releases.isEmpty else { return nil }
        return cached.releases
    }

    static func save(_ releases: [Release], for playlist: Playlist, day: Int = KuwoPlaylist.today) {
        let cached = CachedReleases(day: day, releases: releases)
        guard let data = try? JSONEncoder().encode(cached) else { return }
        UserDefaults.standard.set(data, forKey: cacheKey(playlist))
    }



    private static func squareCacheKey(_ sort: Sort) -> String {
        "kw_square_v1_\(sort.rawValue)"
    }

    private struct CachedSquare: Codable {
        let day: Int
        let page: SquarePage
    }


    static func cachedSquare(_ sort: Sort, day: Int = KuwoPlaylist.today) -> SquarePage? {
        guard let data = UserDefaults.standard.data(forKey: squareCacheKey(sort)),
              let cached = try? JSONDecoder().decode(CachedSquare.self, from: data),
              cached.day == day, !cached.page.items.isEmpty else { return nil }
        return cached.page
    }


    static func cachedSquareAnyDay(_ sort: Sort) -> SquarePage? {
        guard let data = UserDefaults.standard.data(forKey: squareCacheKey(sort)),
              let cached = try? JSONDecoder().decode(CachedSquare.self, from: data),
              !cached.page.items.isEmpty else { return nil }
        return cached.page
    }

    static func saveSquare(_ page: SquarePage, sort: Sort, day: Int = KuwoPlaylist.today) {
        let cached = CachedSquare(day: day, page: page)
        guard let data = try? JSONEncoder().encode(cached) else { return }
        UserDefaults.standard.set(data, forKey: squareCacheKey(sort))
    }



    private static let newestIDKey = "kw_square_newest_id_v1"

    static func storedNewestID() -> String? {
        UserDefaults.standard.string(forKey: newestIDKey)
    }

    static func storeNewestID(_ id: String) {
        UserDefaults.standard.set(id, forKey: newestIDKey)
    }











    static let detailTTL: TimeInterval = 24 * 3600



    static private(set) var detailNetworkCalls = 0


    private final class DetailMemo: @unchecked Sendable {
        private let lock = NSLock()
        private var map: [String: (detail: Detail, savedAt: Date)] = [:]

        func get(_ pid: String) -> (Detail, Date)? {
            lock.lock()
            defer { lock.unlock() }
            guard let hit = map[pid] else { return nil }
            return (hit.detail, hit.savedAt)
        }

        func set(_ pid: String, _ detail: Detail, _ savedAt: Date) {
            lock.lock()
            defer { lock.unlock() }
            map[pid] = (detail, savedAt)
        }

        func removeAll() {
            lock.lock()
            defer { lock.unlock() }
            map.removeAll()
        }
    }

    private static let detailMemo = DetailMemo()

    private struct CachedDetailFile: Codable {
        let savedAt: Date
        let detail: Detail
    }

    private static var detailDirectory: URL? {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = caches.appendingPathComponent("playlist-details", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }


    private static func detailFileURL(_ pid: String) -> URL? {
        let safe = pid.unicodeScalars.map { String(format: "%02x", $0.value) }.joined()
        return detailDirectory?.appendingPathComponent("\(safe).json")
    }


    static func cachedDetail(pid: String, maxAge: TimeInterval = detailTTL) -> Detail? {
        if let hit = detailMemo.get(pid), Date().timeIntervalSince(hit.1) <= maxAge {
            return hit.0
        }
        guard let file = detailFileURL(pid),
              let data = try? Data(contentsOf: file),
              let cached = try? JSONDecoder().decode(CachedDetailFile.self, from: data),
              Date().timeIntervalSince(cached.savedAt) <= maxAge,
              !cached.detail.releases.isEmpty else { return nil }
        detailMemo.set(pid, cached.detail, cached.savedAt)
        return cached.detail
    }


    static func detailSavedAt(pid: String) -> Date? {
        if let hit = detailMemo.get(pid) { return hit.1 }
        guard let file = detailFileURL(pid),
              let data = try? Data(contentsOf: file),
              let cached = try? JSONDecoder().decode(CachedDetailFile.self, from: data) else { return nil }
        return cached.savedAt
    }


    static func saveDetail(_ detail: Detail, pid: String, at date: Date = Date()) {
        detailMemo.set(pid, detail, date)
        guard let file = detailFileURL(pid),
              let data = try? JSONEncoder().encode(CachedDetailFile(savedAt: date, detail: detail)) else { return }
        try? data.write(to: file, options: .atomic)
    }


    static func clearDetailCache() {
        detailMemo.removeAll()
        guard let dir = detailDirectory else { return }
        try? FileManager.default.removeItem(at: dir)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }



    private static func text(_ any: Any?) -> String? {
        if let s = any as? String { return s }
        if let n = any as? NSNumber { return n.stringValue }
        return nil
    }

    private static func number(_ any: Any?) -> Int? {
        if let n = any as? Int { return n }
        if let n = any as? NSNumber { return n.intValue }
        if let s = any as? String {
            let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
            if let n = Int(trimmed) { return n }
            if let d = Double(trimmed) { return Int(d) }
        }
        if let d = any as? Double { return Int(d) }
        return nil
    }
}
