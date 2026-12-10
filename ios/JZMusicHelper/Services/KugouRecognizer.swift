import CryptoKit
import Foundation











enum KugouRecognizer {

    static let salt = "LnT6xpN3khm36zse0QzvmgTZ3waWdRSA"
    private static let endpoint = "https://gateway.kugou.com/fingerprint.service/v1/music_trackid_mulit"
    private static let userAgent = "KuGou/11490 (Android)"
    private static let appid = "3116"
    private static let clientver = "11070"

    enum Failure: LocalizedError {
        case audioTooShort
        case badResponse(String)

        var errorDescription: String? {
            switch self {
            case .audioTooShort: return "录音太短（至少 1 秒）"
            case .badResponse(let code): return "识曲服务返回 \(code)"
            }
        }
    }


    static func recognize(pcm: Data, timeout: TimeInterval = 25) async throws -> [RecognizeCandidate] {
        guard pcm.count >= 8_000 * 2 else { throw Failure.audioTooShort }

        let now = Int(Date().timeIntervalSince1970 * 1000)
        let mid = Digest.md5Hex("\(now)")


        var params: [(String, String)] = [
            ("fpid", "\(now)"),
            ("area_code", "1"),
            ("include_unpublish", "1"),
            ("useid", "0"),
            ("multi_result", "1"),
            ("dfid", "-"),
            ("mid", mid),
            ("uuid", "-"),
            ("appid", appid),
            ("clientver", clientver),
            ("clienttime", "\(now / 1000)"),
        ]
        params.sort { $0.0 < $1.0 }

        let joined = params.map { "\($0.0)=\($0.1)" }.joined()
        let signature = signature(paramsString: joined, body: pcm)
        let query = params.map { "\($0.0)=\(APIClient.encode($0.1))" }.joined(separator: "&")
            + "&signature=\(signature)"

        let text = try await APIClient.shared.postBytes(
            "\(endpoint)?\(query)",
            body: pcm,
            contentType: "application/octet-stream",
            headers: ["User-Agent": userAgent, "mid": mid, "dfid": "-"],
            timeout: timeout)

        return try parse(text)
    }


    static func signature(paramsString: String, body: Data) -> String {
        var combined = Data(salt.utf8)
        combined.append(Data(paramsString.utf8))
        combined.append(body)
        combined.append(Data(salt.utf8))
        return Insecure.MD5.hash(data: combined).map { String(format: "%02x", $0) }.joined()
    }



    static func parse(_ text: String) throws -> [RecognizeCandidate] {
        guard let data = text.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw Failure.badResponse("不是 JSON")
        }
        let code = (root["error_code"] as? Int) ?? -1
        let items = (root["data"] as? [[String: Any]]) ?? []
        if items.isEmpty {

            if code != 0 { throw Failure.badResponse("error_code=\(code)") }
            return []
        }

        var out: [RecognizeCandidate] = []
        for item in items {
            let title = (item["songname"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            if title.isEmpty { continue }
            let artist = (item["singername"] as? String ?? "").trimmingCharacters(in: .whitespaces)
            let albums = item["album"] as? [[String: Any]]
            let album = (albums?.first?["albumname"] as? String ?? "")
                .trimmingCharacters(in: .whitespaces)
            if out.contains(where: { $0.title == title && $0.artist == artist }) { continue }


            let durMs = [item["timelength_320"], item["timelength_128"],
                         item["timelength_high"], item["timelength_other"]]
                .compactMap { $0 as? Int }
                .first { $0 > 0 } ?? 0
            out.append(RecognizeCandidate(
                title: title,
                artist: artist,
                album: album,
                durationSec: durMs > 0 ? durMs / 1000 : 0,
                source: RecognizeScore.sourceKugou,
                rank: out.count,
                isOriginal: (item["is_original"] as? Int) ?? 0))
            if out.count >= 5 { break }
        }
        return out
    }
}
