import Foundation
import JZCore

/// 发现页酷我端点（纯 URL 构造，不发请求；URL/参数只在这里出现一次）。
///
/// 口径（旧版实测，见 `work/m6-legacy-research.md` §3）：
/// - 热歌榜 `ksong.s` 必须用手机榜 id `16`（web id `489927` 会回 `{}`），`pn` 从 0；
/// - `playListInfo`（最新单曲/歌单详情）`pn` 从 0，`rn` 上限 100；
/// - `getRcmPlayList`（歌单广场）、`artistInfo`（歌手目录）、`artistMusic`（歌手歌曲）`pn` 从 1；
/// - 全部匿名 https GET，`Referer: https://www.kuwo.cn/`（headers 在 JZNetwork 适配器）。
public enum DiscoverEndpoints {
    /// 酷我热歌榜（`ksong.s`，手机榜 id `16`，`pn` 0-based）。
    public static func kuwoHot(pn: Int = 0,
                               rn: Int = DiscoverLimits.kuwoHotPage) -> URL? {
        make("https://kbangserver.kuwo.cn/ksong.s", [
            ("from", "pc"),
            ("type", "bang"),
            ("id", DiscoverSourceIDs.kuwoHotMobileID),
            ("pn", String(max(pn, 0))),
            ("rn", String(clamp(rn, upper: DiscoverLimits.kuwoHotPage))),
        ])
    }

    /// 酷我「每日最新单曲推荐」（官方歌单 `1082685104`，`pn` 0-based）。
    public static func kuwoLatest(rn: Int = DiscoverLimits.latestPage) -> URL? {
        kuwoPlaylist(pid: DiscoverSourceIDs.kuwoLatestPlaylistID, pn: 0, rn: rn)
    }

    /// 酷我歌单详情 / 最新单曲曲目（`playListInfo`，`pn` 0-based，`rn` 上限 100）。
    public static func kuwoPlaylist(pid: String, pn: Int = 0,
                                    rn: Int = DiscoverLimits.playlistDetailPage) -> URL? {
        make("https://wapi.kuwo.cn/api/www/playlist/playListInfo", [
            ("pid", pid),
            ("pn", String(max(pn, 0))),
            ("rn", String(clamp(rn, upper: DiscoverLimits.playlistDetailPage))),
            ("httpsStatus", "1"),
        ])
    }

    /// 酷我歌单广场（`getRcmPlayList`，`pn` 1-based，`order=hot|new`，每页 30）。
    public static func kuwoSquare(sort: PlaylistSquareSort, pn: Int = 1,
                                  rn: Int = DiscoverLimits.squarePageSize) -> URL? {
        make("https://wapi.kuwo.cn/api/pc/classify/playlist/getRcmPlayList", [
            ("pn", String(max(pn, 1))),
            ("rn", String(clamp(rn, upper: DiscoverLimits.squarePageSize))),
            ("order", sort.rawValue),
            ("pay", "0"),
            ("pow", "0"),
            ("kbps", "0"),
        ])
    }

    /// 酷我歌手目录（`artistInfo`，`pn` 1-based，`rn=30`；`prefix` 为空表示热门、不带该参数）。
    public static func kuwoArtistDirectory(category: Int, prefix: String, pn: Int = 1,
                                           rn: Int = DiscoverLimits.artistPageSize) -> URL? {
        var query: [(String, String)] = [
            ("pn", String(max(pn, 1))),
            ("rn", String(clamp(rn, upper: DiscoverLimits.artistPageSize))),
            ("category", String(category)),
        ]
        let letter = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        if !letter.isEmpty {
            query.append(("prefix", letter))
        }
        return make("https://wapi.kuwo.cn/api/www/artist/artistInfo", query)
    }

    /// 酷我歌手歌曲（`artistMusic`，`pn` 1-based，`rn=50`）。
    public static func kuwoArtistSongs(artistID: String, pn: Int = 1,
                                       rn: Int = DiscoverLimits.artistSongsPageSize) -> URL? {
        make("https://wapi.kuwo.cn/api/www/artist/artistMusic", [
            ("artistid", artistID),
            ("pn", String(max(pn, 1))),
            ("rn", String(clamp(rn, upper: DiscoverLimits.artistSongsPageSize))),
        ])
    }

