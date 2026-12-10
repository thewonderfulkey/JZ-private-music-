import Foundation












enum StudioPick {

    private static let bracket = Pattern.make("（[^）]*）|\\([^)]*\\)|\\[[^\\]]*\\]|【[^】]*】")

    private static let editSuffix = Pattern.make(
        "\\s*[-—–·]?\\s*(" +
        "伴奏|钢琴版|吉他版|翻唱|cover|live|现场版|现场|演唱会|音乐会|remix|dj版|dj|电音|串烧|" +
        "合唱版|合唱|纯音乐|钢琴|混音|重制|ktv|对唱|说唱|beat|instrumental|片段|剪辑|消音|学唱|" +
        "咚鼓|童声|古筝|学唱版|版本[0-9一二三四五六七八九十]+" +
        ").*$",
        options: [.caseInsensitive])

    private static let liveAlbum = Pattern.make(
        "现场|演唱会|音乐会|春晚|春节|联欢|跨年|晚会|盛典|颁奖|综艺|节目|直播|" +
        "live|concert|unplugged|新声代|天赐|蒙面|我们的歌|声生不息|歌手20",
        options: [.caseInsensitive])

    private static let multiSinger = Pattern.make("[/&、,，;；]|\\s{2,}")

    private static let quotedName = Pattern.make("[\"'“”‘’「」『』]([^\"'“”‘’「」『』]*)[\"'“”‘’「」『』]")

    private static let trailingJoiner = Pattern.make("\\s*[-—–·]\\s*$")




    static func coreName(_ raw: String) -> String {
        var n = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty { return "" }
        n = bracket.stringByReplacingMatches(in: n, range: ns(n), withTemplate: "")
        n = n.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if let m = quotedName.firstMatch(in: n, range: ns(n)),
           m.numberOfRanges > 1,
           let r = Range(m.range(at: 1), in: n) {
            let inner = n[r].trimmingCharacters(in: .whitespacesAndNewlines)
            if !inner.isEmpty { n = inner }
        }
        n = editSuffix.stringByReplacingMatches(in: n, range: ns(n), withTemplate: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        n = trailingJoiner.stringByReplacingMatches(in: n, range: ns(n), withTemplate: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return n
    }


    static func isCleanTitle(_ name: String) -> Bool {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if n.isEmpty { return false }
        return coreName(n).compare(n, options: [.caseInsensitive]) == .orderedSame
    }




    static func isCoverLike(title: String, album: String) -> Bool {
        if !isCleanTitle(title) { return true }
        let a = album.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !a.isEmpty else { return false }
        return ["合辑", "翻唱", "cover", "伴奏", "纯音乐"].contains { a.contains($0) }
    }


    static func isLiveAlbum(_ album: String) -> Bool {
        let a = album.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !a.isEmpty else { return false }
        return liveAlbum.firstMatch(in: a, range: ns(a)) != nil
    }


    static func consensusDuration(_ cands: [Song]) -> Int? {
        let durs = cands.map(\.durationSec).filter { $0 >= 30 && $0 <= 7200 }
        guard durs.count >= 2 else { return nil }
        var buckets: [Int: [Int]] = [:]
        for d in durs { buckets[d / 10, default: []].append(d) }
        guard let best = buckets.values.max(by: { $0.count < $1.count }), best.count >= 2 else {
            return nil
        }
        return best.sorted()[best.count / 2]
    }


    static func studioScore(_ s: Song, consensusDurSec: Int? = nil) -> Int {
        var score = 0
        score += isCleanTitle(s.name) ? 100 : -60
        if isLiveAlbum(s.album) {
            score -= 80
        } else if !s.album.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            score += 15
        }
        if let cons = consensusDurSec, s.durationSec > 0 {
            let diff = abs(s.durationSec - cons)
            if diff <= 12 { score += 40 } else if diff > 30 { score -= 70 }
        }
        let singer = s.singer.trimmingCharacters(in: .whitespacesAndNewlines)
        score += multiSinger.firstMatch(in: singer, range: ns(singer)) != nil ? -12 : 10
        score -= s.name.trimmingCharacters(in: .whitespacesAndNewlines).count / 6
        return score
    }


    static func pickBest(_ cands: [Song]) -> Song? {
        guard let first = cands.first else { return nil }
        if cands.count == 1 { return first }
        let cons = consensusDuration(cands)
        return cands.max { studioScore($0, consensusDurSec: cons) < studioScore($1, consensusDurSec: cons) }
    }










    private static let namePunct = Pattern.make(
        "[\\s·・\\-—_.,，、'\"“”‘’!！?？:：/\\\\&*+()（）\\[\\]【】]")


    static func normalizedCoreName(_ raw: String) -> String {
        let core = coreName(raw)
        guard !core.isEmpty else { return "" }
        let folded = TradToSimpMap.toSimplified(core).lowercased()
        return namePunct.stringByReplacingMatches(in: folded, range: ns(folded), withTemplate: "")
    }


    static func sameSongVersions(_ songs: [Song], matching title: String) -> [Song] {
        let target = normalizedCoreName(title)
        guard !target.isEmpty else { return [] }
        return songs.filter { song in
            let key = normalizedCoreName(song.name)
            return !key.isEmpty && key == target
        }
    }



    static func recordingKey(_ song: Song) -> String {
        let singers = NameMatch.singerTokens(song.singer).sorted().joined(separator: "/")
        let bucket = song.durationSec > 0 ? song.durationSec / 5 : 0
        return "\(normalizedCoreName(song.name))|\(singers)|\(bucket)"
    }


    static func dedupeRecordings(_ songs: [Song]) -> [Song] {
        var seen = Set<String>()
        var out: [Song] = []
        for song in songs {
            let key = recordingKey(song)
            if key.isEmpty || seen.contains(key) { continue }
            seen.insert(key)
            out.append(song)
        }
        return out
    }



    static func excludingRecording(of main: Song?, from songs: [Song]) -> [Song] {
        guard let main else { return songs }
        let key = recordingKey(main)
        guard !key.isEmpty else { return songs }
        return songs.filter { recordingKey($0) != key }
    }


    static func isOriginalRecording(_ song: Song, title: String, artist: String,
                                    durationSec: Int) -> Bool {
        let target = normalizedCoreName(title)
        guard !target.isEmpty, normalizedCoreName(song.name) == target else { return false }
        guard isCleanTitle(song.name) else { return false }
        guard NameMatch.singerMatches(artist, song.singer) else { return false }
        if durationSec > 0, song.durationSec > 0 {
            return abs(song.durationSec - durationSec) <= 15
        }
        return true
    }


    static func originalVersion(in songs: [Song], title: String, artist: String,
                                durationSec: Int) -> Song? {
        let candidates = songs.filter {
            isOriginalRecording($0, title: title, artist: artist, durationSec: durationSec)
        }
        guard !candidates.isEmpty else { return nil }
        if durationSec > 0 {
            return candidates.min {
                abs($0.durationSec - durationSec) < abs($1.durationSec - durationSec)
            }
        }
        return pickBest(candidates)
    }


    static func dedupeByCore(_ cands: [Song]) -> [Song] {
        if cands.count <= 1 { return cands }
        var order: [String] = []
        var groups: [String: [Song]] = [:]
        for s in cands {
            var key = coreName(s.name)
            if key.isEmpty { key = s.name.trimmingCharacters(in: .whitespacesAndNewlines) }
            if key.isEmpty { continue }
            if groups[key] == nil {
                groups[key] = []
                order.append(key)
            }
            groups[key]?.append(s)
        }
        var out: [Song] = []
        for key in order {
            guard let g = groups[key] else { continue }
            if let best = pickBest(g) { out.append(best) }
        }
        return out
    }

    private static func ns(_ s: String) -> NSRange {
        NSRange(s.startIndex..<s.endIndex, in: s)
    }
}














enum OriginalRules {




