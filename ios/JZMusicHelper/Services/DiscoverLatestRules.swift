import Foundation







enum DiscoverSourceIDs {





    static let neteaseHotChartID = "3778678"
    static let neteaseNewChartID = "3779629"


    static let hotRowLimit = 21
    static let latestRowLimit = 12
}

enum DiscoverLatestRules {






    static func latestRow(kuwo: [KuwoPlaylist.Release], netease: [Song],
                          limit: Int = DiscoverSourceIDs.latestRowLimit) -> [KuwoPlaylist.Release] {
        guard !kuwo.isEmpty || !netease.isEmpty else { return [] }
        let merged = DiscoverMergeRules.merge([(.kuwo, kuwo.map(\.song)), (.netease, netease)])
        var kuwoByID: [String: KuwoPlaylist.Release] = [:]
        for release in kuwo { kuwoByID[release.id] = release }
        return merged.prefix(max(0, limit)).map { song in
            kuwoByID[song.id] ?? KuwoPlaylist.Release(song: song, releaseDate: "")
        }
    }


    static func hotRow(_ songs: [Song],
                       limit: Int = DiscoverSourceIDs.hotRowLimit) -> [Song] {
        Array(songs.prefix(max(0, limit)))
    }
}
