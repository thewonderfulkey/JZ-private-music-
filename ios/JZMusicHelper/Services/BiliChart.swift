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

// MARK: - 榜单条目 → 可播 Song
//
// 老板 2026-12-09：「只放原曲，取流用我们的」。所以每条榜单都要先搜到"同一首歌"。
//
// **宁可不播，也不放错歌**（v2.4.117 的《众》放成《侧脸》就是这么来的）：
// 歌名必须对得上（相等 / 互为前缀 / 互相包含），歌手也要对得上；
// 对不上就返回 nil，界面提示"没搜到原曲"，绝不拿第一条结果凑数。

enum BiliSongResolver {

    static func song(for item: BiliChartItem) async -> Song? {
        let keyword = item.singer.isEmpty ? item.title : "\(item.title) \(item.singer)"
        let result = await SearchService.shared.searchRanked(keyword: keyword, limit: 8)
        return result.songs.first { same($0, item) }
    }

    static func same(_ song: Song, _ item: BiliChartItem) -> Bool {
        let a = normalize(song.name)
        let b = normalize(item.title)
        guard !a.isEmpty, !b.isEmpty else { return false }

        let titleOK = a == b || a.hasPrefix(b) || b.hasPrefix(a) || a.contains(b) || b.contains(a)
        guard titleOK else { return false }

        let sa = normalize(song.singer)
        let sb = normalize(item.singer)
        guard !sa.isEmpty, !sb.isEmpty else { return true }
        return sa == sb || sa.contains(sb) || sb.contains(sa)
    }

    /// 只留字母/数字/汉字，去掉空格、括号、标点、繁简差异之外的一切噪音
    static func normalize(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.count)
        for scalar in s.lowercased().unicodeScalars where CharacterSet.alphanumerics.contains(scalar) {
            out.unicodeScalars.append(scalar)
        }
        return out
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
// 这样"播放列表"从第一秒就只有 1 首、几秒后补满整期——而不是永远只有 1 首。

@MainActor
enum BiliChartPlayback {

    static func play(items: [BiliChartItem],
                     startAt index: Int,
                     shuffle: Bool,
                     player: PlayerEngine,
                     router: AppRouter,
                     onFailure: @escaping (String) -> Void) {
        guard items.indices.contains(index) else { return }
        let first = items[index]

        Task {
            guard let song = await BiliSongResolver.song(for: first) else {
                onFailure("没搜到《\(first.title)》的原曲")
                return
            }

            player.play(queue: [song], startAt: 0)
            router.showPlayer = true
            if shuffle { player.setMode(.shuffle) }

            var rest = items
            rest.remove(at: index)

            var pending: [Song] = []
            var cursor = 0
            while cursor < rest.count {
                let end = min(cursor + 3, rest.count)
                let slice = Array(rest[cursor..<end])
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
