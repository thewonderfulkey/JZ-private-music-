import XCTest
import Foundation
import JZCore
@testable import JZDomain

private actor PrefetchFiles: FileStore {
    private var storage: [String: Data] = [:]

    func read(at path: String) async throws(AppFailure) -> Data {
        guard let data = storage[path] else { throw AppFailure.fileMissing }
        return data
    }

    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure) {
        storage[path] = data
    }

    func remove(at path: String) async throws(AppFailure) {
        storage[path] = nil
    }
}

/// 可暂停/限流的曲风查询替身：记录调用顺序与最大并发，支持 Gate 与 403/429 结果。
private actor PrefetchProbe: GenreLookupProviding {
    private var results: [GenreLookupOutcome]
    private var callSeeds: [GenreLookupSeed] = []
    private var active = 0
    private var maxActive = 0
    private var held: CheckedContinuation<Void, Never>?
    private var holdNextLookup = false

    init(_ results: [GenreLookupOutcome] = []) {
        self.results = results
    }

    func holdNext() { holdNextLookup = true }

    func releaseHeld() {
        held?.resume()
        held = nil
    }

    func hasWaitingLookup() -> Bool { held != nil }

    func lookup(_ seed: GenreLookupSeed) async -> GenreLookupResult? {
        await lookupOutcome(seed).result
    }

    func lookupOutcome(_ seed: GenreLookupSeed) async -> GenreLookupOutcome {
        callSeeds.append(seed)
        active += 1
        maxActive = max(maxActive, active)
        if holdNextLookup {
            holdNextLookup = false
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                held = continuation
            }
        }
        active -= 1
        guard !results.isEmpty else { return GenreLookupOutcome() }
        return results.removeFirst()
    }

    func seeds() -> [GenreLookupSeed] { callSeeds }
    func callCount() -> Int { callSeeds.count }
    func maxConcurrent() -> Int { maxActive }
}

private actor PrefetchTargetsStub: GenrePrefetchTargetProviding {
    private let targets: [GenrePrefetchTarget]

    init(_ targets: [GenrePrefetchTarget]) {
        self.targets = targets
    }

    func genrePrefetchTargets() async -> [GenrePrefetchTarget] { targets }
}

private actor IdleGate {
    private var waiter: CheckedContinuation<Void, Never>?
    private var released = false

    func wait() async {
        if released { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            waiter = continuation
        }
    }

    func release() {
        released = true
        let pending = waiter
        waiter = nil
        pending?.resume()
    }

    func isWaiting() -> Bool { waiter != nil }
}

private actor CompletionFlag {
    private var done = false

    func mark() { done = true }
    func isDone() -> Bool { done }
}

final class GenrePrefetchEngineTests: XCTestCase {
    private func target(_ raw: String) -> GenrePrefetchTarget {
        GenrePrefetchTarget(trackID: TrackID(platform: "qq", raw: raw),
                            seed: GenreLookupSeed(title: "song-\(raw)", artists: ["artist"],
                                                  album: "album", duration: 200))
    }

