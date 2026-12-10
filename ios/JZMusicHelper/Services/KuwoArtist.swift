import Foundation















enum KuwoArtist {


    struct Artist: Identifiable, Codable, Hashable {
        let id: String
        let name: String

        let alias: String
        let picURL: String
        let fans: Int
        let songCount: Int
        let albumCount: Int


        var initial: String {
            let first = name.trimmingCharacters(in: .whitespaces).prefix(1)
            return String(first).uppercased()
        }
    }

    struct Page: Codable, Hashable {
        let total: Int
        let items: [Artist]
    }


    struct Category: Identifiable, Hashable {
        let id: Int
        let title: String
    }

    static let categories: [Category] = [
        Category(id: 0, title: "全部"),
        Category(id: 11, title: "华语"),
        Category(id: 13, title: "欧美"),
        Category(id: 12, title: "组合"),
        Category(id: 4, title: "日韩男"),
        Category(id: 5, title: "日韩女"),
        Category(id: 6, title: "日韩组合"),
    ]


    static let pageSize = 30

    static let headers = ["Referer": "https://www.kuwo.cn/"]

    static var today: Int { DiscoverRules.today }


    static let letters: [String] = ["热门"] + (65...90).map { String(UnicodeScalar($0)!) }



    static func directoryURL(category: Int, prefix: String, page: Int = 1, rn: Int = pageSize) -> String {
        var url = "https://wapi.kuwo.cn/api/www/artist/artistInfo"
            + "?pn=\(page)&rn=\(rn)&category=\(category)"
        if !prefix.isEmpty {
            url += "&prefix=\(prefix.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? prefix)"
        }
        return url
    }

    static func songsURL(artistID: String, page: Int = 1, rn: Int = 50) -> String {
        "https://wapi.kuwo.cn/api/www/artist/artistMusic"
            + "?artistid=\(artistID)&pn=\(page)&rn=\(rn)"
    }



    static func fetchDirectory(category: Int,
                               prefix: String = "",
                               page: Int = 1,
                               rn: Int = pageSize,
                               day: Int = KuwoArtist.today) async throws -> Page {
        let json = try await APIClient.shared.getJSON(
            directoryURL(category: category, prefix: prefix, page: page, rn: rn),
            headers: headers,
            timeout: 20
        )
        guard let result = parseDirectory(json) else {
            throw APIError.parse("歌手列表解析失败")
        }

        if page == 1 && prefix.isEmpty {
            save(result, category: category, day: day)
        }
        return result
    }


    static func fetchSongs(artistID: String, page: Int = 1, rn: Int = 50) async throws -> [KuwoPlaylist.Release] {
        let page = try await fetchSongsPage(artistID: artistID, page: page, rn: rn)
        return page.items
    }





    struct SongsPage: Sendable, Equatable {
        let total: Int
        let items: [KuwoPlaylist.Release]
    }

    static func fetchSongsPage(artistID: String, page: Int = 1,
                               rn: Int = songsPerPage) async throws -> SongsPage {
        let json = try await APIClient.shared.getJSON(
            songsURL(artistID: artistID, page: page, rn: rn),
            headers: headers,
            timeout: 20
        )
        guard let parsed = parseSongsPage(json), !parsed.items.isEmpty else {
            throw APIError.parse("歌手歌曲解析失败")
        }
        return parsed
    }


    static let songsPerPage = 50
















    static let searchLimit = 24


    static let searchPageSize = 50



    static func searchURL(keyword: String, page: Int = 1, rn: Int = searchPageSize) -> String {
        "https://search.kuwo.cn/r.s"
            + "?all=\(APIClient.encode(keyword))&ft=music&rn=\(rn)&pn=\(max(1, page))"
            + "&rformat=json&encoding=utf8&vipver=MUSIC_8.7.8.0_WX"
    }


    static func fetchArtists(keyword: String, limit: Int = searchLimit) async throws -> [Artist] {
        let text = try await APIClient.shared.getString(
            searchURL(keyword: keyword),
            headers: headers,
            timeout: 8
        )
        return parseArtists(searchText: text, keyword: keyword, limit: limit)
    }


