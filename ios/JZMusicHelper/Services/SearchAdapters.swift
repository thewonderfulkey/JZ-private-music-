import Foundation

// MARK: - 搜索适配器协议
protocol SearchAdapter: Sendable {
    var platform: MusicPlatform { get }
    /// `page` 从 1 开始（r65 老板反馈 ⑦：「查看更多结果」按页往下翻）
    func search(keyword: String, limit: Int, page: Int) async throws -> [Song]
    /// 下载专用：默认与普通搜索相同；QQ 覆盖成 `shc + c.y` 两条腿合并。
    /// 搜索页仍然只走 `search` 的快腿，下载页才跑全源。
    func searchForDownload(keyword: String, limit: Int, page: Int) async throws -> [Song]
}

extension SearchAdapter {
    /// 只取第一页（封面兜底这类"够用就行"的调用方走这个）
    func search(keyword: String, limit: Int) async throws -> [Song] {
        try await search(keyword: keyword, limit: limit, page: 1)
    }

    /// 默认：下载搜索与普通搜索同一条腿；只有 QQ 需要合并两条腿。
    func searchForDownload(keyword: String, limit: Int, page: Int) async throws -> [Song] {
        try await search(keyword: keyword, limit: limit, page: page)
    }
}

// MARK: - QQ 音乐
// https://c.y.qq.com/soso/fcgi-bin/client_search_cp?p=1&n=20&w=关键词&format=json
struct QQSearchAdapter: SearchAdapter {
    let platform: MusicPlatform = .qq

    /// 2026-12-06（A 方案）：QQ 搜索改成三段，总预算 7s（外层 SearchService 8s）：
    ///   ① shc 移动搜索 2s（实测 369ms / 499ms，20 条/页，结构同 c.y）
    ///   ② c.y 网页搜索 3s（本机 1.5–2.0s；原先是 7s，作为第二腿不再独自扛满预算）
    ///   ③ meting 2s（最后兜底）
    ///
    /// 历史：2026-11-21 把 c.y 从 4s 提到 7s（4s 在蜂窝网误报超时），但 7s 会把 meting 饿死
    /// （外层 8s，第一条一卡第二条只剩 1s）。这次不是"再降 c.y 的超时"，而是把实测更快的
    /// 官方移动入口放第一腿；desktop 端 2026-11 就换过 `search_for_qq_cp`，iOS 一直没搬。
    static let mobileTimeout: TimeInterval = 2
    static let webTimeout: TimeInterval = NetTimeouts.search

    func search(keyword: String, limit: Int, page: Int = 1) async throws -> [Song] {
        // 第 1 页走 shc；翻页（page>1）直接走 c.y——shc 的分页没单独验证过，
        // 不能用"它可能忽略 p、又回第 1 页"的结果冒充第 2 页。
        if Self.usesMobileFirst(page: page),
           let songs = await Self.mobileSearch(keyword: keyword, limit: limit, page: page) {
            return songs
        }
        if let songs = await Self.webSearch(keyword: keyword, limit: limit, page: page) {
            return songs
        }
        // 最后兜底：meting 的 tencent 搜索（2026-11-21 实测 200 / 1.2–2.0s，
        // `url` 里带的就是**真 songmid**）。注意：gdstudio 的 `source=tencent`
        // 实测 **400 / 503**——它只支持 netease，别再写回去。
        let fallback = await Self.metingTencentSearch(keyword: keyword, limit: limit)
        if !fallback.isEmpty { return fallback }
        throw APIError.timeout
    }

    /// 只有第 1 页用 shc；翻页留给已验证的 c.y。
    static func usesMobileFirst(page: Int) -> Bool { page <= 1 }

    /// 下载专用：`shc` 快腿 + `c.y` 补腿，按 `songmid` 去重后一起交给身份闸。
    ///
    /// 为什么不能复用 `search`：`search` 是"第一条腿有货就 return"（搜索页要快），
    /// 但下载要的是"所有源都问一遍"。`shc` 返回 `004PgwF51nV0bL`（公开详情 404）时，
    /// `c.y` 里的有效版本（例如 `0015PIgd3dVsjL`）根本没机会进候选池，于是只剩 320k。
    /// 这条腿只在下载路径调用，搜索页延迟不受影响。
    func searchForDownload(keyword: String, limit: Int, page: Int) async throws -> [Song] {
        async let mobile = Self.mobileSearch(keyword: keyword, limit: limit, page: page)
        async let web = Self.webSearch(keyword: keyword, limit: limit, page: page)
        let (m, w) = await (mobile, web)
        let merged = Self.mergeByMid((m ?? []) + (w ?? []), limit: limit)
        if !merged.isEmpty { return merged }
        return await Self.metingTencentSearch(keyword: keyword, limit: limit)
    }

