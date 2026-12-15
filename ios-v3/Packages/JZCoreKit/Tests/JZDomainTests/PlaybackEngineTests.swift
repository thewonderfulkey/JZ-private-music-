import Foundation
import XCTest
import JZCore
@testable import JZDomain

actor FakeStreams: StreamServing {
    private var result: StreamResolution
    private(set) var calls = 0
    /// 实际交给取流引擎的 target（含 display + seed 分离；S2 展示身份测试核对）。
    private(set) var targets: [PlaybackTarget] = []

    init(result: StreamResolution) { self.result = result }

    func setResult(_ result: StreamResolution) { self.result = result }

    func resolve(_ target: PlaybackTarget, intent: UserIntentKind,
                 before deadline: Deadline) async -> StreamResolution {
        calls += 1
        targets.append(target)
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
}
