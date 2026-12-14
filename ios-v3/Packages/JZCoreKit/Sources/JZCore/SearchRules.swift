import Foundation

public enum SearchScope: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case all
    case title
    case artist
    case album

    public var label: String {
        switch self {
        case .all: return "综合"
        case .title: return "歌名"
        case .artist: return "歌手"
        case .album: return "专辑"
        }
    }
}

public enum SearchScopeFilter {
    public static func matches(title: String, artists: [String], album: String,
                               scope: SearchScope, keyword: String) -> Bool {
        switch scope {
        case .all:
            return true
        case .title:
            let query = fold(keyword)
            return !query.isEmpty && fold(title).contains(query)
        case .album:
            let query = fold(keyword)
            return !query.isEmpty && fold(album).contains(query)
        case .artist:
            let exact = simplified(keyword)
            guard !exact.isEmpty else { return true }
            return artists.contains { simplified($0) == exact }
        }
    }

    public static func fold(_ text: String) -> String {
        TextFold.toSimplified(text).lowercased().filter { $0.isLetter || $0.isNumber }
    }

    public static func simplified(_ text: String) -> String {
        TextFold.toSimplified(text).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public struct SearchRankInput: Equatable, Sendable {
    public let title: String
    public let artists: [String]
    public let album: String
    public let platform: MusicPlatform
    public let platformIndex: Int

    public init(title: String, artists: [String], album: String,
                platform: MusicPlatform, platformIndex: Int) {
        self.title = title
        self.artists = artists
        self.album = album
        self.platform = platform
        self.platformIndex = platformIndex
    }
}

public enum SearchRanker {
    public static func sortedIndices(_ inputs: [SearchRankInput], keyword: String) -> [Int] {
        let words = keyword
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
            .filter { !$0.isEmpty }
        guard !words.isEmpty else { return Array(inputs.indices) }

        let scored = inputs.enumerated().map { index, input in
            (
                index: index,
                score: score(input, words: words) + positionBonus(input.platformIndex),
                platformOrder: platformOrder(input.platform),
                platformIndex: input.platformIndex
            )
        }
        return scored.sorted { a, b in
            if a.score != b.score { return a.score > b.score }
            if a.platformOrder != b.platformOrder { return a.platformOrder < b.platformOrder }
            return a.platformIndex < b.platformIndex
        }.map(\.index)
    }

    private static func score(_ input: SearchRankInput, words: [String]) -> Double {
        let title = TextFold.toSimplified(input.title).uppercased()
        let artist = TextFold.toSimplified(input.artists.joined(separator: "/")).uppercased()
        let album = TextFold.toSimplified(input.album).uppercased()
        let albumActive = words.count > 1 && !album.isEmpty && album != title

        var bestTitle = 0.0
        var bestArtist = 0.0
        var bestAlbum = 0.0
        for word in words {
            let upper = TextFold.toSimplified(word).uppercased()
            bestTitle = max(bestTitle, match(upper, title))
            bestArtist = max(bestArtist, match(upper, artist))
            if albumActive {
                bestAlbum = max(bestAlbum, album == upper ? 100 : (album.contains(upper) ? 40 : 0))
            }
        }

        if SearchRankingPolicy.remixMarkers.contains(where: { title.contains($0.uppercased()) }) {
            bestTitle *= SearchRankingPolicy.remixPenalty
        }

        let phrase = words.joined(separator: " ")
        if !title.isEmpty, phrase.count > title.count, phrase.uppercased().contains(title) {
            bestTitle = min(bestTitle, SearchRankingPolicy.phraseCappedTitle)
        }

        return bestTitle * SearchRankingPolicy.titleWeight
            + bestArtist * SearchRankingPolicy.artistWeight
            + bestAlbum * SearchRankingPolicy.albumWeight
    }

    private static func match(_ word: String, _ field: String) -> Double {
        if field == word { return SearchRankingPolicy.exactMatch }
        if field.hasPrefix(word) { return SearchRankingPolicy.prefixMatch }
        if field.contains(word) { return SearchRankingPolicy.containsMatch }
        return 0
    }

    private static func positionBonus(_ platformIndex: Int) -> Double {
        switch platformIndex {
        case 0: return SearchRankingPolicy.firstPositionBonus
        case 1: return SearchRankingPolicy.secondPositionBonus
        case 2: return SearchRankingPolicy.thirdPositionBonus
        case 3: return SearchRankingPolicy.fourthPositionBonus
        default: return 0
        }
    }

    private static func platformOrder(_ platform: MusicPlatform) -> Int {
        switch platform {
        case .qq: return 0
        case .netease: return 1
        case .kuwo: return 2
        case .kugou: return 3
        case .local: return 4
        }
    }
}