    static func identityKey(_ song: Song) -> String {
        let name = StudioPick.normalizedCoreName(song.name)
        guard !name.isEmpty else { return "" }
        let singers = NameMatch.singerTokens(song.singer).sorted().joined(separator: "/")
        return "\(name)|\(singers)"
    }

    static func isConfirmedOriginal(_ song: Song) -> Bool {
        song.original?.mark == .original
    }

    static func isConfirmedCover(_ song: Song) -> Bool {
        guard let mark = song.original?.mark else { return false }
        return mark == .cover || mark == .variant
    }



    static func isPromotableOriginal(_ song: Song) -> Bool {
        guard let info = song.original, info.primary, info.form != .clip else { return false }
        return info.mark == .original
    }




    static let clipAbsoluteSec = 90

    static let clipVsReferenceSec = 40


    private static let liveTokens = Pattern.make(
        "现场|演唱会|音乐会|音乐节|歌会|巡演|晚会|春晚|跨年|盛典|颁奖|综艺|节目|直播|" +
        "第[0-9一二三四五六七八九十百]+期|星乐坊|市集|派对|音乐汇|音乐现场",
        options: [.caseInsensitive])



    private static let liveLatin = Pattern.make(
        "(^|[^a-z])(live|concert|unplugged)([^a-z]|$)",
        options: [.caseInsensitive])

    static func looksLive(title: String, album: String) -> Bool {
        let text = "\(title) \(album)"
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty else { return false }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        if liveTokens.firstMatch(in: text, range: range) != nil { return true }
        return liveLatin.firstMatch(in: text, range: range) != nil
    }




