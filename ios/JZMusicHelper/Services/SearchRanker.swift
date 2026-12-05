import Foundation

// MARK: - 跨平台搜索结果全局排序
//
// 与 Android 版 `SearchRanker.kt`（v2.1.95）同口径，数字一个不改：
//   打分 = 歌名匹配×0.5 + 歌手匹配×0.3 + 专辑匹配×0.2
//   每个维度取所有关键词词元对该字段的最高匹配分
//   词匹配：完全相等 100 / 前缀 60 / 包含 40 / 未命中 0
//   改编标记（翻唱/钢琴/DJ/Live…）命中 → 歌名分 ×0.8
//   专辑维度只在多词查询时参与，且排除「专辑=歌名」的 UGC 伪命中
//   平台位次先验：各平台第 1~4 名 +10 / +6 / +3 / +1
//   同分按平台优先级 QQ → 网易 → 酷我 → 酷狗，再按原始顺序
//
// 唯一与 Android 不同的地方（移植时判定为 Android 侧缺陷，见 docs/ios/IOS-NETWORK.md §3.2）：
//   「标题只是查询串的一部分」这条封顶判断在 Android 里是区分大小写的
//   （`phrase.contains(title)`，而 title 已被 uppercased），用户输小写时永远不生效。
//   这里改成大小写不敏感，行为只在"本来该封顶却没封顶"的情况下变化。
enum SearchRanker {

    private static let platformOrder: [MusicPlatform: Int] = [
        .qq: 0, .netease: 1, .kuwo: 2, .kugou: 3
    ]

    private static let remixMarkers: [String] = [
        "翻唱", "钢琴", "吉他", "伴奏", "纯音乐", "纯乐", "dj", "live", "串烧",
        "深情", "史诗", "女声", "男声", "版本", "改编", "现场", "演唱会",
        "交响", "大提琴", "萨克斯", "片段", "降调", "升调", "remix", "cover",
        "独奏", "变奏", "翻录",
    ]

    /// 全平台合并排序（保持平台内位次先验与原始顺序稳定性）
    static func rank(keyword: String, songs: [Song]) -> [Song] {
        let words = keyword
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
            .filter { !$0.isEmpty }
        guard !words.isEmpty else { return songs }

        // 同平台同 ID 去重（分页/重复返回保护）
        var seen = Set<String>()
        var deduped: [Song] = []
        for s in songs where seen.insert("\(s.platform.rawValue)_\(s.platformID)").inserted {
            deduped.append(s)
        }

        var counters: [MusicPlatform: Int] = [:]
        var scored: [(song: Song, score: Double, index: Int)] = []
        for (i, s) in deduped.enumerated() {
            let platformIdx = counters[s.platform] ?? 0
            counters[s.platform] = platformIdx + 1
            scored.append((s, score(s, words: words) + positionBonus(platformIdx), i))
        }

        scored.sort { a, b in
            if a.score != b.score { return a.score > b.score }
            let oa = platformOrder[a.song.platform] ?? 9
            let ob = platformOrder[b.song.platform] ?? 9
            if oa != ob { return oa < ob }
            return a.index < b.index
        }
        return scored.map(\.song)
    }

    private static func positionBonus(_ platformIndex: Int) -> Double {
        switch platformIndex {
        case 0: return 10
        case 1: return 6
        case 2: return 3
        case 3: return 1
        default: return 0
        }
    }

    private static func score(_ s: Song, words: [String]) -> Double {
        let title = s.name.uppercased()
        let artist = s.singer.uppercased()
        let album = s.album.uppercased()

        var bestTitle = 0.0
        var bestArtist = 0.0
        var bestAlbum = 0.0
        let albumActive = words.count > 1 && !album.isEmpty && album != title

        for w in words {
            let u = w.uppercased()
            bestTitle = max(bestTitle, match(u, title))
            bestArtist = max(bestArtist, match(u, artist))
            if albumActive {
                bestAlbum = max(bestAlbum, album == u ? 100 : (album.contains(u) ? 40 : 0))
            }
        }

        // 改编/翻唱后缀降权（忽略大小写：Kotlin 侧曾因 "Live"/"live" 漏判）
        if remixMarkers.contains(where: { title.contains($0.uppercased()) }) {
            bestTitle *= 0.8
        }

        // 标题只是查询串的一部分时不许满分（"IVORY" 不该压过 "IVORY TOWER"）
        let phrase = words.joined(separator: " ")
        if !title.isEmpty,
           phrase.count > title.count,
           phrase.uppercased().contains(title) {
            bestTitle = min(bestTitle, 40)
        }

        return bestTitle * 0.5 + bestArtist * 0.3 + bestAlbum * 0.2
    }

    private static func match(_ word: String, _ field: String) -> Double {
        if field == word { return 100 }
        if field.hasPrefix(word) { return 60 }
        if field.contains(word) { return 40 }
        return 0
    }

    // MARK: - 跨平台去重

    /// 归一化键：小写 → 只留 `0-9` / `a-z` / CJK。
    ///
    /// 与 Android v2.1.10 `songDedupeKey` 同一口径（那边是
    /// `lowercase().replace("&nbsp;"," ").replace("\\u0026","&").replace(Regex("[^0-9a-z\\u4e00-\\u9fff]"),"")`）。
    /// 效果：《晴天》在 QQ / 网易 / 酷我 / 酷狗 各返回一条时只留匹配度最高的那条；
    /// 《倔强》被网易返回 5 个同名的不同 ID（原版 + 各种 remaster）也只留 1 条。
    static func dedupeKey(_ song: Song) -> String {
        normalizedKey(TextClean.text(song.name)) + "|" + normalizedKey(TextClean.text(song.singer))
    }

