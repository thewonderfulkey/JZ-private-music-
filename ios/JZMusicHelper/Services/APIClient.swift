import CryptoKit
import Foundation

// MARK: - 网络超时（全仓库唯一一份）
//
// 一套引擎闸 R4：同一个超时数值不许在 2 个以上文件里各写一遍。
// 2026-12-10 盘点：8 秒被抄了 7 遍（6 个文件），20 秒 3 遍、15 秒 3 遍、4 秒 2 遍、3 秒 2 遍。
// 改这里的值 = 改所有引用它的人；确实需要单独一个值的，在调用处标 `// timeout-dup-ok` 并写清原因。
enum NetTimeouts {
    /// 普通 GET：歌词、发现、下载完整性、播放缓存预取（原先 7 处各写 8 秒）
    static let standard: TimeInterval = 8
    /// 主 API 会话 / 播放缓存的整体请求（原先 3 处各写 20 秒）
    static let api: TimeInterval = 20
    /// 封面 / 歌单导入 / 源适配器握手（原先 3 处各写 15 秒）
    static let media: TimeInterval = 15
    /// 探测类 HEAD（原先 2 处各写 4 秒）
    static let probe: TimeInterval = 4
    /// 搜索类接口（原先 2 处各写 3 秒）
    static let search: TimeInterval = 3
}

// MARK: - 统一 HTTP 客户端
//
// 与 Android `ApiClient.kt` 同口径：移动 UA + 默认 Referer + Accept，每类调用可覆盖超时。
// Android 用 OkHttp 的 hostnameVerifier 给 `mobilecdn.kugou.com` 开过一个洞（该域名证书不匹配）；
// iOS 这边**不开 ATS 例外**——酷狗搜索已改用 `mobiles.kugou.com`（证书正常），
// 所以这个洞不需要带过来（见 docs/ios/IOS-NETWORK.md §3.3）。
final class APIClient {

    static let shared = APIClient()

    /// 移动端浏览器 UA（多个源会校验，如酷我防盗链）
    static let mobileUA = "Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) "
        + "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1"

    static let acceptJSON = "application/json, text/javascript, */*; q=0.01"

    private let session: URLSession

    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = NetTimeouts.api
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: cfg)
    }

    // MARK: 请求

    /// GET 原始文本（内部做 UA / Accept / Referer 补全）
    func getString(_ urlString: String,
                   headers: [String: String] = [:],
                   timeout: TimeInterval = 15) async throws -> String {
        let data = try await getData(urlString, headers: headers, timeout: timeout)
        // 所有接口都带 encoding=utf8（酷我 r.s 亦然），UTF-8 失败时按 Latin1 兜底以便看清乱码而不是拿空串
        if let s = String(data: data, encoding: .utf8) { return s }
        return String(data: data, encoding: .isoLatin1) ?? ""
    }

    /// GET 原始字节
    func getData(_ urlString: String,
                 headers: [String: String] = [:],
                 timeout: TimeInterval = 15) async throws -> Data {
        guard let url = URL(string: urlString) else {
            throw APIError.invalidURL(urlString)
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        request.httpMethod = "GET"
        request.setValue(APIClient.mobileUA, forHTTPHeaderField: "User-Agent")
        request.setValue(APIClient.acceptJSON, forHTTPHeaderField: "Accept")
        request.setValue("https://music.qq.com/", forHTTPHeaderField: "Referer")
        for (k, v) in headers {
            request.setValue(v, forHTTPHeaderField: k)
        }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.httpStatus(http.statusCode)
        }
        return data
    }

    /// GET → JSON 对象
    func getJSON(_ urlString: String,
                 headers: [String: String] = [:],
                 timeout: TimeInterval = 15) async throws -> [String: Any] {
        let text = try await getString(urlString, headers: headers, timeout: timeout)
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw APIError.notJSON
        }
        return obj
    }

    /// GET → JSON 数组
    func getJSONArray(_ urlString: String,
                      headers: [String: String] = [:],
                      timeout: TimeInterval = 15) async throws -> [Any] {
        let text = try await getString(urlString, headers: headers, timeout: timeout)
        guard let data = text.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [Any] else {
            throw APIError.notJSON
        }
        return arr
    }

    // MARK: POST

    /// POST 文本体（酷狗设备注册、QQ musicu.fcg 都是 POST）
    func postString(_ urlString: String,
                    body: String,
                    contentType: String = "application/json; charset=utf-8",
                    headers: [String: String] = [:],
                    timeout: TimeInterval = 15) async throws -> String {
        guard let url = URL(string: urlString) else { throw APIError.invalidURL(urlString) }
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        request.httpMethod = "POST"
        request.httpBody = Data(body.utf8)
        request.setValue(APIClient.mobileUA, forHTTPHeaderField: "User-Agent")
        request.setValue(APIClient.acceptJSON, forHTTPHeaderField: "Accept")
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        for (k, v) in headers { request.setValue(v, forHTTPHeaderField: k) }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw APIError.httpStatus(http.statusCode) }
        if let s = String(data: data, encoding: .utf8) { return s }
        return String(data: data, encoding: .isoLatin1) ?? ""
    }

    /// POST → JSON
    func postJSON(_ urlString: String,
                  body: String,
                  contentType: String = "application/json; charset=utf-8",
                  headers: [String: String] = [:],
                  timeout: TimeInterval = 15) async throws -> [String: Any] {
        let text = try await postString(urlString, body: body, contentType: contentType,
                                        headers: headers, timeout: timeout)
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw APIError.notJSON
        }
        return obj
    }

    /// POST 二进制体（酷狗识曲：裸 PCM 要参与签名，不能用字符串体）
    func postBytes(_ urlString: String,
                   body: Data,
                   contentType: String,
                   headers: [String: String] = [:],
                   timeout: TimeInterval = 20) async throws -> String {
        guard let url = URL(string: urlString) else { throw APIError.invalidURL(urlString) }
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue(APIClient.mobileUA, forHTTPHeaderField: "User-Agent")
        request.setValue(APIClient.acceptJSON, forHTTPHeaderField: "Accept")
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        for (k, v) in headers { request.setValue(v, forHTTPHeaderField: k) }
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else { throw APIError.httpStatus(http.statusCode) }
        if let s = String(data: data, encoding: .utf8) { return s }
        return String(data: data, encoding: .isoLatin1) ?? ""
    }

    // MARK: 编码

    /// 与 Android `urlEncode` 等价：百分号编码，空格 → %20（不用 `+`）
    /// 只保留 ASCII 字母数字与 `-._~`，中文/全角一律编码（CharacterSet.alphanumerics 会把汉字当字母放过，不能用）
    ///
    /// r126：旧实现 `?? s` 是**危险兜底**——万一编码失败就把未编码原文塞进 URL，
    /// `URL(string:)` 解析失败后整个请求变成"0 条"，日志里完全看不出是编码问题。
    /// 现在退化为逐字节百分号编码，保证返回的一定是合法 ASCII 查询串。
    static func encode(_ s: String) -> String {
        let allowed = CharacterSet(charactersIn:
            "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        if let out = s.addingPercentEncoding(withAllowedCharacters: allowed) { return out }
        var out = ""
        for b in s.utf8 {
            let plain = (b >= 48 && b <= 57) || (b >= 65 && b <= 90) || (b >= 97 && b <= 122)
                || b == 45 || b == 46 || b == 95 || b == 126
            if plain { out.append(Character(UnicodeScalar(b))) }
            else { out.append(String(format: "%%%02X", b)) }
        }
        return out
    }
}

