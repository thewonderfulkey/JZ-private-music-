import Foundation
import JZCore

public enum SearchEndpoints {
    public static func qq(keyword: String, limit: Int, page: Int) -> URL? {
        make("https://shc.y.qq.com/soso/fcgi-bin/search_for_qq_cp", [
            "format": "json", "from": "android",
            "n": String(boundedLimit(limit)), "p": String(max(page, 1)),
            "w": keyword,
        ])
    }

    public static func netease(keyword: String, limit: Int, page: Int) -> URL? {
        make("https://music.163.com/api/search/get", [
            "limit": String(limit), "offset": String(offset(limit: limit, page: page)),
            "s": keyword, "type": "1",
        ])
    }

    public static func kuwo(keyword: String, limit: Int, page: Int) -> URL? {
        make("https://search.kuwo.cn/r.s", [
            "all": keyword, "encoding": "utf8", "ft": "music",
            "pn": String(max(page, 1)), "rformat": "json",
            "rn": String(boundedLimit(limit)), "vipver": "MUSIC_8.7.8.0_WX",
        ])
    }

    public static func kugou(keyword: String, limit: Int, page: Int) -> URL? {
        make("https://mobiles.kugou.com/api/v3/search/song", [
            "format": "json", "keyword": keyword, "page": String(max(page, 1)),
            "pagesize": String(limit), "showtype": "1",
        ])
    }

    static func offset(limit: Int, page: Int) -> Int {
        max(page - 1, 0) * limit
    }

    private static func boundedLimit(_ limit: Int) -> Int {
        min(max(limit, 1), 50)
    }

    private static func make(_ base: String, _ query: [String: String]) -> URL? {
        var components = URLComponents(string: base)
        components?.queryItems = query
            .sorted { $0.key < $1.key }
            .map { URLQueryItem(name: $0.key, value: $0.value) }
        return components?.url
    }
}
