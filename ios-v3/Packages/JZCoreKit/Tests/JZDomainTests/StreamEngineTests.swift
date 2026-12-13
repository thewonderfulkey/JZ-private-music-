import Foundation
import XCTest
import JZCore
@testable import JZDomain

final class StreamEngineTests: XCTestCase {
    private var scratch: URL!

    override func setUpWithError() throws {
        scratch = FileManager.default.temporaryDirectory
            .appendingPathComponent("stream-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: scratch, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let scratch { try? FileManager.default.removeItem(at: scratch) }
    }

    private func makeFile(_ name: String, bytes: Int = 8_000_000) throws -> URL {
        let url = scratch.appendingPathComponent(name)
        var data = Fixture.mp3Head
        data.append(Data(repeating: 0, count: max(0, bytes - data.count)))
        try data.write(to: url)
        return url
    }

    private func makeEngine(adapters: [any StreamAdapting],
                            transport: FakeTransport,
                            cache: FakeCache = FakeCache(),
                            network: FakeNetwork = FakeNetwork(),
                            local: FakeLocal = FakeLocal(),
                            rescue: (any CrossPlatformRescuing)? = nil) -> StreamEngine {
        StreamEngine(adapters: adapters, transport: transport, cache: cache,
                     network: network, local: local, rescue: rescue,
                     diagnostics: FakeDiagnostics())
    }

    private func remoteResponse(bytes: Int64 = 8_000_000) -> (Data, [String: String]) {
        var body = Fixture.mp3Head
        body.append(Data(repeating: 0, count: 64))
        return (body, ["Content-Length": "\(bytes)", "Content-Type": "audio/mpeg"])
    }

    // MARK: - 离线短路（FR-SRC-008）

    func testOfflineWithoutCacheReturnsOfflineWithoutHittingNetwork() async {
        let transport = FakeTransport()
        let engine = makeEngine(adapters: [], transport: transport,
                                network: FakeNetwork(offline: true))
        let result = await engine.resolve(Fixture.target(), intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertEqual(result, .failed(.offline))
        let urls = await transport.requestedURLs
        XCTAssertTrue(urls.isEmpty, "离线短路不许发任何请求")
    }

    // MARK: - 本地与缓存优先（FR-SRC-001 / FR-PLAY-011）

    func testLocalFileWinsOverNetworkWithoutAnyRequest() async throws {
        let file = try makeFile("local.mp3")
        let local = FakeLocal()
        let target = Fixture.target()
        await local.set(file, for: target.trackID)
        let transport = FakeTransport()
        let engine = makeEngine(adapters: [], transport: transport, local: local)

        let result = await engine.resolve(target, intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        guard let audio = result.audio else { return XCTFail("本地文件应直接起播") }
        XCTAssertEqual(audio.origin, .localFile)
        let urls = await transport.requestedURLs
        XCTAssertTrue(urls.isEmpty)
    }

    func testCacheIsRejectedWhenIdentityDoesNotMatch() async throws {
        let file = try makeFile("cached.mp3")
        let cache = FakeCache()
        let target = Fixture.target()
        await cache.set(url: file,
                        identity: RecordingRef(title: "完全不同的歌", artists: ["别人"],
                                               duration: 200),
                        for: target.trackID)
        let engine = makeEngine(adapters: [], transport: FakeTransport(), cache: cache,
                                network: FakeNetwork(offline: true))
        let result = await engine.resolve(target, intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        // 身份不符 → 不许用缓存；又没有网络 → 报离线
        XCTAssertEqual(result, .failed(.offline))
    }

    func testCacheIsUsedWhenIdentityMatches() async throws {
        let file = try makeFile("cached-ok.mp3")
        let cache = FakeCache()
        let target = Fixture.target()
        await cache.set(url: file,
                        identity: RecordingRef(title: target.display.title,
                                               artists: target.display.artists,
                                               duration: target.display.duration),
                        for: target.trackID)
        let engine = makeEngine(adapters: [], transport: FakeTransport(), cache: cache,
                                network: FakeNetwork(offline: true))
        let result = await engine.resolve(target, intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertEqual(result.audio?.origin, .playbackCache)
    }

    // MARK: - 多后端并行与绝对截止（FR-SRC-002）

    func testSlowBackendIsCutAtItsDeadlineWithoutBlockingTheRest() async {
        let url = "https://x.example/slow.mp3"
        let fastURL = "https://x.example/fast.mp3"
        let transport = FakeTransport()
        let (body, headers) = remoteResponse()
        await transport.set(fastURL, status: 206, headers: headers, body: body)

        let slow = FakeAdapter(backend: "slow", delay: .seconds(10)) { _ in
            [StreamCandidate(url: URL(string: url)!, backend: "slow")]
        }
        let fast = FakeAdapter(backend: "fast") { _ in
            [StreamCandidate(url: URL(string: fastURL)!, backend: "fast")]
        }
        let engine = makeEngine(adapters: [slow, fast], transport: transport)

        let started = ContinuousClock().now
        let result = await engine.resolve(Fixture.target(), intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        let elapsed = started.duration(to: ContinuousClock().now)
        XCTAssertNotNil(result.audio, "快腿应返回可用音源")
        XCTAssertLessThan(elapsed.timeInterval, 5, "慢腿不得拖住整轮（每条腿 3s 硬截止）")
    }

    func testPlaceholderAudioIsRejected() async {
        let url = "https://x.example/placeholder.mp3"
        let transport = FakeTransport()
        var body = Fixture.mp3Head
        body.append(Data(repeating: 0, count: 64))
        await transport.set(url, status: 206,
                            headers: ["Content-Length": "\(StreamPolicies.placeholderBytes)",
                                      "Content-Type": "audio/mpeg"],
                            body: body)
        let adapter = FakeAdapter { _ in
            [StreamCandidate(url: URL(string: url)!, backend: "fake")]
        }
        let engine = makeEngine(adapters: [adapter], transport: transport)
        let result = await engine.resolve(Fixture.target(), intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertEqual(result, .failed(.noSource))
    }

    func testFakeHTML200IsRejected() async {
        let url = "https://x.example/fake.mp3"
        let transport = FakeTransport()
        await transport.set(url, status: 200,
                            headers: ["Content-Type": "text/html"],
                            body: Data("<!DOCTYPE html><html></html>".utf8))
        let adapter = FakeAdapter { _ in
            [StreamCandidate(url: URL(string: url)!, backend: "fake")]
        }
        let engine = makeEngine(adapters: [adapter], transport: transport)
        let result = await engine.resolve(Fixture.target(), intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertEqual(result, .failed(.noSource))
    }

    // MARK: - 跨平台补源（FR-SRC-001 第 5 步）

    func testCrossPlatformRescueIsUsedWhenOwnPlatformFails() async {
        let rescueURL = "https://x.example/rescue.mp3"
        let transport = FakeTransport()
        let (body, headers) = remoteResponse()
        await transport.set(rescueURL, status: 206, headers: headers, body: body)

        let qqAdapter = FakeAdapter(backend: "qq", platforms: [.qq]) { _ in [] }
        let neteaseAdapter = FakeAdapter(backend: "netease", platforms: [.netease]) { _ in
            [StreamCandidate(url: URL(string: rescueURL)!, backend: "netease")]
        }
        let alternate = Fixture.target("9", platform: .netease)
        let rescue = FakeRescue(targets: [alternate])
        let engine = makeEngine(adapters: [qqAdapter, neteaseAdapter],
                                transport: transport, rescue: rescue)

        let result = await engine.resolve(Fixture.target(), intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertNotNil(result.audio)
        XCTAssertEqual(result.audio?.backend, "netease")
        let calls = await rescue.calls
        XCTAssertEqual(calls, 1)
    }

    func testRescueIsNotTriedWhenOwnPlatformSucceeds() async {
        let url = "https://x.example/own.mp3"
        let transport = FakeTransport()
        let (body, headers) = remoteResponse()
        await transport.set(url, status: 206, headers: headers, body: body)
        let adapter = FakeAdapter(backend: "qq", platforms: [.qq]) { _ in
            [StreamCandidate(url: URL(string: url)!, backend: "qq")]
        }
        let rescue = FakeRescue(targets: [])
        let engine = makeEngine(adapters: [adapter], transport: transport, rescue: rescue)
        _ = await engine.resolve(Fixture.target(), intent: .userTap,
                                 before: Deadline.after(.seconds(8)))
        let calls = await rescue.calls
        XCTAssertEqual(calls, 0)
    }
}
