import XCTest
import Foundation
import JZCore
@testable import JZDomain

// MARK: - 公共辅助

private let sleepAssetUA = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)"

private func assertSuccess(_ result: Result<Void, AppFailure>,
                           file: StaticString = #filePath, line: UInt = #line) {
    if case .failure(let failure) = result {
        XCTFail("期望成功，实际失败：\(failure)", file: file, line: line)
    }
}

private func failureOf(_ result: Result<Void, AppFailure>) -> AppFailure? {
    if case .failure(let failure) = result { return failure }
    return nil
}

private func expectFailure(_ operation: () async throws -> URL,
                           file: StaticString = #filePath, line: UInt = #line) async -> AppFailure? {
    do {
        let url = try await operation()
        XCTFail("期望抛错，实际返回 \(url.path)", file: file, line: line)
        return nil
    } catch let failure as AppFailure {
        return failure
    } catch {
        XCTFail("非 AppFailure：\(error)", file: file, line: line)
        return nil
    }
}

private actor SleepAssetStatusLog {
    private var items: [SleepAssetStatus] = []
    func append(_ status: SleepAssetStatus) { items.append(status) }
    var count: Int { items.count }
    var statuses: [SleepAssetStatus] { items }
}

private func startStatusCollector(_ stream: AsyncStream<SleepAssetStatus>)
    -> (Task<Void, Never>, SleepAssetStatusLog) {
    let log = SleepAssetStatusLog()
    let task = Task {
        for await status in stream {
            await log.append(status)
        }
    }
    return (task, log)
}

@discardableResult
private func waitUntil(_ timeout: Duration = .seconds(2),
                       _ condition: @escaping @Sendable () async -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while ContinuousClock.now < deadline {
        if await condition() { return true }
        do {
            try await Task.sleep(for: .milliseconds(5))
        } catch {
            return false
        }
    }
    return await condition()
}

// MARK: - 优先级 / 在线取流

final class SleepAssetStoreTests: XCTestCase {

    // MARK: ① 优先级 downloads > cache > 在线；cache 命中 touch

    func testPlayablePrefersDownloadedOverCacheAndTouchesCacheOnlyWhenItWins() async throws {
        let h = SleepAssetHarness()
        let sound = sleepAssetSound("heavy-rain")
        let name = "heavy-rain.mp3"
        let downloadBody = sleepAssetMP3Data(bytes: 24)
        let cacheBody = sleepAssetMP3Data(bytes: 18)
        let remoteBody = sleepAssetMP3Data(bytes: 30)
        await h.files.seed(.downloads, name: name, data: downloadBody)
        await h.files.seed(.cache, name: name, data: cacheBody)
        await h.respondMP3(sound, bytes: 30)

        // downloads 命中：不 touch cache、不发请求
        let fromDownloads = try await h.store.playableFile(for: sound)
        XCTAssertEqual(fromDownloads.path, "/fake-sleep-assets/downloads/\(name)")
        let requestsAfterDownloadHit = await h.transport.requests.count
        let touchesAfterDownloadHit = await h.files.touchCalls
        XCTAssertEqual(requestsAfterDownloadHit, 0)
        XCTAssertEqual(touchesAfterDownloadHit, [])
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:playable:download"))

        // 次之 cache：命中即 touch，仍零请求
        await h.files.remove(.downloads, name: name)
        let fromCache = try await h.store.playableFile(for: sound)
        XCTAssertEqual(fromCache.path, "/fake-sleep-assets/cache/\(name)")
        let requestsAfterCacheHit = await h.transport.requests.count
        let touchesAfterCacheHit = await h.files.touchCalls
        XCTAssertEqual(requestsAfterCacheHit, 0)
        XCTAssertEqual(touchesAfterCacheHit, ["cache/\(name)"])
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:playable:cache"))

        // 最后在线：写 cache，返回 cache URL；不写 downloads
        await h.files.remove(.cache, name: name)
        let fromRemote = try await h.store.playableFile(for: sound)
        XCTAssertEqual(fromRemote.path, "/fake-sleep-assets/cache/\(name)")
        let requestsAfterRemote = await h.transport.requests.count
        let cachedData = await h.files.data(.cache, name: name)
        let downloadNames = await h.files.names(.downloads)
        XCTAssertEqual(requestsAfterRemote, 1)
        XCTAssertEqual(cachedData, remoteBody)
        XCTAssertEqual(downloadNames, [])
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:playable:remote"))
        XCTAssertTrue(h.diagnostics.containing("sleep.asset:cache:trimmed").isEmpty)
        let status = await h.store.status()
        XCTAssertEqual(status.downloaded, [])
        XCTAssertEqual(status.downloadBytes, 0)
        XCTAssertEqual(status.cacheBytes, 30)
    }

    func testRemoteFetchWritesCacheOnlyAndDoesNotMarkDownloaded() async throws {
        let h = SleepAssetHarness()
        let sound = sleepAssetSound("heavy-rain")
        await h.respondMP3(sound, bytes: 48)

        let url = try await h.store.playableFile(for: sound)
        XCTAssertEqual(url.path, "/fake-sleep-assets/cache/heavy-rain.mp3")
        let downloadNames = await h.files.names(.downloads)
        let cacheNames = await h.files.names(.cache)
        let cacheData = await h.files.data(.cache, name: "heavy-rain.mp3")
        let requests = await h.transport.requests.count
        XCTAssertEqual(downloadNames, [])
        XCTAssertEqual(cacheNames, ["heavy-rain.mp3"])
        XCTAssertEqual(cacheData, sleepAssetMP3Data(bytes: 48))
        XCTAssertEqual(requests, 1)

        let status = await h.store.status()
        XCTAssertEqual(status.downloaded, [])
        XCTAssertEqual(status.downloading, [])
        XCTAssertEqual(status.downloadBytes, 0)
        XCTAssertEqual(status.cacheBytes, 48)
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:playable:remote"))

        let refreshed = await h.store.refresh()
        XCTAssertEqual(refreshed.downloaded, [])
        XCTAssertEqual(refreshed.cacheBytes, 48)
        XCTAssertEqual(h.diagnostics.containing("sleep.asset:refresh:"),
                       ["sleep.asset:refresh:downloaded=0,cacheBytes=48"])
    }

    func testRemoteFetchUsesSourceURLSleepAssetBudgetAndUserAgent() async throws {
        let source = FakeSleepAssetSource(base: "https://cdn.sleep-assets.example/audio")
        let h = SleepAssetHarness(source: source)
        let sound = sleepAssetSound("heavy-rain")
        await h.respondMP3(sound, bytes: 32)

        _ = try await h.store.playableFile(for: sound)
        let requests = await h.transport.requests
        XCTAssertEqual(requests.count, 1)
        let request = try XCTUnwrap(requests.first)
        XCTAssertEqual(request.method, .get)
        XCTAssertEqual(request.url.absoluteString,
                       "https://cdn.sleep-assets.example/audio/sounds/rain/heavy-rain.mp3")
        XCTAssertEqual(request.url.absoluteString, h.remoteURL(sound))
        XCTAssertEqual(request.headers["User-Agent"], sleepAssetUA)
        XCTAssertNil(request.body)

        let budgets = await h.transport.remainingBudgets
        XCTAssertEqual(budgets.count, 1)
        let budget = try XCTUnwrap(budgets.first)
        XCTAssertGreaterThan(budget, 20, "取流应使用 TimeBudget.sleepAsset(30s) 预算")
        XCTAssertLessThanOrEqual(budget, TimeBudget.sleepAsset.timeInterval)
    }

    func testRemoteFetchAcceptsSniffedMp3AndWavWithOctetStream() async throws {
        let h = SleepAssetHarness()
        let wavSound = sleepAssetSound("white-noise")
        let mp3Sound = sleepAssetSound("light-rain")
        await h.transport.setResponse(h.remoteURL(wavSound), status: 200,
                                      headers: ["Content-Type": "application/octet-stream"],
                                      body: sleepAssetWAVData(bytes: 40))
        await h.transport.setResponse(h.remoteURL(mp3Sound), status: 200,
                                      headers: ["Content-Type": "application/octet-stream"],
                                      body: sleepAssetMP3Data(bytes: 36))

        let wavURL = try await h.store.playableFile(for: wavSound)
        let mp3URL = try await h.store.playableFile(for: mp3Sound)
        XCTAssertEqual(wavURL.path, "/fake-sleep-assets/cache/white-noise.wav")
        XCTAssertEqual(mp3URL.path, "/fake-sleep-assets/cache/light-rain.mp3")
        let cacheNames = await h.files.names(.cache)
        let wavData = await h.files.data(.cache, name: "white-noise.wav")
        let mp3Data = await h.files.data(.cache, name: "light-rain.mp3")
        XCTAssertEqual(cacheNames, ["light-rain.mp3", "white-noise.wav"])
        XCTAssertEqual(wavData, sleepAssetWAVData(bytes: 40))
        XCTAssertEqual(mp3Data, sleepAssetMP3Data(bytes: 36))
        let downloads = await h.files.names(.downloads)
        XCTAssertEqual(downloads, [])
        let status = await h.store.status()
        XCTAssertEqual(status.downloaded, [])
        XCTAssertEqual(status.cacheBytes, 76)
        XCTAssertTrue(h.diagnostics.containing("sleep.asset:playable:failed").isEmpty)
    }

