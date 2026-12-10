import Foundation


protocol SearchAdapter: Sendable {
    var platform: MusicPlatform { get }

    func search(keyword: String, limit: Int, page: Int) async throws -> [Song]


    func searchForDownload(keyword: String, limit: Int, page: Int) async throws -> [Song]
}

extension SearchAdapter {

    func search(keyword: String, limit: Int) async throws -> [Song] {
        try await search(keyword: keyword, limit: limit, page: 1)
    }


    func searchForDownload(keyword: String, limit: Int, page: Int) async throws -> [Song] {
        try await search(keyword: keyword, limit: limit, page: page)
    }
}



struct QQSearchAdapter: SearchAdapter {
    let platform: MusicPlatform = .qq









    static let mobileTimeout: TimeInterval = 2
    static let webTimeout: TimeInterval = NetTimeouts.search

    func search(keyword: String, limit: Int, page: Int = 1) async throws -> [Song] {


        if Self.usesMobileFirst(page: page),
           let songs = await Self.mobileSearch(keyword: keyword, limit: limit, page: page) {
            return songs
        }
        if let songs = await Self.webSearch(keyword: keyword, limit: limit, page: page) {
            return songs
        }



        let fallback = await Self.metingTencentSearch(keyword: keyword, limit: limit)
        if !fallback.isEmpty { return fallback }
        throw APIError.timeout
    }


    static func usesMobileFirst(page: Int) -> Bool { page <= 1 }







    func searchForDownload(keyword: String, limit: Int, page: Int) async throws -> [Song] {
        async let mobile = Self.mobileSearch(keyword: keyword, limit: limit, page: page)
        async let web = Self.webSearch(keyword: keyword, limit: limit, page: page)
        let (m, w) = await (mobile, web)
        let merged = Self.mergeByMid((m ?? []) + (w ?? []), limit: limit)
        if !merged.isEmpty { return merged }
        return await Self.metingTencentSearch(keyword: keyword, limit: limit)
    }



    static func mergeByMid(_ songs: [Song], limit: Int) -> [Song] {
        var seen = Set<String>()
        var out: [Song] = []
        for s in songs where seen.insert(s.platformID).inserted {
            out.append(s)
            if out.count >= max(1, limit) { break }
        }
        return out
    }


    static func mobileURL(keyword: String, limit: Int, page: Int) -> String {
        let n = min(max(1, limit), 50)
        return "https://shc.y.qq.com/soso/fcgi-bin/search_for_qq_cp"
            + "?p=\(max(1, page))&n=\(n)&w=\(APIClient.encode(keyword))&format=json&from=android"
    }


    static func webURL(keyword: String, limit: Int, page: Int) -> String {
        return "https://c.y.qq.com/soso/fcgi-bin/client_search_cp"
            + "?p=\(max(1, page))&n=\(limit)&w=\(APIClient.encode(keyword))&format=json"
    }



    static func parse(_ json: [String: Any]) -> [Song]? {
        if let code = json["code"] as? Int, code != 0 { return nil }
        guard let list = json.nested(["data", "song", "list"]) as? [[String: Any]] else { return nil }
        let songs = Self.songs(fromQQ: list)
        return songs.isEmpty ? nil : songs
    }

    static func mobileSearch(keyword: String, limit: Int, page: Int) async -> [Song]? {
        guard let json = try? await APIClient.shared.getJSON(
            mobileURL(keyword: keyword, limit: limit, page: page),
            headers: ["Referer": "https://y.qq.com/"], timeout: mobileTimeout) else { return nil }
        return parse(json)
    }

    static func webSearch(keyword: String, limit: Int, page: Int) async -> [Song]? {
        guard let json = try? await APIClient.shared.getJSON(
            webURL(keyword: keyword, limit: limit, page: page),
            headers: ["Referer": "https://y.qq.com/"], timeout: webTimeout) else { return nil }
        return parse(json)
    }