// MARK: - 错误

enum APIError: LocalizedError, Equatable {
    case invalidURL(String)
    case invalidResponse
    case httpStatus(Int)
    case notJSON
    case parse(String)
    case timeout

    var errorDescription: String? {
        switch self {
        case .invalidURL(let u): return "无效 URL: \(u)"
        case .invalidResponse: return "无效响应"
        case .httpStatus(let c): return "HTTP \(c)"
        case .notJSON: return "响应不是 JSON"
        case .parse(let m): return "解析失败: \(m)"
        case .timeout: return "超时"
        }
    }
}

// MARK: - 超时包装

/// 与 Kotlin `withTimeoutOrNull` 等价：到点返回 nil（不抛错），底层任务被取消。
func withTimeoutOrNil<T: Sendable>(_ seconds: TimeInterval,
                                   _ op: @escaping @Sendable () async throws -> T) async -> T? {
    await withTaskGroup(of: T?.self) { group in
        group.addTask {
            do { return try await op() } catch { return nil }
        }
        group.addTask {
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            return nil
        }
        let first = await group.next() ?? nil
        group.cancelAll()
        return first
    }
}

/// 带原因的版本：超时抛 `APIError.timeout`，其它错误原样上抛。
/// 下载诊断要用它（弹层里写"超时"还是"解析失败"完全不是一回事）。
func withTimeoutThrowing<T: Sendable>(_ seconds: TimeInterval,
                                     _ op: @escaping @Sendable () async throws -> T) async throws -> T {
    try await withThrowingTaskGroup(of: T.self) { group in
        group.addTask { try await op() }
        group.addTask {
            try await Task.sleep(nanoseconds: UInt64(max(0.05, seconds) * 1_000_000_000))
            throw APIError.timeout
        }
        guard let first = try await group.next() else { throw APIError.timeout }
        group.cancelAll()
        return first
    }
}

// MARK: - JSON 取值小工具

extension Dictionary where Key == String {
    /// 从嵌套字典链中取值：keys 依次下钻，缺任一层返回 nil
    func nested(_ keys: [String]) -> Any? {
        var current: Any? = self
        for k in keys {
            guard let dict = current as? [String: Any], let v = dict[k] else { return nil }
            current = v
        }
        return current
    }

    func string(_ keys: [String]) -> String? {
        guard let v = nested(keys) else { return nil }
        if let s = v as? String { return s }
        if let n = v as? NSNumber { return n.stringValue }
        return nil
    }

    func int(_ keys: [String]) -> Int? {
        guard let v = nested(keys) else { return nil }
        if let i = v as? Int { return i }
        if let d = v as? Double { return Int(d) }
        if let s = v as? String { return Int(s) }
        return nil
    }

    func double(_ keys: [String]) -> Double? {
        guard let v = nested(keys) else { return nil }
        if let d = v as? Double { return d }
        if let i = v as? Int { return Double(i) }
        if let s = v as? String { return Double(s) }
        return nil
    }
}
// MARK: - 摘要

enum Digest {
    /// MD5 十六进制小写（酷狗签名的两处 md5 都用它）
    static func md5Hex(_ s: String) -> String {
        Insecure.MD5.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
