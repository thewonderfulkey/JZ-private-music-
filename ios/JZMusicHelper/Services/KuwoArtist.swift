import Foundation

// MARK: - 酷我歌手（发现页「歌手大全」的数据源）
//
// 端点（2026-11-18 实测：匿名、https、无签名、无 cookie）：
//   · 歌手列表  GET https://wapi.kuwo.cn/api/www/artist/artistInfo?pn=1&rn=30&category=<id>&prefix=<A-Z>
//                total 8849（全部）；分类 id 见 `categories`；prefix 可与 category 叠加
//                （prefix=A → 446 位；prefix=Z&category=11 → 336 位华语 Z 开头）
//   · 歌手歌曲  GET https://wapi.kuwo.cn/api/www/artist/artistMusic?artistid=<id>&pn=1&rn=50
//                周杰伦 total 1707；字段 rid / name / artist / album / duration / releasedate / pic
//
// 两条接口都**没有** `pub` 之类的服务端刷新日期（只有热榜 `ksong.s` 有），所以"当天只拉一次"的
// 锚点用本地日，并跟热门那一趟一起刷新（见 `docs/ios/IOS-SQUARE-ARTIST-PLAN.md` §5.1）。
//
// 排序：不传 prefix 时接口按粉丝数倒序（周杰伦 166.4 万第一）；传 prefix 时是该字母下的粉丝序。
// 所以界面上的 meta 写"按粉丝排序"，不冒充字母序全表。
enum KuwoArtist {

    /// 一位歌手。字段是接口原样（`artistFans` 等）折算过来的。
    struct Artist: Identifiable, Codable, Hashable {
        let id: String
        let name: String
        /// 外文名 / 拼音（接口 `aartist`），没有就是空串
        let alias: String
        let picURL: String
        let fans: Int
        let songCount: Int
        let albumCount: Int

        /// 缺图时的圆形占位字：取名字首字（"周杰伦"→"周"，"G.E.M."→"G"）
        var initial: String {
            let first = name.trimmingCharacters(in: .whitespaces).prefix(1)
            return String(first).uppercased()
        }
    }

    struct Page: Codable, Hashable {
        let total: Int
        let items: [Artist]
    }

    /// 分类。id 是酷我自己的分类号（实测 total 见注释），不是我们编的。
    struct Category: Identifiable, Hashable {
        let id: Int
        let title: String
    }

    static let categories: [Category] = [
        Category(id: 0, title: "全部"),       // 8849
        Category(id: 11, title: "华语"),      // 3603
        Category(id: 13, title: "欧美"),      // 3614
        Category(id: 12, title: "组合"),      // 1632
        Category(id: 4, title: "日韩男"),     // 591
        Category(id: 5, title: "日韩女"),     // 517
        Category(id: 6, title: "日韩组合"),   // 524
    ]

    /// 一页 30 位（三列 × 10 行）
    static let pageSize = 30

    static let headers = ["Referer": "https://www.kuwo.cn/"]

    static var today: Int { DiscoverRules.today }

    /// A–Z 字母条：`nil` = 热门（不按字母）
    static let letters: [String] = ["热门"] + (65...90).map { String(UnicodeScalar($0)!) }

    // MARK: URL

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