    static func referenceDuration(_ songs: [Song]) -> Int? {
        if let consensus = StudioPick.consensusDuration(songs) { return consensus }
        let durations = songs.map(\.durationSec).filter { $0 >= clipAbsoluteSec }.sorted()
        guard !durations.isEmpty else { return nil }
        return durations[durations.count / 2]
    }


    static func form(for song: Song, reference: Int?) -> OriginalForm {
        let seconds = song.durationSec
        if seconds > 0, seconds < clipAbsoluteSec { return .clip }
        if seconds > 0, let ref = reference, ref > 0, seconds < ref - clipVsReferenceSec {
            return .clip
        }
        if looksLive(title: song.name, album: song.album) { return .live }
        return seconds > 0 ? .studio : .unknown
    }












    static func label(_ info: OriginalInfo?) -> String? {
        guard let info else { return nil }
        switch info.mark {
        case .original, .variant:
            if info.form == .clip { return "片段" }
            if info.form == .live { return "原唱(Live)" }
            return info.mark == .original ? "原唱" : "版本"
        case .cover:
            return "翻唱"
        case .unknown:
            return nil
        }
    }

    static func badgeText(_ song: Song) -> String? { label(song.original) }









    static func inherit(_ songs: [Song]) -> [Song] {
        var known: [String: [Song]] = [:]
        for song in songs {
            guard let info = song.original, info.mark != .unknown else { continue }
            let key = identityKey(song)
            guard !key.isEmpty else { continue }
            known[key, default: []].append(song)
        }
        guard !known.isEmpty else { return songs }
        return songs.map { song in
            if let own = song.original, own.mark != .unknown { return song }
            let key = identityKey(song)
            guard !key.isEmpty, let reps = known[key] else { return song }

            guard let rep = reps.first(where: {
                NameMatch.sameRecording(src: $0, cand: song)
                    || NameMatch.sameRecording(src: song, cand: $0)
            }), let info = rep.original else { return song }
            var inherited = info

            inherited.primary = true
            return song.with(original: inherited)
        }
    }








    private static func songGroups(_ songs: [Song]) -> [[Int]] {
        let n = songs.count
        guard n > 1 else { return n == 1 ? [[0]] : [] }
        var parent = Array(0..<n)
        func find(_ x: Int) -> Int {
            var x = x
            while parent[x] != x { parent[x] = parent[parent[x]]; x = parent[x] }
            return x
        }
        func union(_ a: Int, _ b: Int) {
            let ra = find(a), rb = find(b)
            if ra != rb { parent[rb] = ra }
        }
        var byName: [String: [Int]] = [:]
        for (i, song) in songs.enumerated() {
            let key = StudioPick.normalizedCoreName(song.name)
            guard !key.isEmpty else { continue }
            byName[key, default: []].append(i)
        }
        for (_, indices) in byName where indices.count > 1 {
            for a in 0..<(indices.count - 1) {
                for b in (a + 1)..<indices.count where singersOverlap(songs[indices[a]], songs[indices[b]]) {
                    union(indices[a], indices[b])
                }
            }
        }
        var buckets: [Int: [Int]] = [:]
        for i in 0..<n { buckets[find(i), default: []].append(i) }
        return Array(buckets.values)
    }

    private static func singersOverlap(_ a: Song, _ b: Song) -> Bool {
        let left = Set(NameMatch.singerTokens(a.singer))
        let right = Set(NameMatch.singerTokens(b.singer))
        guard !left.isEmpty, !right.isEmpty else { return false }
        return !left.isDisjoint(with: right)
    }






    static func refine(_ songs: [Song]) -> [Song] {
        guard !songs.isEmpty else { return songs }
        var out = inherit(songs)
        for group in songGroups(out) {
            let members = group.map { out[$0] }
            let reference = referenceDuration(members)
            for i in group {
                guard var info = out[i].original, info.mark != .unknown else { continue }
                info.form = form(for: out[i], reference: reference)
                out[i] = out[i].with(original: info)
            }
            markPrimary(&out, indices: group)
        }
        return out
    }






    private static func markPrimary(_ songs: inout [Song], indices: [Int]) {
        var candidates: [(index: Int, rank: (Int, Int, Int, Int))] = []
        for i in indices {
            guard let info = songs[i].original else { continue }
            guard info.mark == .original || info.mark == .variant else { continue }
            if info.form == .clip { continue }
            let rank = (info.form == .clip ? 1 : 0,
                        info.mark == .variant ? 1 : 0,
                        info.form == .live ? 1 : 0,
                        songs[i].durationSec)
            candidates.append((i, rank))
        }
        guard !candidates.isEmpty else { return }
        let best = candidates.min { a, b in
            if a.rank.0 != b.rank.0 { return a.rank.0 < b.rank.0 }
            if a.rank.1 != b.rank.1 { return a.rank.1 < b.rank.1 }
            if a.rank.2 != b.rank.2 { return a.rank.2 < b.rank.2 }
            if a.rank.3 != b.rank.3 { return a.rank.3 > b.rank.3 }
            return a.index < b.index
        }?.index
        for i in indices {
            guard var info = songs[i].original, info.mark != .unknown else { continue }
            guard info.mark == .original || info.mark == .variant else { continue }
            info.primary = (i == best) || info.form == .clip
            songs[i] = songs[i].with(original: info)
        }
    }





