import XCTest
import Foundation
import JZCore
import JZDomain
@testable import JZNetwork

private actor GenreHTTPStub: HTTPTransport {
    private var responses: [String: HTTPResponse]
    private(set) var requests: [HTTPRequest] = []

    init(_ responses: [String: HTTPResponse]) {
        self.responses = responses
    }

    func send(_ request: HTTPRequest, before deadline: Deadline) async throws(AppFailure) -> HTTPResponse {
        requests.append(request)
        guard let response = responses[request.url.absoluteString] else {
            throw AppFailure.noSource
        }
        return response
    }

    func requestCount() -> Int { requests.count }
}

private final class GenreTestDiagnostics: DiagnosticsPort, @unchecked Sendable {
    private(set) var events: [String] = []
    func record(_ event: String, level: DiagnosticLevel) { events.append(event) }
}

final class GenreLookupAdaptersTests: XCTestCase {
    private let seed = GenreLookupSeed(title: "晴天", artists: ["周杰伦"], album: "叶惠美",
                                       duration: 269)

    private func jsonData(_ object: Any) -> Data {
        do {
            return try JSONSerialization.data(withJSONObject: object)
        } catch {
            XCTFail("fixture 编码失败：\(error)")
            return Data()
        }
    }

    func testITunesParseMatchesIdentityAndMapsLocalizedGenreAndYear() {
        let body = jsonData([
            "resultCount": 2,
            "results": [
                ["trackName": "晴天", "artistName": "翻唱歌手", "collectionName": "翻唱合集",
                 "primaryGenreName": "Pop", "releaseDate": "2020/01/01 00:00:00",
                 "trackTimeMillis": 269000],
                ["trackName": "晴天", "artistName": "周杰倫", "collectionName": "葉惠美",
                 "primaryGenreName": "華語流行樂", "releaseDate": "2003/7/31 7:00:00",
                 "trackTimeMillis": 269000],
            ],
        ])
        let result = ITunesGenreLookup.parse(body, seed: seed)
        XCTAssertEqual(result?.tags, ["华语流行"])
        XCTAssertEqual(result?.releaseYear, 2003)
        XCTAssertEqual(result?.source, .itunes)
        XCTAssertEqual(GenreVocabulary.decadeName(for: result?.releaseYear ?? 0), "2000年代")
    }

    func testITunesParseDropsNonMatchingAndUnknownGenre() {
        let other = jsonData([
            "resultCount": 1,
            "results": [["trackName": "晴天", "artistName": "别的歌手", "collectionName": "别的专辑",
                         "primaryGenreName": "Pop", "trackTimeMillis": 269000]],
        ])
        XCTAssertNil(ITunesGenreLookup.parse(other, seed: seed), "不同歌手/录音不得采用")

        let unknown = jsonData([
            "resultCount": 1,
            "results": [["trackName": "晴天", "artistName": "周杰倫", "collectionName": "葉惠美",
                         "primaryGenreName": "SomeMadeUpGenre", "trackTimeMillis": 269000]],
        ])
        XCTAssertNil(ITunesGenreLookup.parse(unknown, seed: seed), "未知流派且无年份 → 不采用")
    }

    func testITunesLookupSendsExpectedRequestAndReturnsResult() async {
        let body = jsonData([
            "resultCount": 1,
            "results": [["trackName": "晴天", "artistName": "周杰倫", "collectionName": "葉惠美",
                         "primaryGenreName": "華語流行樂", "releaseDate": "2003/7/31 7:00:00",
                         "trackTimeMillis": 269000]],
        ])
        let term = "周杰伦 晴天"
        let url = ITunesGenreLookup.searchURL(term: term, country: GenrePolicies.iTunesStorefront)
        let transport = GenreHTTPStub([url?.absoluteString ?? "": HTTPResponse(status: 200, body: body)])
        let diagnostics = GenreTestDiagnostics()
        let lookup = ITunesGenreLookup(transport: transport, diagnostics: diagnostics)
        let result = await lookup.lookup(seed)
        XCTAssertEqual(result?.tags, ["华语流行"])
        XCTAssertEqual(result?.releaseYear, 2003)
        let count = await transport.requestCount()
        XCTAssertEqual(count, 1)
        let requests = await transport.requests
        let query = requests.first?.url.absoluteString ?? ""
        XCTAssertTrue(query.contains("entity=song"))
        XCTAssertTrue(query.contains("country=TW"))
    }

    func testITunesHTTPFailureReturnsNilWithoutRetry() async {
        let url = ITunesGenreLookup.searchURL(term: "周杰伦 晴天", country: GenrePolicies.iTunesStorefront)
        let transport = GenreHTTPStub([url?.absoluteString ?? "": HTTPResponse(status: 429, body: Data())])
        let lookup = ITunesGenreLookup(transport: transport, diagnostics: GenreTestDiagnostics())
        let result = await lookup.lookup(seed)
        XCTAssertNil(result)
        let count = await transport.requestCount()
        XCTAssertEqual(count, 1, "429 立即停，不重试")
    }

    func testLastFMWithoutKeyMakesNoRequest() async {
        let transport = GenreHTTPStub([:])
        let lookup = LastFMGenreLookup(transport: transport, diagnostics: GenreTestDiagnostics(),
                                       apiKey: "  ")
        XCTAssertFalse(lookup.isEnabled)
        let result = await lookup.lookup(seed)
        XCTAssertNil(result)
        let count = await transport.requestCount()
        XCTAssertEqual(count, 0, "没有 key 时不发任何请求")
    }

    func testLastFMParsesTopTagsAndNormalizesToControlledVocabulary() async {
        let body = jsonData([
            "toptags": ["tag": [
                ["name": "mandopop", "count": 100],
                ["name": "chinese", "count": 80],
                ["name": "piano", "count": 60],
                ["name": "happy", "count": 40],
                ["name": "nonsense-tag", "count": 5],
            ]],
        ])
        let url = LastFMGenreLookup.tagsURL(title: "晴天", artist: "周杰伦", apiKey: "test-key")
        let transport = GenreHTTPStub([url?.absoluteString ?? "": HTTPResponse(status: 200, body: body)])
        let lookup = LastFMGenreLookup(transport: transport, diagnostics: GenreTestDiagnostics(),
                                       apiKey: "test-key")
        XCTAssertTrue(lookup.isEnabled)
        let result = await lookup.lookup(seed)
        XCTAssertEqual(result?.source, .lastFM)
        XCTAssertEqual(GenreVocabulary.normalize(result?.tags ?? []),
                       ["华语流行", "华语", "钢琴", "快乐"])
        let requests = await transport.requests
        let query = requests.first?.url.absoluteString ?? ""
        XCTAssertTrue(query.contains("method=track.gettoptags"))
        XCTAssertTrue(query.contains("api_key=test-key"))
    }

    func testLastFMParseDropsUnknownTagsAndHonorsCandidateLimit() {
        let tags = (0..<20).map { "tag\($0)" }
        let body = jsonData(["toptags": ["tag": tags.map { ["name": $0] }]])
        let parsed = LastFMGenreLookup.parse(body)
        XCTAssertEqual(parsed.count, GenrePolicies.lastFMCandidateTagCount)
        XCTAssertTrue(parsed.allSatisfy { GenreVocabulary.normalize([$0]).isEmpty })
    }
}
