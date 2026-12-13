import Foundation
import XCTest
import JZCore
@testable import JZDomain

actor FakeStreams: StreamServing {
    private var result: StreamResolution
    private(set) var calls = 0

    init(result: StreamResolution) { self.result = result }

    func setResult(_ result: StreamResolution) { self.result = result }

    func resolve(_ target: PlaybackTarget, intent: UserIntentKind,
                 before deadline: Deadline) async -> StreamResolution {
        calls += 1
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
                            settings: FakeSettings = FakeSettings()) -> PlaybackEngine {
        PlaybackEngine(audio: audio, streams: streams, nowPlaying: nowPlaying,
                       session: FakeSession(), snapshots: snapshots, settings: settings,
                       diagnostics: FakeDiagnostics())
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
}