    // MARK: 拉取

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
        // 只缓存"热门"第一页（每分类一份）；字母页与翻页只在内存
        if page == 1 && prefix.isEmpty {
            save(result, category: category, day: day)
        }
        return result
    }

    /// 歌手的热门歌曲（接口按热度排，不做二次排序）
    static func fetchSongs(artistID: String, page: Int = 1, rn: Int = 50) async throws -> [KuwoPlaylist.Release] {
        let page = try await fetchSongsPage(artistID: artistID, page: page, rn: rn)
        return page.items
    }

    /// 一页歌曲 + 这位歌手的**总曲目数**（2026-11-27 老板："周杰伦 1706 首，但只显示几十首"）
    ///
    /// 实测（本机，artistid=336）：`data.total = 1706`，`pn=1` 与 `pn=2` 返回不同的歌，
    /// 说明接口本来就支持翻页——以前只取第一页 50 首，才看起来"只有几十首"。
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

    /// 每页 50 首：接口一次最多给这么多，翻页靠 `page` 递增
    static let songsPerPage = 50

    // MARK: 搜索歌手（2026-12-02，老板：歌手大全 8,766 位却没有搜索）
    //
    // **为什么不调「歌手搜索」接口**：酷我两条都实测判死（2026-12-02，证据在
    // `docs/ios/references/channels-and-evidence.md`）——
    //   · `www.kuwo.cn/api/www/search/searchArtist` 回 `The request is illegal`，
    //     首页只发风控 cookie `Hm_Iuvt_…`、不给 `kw_token`。要绕风控 = 红线，不做；
    //   · `search.kuwo.cn/r.s?ft=artist` 搜「周杰伦」前 30 条全是「周杰伦子(微唱)」
    //     「周杰伦中文网」这类粉丝团/UGC 号，官方歌手本人一条都没进。
    //
    // 能用的腿是**搜歌**（`KuwoSearchAdapter` 已在生产上用的同一个端点）：
    // 每条记录都带 `ARTIST` / `ARTISTID` / `allartistid` / `web_artistpic_short`，
    // 于是"一页搜歌结果"就能还原出"这些人是谁"——点进去复用 `ArtistDetailView`，
    // 拿到的是 `artistMusic` 给的**完整曲库**，不是搜到的那几十首。

    /// 一屏给 24 位（三列 × 8 行），多了也没人往下翻
    static let searchLimit = 24

    /// 搜歌接口一页最多 50 条；越大能覆盖到的歌手越多
    static let searchPageSize = 50

    /// 搜歌端点：与 `KuwoSearchAdapter` **同一条腿、同一套参数**（`vipver` 必须带，
    /// 不带时对歌手查询会回一堆 UGC 翻唱/DJ）
    static func searchURL(keyword: String, page: Int = 1, rn: Int = searchPageSize) -> String {
        "https://search.kuwo.cn/r.s"
            + "?all=\(APIClient.encode(keyword))&ft=music&rn=\(rn)&pn=\(max(1, page))"
            + "&rformat=json&encoding=utf8&vipver=MUSIC_8.7.8.0_WX"
    }

    /// 搜歌手：网络 + 纯解析。**搜不到不是错误**（返回空数组），只有网络失败才 throw。
    static func fetchArtists(keyword: String, limit: Int = searchLimit) async throws -> [Artist] {
        let text = try await APIClient.shared.getString(
            searchURL(keyword: keyword),
            headers: headers,
            timeout: 8
        )
        return parseArtists(searchText: text, keyword: keyword, limit: limit)
    }

    /// 文本 → 歌手列表（纯函数，CI 直接喂酷我原样文本进来）
    static func parseArtists(searchText: String, keyword: String, limit: Int = searchLimit) -> [Artist] {
        ArtistSearchRules.artists(
            records: KuwoParser.extractAbsList(from: searchText),
            keyword: keyword,
            limit: limit
        )
    }

    // MARK: 歌手档案搜索（2026-12-05，播放页点歌手用）
    //
    // `ft=artist` 返回的是**歌手记录**（头像 / 曲目数 / 专辑数），而 `ft=music` 只能"搜歌反推"——
    // 后者没有头像、`musicNum=0`，弹窗里就会出现空头像和"0 首"。
    // 实测（2026-12-05）：`client=kt&ft=artist&rformat=json` 能直接搜到周杰伦（头像 + 1705 首）。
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

    /// 把 `ft=artist` 搜回来的一堆档案排成"最可能是谁"，并砍掉噪声。
    ///
    /// 为什么要排：这个接口像搜索，搜「黄霄云」会回 72 条——官方那位排第一，后面混着翻唱号/
    /// 同名号/粉丝团（它们名字里都带着关键词）。原样铺出去就是一屏"假黄霄云"。
    ///
    /// 口径（全部用 `fold`，繁简视为同一个字）：
    ///   · **只留最好那一档**：有精确同名就只要精确同名；没有才退前缀；再没有才退"包含"。
    ///     （只砍"包含"不够——「黄霄雲翻唱」是**前缀**命中，一样会把翻唱号混进来。）
    ///   · 同一个名字下有多个档案（酷我常见重复条目，例如官方 256643 和一个同名的衍生号）
    ///     → 同名只留**曲目数最多**的那个：名字一样就不该让人挑。
    ///   · **名字/外文名一条都对不上**（拼音、英文名）→ 保留接口原序（它本身就是按相关度给的），
    ///     宁可多给几条，也不能因为"我们不会比拼音"就把人搜丢。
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

    /// 2026-12-05：歌手没有头像时，用他的**第一首歌的专辑封面**当头像（老板的方案）。
    /// 取不到就返回 nil，调用方再退到"当前播放歌曲的封面"。
    static func fetchArtistCoverURL(artistID: String) async -> String? {
        guard let releases = try? await fetchSongs(artistID: artistID, page: 1, rn: 1),
              let song = releases.first?.song else { return nil }
        let pic = song.picURL ?? ""
        return pic.isEmpty ? nil : pic
    }

    /// 2026-12-05（老板）：**酷我没收录**的歌手（例如合唱串里的企划名/作品名），
    /// 头像用"他自己作品那张图"顶上——搜他的名字，从搜歌记录里找他确实挂名的那些，
    /// 优先单人记录（那张就是他本人），其次是他参与的合唱记录。
    /// 一张都找不到就返回 nil，调用方退"当前播放这首歌的封面"，最后退名字首字。
    ///
    /// 为什么不直接用搜到的第一首：那首歌可能根本没挂他的名字（搜的是歌名），
    /// 贴上就是张冠李戴——这跟 12-05 上午刚修的"歌记录头像"是同一个坑。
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

    /// 纯解析：酷我 `abslist` 里的歌手记录。
    /// 注意这个接口返回的是**单引号伪 JSON**（`{'ARTIST':'…'}`），`JSONSerialization` 会失败，
    /// 所以复用 `KuwoParser.extractAbsList`（它已经在处理这种格式）。
    /// 头像给的是相对路径（`240/s4s56/58/xxx.jpg`），要拼 `star/starheads/` 基址。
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

    // MARK: 解析（纯函数，CI 断言直接喂字典进来）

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

    /// 解析一页歌 + 总数。`total` 缺失时退回"本页条数"（页面就不显示总数，只显示已显示多少）
    static func parseSongsPage(_ json: [String: Any]) -> SongsPage? {
        if let code = number(json["code"]), code != 200 { return nil }
        guard let data = json["data"] as? [String: Any] else { return nil }
        let list = data["list"] as? [[String: Any]] ?? []
        // 2026-11-27（老板）：歌手页也不返回上传者的变速/剪辑条目
        let releases = JunkAudioRules.filterReleases(list.compactMap(release(from:)))
        guard !releases.isEmpty else { return nil }
        return SongsPage(total: number(data["total"]) ?? releases.count, items: releases)
    }

    /// 歌手歌曲 → 复用 `KuwoPlaylist.Release`（播放层要的就是 Song）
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
        // 歌手的接口是 `releasedate`（全小写），歌单是 `releaseDate`
        let date = text(item["releasedate"]) ?? text(item["releaseDate"]) ?? ""
        return KuwoPlaylist.Release(song: song, releaseDate: date)
    }

    // MARK: 缓存（只缓存每个分类"热门"的第一页）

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

    // MARK: 字段取值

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