    // MARK: - 网易（S2）

    /// 网易歌单/榜单详情（v3：`/api/v3/playlist/detail?id=&n=`，`n` 上限 100）。
    /// 网易热歌榜（`3778678`）与网易歌单详情共用。
    public static func neteasePlaylistDetail(id: String, limit: Int = DiscoverLimits.neteaseHotPage) -> URL? {
        make("https://music.163.com/api/v3/playlist/detail", [
            ("id", id),
            ("n", String(clamp(limit, upper: DiscoverLimits.neteaseHotPage))),
        ])
    }

    /// 酷我歌手搜索（老歌手档案接口；`ft=artist`，返回 ABS 列表，含 ARTISTID/ARTIST/AARTIST/PICPATH）。
    /// 歌手大全模糊搜索与播放页歌手查找共用；`limit` 上限 `DiscoverLimits.artistSearchLimit`。
    public static func kuwoArtistSearch(keyword: String, limit: Int = DiscoverLimits.artistSearchLimit) -> URL? {
        make("https://search.kuwo.cn/r.s", [
            ("client", "kt"),
            ("all", keyword),
            ("pn", "0"),
            ("rn", String(clamp(limit, upper: DiscoverLimits.artistSearchLimit))),
            ("uid", "0"),
            ("ver", "kwplayer_ar_9.2.2.1"),
            ("vipver", "1"),
            ("ft", "artist"),
            ("newver", "1"),
            ("encoding", "utf8"),
            ("rformat", "json"),
        ])
    }

    /// 网易歌单/榜单详情旧接口回退（v1：`/api/playlist/detail?id=`；v3 失败/空时才用）。
    public static func neteasePlaylistDetailLegacy(id: String) -> URL? {
        make("https://music.163.com/api/playlist/detail", [("id", id)])
    }

    /// 网易歌单列表（`/api/playlist/list?cat=全部&limit=100&offset=0`；广场网易来源与首页子行共用）。
    public static func neteasePlaylistList(limit: Int = DiscoverLimits.neteasePlaylistLimit,
                                           offset: Int = 0) -> URL? {
        make("https://music.163.com/api/playlist/list", [
            ("cat", "全部"),
            ("limit", String(clamp(limit, upper: DiscoverLimits.neteasePlaylistLimit))),
            ("offset", String(max(offset, 0))),
        ])
    }

    /// 网易首页块（Banner 来源：只取 `HOMEPAGE_BANNER`）。
    public static func neteaseHomepage() -> URL? {
        make("https://music.163.com/api/homepage/block/page", [
            ("refresh", "false"),
            ("cursor", ""),
            ("pageType", "0"),
        ])
    }

    // MARK: - B 站（S2）

    /// B 站期数索引（`all_period?list_type=1|3&web_location=333.934`；返回按年份 key 分组）。
    public static func biliPeriods(kind: BiliChartKind) -> URL? {
        make("https://api.bilibili.com/x/copyright-music-publicity/toplist/all_period", [
            ("list_type", String(kind.rawValue)),
            ("web_location", DiscoverSourceIDs.bilibiliWebLocation),
        ])
    }

    /// B 站某一期榜单行（`music_list?list_id=<期指针>&web_location=333.934`）。
    public static func biliChart(listID: Int) -> URL? {
        make("https://api.bilibili.com/x/copyright-music-publicity/toplist/music_list", [
            ("list_id", String(listID)),
            ("web_location", DiscoverSourceIDs.bilibiliWebLocation),
        ])
    }

    private static func clamp(_ rn: Int, upper: Int) -> Int {
        min(max(rn, 1), upper)
    }

    private static func make(_ base: String, _ query: [(String, String)]) -> URL? {
        var components = URLComponents(string: base)
        components?.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) }
        return components?.url
    }
}
