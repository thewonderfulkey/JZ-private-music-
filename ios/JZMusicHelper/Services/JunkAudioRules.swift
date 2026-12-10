import Foundation















enum JunkAudioRules {


    private static let speedMarkers: [NSRegularExpression] = [

        try! NSRegularExpression(pattern: "(?i)(?:^|[^a-z0-9])\\d+(?:\\.\\d+)?\\s*[x×](?:版)?(?=$|[^a-z0-9])"),

        try! NSRegularExpression(pattern: "\\d+(?:\\.\\d+)?\\s*倍(?:速)?"),
        try! NSRegularExpression(pattern: "(?i)\\b(?:slowed|sped\\s*up|speed\\s*up|nightcore)\\b"),
    ]


    private static let editMarkers: [String] = [
        "dj版", "抖音版", "剪辑版", "变速版", "加速版", "降速版", "慢速版", "鬼畜",
        "片段版", "完整版剪辑", "ai翻唱", "ai版",
    ]





    static func isJunk(name: String, album: String = "") -> Bool {
        let text = (name + " " + album).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return false }

        let range = NSRange(text.startIndex..., in: text)
        for regex in speedMarkers where regex.firstMatch(in: text, range: range) != nil {
            return true
        }
        let low = text.lowercased()
        for marker in editMarkers where low.contains(marker) {
            return true
        }
        return false
    }


    static func filter(_ songs: [Song]) -> [Song] {
        songs.filter { !isJunk(name: $0.name, album: $0.album) }
    }


    static func filterReleases(_ releases: [KuwoPlaylist.Release]) -> [KuwoPlaylist.Release] {
        releases.filter { !isJunk(name: $0.song.name, album: $0.song.album) }
    }
}
