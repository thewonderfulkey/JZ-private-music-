import Foundation
import XCTest
import JZCore
@testable import JZDomain

actor FakeStreams: StreamServing {
    private var result: StreamResolution
    private(set) var calls = 0
    /// 实际交给取流引擎的 target（含 display + seed 分离；S2 展示身份测试核对）。
    private(set) var targets: [PlaybackTarget] = []
    /// 实际传入的播放意图（心跳预取/起播用 `.heartbeat`）。
    private(set) var intents: [UserIntentKind] = []

    init(result: StreamResolution) { self.result = result }

    func setResult(_ result: StreamResolution) { self.result = result }

    func resolve(_ target: PlaybackTarget, intent: UserIntentKind,
                 before deadline: Deadline) async -> StreamResolution {
        calls += 1
        targets.append(target)
        intents.append(intent)
        return result
    }
}

final class PlaybackEngineTests: XCTestCase {
    private func fixtureAudio(_ duration: TimeInterval = 200) -> ResolvedAudio {
        ResolvedAudio(url: URL(string: "https://x.example/a.mp3")!, backend: "test",
                      facts: AudioFacts(container: .mp3, totalBytes: 8_000_000,
                                        measuredKbps: 320, measuredDuration: duration,
                                        method: .rangeSniff),
                      identity: .same(.exactTitle), origin: .network)
    }

    private func makeEngine(audio: FakeAudio, streams: FakeStreams,
                            snapshots: FakeSnapshots = FakeSnapshots(),
                            nowPlaying: FakeNowPlaying = FakeNowPlaying(),
                            settings: FakeSettings = FakeSettings(),
                            seeds: (any TrackSeedProviding)? = nil) -> PlaybackEngine {
        if let seeds {
            return PlaybackEngine(audio: audio, streams: streams, nowPlaying: nowPlaying,
                                  session: FakeSession(), snapshots: snapshots, settings: settings,
                                  diagnostics: FakeDiagnostics(), seeds: seeds)
        }
        return PlaybackEngine(audio: audio, streams: streams, nowPlaying: nowPlaying,
                              session: FakeSession(), snapshots: snapshots, settings: settings,
                              diagnostics: FakeDiagnostics())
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
        await waitFor {
            let state = await engine.snapshot()
            return state.consecutiveNoSource >= PlaybackPolicies.autoSkipLimit
        }
        let state = await engine.snapshot()
        XCTAssertGreaterThanOrEqual(state.consecutiveNoSource, PlaybackPolicies.autoSkipLimit)
        XCTAssertEqual(state.phase, .failed(.noSource))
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

    func testSnapshotIsRestoredOnStart() async {
        let audio = FakeAudio()
        let snapshot = PlaybackSnapshot(items: (0..<3).map { Fixture.track("\($0)") },
                                        origin: .search, index: 1, position: 30,
                                        duration: 200, mode: .repeatAll,
                                        savedAt: Date(), completedNaturally: false)
        let snapshots = FakeSnapshots(initial: snapshot)
        let engine = makeEngine(audio: audio, streams: FakeStreams(result: .resolved(fixtureAudio())),
                                snapshots: snapshots)
        await engine.start()
        await waitFor { await audio.loadedPositions.first == 30 }
        let positions = await audio.loadedPositions
        XCTAssertEqual(positions.first, 30)
        let state = await engine.snapshot()
        XCTAssertEqual(state.index, 1)
    }

    func testCompletedSnapshotIsNotRestored() async {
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
        XCTAssertTrue(loaded.isEmpty, "上轮自然播完不许自动续播")
        let state = await engine.snapshot()
        XCTAssertEqual(state.phase, .idle)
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
        let oldSnapshot = PlaybackSnapshot(items: [Fixture.track("0")], origin: .search, index: 0,
                                           position: 30, duration: 200, mode: .repeatAll,
                                           savedAt: Date(), completedNaturally: true)
        let settings = FakeSettings(mode: .repeatAll)
        let snapshots = FakeSnapshots(initial: oldSnapshot)
        let engine = makeEngine(audio: FakeAudio(),
                                streams: FakeStreams(result: .resolved(fixtureAudio())),
                                snapshots: snapshots, settings: settings)
        await engine.start()
        let initial = await engine.snapshot()
        XCTAssertNil(initial.queue, "旧快照不满足恢复条件 → 无队列 idle")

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
        await waitFor { await audio2.loadedURLs.count == 1 }
        let state = await engine2.snapshot()
        XCTAssertEqual(state.mode, .heartbeat, "重启后模式=心动")
        XCTAssertEqual(state.index, 0)
        XCTAssertEqual(state.queue?.items.count, 2)
        let positions = await audio2.loadedPositions
        XCTAssertEqual(positions, [42], "断点位置仍按快照恢复")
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
}
