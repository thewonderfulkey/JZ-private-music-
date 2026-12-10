import Foundation




























struct ImportedPlaylist: Codable, Identifiable, Hashable {
    let platform: MusicPlatform

    let sourceID: String
    let name: String
    let creator: String
    let cover: String
    let songs: [Song]
    let importedAt: Date


    var id: String { "\(platform.rawValue)_\(sourceID)" }


    var metaLine: String {
        var parts = ["\(songs.count) 首", platform.displayName]
        if !creator.isEmpty { parts.append(creator) }
        return parts.joined(separator: " · ")
    }
}



enum PlaylistImportError: LocalizedError {

    case unrecognized

    case empty

    case blocked(String)

    var errorDescription: String? {
        switch self {
        case .unrecognized:
            return "没认出这是哪家的歌单链接（支持 QQ / 网易云 / 酷我 / 酷狗）"
        case .empty:
            return "歌单里没读到歌曲（可能是私密歌单，或链接已失效）"
        case .blocked(let why):
            return why
        }
    }
}



enum PlaylistImport {


    struct Link: Equatable {
        let platform: MusicPlatform
        let sourceID: String
    }


    static let pageSize = 100


    static let maxSongs = 1000

    static let maxPages = 10






    static func extractURLString(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let start = trimmed.range(of: "http") else { return nil }
        var candidate = String(trimmed[start.lowerBound...])
        let stop = CharacterSet.whitespacesAndNewlines
            .union(CharacterSet(charactersIn: "，。；、）】「」\"'<>"))
        if let end = candidate.rangeOfCharacter(from: stop) {
            candidate = String(candidate[..<end.lowerBound])
        }

        while let last = candidate.last, ",.!?;:".contains(last) {
            candidate.removeLast()
        }
        return candidate.isEmpty ? nil : candidate
    }











    static func detect(_ text: String) -> Link? {
        guard var raw = extractURLString(text) else { return nil }
        if raw.contains("%"), let decoded = raw.removingPercentEncoding { raw = decoded }
        guard let comps = URLComponents(string: raw), let rawHost = comps.host?.lowercased() else {
            return nil
        }
        let host = rawHost.hasPrefix("www.") ? String(rawHost.dropFirst(4)) : rawHost

        var path = comps.path
        var query: [String: String] = [:]
        func absorb(_ items: [URLQueryItem]?) {
            for item in items ?? [] { query[item.name.lowercased()] = item.value ?? "" }
        }
        absorb(comps.queryItems)

        if let fragment = comps.fragment, fragment.contains("?") {
            let tail = fragment.hasPrefix("/") ? fragment : "/" + fragment
            if let inner = URLComponents(string: tail) {
                absorb(inner.queryItems)
                if !inner.path.isEmpty, inner.path != "/" { path += inner.path }
            }
        }

        if host == "qq.com" || host.hasSuffix(".qq.com") {
            if let id = digits(query["id"] ?? query["disstid"] ?? query["songlistid"] ?? "") {
                return Link(platform: .qq, sourceID: id)
            }
            if let id = numberAfter("playlist", in: path) {
                return Link(platform: .qq, sourceID: id)
            }
            return nil
        }

        if host == "163.com" || host.hasSuffix(".163.com")
            || host == "163cn.tv" || host.hasSuffix(".163cn.tv") {
            if let id = digits(query["id"] ?? "") {
                return Link(platform: .netease, sourceID: id)
            }
            if let id = numberAfter("playlist", in: path) {
                return Link(platform: .netease, sourceID: id)
            }
            return nil
        }

        if host == "kuwo.cn" || host.hasSuffix(".kuwo.cn") {
            if let id = digits(query["pid"] ?? query["id"] ?? "") {
                return Link(platform: .kuwo, sourceID: id)
            }
            if let id = numberAfter("playlist_detail", in: path) ?? numberAfter("playlist", in: path) {
                return Link(platform: .kuwo, sourceID: id)
            }
            return nil
        }

        if host == "kugou.com" || host.hasSuffix(".kugou.com") {
            for part in path.split(separator: "/") where part.hasPrefix("gcid_") {
                return Link(platform: .kugou, sourceID: String(part))
            }
            if let id = digits(query["specialid"] ?? query["listid"] ?? "") {
                return Link(platform: .kugou, sourceID: id)
            }
            if let id = numberAfter("single", in: path) {
                return Link(platform: .kugou, sourceID: id)
            }
            return nil
        }

        return nil
    }