    static func parseArtists(searchText: String, keyword: String, limit: Int = searchLimit) -> [Artist] {
        ArtistSearchRules.artists(
            records: KuwoParser.extractAbsList(from: searchText),
            keyword: keyword,
            limit: limit
        )
    }






    static func artistProfileURL(keyword: String, limit: Int = 10) -> String {
        "https://search.kuwo.cn/r.s"
            + "?client=kt&all=\(APIClient.encode(keyword))"
            + "&pn=0&rn=\(max(1, limit))&uid=0&ver=kwplayer_ar_9.2.2.1&vipver=1"
            + "&ft=artist&newver=1&encoding=utf8&rformat=json"
    }

    static func fetchArtistProfiles(keyword: String, limit: Int = 10) async throws -> [Artist] {
        let raw = try await APIClient.shared.getString(
            artistProfileURL(keyword: keyword, limit: limit),
            headers: headers,
            timeout: 8
        )
        return parseArtistProfiles(raw)
    }













    static func rankProfiles(_ artists: [Artist], keyword: String,
                             limit: Int = searchLimit) -> [Artist] {
        guard !artists.isEmpty, limit > 0 else { return [] }
        let scored = artists.compactMap { artist -> (Artist, Int)? in
            guard let score = ArtistSearchRules.matchScore(name: artist.name,
                                                           alias: artist.alias,
                                                           query: keyword) else { return nil }
            return (artist, score)
        }
        guard let best = scored.map({ $0.1 }).min() else {
            return Array(artists.prefix(limit))
        }
        let ordered = scored
            .filter { $0.1 == best }
            .sorted { lhs, rhs in
                if lhs.0.songCount != rhs.0.songCount { return lhs.0.songCount > rhs.0.songCount }
                if lhs.0.name.count != rhs.0.name.count { return lhs.0.name.count < rhs.0.name.count }
                return lhs.0.id < rhs.0.id
            }
        var seen: Set<String> = []
        var result: [Artist] = []
        for item in ordered {
            let key = ArtistSearchRules.fold(item.0.name)
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            result.append(item.0)
            if result.count >= limit { break }
        }
        return result
    }



    static func fetchArtistCoverURL(artistID: String) async -> String? {
        guard let releases = try? await fetchSongs(artistID: artistID, page: 1, rn: 1),
              let song = releases.first?.song else { return nil }
        let pic = song.picURL ?? ""
        return pic.isEmpty ? nil : pic
    }








    static func fetchArtistSongCover(name: String) async -> String? {
        let text: String
        do {
            text = try await APIClient.shared.getString(
                searchURL(keyword: name), headers: headers, timeout: 8)
        } catch {
            return nil
        }
        return ArtistSearchRules.songCover(
            records: KuwoParser.extractAbsList(from: text), artistName: name)
    }





    static func parseArtistProfiles(_ raw: String) -> [Artist] {
        let base = "https://img1.kuwo.cn/star/starheads/"
        return KuwoParser.extractAbsList(from: raw).compactMap { item in
            guard let id = item["ARTISTID"]?.trimmingCharacters(in: .whitespaces), !id.isEmpty,
                  let name = item["ARTIST"],
                  !name.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            let pic = item["PICPATH"] ?? ""
            let picURL: String
            if pic.isEmpty {
                picURL = ""
            } else if pic.hasPrefix("http") {
                picURL = KuwoPlaylist.https(pic)
            } else {
                picURL = base + pic
            }
            return Artist(
                id: id,
                name: TextClean.text(name),
                alias: TextClean.text(item["AARTIST"] ?? ""),
                picURL: picURL,
                fans: number(item["ARTISTFANS"]) ?? 0,
                songCount: number(item["SONGNUM"]) ?? 0,
                albumCount: number(item["ALBUMNUM"]) ?? 0
            )
        }
    }