    /// 两条腿按 `songmid` 去重，保留先出现的（`shc` 在前，快腿结果优先）。
    /// 纯函数，CI 可断言；`songmid` 是 QQ 的唯一身份，不能按歌名去重。
    static func mergeByMid(_ songs: [Song], limit: Int) -> [Song] {
        var seen = Set<String>()
        var out: [Song] = []
        for s in songs where seen.insert(s.platformID).inserted {
            out.append(s)
            if out.count >= max(1, limit) { break }
        }
        return out
    }

    /// 第一腿：QQ 官方移动搜索。参数用 2026-12-06 实测通过的最小集合。
    static func mobileURL(keyword: String, limit: Int, page: Int) -> String {
        let n = min(max(1, limit), 50)
        return "https://shc.y.qq.com/soso/fcgi-bin/search_for_qq_cp"
            + "?p=\(max(1, page))&n=\(n)&w=\(APIClient.encode(keyword))&format=json&from=android"
    }

    /// 第二腿：c.y 网页搜索（保留 2026-11-21 的可用链路，作为 shc 失败时的备源）。
    static func webURL(keyword: String, limit: Int, page: Int) -> String {
        return "https://c.y.qq.com/soso/fcgi-bin/client_search_cp"
            + "?p=\(max(1, page))&n=\(limit)&w=\(APIClient.encode(keyword))&format=json"
    }

    /// 两条腿的响应结构一致：`code == 0` 且 `data.song.list` 非空才算成功。
    /// 空结果返回 nil，让下一腿接手——不要用"200 但 0 条"当成功。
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

