import Foundation
import JZCore
import JZDomain

enum SearchHTTP {
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 16_6 like Mac OS X) "
        + "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1"
    static let accept = "application/json, text/javascript, */*; q=0.01"

    static func headers(referer: String) -> [String: String] {
        ["User-Agent": userAgent, "Accept": accept, "Referer": referer]
    }
}

enum SearchAdapterRunner {
    typealias Parser = @Sendable (Data) -> Result<[SearchCandidate], AppFailure>

    static func run(platform: MusicPlatform, request: SearchRequest,
                    deadline: Deadline, transport: any HTTPTransport,
                    url: URL?, headers: [String: String],
                    parse: Parser, failureLabel: String) async -> PlatformSearchResult {
        let started = ContinuousClock().now
        func result(_ candidates: [SearchCandidate], _ failure: AppFailure?) -> PlatformSearchResult {
            PlatformSearchResult(platform: platform, candidates: candidates, failure: failure,
                                 elapsed: started.duration(to: ContinuousClock().now))
        }
        guard let url else { return result([], .unknown(failureLabel + "-url")) }
        let httpRequest = HTTPRequest(method: .get, url: url, headers: headers)
        do {
            let response = try await transport.send(httpRequest, before: deadline)
            guard response.isSuccess else { return result([], .httpStatus(response.status)) }
            switch parse(response.body) {
            case .success(let candidates):
                return result(candidates, nil)
            case .failure(let failure):
                return result([], failure)
            }
        } catch let failure as AppFailure {
            return result([], failure)
        } catch {
            return result([], .unknown(failureLabel))
        }
    }
}

public struct QQSearchAdapter: SearchAdapting {
    public let platform: MusicPlatform = .qq
    public let capabilities = PlatformCapabilities()
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func search(_ request: SearchRequest, before deadline: Deadline) async -> PlatformSearchResult {
        await SearchAdapterRunner.run(
            platform: .qq, request: request, deadline: deadline, transport: transport,
            url: SearchEndpoints.qq(keyword: request.text, limit: request.limit, page: request.page),
            headers: SearchHTTP.headers(referer: "https://y.qq.com/"),
            parse: QQSearchParser.parse, failureLabel: "qq-search")
    }
}

public struct NeteaseSearchAdapter: SearchAdapting {
    public let platform: MusicPlatform = .netease
    public let capabilities = PlatformCapabilities()
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func search(_ request: SearchRequest, before deadline: Deadline) async -> PlatformSearchResult {
        await SearchAdapterRunner.run(
            platform: .netease, request: request, deadline: deadline, transport: transport,
            url: SearchEndpoints.netease(keyword: request.text, limit: request.limit, page: request.page),
            headers: SearchHTTP.headers(referer: "https://music.163.com/"),
            parse: NeteaseSearchParser.parse, failureLabel: "netease-search")
    }
}

public struct KuwoSearchAdapter: SearchAdapting {
    public let platform: MusicPlatform = .kuwo
    public let capabilities = PlatformCapabilities()
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func search(_ request: SearchRequest, before deadline: Deadline) async -> PlatformSearchResult {
        await SearchAdapterRunner.run(
            platform: .kuwo, request: request, deadline: deadline, transport: transport,
            url: SearchEndpoints.kuwo(keyword: request.text, limit: request.limit, page: request.page),
            headers: SearchHTTP.headers(referer: "https://www.kuwo.cn/"),
            parse: KuwoSearchParser.parse, failureLabel: "kuwo-search")
    }
}

public struct KugouSearchAdapter: SearchAdapting {
    public let platform: MusicPlatform = .kugou
    public let capabilities = PlatformCapabilities()
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public func search(_ request: SearchRequest, before deadline: Deadline) async -> PlatformSearchResult {
        await SearchAdapterRunner.run(
            platform: .kugou, request: request, deadline: deadline, transport: transport,
            url: SearchEndpoints.kugou(keyword: request.text, limit: request.limit, page: request.page),
            headers: SearchHTTP.headers(referer: "https://www.kugou.com/"),
            parse: KugouSearchParser.parse, failureLabel: "kugou-search")
    }
}

public struct SearchAdapterRegistry: Sendable {
    public static let order: [MusicPlatform] = [.qq, .netease, .kuwo, .kugou]
    private let transport: any HTTPTransport

    public init(transport: any HTTPTransport) {
        self.transport = transport
    }

    public var all: [any SearchAdapting] {
        [
            QQSearchAdapter(transport: transport),
            NeteaseSearchAdapter(transport: transport),
            KuwoSearchAdapter(transport: transport),
            KugouSearchAdapter(transport: transport),
        ]
    }
}
