import Foundation





























enum MatchVerdict: String, Sendable {

    case auto

    case confirm

    case reject
}


struct MatchedMetadata: Sendable {
    var name: String
    var singer: String
    var album: String
    var picURL: String?
    var platform: MusicPlatform
    var platformID: String
    var score: Double
}


struct MatchOutcome: Sendable {

    var query: String = ""
    var swapped: Bool = false
    var candidateCount: Int = 0
    var best: MatchedMetadata?
    var verdict: MatchVerdict = .reject

    var detail: String = ""
}



enum MetadataMatcher {


    static let autoThreshold = 0.85

    static let confirmThreshold = 0.60

    static let maxDurationDelta = 4

    static let hardDurationDelta = 8



    struct Query: Hashable, Sendable {
        var name: String
        var singer: String

        var swapped: Bool

        var keyword: String {
            let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
            let s = singer.trimmingCharacters(in: .whitespacesAndNewlines)
            return s.isEmpty ? n : "\(n) \(s)"
        }
    }





    static func queries(for song: Song) -> [Query] {
        let name = song.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let singer = song.singer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return [] }
        let a = Query(name: name, singer: singer, swapped: false)

        let maySwap = song.platform == .local
            && (song.meta?.source == .filenameGuess || song.meta?.source == .unmatched)
            && !singer.isEmpty && singer != name
        guard maySwap else { return [a] }
        return [a, Query(name: singer, singer: name, swapped: true)]
    }




    static func normalize(_ raw: String) -> String {
        let punctuation = CharacterSet(charactersIn:
            " \t\n\r-_·、,，.。()（）[]【】《》'\"!?！？~&/+:：;；|")
        let lowered = raw.replacingOccurrences(of: "（", with: "(")
            .replacingOccurrences(of: "）", with: ")")
            .lowercased()
        return String(lowered.unicodeScalars.filter { !punctuation.contains($0) }
            .map(Character.init))
    }


    static func coreName(_ raw: String) -> String {
        normalize(StudioPick.coreName(raw))
    }


    static func titleScore(_ target: String, _ candidate: String) -> Double {
        let a = normalize(target)
        let b = normalize(candidate)
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        if a == b { return 1.0 }
        if coreName(target) == coreName(candidate) { return 0.85 }
        if a.hasPrefix(b) || b.hasPrefix(a) { return 0.6 }
        return 0
    }


    static func artistScore(_ target: String, _ candidate: String) -> Double {
        let a = singerParts(target)
        let b = singerParts(candidate)
        guard !a.isEmpty, !b.isEmpty else { return 0.5 }
        if !a.filter({ b.contains($0) }).isEmpty { return 1.0 }
        for x in a {
            for y in b where x.contains(y) || y.contains(x) {
                return 0.7
            }
        }
        return 0
    }

    static func singerParts(_ raw: String) -> [String] {
        raw.replacingOccurrences(of: "、", with: "/")
            .replacingOccurrences(of: "&", with: "/")
            .split(separator: "/")
            .map { normalize(String($0)) }
            .filter { !$0.isEmpty }
    }

    static func albumScore(_ target: String, _ candidate: String) -> Double {
        let a = normalize(target)
        let b = normalize(candidate)
        guard !a.isEmpty, !b.isEmpty else { return 0.5 }
        return a == b ? 1.0 : 0
    }


    static func durationScore(_ target: Int, _ candidate: Int) -> Double {
        guard target > 0, candidate > 0 else { return 0.5 }
        let delta = abs(target - candidate)
        if delta <= maxDurationDelta { return 1.0 }
        if delta <= hardDurationDelta { return 0.5 }
        return 0
    }


    static func score(query: Query, song: Song, candidate: Song) -> Double {
        let t = titleScore(query.name, candidate.name)
        let a = artistScore(query.singer, candidate.singer)
        let al = albumScore(song.album, candidate.album)
        let d = durationScore(song.durationSec, candidate.durationSec)
        return 0.50 * t + 0.25 * a + 0.10 * al + 0.15 * d
    }







    static func passesGate(query: Query, song: Song, candidate: Song) -> Bool {
        guard titleScore(query.name, candidate.name) >= 0.85 else { return false }
        let a = artistScore(query.singer, candidate.singer)
        if !singerParts(query.singer).isEmpty, !singerParts(candidate.singer).isEmpty, a == 0 {
            return false
        }
        if song.durationSec > 0, candidate.durationSec > 0,
           abs(song.durationSec - candidate.durationSec) > hardDurationDelta {
            return false
        }
        return true
    }

    static func verdict(for score: Double) -> MatchVerdict {
        if score >= autoThreshold { return .auto }
        if score >= confirmThreshold { return .confirm }
        return .reject
    }




    static func pick(song: Song, candidates: [Song]) -> MatchOutcome {
        var outcome = MatchOutcome()
        outcome.candidateCount = candidates.count
        var bestScore = -1.0
        var best: Song?
        var bestQuery: Query?
        var bestDetail = ""

        for q in queries(for: song) {
            for cand in candidates {
                guard passesGate(query: q, song: song, candidate: cand) else { continue }
                let s = score(query: q, song: song, candidate: cand)
                if s > bestScore {
                    bestScore = s
                    best = cand
                    bestQuery = q
                    bestDetail = String(format: "歌名%.2f 歌手%.2f 专辑%.2f 时长%.2f",
                                        titleScore(q.name, cand.name),
                                        artistScore(q.singer, cand.singer),
                                        albumScore(song.album, cand.album),
                                        durationScore(song.durationSec, cand.durationSec))
                }
            }
        }

        guard let best, let q = bestQuery, bestScore >= confirmThreshold else {
            outcome.verdict = .reject
            outcome.detail = best == nil ? "无候选过硬闸" : String(format: "最高 %.2f 分，低于确认线", max(0, bestScore))
            return outcome
        }

        outcome.query = q.keyword
        outcome.swapped = q.swapped
        outcome.verdict = verdict(for: bestScore)
        outcome.detail = bestDetail
        outcome.best = MatchedMetadata(name: best.name, singer: best.singer,
                                       album: best.album, picURL: best.picURL,
                                       platform: best.platform, platformID: best.platformID,
                                       score: bestScore)
        return outcome
    }







    static func merge(into current: Song, matched: MatchedMetadata,
                      source: MetaSource = .matched) -> Song {
        var meta = current.meta ?? MetaProvenance()
        let name = meta.isLocked(.name) ? current.name
            : (matched.name.isEmpty ? current.name : matched.name)
        let singer = meta.isLocked(.singer) ? current.singer
            : (matched.singer.isEmpty ? current.singer : matched.singer)
        let album = meta.isLocked(.album) ? current.album
            : (matched.album.isEmpty ? current.album : matched.album)
        let pic = meta.isLocked(.cover) ? current.picURL : (matched.picURL ?? current.picURL)


        if pic != current.picURL { meta.coverRevision += 1 }

        let nameChanged = name != current.name
        let singerChanged = singer != current.singer
        if nameChanged || singerChanged { meta.coverStale = true }

        meta.source = meta.locked.isEmpty ? source : .manual
        meta.matchedPlatform = matched.platform.rawValue
        meta.matchedID = matched.platformID
        meta.score = matched.score

        return current.with(name: name, singer: singer, album: album, picURL: pic, meta: meta)
    }



    static func applyingManualEdit(to current: Song, name: String, singer: String,
                                   album: String, cover: MetaField?) -> Song {
        var meta = current.meta ?? MetaProvenance()
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSinger = singer.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAlbum = album.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmedName != current.name { meta.lock(.name) }
        if trimmedSinger != current.singer { meta.lock(.singer) }
        if trimmedAlbum != current.album { meta.lock(.album) }
        if let cover { meta.lock(cover) }

        let nameChanged = !trimmedName.isEmpty && trimmedName != current.name
        let singerChanged = trimmedSinger != current.singer
        if nameChanged || singerChanged { meta.coverStale = true }
        if cover != nil { meta.coverRevision += 1; meta.coverStale = false }

        meta.source = .manual
        return current.with(name: trimmedName.isEmpty ? current.name : trimmedName,
                            singer: trimmedSinger,
                            album: trimmedAlbum,
                            picURL: current.picURL,
                            meta: meta)
    }


    static func resettingToAuto(_ current: Song) -> Song {
        var meta = current.meta ?? MetaProvenance()
        meta.locked = []
        meta.matchedID = nil
        meta.matchedPlatform = nil
        meta.score = 0
        meta.coverStale = false
        meta.source = .unmatched

        return current.with(name: current.name, singer: current.singer,
                            album: current.album, picURL: .some(nil), meta: meta)
    }





    static func markingCoverLanded(_ current: Song) -> Song {
        var meta = current.meta ?? MetaProvenance()
        meta.coverRevision += 1
        meta.coverStale = false
        return current.with(name: current.name, singer: current.singer,
                            album: current.album, picURL: current.picURL, meta: meta)
    }


    static func markingCoverChanged(_ current: Song) -> Song {
        var meta = current.meta ?? MetaProvenance()
        meta.coverRevision += 1
        meta.coverStale = false
        if meta.locked.isEmpty, meta.source == .unmatched { meta.source = .manual }
        return current.with(name: current.name, singer: current.singer,
                            album: current.album, picURL: current.picURL, meta: meta)
    }
}



enum MetadataIQ {






    static func search(_ query: MetadataMatcher.Query, limit: Int = 10) async -> [Song] {
        guard !query.keyword.isEmpty else { return [] }
        let adapter = QQSearchAdapter()
        return (try? await adapter.search(keyword: query.keyword, limit: limit)) ?? []
    }


    static func match(_ song: Song) async -> MatchOutcome {
        let queries = MetadataMatcher.queries(for: song)
        guard !queries.isEmpty else { return MatchOutcome() }
        var all: [Song] = []
        var seen = Set<String>()
        var used = ""
        var swapped = false
        for q in queries {
            let list = await search(q)
            if used.isEmpty, !list.isEmpty { used = q.keyword; swapped = q.swapped }
            for s in list where seen.insert(s.id).inserted { all.append(s) }
        }
        var outcome = MetadataMatcher.pick(song: song, candidates: all)
        if outcome.query.isEmpty { outcome.query = used; outcome.swapped = swapped }
        return outcome
    }
}