    func testRemoteFetchAcceptsAudioContentTypeWithoutContainerMagic() async throws {
        let h = SleepAssetHarness()
        let sound = sleepAssetSound("heavy-rain")
        let body = Data([0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08])
        await h.transport.setResponse(h.remoteURL(sound), status: 200,
                                      headers: ["Content-Type": "audio/mpeg; charset=binary"], body: body)

        let url = try await h.store.playableFile(for: sound)
        XCTAssertEqual(url.path, "/fake-sleep-assets/cache/heavy-rain.mp3")
        let cached = await h.files.data(.cache, name: "heavy-rain.mp3")
        XCTAssertEqual(cached, body)
        XCTAssertTrue(h.diagnostics.containing("sleep.asset:playable:failed").isEmpty)
    }

    // MARK: ③ 取流校验（2xx / 非空 / 大小 / HTML / 加密 / 非音频）

    func testRemoteFetchRejectsNon2xxAndLeavesNoFile() async throws {
        for status in [404, 500] {
            let h = SleepAssetHarness()
            let sound = sleepAssetSound("heavy-rain")
            await h.transport.setResponse(h.remoteURL(sound), status: status,
                                          headers: ["Content-Type": "audio/mpeg"],
                                          body: sleepAssetMP3Data(bytes: 32))

            let failure = await expectFailure { try await h.store.playableFile(for: sound) }
            XCTAssertEqual(failure, AppFailure.httpStatus(status))
            let downloads = await h.files.names(.downloads)
            let cache = await h.files.names(.cache)
            let writes = await h.files.writeCalls
            let requests = await h.transport.requests.count
            XCTAssertTrue(downloads.isEmpty)
            XCTAssertTrue(cache.isEmpty)
            XCTAssertTrue(writes.isEmpty)
            XCTAssertEqual(requests, 1)
            XCTAssertTrue(h.diagnostics.contains("sleep.asset:playable:failed:heavy-rain:http\(status)"))
            let current = await h.store.status()
            XCTAssertEqual(current, .empty)
        }
    }

    func testRemoteFetchRejectsMarkup() async throws {
        let html = Data("<!DOCTYPE html><html><body>bad gateway</body></html>".utf8)
        let cases: [(contentType: String, body: Data)] = [
            ("text/html; charset=utf-8", html),
            ("audio/mpeg", html),
            ("audio/mpeg", Data("<?xml version=\"1.0\"?><error/>".utf8)),
        ]
        for testCase in cases {
            let h = SleepAssetHarness()
            let sound = sleepAssetSound("heavy-rain")
            await h.transport.setResponse(h.remoteURL(sound), status: 200,
                                          headers: ["Content-Type": testCase.contentType],
                                          body: testCase.body)

            let failure = await expectFailure { try await h.store.playableFile(for: sound) }
            XCTAssertEqual(failure, AppFailure.fakeHTTP200, "content-type=\(testCase.contentType)")
            let cache = await h.files.names(.cache)
            let writes = await h.files.writeCalls
            XCTAssertTrue(cache.isEmpty)
            XCTAssertTrue(writes.isEmpty)
            XCTAssertTrue(h.diagnostics.contains("sleep.asset:playable:failed:heavy-rain:markup"))
        }
    }

    func testRemoteFetchRejectsEncryptedPackage() async throws {
        let h = SleepAssetHarness()
        let sound = sleepAssetSound("heavy-rain")
        let body = Data("QMC0".utf8) + Data(repeating: 0x00, count: 32)
        await h.transport.setResponse(h.remoteURL(sound), status: 200,
                                      headers: ["Content-Type": "audio/mpeg"], body: body)

        let failure = await expectFailure { try await h.store.playableFile(for: sound) }
        XCTAssertEqual(failure, .encryptedRejected)
        let cache = await h.files.names(.cache)
        let writes = await h.files.writeCalls
        XCTAssertTrue(cache.isEmpty)
        XCTAssertTrue(writes.isEmpty)
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:playable:failed:heavy-rain:encrypted"))
    }

    func testRemoteFetchRejectsEmptyBody() async throws {
        let h = SleepAssetHarness()
        let sound = sleepAssetSound("heavy-rain")
        await h.transport.setResponse(h.remoteURL(sound), status: 200,
                                      headers: ["Content-Type": "audio/mpeg"], body: Data())

        let failure = await expectFailure { try await h.store.playableFile(for: sound) }
        XCTAssertEqual(failure, .decodeFailed)
        let cache = await h.files.names(.cache)
        let writes = await h.files.writeCalls
        XCTAssertTrue(cache.isEmpty)
        XCTAssertTrue(writes.isEmpty)
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:playable:failed:heavy-rain:decode"))
    }

