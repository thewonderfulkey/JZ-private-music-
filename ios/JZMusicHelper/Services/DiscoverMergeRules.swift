import Foundation







enum DiscoverSource: String, CaseIterable, Sendable {
    case kuwo
    case netease
    case kugou

    var title: String {
        switch self {
        case .kuwo: return "酷我"
        case .netease: return "网易"
        case .kugou: return "酷狗"
        }
    }
}

enum DiscoverMergeRules {





    static func dedupeKey(_ song: Song) -> String {
        let title = NameMatch.normTitle(song.name)
        let singers = NameMatch.singerTokens(song.singer).sorted().joined(separator: "+")
        let ver = NameMatch.versionClass(song.name).sorted().joined(separator: "+")
        return "\(title)|\(singers)|\(ver)"
    }





    static func merge(_ groups: [(DiscoverSource, [Song])]) -> [Song] {
        guard !groups.isEmpty else { return [] }
        var seen = Set<String>()
        var out: [Song] = []
        let lists = groups.map { $0.1 }
        let longest = lists.map(\.count).max() ?? 0
        for index in 0..<longest {
            for list in lists where index < list.count {
                let song = list[index]
                if seen.insert(dedupeKey(song)).inserted {
                    out.append(song)
                }
            }
        }
        return out
    }


    static func isVisible(_ items: [Song]) -> Bool { !items.isEmpty }
}
