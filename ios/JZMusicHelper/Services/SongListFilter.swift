import Foundation



















enum SongListFilter {






    static func matches(_ song: Song, query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return true }
        let key = NameMatch.identityKey(q)
        guard !key.isEmpty else { return false }
        let fields = [song.name, song.singer, song.album]
        for field in fields where !field.isEmpty {
            if NameMatch.identityKey(field).contains(key) { return true }
        }

        let raw = q.lowercased()
        for field in fields where !field.isEmpty {
            if field.lowercased().contains(raw) { return true }
        }
        return false
    }


    static func filter(_ songs: [Song], query: String) -> [Song] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return songs }
        return songs.filter { matches($0, query: q) }
    }


    static func filterItems<T>(_ items: [T], query: String, song: (T) -> Song) -> [T] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return items }
        return items.filter { matches(song($0), query: q) }
    }


    static func metaText(shown: Int, total: Int, query: String) -> String {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return "共 \(total) 首" }
        return "搜到 \(shown) / \(total) 首"
    }



    static func filteredMetaText(shown: Int, total: Int, query: String) -> String? {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return nil }
        return "共 \(shown) 首（筛选后 · 全部 \(total) 首）"
    }
}
