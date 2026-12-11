import Foundation









enum RecognizeResolveRules {


    static let durationTolerance = 5






    static func pick(from songs: [Song], candidate: RecognizeCandidate) -> Song? {
        guard candidate.durationSec > 0 else { return nil }
        let studio = songs.filter {
            NameMatch.titleMatches(candidate.title, $0.name)
                && NameMatch.singerMatches(candidate.artist, $0.singer)
                && StudioPick.isCleanTitle($0.name)
                && durationOK($0, candidate)
        }
        if let best = closest(studio, candidate) { return best }







        let titleOnly = songs.filter {
            (NameMatch.normTitle(candidate.title) == NameMatch.normTitle($0.name)
             || NameMatch.titleMatches(candidate.title, $0.name))
                && NameMatch.singerMatches(candidate.artist, $0.singer)
                && durationOK($0, candidate)
        }
        return closest(titleOnly, candidate)
    }



    static func mergeSearchResults(primary: [Song], broad: [Song]) -> [Song] {
        var seen = Set<String>()
        var out: [Song] = []
        for song in primary + broad {
            let key = StudioPick.recordingKey(song)
            let dedupeKey = key.isEmpty ? song.id : key
            if seen.insert(dedupeKey).inserted {
                out.append(song)
            }
        }
        return out
    }


    static func durationOK(_ song: Song, _ candidate: RecognizeCandidate) -> Bool {
        guard candidate.durationSec > 0, song.duration > 0 else { return true }
        return abs(song.duration - Double(candidate.durationSec)) <= Double(durationTolerance)
    }


    static func closest(_ songs: [Song], _ candidate: RecognizeCandidate) -> Song? {
        songs.min { a, b in
            let da = distance(a, candidate)
            let db = distance(b, candidate)
            if da != db { return da < db }
            let ca = StudioPick.isCleanTitle(a.name)
            let cb = StudioPick.isCleanTitle(b.name)
            if ca != cb { return ca && !cb }
            return false
        }
    }

    static func distance(_ song: Song, _ candidate: RecognizeCandidate) -> Double {
        guard candidate.durationSec > 0, song.duration > 0 else { return .greatestFiniteMagnitude }
        return abs(song.duration - Double(candidate.durationSec))
    }
}
