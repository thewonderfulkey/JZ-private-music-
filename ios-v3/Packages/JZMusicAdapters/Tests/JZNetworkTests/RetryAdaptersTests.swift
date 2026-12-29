import XCTest
import Foundation
import JZCore
import JZDomain
@testable import JZNetwork

private actor RetryScriptedTransport: HTTPTransport {
    enum Step: Sendable {
        case status(Int)
        case failure(AppFailure)
        case response(HTTPResponse)
    }

    private var script: [Step]
    private(set) var requests: [HTTPRequest] = []

    init(_ script: [Step]) {
        self.script = script
    }

    func requestCount() -> Int { requests.count }

    func send(_ request: HTTPRequest, before deadline: Deadline) async throws(AppFailure) -> HTTPResponse {
        requests.append(request)
        guard !script.isEmpty else { throw AppFailure.noSource }
        let step = script.removeFirst()
        switch step {
        case .status(let code):
            return HTTPResponse(status: code, body: Data("{}".utf8))
        case .failure(let failure):
            throw failure
        case .response(let response):
            return response
        }
    }
}

private let retryTestURL = URL(string: "https://retry.example/api")!

private let artistSongsBody = Data("""
{"code":200,"data":{"total":"1","list":[{"rid":1,"name":"歌","artist":"A//B","duration":100}]}}
""".utf8)

final class RetryAdaptersTests: XCTestCase {
    // MARK: - DiscoverAdapterRunner.fetch（T19：歌手页/加载更多/发现页 GET）

    private func fetchDiscover(_ transport: RetryScriptedTransport) async -> Result<Int, AppFailure> {
        await DiscoverAdapterRunner.fetch(
            retryTestURL, headers: [:], transport: transport, label: "retry-test",
            before: Deadline.after(.seconds(20))
        ) { data in
            .success(data.count)
        }
    }

    func testDiscoverRunnerRetries503OnceThenSucceeds() async {
        let transport = RetryScriptedTransport([.status(503), .status(200)])
        let result = await fetchDiscover(transport)
        XCTAssertEqual(result, .success(2), "首次 503 → 第二次 200 交解析器")
        let count = await transport.requestCount()
        XCTAssertEqual(count, 2, "首次 503 自动重试一次")
    }

    func testDiscoverRunnerDoesNotRetry429() async {
        let transport = RetryScriptedTransport([.status(429), .status(200)])
        let result = await fetchDiscover(transport)
        XCTAssertEqual(result, .failure(.httpStatus(429)))
        let count = await transport.requestCount()
        XCTAssertEqual(count, 1, "429 立即停，绝不重试")
    }

    func testDiscoverRunnerRetriesAfterTimeoutThenSucceeds() async {
        let transport = RetryScriptedTransport([.failure(.timeout), .status(200)])
        let result = await fetchDiscover(transport)
        XCTAssertEqual(result, .success(2), "首尝试超时后第二次成功")
        let count = await transport.requestCount()
        XCTAssertEqual(count, 2)
    }

    func testDiscoverRunnerRetriesAtMostOnceOnPersistent503() async {
        let transport = RetryScriptedTransport([.status(503), .status(503), .status(200)])
        let result = await fetchDiscover(transport)
        XCTAssertEqual(result, .failure(.httpStatus(503)))
        let count = await transport.requestCount()
        XCTAssertEqual(count, 2, "总预算内只自动重试一次，不得发起第 3 次")
    }

    // MARK: - SearchAdapterRunner.run

    private func runSearch(_ transport: RetryScriptedTransport) async -> PlatformSearchResult {
        await SearchAdapterRunner.run(
            platform: .qq, request: SearchRequest(text: "花海"),
            deadline: Deadline.after(.seconds(8)), transport: transport,
            url: retryTestURL, headers: [:],
            parse: { _ in .success([]) }, failureLabel: "retry-search"
        )
    }

    func testSearchRunnerRetries503OnceThenSucceeds() async {
        let transport = RetryScriptedTransport([.status(503), .status(200)])
        let result = await runSearch(transport)
        XCTAssertNil(result.failure)
        let count = await transport.requestCount()
        XCTAssertEqual(count, 2, "首次 503 自动重试一次")
    }

    func testSearchRunnerDoesNotRetry429() async {
        let transport = RetryScriptedTransport([.status(429), .status(200)])
        let result = await runSearch(transport)
        XCTAssertEqual(result.failure, .httpStatus(429))
        let count = await transport.requestCount()
        XCTAssertEqual(count, 1, "429 立即停，绝不重试")
    }

    func testSearchRunnerRetriesAfterTimeoutThenSucceeds() async {
        let transport = RetryScriptedTransport([.failure(.timeout), .status(200)])
        let result = await runSearch(transport)
        XCTAssertNil(result.failure)
        let count = await transport.requestCount()
        XCTAssertEqual(count, 2)
    }