// MARK: - 搜歌结果 → 歌手（2026-12-02）
//
// 搜歌的一页记录里，同一位歌手会出现很多次（周杰伦 30 条），还会出现
// 「周杰伦&Lara梁心颐」这种合唱（`allartistid` = `336&9088`）。这里的活全是不碰网络的判断：
//   · 把一条记录里叠在一起的歌手拆开，按位置配 id；
//   · 还原酷我的多层转义（`周杰伦\\u0026Lara` → `周杰伦&Lara`）；
//   · 只留和关键词有关的，按「完全同名 > 前缀 > 包含 > 只命中外文名」排；
//   · **命中只有 1 首、又不是完全同名的，一律丢掉**——这是压「周杰伦子(微唱)」
//     「周杰伦中文网」这类粉丝团/UGC 号的唯一手段（它们名字里都带着真人的名字，但只挂一首歌）。
enum ArtistSearchRules {

    /// 头像基址：`web_artistpic_short` 给的是 `120/s4s…/xxx.jpg` 这种相对路径，
    /// 与歌手目录接口的 `BASEPICPATH` 同一个
    static let artistPicBase = "https://img1.kuwo.cn/star/starheads/"

    /// 一条搜歌记录里拆出来的一位歌手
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
            // 2026-12-05（老板）：**头像只从"单人记录"里取**。
            // 这个字段是"那首歌的配图"，不是"这位歌手的头像"：合唱记录（黄霄雲&刘端端）给的
            // 往往是主唱/封面的图，套到黄霄雲头上就是一个男歌手——录屏里那个错头像就是这么来的。
            // 宁可留空（界面走名字首字），也不贴错人。
            let pic = names.count == 1 ? rawPic : ""

