import CryptoKit
import Foundation





// 改这里的值 = 改所有引用它的人；确实需要单独一个值的，在调用处标 `// timeout-dup-ok` 并写清原因。
enum NetTimeouts {

    static let standard: TimeInterval = 8

    static let api: TimeInterval = 20

    static let media: TimeInterval = 15

    static let probe: TimeInterval = 4

    static let search: TimeInterval = 3

    static let request: TimeInterval = 15

    static let cover: TimeInterval = 5

    static let sniff: TimeInterval = 5

    static let itunes: TimeInterval = 6

    static let firstPlayable: TimeInterval = 6

    static let backend: TimeInterval = 12
}







final class APIClient {

    static let shared = APIClient()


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




    func getString(_ urlString: String,
                   headers: [String: String] = [:],
                   timeout: TimeInterval = NetTimeouts.request) async throws -> String {
        let data = try await getData(urlString, headers: headers, timeout: timeout)

        if let s = String(data: data, encoding: .utf8) { return s }
        return String(data: data, encoding: .isoLatin1) ?? ""
    }


    func getData(_ urlString: String,
                 headers: [String: String] = [:],
                 timeout: TimeInterval = NetTimeouts.request) async throws -> Data {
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


    func getJSON(_ urlString: String,
                 headers: [String: String] = [:],
                 timeout: TimeInterval = NetTimeouts.request) async throws -> [String: Any] {
        let text = try await getString(urlString, headers: headers, timeout: timeout)
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw APIError.notJSON
        }
        return obj
    }


    func getJSONArray(_ urlString: String,
                      headers: [String: String] = [:],
                      timeout: TimeInterval = NetTimeouts.request) async throws -> [Any] {
        let text = try await getString(urlString, headers: headers, timeout: timeout)
        guard let data = text.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [Any] else {
            throw APIError.notJSON
        }
        return arr
    }




    func postString(_ urlString: String,
                    body: String,
                    contentType: String = "application/json; charset=utf-8",
                    headers: [String: String] = [:],
                    timeout: TimeInterval = NetTimeouts.request) async throws -> String {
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


    func postJSON(_ urlString: String,
                  body: String,
                  contentType: String = "application/json; charset=utf-8",
                  headers: [String: String] = [:],
                  timeout: TimeInterval = NetTimeouts.request) async throws -> [String: Any] {
        let text = try await postString(urlString, body: body, contentType: contentType,
                                        headers: headers, timeout: timeout)
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw APIError.notJSON
        }
        return obj
    }


    func postBytes(_ urlString: String,
                   body: Data,
                   contentType: String,
                   headers: [String: String] = [:],
                   timeout: TimeInterval = NetTimeouts.api) async throws -> String {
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



extension Dictionary where Key == String {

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


enum Digest {

    static func md5Hex(_ s: String) -> String {
        Insecure.MD5.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
