import Foundation












enum SearchSuggestRules {


    static let maxSuggestions = 8


    static let debounceMs = 280


    static func shouldSuggest(_ raw: String) -> Bool {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return false }

        let hasCJK = text.unicodeScalars.contains { scalar in
            (0x4E00...0x9FFF).contains(scalar.value)
                || (0x3040...0x30FF).contains(scalar.value)
                || (0xAC00...0xD7AF).contains(scalar.value)
        }
        return hasCJK ? text.count >= 1 : text.count >= 2
    }


    static func refine(_ songs: [Song], limit: Int = maxSuggestions) -> [Song] {
        let clean = JunkAudioRules.filter(songs)
        var seen = Set<String>()
        var out: [Song] = []
        for song in clean {
            let key = dedupeKey(song)
            guard seen.insert(key).inserted else { continue }
            out.append(song)
            if out.count >= max(0, limit) { break }
        }
        return out
    }







    static func dedupeKey(_ song: Song) -> String {
        let title = NameMatch.identityKey(song.name)
        let singers = NameMatch.singerTokens(song.singer).sorted().joined(separator: "+")
        let ver = NameMatch.versionClass(song.name).sorted().joined(separator: "+")
        return "\(title)|\(singers)|\(ver)"
    }


    static func subtitle(for song: Song) -> String {
        let singer = song.singer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !singer.isEmpty else { return "" }
        if song.name.localizedCaseInsensitiveContains(singer) { return "" }
        return singer
    }
}
