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
}
