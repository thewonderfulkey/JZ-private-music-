import Foundation




















struct TrackSeed: Sendable, Equatable {

    let title: String
    let singer: String
    let album: String

    let cover: String

    init(title: String, singer: String, album: String = "", cover: String = "") {


        self.title = TextClean.text(title)
        self.singer = TextClean.text(singer)
        self.album = TextClean.text(album)
        self.cover = cover
    }

    var isEmpty: Bool { title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}





enum TrackSeedMatch {


    enum Reject: String, Sendable {

        case emptySeed

        case versionGate

        case titleMismatch

        case singerMismatch
    }














    static func rejectReason(seed: TrackSeed, candidate: Song) -> Reject? {
        guard !NameMatch.identityKey(seed.title).isEmpty else { return .emptySeed }
        guard !candidate.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .titleMismatch
        }


        let seedVersion = NameMatch.versionClass(seed.title)
        let candVersion = NameMatch.versionClass(candidate.name)
        guard candVersion.isSubset(of: seedVersion) else { return .versionGate }


        guard NameMatch.titleEvidence(seed.title, candidate.name) != nil else {
            return .titleMismatch
        }


        if !seed.singer.isEmpty,
           !NameMatch.singerMatches(seed.singer, candidate.singer) {
            return .singerMismatch
        }
        return nil
    }













    static func grade(seed: TrackSeed, candidate: Song) -> Int {
        let a = NameMatch.identityKey(seed.singer)
        let b = NameMatch.identityKey(candidate.singer)
        let singerExact = !a.isEmpty && !b.isEmpty && a == b
        var score = singerExact ? 0 : 4

        switch candidate.original?.mark {
        case .original: score += 0
        case .variant:  score += 2
        case .cover:    score += 4
        default:        score += 1
        }

        if !NameMatch.albumMatches(seed.album, candidate.album) { score += 1 }
        return score
    }


    static func pick(from songs: [Song], seed: TrackSeed) -> Song? {
        var best: (grade: Int, song: Song)?
        for song in songs {
            guard rejectReason(seed: seed, candidate: song) == nil else { continue }
            let g = grade(seed: seed, candidate: song)
            if best == nil || g < best!.grade {
                best = (g, song)
            }
            if g == 0 { break }
        }
        return best?.song
    }











    static func rebuild(seed: TrackSeed, candidate: Song) -> Song {
        let ownCover = candidate.picURL ?? ""
        if ownCover.isEmpty, !seed.cover.isEmpty {
            return candidate.with(picURL: seed.cover)
        }
        return candidate
    }
}







enum TrackSeedResolver {


    static let candidateLimit = 12

    static let maxQueries = 3







    static func song(for seed: TrackSeed) async -> Song? {
        guard !seed.isEmpty else { return nil }
        var queries = Array(SearchQueryVariants.queries(name: seed.title, singer: seed.singer)
            .prefix(maxQueries))
        let titleOnly = seed.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !titleOnly.isEmpty, !queries.contains(titleOnly) {
            queries.append(titleOnly)
        }

        for query in queries {
            let result = await SearchService.shared.searchRanked(keyword: query,
                                                                 limit: candidateLimit)
            if let hit = TrackSeedMatch.pick(from: result.songs, seed: seed) {
                return TrackSeedMatch.rebuild(seed: seed, candidate: hit)
            }

        }
        return nil
    }
}
