import Foundation
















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


    static func rank(keyword: String, songs: [Song]) -> [Song] {
        let words = keyword
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
            .filter { !$0.isEmpty }
        guard !words.isEmpty else { return songs }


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


        if remixMarkers.contains(where: { title.contains($0.uppercased()) }) {
            bestTitle *= 0.8
        }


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






enum SearchJumpRules {

    static let window: TimeInterval = 8  // timeout-dup-ok 搜索排序的时间窗，不是网络超时

    static func shouldRestore(jumpAt: Date, now: Date = Date()) -> Bool {
        let age = now.timeIntervalSince(jumpAt)
        return age >= 0 && age <= window
    }
}








enum SearchScopeRules {



    static func fold(_ text: String) -> String {
        ArtistSearchRules.fold(text)
    }


    static func filter(_ songs: [Song], scope: SearchScope, keyword: String) -> [Song] {
        switch scope {
        case .all:
            return songs
        case .artist:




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