            for entry in entries(names: names, ids: ids, primaryID: primaryID) {
                guard !entry.id.isEmpty, entry.id != "0" else { continue }
                // 外文名（AARTIST）只属于主歌手，别贴到合唱的另一位身上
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

        // 非完全同名、而且只挂一首歌的 → 噪声（粉丝团 / 上传者 / 名字里蹭关键词的号）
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

    /// 一条记录 → 若干位歌手。名字与 id 数量对得上就按位置配；
    /// 对不上（接口偶尔只给主 id）时，第一位用主 id，其余留空由调用方丢掉。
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

    /// 匹配档位：0 完全同名（含外文名全等）/ 1 前缀 / 2 包含 / 3 只命中外文名；`nil` = 无关
    ///
    /// 2026-12-05（老板）：比较前必须**繁→简**。歌手库里存的是「黄霄雲」，老板敲的是「黄霄云」——
    /// 只做小写/去标点的 `squash` 会判成两个人，于是「歌手大全」一个字都搜不出来（`雲 ≠ 云`）。
    /// 这里统一走 `fold`（繁→简 + 小写 + 去标点），和播放页点歌手那条腿同一个口径。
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

    /// 比较用的归一化：小写 + 只留字母数字（`G.E.M.邓紫棋` → `gem邓紫棋`，空格/标点全去掉）
    static func squash(_ s: String) -> String {
        String(s.lowercased().filter { $0.isLetter || $0.isNumber })
    }

    /// `A&B` / `A／B` → 逐个（合唱用 `&` 连接；全角斜杠也兼容）
    static func splitList(_ s: String) -> [String] {
        s.replacingOccurrences(of: "／", with: "&")
            .components(separatedBy: "&")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    // MARK: 播放页点歌手（2026-12-05）

    /// 繁体 → 简体（ICU 的 `Traditional-Simplified`）。
    /// 用原始 ID 而不是 `StringTransform` 的静态成员：后者在 Linux Swift 上不存在（本机迷你测试也跑）。
    /// 取不到转换时原样返回，不会崩。
    static func simplifiedName(_ s: String) -> String {
        let transform = StringTransform(rawValue: "Traditional-Simplified")
        return s.applyingTransform(transform, reverse: false) ?? s
    }

    /// 比较用的归一化：**繁→简 + 小写 + 只留字母/数字/汉字**（标点、空格全去掉）。
    /// 比 `squash` 多一步简繁转换——这是"库里明明有、只是显示成繁体/外文/译名"的关键。
    /// 注意：搜索页「歌手」档**不走这里**——那一档要求"一个字母不一样都不通过、大小写也判"，
    /// 见 `SearchScopeRules.filter`。
    static func fold(_ s: String) -> String {
        simplifiedName(s).lowercased().filter { $0.isLetter || $0.isNumber }
    }

    /// 播放页显示的歌手串（"周杰伦、袁咏琳" / "A/B" / "A&B"）拆成名字。
    /// `splitList` 只认 `&` 和 `／`（接口口径），这里为用户文本补上 `、` 和半角 `/`。
    static func tapNames(_ raw: String) -> [String] {
        raw.replacingOccurrences(of: "／", with: "/")
            .replacingOccurrences(of: "、", with: "/")
            .components(separatedBy: CharacterSet(charactersIn: "/&"))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// 点歌手用：**歌里有几位就几位**（去重后保持原顺序）。
    ///
    /// 为什么要去重：接口偶尔把同一个人写两遍（「周杰倫/周杰伦」），繁简折完是同一个。
    /// 为什么要有上限：串太长基本是脏数据，逐个去查档案会白等十几秒；12 位已经够任何合唱。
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

    /// 同一位歌手只留第一次出现：返回应该丢掉的下标。
    ///
    /// 场景（2026-12-05 老板截屏）：`R!N/Gemie` 是**双人组合的名字**（名字里天然带 `/`），
    /// 播放页按 `/` 拆成 `R!N`、`Gemie` 两段，两段各自都解析到同一位歌手 →
    /// 卡片里出两行同名同头像。名字段数 ≠ 人数，所以按**解析出来的歌手 id** 去重。
    /// id 为空的是"未收录"行，彼此不是同一个人，各自保留。
    static func duplicateArtistIndices(_ ids: [String]) -> Set<Int> {
        var seen: Set<String> = []
        var duplicates: Set<Int> = []
        for (index, id) in ids.enumerated() where !id.isEmpty {
            if !seen.insert(id).inserted { duplicates.insert(index) }
        }
        return duplicates
    }

    /// 从搜歌记录里挑"这位歌手的一张图"（`web_artistpic_short`，相对路径）。
    ///
    /// 只认**确实挂了他名字**的记录：
    ///   · 单人记录优先——那张通常是歌手本人；
    ///   · 其次是他参与的合唱记录（可能是主唱/封面图，所以只当兜底）；
    ///   · 一条都没挂他 → nil（调用方退"当前播放这首歌的封面"）。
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

    /// 从搜索回来的歌手里挑最像的一位；**没把握就返回 nil**（调用方退回"用名字去搜索"）。
    /// 顺序：整串精确 → 合唱里其他名字精确 → 互相包含（至少 2 个字）。
    ///
    /// 比较用 `fold`：**繁→简 + 去标点 + 小写**。所以
    /// 「周杰倫」能对上「周杰伦」，「Jay Chou」能对上别名，「泰勒·斯威夫特」能对上译名——
    /// 不会因为播放页显示的是繁体/外文/译名，就误判成"库里没有"而跑去搜索。
    static func bestMatch(_ artists: [KuwoArtist.Artist], for raw: String) -> KuwoArtist.Artist? {
        let names = tapNames(raw)
        guard let primary = names.first else { return nil }
        let p = fold(primary)
        guard !p.isEmpty else { return nil }

        // 每位歌手有 name + alias（外文名 / 译名 / 拼音），两边都折一遍再比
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

    /// 还原酷我的多层反斜杠转义：`\\u0026` / `\u0026` 都还原成 `&`（合唱分隔符）
    ///
    /// 为什么不能只按 `&nbsp;` 处理：接口给的是 Python 风格文本，合唱的 `&` 被转义了
    /// **两层**（`周杰伦\\\\u0026Lara`），不还原的话歌手名会带着一串反斜杠。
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
            // 其他转义：保留一个反斜杠，按原样继续
            out.append("\\")
            i += 1
        }
        return out
    }

    /// 相对路径 → 完整头像 URL；已经是 http(s) 的直接用
    static func picURL(_ path: String) -> String {
        let p = path.trimmingCharacters(in: .whitespaces)
        guard !p.isEmpty else { return "" }
        if p.lowercased().hasPrefix("http") { return KuwoPlaylist.https(p) }
        return artistPicBase + p
    }
}

// MARK: - 数字缩写（播放量 / 粉丝数）
//
// 912116 → "91.2万"；106793500 → "1.1亿"；8849 → "8849"。
// 抽成纯函数是为了 CI 能钉住"别把 1.06 亿写成 10679 万"这类手滑。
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

    /// "91.0万" → "91万"（整数倍时不带 .0）
    private static func trim(_ text: String) -> String {
        text.hasSuffix(".0") ? String(text.dropLast(2)) : text
    }
}
