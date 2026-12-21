import XCTest
import Foundation
import JZCore
@testable import JZDomain

// MARK: - 夹具

private func makeSource(platform: MusicPlatform = .kuwo,
                        raw: String = "1",
                        title: String = "晴天",
                        artists: [String] = ["周杰伦"],
                        album: String = "叶惠美",
                        duration: TimeInterval = 269,
                        coverURL: String? = nil) -> DisplayedTrack {
    DisplayedTrack(id: TrackID(platform: platform.rawValue, raw: raw),
                   title: title, artists: artists, album: album,
                   duration: duration, coverURL: coverURL, platform: platform)
}

private func makeCandidate(for source: DisplayedTrack,
                           cover: String?,
                           title: String? = nil,
                           artists: [String]? = nil,
                           album: String? = nil,
                           duration: TimeInterval? = nil,
                           platform: MusicPlatform = .qq) -> DisplayedTrack {
    DisplayedTrack(id: TrackID(platform: platform.rawValue, raw: "cand-\(cover ?? "-")"),
                   title: title ?? source.title,
                   artists: artists ?? source.artists,
                   album: album ?? source.album,
                   duration: duration ?? source.duration,
                   coverURL: cover,
                   platform: platform)
}

private let goodCover = "https://y.gtimg.cn/music/photo_new/T002R300x300M000good.jpg"
private let otherCover = "https://y.gtimg.cn/music/photo_new/T002R300x300M000other.jpg"

private final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date
    init(_ value: Date = Date(timeIntervalSince1970: 1_800_000_000)) { self.value = value }
    func now() -> Date { lock.withLock { value } }
    func advance(_ seconds: TimeInterval) {
        lock.withLock { value = value.addingTimeInterval(seconds) }
    }
}

private actor FakeCoverFetcher: CoverSourceFetching {
    private var offline = false
    private var localPath: String?
    private var results: [CoverLeg: CoverLegResult] = [:]
    private var delayMs: UInt64 = 0
    private var waitsForGate = false
    private var gate: CheckedContinuation<Void, Never>?
    private(set) var calls: [CoverLeg] = []
    private var active = 0
    private(set) var maxActive = 0

    func configure(offline: Bool = false,
                   localPath: String? = nil,
                   results: [CoverLeg: CoverLegResult] = [:],
                   delayMs: UInt64 = 0,
                   waitsForGate: Bool = false) {
        self.offline = offline
        self.localPath = localPath
        self.results = results
        self.delayMs = delayMs
        self.waitsForGate = waitsForGate
    }

    func setOffline(_ value: Bool) { offline = value }

    func releaseGate() {
        waitsForGate = false
        gate?.resume()
        gate = nil
    }

    func isOffline() async -> Bool { offline }

    func localCoverPath(for track: DisplayedTrack) async -> String? { localPath }

    func candidates(for track: DisplayedTrack, leg: CoverLeg,
                    before deadline: Deadline) async -> CoverLegResult {
        calls.append(leg)
        active += 1
        maxActive = max(maxActive, active)
        if waitsForGate {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                gate = continuation
            }
        }
        if delayMs > 0 {
            try? await Task.sleep(nanoseconds: delayMs * 1_000_000)
        }
        active -= 1
        return results[leg] ?? CoverLegResult()
    }

    func callList() -> [CoverLeg] { calls }
    func maxActiveCount() -> Int { maxActive }
}

private actor MemoryCoverCache: CoverCachePersisting {
    private var state: CoverCacheState
    init(_ state: CoverCacheState = .empty) { self.state = state }
    func loadState() async -> CoverCacheState { state }
    func saveState(_ state: CoverCacheState) async { self.state = state }
    func current() -> CoverCacheState { state }
}

// MARK: - CoverMatch（身份闸）

final class CoverMatchTests: XCTestCase {
    func testExactSameRecordingAccepted() {
        let source = makeSource(title: "你比从前快乐", artists: ["吴宗宪"], album: "吴尽的爱", duration: 236.2)
        let candidate = makeCandidate(for: source, cover: goodCover)
        XCTAssertTrue(CoverMatch.accepts(source: source, candidate: candidate))
        XCTAssertEqual(CoverMatch.pickFirstCoverURL(from: [candidate], for: source), goodCover)
    }

