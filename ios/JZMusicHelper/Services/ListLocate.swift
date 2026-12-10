import Foundation

















enum ListLocate {






    static func index(of current: Song?, in songs: [Song]) -> Int? {
        guard let current, !songs.isEmpty else { return nil }


        if let exact = songs.firstIndex(where: { $0.id == current.id }) {
            return exact
        }


        return songs.firstIndex(where: { sameRecording(current, $0) })
    }


    static func sameRecording(_ a: Song, _ b: Song) -> Bool {
        guard a.id != b.id else { return false }

        guard NameMatch.versionClass(a.name) == NameMatch.versionClass(b.name) else { return false }

        guard NameMatch.titleMatches(a.name, b.name) else { return false }

        guard NameMatch.singerMatches(a.singer, b.singer) else { return false }

        if a.durationSec > 0, b.durationSec > 0 {
            return abs(a.durationSec - b.durationSec) <= NameMatch.maxDurationDiffSec
        }
        return true
    }










    static func pair(_ items: [DownloadItem]) -> (songs: [Song], rowIDs: [UUID]) {
        (items.map(\.song), items.map(\.id))
    }
}