    func testSearchRunnerRetriesAtMostOnceOnPersistent503() async {
        let transport = RetryScriptedTransport([.status(503), .status(503), .status(200)])
        let result = await runSearch(transport)
        XCTAssertEqual(result.failure, .httpStatus(503))
        let count = await transport.requestCount()
        XCTAssertEqual(count, 2, "总预算内只自动重试一次")
    }

    // MARK: - StreamAdapterSupport.send

    private func sendStream(_ transport: RetryScriptedTransport) async -> HTTPResponse? {
        let request = HTTPRequest(method: .get, url: retryTestURL)
        return await StreamAdapterSupport.send(request, before: Deadline.after(.seconds(3)),
                                              attemptBudget: TimeBudget.streamAdapterAttempt,
                                              transport: transport)
    }

    func testStreamSupportRetries503OnceThenSucceeds() async {
        let transport = RetryScriptedTransport([.status(503), .status(200)])
        let response = await sendStream(transport)
        XCTAssertEqual(response?.status, 200)
        let count = await transport.requestCount()
        XCTAssertEqual(count, 2, "首次 503 自动重试一次")
    }

    func testStreamSupportDoesNotRetry429() async {
        let transport = RetryScriptedTransport([.status(429), .status(200)])
        let response = await sendStream(transport)
        XCTAssertNil(response)
        let count = await transport.requestCount()
        XCTAssertEqual(count, 1, "429 立即停，绝不重试")
    }

    func testStreamSupportRetriesAfterTimeoutThenSucceeds() async {
        let transport = RetryScriptedTransport([.failure(.timeout), .status(200)])
        let response = await sendStream(transport)
        XCTAssertEqual(response?.status, 200)
        let count = await transport.requestCount()
        XCTAssertEqual(count, 2)
    }

    // MARK: - 歌手页「显示更多」（T40：默认策略 1 次重试；节流闸防连点；429/403 绝不重试）

    private func fetchArtistMore(_ transport: RetryScriptedTransport) async
        -> Result<ArtistSongPage, AppFailure> {
        await DiscoverAdapterRunner.fetch(
            retryTestURL, headers: [:], transport: transport, label: "retry-artist-more",
            before: Deadline.after(TimeBudget.artistMoreRequest),
            policy: RetryPolicies.policy(attemptBudget: TimeBudget.artistMoreAttempt)
        ) { data in
            KuwoArtistParser.parseSongs(data)
        }
    }

    func testArtistMoreRetries503OnceThenSucceeds() async {
        let transport = RetryScriptedTransport([
            .status(503),
            .response(HTTPResponse(status: 200, body: artistSongsBody)),
        ])
        let result = await fetchArtistMore(transport)
        guard case .success(let page) = result else {
            return XCTFail("第二次应成功：\(result)")
        }
        XCTAssertEqual(page.items.count, 1)
        XCTAssertEqual(page.items[0].artists, ["A", "B"], "歌手清洗仍生效")
        let count = await transport.requestCount()
        XCTAssertEqual(count, 2, "一次 503 后自动重试一次成功")
    }

    func testArtistMoreRetriesTimeoutOnceThenSucceeds() async {
        let transport = RetryScriptedTransport([
            .failure(.timeout),
            .response(HTTPResponse(status: 200, body: artistSongsBody)),
        ])
        let result = await fetchArtistMore(transport)
        guard case .success = result else {
            return XCTFail("第二次应成功：\(result)")
        }
        let count = await transport.requestCount()
        XCTAssertEqual(count, 2, "一次超时后自动重试一次成功")
    }

    func testArtistMoreDoesNotRetry429Or403() async {
        for status in [429, 403] {
            let transport = RetryScriptedTransport([
                .status(status),
                .response(HTTPResponse(status: 200, body: artistSongsBody)),
            ])
            let result = await fetchArtistMore(transport)
            XCTAssertEqual(result, .failure(.httpStatus(status)))
            let count = await transport.requestCount()
            XCTAssertEqual(count, 1, "\(status) 立即停，绝不重试")
        }
    }

    func testArtistMoreFailsAfterTwoAttempts() async {
        let transport = RetryScriptedTransport([
            .status(503), .status(503),
            .response(HTTPResponse(status: 200, body: artistSongsBody)),
        ])
        let result = await fetchArtistMore(transport)
        XCTAssertEqual(result, .failure(.httpStatus(503)))
        let count = await transport.requestCount()
        XCTAssertEqual(count, 2, "瞬态重试耗尽（总 2 次）后立即返回失败，不再发第 3 次")
    }

    func testKuwoArtistSongsAdapterUsesDefaultRetryPolicy() async {
        let transport = RetryScriptedTransport([
            .status(503),
            .response(HTTPResponse(status: 200, body: artistSongsBody)),
        ])
        let adapter = KuwoDiscoverAdapter(transport: transport)
        let result = await adapter.artistSongs(artistID: "336", page: 2)
        guard case .success(let page) = result else {
            return XCTFail("第二次应成功：\(result)")
        }
        XCTAssertEqual(page.items.count, 1)
        let count = await transport.requestCount()
        XCTAssertEqual(count, 2, "酷我歌手歌曲走默认策略：瞬态 1 次重试（不再连试 3 次）")
    }

