import Foundation
















enum BiliChartKind: Int, CaseIterable, Identifiable, Sendable {
    case hot = 1
    case creation = 3

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .hot: return "热歌榜"
        case .creation: return "二创榜"
        }
    }
}

struct BiliPeriod: Identifiable, Sendable, Equatable {

    let id: Int

    let period: Int
    let publishedAt: Date
}

struct BiliChartItem: Identifiable, Sendable, Equatable {

    let id: String
    let title: String
    let singer: String
    let album: String
    let heat: Int
    let rank: Int

    let cover: String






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


    private var periodCache: [Int: (at: Date, value: [BiliPeriod])] = [:]

    private var chartCache: [Int: [BiliChartItem]] = [:]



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



    private func get(_ string: String) async throws -> Data {
        guard let url = URL(string: string) else { throw BiliChartError.badURL }
        var request = URLRequest(url: url)
        request.timeoutInterval = NetTimeouts.backend
        request.setValue(APIClient.mobileUA, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await URLSession.shared.data(for: request)
        let code = (response as? HTTPURLResponse)?.statusCode ?? -1
        guard (200..<300).contains(code) else { throw BiliChartError.badResponse(code) }
        return data
    }


    private static func https(_ s: String) -> String {
        s.hasPrefix("http://") ? "https://" + s.dropFirst("http://".count) : s
    }
}












actor BiliChartResolveCache {

    static let shared = BiliChartResolveCache()
    private init() {}

    private var hits: [String: Song] = [:]
    private let limit = 400

    func song(for id: String) -> Song? { hits[id] }

    func store(_ song: Song, for id: String) {
        if hits.count >= limit {

            hits.removeValue(forKey: hits.keys.first ?? "")
        }
        hits[id] = song
    }

    func reset() { hits.removeAll() }
}












enum BiliSongResolver {

    /// B 站榜单的展示身份只认榜单这一份：行里显示什么封面/歌名/歌手，播放页就必须是什么。
    ///
    /// 2026-12-12 真机：行里是 B 站 MV 封面，点进去播放页换成了解析到的专辑封面——同一个事实两个来源。
    /// 现在解析结果只提供“音频身份”（platformID/duration），展示字段全部由榜单行覆盖。
    static func displayIdentity(_ resolved: Song, for item: BiliChartItem) -> Song {
        resolved.with(name: item.title,
                      singer: item.singer,
                      album: item.album,
                      picURL: item.cover)
    }

    static func song(for item: BiliChartItem) async -> Song? {
        if let hit = await BiliChartResolveCache.shared.song(for: item.id) { return hit }
        guard let resolved = await TrackSeedResolver.song(for: item.seed) else { return nil }
        let display = displayIdentity(resolved, for: item)
        await BiliChartResolveCache.shared.store(display, for: item.id)
        return display
    }
}



















@MainActor
enum BiliChartPlayback {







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





    static func play(items: [BiliChartItem],
                     startAt index: Int,
                     shuffle: Bool,
                     player: PlayerEngine,
                     router: AppRouter,
                     onMessage: @escaping (String) -> Void) {
        guard items.indices.contains(index) else { return }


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




            let autoShuffle = shuffle
            let built = queue
            RowTap.afterHighlight {
                // queue-first-then-append-ok：这里先用"已解析的那部分"起播，剩下的一批批 append
                player.play(queue: built, startAt: 0)
                router.showPlayer = true
                if autoShuffle { player.setMode(.shuffle) }
            }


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
