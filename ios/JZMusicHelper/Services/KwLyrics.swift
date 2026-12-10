import Foundation










enum KwLyrics {

    private static let timeout: TimeInterval = NetTimeouts.standard

    static func fetch(platformID: String) async -> [LyricLine]? {
        let rid = platformID.filter { $0.isNumber }
        guard !rid.isEmpty else { return nil }
        let url = "https://www.kuwo.cn/openapi/v1/www/lyric/getlyric?musicId=\(rid)&httpsStatus=1"
        guard let json = try? await APIClient.shared.getJSON(
            url, headers: ["Referer": "https://www.kuwo.cn/"], timeout: timeout),
              (json["code"] as? Int) == 200,
              let data = json["data"] as? [String: Any],
              let list = data["lrclist"] as? [[String: Any]] else { return nil }

        var out: [LyricLine] = []
        for item in list {
            let text = LyricsCleaning.cleanLine(item["lineLyric"] as? String ?? "")
            if text.isEmpty { continue }
            guard let timeMs = parseTimeMs(item["time"]) else { continue }
            out.append(LyricLine(timeMs: timeMs, text: text))
        }

        guard out.count >= 3 else { return nil }
        return out.sorted { $0.timeMs < $1.timeMs }
    }


    static func parseTimeMs(_ value: Any?) -> Int? {
        let seconds: Double?
        switch value {
        case let d as Double: seconds = d
        case let i as Int: seconds = Double(i)
        case let s as String: seconds = Double(s.trimmingCharacters(in: .whitespacesAndNewlines))
        case let n as NSNumber: seconds = n.doubleValue
        default: seconds = nil
        }
        guard let seconds, seconds >= 0, seconds.isFinite else { return nil }
        return Int((seconds * 1000).rounded())
    }
}
