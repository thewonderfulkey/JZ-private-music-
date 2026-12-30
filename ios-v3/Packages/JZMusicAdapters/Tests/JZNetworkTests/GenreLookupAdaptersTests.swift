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
        let outcome = await lookup.lookupOutcome(seed)
        XCTAssertNil(outcome.result)
        XCTAssertTrue(outcome.rateLimited, "429 必须回报限流，后台整批立即停")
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

    // MARK: - T84 四平台公开元数据标签

    private var qqMid: String { "0039MnYb0qxYhV" }

    private func qqSearchBody(mid: String = "0039MnYb0qxYhV") -> Data {
        jsonData(["data": ["song": ["list": [[
            "songname": "晴天", "songmid": mid, "interval": 269,
            "singer": [["name": "周杰伦"]], "albumname": "叶惠美", "albummid": "abc",
        ]]]]])
    }

    private func qqDetailBody(genre: Int = 1, language: Int = 0,
                               time: String = "2003-07-31",
                               artist: String = "周杰伦",
                               title: String = "晴天",
                               album: String = "叶惠美") -> Data {
        jsonData(["code": 0, "data": [[
            "name": title, "interval": 269, "genre": genre, "language": language,
            "time_public": time, "singer": [["name": artist]],
            "album": ["name": album, "time_public": time],
        ]]])
    }

    func testQQLookupSearchThenDetailMapsGenreLanguageAndYear() async {
        let searchURL = SearchEndpoints.qq(keyword: "周杰伦 晴天",
                                          limit: GenrePolicies.platformSearchLimit, page: 1)!
        let detailURL = QQGenreLookup.detailURL(mid: qqMid)!
        let transport = GenreHTTPStub([
            searchURL.absoluteString: HTTPResponse(status: 200, body: qqSearchBody()),
            detailURL.absoluteString: HTTPResponse(status: 200, body: qqDetailBody()),
        ])
        let lookup = QQGenreLookup(transport: transport, diagnostics: GenreTestDiagnostics())
        let result = await lookup.lookup(seed)
        XCTAssertEqual(result?.source, .qq)
        XCTAssertEqual(result?.tags, ["流行", "华语"])
        XCTAssertEqual(result?.releaseYear, 2003)
        let count = await transport.requestCount()
        XCTAssertEqual(count, 2, "先搜索定位再读详情")
    }

    func testQQDetailDropsDifferentRecordingAndUnknownCodes() {
        let other = qqDetailBody(genre: 1, language: 0, artist: "别的歌手",
                                 title: "别的歌", album: "别的专辑")
        XCTAssertNil(QQGenreLookup.parseDetail(other, seed: seed), "不同歌曲/录音不得采用")
        let unknown = qqDetailBody(genre: 999, language: 999, time: "")
        let result = QQGenreLookup.parseDetail(unknown, seed: seed)
        XCTAssertNil(result, "未知代码 + 无年份 → 不采用")
        let genreOnly = qqDetailBody(genre: 36, language: 999, time: "")
        XCTAssertEqual(QQGenreLookup.parseDetail(genreOnly, seed: seed)?.tags, ["摇滚"])
    }

    func testKugouLookupReadsLanguageFromSearchPayload() async {
        let body = jsonData(["status": 1, "data": ["info": [[
            "songname": "晴天", "hash": "HASH1", "singername": "周杰伦",
            "album_name": "叶惠美", "duration": 269,
            "trans_param": ["language": "国语"],
        ]]]])
        let url = SearchEndpoints.kugou(keyword: "周杰伦 晴天",
                                        limit: GenrePolicies.platformSearchLimit, page: 1)!
        let transport = GenreHTTPStub([url.absoluteString: HTTPResponse(status: 200, body: body)])
        let lookup = KugouGenreLookup(transport: transport, diagnostics: GenreTestDiagnostics())
        let result = await lookup.lookup(seed)
        XCTAssertEqual(result?.source, .kugou)
        XCTAssertEqual(result?.tags, ["华语"])
        let count = await transport.requestCount()
        XCTAssertEqual(count, 1)
    }

    func testNeteaseLookupReadsAlbumYearAndTags() async {
        let body = jsonData(["result": ["songs": [[
            "id": 186016, "name": "晴天", "duration": 269000,
            "artists": [["name": "周杰伦"]],
            "album": ["name": "叶惠美", "publishTime": 1_059_580_800_000.0, "tags": ""],
        ]]]])
        let url = SearchEndpoints.netease(keyword: "周杰伦 晴天",
                                          limit: GenrePolicies.platformSearchLimit, page: 1)!
        let transport = GenreHTTPStub([url.absoluteString: HTTPResponse(status: 200, body: body)])
        let lookup = NeteaseGenreLookup(transport: transport, diagnostics: GenreTestDiagnostics())
        let result = await lookup.lookup(seed)
        XCTAssertEqual(result?.source, .netease)
        XCTAssertEqual(result?.releaseYear, 2003)
        XCTAssertEqual(result?.tags, [])
        let count = await transport.requestCount()
        XCTAssertEqual(count, 1)
    }

    func testPlatformLookupsTreat429AsStopWithoutRetry() async {
        let url = SearchEndpoints.qq(keyword: "周杰伦 晴天",
                                     limit: GenrePolicies.platformSearchLimit, page: 1)!
        let transport = GenreHTTPStub([url.absoluteString: HTTPResponse(status: 429, body: Data())])
        let lookup = QQGenreLookup(transport: transport, diagnostics: GenreTestDiagnostics())
        let outcome = await lookup.lookupOutcome(seed)
        XCTAssertNil(outcome.result)
        XCTAssertTrue(outcome.rateLimited, "429 必须回报限流，后台整批立即停")
        let count = await transport.requestCount()
        XCTAssertEqual(count, 1, "429 立即停，不重试")
    }

    func testPlatformLookupsTreat403AsRateLimited() async {
        let url = SearchEndpoints.kugou(keyword: "周杰伦 晴天",
                                        limit: GenrePolicies.platformSearchLimit, page: 1)!
        let transport = GenreHTTPStub([url.absoluteString: HTTPResponse(status: 403, body: Data())])
        let lookup = KugouGenreLookup(transport: transport, diagnostics: GenreTestDiagnostics())
        let outcome = await lookup.lookupOutcome(seed)
        XCTAssertNil(outcome.result)
        XCTAssertTrue(outcome.rateLimited, "403 同属限流红线")
        let count = await transport.requestCount()
        XCTAssertEqual(count, 1, "403 立即停，不重试")
    }
}