    static func parseDirectory(_ json: [String: Any]) -> Page? {
        if let code = number(json["code"]), code != 200 { return nil }
        guard let data = json["data"] as? [String: Any] else { return nil }
        let list = data["artistList"] as? [[String: Any]] ?? []
        let items = list.compactMap(artist(from:))
        guard !items.isEmpty else { return nil }
        return Page(total: number(data["total"]) ?? items.count, items: items)
    }

    static func artist(from item: [String: Any]) -> Artist? {
        guard let id = text(item["id"]), !id.isEmpty else { return nil }
        guard let name = text(item["name"]), !name.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        let pic = text(item["pic300"]) ?? text(item["pic"]) ?? text(item["pic120"]) ?? ""
        return Artist(
            id: id,
            name: TextClean.text(name),
            alias: TextClean.text(text(item["aartist"]) ?? ""),
            picURL: KuwoPlaylist.https(pic),
            fans: number(item["artistFans"]) ?? 0,
            songCount: number(item["musicNum"]) ?? 0,
            albumCount: number(item["albumNum"]) ?? 0
        )
    }

    static func parseSongs(_ json: [String: Any]) -> [KuwoPlaylist.Release]? {
        parseSongsPage(json)?.items
    }


    static func parseSongsPage(_ json: [String: Any]) -> SongsPage? {
        if let code = number(json["code"]), code != 200 { return nil }
        guard let data = json["data"] as? [String: Any] else { return nil }
        let list = data["list"] as? [[String: Any]] ?? []

        let releases = JunkAudioRules.filterReleases(list.compactMap(release(from:)))
        guard !releases.isEmpty else { return nil }
        return SongsPage(total: number(data["total"]) ?? releases.count, items: releases)
    }


    static func release(from item: [String: Any]) -> KuwoPlaylist.Release? {
        guard let rid = text(item["rid"]), !rid.isEmpty, rid != "0" else { return nil }
        guard let name = text(item["name"]), !name.isEmpty else { return nil }
        let seconds = number(item["duration"])
        let duration = KuwoPlaylist.durationSec(seconds: seconds, minutes: text(item["songTimeMinutes"]))
        let song = Song(
            platform: .kuwo,
            platformID: rid,
            name: TextClean.text(name),
            singer: TextClean.text(text(item["artist"]) ?? ""),
            album: TextClean.text(text(item["album"]) ?? ""),
            duration: TimeInterval(duration),
            picURL: KuwoPlaylist.https(text(item["pic"]) ?? text(item["albumpic"]) ?? "")
        )

        let date = text(item["releasedate"]) ?? text(item["releaseDate"]) ?? ""
        return KuwoPlaylist.Release(song: song, releaseDate: date)
    }



    private static func cacheKey(category: Int) -> String {
        "kw_artists_v1_\(category)"
    }

    private struct CachedPage: Codable {
        let day: Int
        let page: Page
    }

