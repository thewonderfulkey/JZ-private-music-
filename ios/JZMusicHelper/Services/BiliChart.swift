import Foundation

// MARK: - B站音乐榜（「全站音乐榜」页里的热歌榜 / 二创榜）
//
// 老板 2026-12-09：把 B 站两张榜接进发现页，**只放原曲**，播放走自有四平台取流。
//
// 接口实测（`work/bili-music-chart/report.md`，2026-12-09）：
//   · 期数：GET /x/copyright-music-publicity/toplist/all_period?list_type=N
//   · 曲目：GET /x/copyright-music-publicity/toplist/music_list?list_id=<ID>
//   · 热歌榜 = list_type 1（20 条，周五 18:00 换期）
//   · 二创榜 = list_type 3（30 条，周二 18:00 换期）
//   · **无登录 / 无 cookie / 无签名 / 无 Referer** 即可取（本机直连实测 200 / code 0）
//   · 接口不返回音频地址，`can_listen` 基本全 false → 播放必须走四平台搜索（见 `BiliSongResolver`）
//   · 封面一律 `http://`，入库前统一改 https（iOS ATS 会拦 http）
//
// 这里**不新增 `MusicPlatform`**：榜单条目只是"搜索种子"，不是播放源。

enum BiliChartKind: Int, CaseIterable, Identifiable, Sendable {
    case hot = 1        // 热歌榜
    case creation = 3   // 二创榜

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .hot: return "热歌榜"
        case .creation: return "二创榜"
        }
    }
}

struct BiliPeriod: Identifiable, Sendable, Equatable {
    /// `list_id`，就是取曲目时用的那个 ID
    let id: Int
    /// 第几期（接口字段名上游拼错成 `priod`）
    let period: Int
    let publishedAt: Date
}

struct BiliChartItem: Identifiable, Sendable, Equatable {
    /// 版权曲目 ID（`MA…`），只用来做行 identity 与跨期去重
    let id: String
    let title: String
    let singer: String
    let album: String
    let heat: Int
    let rank: Int
    /// 已把 http 改成 https
    let cover: String

    /// 交给全局解析器 `TrackSeedResolver` 的那份身份。
    ///
    /// **列表上显示的就是这三样**（`title` / `singer` / `album` / `cover`），
    /// 拿去搜的也是这三样——同一份，不许在别处再拼一次关键词，
    /// 否则又会出现"显示用 A、请求用 B"（2026-12-10 老板录屏）。
    var seed: TrackSeed {
        TrackSeed(title: title, singer: singer, album: album, cover: cover)
    }
}

enum BiliChartError: Error {
    case badURL
    case badResponse(Int)
    case parse
}

