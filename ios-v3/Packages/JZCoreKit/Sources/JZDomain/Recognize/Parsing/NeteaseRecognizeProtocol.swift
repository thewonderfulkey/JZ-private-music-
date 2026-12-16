import Foundation
import JZCore

/// 网易 afp 指纹识曲协议（纯逻辑，Linux 可测；不联网）：
/// - 表单：sessionId / algorithmCode=shazam_v2 / duration / rawdata=fingerprint / times=2 / decrypt=1；
/// - POST + Chrome UA + `Origin: chrome-extension://…` + `application/x-www-form-urlencoded; charset=UTF-8`；
/// - 解析：`code == 200`；`data.noMatchReason` 非空且 != "0" → `[]`；`data.result[].song.*`；
///   保留原序、最多 5 条、按 title+artistLine 去重；平台没有原唱证据 → mark 恒 `unknown`。
public enum NeteaseRecognizeProtocol {
    public static let endpoint = "https://interface.music.163.com/api/music/audio/match"
    public static let sessionID = "441df692-afea-4a54-8aff-f5f20fd34f12"
    public static let chromeUserAgent = "Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 "
        + "(KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36"
    public static let origin = "chrome-extension://pgphbbekcgpfaekhcbjamjjkegcclhhd"

    public static func formBody(fingerprint: String, seconds: Int) -> String {
        let pairs: [(String, String)] = [
            ("sessionId", sessionID),
            ("algorithmCode", "shazam_v2"),
            ("duration", "\(seconds)"),
            ("rawdata", fingerprint),
            ("times", "2"),
            ("decrypt", "1"),
        ]
        return pairs.map { "\($0.0)=\(RecognizeParsingSupport.percentEncode($0.1))" }
            .joined(separator: "&")
    }

    /// 完整 POST 请求（method/url/headers/body 全含，适配器直接 `transport.send`）。
    public static func makeRequest(fingerprint: String) -> HTTPRequest {
        let body = formBody(fingerprint: fingerprint, seconds: RecognizePolicies.fingerprintWindowSeconds)
        let url = URL(string: endpoint) ?? URL(fileURLWithPath: "/")
        return HTTPRequest(
            method: .post,
            url: url,
            headers: [
                "User-Agent": chromeUserAgent,
                "Accept": "application/json",
                "Origin": origin,
                "Content-Type": "application/x-www-form-urlencoded; charset=UTF-8",
            ],
            body: Data(body.utf8))
    }

    public static func parse(_ data: Data) -> Result<[RecognizeCandidate], AppFailure> {
        let root: [String: Any]
        do {
            let object = try JSONSerialization.jsonObject(with: data)
            guard let dictionary = object as? [String: Any] else { return .failure(.decodeFailed) }
            root = dictionary
        } catch {
            return .failure(.decodeFailed)
        }

        let code = RecognizeParsingSupport.intValue(root["code"]) ?? -1
        guard code == 200 else { return .failure(.unknown("netease-code-\(code)")) }
        guard let payload = root["data"] as? [String: Any] else { return .success([]) }
        let reason = RecognizeParsingSupport.stringValue(payload["noMatchReason"])
        if !reason.isEmpty, reason != "0" { return .success([]) }

        let results = payload["result"] as? [[String: Any]] ?? []
        var out: [RecognizeCandidate] = []
        for item in results {
            guard let song = item["song"] as? [String: Any] else { continue }
            let title = (song["name"] as? String ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if title.isEmpty { continue }
            let artists = (song["artists"] as? [[String: Any]] ?? [])
                .compactMap { ($0["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let artistLine = artists.joined(separator: "/")
            if out.contains(where: { $0.title == title && $0.artistLine == artistLine }) { continue }

            let album = ((song["album"] as? [String: Any])?["name"] as? String ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let durMs = RecognizeParsingSupport.intValue(song["duration"]) ?? 0
            out.append(RecognizeCandidate(
                title: title,
                artists: artists,
                album: album,
                duration: durMs > 0 ? Double(durMs) / 1000 : 0,
                channel: .netease,
                rank: out.count,
                originalMark: .unknown))
            if out.count >= RecognizePolicies.candidateLimit { break }
        }
        return .success(out)
    }
}
