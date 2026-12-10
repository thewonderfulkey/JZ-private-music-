import Foundation



















enum CoverFallbackRules {


    private static let tailMarkers: [String] = [

        "(?i)\\s*[（(\\[]?\\s*\\d+(?:\\.\\d+)?\\s*(?:x|×|倍速|倍)\\s*[)）\\]]?\\s*$",
        "(?i)\\s*[（(\\[]?\\s*(?:slowed|sped\\s*up|speed\\s*up|reverb|nightcore)\\s*[)）\\]]?\\s*$",
        "\\s*[（(\\[]?\\s*(?:慢速|加速|降速|变调|降调|升调|说唱版|女声版|男声版|童声版)\\s*[)）\\]]?\\s*$",
        "\\s*[（(\\[]?\\s*(?:dj版|dj|remix|伴奏|纯音乐|cover|翻唱)\\s*[)）\\]]?\\s*$",
    ]





    static func baseTitle(_ name: String) -> String {
        var text = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var changed = true
        var rounds = 0
        while changed && rounds < 4 {
            changed = false
            rounds += 1
            for pattern in tailMarkers {
                guard let re = try? NSRegularExpression(pattern: pattern) else { continue }
                let range = NSRange(text.startIndex..., in: text)
                if let match = re.firstMatch(in: text, range: range),
                   let r = Range(match.range, in: text) {
                    let stripped = String(text[text.index(text.startIndex, offsetBy: 0)..<r.lowerBound])
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    if !stripped.isEmpty {
                        text = stripped
                        changed = true
                    } else {

                        return ""
                    }
                }
            }
        }
        return text
    }





    static func acceptsBaseCover(originalName: String, candidateName: String) -> Bool {
        let base = baseTitle(originalName)
        guard !base.isEmpty else { return false }
        let key = NameMatch.identityKey(base)
        guard key.count >= 4 else { return false }
        return NameMatch.identityKey(candidateName) == key
            || (NameMatch.identityKey(candidateName).count >= 4
                && NameMatch.titleEvidence(base, candidateName) != nil)
    }
}