actor BiliChartService {

    static let shared = BiliChartService()
    private init() {}

    private let base = "https://api.bilibili.com/x/copyright-music-publicity/toplist"
    private let webLocation = "333.934"

    /// 期数缓存 6 小时（老板要求"刷新时间和接口保持一致"：新期上线后最多 6 小时就能看到）
    private var periodCache: [Int: (at: Date, value: [BiliPeriod])] = [:]
    /// 曲目按期缓存：同一期内容不会变
    private var chartCache: [Int: [BiliChartItem]] = [:]

    // MARK: 期数

    func periods(_ kind: BiliChartKind) async throws -> [BiliPeriod] {
        if let hit = periodCache[kind.rawValue],
           Date().timeIntervalSince(hit.at) < 6 * 3600 {
            return hit.value
        }

        let raw = try await get("\(base)/all_period?list_type=\(kind.rawValue)&web_location=\(webLocation)")
        guard let root = try JSONSerialization.jsonObject(with: raw) as? [String: Any],
              (root["code"] as? Int) == 0,
              let data = root["data"] as? [String: Any],
              let byYear = data["list"] as? [String: [[String: Any]]] else {
            throw BiliChartError.parse
        }

        var out: [BiliPeriod] = []
        for (_, rows) in byYear {
            for row in rows {
                guard let id = row["ID"] as? Int,
                      let period = row["priod"] as? Int,
                      let ts = row["publish_time"] as? Int else { continue }
                out.append(BiliPeriod(id: id,
                                      period: period,
                                      publishedAt: Date(timeIntervalSince1970: TimeInterval(ts))))
            }
        }
        out.sort { $0.period > $1.period }
        guard !out.isEmpty else { throw BiliChartError.parse }

        periodCache[kind.rawValue] = (Date(), out)
        return out
    }

    // MARK: 曲目

    func chart(listID: Int) async throws -> [BiliChartItem] {
        if let hit = chartCache[listID] { return hit }

        let raw = try await get("\(base)/music_list?list_id=\(listID)&web_location=\(webLocation)")
        guard let root = try JSONSerialization.jsonObject(with: raw) as? [String: Any],
              (root["code"] as? Int) == 0,
              let data = root["data"] as? [String: Any],
              let rows = data["list"] as? [[String: Any]] else {
            throw BiliChartError.parse
        }

        var out: [BiliChartItem] = []
        for row in rows {
            guard let mid = row["music_id"] as? String,
                  let title = row["music_title"] as? String,
                  !title.isEmpty else { continue }
            out.append(BiliChartItem(
                id: mid,
                title: title,
                singer: (row["singer"] as? String) ?? "",
                album: (row["album"] as? String) ?? "",
                heat: (row["heat"] as? Int) ?? 0,
                rank: (row["rank"] as? Int) ?? (out.count + 1),
                cover: Self.https((row["mv_cover"] as? String) ?? "")
            ))
        }
        guard !out.isEmpty else { throw BiliChartError.parse }

        chartCache[listID] = out
        return out
    }

    // MARK: 网络

    private func get(_ string: String) async throws -> Data {
        guard let url = URL(string: string) else { throw BiliChartError.badURL }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue(APIClient.mobileUA, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? -1
        guard (200..<300).contains(code) else { throw BiliChartError.badResponse(code) }
        return data
    }

    /// 榜单里的封面全是 http://，iOS ATS 会拦；统一升级
    private static func https(_ s: String) -> String {
        s.hasPrefix("http://") ? "https://" + s.dropFirst("http://".count) : s
    }
}

// MARK: - 同一期只解析一次
//
// 老板 2026-12-10（新包录屏）：「明明取流取到了歌曲……为什么要给我自动弹出跳过」。
// 真机表现是：点一首歌 → 后台把**整期 30 首**重新搜一遍 → 其中一首没找到就弹一次提示。
// 同一期反复点，就反复搜、反复弹。
//
// 这里只缓存**解析成功**的结果（`music_id` 就是版权曲目 id，跨期稳定）：
//   · 点第二遍同一期 = 秒开，不再联网；
//   · 不会缓存"没找到"——网络抖一下不该让一首歌永久不可播。
// 缓存只在内存里（进程内），不落盘：版权 id 与我们会话无关，没必要持久。

actor BiliChartResolveCache {

    static let shared = BiliChartResolveCache()
    private init() {}

    private var hits: [String: Song] = [:]
    private let limit = 400

    func song(for id: String) -> Song? { hits[id] }

    func store(_ song: Song, for id: String) {
        if hits.count >= limit {
            // 简单的头进尾出：够用就行（一期最多 30 条，400 条覆盖十几期）
            hits.removeValue(forKey: hits.keys.first ?? "")
        }
        hits[id] = song
    }

    func reset() { hits.removeAll() }
}

// MARK: - 榜单条目 → 可播 Song
//
// 老板 2026-12-09：「只放原曲，取流用我们的」。所以每条榜单都要先搜到"同一首歌"。
// 老板 2026-12-10：「封面和歌名以及歌手的信息和用 API 请求取流的歌曲要完全对得上」。
//
// **解析只有一套**：`TrackSeedResolver`（Services/TrackSeed.swift）。
// 这里曾经自己写了一套 `same()`（歌名互相包含就算同一首、歌手 contains），
// 结果榜单「我乘着风飞过来」播成了「(DJ 阿若版)」、「勇气」播成了带剧名的长名并丢了封面——
// 因为它绕过了 v2.4.117 为《众》放成《侧脸》立的全局身份引擎 `NameMatch`。
// 现在这里只剩一层薄适配 + 一份解析缓存，一个判定规则都不许再写第二遍（全局规则「一套引擎」）。

enum BiliSongResolver {

    static func song(for item: BiliChartItem) async -> Song? {
        if let hit = await BiliChartResolveCache.shared.song(for: item.id) { return hit }
        guard let resolved = await TrackSeedResolver.song(for: item.seed) else { return nil }
        await BiliChartResolveCache.shared.store(resolved, for: item.id)
        return resolved
    }
}

// MARK: - 榜单条目 → 播放队列（全局同一套）
//
// 老板 2026-12-10：发现页点 B站模块只播了那一首、播放列表里也只有它——
// 这是"点中的那首被当成整份队列"的老问题，不许再在新模块里重犯。
//
// 所有"尚未解析成 Song 的榜单"统一走这里，别的模块照抄这一套：
//   ① 先把**点中的那一首**解析出来，立刻起播（不等整期，避免"点了半天没反应"）
//   ② 其余条目后台按 3 路并发解析，解析一批用 `appendToQueue` 补进队列
//   ③ 随机模式在起播后 `setMode(.shuffle)`，后续追加的歌也照样参与随机
//
// 2026-12-10 补的三条：
//   ④ 解析失败**不许静默丢**，也**不许弹窗**（老板："为什么要给我自动弹出跳过，关闭了播放页"）。
//      现在改成**行上标注**："没找到原曲" 直接写在那一行的副行里，看得见、不打断。
//   ⑤ 解析本身只走 `TrackSeedResolver`（全局唯一），并且**同一期只解析一次**（见上面的缓存）。
//   ⑥ 进页面就开始后台预解析整期（`prepare`），点"播放全部 / 随机"时队列已经是完整的——
//      不再"先播一首、其余慢慢补"，所以不会出现"队列里暂时只有一首/空的"那种过渡态。
//      随机也才真的随机：候选是整期，不是只有一首。

@MainActor
enum BiliChartPlayback {

    /// 后台把整期解析好（进页面就调）。
    ///
    /// - Parameter onProgress: 每解析完一批回调一次：
    ///   `[String: Song]` = 已经解析出来的（按榜单条目 id 索引，界面据此拼 `[Song]`），
    ///   `Set<String>` = 到目前为止没找到原曲的条目 id。
    ///   界面拿这两个直接照抄酷我/网易热歌榜的播放逻辑，不再自己决定"什么时候补队列"。
    static func prepare(items: [BiliChartItem],
                        onProgress: @escaping ([String: Song], Set<String>) -> Void) async {
        var failed = Set<String>()
        var cursor = 0
        while cursor < items.count {
            let end = min(cursor + 3, items.count)
            let slice = Array(items[cursor..<end])
            let results = await withTaskGroup(of: (String, Bool).self) { group -> [(String, Bool)] in
                for item in slice {
                    group.addTask { (item.id, await BiliSongResolver.song(for: item) != nil) }
                }
                var acc: [(String, Bool)] = []
                for await r in group { acc.append(r) }
                return acc
            }
            for (id, ok) in results where !ok { failed.insert(id) }
            cursor = end
            if Task.isCancelled { return }

            var resolved: [String: Song] = [:]
            for item in items {
                if let hit = await BiliChartResolveCache.shared.song(for: item.id) {
                    resolved[item.id] = hit
                }
            }
            onProgress(resolved, failed)
        }
    }

    /// 点行 / 播放全部 / 随机。
    ///
    /// - Parameter shuffle: true 时**起点随机**（与全局「随机播放」同一语义：不是永远从第 1 名开始），
    ///   并在起播后把播放模式切到 `.shuffle`。
    static func play(items: [BiliChartItem],
                     startAt index: Int,
                     shuffle: Bool,
                     player: PlayerEngine,
                     router: AppRouter,
                     onMessage: @escaping (String) -> Void) {
        guard items.indices.contains(index) else { return }
        // 随机：起点在整期里随机（走全局唯一口径 `ShuffleStart`，和收藏/搜索/其它榜单同一套语义：
        // 不会抽到"正在播的那一首"）；播放全部：从点中的位置（按钮传 0）开始。
        let start: Int = shuffle
            ? (ShuffleStart.index(ids: items.map(\.id),
                                  currentID: player.currentSong?.id) { Int.random(in: $0) } ?? index)
            : index
        let first = items[start]

        Task {
            guard let song = await BiliSongResolver.song(for: first) else {
                onMessage("没搜到《\(first.title)》的原曲")
                return
            }

            // 按"从起点开始的榜单顺序"把**已经解析好**的条目组进队列：
            // 预解析跑过之后这一步是纯内存操作，队列一次就是整期，
            // 于是不会出现"播放页弹出来时队列只有一首"的过渡态。
            var queue: [Song] = [song]
            var unresolved: [BiliChartItem] = []
            let order = Array(items[start...]) + Array(items[..<start])
            for item in order where item.id != first.id {
                if let hit = await BiliChartResolveCache.shared.song(for: item.id) {
                    queue.append(hit)
                } else {
                    unresolved.append(item)
                }
            }

            // 全局唯一的"高亮演完再动全局对象"口径：
            // 起播 + 开播放页放进 `RowTap.afterHighlight`，否则按压高亮会被当场清掉
            //（2026-12-10 老板："点击特效显示不完，播放页就开始提前弹上来"）。
            let autoShuffle = shuffle
            let built = queue
            RowTap.afterHighlight {
                // queue-first-then-append-ok：这里先用"已解析的那部分"起播，剩下的一批批 append
                player.play(queue: built, startAt: 0)
                router.showPlayer = true
                if autoShuffle { player.setMode(.shuffle) }
            }

            // 预解析还没跑到的少数条目：后台补齐，仍然 append 进同一个播放列表
            var cursor = 0
            var pending: [Song] = []
            while cursor < unresolved.count {
                let end = min(cursor + 3, unresolved.count)
                let slice = Array(unresolved[cursor..<end])
                let found = await withTaskGroup(of: (Int, Song?).self) { group -> [(Int, Song?)] in
                    for (offset, item) in slice.enumerated() {
                        group.addTask { (offset, await BiliSongResolver.song(for: item)) }
                    }
                    var acc: [(Int, Song?)] = []
                    for await pair in group { acc.append(pair) }
                    return acc.sorted { $0.0 < $1.0 }
                }
                pending.append(contentsOf: found.compactMap { $0.1 })
                if pending.count >= 5 {
                    player.appendToQueue(pending)
                    pending.removeAll()
                }
                cursor = end
            }
            if !pending.isEmpty { player.appendToQueue(pending) }
        }
    }
}