    static func resolve(_ text: String) async -> Link? {
        if let link = detect(text) { return link }
        guard let raw = extractURLString(text),
              let url = URL(string: raw.removingPercentEncoding ?? raw),
              isKnownHost(url.host) else { return nil }
        guard let final = await followRedirect(url) else { return nil }
        return detect(final.absoluteString)
    }


    static func isKnownHost(_ rawHost: String?) -> Bool {
        guard let rawHost = rawHost?.lowercased() else { return false }
        let host = rawHost.hasPrefix("www.") ? String(rawHost.dropFirst(4)) : rawHost
        for family in ["qq.com", "163.com", "163cn.tv", "kuwo.cn", "kugou.com"] {
            if host == family || host.hasSuffix("." + family) { return true }
        }
        return false
    }


    static func followRedirect(_ url: URL) async -> URL? {
        var request = URLRequest(url: url)
        request.timeoutInterval = NetTimeouts.media
        request.setValue(APIClient.mobileUA, forHTTPHeaderField: "User-Agent")
        guard let (_, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<400).contains(http.statusCode) else { return nil }
        return response.url
    }



    static func numberAfter(_ segment: String, in path: String) -> String? {
        let parts = path.split(separator: "/").map { String($0) }
        guard let index = parts.firstIndex(of: segment), index + 1 < parts.count else { return nil }
        return digits(parts[index + 1])
    }


    static func digits(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let run = trimmed.prefix { $0.isNumber }
        return run.isEmpty ? nil : String(run)
    }



    static func fetch(_ link: Link) async throws -> ImportedPlaylist {
        switch link.platform {
        case .qq: return try await fetchQQ(link.sourceID)
        case .netease: return try await fetchNetease(link.sourceID)
        case .kuwo: return try await fetchKuwo(link.sourceID)
        case .kugou: return try await fetchKugou(link.sourceID)
        case .local: throw APIError.parse("本地文件不是网络歌单，不能导入")
        }
    }



    static func qqURL(_ disstid: String) -> String {
        "https://c.y.qq.com/qzone/fcg-bin/fcg_ucc_getcdinfo_byids_cp.fcg"
            + "?type=1&json=1&utf8=1&onlysong=0&new_format=1&format=json&disstid=\(disstid)"
    }

    static func fetchQQ(_ disstid: String) async throws -> ImportedPlaylist {
        let json = try await APIClient.shared.getJSON(
            qqURL(disstid),
            headers: ["Referer": "https://y.qq.com/"],
            timeout: 25
        )
        guard let playlist = parseQQ(json, sourceID: disstid) else {
            throw PlaylistImportError.empty
        }
        return playlist
    }


    static func parseQQ(_ json: [String: Any], sourceID: String) -> ImportedPlaylist? {
        guard let cd = (json["cdlist"] as? [[String: Any]])?.first else { return nil }
        let list = cd["songlist"] as? [[String: Any]] ?? []
        let songs: [Song] = list.compactMap { item -> Song? in
            guard let mid = text(item["mid"]), !mid.isEmpty,
                  let name = text(item["name"]), !name.isEmpty else { return nil }
            let singers = (item["singer"] as? [[String: Any]] ?? [])
                .compactMap { $0["name"] as? String }
                .joined(separator: "/")
            let album = item["album"] as? [String: Any]
            let albumName = text(album?["name"]) ?? ""
            let albumMid = text(album?["mid"]) ?? ""

            let pic = albumMid.isEmpty
                ? nil
                : "https://y.gtimg.cn/music/photo_new/T002R300x300M000\(albumMid).jpg"
            let duration = Double(number(item["interval"]) ?? 0)
            return Song.make(platform: .qq, platformID: mid, name: name, singer: singers,
                             album: albumName, duration: duration, picURL: pic)
        }
        let unique = dedupe(songs)
        guard !unique.isEmpty else { return nil }
        return ImportedPlaylist(
            platform: .qq,
            sourceID: sourceID,
            name: TextClean.text(text(cd["dissname"]) ?? "QQ 歌单"),
            creator: TextClean.text(text(cd["nickname"]) ?? text(cd["nick"]) ?? ""),
            cover: httpsURL(text(cd["logo"]) ?? ""),
            songs: unique,
            importedAt: Date()
        )
    }