    /// meting（qijieya）的 tencent 搜索 → Song；id 从 `url=…?server=tencent&type=url&id=<songmid>` 里取
    static func metingTencentSearch(keyword: String, limit: Int) async -> [Song] {
        let url = "https://api.qijieya.cn/meting/?server=tencent&type=search&id="
            + APIClient.encode(keyword)
        // 第三腿只有 2s：总预算 2+3+2=7s，给 SearchService 的 8s 外层留 1s。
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

    /// 从 meting 的 url 里取 QQ songmid（只认 `server=tencent`；纯函数，CI 可断言）
    ///
    /// songmid 是 14 位字母数字（如 `0039MnYb0qxYhV`），不能像网易 id 那样只取数字。
    static func tencentMid(fromMetingURL url: String) -> String? {
        guard url.contains("server=tencent"), let range = url.range(of: "id=") else { return nil }
        let tail = url[range.upperBound...]
        let mid = tail.prefix { $0.isLetter || $0.isNumber }
        guard mid.count >= 10 else { return nil }
        return String(mid)
    }

    /// QQ 官方搜索结果 → Song（纯函数，CI 可断言）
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

// MARK: - 网易云音乐
// 2026-10-31 实测：老接口 /api/search/get/web 已被风控（code=405），改用 /api/search/get
// 2026-11-16 复测：/api/search/get 正常返回 20 条
//
// r123（《연애의 조건》iOS 下载不到无损的真凶）：官方 `/api/search/get` 在**真机上**会对
// iOS 这侧（UA + TLS 指纹）回"200 但 0 条"或直接 405，于是跨源搜索里**网易候选一个都没有**——
// 弹层诊断能对上：6 条候选全是 QQ/酷狗，失败原因里根本没有"网易"。
// 现在补一条兜底：官方搜不到时改用 gdstudio 的 `types=search&source=netease`
// （和取流同一个域名，官方被风控时它通常还通），映射成同样的 Song。
struct NeteaseSearchAdapter: SearchAdapter {
    let platform: MusicPlatform = .netease

    func search(keyword: String, limit: Int, page: Int = 1) async throws -> [Song] {
        // 网易用 offset 分页：第 n 页 = 跳过 (n-1)*limit 条
        let offset = max(0, page - 1) * limit
        let url = "https://music.163.com/api/search/get"
            + "?s=\(APIClient.encode(keyword))&type=1&offset=\(offset)&limit=\(limit)"
        // 真机上官方接口可能是"卡住不回"而不是快速报错：给它 4s，把剩下的预算留给 gdstudio 兜底
        // （整个平台在 searchAll 里只有 8s，官方一卡就把兜底也一起饿死了——r123 的真凶之一）
        if let json = try? await APIClient.shared.getJSON(
            url, headers: ["Referer": "https://music.163.com/"], timeout: 4),
           (json["code"] as? Int) == 200,
           let list = json.nested(["result", "songs"]) as? [[String: Any]] {
            let songs = Self.songs(fromOfficial: list)
            if !songs.isEmpty {
                return await Self.fillCovers(songs)
            }
        }
        // 官方没给结果（被风控 / 空结果）→ gdstudio 搜索兜底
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

    /// gdstudio 搜索 → Song 列表（纯函数，CI 断言可直接喂字典）
    ///
    /// gdstudio 不返回时长（选曲侧只用于"找 id"），`duration` 记 0：
    /// `sameSong` 的时长闸门会跳过，`DownloadResolver` 也会退回档位桶比较。
    /// 取流那一侧用接口自报的 `br`/`size` 兜底定档，所以时长缺不影响"是不是无损"。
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

    /// Meting 搜索（第三个源，纯 HTTPS、无签名）：返回项里没有 id，只有
    /// `url = https://api.qijieya.cn/meting/?server=netease&type=url&id=27867073`，
    /// 所以 id 得从 url 的 query 里取（`neteaseId(fromMetingURL:)` 是纯函数，可断言）。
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

    /// 从 meting 的 url 里取网易 id（只认 netease server 的 url）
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
    /// gdstudio 搜索（官方 /api/search/get 被风控时的兜底）
    static func gdstudioSearch(keyword: String, limit: Int, page: Int = 1) async -> [Song] {
        await gdstudioSearch(keyword: keyword, source: "netease", platform: .netease,
                             limit: limit, page: page)
    }

    /// 2026-11-21：**QQ 也要有兜底**。
    ///
    /// 老板 22:52 的截图直接给了证据：搜索页写着 `QQ ⚠️超时 · 网易 10 · 酷我 20 · 酷狗 20`。
    /// 网易早就因为 r123 吃过这个亏（4s 上限 + gdstudio 兜底），QQ 一直是默认 15s 且无兜底——
    /// 一超时，跨平台补位里就一条 QQ 候选都没有，"QQ 兜底"整条失效。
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

    /// v2.1.94：/api/search/get 只回 picId 不回 picUrl，用 /api/song/detail 批量补（20 首一次）
    ///
    /// 2026-12-01：同一次响应里还有**原唱身份**——`originCoverType`（1 原唱 / 2 翻唱）
    /// 和 `originSongSimpleData`（翻唱时给出原唱的歌名/歌手/songId）。这条请求本来就在打，
    /// 以前只取了 `album.picUrl`，把原唱证据整段丢掉了（老板《谁》事故的经济学根源）。
    /// 现在一次请求顺带把封面和原唱一起补齐，**零新增网络**。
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

    /// 网易 `song/detail` 的单条字典 → 原唱身份（纯函数，CI 断言可直接喂字典）
    ///
    /// 认得的字段（2026-12-01 实测，老接口 `/api/song/detail` 也带这两个键）：
    ///   · `originCoverType`：1 原唱 / 2 翻唱 / 0 未知
    ///   · `originSongSimpleData`：{ songId, name, artists:[{name}], albumMeta:{...} }
    /// 两个都没有 → nil（不猜）。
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

// MARK: - 网易 id 专用检索（下载换源用，绕开 SearchService 的 8s 平台预算）
//
// r124：《연애의 조건》在真机上候选分布是「QQ3/酷狗3」——**网易 0**，连 gdstudio 兜底也没出结果。
// 而 `searchAll` 给每个平台的预算是 8s，官方的 `music.163.com` 在手机上解析/连接一慢就把整个平台饿死。
// 下载换源不需要"搜索页"的语义，只需要"这首歌在网易的 id"——所以这里单开一条链。
//
// r126（2026-11-19 老板追问，重新定案）：
//   ① 旧实现**把"返回非空"当成功**：真机上官方回了 10 条别的歌（爱情转移/富士山下），
//      于是 `if !official.isEmpty { return }` 直接短路，gdstudio / meting 两条兜底一次都没跑。
//      现在的验收标准是「至少 1 条通过 NameMatch.sameRecording」，不通过就继续跑下一个源。
//   ② 旧诊断只记"返回几条"，看不出回的是不是这首歌；现在把**实际请求 URL（解码后）**和
//      **响应前 3 条 name|singer|时长**带出去，弹层单列一行，不再被 240 字截断。
enum NeteaseLookup {

    struct Outcome {
        let songs: [Song]
        /// "官方10/收0(237ms) → gdstudio10/收3(512ms)"：每个源"返回几条 / 收下几条 / 耗时"
        let debug: String
        /// 官方检索**实际请求的 URL（已解码）**：`s` 被拼空/拼坏时一眼可见
        let url: String
        /// 官方响应前 3 条 "歌名|歌手|时长s"
        let top: [String]
    }

    static func lookup(keyword: String, src: Song, limit: Int = 10) async -> Outcome {
        var accepted: [Song] = []
        var debug: [String] = []
        var seen = Set<String>()
        var top: [String] = []

        /// 收下通过同曲判定的候选（按 key 去重），返回这个源收了几条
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

        // ① 官方 /api/search/get（4s）——"成功"= 至少 1 条通过同曲判定，不再看"非空"
        var t0 = Date()
        let url = NeteaseLookup.officialURL(keyword: keyword, limit: limit)
        let official = await NeteaseLookup.official(keyword: keyword, limit: limit)
        top = official.prefix(3).map { "\($0.name)|\($0.singer)|\($0.durationSec)s" }
        let keptOfficial = absorb(official, "官方", t0)

        // ② gdstudio 搜索（6s）——官方一条都没收下才跑，收下了就不白等第二个域名
        if keptOfficial == 0 {
            t0 = Date()
            let gd = await NeteaseSearchAdapter.gdstudioSearch(keyword: keyword, limit: limit)
            if absorb(gd, "gdstudio", t0) == 0 {
                // ③ meting 搜索（6s，第三个独立域名）——前两个源都收不下才跑最后一条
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

    /// 官方检索 URL（纯函数）：诊断里展示的 URL 必须与真正请求的是同一条，
    /// 否则又会出现"看的是一回事、打的是另一回事"。
    static func officialURL(keyword: String, limit: Int) -> String {
        "https://music.163.com/api/search/get"
            + "?s=\(APIClient.encode(keyword))&type=1&offset=0&limit=\(max(1, min(limit, 30)))"
    }

    /// 同曲判定：**不再单开一套"放宽"规则**，与全局口径完全一致（歌手优先 + 时长 ≤4s + 歌名只做辅助）。
    /// 旧实现要求"歌名归一化相等或差 ≤2 字"，把《恋爱的条件》与《연애의 조건 (Love Options)》判死。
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
// MARK: - 酷我音乐
// 必须带老客户端参数 vipver=MUSIC_8.7.8.0_WX：不带时对歌手查询返回集为 UGC 翻唱/节目/DJ
// 返回的是 Python 风格单引号文本，解析与相关性过滤都在 KuwoParser 里（有单测）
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
            // 2026-11-26 老板拍板：**只废酷我的封面 API，音频照用**。
            //
            // 原因（本机 225 张封面普查，`tools/probes/cover_census.py`）：
            // 酷我搜索的 MVPIC 给的是**曲图**（`img1.kuwo.cn/wmvpic/`），实测 45/45 全是
            // 324×182 横图——影视剧照、综艺片花、MV 截图，甚至带字幕的画面；
            // 而 QQ 60/60、酷狗 60/60、网易 59/60 都是方形的官方专辑图。
            // 所以酷我这一路封面一律不要（picURL = nil），交给 `CoverResolver` 的
            // QQ 严格匹配 → iTunes 兜底（实测 QQ 一路就能覆盖绝大多数华语歌）。
            let song = Song.make(platform: .kuwo, platformID: rid, name: name, singer: artist,
                            album: album, duration: Double(dur), picURL: nil)
            // 变体不直接丢：整页都是变体时也要能出结果（否则界面显示"酷我 0 首"，像接口挂了）
            if KuwoParser.isVariant(name) { variants.append(song) } else { songs.append(song) }
        }
        return songs.isEmpty ? variants : songs
    }
}

// MARK: - 酷狗音乐
// v2.1.94：宿主从 mobilecdn.kugou.com（证书与域名不匹配）换成 mobiles.kugou.com；2026-11-16 复测 200/20 条
// 封面用 trans_param.union_cover（{size} → 500，http → https）；无该字段时返回 nil 交上层 QQ 兜底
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

    /// 酷狗搜索单条 → 原唱身份（纯函数，CI 断言可直接喂字典）
    ///
    /// 2026-12-01 实测（`mobiles.kugou.com/api/v3/search/song`）：每条都带
    /// `trans_param.is_original`：**1 原唱 / 2 翻唱 / 4 原唱但非该录音室版本 / 0 没标**。
    /// 老板报的《谁》/葵葵子那一条，这里就是 `2`——证据一直在，只是以前只读了 `union_cover`。
    ///
    /// 顶层还有个 `isoriginal`（0/1）。它更含糊（0 既可能是"翻唱"也可能是"没标"），
    /// 所以只在 `trans_param` 缺失时把 `1` 当原唱用，`0` 一律当未知——宁可少说。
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

// MARK: - 全部适配器（顺序即平台优先级 QQ → 网易 → 酷我 → 酷狗）
enum SearchAdapters {
    static let all: [SearchAdapter] = [
        QQSearchAdapter(),
        NeteaseSearchAdapter(),
        KuwoSearchAdapter(),
        KugouSearchAdapter(),
    ]

    static var platforms: [MusicPlatform] { all.map(\.platform) }
}