    func testWrongArtistRejected() {
        let source = makeSource(title: "晴天", artists: ["周杰伦"])
        let candidate = makeCandidate(for: source, cover: goodCover, artists: ["林俊杰"])
        XCTAssertFalse(CoverMatch.accepts(source: source, candidate: candidate))
        XCTAssertNil(CoverMatch.pickFirstCoverURL(from: [candidate], for: source))
    }

    func testLiveOrInstrumentalCandidateRejectedForStudioSource() {
        let source = makeSource(title: "晴天", artists: ["周杰伦"])
        let live = makeCandidate(for: source, cover: goodCover, title: "晴天 (Live)")
        let instrumental = makeCandidate(for: source, cover: goodCover, title: "晴天 (伴奏)")
        XCTAssertFalse(CoverMatch.accepts(source: source, candidate: live))
        XCTAssertFalse(CoverMatch.accepts(source: source, candidate: instrumental))
    }

    func testStudioCandidateRejectedForLiveSource() {
        let source = makeSource(title: "阿刁 (Live)", artists: ["张韶涵"])
        let studio = makeCandidate(for: source, cover: goodCover, title: "阿刁")
        XCTAssertFalse(CoverMatch.accepts(source: source, candidate: studio))
    }

    func testEmptyCandidateArtistRejected() {
        let source = makeSource(title: "晴天", artists: ["周杰伦"])
        let candidate = makeCandidate(for: source, cover: goodCover, artists: [])
        XCTAssertFalse(CoverMatch.accepts(source: source, candidate: candidate))
    }

    func testSingerHeadAndLegacyCDNRejected() {
        let source = makeSource(title: "晴天", artists: ["周杰伦"])
        let head = makeCandidate(for: source, cover: "http://imge.kugou.com/singerimg/1.jpg")
        let soft = makeCandidate(for: source, cover: "http://imge.kugou.com/softhead/1.jpg")
        let legacy = makeCandidate(for: source, cover: "http://imge.kugou.com/imgessl/1.jpg")
        XCTAssertFalse(CoverMatch.accepts(source: source, candidate: head))
        XCTAssertFalse(CoverMatch.accepts(source: source, candidate: soft))
        XCTAssertFalse(CoverMatch.accepts(source: source, candidate: legacy))
        XCTAssertNil(CoverMatch.acceptableRemoteURL("http://imge.kugou.com/singerimg/1.jpg"))
    }

    func testDeadURLCandidatesSkipped() {
        let source = makeSource(title: "晴天", artists: ["周杰伦"])
        let dead = makeCandidate(for: source, cover: goodCover)
        let alive = makeCandidate(for: source, cover: otherCover)
        XCTAssertEqual(CoverMatch.pickFirstCoverURL(from: [dead, alive], for: source,
                                                    deadURLs: [goodCover]), otherCover)
    }
}

// MARK: - CoverResolver（单飞/预算/缓存/死链/离线/B站/持久化）