    static let neteaseSongBatch = 200

    static func neteaseURL(_ id: String) -> String {
        "https://music.163.com/api/v6/playlist/detail?id=\(id)&n=\(maxSongs)&s=8"
    }


    static func neteaseSongsURL(_ ids: [String]) -> String {
        "https://music.163.com/api/song/detail?ids="
            + APIClient.encode("[\(ids.joined(separator: ","))]")
    }

    static func fetchNetease(_ id: String) async throws -> ImportedPlaylist {
        let json = try await APIClient.shared.getJSON(
            neteaseURL(id),
            headers: ["Referer": "https://music.163.com/"],
            timeout: 25
        )
        guard let meta = parseNeteaseMeta(json) else {
            throw PlaylistImportError.blocked("网易云歌单打不开（私密歌单或链接已失效）")
        }
        let primary = parseNeteaseSongs(playlistTracks(json))
        let trackIDs = Array(neteaseTrackIDs(json).prefix(maxSongs))


        var fetched: [Song] = []
        if trackIDs.count > primary.count {
            let known = Set(primary.map(\.platformID))
            for chunk in trackIDs.filter({ !known.contains($0) }).chunked(neteaseSongBatch) {
                if let songs = try? await fetchNeteaseSongs(ids: chunk) {
                    fetched.append(contentsOf: songs)
                }
            }
        }

        let songs = mergeNetease(trackIDs: trackIDs, primary: primary, fetched: fetched)
        guard !songs.isEmpty else { throw PlaylistImportError.empty }
        return ImportedPlaylist(
            platform: .netease,
            sourceID: id,
            name: meta.name,
            creator: meta.creator,
            cover: meta.cover,
            songs: songs,
            importedAt: Date()
        )
    }


    static func fetchNeteaseSongs(ids: [String]) async throws -> [Song] {
        let json = try await APIClient.shared.getJSON(
            neteaseSongsURL(ids),
            headers: ["Referer": "https://music.163.com/"],
            timeout: 25
        )
        return parseNeteaseSongs(json["songs"] as? [[String: Any]] ?? [])
    }


    static func playlistTracks(_ json: [String: Any]) -> [[String: Any]] {
        (json["playlist"] as? [String: Any])?["tracks"] as? [[String: Any]] ?? []
    }


    static func neteaseTrackIDs(_ json: [String: Any]) -> [String] {
        guard let pl = json["playlist"] as? [String: Any],
              let list = pl["trackIds"] as? [[String: Any]] else { return [] }
        return list.compactMap { item -> String? in
            guard let id = text(item["id"]), !id.isEmpty, id != "0" else { return nil }
            return id
        }
    }


    static func parseNeteaseMeta(_ json: [String: Any]) -> (name: String, creator: String, cover: String)? {
        if let code = number(json["code"]), code != 200 { return nil }
        guard let pl = json["playlist"] as? [String: Any] else { return nil }
        let creator = (pl["creator"] as? [String: Any]).flatMap { text($0["nickname"]) } ?? ""
        return (
            name: TextClean.text(text(pl["name"]) ?? "网易云歌单"),
            creator: TextClean.text(creator),
            cover: httpsURL(text(pl["coverImgUrl"]) ?? "")
        )
    }


    static func neteaseSong(from item: [String: Any]) -> Song? {
        guard let songID = text(item["id"]), !songID.isEmpty, songID != "0",
              let name = text(item["name"]), !name.isEmpty else { return nil }
        let artistItems = (item["ar"] as? [[String: Any]])
            ?? (item["artists"] as? [[String: Any]])
            ?? []
        let singers = artistItems.compactMap { $0["name"] as? String }.joined(separator: "/")
        let album = (item["al"] as? [String: Any]) ?? (item["album"] as? [String: Any])
        let albumName = text(album?["name"]) ?? ""
        let pic: String? = text(album?["picUrl"]).map { httpsURL($0) }
        let ms = number(item["dt"]) ?? number(item["duration"]) ?? 0
        return Song.make(platform: .netease, platformID: songID, name: name, singer: singers,
                         album: albumName, duration: Double(ms) / 1000.0, picURL: pic)
    }