    static func normalizedKey(_ raw: String) -> String {
        let lower = raw.lowercased()
        var out = String()
        out.reserveCapacity(lower.count)
        for scalar in lower.unicodeScalars {
            let v = scalar.value
            if (0x30...0x39).contains(v) || (0x61...0x7A).contains(v) || (0x4E00...0x9FFF).contains(v) {
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }

    /// 保持输入顺序去重（先排好序再进来 → 留下的天然是匹配度最高的那条）。
    ///
    /// 为什么放在排序之后：Android 侧是 `SearchRanker.rank(...).distinctBy { songDedupeKey(it) }`，
    /// 先按分数排、再 distinct，等于「每个 (歌名, 歌手) 取最高分的那条」。顺序反过来就变成"先到先得"。
    static func dedupe(_ songs: [Song]) -> [Song] {
        var seen = Set<String>()
        var out: [Song] = []
        out.reserveCapacity(songs.count)
        for s in songs where seen.insert(dedupeKey(s)).inserted {
            out.append(s)
        }
        return out
    }
}

// MARK: - 搜索范围（2026-12-05，老板：只有综合搜索，waka 这种名字搜出来全是同名的别人）

/// 搜索页顶部那四档。`.all` 保持原来的四平台混排，其余三档各收窄一个维度。
enum SearchScope: String, CaseIterable, Identifiable {
    case all
    case title
    case artist
    case album

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "综合"
        case .title: return "歌名"
        case .artist: return "歌手"
        case .album: return "专辑"
        }
    }
}

/// 从别处（播放页点歌手兜底）跳到搜索时，新开的搜索页允许多久之内把这次请求"还原"出来。
///
/// 正常路径根本用不到它：搜索页已经在栈里时，它自己会消费 `pendingSearch`。
/// 这条只做兜底——万一程序化 push 还是开了一个新实例，别让用户看到空白搜索页。
/// 窗口不能太长：用户过一会儿自己重新打开搜索，不该把旧词复活。
enum SearchJumpRules {

    static let window: TimeInterval = 8

    static func shouldRestore(jumpAt: Date, now: Date = Date()) -> Bool {
        let age = now.timeIntervalSince(jumpAt)
        return age >= 0 && age <= window
    }
}

/// 歌名 / 歌手 / 专辑三档的过滤（纯函数，CI 断言直接喂 Song）。
///
/// 2026-12-05 第三次（老板截屏）：歌手档原来用"整串包含"，搜 `waka` 会把
/// `Mia Martina/Waka Flocka` 拉进来——名字里带 waka 的是**另一个歌手**。
/// 所以：**歌手严格**（把歌手串按 `/ & 、` 拆开，逐段等于才算），
/// **歌名 / 专辑保持包含**（标题常带 `(Live)`/`(月亮)` 这类后缀，严格会把同一个人
/// 唱的同一首歌的另一个平台版本也筛掉）。
enum SearchScopeRules {

    /// 归一化：与歌手搜索同一个口径（繁→简 + 小写 + 只留字母/数字）。
    /// 复用 `ArtistSearchRules.fold`，保证"叶惠美/葉惠美"、"Waka/waka"能对上。
    static func fold(_ text: String) -> String {
        ArtistSearchRules.fold(text)
    }

    /// 把结果收窄到"这个词确实出现在那个字段里"。`.all` 原样返回。
    static func filter(_ songs: [Song], scope: SearchScope, keyword: String) -> [Song] {
        switch scope {
        case .all:
            return songs
        case .artist:
            // 2026-12-05 第四次（老板）：**一位歌手名等于关键词就算通过；一个字母不一样都不通过，
            // 大小写也要判**。只做繁→简（中文繁简是同一个字），不转小写、也不转全半角。
            //   · `waka`、`Waka & X`、`Raki、Aine、waka` → 通过（他确实在这首歌的歌手名单里）
            //   · `Waka`（大写）、`ＷＡＫＡ`（全角）、`Waka Flocka` → 不通过
            let exact = ArtistSearchRules.simplifiedName(keyword)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !exact.isEmpty else { return songs }
            return songs.filter { song in
                ArtistSearchRules.tapNames(song.singer).contains {
                    ArtistSearchRules.simplifiedName($0) == exact
                }
            }
        case .title, .album:
            let q = fold(keyword)
            guard !q.isEmpty else { return songs }
            return scope == .title
                ? songs.filter { fold($0.name).contains(q) }
                : songs.filter { fold($0.album).contains(q) }
        }
    }

    /// 空结果时给用户的一句话（说清"是哪一档没找到"，别让他以为是整首没搜到）
    static func emptyDescription(scope: SearchScope, keyword: String) -> String {
        switch scope {
        case .title:
            return "没有歌名含「\(keyword)」的结果。换「综合」看看别的地方"
        case .artist:
            return "没有歌手叫「\(keyword)」的结果。换「综合」看看别的地方"
        case .album:
            return "没有专辑名含「\(keyword)」的结果。换「综合」看看别的地方"
        case .all:
            return "换个关键词，或只搜歌名"
        }
    }
}