    func testKuwoArtistSongsAdapterDoesNotRetry429() async {
        let transport = RetryScriptedTransport([
            .status(429),
            .response(HTTPResponse(status: 200, body: artistSongsBody)),
        ])
        let adapter = KuwoDiscoverAdapter(transport: transport)
        let result = await adapter.artistSongs(artistID: "336", page: 2)
        XCTAssertEqual(result, .failure(.httpStatus(429)))
        let count = await transport.requestCount()
        XCTAssertEqual(count, 1, "429 在适配器层也只尝试 1 次")
    }

    /// T40：同一适配器连点两次「显示更多」→ 第二次请求必须先过 `RequestPacingGate`（不连发）。
    func testKuwoArtistSongsPacesConsecutiveRequests() async {
        let recorder = PacingSleepRecorder()
        let gate = RequestPacingGate(minInterval: TimeBudget.kuwoArtistMusicMinInterval,
                                     sleeper: { duration in await recorder.record(duration) })
        let transport = RetryScriptedTransport([
            .response(HTTPResponse(status: 200, body: artistSongsBody)),
            .response(HTTPResponse(status: 200, body: artistSongsBody)),
        ])
        let adapter = KuwoDiscoverAdapter(transport: transport, artistSongsGate: gate)

        _ = await adapter.artistSongs(artistID: "336", page: 2)
        _ = await adapter.artistSongs(artistID: "336", page: 3)

        let count = await transport.requestCount()
        XCTAssertEqual(count, 2)
        let sleeps = await recorder.recorded()
        XCTAssertEqual(sleeps.count, 1, "第二次请求前等待一个最小间隔")
        XCTAssertGreaterThanOrEqual(sleeps.first ?? .zero, .seconds(1), "间隔来自 TimeBudget.kuwoArtistMusicMinInterval")
    }

    /// T40：连点被节流时，429 仍然只尝试 1 次（节流不是重试）。
    func testKuwoArtistSongsPacedRequestsStillNeverRetry429() async {
        let recorder = PacingSleepRecorder()
        let gate = RequestPacingGate(minInterval: TimeBudget.kuwoArtistMusicMinInterval,
                                     sleeper: { duration in await recorder.record(duration) })
        let transport = RetryScriptedTransport([
            .status(429),
            .status(429),
            .response(HTTPResponse(status: 200, body: artistSongsBody)),
        ])
        let adapter = KuwoDiscoverAdapter(transport: transport, artistSongsGate: gate)
        let first = await adapter.artistSongs(artistID: "336", page: 2)
        let second = await adapter.artistSongs(artistID: "336", page: 3)
        XCTAssertEqual(first, .failure(.httpStatus(429)))
        XCTAssertEqual(second, .failure(.httpStatus(429)))
        let count = await transport.requestCount()
        XCTAssertEqual(count, 2, "两次点击各 1 次尝试：节流不改变 429 不重试")
    }

    // MARK: - T74（2026-12-29）：kuwo.yaohu 按歌名+歌手元数据找歌

    /// 真实妖狐返回的 songtitle 是「别离开 — HENRY刘宪华 * 别离开 * 《征途》电影主题曲」，
    /// 身份闸复用唯一 IdentityEngine（containedTitle + 歌手匹配）应判 same；候选 URL 统一 https。
    func testYaohuKuwoAdapterAcceptsSongTitleContainingTrackAndReturnsCandidate() async {
        let body = Data("""
        {"code":200,"data":{"name":"别离开","songname":"HENRY刘宪华","album":"别离开",
         "songtitle":"别离开 — HENRY刘宪华 * 别离开 * 《征途》电影主题曲",
         "vipmusic":{"level":"lossless","url":"http://car-lv.example/media/track.flac"}}}
        """.utf8)
        let transport = RetryScriptedTransport([.response(HTTPResponse(status: 200, body: body))])
        let adapter = YaohuKuwoAdapter(transport: transport)
        XCTAssertTrue(adapter.capabilities.searchesByMetadata,
                      "妖狐腿按元数据找歌：下载选档补查平台能力必须声明")
        let seed = TrackSeed(platform: .kuwo, platformID: "",
                             title: "别离开", artists: ["HENRY刘宪华"], album: "别离开",
                             duration: 248, coverURL: nil)
        let candidates = await adapter.candidates(
            for: seed, quality: .lossless,
            before: Deadline.after(.seconds(5)),
            attemptBudget: TimeBudget.downloadStreamAdapterAttempt)
        XCTAssertEqual(candidates.count, 1)
        XCTAssertEqual(candidates.first?.backend, "kuwo.yaohu")
        XCTAssertEqual(candidates.first?.url.scheme, "https",
                       "候选 URL 统一 https（StreamAdapterSupport.httpsURL）")
        XCTAssertEqual(candidates.first?.url.host, "car-lv.example")
    }
}

private actor PacingSleepRecorder {
    private var sleeps: [Duration] = []
    func record(_ duration: Duration) { sleeps.append(duration) }
    func recorded() -> [Duration] { sleeps }
}
