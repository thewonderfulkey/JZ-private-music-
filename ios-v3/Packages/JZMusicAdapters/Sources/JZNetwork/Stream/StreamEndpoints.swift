import Foundation
import JZCore

/// 取流后端的全部外部接口面：地址、查询参数、质量映射、签名字段、请求头。
/// 适配器只调这里的构造器，不自己拼 URL；接口地址或参数变化只改这一个文件。
/// 所有地址一律 https（G08 不允许明文 http 字面量）。
public enum StreamEndpoints {
    // MARK: - 请求头常量（旧版 APIClient.mobileUA 照搬）

    /// 旧版 APIClient.mobileUA 原值：接口与媒体验真共用。
    public static let mobileUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) "
        + "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1"
    public static let jsonAccept = "application/json, text/javascript, */*; q=0.01"
    /// gdstudio 网关要求它自己的 UA（旧版同口径）。
    public static let lxMusicUserAgent = "LX-Music-Mobile"

    // MARK: - 平台 Referer（接口请求与媒体验真共用）

    public static let qqReferer = "https://y.qq.com/"
    public static let neteaseReferer = "https://music.163.com/"
    public static let kuwoReferer = "https://www.kuwo.cn/"
    /// 酷狗官方 playInfo 的 Referer（旧版同值）。
    public static let kugouReferer = "https://m.kugou.com/"
    /// 星海酷狗接口的 Referer（旧版同值，与官方 playInfo 不同）。
    public static let kugouWebReferer = "https://www.kugou.com/"

    // MARK: - 签名 / 协议常量（旧版 SourceAdapters 原值）

    /// cyapi QQ 直链的固定 key。
    static let cyapiKey = "1ffdf5733f5d538760e63d7e46ba17438d9f7b9dfc18c51be1109386fd74c3a1"
    /// oiapi 网易的固定 key（溯音版）。
    static let oiapiKey = "oiapi-ef6133b7-ac2f-dc7d-878c-d3e207a82575"
    /// 妖狐酷我搜索的固定 key。
    static let yaohuKey = "nvgKtvzw7CFSNFrDhA6"
    /// 落月 v3 的上游风控码：遇到它按旧版再取一次（见 LuoyueQQAdapter）。
    public static let luoyueThrottledCode = 110001
    /// 酷狗 hash 的定长（32 位十六进制），用于入口校验。
    public static let kugouHashLength = 32

    // MARK: - 质量档 → 各接口参数值（这些是接口参数值，不是阈值）

    public static func luoyueQuality(_ quality: QualityTier) -> Int {
        switch quality {
        case .standard: return 6
        case .high: return 8
        case .lossless: return 10
        }
    }

    public static func gdstudioBitrate(_ quality: QualityTier) -> String {
        switch quality {
        case .standard: return "128"
        case .high: return "320"
        case .lossless: return "740"
        }
    }

    public static func neteaseBitrate(_ quality: QualityTier) -> Int {
        switch quality {
        case .standard: return 128_000
        case .high: return 320_000
        case .lossless: return 999_000
        }
    }

    public static func oiapiLevel(_ quality: QualityTier) -> String {
        switch quality {
        case .standard: return "standard"
        case .high: return "exhigh"
        case .lossless: return "lossless"
        }
    }

    public static func ikunQuality(_ quality: QualityTier) -> String {
        switch quality {
        case .lossless: return "flac"
        case .standard, .high: return "320k"
        }
    }

    public static func xinghaiKuwoQuality(_ quality: QualityTier) -> String {
        switch quality {
        case .lossless: return "flac"
        case .standard, .high: return "320kmp3"
        }
    }

    public static func xinghaiKugouQuality(_ quality: QualityTier) -> String {
        switch quality {
        case .standard: return "128k"
        case .high: return "320k"
        case .lossless: return "flac"
        }
    }

    // MARK: - 平台 id 规整（入口校验，非法 id 直接判"本腿无候选"）

    /// 网易 id：旧版取 platformID 里的数字段。
    public static func neteaseDigits(from platformID: String) -> String? {
        let digits = platformID.filter { $0.isNumber }
        return digits.isEmpty ? nil : digits
    }

    /// 酷我 rid：去掉旧前缀 `MUSIC_`，只接受纯数字。
    public static func kuwoRID(from platformID: String) -> String? {
        let trimmed = platformID.trimmingCharacters(in: .whitespacesAndNewlines)
        let rid = trimmed.hasPrefix("MUSIC_") ? String(trimmed.dropFirst("MUSIC_".count)) : trimmed
        guard !rid.isEmpty, rid.allSatisfy({ $0.isNumber }) else { return nil }
        return rid
    }

    /// 酷狗 hash：去空白、大写，必须是 32 位十六进制。
    public static func kugouHash(from platformID: String) -> String? {
        let hash = platformID.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard hash.count == kugouHashLength, hash.allSatisfy({ $0.isHexDigit }) else { return nil }
        return hash
    }

    /// 按歌名搜索的接口（妖狐 / 星海酷我）共用的关键词：歌名 + 歌手。
    public static func searchKeyword(title: String, artists: [String]) -> String {
        [title, artists.joined(separator: " ")]
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - 请求头

    /// 通用 JSON 请求头；`referer` 传平台主页。
    public static func jsonHeaders(referer: String? = nil) -> [String: String] {
        var headers = ["User-Agent": mobileUserAgent, "Accept": jsonAccept]
        if let referer { headers["Referer"] = referer }
        return headers
    }

    /// 媒体验真请求头（引擎 sniff 时叠加 Range / Referer）。
    public static func mediaHeaders() -> [String: String] {
        ["User-Agent": mobileUserAgent]
    }

    // MARK: - 后端接口（QQ）

    /// cyapi.top 聚合：按 QQ mid 直取。
    public static func cyapiQQ(mid: String) -> URL? {
        make("https://cyapi.top/API/qq_music.php", [
            "apikey": cyapiKey, "type": "json", "mid": mid,
        ])
    }

    /// 落月 v3（vkeys）：按 mid + 质量档直取。
    public static func luoyueQQ(mid: String, quality: QualityTier) -> URL? {
        make("https://api.vkeys.cn/music/tencent/song/link", [
            "mid": mid, "quality": String(luoyueQuality(quality)),
        ])
    }

    // MARK: - 后端接口（网易）

    /// gdstudio 网易：按 id + 码率档直取。
    public static func gdstudioNetease(id: String, quality: QualityTier) -> URL? {
        make("https://music-api.gdstudio.xyz/api.php", [
            "use_xbridge3": "true", "loader_name": "forest", "need_sec_link": "1",
            "sec_link_scene": "im", "theme": "light", "types": "url",
            "source": "netease", "id": id, "br": gdstudioBitrate(quality),
        ])
    }

    /// 网易官方 player 接口：ids=[id] + br（旧版参数编码口径 %5B…%5D）。
    public static func neteasePlayer(id: String, quality: QualityTier) -> URL? {
        make("https://music.163.com/api/song/enhance/player/url", [
            "ids": "[\(id)]", "br": String(neteaseBitrate(quality)),
        ])
    }

    /// oiapi 网易：按 id + level 直取。
    public static func oiapiNetease(id: String, quality: QualityTier) -> URL? {
        make("https://oiapi.net/api/Music_163", [
            "key": oiapiKey, "type": "json", "level": oiapiLevel(quality),
            "n": "1", "id": id,
        ])
    }

    /// meting 网易：接口本身 302 到音频字节，候选就是这条 URL。
    public static func metingNetease(id: String) -> URL? {
        make("https://api.qijieya.cn/meting/", [
            "server": "netease", "type": "url", "id": id,
        ])
    }

    // MARK: - 后端接口（酷我）

    /// 妖狐酷我：按歌名搜索。
    public static func yaohuKuwo(keyword: String) -> URL? {
        make("https://api.yaohud.cn/api/music/kuwo", [
            "key": yaohuKey, "action": "search", "msg": keyword, "n": "1",
        ])
    }

    /// 酷我官方 antiserver：按 rid 转直链（响应体是纯文本 URL）。
    public static func kuwoOfficial(rid: String) -> URL? {
        make("https://antiserver.kuwo.cn/anti.s", [
            "type": "convert_url", "format": "mp3", "response": "url", "rid": "MUSIC_\(rid)",
        ])
    }

    /// ikun 酷我：POST JSON。
    public static func ikunKuwoURL() -> URL? {
        URL(string: "https://c.wwwweb.top/music/url")
    }

    /// ikun 酷我请求体（旧版字段名与取值照搬）。
    public static func ikunKuwoBody(rid: String, quality: QualityTier) -> Data {
        let level = ikunQuality(quality)
        let json = "{\"source\":\"kw\",\"musicId\":\"\(rid)\",\"quality\":\"\(level)\"}"
        return Data(json.utf8)
    }

    public static func ikunHeaders() -> [String: String] {
        ["User-Agent": mobileUserAgent, "Content-Type": "application/json",
         "Accept": jsonAccept]
    }

    /// 星海酷我：按歌名 + rid + 质量档取。
    public static func xinghaiKuwo(name: String, rid: String, quality: QualityTier) -> URL? {
        make("https://yy.zddyr.top/lx/api/", [
            "source": "kw", "name": name, "id": rid,
            "quality": xinghaiKuwoQuality(quality),
        ])
    }

    // MARK: - 后端接口（酷狗）

    /// 酷狗官方 playInfo：按 hash 直取。
    public static func kugouPlayInfo(hash: String) -> URL? {
        make("https://m.kugou.com/app/i/getSongInfo.php", [
            "cmd": "playInfo", "hash": hash,
        ])
    }

    /// 星海酷狗：按 hash + 质量档取。
    public static func xinghaiKugou(hash: String, quality: QualityTier) -> URL? {
        make("https://yy.zddyr.top/lx/api/", [
            "source": "kg", "quality": xinghaiKugouQuality(quality), "mainHash": hash,
        ])
    }

    /// 妖狐酷我请求头（旧版只带 X-Client-Software）。
    public static func yaohuHeaders() -> [String: String] {
        ["User-Agent": mobileUserAgent, "X-Client-Software": "lx"]
    }

    /// gdstudio 请求头（旧版只带它自己的 UA）。
    public static func gdstudioHeaders() -> [String: String] {
        ["User-Agent": lxMusicUserAgent, "Accept": jsonAccept]
    }

    // MARK: - 拼装

    private static func make(_ base: String, _ query: [String: String]) -> URL? {
        var components = URLComponents(string: base)
        components?.queryItems = query
            .sorted { $0.key < $1.key }
            .map { URLQueryItem(name: $0.key, value: $0.value) }
        return components?.url
    }
}