    func testRemoteFetchRejectsNonAudioPayload() async throws {
        let cases: [(contentType: String, body: Data)] = [
            ("application/json", Data("{\"error\":\"upstream\"}".utf8)),
            ("image/png", Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x01])),
            ("text/plain", Data("service unavailable".utf8)),
        ]
        for testCase in cases {
            let h = SleepAssetHarness()
            let sound = sleepAssetSound("heavy-rain")
            await h.transport.setResponse(h.remoteURL(sound), status: 200,
                                          headers: ["Content-Type": testCase.contentType],
                                          body: testCase.body)

            let failure = await expectFailure { try await h.store.playableFile(for: sound) }
            XCTAssertEqual(failure, AppFailure.decodeFailed, "content-type=\(testCase.contentType)")
            let cache = await h.files.names(.cache)
            let writes = await h.files.writeCalls
            XCTAssertTrue(cache.isEmpty)
            XCTAssertTrue(writes.isEmpty)
            XCTAssertTrue(h.diagnostics.contains("sleep.asset:playable:failed:heavy-rain:decode"))
        }
    }

    func testRemoteFetchRejectsOversizeAssetAndAcceptsExactLimit() async throws {
        let h = SleepAssetHarness(maxAssetBytes: 16)
        let tooBig = sleepAssetSound("heavy-rain")
        let exact = sleepAssetSound("light-rain")
        await h.respondMP3(tooBig, bytes: 17)
        await h.respondMP3(exact, bytes: 16)

        let failure = await expectFailure { try await h.store.playableFile(for: tooBig) }
        XCTAssertEqual(failure, .unknown("sleep-asset-too-large"))
        let afterTooBig = await h.files.names(.cache)
        XCTAssertTrue(afterTooBig.isEmpty)
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:playable:failed:heavy-rain:size"))

        let url = try await h.store.playableFile(for: exact)
        XCTAssertEqual(url.path, "/fake-sleep-assets/cache/light-rain.mp3")
        let cache = await h.files.names(.cache)
        let cached = await h.files.data(.cache, name: "light-rain.mp3")
        XCTAssertEqual(cache, ["light-rain.mp3"])
        XCTAssertEqual(cached, sleepAssetMP3Data(bytes: 16))
        let status = await h.store.status()
        XCTAssertEqual(status.cacheBytes, 16)
    }

    func testRemoteFetchTimeoutAndSourceFailureLeaveNoFile() async throws {
        // transport 超时
        let h = SleepAssetHarness()
        let sound = sleepAssetSound("heavy-rain")
        await h.transport.setFailure(h.remoteURL(sound), .timeout)
        let timeoutFailure = await expectFailure { try await h.store.playableFile(for: sound) }
        XCTAssertEqual(timeoutFailure, .timeout)
        let timeoutRequests = await h.transport.requests.count
        let cacheAfterTimeout = await h.files.names(.cache)
        let writesAfterTimeout = await h.files.writeCalls
        XCTAssertEqual(timeoutRequests, 1)
        XCTAssertTrue(cacheAfterTimeout.isEmpty)
        XCTAssertTrue(writesAfterTimeout.isEmpty)
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:playable:failed:heavy-rain:timeout"))

        // source.url 抛错：零请求、不落盘
        let brokenSource = FakeSleepAssetSource(failures: ["light-rain": .unknown("sleep-url")])
        let h2 = SleepAssetHarness(source: brokenSource)
        let brokenSound = sleepAssetSound("light-rain")
        let sourceFailure = await expectFailure { try await h2.store.playableFile(for: brokenSound) }
        XCTAssertEqual(sourceFailure, .unknown("sleep-url"))
        let sourceRequests = await h2.transport.requests.count
        let cacheAfterSource = await h2.files.names(.cache)
        XCTAssertEqual(sourceRequests, 0)
        XCTAssertTrue(cacheAfterSource.isEmpty)
        XCTAssertTrue(h2.diagnostics.contains("sleep.asset:playable:failed:light-rain:source"))
    }

    func testRemoteFetchCacheWriteFailureLeavesNothingAndFails() async throws {
        let h = SleepAssetHarness()
        let sound = sleepAssetSound("heavy-rain")
        await h.respondMP3(sound, bytes: 32)
        await h.files.setWriteFailure(.diskFull, area: .cache, name: "heavy-rain.mp3")

        let failure = await expectFailure { try await h.store.playableFile(for: sound) }
        XCTAssertEqual(failure, .diskFull)
        let cache = await h.files.names(.cache)
        let downloads = await h.files.names(.downloads)
        let requests = await h.transport.requests.count
        XCTAssertTrue(cache.isEmpty)
        XCTAssertTrue(downloads.isEmpty)
        XCTAssertEqual(requests, 1)
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:playable:failed:heavy-rain:disk"))
        let status = await h.store.status()
        XCTAssertEqual(status.cacheBytes, 0)
    }

    // MARK: ② 离线短路

    func testOfflineUndownloadedThrowsOfflineWithoutRequest() async throws {
        let h = SleepAssetHarness(offline: true)
        let sound = sleepAssetSound("heavy-rain")
        await h.respondMP3(sound, bytes: 32)

        let failure = await expectFailure { try await h.store.playableFile(for: sound) }
        XCTAssertEqual(failure, .offline)
        let requests = await h.transport.requests.count
        let writes = await h.files.writeCalls
        let ensureCalls = await h.files.ensureCalls
        let downloads = await h.files.names(.downloads)
        let cache = await h.files.names(.cache)
        XCTAssertEqual(requests, 0)
        XCTAssertTrue(writes.isEmpty)
        XCTAssertEqual(ensureCalls, 0)
        XCTAssertTrue(downloads.isEmpty)
        XCTAssertTrue(cache.isEmpty)
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:playable:offline"))
        let status = await h.store.status()
        XCTAssertEqual(status, .empty)
    }

    func testOfflineDownloadedAndCachedReturnLocalWithoutRequest() async throws {
        let h = SleepAssetHarness(offline: true)
        let downloaded = sleepAssetSound("heavy-rain")
        let cached = sleepAssetSound("white-noise")
        await h.files.seed(.downloads, name: "heavy-rain.mp3", data: sleepAssetMP3Data(bytes: 24))
        await h.files.seed(.cache, name: "white-noise.wav", data: sleepAssetWAVData(bytes: 28))

        let downloadURL = try await h.store.playableFile(for: downloaded)
        let cacheURL = try await h.store.playableFile(for: cached)
        XCTAssertEqual(downloadURL.path, "/fake-sleep-assets/downloads/heavy-rain.mp3")
        XCTAssertEqual(cacheURL.path, "/fake-sleep-assets/cache/white-noise.wav")
        let requests = await h.transport.requests.count
        let touches = await h.files.touchCalls
        XCTAssertEqual(requests, 0)
        XCTAssertEqual(touches, ["cache/white-noise.wav"])
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:playable:download"))
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:playable:cache"))
        XCTAssertTrue(h.diagnostics.containing("sleep.asset:playable:offline").isEmpty)
    }

    // MARK: ④ 下载（写 downloads、删同名 cache、不 trim downloads）

    func testDownloadWritesDownloadsRemovesCacheCopyAndNeverTrimsDownloads() async throws {
        let h = SleepAssetHarness(cacheLimit: 40, maxAssetBytes: 200)
        let sound = sleepAssetSound("heavy-rain")
        // downloads 已有另一条（100B > cacheLimit 也不应被淘汰）；cache 有同名旧副本与另一条
        await h.files.seed(.downloads, name: "light-rain.mp3", data: sleepAssetMP3Data(bytes: 100))
        await h.files.seed(.cache, name: "heavy-rain.mp3", data: sleepAssetMP3Data(bytes: 10))
        await h.files.seed(.cache, name: "light-rain.mp3", data: sleepAssetMP3Data(bytes: 9))
        await h.respondMP3(sound, bytes: 30)

        let result = await h.store.download(sound)
        assertSuccess(result)
        let downloadNames = await h.files.names(.downloads)
        let cacheNames = await h.files.names(.cache)
        let downloadedBody = await h.files.data(.downloads, name: "heavy-rain.mp3")
        let cachedOther = await h.files.data(.cache, name: "light-rain.mp3")
        let requests = await h.transport.requests.map(\.url.absoluteString)
        XCTAssertEqual(downloadNames, ["heavy-rain.mp3", "light-rain.mp3"])
        XCTAssertEqual(cacheNames, ["light-rain.mp3"])
        XCTAssertEqual(downloadedBody, sleepAssetMP3Data(bytes: 30))
        XCTAssertEqual(cachedOther, sleepAssetMP3Data(bytes: 9))
        XCTAssertEqual(requests, [h.remoteURL(sound)], "download 仍走远程取流，不拿 cache 当下载源")
        XCTAssertTrue(h.diagnostics.containing("sleep.asset:cache:trimmed").isEmpty)
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:download:ok:heavy-rain"))
        let status = await h.store.status()
        XCTAssertEqual(status.downloaded, ["heavy-rain", "light-rain"])
        XCTAssertEqual(status.downloading, [])
        XCTAssertEqual(status.downloadBytes, 130)
        XCTAssertEqual(status.cacheBytes, 9)
    }

    func testWavDownloadUsesCatalogExtension() async throws {
        let h = SleepAssetHarness()
        let sound = sleepAssetSound("white-noise")
        await h.respondWAV(sound, bytes: 32)

        let result = await h.store.download(sound)
        assertSuccess(result)
        let downloads = await h.files.names(.downloads)
        let data = await h.files.data(.downloads, name: "white-noise.wav")
        let cache = await h.files.names(.cache)
        let requests = await h.transport.requests.map(\.url.absoluteString)
        XCTAssertEqual(downloads, ["white-noise.wav"])
        XCTAssertEqual(data, sleepAssetWAVData(bytes: 32))
        XCTAssertTrue(cache.isEmpty)
        XCTAssertEqual(requests, [h.remoteURL(sound)])
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:download:ok:white-noise"))
        let status = await h.store.status()
        XCTAssertEqual(status.downloaded, ["white-noise"])
        XCTAssertEqual(status.downloadBytes, 32)
    }

    func testDownloadRejectsInvalidPayloadsAndLeavesNoFile() async throws {
        let html = Data("<!DOCTYPE html><html><body>bad gateway</body></html>".utf8)
        let cases: [(name: String, status: Int, headers: [String: String], body: Data,
                     expected: AppFailure, reason: String)] = [
            ("http500", 500, ["Content-Type": "audio/mpeg"], sleepAssetMP3Data(bytes: 32),
             .httpStatus(500), "http500"),
            ("markup", 200, ["Content-Type": "text/html"], html, .fakeHTTP200, "markup"),
            ("empty", 200, ["Content-Type": "audio/mpeg"], Data(), .decodeFailed, "decode"),
            ("nonAudio", 200, ["Content-Type": "application/json"],
             Data("{\"error\":\"upstream\"}".utf8), .decodeFailed, "decode"),
            ("encrypted", 200, ["Content-Type": "audio/mpeg"],
             Data("QMC0".utf8) + Data(repeating: 0x00, count: 16), .encryptedRejected, "encrypted"),
        ]
        for testCase in cases {
            let h = SleepAssetHarness()
            let sound = sleepAssetSound("heavy-rain")
            // 预置同名 cache 副本：下载失败不得删它、不得标下载
            await h.files.seed(.cache, name: "heavy-rain.mp3", data: sleepAssetMP3Data(bytes: 12))
            await h.transport.setResponse(h.remoteURL(sound), status: testCase.status,
                                          headers: testCase.headers, body: testCase.body)

            let result = await h.store.download(sound)
            XCTAssertEqual(failureOf(result), testCase.expected, "case=\(testCase.name)")
            let downloadNames = await h.files.names(.downloads)
            let cacheNames = await h.files.names(.cache)
            let cacheData = await h.files.data(.cache, name: "heavy-rain.mp3")
            let requests = await h.transport.requests.count
            XCTAssertTrue(downloadNames.isEmpty, "case=\(testCase.name)")
            XCTAssertEqual(cacheNames, ["heavy-rain.mp3"], "case=\(testCase.name)")
            XCTAssertEqual(cacheData, sleepAssetMP3Data(bytes: 12), "case=\(testCase.name)")
            XCTAssertEqual(requests, 1, "case=\(testCase.name)")
            XCTAssertTrue(h.diagnostics.contains("sleep.asset:download:failed:heavy-rain:\(testCase.reason)"),
                          "case=\(testCase.name)")
            let status = await h.store.status()
            XCTAssertEqual(status.downloaded, [], "case=\(testCase.name)")
            XCTAssertEqual(status.downloading, [], "case=\(testCase.name)")
            XCTAssertEqual(status.downloadBytes, 0, "case=\(testCase.name)")
            XCTAssertEqual(status.cacheBytes, 12, "case=\(testCase.name)")
        }
    }

    func testDownloadRejectsOversizeAndAcceptsExactLimit() async throws {
        let h = SleepAssetHarness(maxAssetBytes: 16)
        let tooBig = sleepAssetSound("heavy-rain")
        let exact = sleepAssetSound("white-noise")
        await h.respondMP3(tooBig, bytes: 17)
        await h.respondWAV(exact, bytes: 16)

        let rejected = await h.store.download(tooBig)
        XCTAssertEqual(failureOf(rejected), .unknown("sleep-asset-too-large"))
        let downloadsAfterReject = await h.files.names(.downloads)
        XCTAssertTrue(downloadsAfterReject.isEmpty)
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:download:failed:heavy-rain:size"))

        let accepted = await h.store.download(exact)
        assertSuccess(accepted)
        let downloads = await h.files.names(.downloads)
        let data = await h.files.data(.downloads, name: "white-noise.wav")
        XCTAssertEqual(downloads, ["white-noise.wav"])
        XCTAssertEqual(data, sleepAssetWAVData(bytes: 16))
    }

    func testDownloadTransportSourceAndWriteFailuresLeaveNoFile() async throws {
        // transport 失败
        let h = SleepAssetHarness()
        let sound = sleepAssetSound("heavy-rain")
        await h.transport.setFailure(h.remoteURL(sound), .timeout)
        let timeoutResult = await h.store.download(sound)
        XCTAssertEqual(failureOf(timeoutResult), .timeout)
        let timeoutDownloads = await h.files.names(.downloads)
        XCTAssertTrue(timeoutDownloads.isEmpty)
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:download:failed:heavy-rain:timeout"))
        let timeoutStatus = await h.store.status()
        XCTAssertEqual(timeoutStatus.downloaded, [])
        XCTAssertEqual(timeoutStatus.downloading, [])

        // source.url 失败：零请求
        let brokenSource = FakeSleepAssetSource(failures: ["heavy-rain": .unknown("sleep-url")])
        let h2 = SleepAssetHarness(source: brokenSource)
        let sourceResult = await h2.store.download(sound)
        XCTAssertEqual(failureOf(sourceResult), .unknown("sleep-url"))
        let sourceRequests = await h2.transport.requests.count
        let sourceDownloads = await h2.files.names(.downloads)
        XCTAssertEqual(sourceRequests, 0)
        XCTAssertTrue(sourceDownloads.isEmpty)
        XCTAssertTrue(h2.diagnostics.contains("sleep.asset:download:failed:heavy-rain:source"))

        // 写盘失败：不落文件、不标下载
        let h3 = SleepAssetHarness()
        await h3.respondMP3(sound, bytes: 24)
        await h3.files.setWriteFailure(.diskFull, area: .downloads, name: "heavy-rain.mp3")
        let writeResult = await h3.store.download(sound)
        XCTAssertEqual(failureOf(writeResult), .diskFull)
        let writeDownloads = await h3.files.names(.downloads)
        XCTAssertTrue(writeDownloads.isEmpty)
        XCTAssertTrue(h3.diagnostics.contains("sleep.asset:download:failed:heavy-rain:disk"))
        let writeStatus = await h3.store.status()
        XCTAssertEqual(writeStatus.downloaded, [])
        XCTAssertEqual(writeStatus.downloading, [])
        XCTAssertEqual(writeStatus.downloadBytes, 0)
    }

    func testDownloadSkipsAlreadyDownloadedWithoutRequest() async throws {
        let h = SleepAssetHarness()
        let sound = sleepAssetSound("heavy-rain")
        let existing = sleepAssetMP3Data(bytes: 20)
        await h.files.seed(.downloads, name: "heavy-rain.mp3", data: existing)
        await h.respondMP3(sound, bytes: 32)

        let result = await h.store.download(sound)
        assertSuccess(result)
        let requests = await h.transport.requests.count
        let names = await h.files.names(.downloads)
        let data = await h.files.data(.downloads, name: "heavy-rain.mp3")
        XCTAssertEqual(requests, 0)
        XCTAssertEqual(names, ["heavy-rain.mp3"])
        XCTAssertEqual(data, existing)
        XCTAssertTrue(h.diagnostics.containing("sleep.asset:download:").isEmpty)
        let status = await h.store.status()
        XCTAssertEqual(status.downloaded, ["heavy-rain"])
        XCTAssertEqual(status.downloading, [])
        XCTAssertEqual(status.downloadBytes, 20)
    }

    func testDownloadOfflineFailsWithoutRequest() async throws {
        let h = SleepAssetHarness(offline: true)
        let sound = sleepAssetSound("heavy-rain")
        await h.respondMP3(sound, bytes: 32)

        let result = await h.store.download(sound)
        XCTAssertEqual(failureOf(result), .offline)
        let requests = await h.transport.requests.count
        let writes = await h.files.writeCalls
        let downloads = await h.files.names(.downloads)
        let cache = await h.files.names(.cache)
        XCTAssertEqual(requests, 0)
        XCTAssertTrue(writes.isEmpty)
        XCTAssertTrue(downloads.isEmpty)
        XCTAssertTrue(cache.isEmpty)
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:download:failed:heavy-rain:offline"))
        let status = await h.store.status()
        XCTAssertEqual(status.downloaded, [])
        XCTAssertEqual(status.downloading, [])
    }

    // MARK: ④ downloadCategory（顺序、跳过、失败继续、失败 map）

    func testDownloadCategoryFollowsCatalogOrderSkipsExistingAndContinuesOnFailure() async throws {
        let h = SleepAssetHarness()
        let rain = SleepCatalog.sounds(in: .rain)
        XCTAssertEqual(rain.count, 8)
        let skipped = sleepAssetSound("thunder")
        let failing = sleepAssetSound("heavy-rain")
        await h.files.seed(.downloads, name: "thunder.mp3", data: sleepAssetMP3Data(bytes: 12))
        for sound in rain where sound.id != failing.id {
            await h.respondMP3(sound, bytes: 24)
        }
        await h.transport.setResponse(h.remoteURL(failing), status: 500,
                                      headers: ["Content-Type": "audio/mpeg"],
                                      body: sleepAssetMP3Data(bytes: 24))

        let failures = await h.store.downloadCategory(.rain)
        XCTAssertEqual(failures, [failing.id: AppFailure.httpStatus(500)])

        // 请求顺序 = catalog 顺序（跳过已下载的 thunder），且失败后继续后面的条目
        let expectedRequests = rain.filter { $0.id != skipped.id }.map { h.remoteURL($0) }
        let requests = await h.transport.requests.map(\.url.absoluteString)
        XCTAssertEqual(requests, expectedRequests)

        let expectedDownloaded = Set(rain.map(\.id)).subtracting([failing.id])
        let expectedNames = rain.filter { $0.id != failing.id }.map { "\($0.id.rawValue).mp3" }.sorted()
        let downloadNames = await h.files.names(.downloads)
        XCTAssertEqual(downloadNames, expectedNames)
        XCTAssertFalse(downloadNames.contains("heavy-rain.mp3"))

        let status = await h.store.status()
        XCTAssertEqual(status.downloaded, expectedDownloaded)
        XCTAssertEqual(status.downloading, [])
        XCTAssertEqual(status.downloadBytes, 12 + 24 * 6)
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:category:ok=7,failed=1"))
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:download:failed:heavy-rain:http500"))
        XCTAssertEqual(h.diagnostics.containing("sleep.asset:download:ok:").count, 6)
        XCTAssertFalse(h.diagnostics.contains("sleep.asset:download:ok:thunder"))
    }

    func testDownloadCategorySkipsInFlightDownload() async throws {
        let h = SleepAssetHarness()
        let rain = SleepCatalog.sounds(in: .rain)
        let heldSound = sleepAssetSound("heavy-rain")
        for sound in rain {
            await h.respondMP3(sound, bytes: 24)
        }
        await h.transport.hold(h.remoteURL(heldSound))
        let events = await h.transport.requestEvents()
        let store = h.store

        let firstDownload = Task { await store.download(heldSound) }
        var iterator = events.makeAsyncIterator()
        let firstRequest = await iterator.next()
        XCTAssertEqual(firstRequest?.url.absoluteString, h.remoteURL(heldSound))
        let statusWhileHeld = await store.status()
        XCTAssertEqual(statusWhileHeld.downloading, ["heavy-rain"])

        // 整类下载：跳过下载中的 heavy-rain（不再发请求、不计失败），其余照常顺序下载
        let failures = await store.downloadCategory(.rain)
        XCTAssertTrue(failures.isEmpty)
        let allRequests = await h.transport.requests
        let heldRequests = allRequests.filter { $0.url.absoluteString == h.remoteURL(heldSound) }.count
        XCTAssertEqual(heldRequests, 1)
        let duringNames = await h.files.names(.downloads)
        XCTAssertEqual(duringNames.count, 7)
        XCTAssertFalse(duringNames.contains("heavy-rain.mp3"))
        XCTAssertEqual(h.diagnostics.containing("sleep.asset:category:"),
                       ["sleep.asset:category:ok=8,failed=0"])

        await h.transport.releaseHeld()
        let heldResult = await firstDownload.value
        assertSuccess(heldResult)
        let finalNames = await h.files.names(.downloads)
        let finalStatus = await store.status()
        XCTAssertEqual(finalNames.count, 8)
        XCTAssertEqual(finalStatus.downloaded, Set(rain.map(\.id)))
        XCTAssertEqual(finalStatus.downloading, [])
        XCTAssertEqual(h.diagnostics.containing("sleep.asset:download:ok:heavy-rain").count, 1)
    }

    func testDownloadCategoryOfflineFailsAllWithoutRequests() async throws {
        let h = SleepAssetHarness(offline: true)
        await h.files.seed(.downloads, name: "white-noise.wav", data: sleepAssetWAVData(bytes: 20))

        let failures = await h.store.downloadCategory(.noise)
        let expected: [SleepSoundID: AppFailure] = [
            "pink-noise": .offline,
            "brown-noise": .offline,
        ]
        XCTAssertEqual(failures, expected)
        let requests = await h.transport.requests.count
        let downloads = await h.files.names(.downloads)
        XCTAssertEqual(requests, 0)
        XCTAssertEqual(downloads, ["white-noise.wav"])
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:category:ok=1,failed=2"))
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:download:failed:pink-noise:offline"))
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:download:failed:brown-noise:offline"))
        let status = await h.store.status()
        XCTAssertEqual(status.downloaded, ["white-noise"])
        XCTAssertEqual(status.downloadBytes, 20)
    }

    // MARK: ⑤ 删除 / 清理边界

    func testRemoveSingleDownloadLeavesCacheAndOtherDownloads() async throws {
        let h = SleepAssetHarness()
        await h.files.seed(.downloads, name: "heavy-rain.mp3", data: sleepAssetMP3Data(bytes: 20))
        await h.files.seed(.downloads, name: "light-rain.mp3", data: sleepAssetMP3Data(bytes: 10))
        await h.files.seed(.cache, name: "heavy-rain.mp3", data: sleepAssetMP3Data(bytes: 8))
        await h.files.seed(.cache, name: "thunder.mp3", data: sleepAssetMP3Data(bytes: 6))
        _ = await h.store.refresh()

        await h.store.removeDownload("heavy-rain")
        let downloadsAfterHeavy = await h.files.names(.downloads)
        let cacheAfterHeavy = await h.files.names(.cache)
        let removesAfterHeavy = await h.files.removeCalls
        XCTAssertEqual(downloadsAfterHeavy, ["light-rain.mp3"])
        XCTAssertEqual(cacheAfterHeavy, ["heavy-rain.mp3", "thunder.mp3"])
        XCTAssertEqual(removesAfterHeavy, ["downloads/heavy-rain.mp3"])
        let statusAfterHeavy = await h.store.status()
        XCTAssertEqual(statusAfterHeavy.downloaded, ["light-rain"])
        XCTAssertEqual(statusAfterHeavy.downloadBytes, 10)
        XCTAssertEqual(h.diagnostics.containing("sleep.asset:downloads:removed").count, 1)

        await h.store.removeDownload("light-rain")
        await h.store.removeDownload("light-rain") // 重复删除：no-op，不再发诊断
        let downloadsAtEnd = await h.files.names(.downloads)
        let cacheAtEnd = await h.files.names(.cache)
        XCTAssertTrue(downloadsAtEnd.isEmpty)
        XCTAssertEqual(cacheAtEnd, ["heavy-rain.mp3", "thunder.mp3"])
        let statusAtEnd = await h.store.status()
        XCTAssertEqual(statusAtEnd.downloaded, [])
        XCTAssertEqual(statusAtEnd.downloadBytes, 0)
        XCTAssertEqual(statusAtEnd.cacheBytes, 14)
        XCTAssertEqual(h.diagnostics.containing("sleep.asset:downloads:removed").count, 2)
    }

    func testRemoveDownloadUnknownIDIsNoOp() async throws {
        let h = SleepAssetHarness()
        await h.files.seed(.downloads, name: "heavy-rain.mp3", data: sleepAssetMP3Data(bytes: 20))
        await h.files.seed(.downloads, name: "mystery.mp3", data: sleepAssetMP3Data(bytes: 7))
        _ = await h.store.refresh()

        await h.store.removeDownload("not-a-sound")
        let namesAfterUnknown = await h.files.names(.downloads)
        let removesAfterUnknown = await h.files.removeCalls
        XCTAssertEqual(namesAfterUnknown, ["heavy-rain.mp3", "mystery.mp3"])
        XCTAssertTrue(removesAfterUnknown.isEmpty)
        XCTAssertTrue(h.diagnostics.containing("sleep.asset:downloads:removed").isEmpty)
        let status = await h.store.status()
        XCTAssertEqual(status.downloaded, ["heavy-rain"])
        XCTAssertEqual(status.downloadBytes, 27, "未知 id 的 playable 文件也计字节")

        // 已知 id 只删自己的文件；未知 id 的 playable 文件保留
        await h.store.removeDownload("heavy-rain")
        let namesAfterKnown = await h.files.names(.downloads)
        XCTAssertEqual(namesAfterKnown, ["mystery.mp3"])
        let statusAfter = await h.store.status()
        XCTAssertEqual(statusAfter.downloaded, [])
        XCTAssertEqual(statusAfter.downloadBytes, 7)
    }

    func testRemoveAllDownloadsKeepsCache() async throws {
        let h = SleepAssetHarness()
        await h.files.seed(.downloads, name: "heavy-rain.mp3", data: sleepAssetMP3Data(bytes: 20))
        await h.files.seed(.downloads, name: "light-rain.mp3", data: sleepAssetMP3Data(bytes: 10))
        await h.files.seed(.cache, name: "thunder.mp3", data: sleepAssetMP3Data(bytes: 6))
        await h.files.seed(.cache, name: "rain-on-window.mp3", data: sleepAssetMP3Data(bytes: 7))
        _ = await h.store.refresh()

        await h.store.removeAllDownloads()
        let downloads = await h.files.names(.downloads)
        let cache = await h.files.names(.cache)
        let removeAllCalls = await h.files.removeAllCalls
        XCTAssertTrue(downloads.isEmpty)
        XCTAssertEqual(cache, ["rain-on-window.mp3", "thunder.mp3"])
        XCTAssertEqual(removeAllCalls, [.downloads])
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:downloads:removed"))
        let status = await h.store.status()
        XCTAssertEqual(status.downloaded, [])
        XCTAssertEqual(status.downloadBytes, 0)
        XCTAssertEqual(status.cacheBytes, 13)
    }

    func testClearCacheKeepsDownloadsAndZeroesCacheUsage() async throws {
        let h = SleepAssetHarness()
        await h.files.seed(.downloads, name: "heavy-rain.mp3", data: sleepAssetMP3Data(bytes: 20))
        await h.files.seed(.downloads, name: "light-rain.mp3", data: sleepAssetMP3Data(bytes: 10))
        await h.files.seed(.cache, name: "thunder.mp3", data: sleepAssetMP3Data(bytes: 6))
        await h.files.seed(.cache, name: "rain-on-window.mp3", data: sleepAssetMP3Data(bytes: 7))
        await h.files.seed(.cache, name: "notes.txt", data: Data("keep out".utf8))
        _ = await h.store.refresh()

        await h.store.clearCache()
        let downloads = await h.files.names(.downloads)
        let cache = await h.files.names(.cache)
        let removeAllCalls = await h.files.removeAllCalls
        XCTAssertEqual(downloads, ["heavy-rain.mp3", "light-rain.mp3"])
        XCTAssertTrue(cache.isEmpty)
        XCTAssertEqual(removeAllCalls, [.cache])
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:cache:cleared"))
        let status = await h.store.status()
        XCTAssertEqual(status.downloaded, ["heavy-rain", "light-rain"])
        XCTAssertEqual(status.downloadBytes, 30)
        XCTAssertEqual(status.cacheBytes, 0)
    }

    // MARK: ③ LRU 淘汰 / 上限

    func testCacheTrimEvictsOldestFirstUntilUnderLimit() async throws {
        let h = SleepAssetHarness(cacheLimit: 100)
        // 旧 cache：45 + 40 + 15 = 100；新取 60 → 160，按 mtime 升序删到 ≤100
        await h.files.seed(.cache, name: "light-rain.mp3", data: sleepAssetMP3Data(bytes: 45),
                           modifiedAt: Date(timeIntervalSince1970: 100))
        await h.files.seed(.cache, name: "thunder.mp3", data: sleepAssetMP3Data(bytes: 40),
                           modifiedAt: Date(timeIntervalSince1970: 200))
        await h.files.seed(.cache, name: "rain-on-window.mp3", data: sleepAssetMP3Data(bytes: 15),
                           modifiedAt: Date(timeIntervalSince1970: 300))
        let fetched = sleepAssetSound("heavy-rain")
        await h.respondMP3(fetched, bytes: 60)

        let url = try await h.store.playableFile(for: fetched)
        XCTAssertEqual(url.path, "/fake-sleep-assets/cache/heavy-rain.mp3")
        let cache = await h.files.names(.cache)
        let removes = await h.files.removeCalls
        XCTAssertEqual(cache, ["heavy-rain.mp3", "rain-on-window.mp3"])
        XCTAssertEqual(removes, ["cache/light-rain.mp3", "cache/thunder.mp3"])
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:cache:trimmed=2"))
        let status = await h.store.status()
        XCTAssertEqual(status.cacheBytes, 75)
        XCTAssertEqual(status.downloaded, [])
    }

    func testCacheHitTouchProtectsEntryFromEviction() async throws {
        let h = SleepAssetHarness(cacheLimit: 100)
        await h.files.seed(.cache, name: "light-rain.mp3", data: sleepAssetMP3Data(bytes: 40),
                           modifiedAt: Date(timeIntervalSince1970: 100))
        await h.files.seed(.cache, name: "heavy-rain.mp3", data: sleepAssetMP3Data(bytes: 40),
                           modifiedAt: Date(timeIntervalSince1970: 200))
        await h.files.seed(.cache, name: "thunder.mp3", data: sleepAssetMP3Data(bytes: 10),
                           modifiedAt: Date(timeIntervalSince1970: 300))
        let touched = sleepAssetSound("light-rain")
        let fetched = sleepAssetSound("rain-on-window")
        await h.respondMP3(fetched, bytes: 30)

        // 命中最早的一条 → touch 让它变最新
        let hitURL = try await h.store.playableFile(for: touched)
        XCTAssertEqual(hitURL.path, "/fake-sleep-assets/cache/light-rain.mp3")
        let touches = await h.files.touchCalls
        XCTAssertEqual(touches, ["cache/light-rain.mp3"])

        // 再取 30B：40+40+10+30 = 120；最早变成 heavy-rain(200) → 删它后 80 ≤ 100
        _ = try await h.store.playableFile(for: fetched)
        let cache = await h.files.names(.cache)
        let removes = await h.files.removeCalls
        XCTAssertEqual(cache, ["light-rain.mp3", "rain-on-window.mp3", "thunder.mp3"])
        XCTAssertEqual(removes, ["cache/heavy-rain.mp3"])
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:cache:trimmed=1"))
        let status = await h.store.status()
        XCTAssertEqual(status.cacheBytes, 80)
    }

    func testEvictionNeverTouchesDownloads() async throws {
        let h = SleepAssetHarness(cacheLimit: 50)
        await h.files.seed(.downloads, name: "heavy-rain.mp3", data: sleepAssetMP3Data(bytes: 80))
        await h.files.seed(.downloads, name: "white-noise.wav", data: sleepAssetWAVData(bytes: 60))
        await h.files.seed(.cache, name: "light-rain.mp3", data: sleepAssetMP3Data(bytes: 40),
                           modifiedAt: Date(timeIntervalSince1970: 100))
        let fetched = sleepAssetSound("thunder")
        await h.respondMP3(fetched, bytes: 30)

        _ = try await h.store.playableFile(for: fetched)
        let downloads = await h.files.names(.downloads)
        let cache = await h.files.names(.cache)
        let removes = await h.files.removeCalls
        XCTAssertEqual(downloads, ["heavy-rain.mp3", "white-noise.wav"])
        XCTAssertEqual(cache, ["thunder.mp3"])
        XCTAssertEqual(removes, ["cache/light-rain.mp3"])
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:cache:trimmed=1"))
        let status = await h.store.status()
        XCTAssertEqual(status.downloaded, ["heavy-rain", "white-noise"])
        XCTAssertEqual(status.downloadBytes, 140)
        XCTAssertEqual(status.cacheBytes, 30)
    }

    // MARK: ⑥ 占用统计 / refresh

    func testUsageCountsOnlyPlayableExtensionsAndKnownDownloadedIDs() async throws {
        let h = SleepAssetHarness()
        await h.files.seed(.downloads, name: "heavy-rain.mp3", data: sleepAssetMP3Data(bytes: 10))
        await h.files.seed(.downloads, name: "white-noise.wav", data: sleepAssetWAVData(bytes: 20))
        // 已知 id 但扩展名与 catalog 不符：不计 downloaded，但 playable 字节仍计
        await h.files.seed(.downloads, name: "rain-on-window.wav", data: sleepAssetWAVData(bytes: 9))
        await h.files.seed(.downloads, name: "unknown-sound.mp3", data: sleepAssetMP3Data(bytes: 5))
        await h.files.seed(.downloads, name: "notes.txt", data: Data(repeating: 0x41, count: 100))
        await h.files.seed(.cache, name: "light-rain.mp3", data: sleepAssetMP3Data(bytes: 30))
        await h.files.seed(.cache, name: "ghost-sound.mp3", data: sleepAssetMP3Data(bytes: 7))
        await h.files.seed(.cache, name: "cover.jpg", data: Data(repeating: 0x42, count: 50))

        let status = await h.store.refresh()
        XCTAssertEqual(status.downloaded, ["heavy-rain", "white-noise"])
        XCTAssertEqual(status.downloading, [])
        XCTAssertEqual(status.downloadBytes, 10 + 20 + 9 + 5)
        XCTAssertEqual(status.cacheBytes, 30 + 7)
        XCTAssertEqual(h.diagnostics.containing("sleep.asset:refresh:"),
                       ["sleep.asset:refresh:downloaded=2,cacheBytes=37"])
        let direct = await h.store.status()
        XCTAssertEqual(direct, status)
    }

    func testRefreshScansExistingFilesAndEmitsOnlyOnChange() async throws {
        let h = SleepAssetHarness()
        await h.files.seed(.downloads, name: "heavy-rain.mp3", data: sleepAssetMP3Data(bytes: 25))
        await h.files.seed(.cache, name: "white-noise.wav", data: sleepAssetWAVData(bytes: 35))

        let stream = await h.store.changes()
        let (collector, log) = startStatusCollector(stream)
        _ = await waitUntil { await log.count >= 1 }
        let first = await log.statuses
        XCTAssertEqual(first, [.empty])

        let refreshed = await h.store.refresh()
        XCTAssertEqual(refreshed.downloaded, ["heavy-rain"])
        XCTAssertEqual(refreshed.downloadBytes, 25)
        XCTAssertEqual(refreshed.cacheBytes, 35)
        _ = await waitUntil { await log.count >= 2 }

        // 无变化再 refresh：不再 emit
        let again = await h.store.refresh()
        XCTAssertEqual(again, refreshed)
        do {
            try await Task.sleep(for: .milliseconds(40))
        } catch {
            XCTFail("sleep 被取消：\(error)")
        }
        let events = await log.statuses
        collector.cancel()
        await collector.value
        XCTAssertEqual(events, [.empty, refreshed])
        let ensureCalls = await h.files.ensureCalls
        XCTAssertEqual(ensureCalls, 1, "ensureDirectories 成功一次后不重复调用")
        XCTAssertEqual(h.diagnostics.containing("sleep.asset:refresh:"),
                       ["sleep.asset:refresh:downloaded=1,cacheBytes=35",
                        "sleep.asset:refresh:downloaded=1,cacheBytes=35"])
    }

    // MARK: ⑥ changes() 状态流

    func testStatusChangesEmittedAcrossDownloadRemoveAndClear() async throws {
        let h = SleepAssetHarness()
        await h.files.seed(.downloads, name: "light-rain.mp3", data: sleepAssetMP3Data(bytes: 100))
        await h.files.seed(.cache, name: "thunder.mp3", data: sleepAssetMP3Data(bytes: 50))
        let fetched = sleepAssetSound("heavy-rain")
        await h.respondMP3(fetched, bytes: 30)

        let stream = await h.store.changes()
        let (collector, log) = startStatusCollector(stream)
        _ = await waitUntil { await log.count >= 1 }

        let refreshed = await h.store.refresh()
        XCTAssertEqual(refreshed, SleepAssetStatus(downloaded: ["light-rain"],
                                                   downloadBytes: 100, cacheBytes: 50))
        _ = await waitUntil { await log.count >= 2 }

        // cache 命中只 touch：不改状态、不 emit
        _ = try await h.store.playableFile(for: sleepAssetSound("thunder"))
        do {
            try await Task.sleep(for: .milliseconds(40))
        } catch {
            XCTFail("sleep 被取消：\(error)")
        }
        let afterCacheHit = await log.statuses
        XCTAssertEqual(afterCacheHit, [.empty, refreshed])

        // download：先发 downloading，再发完成
        let result = await h.store.download(fetched)
        assertSuccess(result)
        _ = await waitUntil { await log.count >= 4 }
        do {
            try await Task.sleep(for: .milliseconds(40))
        } catch {
            XCTFail("sleep 被取消：\(error)")
        }
        let afterDownload = await log.statuses
        XCTAssertEqual(afterDownload.count, 4)
        XCTAssertEqual(afterDownload[0], .empty)
        XCTAssertEqual(afterDownload[1], refreshed)
        XCTAssertEqual(afterDownload[2], SleepAssetStatus(downloaded: ["light-rain"],
                                                         downloading: ["heavy-rain"],
                                                         downloadBytes: 100, cacheBytes: 50))
        XCTAssertEqual(afterDownload[3], SleepAssetStatus(downloaded: ["heavy-rain", "light-rain"],
                                                         downloadBytes: 130, cacheBytes: 50))

        await h.store.removeDownload("light-rain")
        _ = await waitUntil { await log.count >= 5 }
        await h.store.clearCache()
        _ = await waitUntil { await log.count >= 6 }
        await h.store.removeAllDownloads()
        _ = await waitUntil { await log.count >= 7 }
        do {
            try await Task.sleep(for: .milliseconds(40))
        } catch {
            XCTFail("sleep 被取消：\(error)")
        }
        let finalEvents = await log.statuses
        collector.cancel()
        await collector.value
        XCTAssertEqual(finalEvents.count, 7)
        XCTAssertEqual(finalEvents[4], SleepAssetStatus(downloaded: ["heavy-rain"],
                                                       downloadBytes: 30, cacheBytes: 50))
        XCTAssertEqual(finalEvents[5], SleepAssetStatus(downloaded: ["heavy-rain"],
                                                       downloadBytes: 30, cacheBytes: 0))
        XCTAssertEqual(finalEvents[6], .empty)
    }

    // MARK: ⑦ 同 id in-flight 合并

    func testSameSoundConcurrentPlayableRequestsShareOneFetch() async throws {
        let h = SleepAssetHarness()
        let sound = sleepAssetSound("heavy-rain")
        await h.respondMP3(sound, bytes: 40)
        await h.transport.hold(h.remoteURL(sound))
        let events = await h.transport.requestEvents()
        let store = h.store

        let first = Task { try await store.playableFile(for: sound) }
        var iterator = events.makeAsyncIterator()
        let firstRequest = await iterator.next()
        XCTAssertEqual(firstRequest?.url.absoluteString, h.remoteURL(sound))

        let second = Task { try await store.playableFile(for: sound) }
        do {
            try await Task.sleep(for: .milliseconds(60))
        } catch {
            XCTFail("sleep 被取消：\(error)")
        }
        let requestsWhileHeld = await h.transport.requests.count
        XCTAssertEqual(requestsWhileHeld, 1, "同 id 并发 playable 应合并为一次取流")
        await h.transport.releaseHeld()

        let url1 = try await first.value
        let url2 = try await second.value
        XCTAssertEqual(url1, url2)
        XCTAssertEqual(url1.path, "/fake-sleep-assets/cache/heavy-rain.mp3")
        let requests = await h.transport.requests.count
        let writes = await h.files.writeCalls
        XCTAssertEqual(requests, 1)
        XCTAssertEqual(writes, ["cache/heavy-rain.mp3"])
        XCTAssertEqual(h.diagnostics.containing("sleep.asset:playable:remote").count, 1)
        XCTAssertTrue(h.diagnostics.containing("sleep.asset:playable:cache").isEmpty,
                      "第二个调用应 join in-flight，而不是等第一个写完后走 cache 命中")
        let status = await h.store.status()
        XCTAssertEqual(status.cacheBytes, 40)
        XCTAssertEqual(status.downloaded, [])
    }

    func testConcurrentPlayableRequestsShareOneFailedFetch() async throws {
        let h = SleepAssetHarness()
        let sound = sleepAssetSound("heavy-rain")
        await h.transport.setResponse(h.remoteURL(sound), status: 503,
                                      headers: ["Content-Type": "text/plain"],
                                      body: Data("unavailable".utf8))
        await h.transport.hold(h.remoteURL(sound))
        let events = await h.transport.requestEvents()
        let store = h.store

        let first = Task { try await store.playableFile(for: sound) }
        var iterator = events.makeAsyncIterator()
        _ = await iterator.next()
        let second = Task { try await store.playableFile(for: sound) }
        do {
            try await Task.sleep(for: .milliseconds(60))
        } catch {
            XCTFail("sleep 被取消：\(error)")
        }
        let requestsWhileHeld = await h.transport.requests.count
        XCTAssertEqual(requestsWhileHeld, 1)
        await h.transport.releaseHeld()

        let failure1 = await expectFailure { try await first.value }
        let failure2 = await expectFailure { try await second.value }
        XCTAssertEqual(failure1, .httpStatus(503))
        XCTAssertEqual(failure2, .httpStatus(503))
        let requests = await h.transport.requests.count
        let cache = await h.files.names(.cache)
        XCTAssertEqual(requests, 1)
        XCTAssertTrue(cache.isEmpty)
        XCTAssertEqual(h.diagnostics.containing("sleep.asset:playable:failed:heavy-rain:http503").count, 1)
    }

    func testConcurrentDownloadCallsShareOneTransfer() async throws {
        let h = SleepAssetHarness()
        let sound = sleepAssetSound("heavy-rain")
        await h.respondMP3(sound, bytes: 30)
        await h.transport.hold(h.remoteURL(sound))
        let events = await h.transport.requestEvents()
        let store = h.store

        let first = Task { await store.download(sound) }
        var iterator = events.makeAsyncIterator()
        _ = await iterator.next()
        let second = Task { await store.download(sound) }
        do {
            try await Task.sleep(for: .milliseconds(60))
        } catch {
            XCTFail("sleep 被取消：\(error)")
        }
        let requestsWhileHeld = await h.transport.requests.count
        XCTAssertEqual(requestsWhileHeld, 1)
        let statusWhileHeld = await store.status()
        XCTAssertEqual(statusWhileHeld.downloading, ["heavy-rain"])
        XCTAssertEqual(statusWhileHeld.downloaded, [])

        await h.transport.releaseHeld()
        let firstResult = await first.value
        let secondResult = await second.value
        assertSuccess(firstResult)
        assertSuccess(secondResult)
        let requests = await h.transport.requests.count
        let downloads = await h.files.names(.downloads)
        let writes = await h.files.writeCalls
        XCTAssertEqual(requests, 1)
        XCTAssertEqual(downloads, ["heavy-rain.mp3"])
        XCTAssertEqual(writes, ["downloads/heavy-rain.mp3"])
        XCTAssertEqual(h.diagnostics.containing("sleep.asset:download:ok:heavy-rain").count, 1)
        let status = await h.store.status()
        XCTAssertEqual(status.downloaded, ["heavy-rain"])
        XCTAssertEqual(status.downloading, [])
        XCTAssertEqual(status.downloadBytes, 30)
    }

    // MARK: 下载与取流同 sound 并发（避免双请求 / 返回随后被删的 cache 路径）

    func testPlayableWhileDownloadingJoinsDownloadInsteadOfSecondRequest() async throws {
        let h = SleepAssetHarness()
        let sound = sleepAssetSound("heavy-rain")
        await h.respondMP3(sound, bytes: 30)
        await h.transport.hold(h.remoteURL(sound))
        let events = await h.transport.requestEvents()
        let store = h.store

        let download = Task { await store.download(sound) }
        var iterator = events.makeAsyncIterator()
        let firstRequest = await iterator.next()
        XCTAssertEqual(firstRequest?.url.absoluteString, h.remoteURL(sound))
        let statusWhileDownloading = await store.status()
        XCTAssertEqual(statusWhileDownloading.downloading, ["heavy-rain"])

        let playable = Task { try await store.playableFile(for: sound) }
        do {
            try await Task.sleep(for: .milliseconds(60))
        } catch {
            XCTFail("sleep 被取消：\(error)")
        }
        let requestsWhileHeld = await h.transport.requests.count
        XCTAssertEqual(requestsWhileHeld, 1, "下载中取流应等同一下载，不再发第二次请求")
        await h.transport.releaseHeld()

        let downloadResult = await download.value
        assertSuccess(downloadResult)
        let url = try await playable.value
        XCTAssertEqual(url.path, "/fake-sleep-assets/downloads/heavy-rain.mp3")
        let requests = await h.transport.requests.count
        let writes = await h.files.writeCalls
        let cache = await h.files.names(.cache)
        XCTAssertEqual(requests, 1)
        XCTAssertEqual(writes, ["downloads/heavy-rain.mp3"])
        XCTAssertTrue(cache.isEmpty)
        XCTAssertTrue(h.diagnostics.containing("sleep.asset:playable:download").count >= 1)
        XCTAssertTrue(h.diagnostics.containing("sleep.asset:playable:cache").isEmpty)
        XCTAssertTrue(h.diagnostics.containing("sleep.asset:playable:remote").isEmpty)
        let status = await store.status()
        XCTAssertEqual(status.downloaded, ["heavy-rain"])
        XCTAssertEqual(status.downloading, [])
        XCTAssertEqual(status.downloadBytes, 30)
    }

    func testPlayableFetchFinishingDuringDownloadReturnsDownloadsPathWithoutStaleCache() async throws {
        let h = SleepAssetHarness()
        let sound = sleepAssetSound("heavy-rain")
        await h.respondMP3(sound, bytes: 30)
        await h.transport.hold(h.remoteURL(sound))
        let events = await h.transport.requestEvents()
        let store = h.store

        let playable = Task { try await store.playableFile(for: sound) }
        var iterator = events.makeAsyncIterator()
        let playableRequest = await iterator.next()
        XCTAssertEqual(playableRequest?.url.absoluteString, h.remoteURL(sound))

        // 取流在途时又点了下载：download 仍走自己的远程请求（不把 cache 当下载源）
        let download = Task { await store.download(sound) }
        let downloadRequest = await iterator.next()
        XCTAssertEqual(downloadRequest?.url.absoluteString, h.remoteURL(sound))
        let requestsWhileHeld = await h.transport.requests.count
        XCTAssertEqual(requestsWhileHeld, 2)

        await h.transport.releaseHeld()
        let downloadResult = await download.value
        assertSuccess(downloadResult)
        let url = try await playable.value

        // 无论谁先落盘：取流返回 downloads 路径，刚写的 cache 副本被清掉，不留"返回的 cache 随后被删"竞态
        XCTAssertEqual(url.path, "/fake-sleep-assets/downloads/heavy-rain.mp3")
        let cache = await h.files.names(.cache)
        let downloads = await h.files.names(.downloads)
        let cachedData = await h.files.data(.cache, name: "heavy-rain.mp3")
        XCTAssertTrue(cache.isEmpty)
        XCTAssertEqual(downloads, ["heavy-rain.mp3"])
        XCTAssertNil(cachedData)
        XCTAssertTrue(h.diagnostics.containing("sleep.asset:playable:download").count >= 1)
        XCTAssertTrue(h.diagnostics.containing("sleep.asset:playable:cache").isEmpty)
        let status = await store.status()
        XCTAssertEqual(status.downloaded, ["heavy-rain"])
        XCTAssertEqual(status.downloading, [])
        XCTAssertEqual(status.downloadBytes, 30)
        XCTAssertEqual(status.cacheBytes, 0)
    }

    // MARK: 目录创建失败

    func testEnsureDirectoriesFailureIsReportedAndRetried() async throws {
        let h = SleepAssetHarness()
        let sound = sleepAssetSound("heavy-rain")
        await h.files.setEnsureFailure(.diskFull)

        let empty = await h.store.refresh()
        XCTAssertEqual(empty, .empty)
        XCTAssertTrue(h.diagnostics.contains("sleep.asset:refresh:failed:disk"))
        let failedRefreshEnsureCalls = await h.files.ensureCalls
        XCTAssertEqual(failedRefreshEnsureCalls, 1)

        // refresh 失败不封死：后续操作重试 ensure，成功后下载
        await h.files.setEnsureFailure(nil)
        await h.respondMP3(sound, bytes: 24)
        let result = await h.store.download(sound)
        assertSuccess(result)
        let ensureCalls = await h.files.ensureCalls
        let downloads = await h.files.names(.downloads)
        XCTAssertEqual(ensureCalls, 2)
        XCTAssertEqual(downloads, ["heavy-rain.mp3"])

        // 取流路径 ensure 失败：零请求、不落盘、诊断
        let h2 = SleepAssetHarness()
        await h2.files.setEnsureFailure(.permissionDenied(.files))
        let fetchFailure = await expectFailure { try await h2.store.playableFile(for: sound) }
        XCTAssertEqual(fetchFailure, .permissionDenied(.files))
        let h2Requests = await h2.transport.requests.count
        let h2Cache = await h2.files.names(.cache)
        XCTAssertEqual(h2Requests, 0)
        XCTAssertTrue(h2Cache.isEmpty)
        XCTAssertTrue(h2.diagnostics.contains("sleep.asset:playable:failed:heavy-rain:permission"))

        // 下载路径 ensure 失败
        let downloadResult = await h2.store.download(sound)
        XCTAssertEqual(failureOf(downloadResult), .permissionDenied(.files))
        let h2Writes = await h2.files.writeCalls
        XCTAssertTrue(h2Writes.isEmpty)
        XCTAssertTrue(h2.diagnostics.contains("sleep.asset:download:failed:heavy-rain:permission"))
    }

    // MARK: 预热（12-21 拍板 Z-4：只写 cache、不标下载、并发 ≤2、同 id 单飞、与点播共享 in-flight、离线跳过、失败静默）

    func testPrefetchPopulatesCacheOnlyAndSkipsDownloadsOrCache() async throws {
        let h = SleepAssetHarness()
        let downloaded = sleepAssetSound("rain-on-window")
        let cached = sleepAssetSound("heavy-rain")
        let fresh = sleepAssetSound("light-rain")
        await h.files.seed(.downloads, name: "rain-on-window.mp3", data: sleepAssetMP3Data(bytes: 20))
        await h.files.seed(.cache, name: "heavy-rain.mp3", data: sleepAssetMP3Data(bytes: 12))
        await h.respondMP3(fresh, bytes: 32)

        let failures = await h.store.prefetch([downloaded, cached, fresh])

        XCTAssertTrue(failures.isEmpty)
        let cache = await h.files.names(.cache)
        let downloads = await h.files.names(.downloads)
        XCTAssertEqual(cache, ["heavy-rain.mp3", "light-rain.mp3"], "预热只写 cache（已缓存/已下载跳过）")
        XCTAssertEqual(downloads, ["rain-on-window.mp3"], "预热不得写 downloads")
        let requests = await h.transport.requests.map(\.url.absoluteString)
        XCTAssertEqual(requests, [h.remoteURL(fresh)], "只对既未下载也未缓存的 fresh 发请求")
        let freshData = await h.files.data(.cache, name: "light-rain.mp3")
        XCTAssertEqual(freshData, sleepAssetMP3Data(bytes: 32), "预热复用同一校验/落盘")
        let status = await h.store.status()
        XCTAssertEqual(status.downloaded, ["rain-on-window"], "预热不得标 downloaded")
        XCTAssertEqual(status.cacheBytes, 12 + 32)
        XCTAssertFalse(h.diagnostics.contains("sleep.asset:playable:download"),
                       "跳过的已下载项不应产生 playable:download 计数")
    }

    func testPrefetchOfflineSkipsWithoutRequestsOrCache() async throws {
        let h = SleepAssetHarness(offline: true)
        let sounds = [sleepAssetSound("heavy-rain"), sleepAssetSound("light-rain")]

        let failures = await h.store.prefetch(sounds)

        XCTAssertTrue(failures.isEmpty, "离线跳过不算失败（不弹 notice）")
        let requests = await h.transport.requests
        XCTAssertTrue(requests.isEmpty, "离线预热 0 请求")
        let cache = await h.files.names(.cache)
        let downloads = await h.files.names(.downloads)
        XCTAssertTrue(cache.isEmpty)
        XCTAssertTrue(downloads.isEmpty)
    }

    func testPrefetchFailureReturnsFailureWithoutCacheFileOrThrow() async throws {
        let h = SleepAssetHarness()
        let failing = sleepAssetSound("heavy-rain")
        let ok = sleepAssetSound("light-rain")
        await h.respondMP3(failing, status: 503, headers: ["Content-Type": "text/plain"])
        await h.respondMP3(ok, bytes: 24)

        let failures = await h.store.prefetch([failing, ok])

        XCTAssertEqual(failures[failing.id], .httpStatus(503), "预热失败静默返回失败清单（不抛）")
        XCTAssertNil(failures[ok.id])
        let cache = await h.files.names(.cache)
        XCTAssertEqual(cache, ["light-rain.mp3"], "失败的层不落 cache；成功层照常缓存")
        let status = await h.store.status()
        XCTAssertEqual(status.downloaded, [])
        XCTAssertEqual(status.cacheBytes, 24)
    }

    func testPrefetchConcurrencyAtMostTwo() async throws {
        let h = SleepAssetHarness()
        let sounds = ["heavy-rain", "light-rain", "thunder"].map(sleepAssetSound)
        for sound in sounds {
            await h.respondMP3(sound, bytes: 24)
            await h.transport.hold(h.remoteURL(sound))
        }
        let events = await h.transport.requestEvents()
        let store = h.store

        let task = Task { await store.prefetch(sounds) }
        var iterator = events.makeAsyncIterator()
        let first = await iterator.next()
        let second = await iterator.next()
        XCTAssertNotNil(first)
        XCTAssertNotNil(second)
        do {
            try await Task.sleep(for: .milliseconds(60))
        } catch {
            XCTFail("sleep 被取消：\(error)")
        }
        let requestsWhileHeld = await h.transport.requests.count
        XCTAssertEqual(requestsWhileHeld, SleepPolicies.prefetchConcurrency,
                       "同一批最多并发 \(SleepPolicies.prefetchConcurrency) 个取流")
        await h.transport.releaseHeld()

        let failures = await task.value
        XCTAssertTrue(failures.isEmpty)
        let requests = await h.transport.requests.count
        let cache = await h.files.names(.cache)
        XCTAssertEqual(requests, 3)
        XCTAssertEqual(cache, ["heavy-rain.mp3", "light-rain.mp3", "thunder.mp3"])
        let downloads = await h.files.names(.downloads)
        XCTAssertTrue(downloads.isEmpty)
    }

    func testPrefetchAndPlayableShareSingleInFlightFetch() async throws {
        let h = SleepAssetHarness()
        let sound = sleepAssetSound("heavy-rain")
        await h.respondMP3(sound, bytes: 40)
        await h.transport.hold(h.remoteURL(sound))
        let events = await h.transport.requestEvents()
        let store = h.store

        let prefetchTask = Task { await store.prefetch([sound]) }
        var iterator = events.makeAsyncIterator()
        let firstRequest = await iterator.next()
        XCTAssertEqual(firstRequest?.url.absoluteString, h.remoteURL(sound))

        let playTask = Task { try await store.playableFile(for: sound) }
        do {
            try await Task.sleep(for: .milliseconds(60))
        } catch {
            XCTFail("sleep 被取消：\(error)")
        }
        let requestsWhileHeld = await h.transport.requests.count
        XCTAssertEqual(requestsWhileHeld, 1, "预热与点播同 id 必须共享同一次 in-flight 取流")
        await h.transport.releaseHeld()

        let failures = await prefetchTask.value
        let url = try await playTask.value
        XCTAssertTrue(failures.isEmpty)
        XCTAssertEqual(url.path, "/fake-sleep-assets/cache/heavy-rain.mp3")
        let requests = await h.transport.requests.count
        let writes = await h.files.writeCalls
        XCTAssertEqual(requests, 1)
        XCTAssertEqual(writes, ["cache/heavy-rain.mp3"])
        XCTAssertEqual(h.diagnostics.containing("sleep.asset:playable:remote").count, 1)
        XCTAssertTrue(h.diagnostics.containing("sleep.asset:playable:cache").isEmpty)
        let status = await h.store.status()
        XCTAssertEqual(status.downloaded, [])
        XCTAssertEqual(status.cacheBytes, 40)
    }
}
