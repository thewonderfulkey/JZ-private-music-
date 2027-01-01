import Foundation
import XCTest
import JZCore
@testable import JZDomain

actor FakeStreams: StreamServing, StreamRejecting {
    private var results: [StreamResolution]
    private(set) var calls = 0
    /// 实际交给取流引擎的 target（含 display + seed 分离；S2 展示身份测试核对）。
    private(set) var targets: [PlaybackTarget] = []
    /// 实际传入的播放意图（心跳预取/起播用 `.heartbeat`）。
    private(set) var intents: [UserIntentKind] = []
    /// T46：播放层上报的坏源（应按当前曲排除）。
    private(set) var rejected: [URL] = []

    init(result: StreamResolution) { self.results = [result] }

    func setResult(_ result: StreamResolution) { self.results = [result] }

    func enqueue(_ result: StreamResolution) { self.results.append(result) }

    func setRejectedURLs(_ urls: [URL], for track: TrackID) async {
        rejected = urls
    }

    func resolve(_ target: PlaybackTarget, intent: UserIntentKind,
                 before deadline: Deadline) async -> StreamResolution {
        calls += 1
        targets.append(target)
        intents.append(intent)
        if results.count > 1 { return results.removeFirst() }
        return results[0]
    }
}

private actor ResolveIdleGatedStreams: StreamServing {
    private var waiter: CheckedContinuation<StreamResolution, Never>?
    private var calls = 0

    func resolve(_ target: PlaybackTarget, intent: UserIntentKind,
                 before deadline: Deadline) async -> StreamResolution {
        calls += 1
        return await withCheckedContinuation { (continuation: CheckedContinuation<StreamResolution, Never>) in
            waiter = continuation
        }
    }

    func hasCall() -> Bool { calls > 0 }

    func release(_ result: StreamResolution) {
        let pending = waiter
        waiter = nil
        pending?.resume(returning: result)
    }
}

private actor ResolveIdleFlag {
    private var done = false

    func mark() { done = true }
    func isDone() -> Bool { done }
}

final class PlaybackEngineTests: XCTestCase {
    private func fixtureAudio(_ duration: TimeInterval = 200,
                              url: String = "https://x.example/a.mp3") -> ResolvedAudio {
        ResolvedAudio(url: URL(string: url)!, backend: "test",
                      facts: AudioFacts(container: .mp3, totalBytes: 8_000_000,
                                        measuredKbps: 320, measuredDuration: duration,
                                        method: .rangeSniff),
                      identity: .same(.exactTitle), origin: .network)
    }

    private func makeEngine(audio: FakeAudio, streams: FakeStreams,
                            snapshots: FakeSnapshots = FakeSnapshots(),
                            nowPlaying: FakeNowPlaying = FakeNowPlaying(),
                            settings: FakeSettings = FakeSettings(),
                            seeds: (any TrackSeedProviding)? = nil,
                            network: (any NetworkReachabilityObserving)? = nil) -> PlaybackEngine {
        if let seeds {
            return PlaybackEngine(audio: audio, streams: streams, nowPlaying: nowPlaying,
                                  session: FakeSession(), snapshots: snapshots, settings: settings,
                                  diagnostics: FakeDiagnostics(), seeds: seeds, network: network)
        }
        return PlaybackEngine(audio: audio, streams: streams, nowPlaying: nowPlaying,
                              session: FakeSession(), snapshots: snapshots, settings: settings,
                              diagnostics: FakeDiagnostics(), network: network)
    }

