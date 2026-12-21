import Foundation
import JZCore

/// 歌单导入端点（纯 URL 构造；四家匿名 GET；不签名、不带 Cookie）。
///
/// 酷我复用发现页端点 `DiscoverEndpoints.kuwoPlaylist`（`wapi.kuwo.cn/api/www/playlist/playListInfo`），
/// 不在这里复制一份；QQ/网易/酷狗导入端点只在这里出现一次。
public enum PlaylistImportEndpoints {
    /// QQ 歌单详情（旧版匿名接口；必须 `Referer: https://y.qq.com/`）。
    public static func qq(disstid: String) -> URL? {
        make("https://c.y.qq.com/qzone/fcg-bin/fcg_ucc_getcdinfo_byids_cp.fcg", [
            ("type", "1"), ("json", "1"), ("utf8", "1"), ("onlysong", "0"),
            ("new_format", "1"), ("format", "json"), ("disstid", disstid),
        ])
    }

    /// 网易歌单详情（旧版导入主腿：`api/v6/playlist/detail`，`n=1000`）。
    public static func neteaseDetailV6(id: String) -> URL? {
        make("https://music.163.com/api/v6/playlist/detail", [
            ("id", id), ("n", String(ImportPolicies.maxSongs)), ("s", "8"),
        ])
    }

    /// 网易歌单详情（发现页 v3 主腿；导入仅作 v6 失败后的回退，`n=1000`，真机未验）。
    public static func neteaseDetailV3(id: String) -> URL? {
        make("https://music.163.com/api/v3/playlist/detail", [
            ("id", id), ("n", String(ImportPolicies.maxSongs)),
        ])
    }

    /// 网易批量单曲详情（`ids=[...]` 需百分号编码方括号/逗号；每批由适配器按 200 切）。
    public static func neteaseSongDetail(ids: [String]) -> URL? {
        guard !ids.isEmpty else { return nil }
        let raw = "[" + ids.joined(separator: ",") + "]"
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        guard let encoded = raw.addingPercentEncoding(withAllowedCharacters: allowed),
              let url = URL(string: "https://music.163.com/api/song/detail?ids=" + encoded) else {
            return nil
        }
        return url
    }

    /// 酷狗歌单元信息（可选；失败不致命）。
    public static func kugouInfo(specialID: String) -> URL? {
        make("https://mobiles.kugou.com/api/v3/special/info", [
            ("specialid", specialID), ("version", "8000"), ("plat", "0"),
        ])
    }

    /// 酷狗歌单曲目（`page` 1-based；`pagesize=100`）。
    public static func kugouSongs(specialID: String, page: Int) -> URL? {
        make("https://mobiles.kugou.com/api/v3/special/song", [
            ("specialid", specialID), ("page", String(max(page, 1))),
            ("pagesize", String(ImportPolicies.pageSize)),
            ("version", "8000"), ("plat", "0"),
        ])
    }

    /// 酷狗 gcid 分享页（从内联 state 抠数字 `specialid`；只此一处读 HTML）。
    public static func kugouGcidPage(sourceID: String) -> URL? {
        let trimmed = sourceID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return URL(string: "https://m.kugou.com/songlist/\(trimmed)/")
    }

    private static func make(_ base: String, _ query: [(String, String)]) -> URL? {
        var components = URLComponents(string: base)
        components?.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) }
        return components?.url
    }
}