    static func metingTencentSearch(keyword: String, limit: Int) async -> [Song] {
        let url = "https://api.qijieya.cn/meting/?server=tencent&type=search&id="
            + APIClient.encode(keyword)

        guard let raw = try? await APIClient.shared.getJSONArray(url, timeout: 2) else { return [] }
        let items = raw.compactMap { $0 as? [String: Any] }
        var seen = Set<String>()
        var out: [Song] = []
        for item in items {
            guard let u = item["url"] as? String,
                  let mid = tencentMid(fromMetingURL: u), seen.insert(mid).inserted else { continue }
            let name = (item["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            let artist = item["artist"] as? String ?? ""
            out.append(Song.make(platform: .qq, platformID: mid, name: name, singer: artist,
                                 album: "", duration: 0, picURL: nil))
            if out.count >= max(1, limit) { break }
        }
        return out
    }




    static func tencentMid(fromMetingURL url: String) -> String? {
        guard url.contains("server=tencent"), let range = url.range(of: "id=") else { return nil }
        let tail = url[range.upperBound...]
        let mid = tail.prefix { $0.isLetter || $0.isNumber }
        guard mid.count >= 10 else { return nil }
        return String(mid)
    }


    static func songs(fromQQ list: [[String: Any]]) -> [Song] {
        var songs: [Song] = []
        for item in list {
            guard let name = item["songname"] as? String, !name.isEmpty,
                  let mid = item["songmid"] as? String, !mid.isEmpty else { continue }
            let singers = (item["singer"] as? [[String: Any]] ?? [])
                .compactMap { $0["name"] as? String }
                .joined(separator: "/")
            let album = item["albumname"] as? String ?? ""
            let dur = (item["interval"] as? Int) ?? 0
            let albumMid = item["albummid"] as? String ?? ""
            let pic = albumMid.isEmpty
                ? nil
                : "https://y.gtimg.cn/music/photo_new/T002R300x300M000\(albumMid).jpg"
            songs.append(Song.make(platform: .qq, platformID: mid, name: name, singer: singers,
                              album: album, duration: Double(dur), picURL: pic))
        }
        return songs
    }
}










struct NeteaseSearchAdapter: SearchAdapter {
    let platform: MusicPlatform = .netease

    func search(keyword: String, limit: Int, page: Int = 1) async throws -> [Song] {

        let offset = max(0, page - 1) * limit
        let url = "https://music.163.com/api/search/get"
            + "?s=\(APIClient.encode(keyword))&type=1&offset=\(offset)&limit=\(limit)"


        if let json = try? await APIClient.shared.getJSON(
            url, headers: ["Referer": "https://music.163.com/"], timeout: 4),
           (json["code"] as? Int) == 200,
           let list = json.nested(["result", "songs"]) as? [[String: Any]] {
            let songs = Self.songs(fromOfficial: list)
            if !songs.isEmpty {
                return await Self.fillCovers(songs)
            }
        }

        let fallback = await Self.gdstudioSearch(keyword: keyword, limit: limit, page: page)
        if !fallback.isEmpty { return fallback }
        return []
    }

    static func songs(fromOfficial list: [[String: Any]]) -> [Song] {
        var songs: [Song] = []
        for item in list {
            guard let id = item["id"] as? Int, id > 0,
                  let name = item["name"] as? String, !name.isEmpty else { continue }
            let artists = (item["artists"] as? [[String: Any]] ?? [])
                .compactMap { $0["name"] as? String }
                .joined(separator: "/")
            let album = (item["album"] as? [String: Any])?["name"] as? String ?? ""
            let durMs = (item["duration"] as? Int) ?? 0
            songs.append(Song.make(platform: .netease, platformID: String(id), name: name,
                              singer: artists, album: album,
                              duration: Double(durMs / 1000), picURL: nil))
        }
        return songs
    }






    static func songs(fromGdstudio items: [[String: Any]],
                      platform: MusicPlatform = .netease) -> [Song] {
        var seen = Set<String>()
        var songs: [Song] = []
        for item in items {
            let id: String
            if let n = item["id"] as? Int { id = String(n) }
            else if let s = item["id"] as? String, !s.isEmpty { id = s }
            else { continue }
            guard !id.isEmpty, seen.insert(id).inserted else { continue }
            let name = (item["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            let artists: String
            if let arr = item["artist"] as? [String] {
                artists = arr.joined(separator: "/")
            } else if let s = item["artist"] as? String {
                artists = s
            } else {
                artists = ""
            }
            let album = item["album"] as? String ?? ""
            songs.append(Song.make(platform: platform, platformID: id, name: name,
                              singer: artists, album: album, duration: 0, picURL: nil))
        }
        return songs
    }




    static func songs(fromMeting items: [[String: Any]]) -> [Song] {
        var seen = Set<String>()
        var songs: [Song] = []
        for item in items {
            guard let url = item["url"] as? String,
                  let id = neteaseId(fromMetingURL: url), seen.insert(id).inserted else { continue }
            let name = (item["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            let artist = item["artist"] as? String ?? ""
            songs.append(Song.make(platform: .netease, platformID: id, name: name,
                                   singer: artist, album: "", duration: 0, picURL: nil))
        }
        return songs
    }


    static func neteaseId(fromMetingURL url: String) -> String? {
        guard url.contains("server=netease"), let range = url.range(of: "id=") else { return nil }
        let tail = url[range.upperBound...]
        let digits = tail.prefix { $0.isNumber }
        return digits.isEmpty ? nil : String(digits)
    }

    static func metingSearch(keyword: String, limit: Int = 10) async -> [Song] {
        let url = "https://api.qijieya.cn/meting/?type=search&id=\(APIClient.encode(keyword))"
        guard let raw = try? await APIClient.shared.getJSONArray(url, timeout: 6) else { return [] }
        let items = raw.compactMap { $0 as? [String: Any] }
        return songs(fromMeting: Array(items.prefix(max(1, limit))))
    }

    static func gdstudioSearch(keyword: String, limit: Int, page: Int = 1) async -> [Song] {
        await gdstudioSearch(keyword: keyword, source: "netease", platform: .netease,
                             limit: limit, page: page)
    }






    static func gdstudioSearch(keyword: String, source: String,
                               platform: MusicPlatform,
                               limit: Int, page: Int = 1) async -> [Song] {
        let url = "https://music-api.gdstudio.xyz/api.php"
            + "?types=search&source=\(APIClient.encode(source))&name=\(APIClient.encode(keyword))"
            + "&count=\(max(1, min(limit, 30)))&pages=\(max(1, page))"
        guard let raw = try? await APIClient.shared.getJSONArray(
            url, headers: ["User-Agent": "LX-Music-Mobile"], timeout: 10) else { return [] }
        let items = raw.compactMap { $0 as? [String: Any] }
        return songs(fromGdstudio: items, platform: platform)
    }







    private static func fillCovers(_ songs: [Song]) async -> [Song] {
        guard !songs.isEmpty else { return songs }
        let ids = songs.prefix(20).map(\.platformID).joined(separator: ",")
        let url = "https://music.163.com/api/song/detail?ids=[\(ids)]"
        guard let json = try? await APIClient.shared.getJSON(
            url, headers: ["Referer": "https://music.163.com/"], timeout: 3),
              let arr = json["songs"] as? [[String: Any]] else { return songs }
        var pics: [String: String] = [:]
        var originals: [String: OriginalInfo] = [:]
        for o in arr {
            guard let id = o["id"] as? Int else { continue }
            if let pic = (o["album"] as? [String: Any])?["picUrl"] as? String, !pic.isEmpty {
                pics[String(id)] = pic
            }
            if let info = originalInfo(fromDetail: o) {
                originals[String(id)] = info
            }
        }
        guard !pics.isEmpty || !originals.isEmpty else { return songs }
        return songs.map { s in
            let pic = (s.picURL ?? "").isEmpty ? pics[s.platformID] : nil
            let original = originals[s.platformID]
            guard pic != nil || original != nil else { return s }
            return Song.make(platform: s.platform, platformID: s.platformID, name: s.name,
                             singer: s.singer, album: s.album, duration: s.duration,
                             picURL: pic ?? s.picURL, meta: s.meta, original: original)
        }
    }







    static func originalInfo(fromDetail o: [String: Any]) -> OriginalInfo? {
        let code = (o["originCoverType"] as? Int) ?? 0
        let mark: OriginalMark
        switch code {
        case 1: mark = .original
        case 2: mark = .cover
        default: mark = .unknown
        }
        var artist = ""
        var title = ""
        var platformID = ""
        if let data = o["originSongSimpleData"] as? [String: Any] {
            title = (data["name"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            artist = (data["artists"] as? [[String: Any]] ?? [])
                .compactMap { ($0["name"] as? String)?.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .joined(separator: "/")
            if let sid = data["songId"] as? Int, sid > 0 { platformID = String(sid) }
        }
        guard mark != .unknown || !artist.isEmpty else { return nil }
        return OriginalInfo(source: "netease", mark: mark,
                            artist: artist, title: title, platformID: platformID)
    }
}













enum NeteaseLookup {

    struct Outcome {
        let songs: [Song]

        let debug: String

        let url: String

        let top: [String]
    }

    static func lookup(keyword: String, src: Song, limit: Int = 10) async -> Outcome {
        var accepted: [Song] = []
        var debug: [String] = []
        var seen = Set<String>()
        var top: [String] = []


        func absorb(_ songs: [Song], _ label: String, _ started: Date) -> Int {
            var kept = 0
            for c in songs {
                let key = "\(c.platform.rawValue)_\(c.platformID)"
                guard seen.insert(key).inserted else { continue }
                if NameMatch.sameRecording(src: src, cand: c) {
                    accepted.append(c)
                    kept += 1
                }
            }
            let ms = Int(Date().timeIntervalSince(started) * 1000)
            debug.append("\(label)\(songs.count)/收\(kept)(\(ms)ms)")
            return kept
        }


        var t0 = Date()
        let url = NeteaseLookup.officialURL(keyword: keyword, limit: limit)
        let official = await NeteaseLookup.official(keyword: keyword, limit: limit)
        top = official.prefix(3).map { "\($0.name)|\($0.singer)|\($0.durationSec)s" }
        let keptOfficial = absorb(official, "官方", t0)


        if keptOfficial == 0 {
            t0 = Date()
            let gd = await NeteaseSearchAdapter.gdstudioSearch(keyword: keyword, limit: limit)
            if absorb(gd, "gdstudio", t0) == 0 {

                t0 = Date()
                let meting = await NeteaseSearchAdapter.metingSearch(keyword: keyword, limit: limit)
                _ = absorb(meting, "meting", t0)
            }
        }

        return Outcome(songs: accepted,
                       debug: debug.joined(separator: " → "),
                       url: url.removingPercentEncoding ?? url,
                       top: top)
    }



    static func officialURL(keyword: String, limit: Int) -> String {
        "https://music.163.com/api/search/get"
            + "?s=\(APIClient.encode(keyword))&type=1&offset=0&limit=\(max(1, min(limit, 30)))"
    }



    static func relaxedSame(src: Song, cand: Song) -> Bool {
        NameMatch.sameRecording(src: src, cand: cand)
    }

    private static func official(keyword: String, limit: Int) async -> [Song] {
        guard let json = try? await APIClient.shared.getJSON(
            officialURL(keyword: keyword, limit: limit),
            headers: ["Referer": "https://music.163.com/"], timeout: 4),
              (json["code"] as? Int) == 200,
              let list = json.nested(["result", "songs"]) as? [[String: Any]] else { return [] }
        return NeteaseSearchAdapter.songs(fromOfficial: list)
    }
}



struct KuwoSearchAdapter: SearchAdapter {
    let platform: MusicPlatform = .kuwo

    func search(keyword: String, limit: Int, page: Int = 1) async throws -> [Song] {
        let rn = min(limit, 50)
        let url = "https://search.kuwo.cn/r.s"
            + "?all=\(APIClient.encode(keyword))&ft=music&rn=\(rn)&pn=\(max(1, page))"
            + "&rformat=json&encoding=utf8&vipver=MUSIC_8.7.8.0_WX"
        let text = try await APIClient.shared.getString(url, headers: ["Referer": "https://www.kuwo.cn/"])
        let records = KuwoParser.relevantRecords(KuwoParser.extractAbsList(from: text), keyword: keyword)

        var songs: [Song] = []
        var variants: [Song] = []
        for item in records {
            let name = (item["SONGNAME"] ?? item["NAME"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let rid = (item["MUSICRID"] ?? "").replacingOccurrences(of: "MUSIC_", with: "")
            guard !name.isEmpty, !rid.isEmpty else { continue }
            let artist = item["ARTIST"] ?? ""
            let album = item["ALBUM"] ?? ""
            let dur = KuwoParser.parseDuration(item["DURATION"] ?? "")








            let song = Song.make(platform: .kuwo, platformID: rid, name: name, singer: artist,
                            album: album, duration: Double(dur), picURL: nil)

            if KuwoParser.isVariant(name) { variants.append(song) } else { songs.append(song) }
        }
        return songs.isEmpty ? variants : songs
    }
}




struct KugouSearchAdapter: SearchAdapter {
    let platform: MusicPlatform = .kugou

    func search(keyword: String, limit: Int, page: Int = 1) async throws -> [Song] {
        let url = "https://mobiles.kugou.com/api/v3/search/song"
            + "?format=json&keyword=\(APIClient.encode(keyword))&page=\(max(1, page))&pagesize=\(limit)&showtype=1"
        let json = try await APIClient.shared.getJSON(url, headers: ["Referer": "https://www.kugou.com/"])
        guard let list = json.nested(["data", "info"]) as? [[String: Any]] else {
            throw APIError.parse("酷狗搜索结果结构异常")
        }
        var songs: [Song] = []
        for item in list {
            guard let name = item["songname"] as? String, !name.isEmpty,
                  let hash = item["hash"] as? String, !hash.isEmpty else { continue }
            let singer = item["singername"] as? String ?? ""
            let album = item["album_name"] as? String ?? ""
            let dur = (item["duration"] as? Int) ?? 0
            var pic: String? = nil
            let trans = item["trans_param"] as? [String: Any]
            if let union = trans?["union_cover"] as? String, !union.isEmpty {
                pic = union.replacingOccurrences(of: "{size}", with: "500")
                    .replacingOccurrences(of: "http://", with: "https://")
            }
            songs.append(Song.make(platform: .kugou, platformID: hash, name: name, singer: singer,
                              album: album, duration: Double(dur), picURL: pic,
                              original: Self.originalInfo(fromSearchItem: item)))
        }
        return songs
    }









    static func originalInfo(fromSearchItem item: [String: Any]) -> OriginalInfo? {
        var mark: OriginalMark = .unknown
        if let trans = item["trans_param"] as? [String: Any],
           let raw = trans["is_original"] as? Int {
            switch raw {
            case 1: mark = .original
            case 2: mark = .cover
            case 4: mark = .variant
            default: mark = .unknown
            }
        } else if (item["isoriginal"] as? Int) == 1 {
            mark = .original
        }
        guard mark != .unknown else { return nil }
        return OriginalInfo(source: "kugou", mark: mark)
    }
}


enum SearchAdapters {
    static let all: [SearchAdapter] = [
        QQSearchAdapter(),
        NeteaseSearchAdapter(),
        KuwoSearchAdapter(),
        KugouSearchAdapter(),
    ]

    static var platforms: [MusicPlatform] { all.map(\.platform) }
}