    private func biliRow(_ musicID: String, title: String, singer: String,
                         album: String = "B站专辑", cover: String? = nil) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: DiscoverSourceIDs.bilibiliTrackPlatform, raw: musicID),
                       title: title, artists: [singer], album: album, duration: 0,
                       coverURL: cover ?? "https://img.example/bili-\(musicID).jpg",
                       platform: .local)
    }

    private func waitFor(_ condition: @escaping @Sendable () async -> Bool,
                         timeoutMs: Int = 1_000) async {
        let deadline = ContinuousClock().now.advanced(by: .milliseconds(timeoutMs))
        while ContinuousClock().now < deadline {
            if await condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    /// 起播队列到 `playing`（初始加载 1 首，ready 后进入 playing）。
    private func startPlaying(_ engine: PlaybackEngine, audio: FakeAudio,
                              queue: PlayQueue, startAt index: Int = 0) async {
        await engine.send(.startQueue(queue, index: index, intent: .userTap))
        await waitFor { await audio.loadedURLs.count == 1 }
        await audio.emit(.ready(duration: 200))
        await waitFor { await engine.snapshot().phase == .playing }
    }

    // MARK: - 起播链路

    func testStartQueueResolvesLoadsAndPlays() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let engine = makeEngine(audio: audio, streams: streams)
        await engine.start()

        await engine.send(.startQueue(Fixture.queue(3), index: 1, intent: .userTap))
        await waitFor { await audio.loadedURLs.count == 1 }
        let positions = await audio.loadedPositions
        XCTAssertEqual(positions, [0], "从头播也是 load(at: 0)，与续播同一路径")

        await audio.emit(.ready(duration: 200))
        await waitFor { await engine.snapshot().phase == .playing }
        let state = await engine.snapshot()
        XCTAssertEqual(state.phase, .playing)
        XCTAssertEqual(state.index, 1)
    }

    func testTickUpdatesPositionAndNowPlaying() async {
        let audio = FakeAudio()
        let nowPlaying = FakeNowPlaying()
        let engine = makeEngine(audio: audio, streams: FakeStreams(result: .resolved(fixtureAudio())),
                                nowPlaying: nowPlaying)
        await engine.start()
        await engine.send(.startQueue(Fixture.queue(2), index: 0, intent: .userTap))
        await waitFor { await audio.loadedURLs.count == 1 }
        await audio.emit(.ready(duration: 200))
        await audio.emit(.tick(position: 42, duration: 200))
        await waitFor { await engine.snapshot().position == 42 }
        let state = await engine.snapshot()
        XCTAssertEqual(state.position, 42)
    }

    // MARK: - 用户点歌失败不跳（FR-PLAY-006）

    func testUserTapFailureKeepsCurrentSong() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .failed(.noSource))
        let engine = makeEngine(audio: audio, streams: streams)
        await engine.start()

        await engine.send(.startQueue(Fixture.queue(4), index: 2, intent: .userTap))
        await waitFor { await engine.snapshot().phase == .failed(.noSource) }
        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 2)
        XCTAssertEqual(state.phase, .failed(.noSource))
        let loaded = await audio.loadedURLs
        XCTAssertTrue(loaded.isEmpty)
    }

    func testAutoNextFailureAdvancesUntilLimit() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .failed(.noSource))
        let engine = makeEngine(audio: audio, streams: streams)
        await engine.start()

        await engine.send(.startQueue(Fixture.queue(6), index: 0, intent: .autoNext))
        await waitFor({
            let state = await engine.snapshot()
            return state.consecutiveNoSource >= PlaybackPolicies.autoSkipLimit
        }, timeoutMs: 8_000)
        let state = await engine.snapshot()
        XCTAssertGreaterThanOrEqual(state.consecutiveNoSource, PlaybackPolicies.autoSkipLimit)
        XCTAssertEqual(state.phase, .failed(.noSource))
        let calls = await streams.calls
        XCTAssertEqual(calls, PlaybackPolicies.autoSkipLimit * (PlaybackPolicies.maxResolveRetries + 1),
                       "自动下一首每首瞬态失败先自动重试一次，重试仍失败再按原口径跳歌")
    }

    func testAutoNextTransientFailureRetriesSameTrackAndPlays() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .failed(.noSource))
        await streams.enqueue(.resolved(fixtureAudio()))
        let engine = makeEngine(audio: audio, streams: streams)
        await engine.start()

        await engine.send(.startQueue(Fixture.queue(3), index: 0, intent: .autoNext))
        await waitFor({ await audio.loadedURLs.count == 1 }, timeoutMs: 3_000)
        await audio.emit(.ready(duration: 200))
        await waitFor({ await engine.snapshot().phase == .playing }, timeoutMs: 2_000)
        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 0, "自动下一首瞬态失败自动重试同一首，不先跳歌")
        XCTAssertEqual(state.startIntent, .autoNext)
        let calls = await streams.calls
        XCTAssertEqual(calls, 2, "1 次初始 + 1 次自动重试")
    }

    func testAutoNext429StillNoRetry() async {
        let streams = FakeStreams(result: .failed(.httpStatus(429)))
        let engine = makeEngine(audio: FakeAudio(), streams: streams)
        await engine.start()

        await engine.send(.startQueue(Fixture.queue(1), index: 0, intent: .autoNext))
        await waitFor({ await engine.snapshot().phase == .failed(.httpStatus(429)) },
                      timeoutMs: 2_000)
        let calls = await streams.calls
        XCTAssertEqual(calls, 1, "403/429 红线：自动下一首也不自动重试")
    }

    func testWaitUntilResolveIdleBlocksDuringResolveAndResumes() async {
        let audio = FakeAudio()
        let streams = ResolveIdleGatedStreams()
        let engine = PlaybackEngine(audio: audio, streams: streams,
                                    nowPlaying: FakeNowPlaying(), session: FakeSession(),
                                    snapshots: FakeSnapshots(), settings: FakeSettings(),
                                    diagnostics: FakeDiagnostics())
        await engine.start()
        await engine.send(.startQueue(Fixture.queue(2), index: 0, intent: .userTap))
        await waitFor { await streams.hasCall() }
        let flag = ResolveIdleFlag()
        let waiter = Task {
            await engine.waitUntilResolveIdle()
            await flag.mark()
        }
        try? await Task.sleep(for: .milliseconds(120))
        let early = await flag.isDone()
        XCTAssertFalse(early, "解析在途时后台标签网络必须让路等待")
        await streams.release(.resolved(fixtureAudio()))
        await waitFor { await flag.isDone() }
        let resumed = await flag.isDone()
        XCTAssertTrue(resumed, "解析结束（进入装载/播放）后放行后台标签查询")
        waiter.cancel()
    }

    // MARK: - T46：装载失败自动同曲换源（不要求用户重试）

    func testLoadFailureReResolvesSameSongExcludingBadSource() async {
        let audio = FakeAudio()
        await audio.setLoadFailures(1)
        let first = fixtureAudio(url: "https://x.example/bad.mp3")
        let second = fixtureAudio(url: "https://x.example/good.mp3")
        let streams = FakeStreams(result: .resolved(first))
        await streams.enqueue(.resolved(second))
        let engine = makeEngine(audio: audio, streams: streams)
        await engine.start()

        await engine.send(.startQueue(Fixture.queue(1), index: 0, intent: .userTap))
        await waitFor { await audio.loadedURLs.count == 2 }
        let rejected = await streams.rejected
        XCTAssertEqual(rejected, [first.url], "装载失败的源交给取流引擎排除（FR-SRC-007）")
        let loaded = await audio.loadedURLs
        XCTAssertEqual(loaded, [first.url, second.url])
        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 0, "同曲换源，不换歌")
        XCTAssertEqual(state.phase, .loading, "换到第二条源后继续装载，不停在失败页")
        XCTAssertEqual(state.blacklist.count(for: Fixture.track("0").id), 1)
        XCTAssertNil(state.lastFailure)

        await audio.emit(.ready(duration: 200))
        await waitFor { await engine.snapshot().phase == .playing }
        let playing = await engine.snapshot()
        XCTAssertEqual(playing.phase, .playing, "用户无需手动重试即恢复播放")
    }

    func testLoadFailureGivesUpAfterMaxSourceSwitches() async {
        let audio = FakeAudio()
        await audio.setLoadFailures(3)
        let streams = FakeStreams(result: .resolved(fixtureAudio(url: "https://x.example/a.mp3")))
        await streams.enqueue(.resolved(fixtureAudio(url: "https://x.example/b.mp3")))
        await streams.enqueue(.resolved(fixtureAudio(url: "https://x.example/c.mp3")))
        let engine = makeEngine(audio: audio, streams: streams)
        await engine.start()

        await engine.send(.startQueue(Fixture.queue(1), index: 0, intent: .userTap))
        await waitFor { await engine.snapshot().phase == .failed(.decodeFailed) }
        let loaded = await audio.loadedURLs
        XCTAssertEqual(loaded.count, StreamPolicies.maxSameSongSwitches,
                       "同曲最多换 3 条源（FR-SRC-007）")
        let calls = await streams.calls
        XCTAssertEqual(calls, StreamPolicies.maxSameSongSwitches)
        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 0)
        XCTAssertEqual(state.phase, .failed(.decodeFailed))
    }

    func testPrefetchedAudioLoadFailureFallsBackToFreshResolve() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio(url: "https://x.example/a.mp3")))
        await streams.enqueue(.resolved(fixtureAudio(url: "https://x.example/prefetch-bad.mp3")))
        await streams.enqueue(.resolved(fixtureAudio(url: "https://x.example/fresh-good.mp3")))
        let engine = makeEngine(audio: audio, streams: streams)
        await engine.start()

        await engine.send(.startQueue(Fixture.queue(2), index: 0, intent: .userTap))
        await waitFor { await audio.loadedURLs.count == 1 }
        await audio.emit(.ready(duration: 200))
        await waitFor { await engine.snapshot().phase == .playing }
        await audio.emit(.tick(position: 190, duration: 200))
        await waitFor { await engine.snapshot().prefetch.phase == .ready }

        await audio.setLoadFailures(1)
        await engine.send(.command(.next))
        await waitFor { await audio.loadedURLs.count == 3 }
        let loaded = await audio.loadedURLs
        XCTAssertEqual(loaded.map(\.lastPathComponent),
                       ["a.mp3", "prefetch-bad.mp3", "fresh-good.mp3"],
                       "预取直载失败 → 回退重新取流同一首，不直接停在失败页")
        let rejected = await streams.rejected
        XCTAssertEqual(rejected.map(\.lastPathComponent), ["prefetch-bad.mp3"])
        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 1)
        XCTAssertEqual(state.phase, .loading)
        await audio.emit(.ready(duration: 200))
        await waitFor { await engine.snapshot().phase == .playing }
    }

    func testOfflineFailureAutoRetriesSameSongWhenNetworkRecovers() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .failed(.offline))
        await streams.enqueue(.resolved(fixtureAudio()))
        let network = FakeNetworkObserver(offline: true)
        let engine = makeEngine(audio: audio, streams: streams, network: network)
        await engine.start()

        await engine.send(.startQueue(Fixture.queue(2), index: 0, intent: .userTap))
        await waitFor { await engine.snapshot().phase == .failed(.offline) }
        var state = await engine.snapshot()
        XCTAssertEqual(state.index, 0)
        let callsBefore = await streams.calls
        XCTAssertEqual(callsBefore, 1)

        network.emit(offline: false)
        await waitFor { await audio.loadedURLs.count == 1 }
        let callsAfter = await streams.calls
        XCTAssertEqual(callsAfter, 2, "网恢复后自动重试同一首（FR-SRC-008），不需要人工点重试")
        await audio.emit(.ready(duration: 200))
        await waitFor { await engine.snapshot().phase == .playing }
        state = await engine.snapshot()
        XCTAssertEqual(state.index, 0)
        XCTAssertEqual(state.phase, .playing)
    }

    // MARK: - 系统面

    func testHeadphoneUnplugPausesViaAudioEvent() async {
        let audio = FakeAudio()
        let engine = makeEngine(audio: audio, streams: FakeStreams(result: .resolved(fixtureAudio())))
        await engine.start()
        await engine.send(.startQueue(Fixture.queue(2), index: 0, intent: .userTap))
        await waitFor { await audio.loadedURLs.count == 1 }
        await audio.emit(.ready(duration: 200))
        await waitFor { await engine.snapshot().phase == .playing }

        await audio.emit(.routeLost)
        await waitFor { await engine.snapshot().phase == .paused }
        let state = await engine.snapshot()
        XCTAssertEqual(state.phase, .paused)
        let stillPlaying = await audio.playing
        XCTAssertFalse(stillPlaying)
    }

    func testRemoteCommandIsForwardedToReducer() async {
        let audio = FakeAudio()
        let nowPlaying = FakeNowPlaying()
        let engine = makeEngine(audio: audio, streams: FakeStreams(result: .resolved(fixtureAudio())),
                                nowPlaying: nowPlaying)
        await engine.start()
        await engine.send(.startQueue(Fixture.queue(3), index: 0, intent: .userTap))
        await waitFor { await audio.loadedURLs.count == 1 }
        await audio.emit(.ready(duration: 200))
        await waitFor { await engine.snapshot().phase == .playing }

        await nowPlaying.emit(.next)
        await waitFor { await engine.snapshot().index == 1 }
        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 1)
    }

    // MARK: - 断点恢复（FR-PLAY-012）

    func testSnapshotIsRestoredAsPausedWithoutAutoPlay() async {
        let audio = FakeAudio()
        let snapshot = PlaybackSnapshot(items: (0..<3).map { Fixture.track("\($0)") },
                                        origin: .search, index: 1, position: 30,
                                        duration: 200, mode: .repeatAll,
                                        savedAt: Date(), completedNaturally: false)
        let snapshots = FakeSnapshots(initial: snapshot)
        let engine = makeEngine(audio: audio, streams: FakeStreams(result: .resolved(fixtureAudio())),
                                snapshots: snapshots)
        await engine.start()
        try? await Task.sleep(for: .milliseconds(80))
        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 1)
        XCTAssertEqual(state.position, 30)
        XCTAssertEqual(state.phase, .paused, "重开只恢复为暂停态，不自动播")
        XCTAssertNil(state.resolved)
        let loadedBefore = await audio.loadedURLs
        XCTAssertTrue(loadedBefore.isEmpty, "重开不得自动请求/加载音频")

        await engine.send(.command(.play))
        await waitFor { await audio.loadedPositions.first == 30 }
        let positions = await audio.loadedPositions
        XCTAssertEqual(positions.first, 30, "点播放从记忆进度续播")
    }

    func testCompletedSnapshotRestoresPausedAtZero() async {
        let audio = FakeAudio()
        let snapshot = PlaybackSnapshot(items: [Fixture.track("0")], origin: .search,
                                        index: 0, position: 30, duration: 200,
                                        mode: .repeatAll, savedAt: Date(),
                                        completedNaturally: true)
        let engine = makeEngine(audio: audio, streams: FakeStreams(result: .resolved(fixtureAudio())),
                                snapshots: FakeSnapshots(initial: snapshot))
        await engine.start()
        try? await Task.sleep(for: .milliseconds(80))
        let loaded = await audio.loadedURLs
        XCTAssertTrue(loaded.isEmpty, "自然播完记住歌但不自动播")
        let state = await engine.snapshot()
        XCTAssertEqual(state.phase, .paused)
        XCTAssertEqual(state.position, 0, "自然播完恢复为 0 秒")
        XCTAssertEqual(state.index, 0)
        XCTAssertNotNil(state.currentItem)

        await engine.send(.command(.play))
        await waitFor { await audio.loadedPositions.first == 0 }
        let positions = await audio.loadedPositions
        XCTAssertEqual(positions.first, 0, "点播放从头放这首歌")
    }

    // MARK: - S2：B 站榜行展示身份与取流种子分离（FR-HOME-009）

    func testBiliRowSeedResolvedWithoutRewritingDisplayIdentity() async {
        let audio = FakeAudio()
        let nowPlaying = FakeNowPlaying()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let seeds = FakeSeedProvider()
        let row = biliRow("MA1001", title: "雨爱", singer: "杨丞琳", album: "Rainie & Love",
                          cover: "https://img.example/bili-rainie.jpg")
        let row2 = biliRow("MA1002", title: "第二首", singer: "某歌手")
        let resolvedSeed = TrackSeed(platform: .kuwo, platformID: "kw-9", title: "雨爱",
                                     artists: ["杨丞琳"], album: "Rainie & Love",
                                     duration: 240,
                                     coverURL: "https://img.example/resolved-cover.jpg")
        await seeds.set(.success(resolvedSeed), for: row.id.key)
        let engine = makeEngine(audio: audio, streams: streams, nowPlaying: nowPlaying, seeds: seeds)
        await engine.start()

        let queue = QueueFactory.all([row, row2], origin: .chart)!
        await engine.send(.startQueue(queue, index: 0, intent: .userTap))
        await waitFor { await audio.loadedURLs.count == 1 }

        let targets = await streams.targets
        XCTAssertEqual(targets.count, 1)
        let target = targets[0]
        XCTAssertEqual(target.display, row, "display 原样=榜单行（歌名/歌手/专辑/封面不被解析覆盖）")
        XCTAssertEqual(target.display.title, "雨爱")
        XCTAssertEqual(target.display.artistLine, "杨丞琳")
        XCTAssertEqual(target.display.coverURL, "https://img.example/bili-rainie.jpg")
        XCTAssertEqual(target.seed, resolvedSeed, "解析结果只进取流 seed")
        XCTAssertNotEqual(target.display.coverURL, target.seed.coverURL,
                          "解析候选封面没回写展示身份（历史「雨爱」病根）")
        XCTAssertEqual(target.trackID, row.id, "目标身份=行身份（缓存/下载/本地定位对齐行）")

        let state = await engine.snapshot()
        XCTAssertEqual(state.currentItem, row, "播放页/队列当前项=榜单行")
        XCTAssertEqual(state.queue?.items, [row, row2], "队列=整列，含未解析行、不丢行")
        let requested = await seeds.requestedKeys
        XCTAssertEqual(requested, [row.id.key])
        let playing = await nowPlaying.updated.last
        XCTAssertEqual(playing?.title, "雨爱")
        XCTAssertEqual(playing?.artist, "杨丞琳")
    }

    func testBiliSeedFailureStopsOnCurrentRowAndKeepsRow() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let seeds = FakeSeedProvider()
        let row = biliRow("MA2001", title: "搜不到的歌", singer: "某歌手")
        let row2 = biliRow("MA2002", title: "下一首", singer: "某歌手")
        await seeds.set(.failure(.unknown(BiliSeedFailure.unresolved)), for: row.id.key)
        let engine = makeEngine(audio: audio, streams: streams, seeds: seeds)
        await engine.start()

        let queue = QueueFactory.all([row, row2], origin: .chart)!
        await engine.send(.startQueue(queue, index: 0, intent: .userTap))
        await waitFor {
            await engine.snapshot().phase == .failed(.unknown(BiliSeedFailure.unresolved))
        }

        let state = await engine.snapshot()
        XCTAssertEqual(state.phase, .failed(.unknown(BiliSeedFailure.unresolved)))
        XCTAssertEqual(state.index, 0, "用户点播解析失败：停在当前首说明，不替用户跳（FR-PLAY-006）")
        XCTAssertEqual(state.currentItem, row, "行仍在队列/播放页，展示身份取榜单行")
        XCTAssertEqual(state.queue?.items, [row, row2], "解析失败不删行、不丢整列")
        XCTAssertEqual(FailureCopy.message(for: .unknown(BiliSeedFailure.unresolved)),
                       "没搜到这首歌的原曲，稍后再试")
        let streamCalls = await streams.calls
        XCTAssertEqual(streamCalls, 0, "解析失败不进 stream 取流")
        let loaded = await audio.loadedURLs
        XCTAssertTrue(loaded.isEmpty)
    }

    func testBiliSeedFailureOnAutoNextSkipsToResolvableRow() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let seeds = FakeSeedProvider()
        let bad = biliRow("MA3001", title: "坏行", singer: "某歌手")
        let good = biliRow("MA3002", title: "好行", singer: "某歌手")
        await seeds.set(.failure(.unknown(BiliSeedFailure.unresolved)), for: bad.id.key)
        await seeds.set(.success(TrackSeed(platform: .qq, platformID: "qq-7", title: "好行",
                                           artists: ["某歌手"], album: "B站专辑", duration: 210,
                                           coverURL: nil)), for: good.id.key)
        let engine = makeEngine(audio: audio, streams: streams, seeds: seeds)
        await engine.start()

        let queue = QueueFactory.all([bad, good], origin: .chart)!
        await engine.send(.startQueue(queue, index: 0, intent: .autoNext))
        await waitFor { await audio.loadedURLs.count == 1 }
        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 1, "自动续播解析失败：按 reducer 跳过规则继续下一首")
        XCTAssertEqual(state.currentItem, good)
        let targets = await streams.targets
        XCTAssertEqual(targets.map(\.display), [good], "只对可解析行取流；坏行仍留在队列")
        XCTAssertEqual(state.queue?.items, [bad, good], "队列仍含坏行（不丢行）")
    }

    // MARK: - S2 心动接续：provider 分支（T1/T11 / FR-HB-006/007）

    func testHeartbeatNextCommandUsesProviderPick() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = FakeHeartbeatNext(result: Fixture.track("hb-next"))
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))
        // 启动后才接线 provider 也要生效（App 接线在 start 之后）
        await engine.setHeartbeatNext(provider)

        await engine.send(.command(.next))
        await waitFor { await audio.loadedURLs.count == 2 }
        await waitFor { await engine.snapshot().index == 3 }

        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.userNext])
        let state = await engine.snapshot()
        XCTAssertEqual(state.queue?.trackIDs.map(\.raw), ["0", "1", "2", "hb-next"],
                       "只 append 到队尾、旧前缀不变")
        XCTAssertEqual(state.index, 3)
        XCTAssertEqual(state.startIntent, .heartbeat, "心动接续按自动续播意图起播")
        XCTAssertEqual(state.generation, 2)
        let targets = await streams.targets
        XCTAssertEqual(targets.last?.display, Fixture.track("hb-next"))
        XCTAssertEqual(targets.last?.trackID, Fixture.track("hb-next").id)
    }

    func testHeartbeatNextFallsBackToListWhenProviderReturnsNil() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = FakeHeartbeatNext(result: nil)
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))
        await engine.setHeartbeatNext(provider)

        await engine.send(.command(.next))
        await waitFor { await audio.loadedURLs.count == 2 }
        await waitFor { await engine.snapshot().index == 1 }

        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.userNext])
        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 1, "provider 返回 nil → 按原 command(.next) 走列表下一首")
        XCTAssertEqual(state.queue?.items.count, 3, "回退不追加曲目")
        XCTAssertEqual(state.startIntent, .userTap, "回退按原命令意图（用户下一首）")
        let calls = await streams.calls
        XCTAssertEqual(calls, 2)
    }

    func testHeartbeatNextAtTailPausesWithoutWrappingWhenProviderReturnsNil() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = FakeHeartbeatNext(result: nil)
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await startPlaying(engine, audio: audio, queue: Fixture.queue(2), startAt: 1)
        await engine.setHeartbeatNext(provider)
        let callsBefore = await streams.calls

        await engine.send(.command(.next))
        await waitFor { await engine.snapshot().phase == .paused }

        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 1, "心动末尾不回绕（FR-HB-007）")
        XCTAssertEqual(state.queue?.items.count, 2)
        let callsAfter = await streams.calls
        XCTAssertEqual(callsAfter, callsBefore, "末尾停住不发起新解析")
        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.userNext])
    }

    func testHeartbeatEndedConsumesProviderPick() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = FakeHeartbeatNext(result: Fixture.track("hb-ended"))
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))

        await audio.emit(.ended)
        await waitFor { await audio.loadedURLs.count == 2 }
        await waitFor { await engine.snapshot().index == 3 }

        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.trackEnded])
        let state = await engine.snapshot()
        XCTAssertEqual(state.queue?.trackIDs.map(\.raw), ["0", "1", "2", "hb-ended"],
                       "曲终接续只追加到队尾")
        XCTAssertEqual(state.index, 3)
        XCTAssertEqual(state.startIntent, .heartbeat)
        XCTAssertEqual(state.generation, 2)
    }

    func testHeartbeatEndedFallsBackToListAdvanceWhenProviderReturnsNil() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = FakeHeartbeatNext(result: nil)
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))

        await audio.emit(.ended)
        await waitFor { await audio.loadedURLs.count == 2 }
        await waitFor { await engine.snapshot().index == 1 }

        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.trackEnded])
        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 1, "provider 返回 nil → 原 itemEnded 走列表下一首")
        XCTAssertEqual(state.queue?.items.count, 3, "回退不追加曲目")
        XCTAssertEqual(state.startIntent, .autoNext)
        XCTAssertEqual(state.generation, 2)
    }

    func testHeartbeatEndedAtTailStopsWithoutWrappingWhenProviderReturnsNil() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = FakeHeartbeatNext(result: nil)
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(2), startAt: 1)
        let callsBefore = await streams.calls

        await audio.emit(.ended)
        await waitFor { await engine.snapshot().phase == .paused }

        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 1, "末尾停住、不回绕（testHeartbeatStopsAtEndInsteadOfWrapping 语义）")
        XCTAssertEqual(state.queue?.items.count, 2)
        let callsAfter = await streams.calls
        XCTAssertEqual(callsAfter, callsBefore, "末尾停住不发起新解析")
        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.trackEnded])
    }

    /// T11：锁屏/耳机「下一首」也走同一条 provider 分支（`handleRemote(.next)` → `send(.command(.next))`）。
    func testHeartbeatRemoteNextAlsoUsesProvider() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let nowPlaying = FakeNowPlaying()
        let provider = FakeHeartbeatNext(result: Fixture.track("hb-remote"))
        let engine = makeEngine(audio: audio, streams: streams, nowPlaying: nowPlaying,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))

        await nowPlaying.emit(.next)
        await waitFor { await audio.loadedURLs.count == 2 }
        await waitFor { await engine.snapshot().index == 3 }

        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.userNext], "锁屏下一首按 reason=.userNext 询问 provider")
        let state = await engine.snapshot()
        XCTAssertEqual(state.queue?.trackIDs.map(\.raw), ["0", "1", "2", "hb-remote"])
        XCTAssertEqual(state.index, 3)
        XCTAssertEqual(state.startIntent, .heartbeat)
    }

    // MARK: - S2 重入/顺序：provider 等待期间的事件与迟到结果

    func testHeartbeatNextPausesCurrentAudioBeforeWaitingForProvider() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = GatedHeartbeatNext(result: Fixture.track("hb-gated-pause"))
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))
        // phase=.playing 在 effect 前发布；等 ready→play 的 effect 全部落完，避免 setup 竞态。
        await waitFor { await audio.playing }
        let playingBefore = await audio.playing
        XCTAssertTrue(playingBefore)

        let nextTask = Task { await engine.send(.command(.next)) }
        await waitFor { await provider.isWaiting }
        let playingDuringWait = await audio.playing
        XCTAssertFalse(playingDuringWait, "provider 选歌等待期间旧歌必须已经暂停")

        await provider.release()
        await nextTask.value
        await waitFor { await audio.loadedURLs.count == 2 }
    }

    func testHeartbeatNextAppliesPickAfterTicksDuringProviderWait() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = GatedHeartbeatNext(result: Fixture.track("hb-gated"))
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))

        let nextTask = Task { await engine.send(.command(.next)) }
        await waitFor { await provider.isWaiting }

        // provider 等待期间进度回调照常进入 send（重入不丢事件、不破坏接续）
        await audio.emit(.tick(position: 25, duration: 200))
        await waitFor { await engine.snapshot().position == 25 }
        await provider.release()
        await nextTask.value

        await waitFor { await audio.loadedURLs.count == 2 }
        let state = await engine.snapshot()
        XCTAssertEqual(state.queue?.trackIDs.map(\.raw), ["0", "1", "2", "hb-gated"])
        XCTAssertEqual(state.index, 3)
        XCTAssertEqual(state.position, 0, "接续起播从 0 开始，不继承等待期间的旧曲进度")
        XCTAssertEqual(state.startIntent, .heartbeat)
        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.userNext])
    }

    /// 快速连点/曲终与下一首重叠：两次 next 各消费一个 provider pick，两首都进队（不丢 pick）。
    func testOverlappingNextCallsConsumeBothProviderPicks() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = FakeHeartbeatNext()
        await provider.enqueue(Fixture.track("hb-a"))
        await provider.enqueue(Fixture.track("hb-b"))
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))
        let generationBefore = await engine.snapshot().generation

        let first = Task { await engine.send(.command(.next)) }
        let second = Task { await engine.send(.command(.next)) }
        await first.value
        await second.value

        var state = await engine.snapshot()
        let ids = state.queue?.trackIDs.map(\.raw) ?? []
        XCTAssertEqual(Array(ids.prefix(3)), ["0", "1", "2"], "旧前缀逐项不变")
        XCTAssertEqual(Set(ids.suffix(2)), Set(["hb-a", "hb-b"]),
                       "两次 next 的 pick 都只追加到队尾（两首都消费、不丢 pick）")
        XCTAssertEqual(ids.count, 5)
        XCTAssertEqual(state.generation, generationBefore + 2, "两次接续各推进一代")
        XCTAssertTrue(state.index == 3 || state.index == 4, "当前项是其中一首新 pick")
        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.userNext, .userNext])

        // 后一次接续会取消前一次尚未完成的解析任务（过期回调丢弃）：至少最终那首必须经取流解析并 load。
        let finalID = state.currentItem?.id
        await waitFor { await audio.loadedURLs.count >= 2 }
        await waitFor {
            guard let finalID else { return false }
            return await streams.targets.contains { $0.display.id == finalID }
        }
        state = await engine.snapshot()
        XCTAssertEqual(state.currentItem?.id, finalID, "两次 next 结束后当前项稳定为最后接续的那首")
        let targets = await streams.targets
        XCTAssertEqual(targets.first?.display.id, Fixture.track("0").id, "首曲经取流解析")
        XCTAssertEqual(targets.map(\.display.id).filter { $0 == finalID }.count, 1,
                       "最终 pick 经取流解析")
    }

    /// 曲终等待期间用户点了别的歌：provider 返回 nil 时，回退的 `itemEnded` 带旧 generation，
    /// 由 reducer 丢弃，不误推进用户刚点的新曲。
    func testHeartbeatEndedFallbackDoesNotAdvanceAfterUserTapDuringWait() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = GatedHeartbeatNext(result: nil)
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))

        await audio.emit(.ended)
        await waitFor { await provider.isWaiting }

        // 等待期间用户手点第 3 行：先起播该曲（generation 前进）
        await engine.send(.userTappedRow(2))
        await waitFor { await audio.loadedURLs.count == 2 }
        await waitFor { await engine.snapshot().index == 2 }

        await provider.release()
        try? await Task.sleep(for: .milliseconds(80))

        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 2, "用户点歌生效，旧曲终的 itemEnded 不误推进")
        XCTAssertEqual(state.queue?.trackIDs.map(\.raw), ["0", "1", "2"], "不追加、不跳走")
        XCTAssertEqual(state.startIntent, .userTap)
        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.trackEnded])
        let calls = await streams.calls
        XCTAssertEqual(calls, 2, "只解析初始曲与用户点播曲")
    }

    // MARK: - S2 用户意图优先（FR-PLAY-006）：provider 等待期间的用户动作让迟到结果作废

    func testUserTapDuringProviderWaitWinsOverLatePick() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = GatedHeartbeatNext(result: Fixture.track("hb-stale"))
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(4))

        let nextTask = Task { await engine.send(.command(.next)) }
        await waitFor { await provider.isWaiting }

        // 等待期间用户手点队列第 3 行：迟到的 pick 不得覆盖用户点播
        await engine.send(.userTappedRow(2))
        await waitFor { await audio.loadedURLs.count == 2 }
        await waitFor { await engine.snapshot().index == 2 }
        await provider.release()
        await nextTask.value

        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 2, "用户点歌生效，迟到 pick 不覆盖")
        XCTAssertEqual(state.currentItem?.id, Fixture.track("2").id)
        XCTAssertEqual(state.queue?.trackIDs.map(\.raw), ["0", "1", "2", "3"], "迟到 pick 不追加")
        XCTAssertEqual(state.startIntent, .userTap)
        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.userNext])
        let calls = await streams.calls
        XCTAssertEqual(calls, 2, "只解析初始曲与用户点播曲；迟到 pick 不再解析")
    }

    func testUserStartQueueDuringProviderWaitWinsOverLatePick() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = GatedHeartbeatNext(result: Fixture.track("hb-stale"))
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(2))

        let nextTask = Task { await engine.send(.command(.next)) }
        await waitFor { await provider.isWaiting }

        // 等待期间换整列新队列（点搜索结果/列表）：迟到的 pick 不得混进新队列
        let newQueue = QueueFactory.all([Fixture.track("x"), Fixture.track("y"),
                                         Fixture.track("z")], origin: .search)!
        await engine.send(.startQueue(newQueue, index: 1, intent: .userTap))
        await waitFor { await audio.loadedURLs.count == 2 }
        await waitFor { await engine.snapshot().index == 1 }
        await provider.release()
        await nextTask.value

        let state = await engine.snapshot()
        XCTAssertEqual(state.queue?.trackIDs.map(\.raw), ["x", "y", "z"],
                       "新队列生效，迟到 pick 不追加")
        XCTAssertEqual(state.currentItem?.id, Fixture.track("y").id)
        XCTAssertEqual(state.index, 1)
        XCTAssertEqual(state.startIntent, .userTap)
        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.userNext])
        let calls = await streams.calls
        XCTAssertEqual(calls, 2)
    }

    func testUserStopDuringProviderWaitDropsLatePick() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = GatedHeartbeatNext(result: Fixture.track("hb-stale"))
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))

        let nextTask = Task { await engine.send(.command(.next)) }
        await waitFor { await provider.isWaiting }

        await engine.send(.command(.stop))
        await provider.release()
        await nextTask.value
        try? await Task.sleep(for: .milliseconds(80))

        let state = await engine.snapshot()
        XCTAssertNil(state.queue, "停止生效，迟到 pick 不建队")
        XCTAssertEqual(state.phase, .idle)
        XCTAssertEqual(state.index, -1)
        let loaded = await audio.loadedURLs.count
        XCTAssertEqual(loaded, 1, "迟到 pick 不发起新 load")
        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.userNext])
        let calls = await streams.calls
        XCTAssertEqual(calls, 1)
    }

    /// next 等待期间切模式（未换曲/未换队列）：迟到 pick 作废，但按新模式执行原 next，不卡住。
    func testSetModeDuringNextWaitAdvancesInNewMode() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = GatedHeartbeatNext(result: Fixture.track("hb-stale"))
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(4))

        let nextTask = Task { await engine.send(.command(.next)) }
        await waitFor { await provider.isWaiting }

        await engine.send(.command(.setMode(.repeatAll)))
        await provider.release()
        await nextTask.value
        await waitFor { await audio.loadedURLs.count == 2 }
        await waitFor { await engine.snapshot().index == 1 }

        let state = await engine.snapshot()
        XCTAssertEqual(state.mode, .repeatAll, "切模式生效")
        XCTAssertEqual(state.index, 1, "按新模式（列表循环）推进到下一首，不卡在旧曲")
        XCTAssertEqual(state.currentItem?.id, Fixture.track("1").id)
        XCTAssertEqual(state.queue?.trackIDs.map(\.raw), ["0", "1", "2", "3"],
                       "迟到 pick 不追加")
        XCTAssertEqual(state.startIntent, .userTap, "回退走原 command(.next) 语义")
        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.userNext])
        let calls = await streams.calls
        XCTAssertEqual(calls, 2, "只解析初始曲与列表下一首；迟到 pick 不解析")
    }

    /// 曲终等待期间切模式（未点歌）：迟到 pick 作废，按新模式推进 itemEnded，不卡在「playing + 已播完」。
    func testSetModeDuringEndedWaitAdvancesInNewMode() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = GatedHeartbeatNext(result: Fixture.track("hb-stale"))
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))

        await audio.emit(.ended)
        await waitFor { await provider.isWaiting }

        await engine.send(.command(.setMode(.repeatAll)))
        await provider.release()
        await waitFor { await audio.loadedURLs.count == 2 }
        await waitFor { await engine.snapshot().index == 1 }

        let state = await engine.snapshot()
        XCTAssertEqual(state.mode, .repeatAll, "切模式生效")
        XCTAssertEqual(state.index, 1, "按新模式（列表循环）推进到下一首，不卡在旧曲末尾")
        XCTAssertEqual(state.currentItem?.id, Fixture.track("1").id)
        XCTAssertEqual(state.queue?.trackIDs.map(\.raw), ["0", "1", "2"], "迟到 pick 不追加")
        XCTAssertEqual(state.startIntent, .autoNext, "曲终回退走 itemEnded 的自动续播语义")
        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.trackEnded])
        let calls = await streams.calls
        XCTAssertEqual(calls, 2)
    }

    /// 曲终等待期间用户按暂停：迟到 pick 丢弃，不自动起播新曲、不追加队列、phase 保持 paused。
    func testPauseDuringEndedWaitDropsLatePickAndDoesNotAutoPlay() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = GatedHeartbeatNext(result: Fixture.track("hb-stale"))
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))

        await audio.emit(.ended)
        await waitFor { await provider.isWaiting }

        await engine.send(.command(.pause))
        await provider.release()
        try? await Task.sleep(for: .milliseconds(80))

        let state = await engine.snapshot()
        XCTAssertEqual(state.phase, .paused, "用户暂停赢：不自动起播新曲，phase 保持 paused")
        XCTAssertEqual(state.index, 0)
        XCTAssertEqual(state.currentItem?.id, Fixture.track("0").id)
        XCTAssertEqual(state.queue?.trackIDs.map(\.raw), ["0", "1", "2"], "迟到 pick 不追加")
        XCTAssertEqual(state.startIntent, .userTap)
        let loaded = await audio.loadedURLs.count
        XCTAssertEqual(loaded, 1, "迟到 pick 不发起新 load")
        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.trackEnded])
        let calls = await streams.calls
        XCTAssertEqual(calls, 1)
    }

    /// next 等待期间用户按暂停（`.toggle` 在 playing 时）：迟到 pick 丢弃，不追加/不切歌。
    func testPauseDuringNextWaitDropsLatePick() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = GatedHeartbeatNext(result: Fixture.track("hb-stale"))
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))

        let nextTask = Task { await engine.send(.command(.next)) }
        await waitFor { await provider.isWaiting }

        await engine.send(.command(.toggle))
        await provider.release()
        await nextTask.value
        try? await Task.sleep(for: .milliseconds(80))

        let state = await engine.snapshot()
        XCTAssertEqual(state.phase, .paused, "playing 态 toggle=暂停，生效")
        XCTAssertEqual(state.index, 0)
        XCTAssertEqual(state.currentItem?.id, Fixture.track("0").id)
        XCTAssertEqual(state.queue?.trackIDs.map(\.raw), ["0", "1", "2"], "迟到 pick 不追加")
        XCTAssertEqual(state.startIntent, .userTap)
        let loaded = await audio.loadedURLs.count
        XCTAssertEqual(loaded, 1)
        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.userNext])
        let calls = await streams.calls
        XCTAssertEqual(calls, 1)
    }

    /// paused 态 `.toggle`（=播放，用户要播）：不取消接续，迟到 pick 照常生效。
    func testResumeToggleDuringNextWaitKeepsPick() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = GatedHeartbeatNext(result: Fixture.track("hb-next"))
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))
        await engine.send(.command(.pause))

        let nextTask = Task { await engine.send(.command(.next)) }
        await waitFor { await provider.isWaiting }

        await engine.send(.command(.toggle))
        await provider.release()
        await nextTask.value
        await waitFor { await audio.loadedURLs.count == 2 }
        await waitFor { await engine.snapshot().index == 3 }

        let state = await engine.snapshot()
        XCTAssertEqual(state.queue?.trackIDs.map(\.raw), ["0", "1", "2", "hb-next"],
                       "paused 态 toggle=播放，不取消接续")
        XCTAssertEqual(state.index, 3)
        XCTAssertEqual(state.startIntent, .heartbeat)
        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.userNext])
    }

    func testUserPreviousDuringProviderWaitWinsOverLatePick() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = GatedHeartbeatNext(result: Fixture.track("hb-stale"))
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(4), startAt: 1)

        let nextTask = Task { await engine.send(.command(.next)) }
        await waitFor { await provider.isWaiting }

        await engine.send(.command(.previous))
        await waitFor { await audio.loadedURLs.count == 2 }
        await waitFor { await engine.snapshot().index == 0 }
        await provider.release()
        await nextTask.value
        try? await Task.sleep(for: .milliseconds(80))

        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 0, "上一首生效，迟到 pick 不切走")
        XCTAssertEqual(state.currentItem?.id, Fixture.track("0").id)
        XCTAssertEqual(state.queue?.trackIDs.map(\.raw), ["0", "1", "2", "3"])
        XCTAssertEqual(state.startIntent, .userTap)
        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.userNext])
        let calls = await streams.calls
        XCTAssertEqual(calls, 2)
    }

    func testUserSeekDuringProviderWaitDropsLatePick() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = GatedHeartbeatNext(result: Fixture.track("hb-stale"))
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))

        let nextTask = Task { await engine.send(.command(.next)) }
        await waitFor { await provider.isWaiting }

        await engine.send(.command(.seek(42)))
        await provider.release()
        await nextTask.value
        try? await Task.sleep(for: .milliseconds(80))

        let state = await engine.snapshot()
        XCTAssertEqual(state.position, 42, "seek 生效，不被迟到 pick 重置")
        XCTAssertEqual(state.index, 0)
        XCTAssertEqual(state.currentItem?.id, Fixture.track("0").id)
        XCTAssertEqual(state.queue?.items.count, 3)
        let loaded = await audio.loadedURLs.count
        XCTAssertEqual(loaded, 1, "迟到 pick 不发起新 load")
        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.userNext])
    }

    func testUserTapDuringEndedWaitDropsLatePick() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = GatedHeartbeatNext(result: Fixture.track("hb-stale"))
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(4))

        await audio.emit(.ended)
        await waitFor { await provider.isWaiting }

        // 等待期间用户手点第 3 行：曲终的迟到 pick 不得覆盖用户点播
        await engine.send(.userTappedRow(2))
        await waitFor { await audio.loadedURLs.count == 2 }
        await waitFor { await engine.snapshot().index == 2 }
        await provider.release()
        try? await Task.sleep(for: .milliseconds(80))

        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 2, "用户点歌生效，曲终迟到 pick 不覆盖")
        XCTAssertEqual(state.currentItem?.id, Fixture.track("2").id)
        XCTAssertEqual(state.queue?.trackIDs.map(\.raw), ["0", "1", "2", "3"], "迟到 pick 不追加")
        XCTAssertEqual(state.startIntent, .userTap)
        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.trackEnded])
        let calls = await streams.calls
        XCTAssertEqual(calls, 2)
    }

    func testUserTapDuringProviderWaitWithNilDoesNotSkipUserTrack() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = GatedHeartbeatNext(result: nil)
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(4))

        let nextTask = Task { await engine.send(.command(.next)) }
        await waitFor { await provider.isWaiting }

        // 等待期间用户点第 2 行（后面还有曲）：provider 返回 nil 也不得回退 command(.next) 把用户曲切走
        await engine.send(.userTappedRow(1))
        await waitFor { await audio.loadedURLs.count == 2 }
        await waitFor { await engine.snapshot().index == 1 }
        await provider.release()
        await nextTask.value
        try? await Task.sleep(for: .milliseconds(80))

        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 1, "provider 返回 nil 也不走原 command(.next)：不把用户刚点的曲再切走")
        XCTAssertEqual(state.currentItem?.id, Fixture.track("1").id)
        XCTAssertEqual(state.queue?.trackIDs.map(\.raw), ["0", "1", "2", "3"])
        XCTAssertEqual(state.startIntent, .userTap)
        XCTAssertEqual(state.phase, .loading, "停在用户点播曲的解析/加载态，未被切到下一首")
        let reasons = await provider.reasons
        XCTAssertEqual(reasons, [.userNext])
        let calls = await streams.calls
        XCTAssertEqual(calls, 2, "只解析初始曲与用户点播曲")
        let loaded = await audio.loadedURLs.count
        XCTAssertEqual(loaded, 2)
    }

    func testNonHeartbeatModesNeverAskProvider() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let provider = FakeHeartbeatNext(result: Fixture.track("hb-ignore"))
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .repeatAll))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))

        await engine.send(.command(.next))
        await waitFor { await audio.loadedURLs.count == 2 }
        await waitFor { await engine.snapshot().index == 1 }
        await audio.emit(.ended)
        await waitFor { await audio.loadedURLs.count == 3 }
        await waitFor { await engine.snapshot().index == 2 }

        let reasons = await provider.reasons
        XCTAssertTrue(reasons.isEmpty, "非心动模式完全不问 provider")
        let state = await engine.snapshot()
        XCTAssertEqual(state.queue?.trackIDs.map(\.raw), ["0", "1", "2"],
                       "非心动不追加 provider 曲目")
        XCTAssertEqual(state.index, 2)
        XCTAssertEqual(state.queue?.items.count, 3)
    }

    func testRepeatOneEndedNeverAsksProvider() async {
        let audio = FakeAudio()
        let provider = FakeHeartbeatNext(result: Fixture.track("hb-ignore"))
        let engine = makeEngine(audio: audio, streams: FakeStreams(result: .resolved(fixtureAudio())),
                                settings: FakeSettings(mode: .repeatOne))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(2))

        await audio.emit(.ended)
        await waitFor { await audio.loadedURLs.count == 2 }
        await audio.emit(.ready(duration: 200))
        await waitFor { await engine.snapshot().phase == .playing }

        let reasons = await provider.reasons
        XCTAssertTrue(reasons.isEmpty, "单曲循环不问 provider")
        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 0, "单曲循环重播当前曲")
        XCTAssertEqual(state.queue?.items.count, 2)
    }

    func testHeartbeatWithoutProviderKeepsLegacyBehavior() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let engine = makeEngine(audio: audio, streams: streams,
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))

        await engine.send(.command(.next))
        await waitFor { await audio.loadedURLs.count == 2 }
        await waitFor { await engine.snapshot().index == 1 }
        var state = await engine.snapshot()
        XCTAssertEqual(state.index, 1, "无 provider：command(.next) 走列表 index+1")
        XCTAssertEqual(state.startIntent, .userTap)
        XCTAssertEqual(state.queue?.items.count, 3)

        await audio.emit(.ended)
        await waitFor { await audio.loadedURLs.count == 3 }
        await waitFor { await engine.snapshot().index == 2 }
        state = await engine.snapshot()
        XCTAssertEqual(state.index, 2, "无 provider：itemEnded 走列表 index+1")
        XCTAssertEqual(state.startIntent, .autoNext)

        await audio.emit(.ended)
        await waitFor { await engine.snapshot().phase == .paused }
        state = await engine.snapshot()
        XCTAssertEqual(state.index, 2, "无 provider：心动末尾仍停住不回绕")
        XCTAssertEqual(state.queue?.items.count, 3)
        let calls = await streams.calls
        XCTAssertEqual(calls, 3, "初始 + 两次列表推进；末尾停住不再解析")
    }

    func testHeartbeatProviderIsNotAskedForNonNextCommands() async {
        let audio = FakeAudio()
        let provider = FakeHeartbeatNext(result: Fixture.track("hb-ignore"))
        let engine = makeEngine(audio: audio, streams: FakeStreams(result: .resolved(fixtureAudio())),
                                settings: FakeSettings(mode: .heartbeat))
        await engine.start()
        await engine.setHeartbeatNext(provider)
        await startPlaying(engine, audio: audio, queue: Fixture.queue(4), startAt: 1)

        await engine.send(.command(.pause))
        await engine.send(.command(.play))
        await engine.send(.command(.seek(10)))
        await engine.send(.command(.previous))
        await waitFor { await audio.loadedURLs.count == 2 }
        await waitFor { await engine.snapshot().index == 0 }

        let reasons = await provider.reasons
        XCTAssertTrue(reasons.isEmpty, "pause/play/seek/previous 不得询问 provider")
        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 0, "上一首仍走 PlaybackAdvance.previousIndex")
        XCTAssertEqual(state.queue?.items.count, 4, "上一首不改队列")
    }

    // MARK: - S2 R13：无队列改模式也落 .playMode，旧快照不丢

    func testModePersistsWithoutQueue() async {
        let oldSnapshot = PlaybackSnapshot(items: [], origin: .search, index: 0,
                                           position: 30, duration: 200, mode: .repeatAll,
                                           savedAt: Date(), completedNaturally: true)
        let settings = FakeSettings(mode: .repeatAll)
        let snapshots = FakeSnapshots(initial: oldSnapshot)
        let engine = makeEngine(audio: FakeAudio(),
                                streams: FakeStreams(result: .resolved(fixtureAudio())),
                                snapshots: snapshots, settings: settings)
        await engine.start()
        let initial = await engine.snapshot()
        XCTAssertNil(initial.queue, "无有效记忆（空队列）→ 无队列 idle")

        await engine.send(.command(.setMode(.heartbeat)))

        let savedMode = await settings.playbackMode()
        XCTAssertEqual(savedMode, .heartbeat, "无队列改模式也必须落 .playMode（R13）")
        let savedModes = await settings.savedModes
        XCTAssertEqual(savedModes, [.heartbeat])
        let saves = await snapshots.saves
        let clears = await snapshots.clears
        XCTAssertEqual(saves, 0, "无队列不保存快照")
        XCTAssertEqual(clears, 0, "无队列不删除旧快照（clear 只由 stop 触发）")
        let kept = await snapshots.load()
        XCTAssertEqual(kept, oldSnapshot, "旧快照原样保留（既有降级语义）")

        let restarted = makeEngine(audio: FakeAudio(),
                                   streams: FakeStreams(result: .resolved(fixtureAudio())),
                                   snapshots: snapshots, settings: settings)
        await restarted.start()
        let restartedState = await restarted.snapshot()
        XCTAssertEqual(restartedState.mode, .heartbeat, "重启后模式仍为心动（无队列）")
        XCTAssertNil(restartedState.queue)
    }

    // MARK: - T87 解析阶段瞬态失败自动重试

    func testResolveNoSourceAutoRetriesOnceAndPlays() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .failed(.noSource))
        await streams.enqueue(.resolved(fixtureAudio()))
        let engine = makeEngine(audio: audio, streams: streams)
        await engine.start()
        await engine.send(.startQueue(Fixture.queue(2), index: 0, intent: .userTap))
        await waitFor({ await engine.snapshot().phase == .resolving }, timeoutMs: 1_500)
        await waitFor({ await engine.snapshot().phase != .resolving }, timeoutMs: 3_000)
        let calls = await streams.calls
        XCTAssertEqual(calls, 2, "第一次 noSource 后自动重试同一首")
        let state = await engine.snapshot()
        XCTAssertNotEqual(state.phase, .failed(.noSource), "自动重试成功前不先弹失败页")
    }

    func testResolveRetryDoesNotBypass429RedLine() async {
        let streams = FakeStreams(result: .failed(.httpStatus(429)))
        let engine = makeEngine(audio: FakeAudio(), streams: streams)
        await engine.start()
        await engine.send(.startQueue(Fixture.queue(2), index: 0, intent: .userTap))
        await waitFor({ await engine.snapshot().phase == .failed(.httpStatus(429)) }, timeoutMs: 2_000)
        let calls = await streams.calls
        XCTAssertEqual(calls, 1, "429 立即停，不自动重试")
        let state = await engine.snapshot()
        XCTAssertEqual(state.phase, .failed(.httpStatus(429)))
    }

    func testResolveNoSourceStopsAfterRetryBudget() async {
        let streams = FakeStreams(result: .failed(.noSource))
        let engine = makeEngine(audio: FakeAudio(), streams: streams)
        await engine.start()
        await engine.send(.startQueue(Fixture.queue(2), index: 0, intent: .userTap))
        await waitFor({ await engine.snapshot().phase == .failed(.noSource) }, timeoutMs: 3_000)
        let calls = await streams.calls
        XCTAssertEqual(calls, PlaybackPolicies.maxResolveRetries + 1,
                       "自动重试用完才回到失败页（1 次初始 + 1 次重试）")
    }

    func testRestartKeepsSettingsModeOverLegacySnapshotMode() async {
        let queue = Fixture.queue(3)
        let oldSnapshot = PlaybackSnapshot(items: queue.items, origin: .search, index: 0,
                                           position: 30, duration: 200, mode: .shuffle,
                                           savedAt: Date(), completedNaturally: false)
        let settings = FakeSettings(mode: .repeatAll)
        let snapshots = FakeSnapshots(initial: oldSnapshot)
        let engine = makeEngine(audio: FakeAudio(),
                                streams: FakeStreams(result: .resolved(fixtureAudio())),
                                snapshots: snapshots, settings: settings)
        await engine.start()
        let state = await engine.snapshot()
        XCTAssertEqual(state.mode, .repeatAll, "模式唯一真值=SettingsStore；旧快照 shuffle 不得覆盖")
        XCTAssertEqual(state.phase, .paused)
        XCTAssertEqual(state.queue?.items.count, 3, "队列记忆照常恢复")
        XCTAssertEqual(state.position, 30)
    }

    func testModePersistsAcrossRestart() async {
        let settings = FakeSettings(mode: .repeatAll)
        let snapshots = FakeSnapshots()
        let audio1 = FakeAudio()
        let engine1 = makeEngine(audio: audio1,
                                 streams: FakeStreams(result: .resolved(fixtureAudio())),
                                 snapshots: snapshots, settings: settings)
        await engine1.start()
        await startPlaying(engine1, audio: audio1, queue: Fixture.queue(2))
        await audio1.emit(.tick(position: 42, duration: 200))
        await waitFor { await engine1.snapshot().position == 42 }

        await engine1.send(.command(.setMode(.heartbeat)))

        let savedMode = await settings.playbackMode()
        XCTAssertEqual(savedMode, .heartbeat, "切模式立即落 .playMode")
        let savedSnapshot = await snapshots.load()
        XCTAssertEqual(savedSnapshot?.mode, .heartbeat)

        let audio2 = FakeAudio()
        let engine2 = makeEngine(audio: audio2,
                                 streams: FakeStreams(result: .resolved(fixtureAudio())),
                                 snapshots: snapshots, settings: settings)
        await engine2.start()
        let paused = await engine2.snapshot()
        XCTAssertEqual(paused.phase, .paused, "重启后先停在记忆暂停态")
        XCTAssertEqual(paused.position, 42, "记忆进度保留")
        let loadedBefore = await audio2.loadedURLs
        XCTAssertTrue(loadedBefore.isEmpty, "重启不自动请求音频")
        await engine2.send(.command(.play))
        await waitFor { await audio2.loadedURLs.count == 1 }
        let state = await engine2.snapshot()
        XCTAssertEqual(state.mode, .heartbeat, "重启后模式=心动")
        XCTAssertEqual(state.index, 0)
        XCTAssertEqual(state.queue?.items.count, 2)
        let positions = await audio2.loadedPositions
        XCTAssertEqual(positions, [42], "点播放后按记忆位置续播")
    }

    // MARK: - S2 取流桥（HeartbeatStreamResolver，D-06 不升档）

    func testHeartbeatStreamResolverUsesPlaybackStreamEntry() async {
        let resolved = fixtureAudio(180)
        let streams = FakeStreams(result: .resolved(resolved))
        let resolver = HeartbeatStreamResolver(streams: streams)
        let display = Fixture.track("hb-resolve")
        let deadline = Deadline.after(TimeBudget.firstAudio)

        let result = await resolver.resolve(display, before: deadline)

        XCTAssertEqual(result, .resolved(resolved))
        let calls = await streams.calls
        XCTAssertEqual(calls, 1)
        let targets = await streams.targets
        XCTAssertEqual(targets.map(\.display), [display])
        XCTAssertEqual(targets.first?.seed, TrackSeed(display: display),
                       "默认 provider 口径：display 即取流种子")
        let intents = await streams.intents
        XCTAssertEqual(intents, [.heartbeat], "走播放意图 .heartbeat（只调 StreamServing，不升档）")

        let failing = FakeStreams(result: .failed(.noSource))
        let failed = await HeartbeatStreamResolver(streams: failing)
            .resolve(display, before: deadline)
        XCTAssertEqual(failed, .failed(.noSource), "取流失败原样返回，由引擎走候选梯子/降级")
    }

    // MARK: - S3 三 owner 接线（真实 AudioSessionArbiter + fake session/nowPlaying；FR-PLAY-014 / FR-SLEEP-006）

    private struct ArbiterHarness {
        let arbiter: AudioSessionArbiter
        let session: FakeSession
        let capture: FakeCaptureSession
        let nowPlaying: FakeNowPlaying
        let log: FakeCallLog
        let diagnostics: FakeDiagnostics
    }

    private func makeArbiterHarness() -> ArbiterHarness {
        let log = FakeCallLog()
        let session = FakeSession(log: log)
        let capture = FakeCaptureSession(log: log)
        let nowPlaying = FakeNowPlaying(log: log)
        let diagnostics = FakeDiagnostics()
        let arbiter = AudioSessionArbiter(session: session, capture: capture,
                                          nowPlaying: nowPlaying, diagnostics: diagnostics)
        return ArbiterHarness(arbiter: arbiter, session: session, capture: capture,
                              nowPlaying: nowPlaying, log: log, diagnostics: diagnostics)
    }

    /// 按 App 组合根同款接线构造引擎：`session = arbiter`、`nowPlaying = music scoped 端口`。
    private func makeArbitratedEngine(audio: FakeAudio, streams: any StreamServing,
                                      harness: ArbiterHarness,
                                      snapshots: FakeSnapshots = FakeSnapshots(),
                                      settings: FakeSettings = FakeSettings()) -> PlaybackEngine {
        PlaybackEngine(audio: audio, streams: streams,
                       nowPlaying: harness.arbiter.nowPlayingPort(for: .music),
                       session: harness.arbiter,
                       snapshots: snapshots, settings: settings,
                       diagnostics: harness.diagnostics)
    }

    private func sleepItem(_ title: String = "助眠模式", isPlaying: Bool = true) -> NowPlayingItem {
        NowPlayingItem(title: title, artist: "层摘要", album: "整夜循环", duration: 0,
                       position: 0, isPlaying: isPlaying, artworkURL: nil)
    }

    /// `.load` effect：先把 `session.activateForPlayback()`（acquire(.music)）再 `audio.load`；
    /// 锁屏经 music scoped 端口写入（owner 匹配才转发）。
    func testLoadAcquiresSessionAndRoutesNowPlayingThroughArbiter() async {
        let h = makeArbiterHarness()
        let audio = FakeAudio(log: h.log)
        let engine = makeArbitratedEngine(audio: audio,
                                          streams: FakeStreams(result: .resolved(fixtureAudio())),
                                          harness: h)
        await engine.start()

        await engine.send(.startQueue(Fixture.queue(2), index: 0, intent: .userTap))
        await waitFor { await audio.loadedURLs.count == 1 }
        // `.load` 后紧跟 `.updateNowPlaying`：等两者都落完再断言（避免只等到 load 就查锁屏/日志的竞态）。
        await waitFor { await h.log.count("audio.load") == 1 }
        await waitFor { await h.nowPlaying.updated.count == 1 }

        let owner = await h.arbiter.currentOwner()
        XCTAssertEqual(owner, .music, "load 即 acquire(.music)")
        let activations = await h.session.activations
        XCTAssertEqual(activations, 1, "load：activateForPlayback 一次")
        let entries = await h.log.entries
        XCTAssertEqual(Array(entries.prefix(2)), ["session.activate", "audio.load"],
                       "load 顺序：先激活会话，再 audio.load")
        let updated = await h.nowPlaying.updated
        XCTAssertEqual(updated.last?.title, "歌0", "music scoped 端口在 owner 匹配时写锁屏")
        let deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 0)
    }

    /// `.play` effect：先 `session.activateForPlayback()` 再 `audio.play()`。
    /// 覆盖「音乐暂停中 + 助眠占着 owner → 用户点播放」：.play 抢回 music owner（助眠让位）后才出声。
    func testPlayAcquiresSessionAndTakesOverFromSleep() async {
        let h = makeArbiterHarness()
        let audio = FakeAudio(log: h.log)
        let engine = makeArbitratedEngine(audio: audio,
                                          streams: FakeStreams(result: .resolved(fixtureAudio())),
                                          harness: h)
        await engine.start()
        let arbiter = h.arbiter
        let log = h.log
        await arbiter.registerYielder(.music) { await engine.send(.command(.pause)) }
        await arbiter.registerYielder(.sleep) { await log.append("yield:sleep") }
        await startPlaying(engine, audio: audio, queue: Fixture.queue(2))
        // 等 ready→play 的 effect 全部落完（phase=.playing 在 effect 前就发布，audio.play 在 activate 之后）。
        await waitFor { await audio.playing }

        var activations = await h.session.activations
        XCTAssertEqual(activations, 2, "load(1) + ready→play(2)：.play 也调 activateForPlayback")
        var owner = await arbiter.currentOwner()
        XCTAssertEqual(owner, .music)

        await engine.send(.command(.pause))
        owner = await arbiter.currentOwner()
        XCTAssertEqual(owner, .music, "pause 不释放 owner")
        let deactivationsAfterPause = await h.session.deactivations
        XCTAssertEqual(deactivationsAfterPause, 0)

        // 助眠抢走 owner：music yielder 暂停播放（已暂停则 no-op），会话保持激活并切给 sleep。
        await arbiter.acquire(.sleep)
        owner = await arbiter.currentOwner()
        XCTAssertEqual(owner, .sleep)
        let entriesBeforePlay = await log.entries

        // 用户在助眠占 owner 时点播放：.play 先 acquire(.music)（清旧锁屏 → sleep 让位 → 激活 music），
        // 再 audio.play()。旧 2.4.110：不能停在 sleep owner 下把音乐播出来。
        await engine.send(.command(.play))
        await waitFor { await audio.playing }

        owner = await arbiter.currentOwner()
        XCTAssertEqual(owner, .music, "点播放 → .play effect 抢回 music owner")
        activations = await h.session.activations
        XCTAssertEqual(activations, 4, "load(1)+play(2)+sleep(3)+play 再 acquire(4)")
        let deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 0, "全程不 deactivate")
        let entries = await log.entries
        let newEntries = Array(entries.dropFirst(entriesBeforePlay.count))
        XCTAssertEqual(Array(newEntries.prefix(4)),
                       ["nowPlaying.clear", "yield:sleep", "session.activate", "audio.play"],
                       "点播放：先切 owner（清旧锁屏 → sleep yielder → 激活 music），再 audio.play()")
        let state = await engine.snapshot()
        XCTAssertEqual(state.phase, .playing)
    }

    /// `.stopAudio` effect：`audio.stop()` → `nowPlaying.clear()` → `session.deactivate()`（release(.music)）。
    func testStopReleasesSessionAndClearsNowPlayingAfterAudioStop() async {
        let h = makeArbiterHarness()
        let audio = FakeAudio(log: h.log)
        let engine = makeArbitratedEngine(audio: audio,
                                          streams: FakeStreams(result: .resolved(fixtureAudio())),
                                          harness: h)
        await engine.start()
        await startPlaying(engine, audio: audio, queue: Fixture.queue(2))
        await waitFor { await audio.playing }
        let ownerBefore = await h.arbiter.currentOwner()
        XCTAssertEqual(ownerBefore, .music)

        await engine.send(.command(.stop))
        await waitFor { await h.arbiter.currentOwner() == nil }

        let owner = await h.arbiter.currentOwner()
        XCTAssertNil(owner, "stopAudio：release(.music) → owner=nil")
        let deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 1, "stopAudio 调一次 deactivate")
        let entries = await h.log.entries
        XCTAssertEqual(Array(entries.suffix(4)),
                       ["audio.stop", "nowPlaying.clear", "nowPlaying.clear", "session.deactivate"],
                       "stopAudio：audio.stop → nowPlaying.clear → session.deactivate（release 再清一次锁屏）")
        let playing = await audio.playing
        XCTAssertFalse(playing)
        let state = await engine.snapshot()
        XCTAssertEqual(state.phase, .idle)
        XCTAssertNil(state.queue)
        XCTAssertTrue(h.diagnostics.recorded.contains("audio.owner:release:music"))
        XCTAssertTrue(h.diagnostics.recorded.contains("audio.session:deactivate"))
    }

    /// pause 不 release：owner 仍是 music、不 deactivate；music owner 仍可更新锁屏播放态。
    func testPauseDoesNotReleaseSessionOrOwner() async {
        let h = makeArbiterHarness()
        let audio = FakeAudio(log: h.log)
        let engine = makeArbitratedEngine(audio: audio,
                                          streams: FakeStreams(result: .resolved(fixtureAudio())),
                                          harness: h)
        await engine.start()
        await startPlaying(engine, audio: audio, queue: Fixture.queue(2))
        await waitFor { await audio.playing }

        await engine.send(.command(.pause))
        await waitFor { await audio.playing == false }

        let owner = await h.arbiter.currentOwner()
        XCTAssertEqual(owner, .music, "pause 不释放 owner（助眠/识曲仍需经 owner 切换）")
        let deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 0, "pause 不 deactivate")
        let state = await engine.snapshot()
        XCTAssertEqual(state.phase, .paused)
        let lastUpdated = await h.nowPlaying.updated.last
        XCTAssertEqual(lastUpdated?.isPlaying, false, "暂停后 music owner 仍可更新锁屏播放态")
    }

    /// 播放中助眠 acquire(.sleep)：music yielder 暂停播放；music 暂停的迟到锁屏更新被丢弃；
    /// 不 deactivate；随后助眠写「助眠模式」。
    func testSleepAcquirePausesMusicViaArbiter() async {
        let h = makeArbiterHarness()
        let audio = FakeAudio(log: h.log)
        let engine = makeArbitratedEngine(audio: audio,
                                          streams: FakeStreams(result: .resolved(fixtureAudio())),
                                          harness: h)
        await engine.start()
        let arbiter = h.arbiter
        await arbiter.registerYielder(.music) { await engine.send(.command(.pause)) }
        await startPlaying(engine, audio: audio, queue: Fixture.queue(2))
        // 等 ready→play 的两个锁屏写入落完（load 时 isPlaying=false + play 时 true），再记基线；
        // 此后 sleep 抢占只应新增一次「清旧锁屏」，暂停的迟到 update 被丢弃。
        await waitFor { await audio.playing }
        await waitFor { await h.nowPlaying.ops.count == 2 }
        let operationsBefore = await h.nowPlaying.ops.count

        await arbiter.acquire(.sleep)

        let owner = await arbiter.currentOwner()
        XCTAssertEqual(owner, .sleep)
        let state = await engine.snapshot()
        XCTAssertEqual(state.phase, .paused, "sleep acquire → music yielder 暂停播放")
        let playing = await audio.playing
        XCTAssertFalse(playing, "助眠抢到 owner 后音乐已停声")
        let deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 0, "切换途中不 deactivate")
        let activations = await h.session.activations
        XCTAssertEqual(activations, 3, "load(1)+play(2)+sleep(3)")

        // 暂停产生 `updateNowPlaying(isPlaying:false)`：owner 已切给 sleep → music scoped 写入被丢弃。
        let operations = await h.nowPlaying.ops
        let newOperations = Array(operations.dropFirst(operationsBefore))
        XCTAssertEqual(newOperations, [.clear],
                       "助眠抢 owner：清旧锁屏；music 暂停的迟到 update 被丢弃（不盖住新 owner）")

        let sleepPort = arbiter.nowPlayingPort(for: .sleep)
        await sleepPort.update(sleepItem("助眠模式"))
        let updated = await h.nowPlaying.updated
        XCTAssertEqual(updated.last?.title, "助眠模式", "sleep owner 写锁屏")
    }

    /// 旧 2.4.110 回归：sleep owner 时远程 next/previous/seek 不切歌/不拉起音乐；
    /// 远程 play 只投给 sleep 端口，音乐保持暂停。
    func testRemoteTransportCommandsDuringSleepOwnerDoNotAdvanceMusic() async {
        let h = makeArbiterHarness()
        let audio = FakeAudio(log: h.log)
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let engine = makeArbitratedEngine(audio: audio, streams: streams, harness: h)
        await engine.start()
        let arbiter = h.arbiter
        await arbiter.registerYielder(.music) { await engine.send(.command(.pause)) }
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))
        await waitFor { await audio.playing }
        let sleepBox = CommandBox()
        let musicBox = CommandBox()
        let sleepStream = await arbiter.nowPlayingPort(for: .sleep).commands()
        let musicStream = await arbiter.nowPlayingPort(for: .music).commands()
        Task { for await command in sleepStream { await sleepBox.append(command) } }
        Task { for await command in musicStream { await musicBox.append(command) } }
        await waitFor { await h.nowPlaying.commandSubscriptions >= 1 }

        await arbiter.acquire(.sleep)
        let streamsBefore = await streams.calls
        let indexBefore = await engine.snapshot().index
        let generationBefore = await engine.snapshot().generation

        // sleep owner：远程 next/previous/seek 不投递、不切歌。
        await h.nowPlaying.emit(.next)
        await h.nowPlaying.emit(.previous)
        await h.nowPlaying.emit(.seek(30))
        try? await Task.sleep(for: .milliseconds(120))

        let receivedWhileSleep = await sleepBox.received
        XCTAssertTrue(receivedWhileSleep.isEmpty, "sleep owner 忽略 next/previous/seek")
        let musicReceived = await musicBox.received
        XCTAssertTrue(musicReceived.isEmpty, "sleep owner 时 music 收不到远程命令（旧 2.4.110）")
        var state = await engine.snapshot()
        XCTAssertEqual(state.index, indexBefore, "next/previous 不切歌")
        XCTAssertEqual(state.generation, generationBefore, "不触发新解析/加载")
        XCTAssertEqual(state.phase, .paused, "音乐保持暂停，不被远程键拉起")
        let loaded = await audio.loadedURLs.count
        XCTAssertEqual(loaded, 1, "没有新的 load")
        let streamsAfter = await streams.calls
        XCTAssertEqual(streamsAfter, streamsBefore, "不发起新的取流解析")

        // sleep owner：远程 play 只到 sleep（真实 SleepEngine 据此 resume）；音乐仍暂停。
        await h.nowPlaying.emit(.play)
        await waitFor { await sleepBox.received == [.play] }
        let sleepReceived = await sleepBox.received
        XCTAssertEqual(sleepReceived, [.play], "sleep owner：远程 play 投给 sleep 端口")
        state = await engine.snapshot()
        XCTAssertEqual(state.phase, .paused, "远程 play 不拉起音乐")
        let stillLoaded = await audio.loadedURLs.count
        XCTAssertEqual(stillLoaded, 1)
    }

    /// sleep owner 时音乐侧 stop：`.stopAudio` 的 `session.deactivate()` = release(.music) → stale no-op，
    /// 不许把助眠刚激活的会话撤掉；音乐本身仍正常停声/清自身状态。
    func testStopWhileSleepOwnsDoesNotDeactivateSleepSession() async {
        let h = makeArbiterHarness()
        let audio = FakeAudio(log: h.log)
        let engine = makeArbitratedEngine(audio: audio,
                                          streams: FakeStreams(result: .resolved(fixtureAudio())),
                                          harness: h)
        await engine.start()
        let arbiter = h.arbiter
        await arbiter.registerYielder(.music) { await engine.send(.command(.pause)) }
        await startPlaying(engine, audio: audio, queue: Fixture.queue(2))
        await waitFor { await audio.playing }
        await arbiter.acquire(.sleep)

        await engine.send(.command(.stop))
        await waitFor { await audio.playing == false }

        let owner = await arbiter.currentOwner()
        XCTAssertEqual(owner, .sleep, "音乐 stop 不得撤掉助眠 owner（stale release）")
        let deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 0, "release(.music) 不匹配 → 不 deactivate 助眠会话")
        XCTAssertTrue(h.diagnostics.recorded.contains("audio.owner:stale-release:music"),
                      "迟到的旧 owner release 记 stale-release 诊断")
        let state = await engine.snapshot()
        XCTAssertEqual(state.phase, .idle)
        XCTAssertNil(state.queue)

        // 助眠端口仍可用：清/写锁屏不被音乐 stop 影响。
        let sleepPort = arbiter.nowPlayingPort(for: .sleep)
        await sleepPort.update(sleepItem("助眠模式-继续"))
        let updated = await h.nowPlaying.updated
        XCTAssertEqual(updated.last?.title, "助眠模式-继续")
        let updatedAfter = await h.nowPlaying.updated
        XCTAssertEqual(updatedAfter.last?.title, "助眠模式-继续", "sleep owner 下锁屏仍归助眠")
    }

    /// 解析途中助眠抢 owner：music yielder 暂停解析中的歌，迟到解析结果不得 load/play 盖过助眠。
    func testSleepAcquireDuringResolvePausesMusicViaArbiter() async {
        let h = makeArbiterHarness()
        let audio = FakeAudio(log: h.log)
        let streams = GatedStreams()
        let engine = makeArbitratedEngine(audio: audio, streams: streams, harness: h)
        await engine.start()
        let arbiter = h.arbiter
        await arbiter.registerYielder(.music) { await engine.send(.command(.pause)) }
        await arbiter.registerYielder(.sleep) { await h.log.append("yield:sleep") }

        // 先把第 1 首放起来（owner=music），再由曲终推进到第 2 首解析（owner 仍是 music）。
        await engine.send(.startQueue(Fixture.queue(2), index: 0, intent: .userTap))
        await waitFor { await streams.isWaiting }
        await streams.release(.resolved(fixtureAudio()))
        await waitFor { await audio.loadedURLs.count == 1 }
        await audio.emit(.ready(duration: 200))
        await waitFor { await engine.snapshot().phase == .playing }
        // 等第 1 首的 ready→play effect 落完（audio.play 在 activate 之后），再让曲终推进第 2 首。
        await waitFor { await audio.playing }
        await audio.emit(.ended)
        await waitFor {
            let calls = await streams.calls
            let waiting = await streams.isWaiting
            return calls == 2 && waiting
        }

        var state = await engine.snapshot()
        XCTAssertEqual(state.phase, .resolving, "第 2 首正在解析")
        var owner = await arbiter.currentOwner()
        XCTAssertEqual(owner, .music, "解析途中 owner 仍是 music")

        // 助眠在解析途中 acquire(.sleep)：旧 owner 的 yielder（暂停）取消解析。
        await arbiter.acquire(.sleep)
        state = await engine.snapshot()
        XCTAssertEqual(state.phase, .paused, "sleep acquire → music yielder 暂停解析中的歌")
        owner = await arbiter.currentOwner()
        XCTAssertEqual(owner, .sleep)
        let activations = await h.session.activations
        XCTAssertEqual(activations, 3, "load(1)+play(2)+sleep(3)：解析中的第 2 首还没到 load")
        let entries = await h.log.entries
        XCTAssertEqual(Array(entries.suffix(2)), ["nowPlaying.clear", "session.activate"],
                       "助眠抢 owner：清旧锁屏 → 激活 sleep")
        let yieldCount = await h.log.count("yield:sleep")
        XCTAssertEqual(yieldCount, 0, "sleep 是新 owner，不调它的 yielder")

        // 迟到的解析结果：generation 已变、resolveTask 已取消 → 不 load/play，不盖过助眠。
        await streams.release(.resolved(fixtureAudio()))
        try? await Task.sleep(for: .milliseconds(120))

        let loadedAfter = await audio.loadedURLs.count
        XCTAssertEqual(loadedAfter, 1, "迟到解析结果不得 load/play（不盖过助眠）")
        let playing = await audio.playing
        XCTAssertFalse(playing, "曲终已停声；解析途中被暂停不会重新出声")
        let playCalls = await h.log.count("audio.play")
        XCTAssertEqual(playCalls, 1, "只播过第 1 首：迟到的第 2 首不触发 audio.play")
        let loadCalls = await h.log.count("audio.load")
        XCTAssertEqual(loadCalls, 1, "只 load 过第 1 首：迟到的第 2 首不触发 audio.load")
        state = await engine.snapshot()
        XCTAssertEqual(state.phase, .paused)
        owner = await arbiter.currentOwner()
        XCTAssertEqual(owner, .sleep, "迟到解析不改变 owner")
        let deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 0, "全程不 deactivate")
        let entriesAfter = await h.log.entries
        XCTAssertFalse(entriesAfter.contains("yield:sleep"), "解析迟到不触发 sleep 让位")
    }

    // MARK: - seek 在途（问题 8）

    func testSeekInFlightHidesStaleTicksUntilAudioSeekSettles() async {
        let audio = FakeAudio()
        let engine = makeEngine(audio: audio,
                                streams: FakeStreams(result: .resolved(fixtureAudio())))
        await engine.start()
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))

        await audio.setSeekHold(true)
        let seekTask = Task { await engine.send(.command(.seek(120))) }
        await waitFor { await audio.heldSeekCount == 1 }

        let inFlight = await engine.snapshot()
        XCTAssertEqual(inFlight.position, 0, "音频确认前不改已确认位置")
        XCTAssertEqual(inFlight.seekRevision, 1)
        XCTAssertNotNil(inFlight.pendingSeekToken)

        await audio.emit(.tick(position: 5, duration: 200))
        try? await Task.sleep(for: .milliseconds(80))
        let during = await engine.snapshot()
        XCTAssertEqual(during.position, 0, "seek 在途时旧位置 tick 不得改变确认位置")

        await audio.setSeekHold(false)
        await audio.releaseHeldSeeks()
        await seekTask.value
        await waitFor { await engine.snapshot().pendingSeekToken == nil }
        let settled = await engine.snapshot()
        XCTAssertEqual(settled.position, 120)

        await audio.emit(.tick(position: 123, duration: 200))
        await waitFor { await engine.snapshot().position == 123 }
        let after = await engine.snapshot()
        XCTAssertEqual(after.position, 123, "seek 落地后 tick 恢复更新")
    }

    func testRapidSeeksSerializeAndOnlyLatestReachesAudio() async {
        let audio = FakeAudio()
        let engine = makeEngine(audio: audio,
                                streams: FakeStreams(result: .resolved(fixtureAudio())))
        await engine.start()
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))

        await audio.setSeekHold(true)
        let first = Task { await engine.send(.command(.seek(30))) }
        await waitFor { await audio.heldSeekCount == 1 }
        await audio.setSeekHold(false)
        let second = Task { await engine.send(.command(.seek(90))) }
        await waitFor { await engine.snapshot().seekRevision == 2 }
        try? await Task.sleep(for: .milliseconds(80))
        let beforeRelease = await audio.seeks
        XCTAssertEqual(beforeRelease, [30], "旧 seek 未落地前不得并发发第二次")
        let inFlight = await engine.snapshot()
        XCTAssertEqual(inFlight.position, 0, "确认前不得先改位置")

        await audio.releaseHeldSeeks()
        await first.value
        await second.value
        await waitFor { await audio.seeks.count == 2 }
        let seeks = await audio.seeks
        XCTAssertEqual(seeks, [30, 90], "旧 seek 落地后才跑最新的目标")
        await waitFor { await engine.snapshot().pendingSeekToken == nil }
        let state = await engine.snapshot()
        XCTAssertEqual(state.position, 90)
        await audio.emit(.tick(position: 91, duration: 200))
        await waitFor { await engine.snapshot().position == 91 }
    }

    func testQueuedLatestSeekStillLandsAfterPauseDuringSlowSeek() async {
        let audio = FakeAudio()
        let engine = makeEngine(audio: audio,
                                streams: FakeStreams(result: .resolved(fixtureAudio())))
        await engine.start()
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))

        await audio.setSeekHold(true)
        let first = Task { await engine.send(.command(.seek(30))) }
        await waitFor { await audio.heldSeekCount == 1 }
        await audio.setSeekHold(false)
        let second = Task { await engine.send(.command(.seek(90))) }
        await waitFor { await engine.snapshot().seekRevision == 2 }
        try? await Task.sleep(for: .milliseconds(80))

        // 旧 seek 还在途时暂停：排队的最新 seek 不得被丢掉（UI 已在 90，音频必须也到 90）。
        await engine.send(.command(.pause))
        await audio.releaseHeldSeeks()
        await first.value
        await second.value
        await waitFor { await audio.seeks.count == 2 }
        let seeks = await audio.seeks
        XCTAssertEqual(seeks, [30, 90], "暂停期间排队的最新 seek 仍要落到音频")
        await waitFor { await engine.snapshot().pendingSeekToken == nil }
        let state = await engine.snapshot()
        XCTAssertEqual(state.position, 90)
        XCTAssertEqual(state.phase, .paused)
    }

    func testSeekArrivingRightAsSlowSeekSettlesAppliesAndTicksResume() async {
        let audio = FakeAudio()
        let engine = makeEngine(audio: audio,
                                streams: FakeStreams(result: .resolved(fixtureAudio())))
        await engine.start()
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))

        await audio.setSeekHold(true)
        let first = Task { await engine.send(.command(.seek(30))) }
        await waitFor { await audio.heldSeekCount == 1 }
        await audio.setSeekHold(false)

        // 放行旧 seek 的同一瞬间再发一次 seek：覆盖旧 seek 收尾窗口。
        await audio.releaseHeldSeeks()
        let second = Task { await engine.send(.command(.seek(90))) }
        await first.value
        await second.value
        await waitFor { await engine.snapshot().pendingSeekToken == nil }
        let state = await engine.snapshot()
        XCTAssertEqual(state.position, 90, "收尾期间进来的 seek 必须落到最新目标")
        XCTAssertEqual(state.seekRevision, 2)

        await audio.emit(.tick(position: 95, duration: 200))
        await waitFor { await engine.snapshot().position == 95 }
        let after = await engine.snapshot()
        XCTAssertEqual(after.position, 95, "最新 seek 落地后 tick 恢复生效")
    }

    func testTickNearTargetDoesNotSettleSeekBeforeAudioReturns() async {
        let audio = FakeAudio()
        let engine = makeEngine(audio: audio,
                                streams: FakeStreams(result: .resolved(fixtureAudio())))
        await engine.start()
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))

        await audio.setSeekHold(true)
        let seek = Task { await engine.send(.command(.seek(120))) }
        await waitFor { await audio.heldSeekCount == 1 }
        await audio.setSeekHold(false)
        let nearTarget = 120 + PlaybackPolicies.seekToleranceSeconds / 2
        await audio.emit(.tick(position: nearTarget, duration: 200))
        try? await Task.sleep(for: .milliseconds(80))
        let during = await engine.snapshot()
        XCTAssertNotNil(during.pendingSeekToken, "旧 tick 不能替代音频确认落点")
        XCTAssertEqual(during.position, 0)

        await audio.releaseHeldSeeks()
        await seek.value
        await waitFor { await engine.snapshot().pendingSeekToken == nil }
        let state = await engine.snapshot()
        XCTAssertEqual(state.position, 120, accuracy: 0.001, "以音频 seek 返回的落点为准")

        await audio.emit(.tick(position: 123, duration: 200))
        await waitFor { await engine.snapshot().position == 123 }
        let after = await engine.snapshot()
        XCTAssertEqual(after.position, 123, "确认后 tick 恢复生效")
    }

    func testSeekUsesActualAudioLandingWhenItDiffersFromRequest() async {
        let audio = FakeAudio()
        let engine = makeEngine(audio: audio,
                                streams: FakeStreams(result: .resolved(fixtureAudio())))
        await engine.start()
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))

        await audio.setSeekLanding(118.5)
        await engine.send(.command(.seek(120)))
        await waitFor { await engine.snapshot().pendingSeekToken == nil }
        let state = await engine.snapshot()
        XCTAssertEqual(state.position, 118.5, accuracy: 0.001,
                       "UI/歌词位置必须回到音频确认的实际落点")
    }

    func testSeekSettledPushesLockScreenProgress() async {
        let audio = FakeAudio()
        let nowPlaying = FakeNowPlaying()
        let engine = makeEngine(audio: audio,
                                streams: FakeStreams(result: .resolved(fixtureAudio())),
                                nowPlaying: nowPlaying)
        await engine.start()
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))
        let before = await nowPlaying.updated.count

        await audio.setSeekLanding(118.5)
        await engine.send(.command(.seek(120)))
        await waitFor { await engine.snapshot().pendingSeekToken == nil }
        await waitFor { await nowPlaying.updated.count > before }

        let pushed = await nowPlaying.updated
        XCTAssertEqual(pushed.count, before + 1, "T122：seek 落地后要推一次锁屏进度")
        XCTAssertEqual(pushed.last?.position ?? -1, 118.5, accuracy: 0.001,
                       "锁屏/控制中心进度必须是音频确认的实际落点")
        XCTAssertEqual(pushed.last?.isPlaying, true, "播放中锁屏仍按播放速率外推")
    }

    // MARK: - 切歌先停旧歌（问题 10）

    func testNextWhilePlayingPausesOldAudioBeforeLoad() async {
        let log = FakeCallLog()
        let audio = FakeAudio(log: log)
        let engine = makeEngine(audio: audio,
                                streams: FakeStreams(result: .resolved(fixtureAudio())))
        await engine.start()
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))
        let pausesAtStart = await log.count("audio.pause")
        XCTAssertEqual(pausesAtStart, 0, "idle 起播不 pause")

        await engine.send(.command(.next))
        await waitFor { await audio.loadedURLs.count == 2 }
        let entries = await log.entries
        guard let pause = entries.lastIndex(of: "audio.pause"),
              let load = entries.lastIndex(of: "audio.load") else {
            return XCTFail("切歌应记录 audio.pause 与 audio.load")
        }
        XCTAssertLessThan(pause, load, "旧歌先 pause，再开始新歌 load")
        let pauseCount = await log.count("audio.pause")
        XCTAssertEqual(pauseCount, 1)
    }

    func testUserTappedRowWhilePlayingPausesOldAudioBeforeLoad() async {
        let log = FakeCallLog()
        let audio = FakeAudio(log: log)
        let engine = makeEngine(audio: audio,
                                streams: FakeStreams(result: .resolved(fixtureAudio())))
        await engine.start()
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))

        await engine.send(.userTappedRow(2))
        await waitFor { await audio.loadedURLs.count == 2 }
        let pauseCount = await log.count("audio.pause")
        XCTAssertEqual(pauseCount, 1, "playing 点行先停旧歌")
        let entries = await log.entries
        guard let pause = entries.lastIndex(of: "audio.pause"),
              let load = entries.lastIndex(of: "audio.load") else {
            return XCTFail("点行切歌应记录 audio.pause 与 audio.load")
        }
        XCTAssertLessThan(pause, load)
    }

    func testNextWhilePausedDoesNotPauseAgain() async {
        let log = FakeCallLog()
        let audio = FakeAudio(log: log)
        let engine = makeEngine(audio: audio,
                                streams: FakeStreams(result: .resolved(fixtureAudio())))
        await engine.start()
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))

        await engine.send(.command(.pause))
        let pausesBefore = await log.count("audio.pause")
        XCTAssertEqual(pausesBefore, 1)
        await engine.send(.command(.next))
        await waitFor { await audio.loadedURLs.count == 2 }
        let pausesAfter = await log.count("audio.pause")
        XCTAssertEqual(pausesAfter, pausesBefore, "paused 切歌不重复 pause")
    }

    func testStartFromIdleDoesNotPauseAudio() async {
        let log = FakeCallLog()
        let audio = FakeAudio(log: log)
        let engine = makeEngine(audio: audio,
                                streams: FakeStreams(result: .resolved(fixtureAudio())))
        await engine.start()
        await engine.send(.startQueue(Fixture.queue(2), index: 0, intent: .userTap))
        await waitFor { await audio.loadedURLs.count == 1 }
        let pauseCount = await log.count("audio.pause")
        XCTAssertEqual(pauseCount, 0, "idle 起播没有旧音频可停")
    }

    // MARK: - T32 再点当前播放歌曲：只换队列不重载

    func testTappingCurrentSongAdoptsNewQueueWithoutReloading() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let engine = makeEngine(audio: audio, streams: streams)
        await engine.start()
        let starter = QueueStarter(engine: engine)
        let visible = [Fixture.track("0"), Fixture.track("1"), Fixture.track("2")]
        let tapped = visible[1]

        let started = await starter.play(from: visible, tapped: tapped.id, origin: .search)
        XCTAssertTrue(started)
        await waitFor { await audio.loadedURLs.count == 1 }
        await audio.emit(.ready(duration: 200))
        await waitFor { await engine.snapshot().phase == .playing }
        await audio.emit(.tick(position: 42, duration: 200))
        await waitFor { await engine.snapshot().position == 42 }
        let before = await engine.snapshot()
        let callsBefore = await streams.calls
        XCTAssertEqual(callsBefore, 1)

        let newVisible = [Fixture.track("9"), tapped, Fixture.track("8"), Fixture.track("7")]
        let adopted = await starter.play(from: newVisible, tapped: tapped.id, origin: .playlist)
        XCTAssertTrue(adopted)

        let after = await engine.snapshot()
        XCTAssertEqual(after.queue?.items, newVisible, "队列换成这次点中的整列")
        XCTAssertEqual(after.queue?.origin, .playlist)
        XCTAssertEqual(after.index, 1, "index 指向新队列中的当前曲")
        XCTAssertEqual(after.phase, .playing)
        XCTAssertEqual(after.position, 42, "进度不重置")
        XCTAssertEqual(after.duration, 200)
        XCTAssertEqual(after.resolved, before.resolved, "已加载音频保持")
        XCTAssertEqual(after.generation, before.generation, "不开启新解析代次")
        let callsAfter = await streams.calls
        XCTAssertEqual(callsAfter, 1, "同曲再点不重新 resolve")
        let loaded = await audio.loadedURLs
        XCTAssertEqual(loaded.count, 1, "同曲再点不重新 audio.load")
    }

    func testTappingCurrentSongWhilePausedAdoptsQueueAndStaysPaused() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let engine = makeEngine(audio: audio, streams: streams)
        await engine.start()
        let starter = QueueStarter(engine: engine)
        let visible = [Fixture.track("0"), Fixture.track("1"), Fixture.track("2")]
        let tapped = visible[1]

        await starter.play(from: visible, tapped: tapped.id, origin: .search)
        await waitFor { await audio.loadedURLs.count == 1 }
        await audio.emit(.ready(duration: 200))
        await waitFor { await engine.snapshot().phase == .playing }
        await audio.emit(.tick(position: 42, duration: 200))
        await waitFor { await engine.snapshot().position == 42 }
        await engine.send(.command(.pause))
        await waitFor { await engine.snapshot().phase == .paused }
        let before = await engine.snapshot()

        let newVisible = [tapped, Fixture.track("8")]
        let adopted = await starter.play(from: newVisible, tapped: tapped.id, origin: .playlist)
        XCTAssertTrue(adopted)

        let after = await engine.snapshot()
        XCTAssertEqual(after.queue?.items, newVisible)
        XCTAssertEqual(after.index, 0)
        XCTAssertEqual(after.phase, .paused, "暂停态再点只换队列，不自动播")
        XCTAssertEqual(after.position, before.position)
        XCTAssertEqual(after.resolved, before.resolved)
        XCTAssertEqual(after.generation, before.generation)
        let calls = await streams.calls
        XCTAssertEqual(calls, 1)
        let loaded = await audio.loadedURLs
        XCTAssertEqual(loaded.count, 1)
    }

    func testTappingCurrentSongAfterFailureResolvesAgain() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .failed(.noSource))
        let engine = makeEngine(audio: audio, streams: streams)
        await engine.start()
        let starter = QueueStarter(engine: engine)
        let visible = [Fixture.track("0"), Fixture.track("1")]
        let tapped = visible[1]

        let started = await starter.play(from: visible, tapped: tapped.id, origin: .search)
        XCTAssertTrue(started)
        await waitFor { await engine.snapshot().phase == .failed(.noSource) }
        await streams.setResult(.resolved(fixtureAudio()))

        let tappedAgain = await starter.play(from: visible, tapped: tapped.id, origin: .search)
        XCTAssertTrue(tappedAgain)
        await waitFor { await audio.loadedURLs.count == 1 }

        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 1)
        XCTAssertEqual(state.phase, .loading)
        let calls = await streams.calls
        XCTAssertEqual(calls, 3, "首次失败自动重试 1 次 + 失败态再点同一首重新 resolve")
    }

    // MARK: - T33 预取结果在推进时被消费

    func testPrefetchAudioIsConsumedByAutoAdvanceWithoutNewResolve() async {
        let audio = FakeAudio()
        let firstAudio = fixtureAudio(200, url: "https://x.example/a.mp3")
        let prefetched = fixtureAudio(180, url: "https://x.example/prefetch.mp3")
        let streams = FakeStreams(result: .resolved(firstAudio))
        let engine = makeEngine(audio: audio, streams: streams)
        await engine.start()

        await engine.send(.startQueue(Fixture.queue(2), index: 0, intent: .userTap))
        await waitFor { await audio.loadedURLs.count == 1 }
        await streams.setResult(.resolved(prefetched))
        await audio.emit(.ready(duration: 200))
        await waitFor { await engine.snapshot().phase == .playing }

        await audio.emit(.tick(position: 185, duration: 200))
        await waitFor {
            let calls = await streams.calls
            let phase = await engine.snapshot().prefetch.phase
            return calls == 2 && phase == .ready
        }
        let afterPrefetch = await engine.snapshot()
        XCTAssertEqual(afterPrefetch.prefetch.index, 1)
        XCTAssertEqual(afterPrefetch.position, 185)
        let loadedBefore = await audio.loadedURLs.count
        XCTAssertEqual(loadedBefore, 1)

        await audio.emit(.ended)
        await waitFor { await audio.loadedURLs.count == 2 }
        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 1)
        XCTAssertEqual(state.phase, .loading)
        XCTAssertEqual(state.resolved, prefetched)
        XCTAssertEqual(state.duration, 180, "duration 取预取音频实测时长")
        XCTAssertEqual(state.startIntent, .autoNext)
        XCTAssertEqual(state.prefetch, PrefetchState())
        let calls = await streams.calls
        XCTAssertEqual(calls, 2, "预取就绪：自动续播不再新增 resolve")
        let targets = await streams.targets
        XCTAssertEqual(targets.map(\.display), [Fixture.track("0"), Fixture.track("1")])
        let intents = await streams.intents
        XCTAssertEqual(intents, [.userTap, .autoNext])
        let loadedURLs = await audio.loadedURLs
        XCTAssertEqual(loadedURLs, [firstAudio.url, prefetched.url],
                       "只多一次 audio.load，且 URL 是预取 audio.url")
        let positions = await audio.loadedPositions
        XCTAssertEqual(positions, [0, 0])

        await audio.emit(.ready(duration: 200))
        await waitFor { await engine.snapshot().phase == .playing }
        let stillCalls = await streams.calls
        XCTAssertEqual(stillCalls, 2)
        let stillLoaded = await audio.loadedURLs.count
        XCTAssertEqual(stillLoaded, 2)
    }

    func testManualRowAndQueueChangeStillResolveAfterPrefetch() async {
        let audio = FakeAudio()
        let streams = FakeStreams(result: .resolved(fixtureAudio()))
        let engine = makeEngine(audio: audio, streams: streams)
        await engine.start()
        await startPlaying(engine, audio: audio, queue: Fixture.queue(3))
        await audio.emit(.tick(position: 185, duration: 200))
        await waitFor { await engine.snapshot().prefetch.phase == .ready }
        let callsAfterPrefetch = await streams.calls
        XCTAssertEqual(callsAfterPrefetch, 2)

        await engine.send(.userTappedRow(2))
        await waitFor { await audio.loadedURLs.count == 2 }
        var state = await engine.snapshot()
        XCTAssertEqual(state.index, 2)
        XCTAssertEqual(state.prefetch, PrefetchState())
        var calls = await streams.calls
        XCTAssertEqual(calls, 3, "手动点行不消费预取，重新 resolve")

        await engine.send(.startQueue(Fixture.queue(4), index: 1, intent: .userTap))
        await waitFor { await audio.loadedURLs.count == 3 }
        state = await engine.snapshot()
        XCTAssertEqual(state.index, 1)
        XCTAssertEqual(state.prefetch, PrefetchState())
        calls = await streams.calls
        XCTAssertEqual(calls, 4, "换队列不消费预取，重新 resolve")
    }
}
