import Foundation









enum ArtistPaging {





    static func hasMore(shown: Int, total: Int) -> Bool {
        guard shown > 0 else { return false }
        guard total > 0 else { return true }
        return shown < total
    }


    static func progressText(shown: Int, total: Int) -> String {
        if total > 0 {
            return "已显示 \(CountFormat.short(shown)) / \(CountFormat.short(total))"
        }
        return "已显示 \(CountFormat.short(shown)) 首"
    }





    static func appendUnique(_ existing: [KuwoPlaylist.Release],
                             adding new: [KuwoPlaylist.Release]) -> [KuwoPlaylist.Release] {
        var seen = Set(existing.map { $0.song.platformID })
        var out = existing
        for item in new where seen.insert(item.song.platformID).inserted {
            out.append(item)
        }
        return out
    }


    static func addedNothing(_ existing: [KuwoPlaylist.Release],
                            adding new: [KuwoPlaylist.Release]) -> Bool {
        Set(new.map { $0.song.platformID })
            .subtracting(Set(existing.map { $0.song.platformID }))
            .isEmpty
    }
}
