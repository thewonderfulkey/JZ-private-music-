import Foundation
import JZCore

public enum HTTPMethod: String, Sendable, Equatable {
    case get = "GET"
    case post = "POST"
}

public struct HTTPRequest: Sendable, Equatable {
    public let method: HTTPMethod
    public let url: URL
    public let headers: [String: String]
    public let body: Data?

    public init(method: HTTPMethod, url: URL, headers: [String: String] = [:], body: Data? = nil) {
        self.method = method
        self.url = url
        self.headers = headers
        self.body = body
    }
}

public struct HTTPResponse: Sendable, Equatable {
    public let status: Int
    public let headers: [String: String]
    public let body: Data

    public init(status: Int, headers: [String: String] = [:], body: Data) {
        self.status = status
        self.headers = headers
        self.body = body
    }

    public var isSuccess: Bool {
        (200..<300).contains(status)
    }
}

public protocol HTTPTransport: Sendable {
    func send(_ request: HTTPRequest, before deadline: Deadline) async throws(AppFailure) -> HTTPResponse
}

public protocol FileStore: Sendable {
    func read(at path: String) async throws(AppFailure) -> Data
    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure)
    func remove(at path: String) async throws(AppFailure)
}

public enum DiagnosticLevel: String, Sendable, Codable, Equatable, CaseIterable {
    case info
    case warning
    case error
}

public protocol DiagnosticsPort: Sendable {
    func record(_ event: String, level: DiagnosticLevel)
}

public protocol AudioPlayerPort: Sendable {
    func load(_ url: URL) async throws(AppFailure)
    func play() async
    func pause() async
    func stop() async
}