    private func waitFor(_ condition: @escaping @Sendable () async -> Bool,
                         timeoutMs: Int = 3_000) async {
        let deadline = ContinuousClock().now.advanced(by: .milliseconds(timeoutMs))
        while ContinuousClock().now < deadline {
            if await condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    func testLibraryPrefetchIsSerialAndPersists() async {
        let files = PrefetchFiles()
        let probe = PrefetchProbe([
            GenreLookupOutcome(result: GenreLookupResult(tags: ["Pop"], source: .itunes)),
            GenreLookupOutcome(result: GenreLookupResult(tags: ["Jazz"], source: .itunes)),
        ])
        let store = GenreStore(files: files, lookups: [probe])
        let engine = GenrePrefetchEngine(store: store,
                                         source: PrefetchTargetsStub([target("a"), target("b")]))
        await engine.start()
        await waitFor {
            await store.record(for: TrackID(platform: "qq", raw: "b"))?.tags == ["爵士"]
        }
        let maxActive = await probe.maxConcurrent()
        XCTAssertEqual(maxActive, 1, "标签预取逐首串行，不并发")
        let calls = await probe.callCount()
        XCTAssertEqual(calls, 2)
        let first = await store.record(for: TrackID(platform: "qq", raw: "a"))
        let second = await store.record(for: TrackID(platform: "qq", raw: "b"))
        XCTAssertEqual(first?.tags, ["流行"])
        XCTAssertEqual(second?.tags, ["爵士"])
    }

    func testRateLimitStopsWholeBatchAndLaterPrefetchNoop() async {
        let files = PrefetchFiles()
        let probe = PrefetchProbe([GenreLookupOutcome(rateLimited: true)])
        let store = GenreStore(files: files, lookups: [probe])
        let engine = GenrePrefetchEngine(
            store: store,
            source: PrefetchTargetsStub([target("a"), target("b"), target("c")]))
        await engine.start()
        await waitFor { await engine.isStoppedForRateLimit() }
        let calls = await probe.callCount()
        XCTAssertEqual(calls, 1, "403/429 立即停整批，后续曲不再请求")
        await engine.prefetch(target("later"))
        let callsAfter = await probe.callCount()
        XCTAssertEqual(callsAfter, 1)
        let pending = await engine.pendingCount()
        XCTAssertEqual(pending, 0, "停批后清空队列")
    }

    func testRateLimitStopResumesQueuedCurrentTrackWaiter() async {
        let files = PrefetchFiles()
        let probe = PrefetchProbe([GenreLookupOutcome(rateLimited: true)])
        let store = GenreStore(files: files, lookups: [probe])
        let engine = GenrePrefetchEngine(store: store,
                                         source: PrefetchTargetsStub([target("a"), target("b")]))
        await probe.holdNext()
        await engine.start()
        await waitFor { await probe.hasWaitingLookup() }
        let done = CompletionFlag()
        let current = target("current")
        let task = Task {
            await engine.prefetch(current)
            await done.mark()
        }
        await waitFor { await engine.pendingCount() == 2 }
        await probe.releaseHeld()
        await waitFor { await done.isDone() }
        let finished = await done.isDone()
        XCTAssertTrue(finished, "限流停批必须唤醒排队的当前曲等待者，不能让播放页任务永久挂起")
        task.cancel()
        let stopped = await engine.isStoppedForRateLimit()
        XCTAssertTrue(stopped)
    }

    func testCurrentTrackPrefetchJumpsAheadOfLibraryQueue() async {
        let files = PrefetchFiles()
        let probe = PrefetchProbe([
            GenreLookupOutcome(result: GenreLookupResult(tags: ["Pop"], source: .itunes)),
            GenreLookupOutcome(result: GenreLookupResult(tags: ["Jazz"], source: .itunes)),
            GenreLookupOutcome(result: GenreLookupResult(tags: ["Rock"], source: .itunes)),
        ])
        let store = GenreStore(files: files, lookups: [probe])
        let engine = GenrePrefetchEngine(
            store: store,
            source: PrefetchTargetsStub([target("lib1"), target("lib2")]))
        await probe.holdNext()
        await engine.start()
        await waitFor { await probe.hasWaitingLookup() }
        let current = target("now")
        let currentTask = Task { await engine.prefetch(current) }
        await waitFor { await engine.pendingCount() == 2 }
        await probe.releaseHeld()
        await currentTask.value
        await waitFor { await probe.callCount() == 3 }
        let order = await probe.seeds().map(\.title)
        XCTAssertEqual(order, ["song-lib1", "song-now", "song-lib2"],
                       "当前播放曲插到队首，不排在本地库全量队列后面")
    }

    func testPrefetchWaitsForPlaybackIdleBeforeLookup() async {
        let files = PrefetchFiles()
        let probe = PrefetchProbe([
            GenreLookupOutcome(result: GenreLookupResult(tags: ["Pop"], source: .itunes)),
        ])
        let store = GenreStore(files: files, lookups: [probe])
        let gate = IdleGate()
        let engine = GenrePrefetchEngine(store: store, source: nil,
                                         waitForPlaybackIdle: { await gate.wait() })
        let queued = target("a")
        let task = Task { await engine.prefetch(queued) }
        await waitFor { await gate.isWaiting() }
        let before = await probe.callCount()
        XCTAssertEqual(before, 0, "播放解析在途时不发标签查询")
        await gate.release()
        await task.value
        let after = await probe.callCount()
        XCTAssertEqual(after, 1)
    }

    func testSameTrackNotLookedUpTwiceInSession() async {
        let files = PrefetchFiles()
        let probe = PrefetchProbe([
            GenreLookupOutcome(result: GenreLookupResult(tags: ["Pop"], source: .itunes)),
            GenreLookupOutcome(result: GenreLookupResult(tags: ["Jazz"], source: .itunes)),
        ])
        let store = GenreStore(files: files, lookups: [probe])
        let engine = GenrePrefetchEngine(store: store, source: nil)
        await engine.prefetch(target("a"))
        await engine.prefetch(target("a"))
        let calls = await probe.callCount()
        XCTAssertEqual(calls, 1, "同一会话/30 天 TTL 内不重复查同一首")
    }
}
