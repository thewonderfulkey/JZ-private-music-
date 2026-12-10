import Foundation













struct NeteaseChartBrief: Sendable, Equatable {
    let id: String
    let name: String
    let updateFrequency: String
    let cover: String?
    let trackCount: Int
}



struct NeteaseBannerItem: Sendable, Equatable, Codable {
    let image: String
    let title: String

    let playlistID: String?
}


struct NeteasePlaylistBrief: Sendable, Equatable, Codable {
    let id: String
    let name: String
    let cover: String?
    let trackCount: Int
}


struct NeteaseTrackPage: Sendable, Equatable {
    let name: String
    let cover: String?
    let songs: [Song]
}

enum NeteaseDiscover {

    private static let headers = ["Referer": "https://music.163.com/"]
    private static let timeout: TimeInterval = NetTimeouts.standard



    static func charts() async -> [NeteaseChartBrief] {
        guard let json = try? await APIClient.shared.getJSON(
            "https://music.163.com/api/toplist", headers: headers, timeout: timeout) else { return [] }
        return parseChartList(json)
    }






    static func trackPage(id: String, limit: Int = 100) async -> NeteaseTrackPage? {
        let v3 = "https://music.163.com/api/v3/playlist/detail?id=\(id)&n=\(limit)"
        if let json = try? await APIClient.shared.getJSON(v3, headers: headers, timeout: timeout),
           let page = parseTrackPage(json), !page.songs.isEmpty {
            return page
        }
        let v1 = "https://music.163.com/api/playlist/detail?id=\(id)"
        if let json = try? await APIClient.shared.getJSON(v1, headers: headers, timeout: timeout),
           let page = parseTrackPage(json), !page.songs.isEmpty {
            return page
        }
        return nil
    }

    static func chartSongs(id: String, limit: Int = 100) async -> [Song] {
        await trackPage(id: id, limit: limit)?.songs ?? []
    }


    static func playlistDetail(id: String, limit: Int = 100) async -> NeteaseTrackPage? {
        await trackPage(id: id, limit: limit)
    }

    static func banners() async -> [NeteaseBannerItem] {
        guard let json = try? await homePage() else { return [] }
        return parseBanners(json)
    }

    static func playlists(limit: Int = 30) async -> [NeteasePlaylistBrief] {
        guard let json = try? await APIClient.shared.getJSON(
            "https://music.163.com/api/playlist/list?cat=%E5%85%A8%E9%83%A8&limit=\(limit)&offset=0",
            headers: headers, timeout: timeout) else { return [] }
        return parsePlaylists(json)
    }

    private static func homePage() async throws -> [String: Any] {
        try await APIClient.shared.getJSON(
            "https://music.163.com/api/homepage/block/page?refresh=false&cursor=&pageType=0",
            headers: headers, timeout: 10)
    }



    static func parseChartList(_ json: [String: Any]) -> [NeteaseChartBrief] {
        let list = json["list"] as? [[String: Any]] ?? []
        return list.compactMap { item in
            guard let id = intValue(item["id"]), id > 0,
                  let name = item["name"] as? String, !name.isEmpty else { return nil }
            let cover = (item["coverImgUrl"] as? String) ?? ""
            return NeteaseChartBrief(
                id: String(id), name: name,
                updateFrequency: (item["updateFrequency"] as? String) ?? "",
                cover: cover.isEmpty ? nil : cover,
                trackCount: intValue(item["trackCount"]) ?? 0)
        }
    }

    static func parseChartSongs(_ json: [String: Any]) -> [Song] {
        let playlist = (json["playlist"] as? [String: Any])
            ?? (json["result"] as? [String: Any]) ?? [:]
        let tracks = playlist["tracks"] as? [[String: Any]] ?? []

        return JunkAudioRules.filter(tracks.compactMap(song(fromTrack:)))
    }


    static func parseTrackPage(_ json: [String: Any], limit: Int = 100) -> NeteaseTrackPage? {
        let playlist = (json["playlist"] as? [String: Any])
            ?? (json["result"] as? [String: Any]) ?? [:]
        guard !playlist.isEmpty else { return nil }
        let songs = Array(parseChartSongs(json).prefix(limit))
        let name = (playlist["name"] as? String) ?? ""
        let cover = (playlist["coverImgUrl"] as? String) ?? ""
        return NeteaseTrackPage(name: name,
                                cover: cover.isEmpty ? nil : cover,
                                songs: songs)
    }


    static func parseBanners(_ json: [String: Any]) -> [NeteaseBannerItem] {
        var out: [NeteaseBannerItem] = []
        for block in blocks(json) where block["blockCode"] as? String == "HOMEPAGE_BANNER" {
            let ext = block["extInfo"] as? [String: Any] ?? [:]
            for banner in (ext["banners"] as? [[String: Any]]) ?? [] {
                guard let pic = banner["pic"] as? String, !pic.isEmpty else { continue }
                let targetType = intValue(banner["targetType"]) ?? -1
                let targetID = intValue(banner["targetId"]).map(String.init)
                    ?? (banner["targetId"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? ""
                let title = (banner["typeTitle"] as? String)
                    ?? (banner["mainTitle"] as? String) ?? ""
                let playlistID = (targetType == 1000 && !targetID.isEmpty) ? targetID : nil
                out.append(NeteaseBannerItem(image: pic, title: title, playlistID: playlistID))
            }
        }
        return out
    }

    static func parsePlaylists(_ json: [String: Any]) -> [NeteasePlaylistBrief] {
        let list = json["playlists"] as? [[String: Any]] ?? []
        return list.compactMap { item in
            guard let id = intValue(item["id"]), id > 0,
                  let name = item["name"] as? String, !name.isEmpty else { return nil }
            let cover = (item["coverImgUrl"] as? String) ?? ""
            return NeteasePlaylistBrief(id: String(id), name: name,
                                        cover: cover.isEmpty ? nil : cover,
                                        trackCount: intValue(item["trackCount"]) ?? 0)
        }
    }



    private static func blocks(_ json: [String: Any]) -> [[String: Any]] {
        ((json["data"] as? [String: Any])?["blocks"] as? [[String: Any]]) ?? []
    }



    private static func song(fromTrack item: [String: Any]) -> Song? {
        guard let id = intValue(item["id"]), id > 0,
              let name = item["name"] as? String, !name.isEmpty else { return nil }
        let artistList = (item["artists"] as? [[String: Any]])
            ?? (item["ar"] as? [[String: Any]]) ?? []
        let artists = artistList.compactMap { $0["name"] as? String }.joined(separator: "/")
        let albumDict = (item["album"] as? [String: Any])
            ?? (item["al"] as? [String: Any]) ?? [:]
        let album = (albumDict["name"] as? String) ?? ""
        let pic = (albumDict["picUrl"] as? String) ?? ""
        let ms = intValue(item["duration"]) ?? intValue(item["dt"]) ?? 0
        return Song.make(platform: .netease, platformID: String(id), name: name,
                         singer: artists, album: album,
                         duration: Double(ms / 1000),
                         picURL: pic.isEmpty ? nil : pic)
    }


    private static func intValue(_ any: Any?) -> Int? {
        if let n = any as? Int { return n }
        if let n = any as? NSNumber { return n.intValue }
        if let s = any as? String { return Int(s) }
        return nil
    }
}