    static func rebalance(_ songs: [Song]) -> [Song] {
        guard songs.count > 1 else { return songs }
        var out = songs
        for group in songGroups(out) where group.count > 1 {
            markPrimary(&out, indices: group)
        }
        return out
    }






    static func promote(_ songs: [Song]) -> [Song] {
        guard songs.count > 1 else { return songs }
        var slots: [String: [Int]] = [:]
        var order: [String] = []
        for (index, song) in songs.enumerated() {
            let key = identityKey(song)
            guard !key.isEmpty else { continue }
            if slots[key] == nil {
                order.append(key)
                slots[key] = []
            }
            slots[key]?.append(index)
        }
        var out = songs
        var changed = false
        for key in order {
            guard let indices = slots[key], indices.count > 1 else { continue }
            let members = indices.map { songs[$0] }
            guard members.contains(where: { isPromotableOriginal($0) }) else { continue }
            let sorted = members.enumerated().sorted { a, b in
                let pa = isPromotableOriginal(a.element) ? 0 : 1
                let pb = isPromotableOriginal(b.element) ? 0 : 1
                if pa != pb { return pa < pb }
                return a.offset < b.offset
            }.map(\.element)
            for (slot, song) in zip(indices, sorted) where out[slot].id != song.id {
                out[slot] = song
                changed = true
            }
        }
        return changed ? out : songs
    }



    static func searchBadge(_ song: Song) -> String? {
        guard let info = song.original, info.mark != .unknown else { return nil }
        if !info.primary, info.mark == .original || info.mark == .variant { return nil }
        return label(info)
    }






    static func recognizeBadge(original: OriginalInfo?,
                               channelSaysCover: Bool,
                               candidateLooksVariant: Bool) -> String? {
        if let info = original, info.mark != .unknown {
            if info.mark == .cover {
                return info.artist.isEmpty ? "翻唱" : "翻唱 · 原唱：\(info.artist)"
            }
            if let text = label(info) { return text }
        }
        if channelSaysCover { return "翻唱" }
        if candidateLooksVariant { return "版本" }
        return nil
    }


    static func preferredOriginal(in songs: [Song]) -> Song? {
        songs.filter { song in
            guard let info = song.original else { return false }
            guard info.mark == .original || info.mark == .variant else { return false }
            return info.form != .clip
        }.min { a, b in
            let ia = a.original, ib = b.original
            let va = ia?.mark == .variant ? 1 : 0
            let vb = ib?.mark == .variant ? 1 : 0
            if va != vb { return va < vb }
            let la = ia?.form == .live ? 1 : 0
            let lb = ib?.form == .live ? 1 : 0
            if la != lb { return la < lb }
            return a.durationSec > b.durationSec
        }
    }


    static func confirmedOriginalID(in songs: [Song]) -> String? {
        preferredOriginal(in: songs)?.id
    }














    static func consensusOriginalArtist(in songs: [Song]) -> String? {
        var votes: [String: Int] = [:]
        var labels: [String: String] = [:]
        for song in songs {
            guard let info = song.original, info.mark == .cover, !info.artist.isEmpty else {
                continue
            }
            let key = NameMatch.identityKey(info.artist)
            guard !key.isEmpty else { continue }
            votes[key, default: 0] += 1
            labels[key] = info.artist
        }
        guard votes.count == 1, let only = votes.first else { return nil }
        return labels[only.key]
    }



    static func effectiveOriginal(_ info: OriginalInfo?,
                                  consensusArtist: String?) -> OriginalInfo? {
        guard let info, info.mark == .cover, info.artist.isEmpty,
              let artist = consensusArtist?.trimmingCharacters(in: .whitespacesAndNewlines),
              !artist.isEmpty else { return info }
        var filled = info
        filled.artist = artist
        return filled
    }








    static func belongsToSameSong(_ song: Song,
                                  heardArtist: String,
                                  consensusOriginal: String?) -> Bool {
        if NameMatch.singerMatches(heardArtist, song.singer) { return true }
        if let consensusOriginal, !consensusOriginal.isEmpty,
           NameMatch.singerMatches(consensusOriginal, song.singer) { return true }
        return false
    }
}
