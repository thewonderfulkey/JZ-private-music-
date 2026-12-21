import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import JZCore
import JZDomain

public struct URLSessionHTTPClient: HTTPTransport {
    private let session: URLSession

    /// 默认用无 HTTP 缓存的会话：发现页日缓存/图片缓存是唯一缓存来源。
    /// URLSession 默认 URLCache 会把接口响应与图片留在 `Library/Caches/<bundle>/Cache.db`，
    /// 在「无本地日缓存 + 断网」或「跨天重取」时回放旧响应（真机走查实测），形成第二真值源。
    /// 即使调用方注入自定义 session，`send` 也强制 `reloadIgnoringLocalCacheData` 不让缓存参与。
    public init(session: URLSession? = nil) {
        if let session {
            self.session = session
            return
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        self.session = URLSession(configuration: configuration)
    }

    public func send(_ request: HTTPRequest, before deadline: Deadline) async throws(AppFailure) -> HTTPResponse {
        try deadline.check()
        let remaining = deadline.remaining.timeInterval
        guard remaining > 0 else { throw AppFailure.timeout }
        var urlRequest = URLRequest(url: request.url)
        urlRequest.httpMethod = request.method.rawValue
        urlRequest.allHTTPHeaderFields = request.headers
        urlRequest.httpBody = request.body
        urlRequest.timeoutInterval = remaining
        urlRequest.cachePolicy = .reloadIgnoringLocalCacheData
        do {
            let (data, response) = try await session.data(for: urlRequest)
            guard let http = response as? HTTPURLResponse else {
                throw AppFailure.unknown("http-response-unavailable")
            }
            // `http.url` 是跟随重定向后的最终 URL（短链展开用它；调用方仍须做 host 白名单校验）。
            return HTTPResponse(status: http.statusCode, headers: Self.headers(from: http),
                                body: data, finalURL: http.url)
        } catch let failure as AppFailure {
            throw failure
        } catch let error as URLError {
            throw Self.failure(from: error)
        } catch {
            throw AppFailure.unknown("urlsession")
        }
    }

    private static func headers(from response: HTTPURLResponse) -> [String: String] {
        var mapped: [String: String] = [:]
        for (key, value) in response.allHeaderFields {
            guard let name = key as? String, let text = value as? String else { continue }
            mapped[name] = text
        }
        return mapped
    }

    private static func failure(from error: URLError) -> AppFailure {
        switch error.code {
        case .timedOut:
            return .timeout
        case .notConnectedToInternet, .networkConnectionLost:
            return .offline
        case .cancelled:
            return .cancelled
        default:
            return .unknown("urlerror-\(error.code.rawValue)")
        }
    }
}
