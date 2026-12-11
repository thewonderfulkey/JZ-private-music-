import Foundation












enum ITunesCover {







    static func searchURL(title: String, artist: String, limit: Int = 10,
                          country: String = "tw") -> String {
        let term = "\(title) \(artist)".trimmingCharacters(in: .whitespacesAndNewlines)
        let encoded = term.addingPercentEncoding(
            withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&+=?/"))) ?? ""
        return "https://itunes.apple.com/search?term=\(encoded)&entity=song&limit=\(limit)"
            + "&country=\(country)"
    }


    static func largeArtwork(_ url: String) -> String? {
        guard url.hasPrefix("https://") || url.hasPrefix("http://") else { return nil }
        var out = url
        if out.contains("100x100bb") {
            out = out.replacingOccurrences(of: "100x100bb", with: "600x600bb")
        } else if out.contains("100x100") {
            out = out.replacingOccurrences(of: "100x100", with: "600x600")
        }
        if out.hasPrefix("http://") { out = "https://" + out.dropFirst("http://".count) }
        return out
    }


    static func titleMatches(_ trackName: String, _ title: String) -> Bool {
        let a = loose(StudioPick.coreName(trackName))
        let b = loose(StudioPick.coreName(title))
        guard !a.isEmpty, !b.isEmpty else { return false }
        return a == b || a.contains(b) || b.contains(a)
    }


    static func artistMatches(_ candidate: String, _ query: String) -> Bool {
        let tokens = splitTokens(query)
        guard !tokens.isEmpty else { return true }
        let cand = loose(candidate)
        return tokens.contains { cand.contains($0) }
    }


    static func parse(_ json: [String: Any], title: String, artist: String) -> String? {
        let results = (json["results"] as? [[String: Any]]) ?? []
        for item in results {
            guard let track = item["trackName"] as? String,
                  let singer = item["artistName"] as? String,
                  let art = item["artworkUrl100"] as? String else { continue }
            guard titleMatches(track, title), artistMatches(singer, artist) else { continue }
            if let large = largeArtwork(art) { return large }
        }
        return nil
    }





    static func fetch(song: Song, timeout: TimeInterval = NetTimeouts.itunes) async -> String? {
        guard !song.name.isEmpty else { return nil }
        for country in ["tw", "hk"] {
            let url = searchURL(title: song.name, artist: song.singer, country: country)
            guard let json = try? await APIClient.shared.getJSON(url, timeout: timeout) else { continue }
            if let hit = parse(json, title: song.name, artist: song.singer) { return hit }
        }
        return nil
    }



    private static func loose(_ s: String) -> String {
        let punctuation = CharacterSet(charactersIn: " \t\n-_·、,，.。()（）[]【】《》'\"!?！？~&/+")
        return String(s.lowercased().unicodeScalars.filter { !punctuation.contains($0) }
            .map(Character.init))
    }


    private static func splitTokens(_ s: String) -> [String] {
        let cjk = matches(s, pattern: "[\\u4e00-\\u9fff]{2,}")
        let latin = matches(s, pattern: "[A-Za-z]{3,}")
        return (cjk + latin).map(loose)
    }

    private static func matches(_ s: String, pattern: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map {
            ns.substring(with: $0.range)
        }
    }
}
