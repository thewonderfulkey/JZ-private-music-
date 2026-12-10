import Foundation




















enum KuwoChart {


    struct Chart: Identifiable, Hashable {
        let webId: String
        let mobileId: String
        let name: String

        var id: String { mobileId }





        static let hot = Chart(webId: "489927", mobileId: "16", name: "酷我热歌榜")
    }


    struct Page {
        let name: String
        let publishedDate: String
        let songs: [Song]

        var count: Int { songs.count }
    }


    static let headers = ["Referer": "https://www.kuwo.cn/"]

    static func songsURL(mobileId: String, page: Int = 0, rn: Int = 100) -> String {
        "https://kbangserver.kuwo.cn/ksong.s?from=pc&type=bang&id=\(mobileId)&pn=\(page)&rn=\(rn)"
    }





    static func fetchPage(_ chart: Chart, rn: Int = 100, day: Int = KuwoChart.today) async throws -> Page {
        let json = try await APIClient.shared.getJSON(
            songsURL(mobileId: chart.mobileId, rn: rn),
            headers: headers,
            timeout: 20
        )
        guard let page = parsePage(json) else {
            throw APIError.parse("榜单解析失败（\(chart.name)）")
        }
        save(page, for: chart, day: day)
        return page
    }






    static func latestPublishedDate(_ chart: Chart) async -> String? {
        guard let json = try? await APIClient.shared.getJSON(
            songsURL(mobileId: chart.mobileId, rn: 1),
            headers: headers, timeout: 12),
            let pub = json["pub"] as? String, !pub.isEmpty else { return nil }
        return pub
    }



    static var today: Int { DiscoverRules.today }

    private static func cacheKey(_ chart: Chart) -> String {
        "kw_chart_page_v1_\(chart.mobileId)"
    }

    private struct CachedPage: Codable {
        let day: Int
        let name: String
        let publishedDate: String
        let songs: [Song]
    }


    static func cachedPageAnyDay(_ chart: Chart) -> Page? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey(chart)),
              let cached = try? JSONDecoder().decode(CachedPage.self, from: data),
              !cached.songs.isEmpty else { return nil }
        return Page(name: cached.name, publishedDate: cached.publishedDate, songs: cached.songs)
    }


    static func cachedPage(_ chart: Chart, publishedDate: String) -> Page? {
        guard let page = cachedPageAnyDay(chart), page.publishedDate == publishedDate else { return nil }
        return page
    }

    static func save(_ page: Page, for chart: Chart, day: Int = KuwoChart.today) {
        let cached = CachedPage(day: day, name: page.name,
                                publishedDate: page.publishedDate, songs: page.songs)
        guard let data = try? JSONEncoder().encode(cached) else { return }
        UserDefaults.standard.set(data, forKey: cacheKey(chart))
    }





    static func parsePage(_ json: [String: Any]) -> Page? {
        let list = json["musiclist"] as? [[String: Any]] ?? []

        let songs = JunkAudioRules.filter(list.compactMap(song(from:)))
        guard !songs.isEmpty else { return nil }
        return Page(
            name: (json["name"] as? String) ?? "",
            publishedDate: (json["pub"] as? String) ?? "",
            songs: songs
        )
    }

    static func song(from item: [String: Any]) -> Song? {

        guard let rid = text(item["id"]), !rid.isEmpty else { return nil }
        guard let rawName = text(item["name"]), !rawName.isEmpty else { return nil }
        return Song(
            platform: .kuwo,
            platformID: rid,
            name: TextClean.text(rawName),
            singer: TextClean.text(text(item["artist"]) ?? ""),
            album: TextClean.text(text(item["album"]) ?? ""),
            duration: TimeInterval(durationSec(from: item)),
            picURL: nil
        )
    }




    static func durationSec(from item: [String: Any]) -> Int {
        for key in ["song_duration", "duration"] {
            if let n = number(item[key]), n > 0 { return n }
        }
        return 0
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