    static func parseNeteaseSongs(_ list: [[String: Any]]) -> [Song] {
        dedupe(list.compactMap { neteaseSong(from: $0) })
    }



    static func mergeNetease(trackIDs: [String], primary: [Song], fetched: [Song]) -> [Song] {
        guard !trackIDs.isEmpty else { return Array(dedupe(primary).prefix(maxSongs)) }
        var byID: [String: Song] = [:]
        for song in primary { byID[song.platformID] = song }
        for song in fetched where byID[song.platformID] == nil { byID[song.platformID] = song }
        var seen = Set<String>()
        var out: [Song] = []
        for id in trackIDs {
            guard out.count < maxSongs, seen.insert(id).inserted, let song = byID[id] else { continue }
            out.append(song)
        }
        return out
    }


    static func parseNetease(_ json: [String: Any], sourceID: String) -> ImportedPlaylist? {
        guard let meta = parseNeteaseMeta(json) else { return nil }
        let songs = mergeNetease(trackIDs: neteaseTrackIDs(json),
                                 primary: parseNeteaseSongs(playlistTracks(json)),
                                 fetched: [])
        guard !songs.isEmpty else { return nil }
        return ImportedPlaylist(
            platform: .netease,
            sourceID: sourceID,
            name: meta.name,
            creator: meta.creator,
            cover: meta.cover,
            songs: songs,
            importedAt: Date()
        )
    }



    static func fetchKuwo(_ pid: String) async throws -> ImportedPlaylist {
        var releases: [KuwoPlaylist.Release] = []
        var summary: KuwoPlaylist.Summary?
        var page = 0
        while page < maxPages {
            guard let detail = try? await KuwoPlaylist.fetchDetail(pid: pid, page: page) else {

                if page == 0 { throw PlaylistImportError.blocked("酷我歌单打不开（私密歌单或链接已失效）") }
                break
            }
            summary = detail.summary
            releases.append(contentsOf: detail.releases)
            if detail.releases.count < KuwoPlaylist.pageSize || releases.count >= maxSongs { break }
            page += 1
        }
        guard let summary, !releases.isEmpty else { throw PlaylistImportError.empty }
        let songs = Array(dedupe(releases.map(\.song)).prefix(maxSongs))
        return ImportedPlaylist(
            platform: .kuwo,
            sourceID: pid,
            name: TextClean.text(summary.name.isEmpty ? "酷我歌单" : summary.name),
            creator: TextClean.text(summary.creator),
            cover: httpsURL(summary.cover),
            songs: songs,
            importedAt: Date()
        )
    }



    static let kugouHeaders = ["Referer": "https://m.kugou.com/"]

    static func kugouInfoURL(_ specialID: String) -> String {
        "https://mobiles.kugou.com/api/v3/special/info?specialid=\(specialID)&version=8000&plat=0"
    }

    static func kugouSongsURL(_ specialID: String, page: Int) -> String {
        "https://mobiles.kugou.com/api/v3/special/song?specialid=\(specialID)"
            + "&page=\(page)&pagesize=\(pageSize)&version=8000&plat=0"
    }