final class CoverResolverTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeResolver(fetcher: FakeCoverFetcher,
                              clock: TestClock,
                              persisting: (any CoverCachePersisting)? = nil) -> CoverResolver {
        CoverResolver(fetcher: fetcher, persisting: persisting, now: { clock.now() })
    }

    func testExistingURLIsCachedWithoutLookupAndFailureMarksDead() async {
        let fetcher = FakeCoverFetcher()
        await fetcher.configure()
        let clock = TestClock(t0)
        let resolver = makeResolver(fetcher: fetcher, clock: clock)
        let source = makeSource(coverURL: nil)
        let query = CoverQuery(track: source, existingURL: "http://y.gtimg.cn/a.jpg")

        let first = await resolver.cover(for: query)
        XCTAssertEqual(first, .remote("https://y.gtimg.cn/a.jpg"))
        let callsAfterFirst = await fetcher.callList()
        XCTAssertTrue(callsAfterFirst.isEmpty, "已有源 URL 不应触发搜索")
        let cachedState = await resolver.currentCacheState()
        XCTAssertEqual(cachedState.successes[query.cacheKey]?.url, "https://y.gtimg.cn/a.jpg")

        // 图片加载失败：拉黑 + 清成功；TrackArtwork 会立刻再解析（直读失败 → 兜底），不得被自己的失败记录挡住。
        await fetcher.configure(results: [
            .qq: CoverLegResult(candidates: [makeCandidate(for: source, cover: "https://y.gtimg.cn/a.jpg")]),
            .itunes: CoverLegResult(candidates: [makeCandidate(for: source, cover: goodCover, platform: .local)]),
        ])
        await resolver.reportImageFailure(urlString: "https://y.gtimg.cn/a.jpg", for: query)
        let stateAfterFailure = await resolver.currentCacheState()
        XCTAssertNotNil(stateAfterFailure.deadURLs["https://y.gtimg.cn/a.jpg"])
        XCTAssertNil(stateAfterFailure.successes[query.cacheKey])
        let knownDead = await resolver.isKnownDeadURL("http://y.gtimg.cn/a.jpg")
        XCTAssertTrue(knownDead, "TrackArtwork 应能查询到已判死 URL，避免重复拉 404")
        let immediate = await resolver.cover(for: query)
        XCTAssertEqual(immediate, .remote(goodCover))
        let calls = await fetcher.callList()
        XCTAssertEqual(calls, [.qq, .itunes], "死链候选被跳过，按预算落到第二腿")

        // 兜底图也失败：拉黑；下次解析不再复用；所有腿都给出死链 → 硬失败缓存 24h（不再风暴）。
        await resolver.reportImageFailure(urlString: goodCover, for: query)
        let afterFallbackFailure = await resolver.cover(for: query)
        XCTAssertEqual(afterFallbackFailure, .none)
        let callsAfterExhausted = await fetcher.callList()
        XCTAssertEqual(callsAfterExhausted, [.qq, .itunes, .qq, .itunes])
        let afterExhausted = await resolver.cover(for: query)
        XCTAssertEqual(afterExhausted, .none)
        let callsWhileCached = await fetcher.callList()
        XCTAssertEqual(callsWhileCached.count, 4, "硬失败落缓存后不再请求")
    }

    func testBilibiliRowNeverFallsBack() async {
        let fetcher = FakeCoverFetcher()
        await fetcher.configure(results: [.qq: CoverLegResult(candidates: [])])
        let resolver = makeResolver(fetcher: fetcher, clock: TestClock(t0))
        let bili = DisplayedTrack(id: TrackID(platform: "bilibili", raw: "music-1"),
                                  title: "雨爱", artists: ["杨丞琳"], album: "",
                                  duration: 0, coverURL: nil, platform: .local)
        let result = await resolver.cover(for: CoverQuery(track: bili))
        XCTAssertEqual(result, .none)
        let calls = await fetcher.callList()
        XCTAssertTrue(calls.isEmpty, "B 站行不得走搜索兜底（FR-HOME-009）")
        let state = await resolver.currentCacheState()
        XCTAssertTrue(state.failures.isEmpty, "B 站行不写失败缓存（不是失败，是策略不允许）")
    }

    func testNeteaseUsesSamePlatformDetailFirstThenQQ() async {
        let fetcher = FakeCoverFetcher()
        let clock = TestClock(t0)
        let resolver = makeResolver(fetcher: fetcher, clock: clock)
        let source = makeSource(platform: .netease, raw: "157588",
                                title: "你比从前快乐", artists: ["吴宗宪"], album: "吴尽的爱", duration: 236.2)
        await fetcher.configure(results: [
            .samePlatformDetail: CoverLegResult(candidates: [makeCandidate(for: source, cover: goodCover,
                                                                            platform: .netease)]),
        ])
        let result = await resolver.cover(for: CoverQuery(track: source))
        XCTAssertEqual(result, .remote(goodCover))
        let calls = await fetcher.callList()
        XCTAssertEqual(calls, [.samePlatformDetail])

        // detail 失败 → 第二腿 QQ；总外部查询仍 ≤2（不再走 iTunes/酷狗）。
        let fetcher2 = FakeCoverFetcher()
        await fetcher2.configure(results: [
            .samePlatformDetail: CoverLegResult(failure: .decodeFailed),
            .qq: CoverLegResult(candidates: []),
        ])
        let resolver2 = makeResolver(fetcher: fetcher2, clock: TestClock(t0))
        let source2 = makeSource(platform: .netease, raw: "3465688742",
                                 title: "晴天", artists: ["Lucky小爱"], album: "晴天", duration: 279)
        let result2 = await resolver2.cover(for: CoverQuery(track: source2))
        XCTAssertEqual(result2, .none)
        let calls2 = await fetcher2.callList()
        XCTAssertEqual(calls2, [.samePlatformDetail, .qq])
    }

    func testStrictIdentityGateFallsThroughToNextLeg() async {
        let fetcher = FakeCoverFetcher()
        let clock = TestClock(t0)
        let resolver = makeResolver(fetcher: fetcher, clock: clock)
        let source = makeSource(platform: .kuwo, raw: "42", title: "晴天", artists: ["周杰伦"])
        await fetcher.configure(results: [
            // QQ 结果：不同歌手 + Live 版，均不得贴图。
            .qq: CoverLegResult(candidates: [
                makeCandidate(for: source, cover: goodCover, artists: ["林俊杰"]),
                makeCandidate(for: source, cover: otherCover, title: "晴天 (Live)"),
            ]),
            .itunes: CoverLegResult(candidates: [makeCandidate(for: source, cover: goodCover, platform: .local)]),
        ])
        let result = await resolver.cover(for: CoverQuery(track: source))
        XCTAssertEqual(result, .remote(goodCover))
        let calls = await fetcher.callList()
        XCTAssertEqual(calls, [.qq, .itunes])
    }

    func testHardFailureCachedFor24Hours() async {
        let fetcher = FakeCoverFetcher()
        await fetcher.configure() // 所有腿都空（正常返回、无匹配）
        let clock = TestClock(t0)
        let resolver = makeResolver(fetcher: fetcher, clock: clock)
        let source = makeSource(platform: .kuwo, raw: "hard")
        let query = CoverQuery(track: source)

        let first = await resolver.cover(for: query)
        XCTAssertEqual(first, .none)
        let firstCalls = await fetcher.callList()
        XCTAssertEqual(firstCalls, [.qq, .itunes], "默认预算 2 腿：酷我 = QQ + iTunes")
        let state = await resolver.currentCacheState()
        XCTAssertEqual(state.failures[query.cacheKey]?.kind, .hard)

        let second = await resolver.cover(for: query)
        XCTAssertEqual(second, .none)
        let callsWhileCached = await fetcher.callList()
        XCTAssertEqual(callsWhileCached.count, 2, "硬失败 24h 内不重跑搜索")

        clock.advance(24 * 3600 + 1)
        _ = await resolver.cover(for: query)
        let callsAfterTTL = await fetcher.callList()
        XCTAssertEqual(callsAfterTTL.count, 4, "24h 后可重试（再走 2 腿）")
    }

    func testTransientFailureBacksOff5mThen30m() async {
        let fetcher = FakeCoverFetcher()
        await fetcher.configure(results: [
            .qq: CoverLegResult(failure: .timeout),
            .itunes: CoverLegResult(failure: .timeout),
        ])
        let clock = TestClock(t0)
        let resolver = makeResolver(fetcher: fetcher, clock: clock)
        let source = makeSource(platform: .kuwo, raw: "transient")
        let query = CoverQuery(track: source)

        _ = await resolver.cover(for: query)
        let callsAfterFirst = await fetcher.callList()
        XCTAssertEqual(callsAfterFirst.count, 2)
        let state1 = await resolver.currentCacheState()
        XCTAssertEqual(state1.failures[query.cacheKey]?.kind, .transient)
        XCTAssertEqual(state1.failures[query.cacheKey]?.attempts, 1)

        // 4 分钟内不重试。
        clock.advance(4 * 60)
        _ = await resolver.cover(for: query)
        let callsInBackoff = await fetcher.callList()
        XCTAssertEqual(callsInBackoff.count, 2)

        // 5 分钟后第二次失败：退避升到 30 分钟。
        clock.advance(61)
        _ = await resolver.cover(for: query)
        let callsAfterSecond = await fetcher.callList()
        XCTAssertEqual(callsAfterSecond.count, 4)
        let state2 = await resolver.currentCacheState()
        XCTAssertEqual(state2.failures[query.cacheKey]?.attempts, 2)

        clock.advance(29 * 60)
        _ = await resolver.cover(for: query)
        let callsDuringLongBackoff = await fetcher.callList()
        XCTAssertEqual(callsDuringLongBackoff.count, 4, "30 分钟内不重试")
        clock.advance(61)
        _ = await resolver.cover(for: query)
        let callsAfterLongBackoff = await fetcher.callList()
        XCTAssertEqual(callsAfterLongBackoff.count, 6)
    }

    func testOfflineShortCircuitsWithoutFetchOrFailureCache() async {
        let fetcher = FakeCoverFetcher()
        await fetcher.configure(offline: true)
        let clock = TestClock(t0)
        let resolver = makeResolver(fetcher: fetcher, clock: clock)
        let source = makeSource(platform: .kuwo, raw: "offline")
        let query = CoverQuery(track: source)

        let offlineResult = await resolver.cover(for: query)
        XCTAssertEqual(offlineResult, .none)
        let callsOffline = await fetcher.callList()
        XCTAssertTrue(callsOffline.isEmpty)
        let offlineState = await resolver.currentCacheState()
        XCTAssertNil(offlineState.failures[query.cacheKey], "离线不写失败缓存（恢复网络后还能解析）")

        await fetcher.setOffline(false)
        await fetcher.configure(results: [
            .qq: CoverLegResult(candidates: [makeCandidate(for: source, cover: goodCover)]),
        ])
        let onlineResult = await resolver.cover(for: query)
        XCTAssertEqual(onlineResult, .remote(goodCover))
    }

    func testLocalSidecarReturnedBeforeNetwork() async {
        let fetcher = FakeCoverFetcher()
        await fetcher.configure(localPath: "Download/Cover/晴天 - 周杰伦.jpg")
        let resolver = makeResolver(fetcher: fetcher, clock: TestClock(t0))
        let source = makeSource(platform: .kuwo, raw: "local", coverURL: nil)
        let result = await resolver.cover(for: CoverQuery(track: source))
        XCTAssertEqual(result, .local("Download/Cover/晴天 - 周杰伦.jpg"))
        let calls = await fetcher.callList()
        XCTAssertTrue(calls.isEmpty)
    }

    func testSingleFlightSameKeyQueriesOnce() async {
        let fetcher = FakeCoverFetcher()
        let clock = TestClock(t0)
        let resolver = makeResolver(fetcher: fetcher, clock: clock)
        let source = makeSource(platform: .kuwo, raw: "single")
        let query = CoverQuery(track: source)
        await fetcher.configure(results: [
            .qq: CoverLegResult(candidates: [makeCandidate(for: source, cover: goodCover)]),
        ], waitsForGate: true)

        let first = Task { await resolver.cover(for: query) }
        try? await Task.sleep(nanoseconds: 80_000_000)
        let second = Task { await resolver.cover(for: query) }
        try? await Task.sleep(nanoseconds: 80_000_000)

        let callsWhileRunning = await fetcher.callList()
        XCTAssertEqual(callsWhileRunning.count, 1, "同 key 并发只发起 1 次查询")
        await fetcher.releaseGate()
        let r1 = await first.value
        let r2 = await second.value
        XCTAssertEqual(r1, .remote(goodCover))
        XCTAssertEqual(r2, .remote(goodCover))
        let callsAfter = await fetcher.callList()
        XCTAssertEqual(callsAfter.count, 1)
        let inFlight = await resolver.inFlightCount
        XCTAssertEqual(inFlight, 0)
    }

    func testConcurrencyNeverExceedsTwo() async {
        let fetcher = FakeCoverFetcher()
        let clock = TestClock(t0)
        let resolver = makeResolver(fetcher: fetcher, clock: clock)
        let sources = (0..<6).map { makeSource(platform: .kuwo, raw: "c-\($0)") }
        await fetcher.configure(results: [
            .qq: CoverLegResult(candidates: [makeCandidate(for: sources[0], cover: goodCover)]),
        ], delayMs: 60)
        // 每首候选身份相同（同歌不同 raw），确保都走 QQ 一腿成功。
        await withTaskGroup(of: CoverResolution.self) { group in
            for source in sources {
                group.addTask {
                    await resolver.cover(for: CoverQuery(track: source))
                }
            }
            for await result in group {
                XCTAssertEqual(result, .remote(goodCover))
            }
        }
        let maxActive = await fetcher.maxActiveCount()
        XCTAssertLessThanOrEqual(maxActive, CoverPolicy.maxConcurrentResolutions)
        XCTAssertEqual(maxActive, 2, "6 个并发请求应被并发闸压到 2")
    }

    func testPersistenceAcrossResolverInstances() async {
        let fetcher = FakeCoverFetcher()
        let clock = TestClock(t0)
        let cache = MemoryCoverCache()
        let source = makeSource(platform: .kuwo, raw: "persist")
        await fetcher.configure(results: [
            .qq: CoverLegResult(candidates: [makeCandidate(for: source, cover: goodCover)]),
        ])
        let first = makeResolver(fetcher: fetcher, clock: clock, persisting: cache)
        let result1 = await first.cover(for: CoverQuery(track: source))
        XCTAssertEqual(result1, .remote(goodCover))
        let saved = await cache.current()
        XCTAssertEqual(saved.successes[CoverPolicy.cacheKey(for: source)]?.url, goodCover)

        let secondFetcher = FakeCoverFetcher()
        await secondFetcher.configure()
        let second = makeResolver(fetcher: secondFetcher, clock: clock, persisting: cache)
        let result2 = await second.cover(for: CoverQuery(track: source))
        XCTAssertEqual(result2, .remote(goodCover))
        let secondCalls = await secondFetcher.callList()
        XCTAssertTrue(secondCalls.isEmpty, "持久化缓存命中后不再查询")
    }

    func testCacheRulesTTLAndPrune() {
        let now = t0
        var state = CoverCacheState.empty
        let key = "k"
        CoverCacheRules.recordSuccess(key: key, url: goodCover, source: "qq", now: now, in: &state)
        XCTAssertEqual(CoverCacheRules.successURL(for: key, in: state, now: now), goodCover)
        XCTAssertEqual(CoverCacheRules.successURL(for: key, in: state,
                                                  now: now.addingTimeInterval(30 * 24 * 3600 - 1)), goodCover)
        XCTAssertNil(CoverCacheRules.successURL(for: key, in: state,
                                                now: now.addingTimeInterval(30 * 24 * 3600 + 1)))

        CoverCacheRules.markDeadURL(goodCover, now: now, in: &state)
        XCTAssertTrue(CoverCacheRules.isDeadURL(goodCover, in: state, now: now.addingTimeInterval(23 * 3600)))
        XCTAssertFalse(CoverCacheRules.isDeadURL(goodCover, in: state, now: now.addingTimeInterval(24 * 3600 + 1)))

        CoverCacheRules.recordSuccess(key: key, url: goodCover, source: "qq", now: now, in: &state)
        XCTAssertNil(state.deadURLs[goodCover], "成功记录应清掉同 URL 死链")

        CoverCacheRules.recordTransientFailure(for: key, now: now, in: &state)
        XCTAssertEqual(state.failures[key]?.attempts, 1)
        XCTAssertEqual(state.failures[key]?.retryAt, now.addingTimeInterval(300))
        XCTAssertNotNil(CoverCacheRules.activeFailure(for: key, in: state, now: now.addingTimeInterval(299)))
        XCTAssertNil(CoverCacheRules.activeFailure(for: key, in: state, now: now.addingTimeInterval(301)))

        let later = now.addingTimeInterval(31 * 24 * 3600)
        let pruned = CoverCacheRules.pruned(state, now: later)
        XCTAssertTrue(pruned.successes.isEmpty)
        XCTAssertTrue(pruned.failures.isEmpty)
        XCTAssertTrue(pruned.deadURLs.isEmpty)

        CoverCacheRules.recordHardFailure(for: key, now: now, in: &state)
        XCTAssertEqual(state.failures[key]?.kind, .hard)
        XCTAssertEqual(state.failures[key]?.retryAt, now.addingTimeInterval(CoverPolicy.hardFailureTTL))
        XCTAssertNil(state.successes[key], "硬失败清同 key 旧成功")
    }
}
