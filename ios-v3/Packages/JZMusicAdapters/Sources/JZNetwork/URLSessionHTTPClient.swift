import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import JZCore
import JZDomain

public struct URLSessionHTTPClient: HTTPTransport {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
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
        do {
            let (data, response) = try await session.data(for: urlRequest)
            guard let http = response as? HTTPURLResponse else {
                throw AppFailure.unknown("http-response-unavailable")
            }
            return HTTPResponse(status: http.statusCode, headers: Self.headers(from: http), body: data)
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