    static func fetchKugou(_ sourceID: String) async throws -> ImportedPlaylist {
        var specialID = sourceID
        var name = "酷狗歌单"
        var creator = ""
        var cover = ""

        if sourceID.hasPrefix("gcid_") {
            let html = try await APIClient.shared.getString(
                "https://m.kugou.com/songlist/\(sourceID)/",
                headers: kugouHeaders,
                timeout: 20
            )
            guard let parsed = firstMatch(#""specialid"\s*:\s*"?(\d+)"#, in: html) else {
                throw PlaylistImportError.blocked("这个酷狗歌单链接解析不出歌单 id（可能已失效）")
            }
            specialID = parsed
            if let inline = firstMatch(#""name"\s*:\s*"([^"]+)""#, in: html) {
                name = TextClean.text(inline)
            }
            if let inlineCover = firstMatch(#""cover"\s*:\s*"([^"]+)""#, in: html) {
                cover = kugouCover(inlineCover)
            }
        }


        if let info = try? await APIClient.shared.getJSON(kugouInfoURL(specialID),
                                                          headers: kugouHeaders, timeout: 15),
           let data = info["data"] as? [String: Any] {
            if let realName = text(data["specialname"]), !realName.isEmpty {
                name = TextClean.text(realName)
            }
            if let nick = text(data["nickname"]) { creator = TextClean.text(nick) }
            if let img = text(data["imgurl"]) ?? text(data["cover"]), !img.isEmpty {
                cover = kugouCover(img)
            }
        }

        var songs: [Song] = []
        var page = 1
        while page <= maxPages {
            guard let json = try? await APIClient.shared.getJSON(kugouSongsURL(specialID, page: page),
                                                                 headers: kugouHeaders, timeout: 20),
                  let list = json.nested(["data", "info"]) as? [[String: Any]] else { break }
            songs.append(contentsOf: parseKugouSongs(list))
            let total = number(json.nested(["data", "total"])) ?? 0
            if list.count < pageSize || (total > 0 && songs.count >= total) || songs.count >= maxSongs {
                break
            }
            page += 1
        }

        let unique = Array(dedupe(songs).prefix(maxSongs))
        guard !unique.isEmpty else {
            throw PlaylistImportError.blocked("酷狗歌单里没读到歌曲（私密歌单或链接已失效）")
        }
        return ImportedPlaylist(
            platform: .kugou,
            sourceID: sourceID,
            name: name,
            creator: creator,
            cover: cover,
            songs: unique,
            importedAt: Date()
        )
    }



    static func parseKugouSongs(_ list: [[String: Any]]) -> [Song] {
        list.compactMap { item -> Song? in
            guard let hash = text(item["hash"]), !hash.isEmpty,
                  let raw = text(item["filename"]), !raw.isEmpty else { return nil }
            let split = splitKugouFilename(raw)
            guard !split.name.isEmpty else { return nil }
            let duration = Double(number(item["duration"]) ?? 0)
            let union = (item["trans_param"] as? [String: Any])?["union_cover"] as? String ?? ""
            let pic: String? = union.isEmpty ? nil : kugouCover(union)
            return Song.make(platform: .kugou, platformID: hash, name: split.name,
                             singer: split.artist, album: "", duration: duration, picURL: pic)
        }
    }


    static func splitKugouFilename(_ raw: String) -> (name: String, artist: String) {
        let cleaned = raw.replacingOccurrences(of: "\\/", with: "/")
        guard let range = cleaned.range(of: " - ") else { return (TextClean.text(cleaned), "") }
        let artist = String(cleaned[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
        let name = String(cleaned[range.upperBound...]).trimmingCharacters(in: .whitespaces)
        if artist.isEmpty || name.isEmpty { return (TextClean.text(cleaned), "") }
        return (TextClean.text(name), TextClean.text(artist))
    }


    static func kugouCover(_ raw: String) -> String {
        let unescaped = raw.replacingOccurrences(of: "\\/", with: "/")
        let sized = unescaped.replacingOccurrences(of: "{size}", with: "400")
        return httpsURL(sized)
    }




    static func dedupe(_ songs: [Song]) -> [Song] {
        var seen = Set<String>()
        return songs.filter { seen.insert($0.id).inserted }
    }









    static func replacing(_ existing: [ImportedPlaylist],
                          with fresh: ImportedPlaylist) -> [ImportedPlaylist] {
        var list = existing.filter { $0.id != fresh.id }
        list.insert(fresh, at: 0)
        return list
    }


    static func httpsURL(_ raw: String) -> String {
        guard raw.hasPrefix("http://") else { return raw }
        return "https://" + raw.dropFirst("http://".count)
    }


    static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              match.numberOfRanges > 1 else { return nil }
        return ns.substring(with: match.range(at: 1))
    }


    static func text(_ any: Any?) -> String? {
        if let s = any as? String { return s }
        if let n = any as? NSNumber { return n.stringValue }
        return nil
    }

    static func number(_ any: Any?) -> Int? {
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
