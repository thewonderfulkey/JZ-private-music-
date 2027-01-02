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

    /// T124（M8-26）：同标题 + 同专辑但不同演唱者，播放缓存身份必须拒绝（旧版按专辑桥接会复用错歌）。
    func testCacheRejectedWhenSameTitleSameAlbumButDifferentVocalist() async throws {
        let file = try makeFile("cached-wrong-vocal.mp3")
        let cache = FakeCache()
        let target = Fixture.target()
        await cache.set(url: file,
                        identity: RecordingRef(title: target.display.title,
                                               artists: ["外星人"],
                                               album: target.display.album,
                                               duration: target.display.duration),
                        for: target.trackID)
        let engine = makeEngine(adapters: [], transport: FakeTransport(), cache: cache,
                                network: FakeNetwork(offline: true))
        let result = await engine.resolve(target, intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertEqual(result, .failed(.offline),
                       "同标题同专辑但不同演唱者：缓存身份必须拒绝（T124），不得复用错歌")
    }

    /// T124（第二轮）：同一歌手的日语/英文写法 + 同一条录音，缓存必须可复用。
    func testCacheIsUsedAcrossSameSingerLanguageAliases() async throws {
        let file = try makeFile("cached-lilas-alias.mp3")
        let cache = FakeCache()
        let display = DisplayedTrack(id: TrackID(platform: MusicPlatform.qq.rawValue, raw: "lilas"),
                                     title: "LilaS",
                                     artists: ["SawanoHiroyuki[nZk]", "たかはしほのか"],
                                     album: "LilaS", duration: 245, coverURL: nil, platform: .qq)
        let target = PlaybackTarget(display: display)
        await cache.set(url: file,
                        identity: RecordingRef(title: "LilaS",
                                               artists: ["SawanoHiroyuki[nZk]", "Honoka Takahashi"],
                                               album: "LilaS", duration: 246.3),
                        for: target.trackID)
        let engine = makeEngine(adapters: [], transport: FakeTransport(), cache: cache,
                                network: FakeNetwork(offline: true))
        let result = await engine.resolve(target, intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertEqual(result.audio?.origin, .playbackCache,
                       "同一歌手的跨语言写法 + 同一录音应复用缓存（T124 第二轮）")
    }

    /// T124（第二轮）：现场专辑版（歌名没写 Live）与 studio 不能互相复用缓存。
    func testCacheIsRejectedForLiveAlbumVersionInBothDirections() async throws {
        let file = try makeFile("cached-lilas-live.mp3")
        let cache = FakeCache()
        let studioDisplay = DisplayedTrack(id: TrackID(platform: MusicPlatform.qq.rawValue, raw: "lilas"),
                                           title: "LilaS",
                                           artists: ["SawanoHiroyuki[nZk]", "たかはしほのか"],
                                           album: "LilaS", duration: 245, coverURL: nil, platform: .qq)
        let target = PlaybackTarget(display: studioDisplay)
        await cache.set(url: file,
                        identity: RecordingRef(title: "LilaS",
                                               artists: ["SawanoHiroyuki[nZk]"],
                                               album: "SawanoHiroyuki Billboard Live 2023",
                                               duration: 246),
                        for: target.trackID)
        let engine = makeEngine(adapters: [], transport: FakeTransport(), cache: cache,
                                network: FakeNetwork(offline: true))
        let result = await engine.resolve(target, intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertEqual(result, .failed(.offline), "studio 行不得复用现场专辑缓存")

        let liveDisplay = DisplayedTrack(id: TrackID(platform: MusicPlatform.netease.rawValue,
                                                     raw: "lilas-live"),
                                         title: "LilaS",
                                         artists: ["SawanoHiroyuki[nZk]"],
                                         album: "SawanoHiroyuki Billboard Live 2023",
                                         duration: 246, coverURL: nil, platform: .netease)
        let liveTarget = PlaybackTarget(display: liveDisplay)
        await cache.set(url: file,
                        identity: RecordingRef(title: "LilaS",
                                               artists: ["SawanoHiroyuki[nZk]", "たかはしほのか"],
                                               album: "LilaS", duration: 245),
                        for: liveTarget.trackID)
        let reverse = await engine.resolve(liveTarget, intent: .userTap,
                                           before: Deadline.after(.seconds(8)))
        XCTAssertEqual(reverse, .failed(.offline), "现场专辑行不得复用 studio 缓存")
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

    // MARK: - T118：分享用「只读本地/播放缓存」解析（不触网）

    func testResolveLocalOrCachedReturnsCacheHitWithoutNetwork() async throws {
        let file = try makeFile("cached-share.mp3")
        let cache = FakeCache()
        let target = Fixture.target()
        await cache.set(url: file,
                        identity: RecordingRef(title: target.display.title,
                                               artists: target.display.artists,
                                               duration: target.display.duration),
                        for: target.trackID)
        let transport = FakeTransport()
        let engine = makeEngine(adapters: [], transport: transport, cache: cache,
                                network: FakeNetwork(offline: true))
        let hit = await engine.resolveLocalOrCached(target)
        XCTAssertEqual(hit?.audio?.origin, .playbackCache)
        let urls = await transport.requestedURLs
        XCTAssertTrue(urls.isEmpty, "本地/缓存直取不得发任何网络请求")
    }

    func testResolveLocalOrCachedReturnsLocalFileFirst() async throws {
        let file = try makeFile("local-share.mp3")
        let local = FakeLocal()
        let target = Fixture.target()
        await local.set(file, for: target.trackID)
        let engine = makeEngine(adapters: [], transport: FakeTransport(),
                                network: FakeNetwork(offline: true), local: local)
        let hit = await engine.resolveLocalOrCached(target)
        XCTAssertEqual(hit?.audio?.origin, .localFile)
    }

    func testResolveLocalOrCachedMissReturnsNilWithoutNetwork() async {
        let transport = FakeTransport()
        let engine = makeEngine(adapters: [], transport: transport)
        let target = Fixture.target()
        let hit = await engine.resolveLocalOrCached(target)
        XCTAssertNil(hit, "没有本地文件/播放缓存时返回 nil（由调用方决定是否联网）")
        let urls = await transport.requestedURLs
        XCTAssertTrue(urls.isEmpty, "本地/缓存检查不得触发网络请求")
    }

    func testRejectedURLIsSkippedOnReResolve() async {
        let url = URL(string: "https://x.example/bad.mp3")!
        let transport = FakeTransport()
        let (body, headers) = remoteResponse()
        await transport.set(url.absoluteString, status: 206, headers: headers, body: body)
        let adapter = FakeAdapter(platforms: [.qq]) { _ in
            [StreamCandidate(url: url, backend: "fake")]
        }
        let engine = makeEngine(adapters: [adapter], transport: transport)
        let target = Fixture.target()

        let first = await engine.resolve(target, intent: .userTap,
                                         before: Deadline.after(.seconds(8)))
        XCTAssertNotNil(first.audio)
        await engine.setRejectedURLs([url], for: target.trackID)
        let second = await engine.resolve(target, intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertEqual(second, .failed(.noSource), "已拉黑的源不再作为候选（T46 / FR-SRC-007）")
        let urls = await transport.requestedURLs
        XCTAssertEqual(urls, [url.absoluteString], "黑名单 URL 不再发第二次嗅探请求")
    }

    func testRescueAudioCarriesAlternateSourceAndCacheStoresIt() async throws {
        let rescueURL = "https://x.example/rescue.mp3"
        let transport = FakeTransport()
        let (body, headers) = remoteResponse()
        await transport.set(rescueURL, status: 206, headers: headers, body: body)
        let adapter = FakeAdapter(backend: "kuwo.fake", platforms: [.kuwo]) { _ in
            [StreamCandidate(url: URL(string: rescueURL)!, backend: "kuwo.fake")]
        }
        let target = Fixture.target("1", platform: .qq, duration: 259.4)
        let alternate = Fixture.target("alt", platform: .kuwo, duration: 255.36)
        let cache = FakeCache()
        let engine = makeEngine(adapters: [adapter], transport: transport, cache: cache,
                                rescue: FakeRescue(targets: [alternate]))
        let result = await engine.resolve(target, intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        guard let audio = result.audio else { return XCTFail("补源应成功") }
        XCTAssertEqual(audio.sourceRecording, alternate.seed.recordingRef,
                       "音频来源身份记录 alternate，不是目标 seed（T47）")
        XCTAssertEqual(audio.sourceTrack, alternate.trackID)
        // store 在后台 Task 里异步落盘：等它拿到这条 audio。
        for _ in 0..<100 {
            if !(await cache.storedAudio.isEmpty) { break }
            try? await Task.sleep(for: .milliseconds(10))
        }
        let stored = await cache.storedAudio
        XCTAssertEqual(stored.first?.sourceRecording, alternate.seed.recordingRef,
                       "缓存 sidecar 必须写实际来源身份（不再用目标身份自证）")
        XCTAssertEqual(stored.first?.sourceTrack, alternate.trackID)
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

    // MARK: - 播放缓存写入（FR-PLAY-011 / FR-SET-004）

    private func networkEngine(cache: FakeCache) async -> StreamEngine {
        let url = "https://x.example/cache-me.mp3"
        let transport = FakeTransport()
        let (body, headers) = remoteResponse()
        await transport.set(url, status: 206, headers: headers, body: body)
        let adapter = FakeAdapter(backend: "qq", platforms: [.qq]) { _ in
            [StreamCandidate(url: URL(string: url)!, backend: "qq")]
        }
        return makeEngine(adapters: [adapter], transport: transport, cache: cache)
    }

    private func waitForStored(_ cache: FakeCache, count: Int = 1,
                               timeout: TimeInterval = 2) async -> [String] {
        let deadline = ContinuousClock().now + .seconds(timeout)
        while ContinuousClock().now < deadline {
            let stored = await cache.stored
            if stored.count >= count { return stored }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return await cache.stored
    }

    func testPlaybackResolveStoresVerifiedNetworkAudioInCache() async {
        let cache = FakeCache()
        let engine = await networkEngine(cache: cache)
        let target = Fixture.target()
        let result = await engine.resolve(target, intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertEqual(result.audio?.origin, .network)
        let stored = await waitForStored(cache)
        XCTAssertEqual(stored, [target.trackID.key], "播放解析成功后应异步写播放缓存")
    }

    func testDownloadQualityResolveDoesNotWritePlaybackCache() async {
        let cache = FakeCache()
        let engine = await networkEngine(cache: cache)
        let result = await engine.resolve(Fixture.target(), quality: .high,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertNotNil(result.audio)
        try? await Task.sleep(for: .milliseconds(150))
        let stored = await cache.stored
        XCTAssertTrue(stored.isEmpty, "下载入口自己落盘，不得写播放缓存")
    }

    func testLocalFileResolveDoesNotWritePlaybackCache() async throws {
        let file = try makeFile("local-no-cache.mp3")
        let local = FakeLocal()
        let target = Fixture.target()
        await local.set(file, for: target.trackID)
        let cache = FakeCache()
        let engine = makeEngine(adapters: [], transport: FakeTransport(), cache: cache, local: local)
        _ = await engine.resolve(target, intent: .userTap, before: Deadline.after(.seconds(8)))
        try? await Task.sleep(for: .milliseconds(100))
        let stored = await cache.stored
        XCTAssertTrue(stored.isEmpty, "本地文件已经在本地，不需要再写播放缓存")
    }

    // MARK: - T18 自动重试 / 候选兜底验证

    private func makeRetryEngine(adapters: [any StreamAdapting],
                                 transport: RetrySequenceTransport,
                                 rescue: (any CrossPlatformRescuing)? = nil) -> StreamEngine {
        StreamEngine(adapters: adapters, transport: transport, cache: FakeCache(),
                     network: FakeNetwork(), local: FakeLocal(), rescue: rescue,
                     diagnostics: FakeDiagnostics())
    }

    private func candidateList(_ urls: [String]) -> [StreamCandidate] {
        urls.map { StreamCandidate(url: URL(string: $0)!, backend: "fake") }
    }

    func testResolveParallelVerifiesCandidatesAfterFirstThreeFail() async {
        let urls = (1...4).map { "https://x.example/c\($0).mp3" }
        let transport = RetrySequenceTransport()
        let (body, headers) = remoteResponse()
        for url in urls.dropLast() {
            await transport.enqueue(url, [HTTPResponse(status: 404, body: Data())])
        }
        await transport.enqueue(urls[3], [HTTPResponse(status: 206, headers: headers, body: body)])
        let list = candidateList(urls)
        let adapter = FakeAdapter(backend: "fake", platforms: [.qq]) { _ in list }
        let engine = makeRetryEngine(adapters: [adapter], transport: transport)

        let result = await engine.resolve(Fixture.target(), intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertEqual(result.audio?.url.absoluteString, urls[3],
                       "前 3 条全失败 → 兜底验真第 4 条并成功")
        let requested = await transport.requestedURLs
        XCTAssertEqual(Set(requested), Set(urls), "前 3 条失败后必须继续验证剩余候选")
    }

    func testFirstBatchSuccessKeepsOriginalThreeCandidateCap() async {
        let urls = (1...4).map { "https://x.example/c\($0).mp3" }
        let transport = RetrySequenceTransport()
        let (body, headers) = remoteResponse()
        await transport.enqueue(urls[0], [HTTPResponse(status: 206, headers: headers, body: body)])
        for url in urls[1...2] {
            await transport.enqueue(url, [HTTPResponse(status: 404, body: Data())])
        }
        await transport.enqueue(urls[3], [HTTPResponse(status: 206, headers: headers, body: body)])
        let list = candidateList(urls)
        let adapter = FakeAdapter(backend: "fake", platforms: [.qq]) { _ in list }
        let engine = makeRetryEngine(adapters: [adapter], transport: transport)

        let result = await engine.resolve(Fixture.target(), intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertEqual(result.audio?.url.absoluteString, urls[0])
        let requested = await transport.requestedURLs
        XCTAssertEqual(requested.count, 3, "前 3 条有成功时保持原口径：只验证前 3 条")
        XCTAssertFalse(requested.contains(urls[3]), "第 4 条不得被额外验证")
    }

    func testSniffRetriesTransientFailureOnceAndSucceeds() async {
        let url = "https://x.example/sniff-retry.mp3"
        let transport = RetrySequenceTransport()
        let (body, headers) = remoteResponse()
        await transport.enqueue(url, [HTTPResponse(status: 503, body: Data()),
                                      HTTPResponse(status: 206, headers: headers, body: body)])
        let list = candidateList([url])
        let adapter = FakeAdapter(backend: "fake", platforms: [.qq]) { _ in list }
        let engine = makeRetryEngine(adapters: [adapter], transport: transport)

        let result = await engine.resolve(Fixture.target(), intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertNotNil(result.audio, "嗅探 503 后自动重试一次成功")
        let requested = await transport.requestedURLs
        XCTAssertEqual(requested.count, 2, "嗅探只自动重试一次")
    }

    func testSniffDoesNotRetry429() async {
        let url = "https://x.example/sniff-429.mp3"
        let transport = RetrySequenceTransport()
        let (body, headers) = remoteResponse()
        await transport.enqueue(url, [HTTPResponse(status: 429, body: Data()),
                                      HTTPResponse(status: 206, headers: headers, body: body)])
        let list = candidateList([url])
        let adapter = FakeAdapter(backend: "fake", platforms: [.qq]) { _ in list }
        let engine = makeRetryEngine(adapters: [adapter], transport: transport)

        let result = await engine.resolve(Fixture.target(), intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertEqual(result, .failed(.noSource))
        let requested = await transport.requestedURLs
        XCTAssertEqual(requested.count, 1, "429 立即停，绝不重试")
    }

    func testRescueAlternateVerificationUsesOverallDeadline() async {
        let url = "https://x.example/alt.mp3"
        let transport = RetrySequenceTransport()
        let (body, headers) = remoteResponse()
        await transport.enqueue(url, [HTTPResponse(status: 206, headers: headers, body: body)])
        let recorder = DeadlineRecorder()
        let altAdapter = DeadlineRecordingAdapter(url: URL(string: url)!, recorder: recorder)
        let ownAdapter = FakeAdapter(backend: "qq", platforms: [.qq]) { _ in [] }
        let alternate = Fixture.target("9", platform: .netease)
        // 补源搜索耗掉大部分 4s 子预算：旧实现把已耗尽的 rescueDeadline 交给候选取流，
        // 新实现继续用总 deadline（5s）验证候选。
        let rescue = DelayedRescue(targets: [alternate], hold: .milliseconds(3200))
        let engine = makeRetryEngine(adapters: [ownAdapter, altAdapter], transport: transport,
                                     rescue: rescue)

        let result = await engine.resolve(Fixture.target(), intent: .userTap,
                                          before: Deadline.after(.seconds(5)))
        XCTAssertNotNil(result.audio)
        let remaining = await recorder.recorded
        XCTAssertEqual(remaining.count, 1)
        XCTAssertGreaterThan(remaining.first?.timeInterval ?? 0, 1,
                             "补源候选取流/验真用总 deadline，而不是已耗尽的补源搜索子预算")
    }

    // MARK: - 2026-12-29 下载选档跨平台补源（FR-DL-003；《别离开》QQ 128k / 网易真 FLAC）

    private func remoteFLACResponse(bytes: Int64 = 30_000_000) -> (Data, [String: String]) {
        var body = Data([0x66, 0x4C, 0x61, 0x43, 0x00, 0x00, 0x00, 0x22] + Array(repeating: UInt8(0), count: 24))
        body.append(Data(repeating: 0, count: 64))
        return (body, ["Content-Length": "\(bytes)", "Content-Type": "audio/flac"])
    }

    func testDownloadQualityUpgradeUsesCrossPlatformLossless() async {
        let ownURL = "https://x.example/qq-128.mp3"
        let flacURL = "https://x.example/netease.flac"
        let transport = FakeTransport()
        let (mp3Body, mp3Headers) = remoteResponse(bytes: 3_000_000) // 200s → 120kbps（标准）
        await transport.set(ownURL, status: 206, headers: mp3Headers, body: mp3Body)
        let (flacBody, flacHeaders) = remoteFLACResponse()
        await transport.set(flacURL, status: 206, headers: flacHeaders, body: flacBody)
        let qq = FakeAdapter(backend: "qq", platforms: [.qq]) { _ in
            [StreamCandidate(url: URL(string: ownURL)!, backend: "qq")]
        }
        let netease = FakeAdapter(backend: "netease", platforms: [.netease]) { _ in
            [StreamCandidate(url: URL(string: flacURL)!, backend: "netease")]
        }
        let alternate = Fixture.target("9", platform: .netease)
        let rescue = FakeRescue(targets: [alternate])
        let engine = makeEngine(adapters: [qq, netease], transport: transport, rescue: rescue)

        let result = await engine.resolve(Fixture.target(), quality: .lossless,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertEqual(result.audio?.backend, "netease", "QQ 只有 128k 时必须去别的平台找无损")
        XCTAssertEqual(result.audio?.facts.container, .flac)
        XCTAssertEqual(result.audio?.sourceTrack, alternate.trackID, "补源来源身份仍记实际候选（T47）")
        let calls = await rescue.calls
        XCTAssertEqual(calls, 1)
    }

    func testDownloadQualityRescueIsSkippedWhenOwnPlatformMeetsRequestedTier() async {
        let ownFLAC = "https://x.example/own.flac"
        let transport = FakeTransport()
        let (flacBody, flacHeaders) = remoteFLACResponse()
        await transport.set(ownFLAC, status: 206, headers: flacHeaders, body: flacBody)
        let qq = FakeAdapter(backend: "qq", platforms: [.qq]) { _ in
            [StreamCandidate(url: URL(string: ownFLAC)!, backend: "qq")]
        }
        let netease = FakeAdapter(backend: "netease", platforms: [.netease]) { _ in [] }
        let rescue = FakeRescue(targets: [Fixture.target("9", platform: .netease)])
        let engine = makeEngine(adapters: [qq, netease], transport: transport, rescue: rescue)

        let result = await engine.resolve(Fixture.target(), quality: .lossless,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertEqual(result.audio?.backend, "qq")
        let calls = await rescue.calls
        XCTAssertEqual(calls, 0, "本平台已拿到所选档时不得再跨平台搜")
    }

    func testDownloadQualityRescueKeepsOwnAudioWhenNoBetterTierExists() async {
        let ownURL = "https://x.example/qq-128.mp3"
        let altURL = "https://x.example/netease-128.mp3"
        let transport = FakeTransport()
        let (mp3Body, mp3Headers) = remoteResponse(bytes: 3_000_000)
        await transport.set(ownURL, status: 206, headers: mp3Headers, body: mp3Body)
        await transport.set(altURL, status: 206, headers: mp3Headers, body: mp3Body)
        let qq = FakeAdapter(backend: "qq", platforms: [.qq]) { _ in
            [StreamCandidate(url: URL(string: ownURL)!, backend: "qq")]
        }
        let netease = FakeAdapter(backend: "netease", platforms: [.netease]) { _ in
            [StreamCandidate(url: URL(string: altURL)!, backend: "netease")]
        }
        let rescue = FakeRescue(targets: [Fixture.target("9", platform: .netease)])
        let engine = makeEngine(adapters: [qq, netease], transport: transport, rescue: rescue)

        let result = await engine.resolve(Fixture.target(), quality: .lossless,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertEqual(result.audio?.backend, "qq", "补源也没有无损时保留本平台结果（同分优先本平台）")
        XCTAssertEqual(result.audio?.facts.container, .mp3)
        let calls = await rescue.calls
        XCTAssertEqual(calls, 1)
    }

    func testDownloadQualityRescuePicksBestAcrossAlternates() async {
        let ownURL = "https://x.example/qq-128.mp3"
        let highURL = "https://x.example/kugou-320.mp3"
        let flacURL = "https://x.example/netease.flac"
        let transport = FakeTransport()
        let (weakBody, weakHeaders) = remoteResponse(bytes: 3_000_000)
        await transport.set(ownURL, status: 206, headers: weakHeaders, body: weakBody)
        let (highBody, highHeaders) = remoteResponse(bytes: 8_000_000) // 200s → 320kbps
        await transport.set(highURL, status: 206, headers: highHeaders, body: highBody)
        let (flacBody, flacHeaders) = remoteFLACResponse()
        await transport.set(flacURL, status: 206, headers: flacHeaders, body: flacBody)
        let qq = FakeAdapter(backend: "qq", platforms: [.qq]) { _ in
            [StreamCandidate(url: URL(string: ownURL)!, backend: "qq")]
        }
        let kugou = FakeAdapter(backend: "kugou", platforms: [.kugou]) { _ in
            [StreamCandidate(url: URL(string: highURL)!, backend: "kugou")]
        }
        let netease = FakeAdapter(backend: "netease", platforms: [.netease]) { _ in
            [StreamCandidate(url: URL(string: flacURL)!, backend: "netease")]
        }
        let first = Fixture.target("8", platform: .kugou)
        let second = Fixture.target("9", platform: .netease)
        let rescue = FakeRescue(targets: [first, second])
        let engine = makeEngine(adapters: [qq, kugou, netease], transport: transport, rescue: rescue)

        let result = await engine.resolve(Fixture.target(), quality: .lossless,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertEqual(result.audio?.backend, "netease", "多个补源平台时选到真无损，不被先到的高品顶掉")
        XCTAssertEqual(result.audio?.facts.container, .flac)
    }

    /// 2026-12-29 r30 真机根因：网易 4 条腿按完成顺序取前 3 条验真，gdstudio 的真 FLAC 恰是第 4 条；
    /// 前 3 条都是 320k 时旧实现直接返回 320k（弹「只有高品」）。下载选档前 3 条不达所选档 → 必验剩余候选。
    func testDownloadQualityVerifiesRemainingCandidatesWhenFirstBatchIsBelowRequestedTier() async {
        let highURLs = (1...3).map { "https://x.example/high\($0).mp3" }
        let flacURL = "https://x.example/lossless.flac"
        let transport = FakeTransport()
        let (highBody, highHeaders) = remoteResponse(bytes: 8_000_000) // 200s → 320kbps
        for url in highURLs {
            await transport.set(url, status: 206, headers: highHeaders, body: highBody)
        }
        let (flacBody, flacHeaders) = remoteFLACResponse()
        await transport.set(flacURL, status: 206, headers: flacHeaders, body: flacBody)
        let urls = highURLs + [flacURL]
        let adapter = FakeAdapter(backend: "netease.player", platforms: [.qq]) { _ in
            urls.map { StreamCandidate(url: URL(string: $0)!, backend: "fake") }
        }
        let engine = makeEngine(adapters: [adapter], transport: transport)

        let result = await engine.resolve(Fixture.target(), quality: .lossless,
                                          before: Deadline.after(.seconds(15)))
        XCTAssertEqual(result.audio?.url.absoluteString, flacURL,
                       "前 3 条只有 320k 时必须继续验第 4 条并取真无损")
        XCTAssertEqual(result.audio?.facts.container, .flac)
        let requested = await transport.requestedURLs
        XCTAssertTrue(requested.contains(flacURL))
    }

    func testDownloadQualityKeepsThreeCandidateCapWhenFirstBatchMeetsRequestedTier() async {
        let flacURLs = (1...4).map { "https://x.example/l\($0).flac" }
        let transport = FakeTransport()
        let (flacBody, flacHeaders) = remoteFLACResponse()
        for url in flacURLs {
            await transport.set(url, status: 206, headers: flacHeaders, body: flacBody)
        }
        let adapter = FakeAdapter(backend: "fake", platforms: [.qq]) { _ in
            flacURLs.map { StreamCandidate(url: URL(string: $0)!, backend: "fake") }
        }
        let engine = makeEngine(adapters: [adapter], transport: transport)

        let result = await engine.resolve(Fixture.target(), quality: .lossless,
                                          before: Deadline.after(.seconds(15)))
        XCTAssertEqual(result.audio?.url.absoluteString, flacURLs[0])
        let requested = await transport.requestedURLs
        XCTAssertEqual(requested.count, 3, "前 3 条已达所选档时保持只验前 3 条的换源上限")
        XCTAssertFalse(requested.contains(flacURLs[3]), "满足所选档时不得额外验证第 4 条")
    }

    /// 同档候选谁先返回不能决定选择：第 1 条人为更慢，结果仍应是候选顺序第 1 条
    /// （2026-12-29 CI #80 / 本地 round6 偶发：verify 按完成顺序返回导致同分选错来源）。
    func testDownloadQualityTieKeepsCandidateOrderWhenLaterCandidateFinishesFirst() async {
        let flacURLs = (1...4).map { "https://x.example/t\($0).flac" }
        let transport = FakeTransport()
        let (flacBody, flacHeaders) = remoteFLACResponse()
        for url in flacURLs {
            await transport.set(url, status: 206, headers: flacHeaders, body: flacBody)
        }
        await transport.setDelay(.milliseconds(40), for: flacURLs[0])
        let adapter = FakeAdapter(backend: "fake", platforms: [.qq]) { _ in
            flacURLs.map { StreamCandidate(url: URL(string: $0)!, backend: "fake") }
        }
        let engine = makeEngine(adapters: [adapter], transport: transport)
        let result = await engine.resolve(Fixture.target(), quality: .lossless,
                                          before: Deadline.after(.seconds(15)))
        XCTAssertEqual(result.audio?.url.absoluteString, flacURLs[0],
                       "同档候选必须按候选顺序稳定择优，不随完成先后抖动")
    }

    func testDownloadQualityKeepsBestLowerTierWhenNoCandidateMeetsRequestedTier() async {
        let urls = (1...4).map { "https://x.example/h\($0).mp3" }
        let transport = FakeTransport()
        let (highBody, highHeaders) = remoteResponse(bytes: 8_000_000) // 200s → 320kbps
        for url in urls {
            await transport.set(url, status: 206, headers: highHeaders, body: highBody)
        }
        let adapter = FakeAdapter(backend: "fake", platforms: [.qq]) { _ in
            urls.map { StreamCandidate(url: URL(string: $0)!, backend: "fake") }
        }
        let engine = makeEngine(adapters: [adapter], transport: transport)

        let result = await engine.resolve(Fixture.target(), quality: .lossless,
                                          before: Deadline.after(.seconds(15)))
        XCTAssertEqual(result.audio?.facts.container, .mp3,
                       "全部候选都只是高品时仍返回已有高品（走「只有高品」确认流程）")
        guard let audio = result.audio else { return XCTFail("应返回高品候选") }
        XCTAssertEqual(QualityPicker.tier(for: audio.facts.measuredKbps,
                                          container: audio.facts.container), .high)
    }

    /// 2026-12-29 真机实测发现的根因：播放过《别离开》后播放缓存里是 128k；下载选无损时
    /// 第 2 步直接复用了这份缓存 → 弹「只有标准」。下载选档必须检查缓存是否达到所选档。
    func testDownloadQualityResolveSkipsLowerTierPlaybackCacheAndFindsLossless() async throws {
        let cached = try makeFile("cached-128.mp3", bytes: 3_000_000) // 200s → 120kbps（标准）
        let cache = FakeCache()
        let target = Fixture.target()
        await cache.set(url: cached,
                        identity: RecordingRef(title: target.display.title,
                                               artists: target.display.artists,
                                               duration: target.display.duration),
                        for: target.trackID)
        let ownURL = "https://x.example/qq-128.mp3"
        let flacURL = "https://x.example/netease.flac"
        let transport = FakeTransport()
        let (mp3Body, mp3Headers) = remoteResponse(bytes: 3_000_000)
        await transport.set(ownURL, status: 206, headers: mp3Headers, body: mp3Body)
        let (flacBody, flacHeaders) = remoteFLACResponse()
        await transport.set(flacURL, status: 206, headers: flacHeaders, body: flacBody)
        let qq = FakeAdapter(backend: "qq", platforms: [.qq]) { _ in
            [StreamCandidate(url: URL(string: ownURL)!, backend: "qq")]
        }
        let netease = FakeAdapter(backend: "netease", platforms: [.netease]) { _ in
            [StreamCandidate(url: URL(string: flacURL)!, backend: "netease")]
        }
        let alternate = Fixture.target("9", platform: .netease)
        let rescue = FakeRescue(targets: [alternate])
        let engine = makeEngine(adapters: [qq, netease], transport: transport,
                                cache: cache, rescue: rescue)

        let result = await engine.resolve(target, quality: .lossless,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertEqual(result.audio?.backend, "netease", "低于所选档的播放缓存不得复用，应继续找无损")
        XCTAssertEqual(result.audio?.facts.container, .flac)
        let calls = await rescue.calls
        XCTAssertEqual(calls, 1)
    }

    /// 下载选档的补源搜索必须给足 8s（与 SearchEngine 自身总预算一致），不能 4s 就放弃。
    func testDownloadQualityRescueSearchUsesEightSecondBudget() async {
        let ownURL = "https://x.example/qq-128.mp3"
        let transport = FakeTransport()
        let (mp3Body, mp3Headers) = remoteResponse(bytes: 3_000_000)
        await transport.set(ownURL, status: 206, headers: mp3Headers, body: mp3Body)
        let qq = FakeAdapter(backend: "qq", platforms: [.qq]) { _ in
            [StreamCandidate(url: URL(string: ownURL)!, backend: "qq")]
        }
        let rescue = FakeRescue(targets: [])
        let engine = makeEngine(adapters: [qq], transport: transport, rescue: rescue)
        let result = await engine.resolve(Fixture.target(), quality: .lossless,
                                          before: Deadline.after(.seconds(15)))
        XCTAssertNotNil(result.audio)
        let remaining = await rescue.remainingBudgets.first ?? .zero
        XCTAssertGreaterThan(remaining.timeInterval, 6,
                             "下载选档补源搜索预算应为 8s 量级（不是播放补源的 4s）")
    }

    func testDownloadQualityResolveReusesCacheWhenItMeetsRequestedTier() async throws {
        var data = Data([0x66, 0x4C, 0x61, 0x43, 0x00, 0x00, 0x00, 0x22] + Array(repeating: UInt8(0), count: 24))
        data.append(Data(repeating: 0, count: 30_000_000 - data.count))
        let url = scratch.appendingPathComponent("cached-lossless.flac")
        try data.write(to: url)
        let cache = FakeCache()
        let target = Fixture.target()
        await cache.set(url: url,
                        identity: RecordingRef(title: target.display.title,
                                               artists: target.display.artists,
                                               duration: target.display.duration),
                        for: target.trackID)
        let rescue = FakeRescue(targets: [Fixture.target("9", platform: .netease)])
        let engine = makeEngine(adapters: [], transport: FakeTransport(), cache: cache,
                                rescue: rescue)
        let result = await engine.resolve(target, quality: .lossless,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertEqual(result.audio?.origin, .playbackCache, "缓存本身就满足所选无损档时可复用")
        let calls = await rescue.calls
        XCTAssertEqual(calls, 0)
    }

    func testPlaybackStillReusesLowerTierCache() async throws {
        let cached = try makeFile("cached-128.mp3", bytes: 3_000_000)
        let cache = FakeCache()
        let target = Fixture.target()
        await cache.set(url: cached,
                        identity: RecordingRef(title: target.display.title,
                                               artists: target.display.artists,
                                               duration: target.display.duration),
                        for: target.trackID)
        let rescue = FakeRescue(targets: [Fixture.target("9", platform: .netease)])
        let engine = makeEngine(adapters: [], transport: FakeTransport(), cache: cache,
                                rescue: rescue)
        let result = await engine.resolve(target, intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertEqual(result.audio?.origin, .playbackCache,
                       "在线播放沿用旧口径：缓存命中即用，不为升档加等待")
        let calls = await rescue.calls
        XCTAssertEqual(calls, 0)
    }

    func testPlaybackResolveDoesNotWaitForCrossPlatformQualityUpgrade() async {
        let ownURL = "https://x.example/qq-128.mp3"
        let flacURL = "https://x.example/netease.flac"
        let transport = FakeTransport()
        let (mp3Body, mp3Headers) = remoteResponse(bytes: 3_000_000)
        await transport.set(ownURL, status: 206, headers: mp3Headers, body: mp3Body)
        let (flacBody, flacHeaders) = remoteFLACResponse()
        await transport.set(flacURL, status: 206, headers: flacHeaders, body: flacBody)
        let qq = FakeAdapter(backend: "qq", platforms: [.qq]) { _ in
            [StreamCandidate(url: URL(string: ownURL)!, backend: "qq")]
        }
        let netease = FakeAdapter(backend: "netease", platforms: [.netease]) { _ in
            [StreamCandidate(url: URL(string: flacURL)!, backend: "netease")]
        }
        let rescue = FakeRescue(targets: [Fixture.target("9", platform: .netease)])
        let engine = makeEngine(adapters: [qq, netease], transport: transport, rescue: rescue)

        let result = await engine.resolve(Fixture.target(), intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertEqual(result.audio?.backend, "qq",
                       "在线播放口径不变（D-03 / FR-SRC-002）：本平台取到就返回，不为升档加等待")
        let calls = await rescue.calls
        XCTAssertEqual(calls, 0)
    }

    /// 功能裁判 F1（2026-12-29）：在线播放跨平台补源必须按 SearchRescue 候选顺序逐个解析、
    /// 首个成功即起播；不能为等其余补源候选（最慢腿）增加在线起播等待（D-03 / R2.4）。
    func testPlaybackRescueReturnsFirstSuccessWithoutWaitingForOtherAlternates() async {
        let fastURL = "https://x.example/netease-fast.mp3"
        let slowURL = "https://x.example/kugou-slow.mp3"
        let transport = FakeTransport()
        let (body, headers) = remoteResponse(bytes: 8_000_000)
        await transport.set(fastURL, status: 206, headers: headers, body: body)
        await transport.set(slowURL, status: 206, headers: headers, body: body)
        let own = FakeAdapter(backend: "qq", platforms: [.qq]) { _ in [] }
        let fastAlt = FakeAdapter(backend: "netease", platforms: [.netease]) { _ in
            [StreamCandidate(url: URL(string: fastURL)!, backend: "netease")]
        }
        let slowAlt = FakeAdapter(backend: "kugou", platforms: [.kugou], delay: .seconds(2)) { _ in
            [StreamCandidate(url: URL(string: slowURL)!, backend: "kugou")]
        }
        let first = Fixture.target("9", platform: .netease)
        let second = Fixture.target("10", platform: .kugou)
        let rescue = FakeRescue(targets: [first, second])
        let engine = makeEngine(adapters: [own, fastAlt, slowAlt], transport: transport,
                                rescue: rescue)
        let result = await engine.resolve(Fixture.target(), intent: .userTap,
                                          before: Deadline.after(.seconds(5)))
        XCTAssertEqual(result.audio?.backend, "netease")
        let requested = await transport.requestedURLs
        XCTAssertFalse(requested.contains(slowURL), "首个补源候选成功后不得再解析后续候选（在线不等待慢补源）")
    }

    // MARK: - T74（2026-12-29 老板 14:26）：下载选档查全所有可查音源（《别离开》酷我妖狐有真 FLAC）

    /// 下载选档要查全所有音源：《别离开》酷我官方搜索无原唱 → SearchRescue 没给酷我目标，
    /// 但 kuwo.yaohu 能按歌名+歌手搜并过身份闸拿到真 FLAC → 引擎必须补查这条「按元数据找歌」的腿。
    func testDownloadQualityRescueUsesMetadataSearchForPlatformsMissingFromSearch() async {
        let ownURL = "https://x.example/qq-320.mp3"
        let neteaseURL = "https://x.example/netease-320.mp3"
        let kuwoFLAC = "https://x.example/kuwo.yaohu.flac"
        let transport = FakeTransport()
        let (highBody, highHeaders) = remoteResponse(bytes: 8_000_000) // 200s → 320k
        await transport.set(ownURL, status: 206, headers: highHeaders, body: highBody)
        await transport.set(neteaseURL, status: 206, headers: highHeaders, body: highBody)
        let (flacBody, flacHeaders) = remoteFLACResponse()
        await transport.set(kuwoFLAC, status: 206, headers: flacHeaders, body: flacBody)
        let qq = FakeAdapter(backend: "qq", platforms: [.qq]) { _ in
            [StreamCandidate(url: URL(string: ownURL)!, backend: "qq")]
        }
        let netease = FakeAdapter(backend: "netease", platforms: [.netease]) { _ in
            [StreamCandidate(url: URL(string: neteaseURL)!, backend: "netease")]
        }
        let kuwoProbe = FakeLegProbe()
        let kuwo = FakeAdapter(backend: "kuwo.yaohu", platforms: [.kuwo], maxQuality: .lossless,
                               searchesByMetadata: true, probe: kuwoProbe) { _ in
            [StreamCandidate(url: URL(string: kuwoFLAC)!, backend: "kuwo.yaohu")]
        }
        let alternate = Fixture.target("9", platform: .netease)
        let rescue = FakeRescue(targets: [alternate])
        let engine = makeEngine(adapters: [qq, netease, kuwo], transport: transport, rescue: rescue)
        let target = Fixture.target("1", platform: .qq, duration: 248)

        let result = await engine.resolve(target, quality: .lossless,
                                          before: Deadline.after(.seconds(25)))
        XCTAssertEqual(result.audio?.backend, "kuwo.yaohu",
                       "SearchRescue 没给酷我目标时，下载选档必须补查按元数据找歌的妖狐腿")
        XCTAssertEqual(result.audio?.facts.container, .flac)
        let seeds = await kuwoProbe.seeds
        XCTAssertEqual(seeds.count, 1)
        XCTAssertEqual(seeds.first?.platform, .kuwo)
        XCTAssertEqual(seeds.first?.platformID, "", "补查种子用同一录音身份、platformID 为空")
        XCTAssertEqual(seeds.first?.title, target.seed.title)
        XCTAssertEqual(seeds.first?.artists, target.seed.artists)
        let requested = await transport.requestedURLs
        XCTAssertTrue(requested.contains(kuwoFLAC), "妖狐腿返回的 FLAC 必须被嗅探验真")
    }

    /// T74：在线播放口径不变（D-03）——不补查「按元数据找歌」的腿，本平台无源仍返回无源。
    func testPlaybackRescueDoesNotScanMetadataOnlyLegs() async {
        let kuwoFLAC = "https://x.example/kuwo.yaohu.flac"
        let transport = FakeTransport()
        let (flacBody, flacHeaders) = remoteFLACResponse()
        await transport.set(kuwoFLAC, status: 206, headers: flacHeaders, body: flacBody)
        let qq = FakeAdapter(backend: "qq", platforms: [.qq]) { _ in [] }
        let kuwoProbe = FakeLegProbe()
        let kuwo = FakeAdapter(backend: "kuwo.yaohu", platforms: [.kuwo], maxQuality: .lossless,
                               searchesByMetadata: true, probe: kuwoProbe) { _ in
            [StreamCandidate(url: URL(string: kuwoFLAC)!, backend: "kuwo.yaohu")]
        }
        let engine = makeEngine(adapters: [qq, kuwo], transport: transport,
                                rescue: FakeRescue(targets: []))
        let result = await engine.resolve(Fixture.target(), intent: .userTap,
                                          before: Deadline.after(.seconds(8)))
        XCTAssertEqual(result, .failed(.noSource))
        let seeds = await kuwoProbe.seeds
        XCTAssertTrue(seeds.isEmpty, "在线播放不得扫描按元数据找歌的腿（只属于下载选档）")
        let requested = await transport.requestedURLs
        XCTAssertTrue(requested.isEmpty)
    }

    /// T74：下载选档的每腿/每尝试预算走 download 档案（实测妖狐 API 3.49s、https Range 3.27s）；
    /// 在线播放沿用 playback 档案（D-03 不增加起播等待）。确定性断言：直接看适配器拿到的预算。
    func testDownloadQualityLegUsesDownloadTimingProfileWhilePlaybackKeepsPlaybackProfile() async {
        let url = "https://x.example/qq-320.mp3"
        let transport = FakeTransport()
        let (body, headers) = remoteResponse(bytes: 8_000_000) // 200s → 320k
        await transport.set(url, status: 206, headers: headers, body: body)
        let probe = FakeLegProbe()
        let adapter = FakeAdapter(backend: "qq", platforms: [.qq], probe: probe) { _ in
            [StreamCandidate(url: URL(string: url)!, backend: "qq")]
        }
        let engine = makeEngine(adapters: [adapter], transport: transport)

        _ = await engine.resolve(Fixture.target(), intent: .userTap,
                                 before: Deadline.after(.seconds(8)))
        _ = await engine.resolve(Fixture.target(), quality: .high,
                                 before: Deadline.after(.seconds(25)))
        let budgets = await probe.attemptBudgets
        XCTAssertEqual(budgets, [TimeBudget.streamAdapterAttempt,
                                 TimeBudget.downloadStreamAdapterAttempt],
                       "播放用 1.5s 单次尝试预算；下载选档用 4s（覆盖妖狐 API 3.49s 实测）")
        let deadlines = await probe.deadlines
        XCTAssertEqual(deadlines.count, 2)
        XCTAssertGreaterThan(deadlines[1].timeInterval, 4,
                             "下载选档单腿预算应宽于播放 3s（妖狐 API 3.49s）")
        XCTAssertLessThanOrEqual(deadlines[0].timeInterval, 3.1)
    }
}

private actor RetrySequenceTransport: HTTPTransport {
    private var queues: [String: [HTTPResponse]] = [:]
    private(set) var requestedURLs: [String] = []

    func enqueue(_ url: String, _ responses: [HTTPResponse]) {
        queues[url] = responses
    }

    func send(_ request: HTTPRequest, before deadline: Deadline) async throws(AppFailure) -> HTTPResponse {
        requestedURLs.append(request.url.absoluteString)
        guard var queue = queues[request.url.absoluteString], !queue.isEmpty else {
            throw AppFailure.noSource
        }
        let next = queue.removeFirst()
        queues[request.url.absoluteString] = queue
        return next
    }
}

private actor DeadlineRecorder {
    private var values: [Duration] = []

    func record(_ value: Duration) { values.append(value) }

    var recorded: [Duration] { values }
}

private struct DeadlineRecordingAdapter: StreamAdapting {
    let backend: BackendID = "netease"
    let capabilities = StreamCapabilities(platforms: [.netease], maxQuality: .high)
    let url: URL
    let recorder: DeadlineRecorder

    func candidates(for seed: TrackSeed, quality: QualityTier,
                    before deadline: Deadline,
                    attemptBudget: Duration) async -> [StreamCandidate] {
        await recorder.record(deadline.remaining)
        return [StreamCandidate(url: url, backend: "netease")]
    }
}

private struct DelayedRescue: CrossPlatformRescuing {
    let targets: [PlaybackTarget]
    let hold: Duration

    func rescueTargets(for seed: TrackSeed, before deadline: Deadline) async -> [PlaybackTarget] {
        try? await ContinuousClock().sleep(for: hold)
        return targets
    }
}
