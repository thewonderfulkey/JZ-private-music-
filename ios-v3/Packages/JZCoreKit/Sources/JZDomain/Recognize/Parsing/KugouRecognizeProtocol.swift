import Foundation
import JZCore

/// 酷狗识曲请求：签名后的 URL + 请求头（body 是裸 PCM，由适配器随 `HTTPRequest` 发送）。
public struct KugouRecognizeRequest: Sendable, Equatable {
    public let url: URL?
    public let headers: [String: String]

    public init(url: URL?, headers: [String: String]) {
        self.url = url
        self.headers = headers
    }
}

/// 酷狗指纹识曲协议（纯逻辑，Linux 可测；不联网）：
/// - 签名 = `md5(salt + joinedParams + body + salt)`（与旧版 `KugouRecognizer` 逐字节一致）；
/// - 参数按 key 升序，query 按 key 排序编码后追加 `&signature=`；
/// - 解析保留官方 `data[]` 原序，最多 `RecognizePolicies.candidateLimit` 条，按 title+artist 去重；
/// - `is_original`：1 原唱 / 2 翻唱 / 4 原唱但非该录音室版本 / 其它 → unknown。
public enum KugouRecognizeProtocol {
    public static let endpoint = "https://gateway.kugou.com/fingerprint.service/v1/music_trackid_mulit"
    public static let salt = "LnT6xpN3khm36zse0QzvmgTZ3waWdRSA"
    public static let userAgent = "KuGou/11490 (Android)"
    public static let appid = "3116"
    public static let clientver = "11070"

    /// `md5(salt + paramsString + body + salt)`。
    public static func signature(paramsString: String, body: Data) -> String {
        var combined = Array(salt.utf8)
        combined.append(contentsOf: paramsString.utf8)
        combined.append(contentsOf: body)
        combined.append(contentsOf: salt.utf8)
        return Digest.md5Hex(combined)
    }

    /// 官方参数表（按 key 升序；`clienttime = now / 1000`、`fpid = now`、`mid = md5(now)`）。
    public static func orderedParams(nowMillis: Int) -> [(key: String, value: String)] {
        let mid = Digest.md5Hex("\(nowMillis)")
        let pairs: [(String, String)] = [
            ("area_code", "1"),
            ("appid", appid),
            ("clienttime", "\(nowMillis / 1000)"),
            ("clientver", clientver),
            ("dfid", "-"),
            ("fpid", "\(nowMillis)"),
            ("include_unpublish", "1"),
            ("mid", mid),
            ("multi_result", "1"),
            ("useid", "0"),
            ("uuid", "-"),
        ]
        return pairs.sorted { $0.0 < $1.0 }.map { (key: $0.0, value: $0.1) }
    }

    /// 参与签名的参数串：`key=value` 按 key 升序无分隔符拼接。
    public static func paramsString(nowMillis: Int) -> String {
        orderedParams(nowMillis: nowMillis).map { "\($0.key)=\($0.value)" }.joined()
    }

    public static func makeRequest(pcm: Data, nowMillis: Int) -> KugouRecognizeRequest {
        let params = orderedParams(nowMillis: nowMillis)
        let joined = params.map { "\($0.key)=\($0.value)" }.joined()
        let signed = signature(paramsString: joined, body: pcm)
        let query = params.map { "\($0.key)=\(RecognizeParsingSupport.percentEncode($0.value))" }
            .joined(separator: "&") + "&signature=\(signed)"
        let mid = params.first { $0.key == "mid" }?.value ?? ""
        return KugouRecognizeRequest(
            url: URL(string: "\(endpoint)?\(query)"),
            headers: ["User-Agent": userAgent, "mid": mid, "dfid": "-"])
    }

    /// 解析响应：空 `data` 且 `error_code != 0` → 失败；空 `data` 且 `error_code == 0` → `[]`；
    /// 有 `data` 时保留原序解析（跳过空歌名、按 title+artist 去重、最多 5 条）。
    public static func parse(_ data: Data) -> Result<[RecognizeCandidate], AppFailure> {
        let root: [String: Any]
        do {
            let object = try JSONSerialization.jsonObject(with: data)
            guard let dictionary = object as? [String: Any] else { return .failure(.decodeFailed) }
            root = dictionary
        } catch {
            return .failure(.decodeFailed)
        }

        let code = RecognizeParsingSupport.intValue(root["error_code"]) ?? -1
        let items = root["data"] as? [[String: Any]] ?? []
        if items.isEmpty {
            if code != 0 { return .failure(.unknown("kugou-error-code-\(code)")) }
            return .success([])
        }

        var out: [RecognizeCandidate] = []
        for item in items {
            let title = (item["songname"] as? String ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if title.isEmpty { continue }
            let singerRaw = (item["singername"] as? String ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let artists = singerRaw.split(separator: "、")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let artistLine = artists.joined(separator: "/")
            if out.contains(where: { $0.title == title && $0.artistLine == artistLine }) { continue }

            let albums = item["album"] as? [[String: Any]]
            let album = (albums?.first?["albumname"] as? String ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let durMs = [
                item["timelength_320"], item["timelength_128"],
                item["timelength_high"], item["timelength_other"],
            ]
            .compactMap { RecognizeParsingSupport.intValue($0) }
            .first { $0 > 0 } ?? 0
            let mark = RecognizeOriginalMark(rawValue: RecognizeParsingSupport.intValue(item["is_original"]) ?? 0)
                ?? .unknown
            out.append(RecognizeCandidate(
                title: title,
                artists: artists,
                album: album,
                duration: durMs > 0 ? Double(durMs) / 1000 : 0,
                channel: .kugou,
                rank: out.count,
                originalMark: mark))
            if out.count >= RecognizePolicies.candidateLimit { break }
        }
        return .success(out)
    }
}