    static func cached(category: Int, day: Int = KuwoArtist.today) -> Page? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey(category: category)),
              let cached = try? JSONDecoder().decode(CachedPage.self, from: data),
              cached.day == day, !cached.page.items.isEmpty else { return nil }
        return cached.page
    }

    static func cachedAnyDay(category: Int) -> Page? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey(category: category)),
              let cached = try? JSONDecoder().decode(CachedPage.self, from: data),
              !cached.page.items.isEmpty else { return nil }
        return cached.page
    }

    static func save(_ page: Page, category: Int, day: Int = KuwoArtist.today) {
        let cached = CachedPage(day: day, page: page)
        guard let data = try? JSONEncoder().encode(cached) else { return }
        UserDefaults.standard.set(data, forKey: cacheKey(category: category))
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










enum ArtistSearchRules {



    static let artistPicBase = "https://img1.kuwo.cn/star/starheads/"


    struct Entry: Equatable {
        let id: String
        let name: String
    }

    private struct Bucket {
        var name: String
        var alias: String
        var pic: String
        var hits: Int
        var score: Int
    }

    static func artists(records: [[String: String]],
                        keyword: String,
                        limit: Int = KuwoArtist.searchLimit) -> [KuwoArtist.Artist] {
        let query = fold(keyword)
        guard !query.isEmpty else { return [] }

        var buckets: [String: Bucket] = [:]

        for record in records {
            let names = splitList(unescape(record["ARTIST"] ?? ""))
            let ids = splitList(unescape(record["allartistid"] ?? ""))
            let primaryID = unescape(record["ARTISTID"] ?? "").trimmingCharacters(in: .whitespaces)
            let alias = unescape(record["AARTIST"] ?? "").trimmingCharacters(in: .whitespaces)
            let rawPic = unescape(record["web_artistpic_short"] ?? "").trimmingCharacters(in: .whitespaces)




            let pic = names.count == 1 ? rawPic : ""

            for entry in entries(names: names, ids: ids, primaryID: primaryID) {
                guard !entry.id.isEmpty, entry.id != "0" else { continue }

                let entryAlias = entry.id == primaryID ? alias : ""
                guard let score = matchScore(name: entry.name, alias: entryAlias, query: query) else { continue }

                if var existing = buckets[entry.id] {
                    existing.hits += 1
                    existing.score = min(existing.score, score)
                    if existing.pic.isEmpty, !pic.isEmpty { existing.pic = pic }
                    buckets[entry.id] = existing
                } else {
                    buckets[entry.id] = Bucket(name: entry.name, alias: entryAlias,
                                               pic: pic, hits: 1, score: score)
                }
            }
        }


        let kept = buckets.filter { $0.value.score == 0 || $0.value.hits >= 2 }

        let ordered = kept.sorted { lhs, rhs in
            if lhs.value.score != rhs.value.score { return lhs.value.score < rhs.value.score }
            if lhs.value.hits != rhs.value.hits { return lhs.value.hits > rhs.value.hits }
            if lhs.value.name.count != rhs.value.name.count {
                return lhs.value.name.count < rhs.value.name.count
            }
            return lhs.key < rhs.key
        }

        return ordered.prefix(max(0, limit)).map { item in
            KuwoArtist.Artist(id: item.key,
                              name: item.value.name,
                              alias: item.value.alias,
                              picURL: picURL(item.value.pic),
                              fans: 0,
                              songCount: 0,
                              albumCount: 0)
        }
    }



    static func entries(names: [String], ids: [String], primaryID: String) -> [Entry] {
        guard !names.isEmpty else { return [] }
        if names.count == ids.count {
            return zip(names, ids).map { Entry(id: $0.1, name: $0.0) }
        }
        return names.enumerated().map { index, name in
            if index < ids.count { return Entry(id: ids[index], name: name) }
            return Entry(id: index == 0 ? primaryID : "", name: name)
        }
    }






    static func matchScore(name: String, alias: String, query: String) -> Int? {
        let n = fold(name)
        let a = fold(alias)
        let q = fold(query)
        guard !q.isEmpty else { return nil }
        if n == q { return 0 }
        if !a.isEmpty, a == q { return 0 }
        if n.hasPrefix(q) { return 1 }
        if !a.isEmpty, a.hasPrefix(q) { return 1 }
        if n.contains(q) { return 2 }
        if !a.isEmpty, a.contains(q) { return 3 }
        return nil
    }


    static func squash(_ s: String) -> String {
        String(s.lowercased().filter { $0.isLetter || $0.isNumber })
    }


    static func splitList(_ s: String) -> [String] {
        s.replacingOccurrences(of: "／", with: "&")
            .components(separatedBy: "&")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }






    static func simplifiedName(_ s: String) -> String {
        let transform = StringTransform(rawValue: "Traditional-Simplified")
        return s.applyingTransform(transform, reverse: false) ?? s
    }





    static func fold(_ s: String) -> String {
        simplifiedName(s).lowercased().filter { $0.isLetter || $0.isNumber }
    }



    static func tapNames(_ raw: String) -> [String] {
        raw.replacingOccurrences(of: "／", with: "/")
            .replacingOccurrences(of: "、", with: "/")
            .components(separatedBy: CharacterSet(charactersIn: "/&"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }





    static func uniqueTapNames(_ raw: String, limit: Int = 12) -> [String] {
        var seen: Set<String> = []
        var out: [String] = []
        for name in tapNames(raw) {
            let key = fold(name)
            guard !key.isEmpty, !seen.contains(key) else { continue }
            seen.insert(key)
            out.append(name)
            if out.count >= max(1, limit) { break }
        }
        return out
    }







    static func duplicateArtistIndices(_ ids: [String]) -> Set<Int> {
        var seen: Set<String> = []
        var duplicates: Set<Int> = []
        for (index, id) in ids.enumerated() where !id.isEmpty {
            if !seen.insert(id).inserted { duplicates.insert(index) }
        }
        return duplicates
    }







    static func songCover(records: [[String: String]], artistName: String) -> String? {
        let target = fold(artistName)
        guard !target.isEmpty else { return nil }
        var fallback: String?
        for record in records {
            let names = splitList(unescape(record["ARTIST"] ?? ""))
            guard names.contains(where: { fold($0) == target }) else { continue }
            let pic = unescape(record["web_artistpic_short"] ?? "")
                .trimmingCharacters(in: .whitespaces)
            guard !pic.isEmpty else { continue }
            if names.count == 1 { return picURL(pic) }
            if fallback == nil { fallback = picURL(pic) }
        }
        return fallback
    }







    static func bestMatch(_ artists: [KuwoArtist.Artist], for raw: String) -> KuwoArtist.Artist? {
        let names = tapNames(raw)
        guard let primary = names.first else { return nil }
        let p = fold(primary)
        guard !p.isEmpty else { return nil }


        func keys(_ a: KuwoArtist.Artist) -> [String] {
            [fold(a.name), fold(a.alias)].filter { !$0.isEmpty }
        }

        if let hit = artists.first(where: { keys($0).contains(p) }) { return hit }
        for name in names.dropFirst() {
            let s = fold(name)
            if !s.isEmpty, let hit = artists.first(where: { keys($0).contains(s) }) { return hit }
        }
        if let hit = artists.first(where: {
            keys($0).contains { k in
                min(k.count, p.count) >= 2 && (k.contains(p) || p.contains(k))
            }
        }) {
            return hit
        }
        return nil
    }





    static func unescape(_ s: String) -> String {
        guard s.contains("\\") else { return s }
        let chars = Array(s)
        var out = ""
        out.reserveCapacity(chars.count)
        var i = 0
        while i < chars.count {
            guard chars[i] == "\\" else {
                out.append(chars[i])
                i += 1
                continue
            }
            var j = i
            while j < chars.count, chars[j] == "\\" { j += 1 }
            if j + 4 < chars.count, chars[j] == "u",
               let code = UInt32(String(chars[(j + 1)...(j + 4)]), radix: 16),
               let scalar = UnicodeScalar(code) {
                out.append(Character(scalar))
                i = j + 5
                continue
            }

            out.append("\\")
            i += 1
        }
        return out
    }


    static func picURL(_ path: String) -> String {
        let p = path.trimmingCharacters(in: .whitespaces)
        guard !p.isEmpty else { return "" }
        if p.lowercased().hasPrefix("http") { return KuwoPlaylist.https(p) }
        return artistPicBase + p
    }
}





enum CountFormat {

    static func short(_ value: Int) -> String {
        guard value > 0 else { return "0" }
        if value >= 100_000_000 {
            return trim(String(format: "%.1f", Double(value) / 100_000_000)) + "亿"
        }
        if value >= 10_000 {
            return trim(String(format: "%.1f", Double(value) / 10_000)) + "万"
        }
        return "\(value)"
    }


    private static func trim(_ text: String) -> String {
        text.hasSuffix(".0") ? String(text.dropLast(2)) : text
    }
}
