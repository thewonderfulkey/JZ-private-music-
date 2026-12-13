import XCTest
@testable import JZCore

final class PlaybackReducerTests: XCTestCase {
    private func track(_ raw: String, duration: TimeInterval = 200) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: "qq", raw: raw), title: "歌\(raw)",
                       artists: ["歌手"], album: "专辑", duration: duration,
                       coverURL: nil, platform: .qq)
    }

    private func queue(_ count: Int) -> PlayQueue {
        QueueFactory.all((0..<count).map { track("\($0)") }, origin: .search)!
    }

    private func audio(duration: TimeInterval = 200, kbps: Int64 = 320) -> ResolvedAudio {
        ResolvedAudio(url: URL(string: "https://x.example/a.mp3")!, backend: "test",
                      facts: AudioFacts(container: .mp3, totalBytes: 8_000_000,
                                        measuredKbps: kbps, measuredDuration: duration,
                                        method: .rangeSniff),
                      identity: .same(.exactTitle), origin: .network)
    }

    private func hasResolve(_ effects: [PlaybackEffect]) -> Bool {
        effects.contains { if case .resolve = $0 { return true } else { return false } }
    }

    private func hasLoad(_ effects: [PlaybackEffect]) -> Bool {
        effects.contains { if case .load = $0 { return true } else { return false } }
    }

    private func hasPrefetch(_ effects: [PlaybackEffect]) -> Bool {
        effects.contains { if case .prefetch = $0 { return true } else { return false } }
    }

    private func hasPersist(_ effects: [PlaybackEffect]) -> Bool {
        effects.contains { if case .persistSnapshot = $0 { return true } else { return false } }
    }

    private func started(_ count: Int = 5, index: Int = 0) -> PlaybackState {
        var state = PlaybackState.idle()
        _ = reduce(&state, .startQueue(queue(count), index: index, intent: .userTap))
        return state
    }

    private func playing(_ count: Int = 5, index: Int = 0) -> PlaybackState {
        var state = started(count, index: index)
        _ = reduce(&state, .resolveSucceeded(state.generation, audio()))
        _ = reduce(&state, .itemReady(state.generation))
        return state
    }

    // MARK: - 起播（FR-PLAY-003/004）

    func testStartQueueEntersResolvingAndBumpsGeneration() {
        var state = PlaybackState.idle()
        let effects = reduce(&state, .startQueue(queue(5), index: 0, intent: .userTap))
        XCTAssertEqual(state.phase, .resolving)
        XCTAssertEqual(state.index, 0)
        XCTAssertEqual(state.generation, 1)
        XCTAssertEqual(state.queue?.count, 5)
        XCTAssertTrue(hasResolve(effects))
        XCTAssertTrue(hasPersist(effects))
    }

    func testUserTappedRowMovesToThatRowWithoutRebuildingQueue() {
        var state = started(5, index: 0)
        let originalQueue = state.queue
        _ = reduce(&state, .userTappedRow(3))
        XCTAssertEqual(state.index, 3)
        XCTAssertEqual(state.queue, originalQueue)
        XCTAssertEqual(state.startIntent, .userTap)
    }

    func testUserTappedRowOutOfRangeIsIgnored() {
        var state = started(3, index: 0)
        let before = state
        _ = reduce(&state, .userTappedRow(9))
        XCTAssertEqual(state, before)
    }

    // MARK: - generation 过期丢弃

    func testStaleResolveSuccessIsDropped() {
        var state = started(3, index: 0)
        state.generation = 5
        let effects = reduce(&state, .resolveSucceeded(4, audio()))
        XCTAssertEqual(state.phase, .resolving)
        XCTAssertNil(state.resolved)
        XCTAssertFalse(hasLoad(effects))
    }

    func testStaleTickIsDropped() {
        var state = playing()
        _ = reduce(&state, .tick(state.generation + 1, position: 99, duration: 300))
        XCTAssertNotEqual(state.position, 99)
    }

    func testResolveSuccessLoadsAtCurrentPosition() {
        var state = started(3, index: 1)
        let effects = reduce(&state, .resolveSucceeded(state.generation, audio()))
        XCTAssertEqual(state.phase, .loading)
        XCTAssertNotNil(state.resolved)
        XCTAssertTrue(hasLoad(effects))
    }

    func testItemReadyEntersPlaying() {
        var state = started(3)
        _ = reduce(&state, .resolveSucceeded(state.generation, audio()))
        let effects = reduce(&state, .itemReady(state.generation))
        XCTAssertEqual(state.phase, .playing)
        XCTAssertTrue(effects.contains(.play))
    }

    // MARK: - 推进（FR-PLAY-005）

    func testTickUpdatesPositionAndDuration() {
        var state = playing()
        _ = reduce(&state, .tick(state.generation, position: 42, duration: 210))
        XCTAssertEqual(state.position, 42)
        XCTAssertEqual(state.duration, 210)
    }

    func testRepeatOneKeepsSameIndex() {
        var state = playing()
        state.mode = .repeatOne
        _ = reduce(&state, .itemEnded(state.generation))
        XCTAssertEqual(state.index, 0)
    }

    func testRepeatAllWrapsAround() {
        var state = playing(3, index: 2)
        state.mode = .repeatAll
        _ = reduce(&state, .itemEnded(state.generation))
        XCTAssertEqual(state.index, 0)
    }

    func testHeartbeatStopsAtEndInsteadOfWrapping() {
        var state = playing(3, index: 2)
        state.mode = .heartbeat
        let effects = reduce(&state, .itemEnded(state.generation))
        XCTAssertEqual(state.index, 2)
        XCTAssertEqual(state.phase, .paused)
        XCTAssertFalse(hasResolve(effects))
    }

    func testNextAndPreviousFollowMode() {
        var state = playing(4, index: 1)
        _ = reduce(&state, .command(.next))
        XCTAssertEqual(state.index, 2)
        _ = reduce(&state, .command(.previous))
        XCTAssertEqual(state.index, 1)
    }

    func testPreviousAtFirstWrapsInRepeatAll() {
        var state = playing(4, index: 0)
        state.mode = .repeatAll
        _ = reduce(&state, .command(.previous))
        XCTAssertEqual(state.index, 3)
    }

    // MARK: - 失败不替用户跳歌（FR-PLAY-006 / FR-SRC-008）

    func testUserTappedFailureStaysOnThatSong() {
        var state = started(5, index: 2)
        let effects = reduce(&state, .resolveFailed(state.generation, .noSource))
        XCTAssertEqual(state.index, 2)
        XCTAssertEqual(state.phase, .failed(.noSource))
        XCTAssertFalse(hasResolve(effects))
        XCTAssertTrue(effects.contains(.report(.noSource)))
    }

    func testOfflineNeverSkipsForAnyIntent() {
        var state = started(5, index: 0)
        state.startIntent = .autoNext
        let effects = reduce(&state, .resolveFailed(state.generation, .offline))
        XCTAssertEqual(state.index, 0)
        XCTAssertEqual(state.phase, .failed(.offline))
        XCTAssertFalse(hasResolve(effects))
    }

    func testAutoNextFailureSkipsButStopsAfterLimit() {
        var state = started(6, index: 0)
        state.startIntent = .autoNext
        var skips = 0
        for _ in 0..<(PlaybackPolicies.autoSkipLimit - 1) {
            let effects = reduce(&state, .resolveFailed(state.generation, .noSource))
            if hasResolve(effects) { skips += 1 }
        }
        XCTAssertEqual(skips, PlaybackPolicies.autoSkipLimit - 1)
        XCTAssertEqual(state.consecutiveNoSource, PlaybackPolicies.autoSkipLimit - 1)

        let effects = reduce(&state, .resolveFailed(state.generation, .noSource))
        XCTAssertEqual(state.consecutiveNoSource, PlaybackPolicies.autoSkipLimit)
        XCTAssertFalse(hasResolve(effects), "连跳 3 首后必须停住")
        XCTAssertEqual(state.phase, .failed(.noSource))
    }

    func testAutoNextFailureDoesNotSkipPastQueueEnd() {
        var state = started(1, index: 0)
        state.startIntent = .autoNext
        let effects = reduce(&state, .resolveFailed(state.generation, .noSource))
        XCTAssertFalse(hasResolve(effects))
    }

    // MARK: - 随机（FR-PLAY-004/005）

    func testShufflePlaysEveryTrackExactlyOncePerRound() {
        var state = started(6, index: 0)
        _ = reduce(&state, .command(.setMode(.shuffle)))
        let order = state.shuffleOrder
        XCTAssertEqual(Set(order).count, 6, "打乱后的顺序必须覆盖整列")
        let startCursor = state.shuffleCursor
        var visited = Set([state.index])
        for _ in 0..<(order.count - 1 - startCursor) {
            _ = reduce(&state, .itemEnded(state.generation))
            XCTAssertTrue(visited.insert(state.index).inserted, "一轮内不应重复")
        }
        XCTAssertEqual(visited.count, order.count - startCursor)
    }

    func testShuffleReshuffleDoesNotStartWithJustFinishedTrack() {
        var state = started(4, index: 0)
        _ = reduce(&state, .command(.setMode(.shuffle)))
        // 走到本轮最后一首
        while state.shuffleCursor < state.shuffleOrder.count - 1 {
            _ = reduce(&state, .itemEnded(state.generation))
        }
        let finished = state.index
        _ = reduce(&state, .itemEnded(state.generation))
        XCTAssertNotEqual(state.index, finished, "重洗后的第一首不能是刚播完那首")
    }

    // MARK: - 预取（FR-PLAY-007）

    func testPrefetchTriggersInsideTwentyToThirtySecondsWindow() {
        var state = playing(3, index: 0)
        let effects = reduce(&state, .tick(state.generation, position: 175, duration: 200))
        XCTAssertTrue(hasPrefetch(effects))
        XCTAssertEqual(state.prefetch.phase, .resolving)
        XCTAssertEqual(state.prefetch.index, 1)
    }

    func testPrefetchDoesNotTriggerOutsideWindow() {
        var state = playing(3, index: 0)
        let effects = reduce(&state, .tick(state.generation, position: 10, duration: 200))
        XCTAssertFalse(hasPrefetch(effects))
    }

    func testPrefetchRetriesThenFails() {
        var state = playing(3, index: 0)
        _ = reduce(&state, .tick(state.generation, position: 175, duration: 200))
        let index = state.prefetch.index!
        var effects = reduce(&state, .prefetchFailed(index, .timeout))
        XCTAssertTrue(hasPrefetch(effects))
        effects = reduce(&state, .prefetchFailed(index, .timeout))
        XCTAssertFalse(hasPrefetch(effects))
        XCTAssertEqual(state.prefetch.phase, .failed)
    }

    // MARK: - 系统面（FR-PLAY-010 / FR-SYS-002）

    func testHeadphoneUnplugPausesAndPersists() {
        var state = playing()
        let effects = reduce(&state, .audioRouteLost)
        XCTAssertEqual(state.phase, .paused)
        XCTAssertTrue(effects.contains(.pause))
        XCTAssertTrue(hasPersist(effects))
    }

    func testInterruptionResumesOnlyWhenItPausedUs() {
        var state = playing()
        _ = reduce(&state, .interruption(true))
        XCTAssertEqual(state.phase, .paused)
        XCTAssertTrue(state.interrupted)
        var effects = reduce(&state, .interruption(false))
        XCTAssertEqual(state.phase, .playing)
        XCTAssertTrue(effects.contains(.play))

        state = playing()
        state.interrupted = false
        effects = reduce(&state, .interruption(false))
        XCTAssertEqual(state.phase, .playing)
        XCTAssertFalse(effects.contains(.play))
    }

    func testEnterBackgroundPersistsSnapshot() {
        var state = playing()
        let effects = reduce(&state, .enterBackground)
        XCTAssertTrue(hasPersist(effects))
        XCTAssertEqual(state.phase, .playing, "后台不得暂停（FR-SYS-002）")
    }

    // MARK: - 断点恢复（FR-PLAY-012）

    func testRestoreResumesWhenRulesAllow() {
        var state = PlaybackState.idle()
        let snapshot = PlaybackSnapshot(items: (0..<3).map { track("\($0)") }, origin: .search,
                                        index: 1, position: 30, duration: 200,
                                        mode: .repeatAll, savedAt: Date(),
                                        completedNaturally: false)
        let effects = reduce(&state, .restore(snapshot))
        XCTAssertEqual(state.index, 1)
        XCTAssertEqual(state.position, 30)
        XCTAssertTrue(hasResolve(effects))
    }

    func testRestoreRejectsCompletedOrTooShortSnapshots() {
        var state = PlaybackState.idle()
        let completed = PlaybackSnapshot(items: [track("0")], origin: .search, index: 0,
                                         position: 30, duration: 200, mode: .repeatAll,
                                         savedAt: Date(), completedNaturally: true)
        XCTAssertTrue(reduce(&state, .restore(completed)).isEmpty)

        let tooShort = PlaybackSnapshot(items: [track("0")], origin: .search, index: 0,
                                        position: 2, duration: 200, mode: .repeatAll,
                                        savedAt: Date(), completedNaturally: false)
        XCTAssertTrue(reduce(&state, .restore(tooShort)).isEmpty)

        let nearEnd = PlaybackSnapshot(items: [track("0")], origin: .search, index: 0,
                                       position: 195, duration: 200, mode: .repeatAll,
                                       savedAt: Date(), completedNaturally: false)
        XCTAssertTrue(reduce(&state, .restore(nearEnd)).isEmpty)
    }

    // MARK: - 控制（FR-PLAY-001/002）

    func testSeekClampsWithinDuration() {
        var state = playing()
        _ = reduce(&state, .command(.seek(-5)))
        XCTAssertEqual(state.position, 0)
        _ = reduce(&state, .command(.seek(9_999)))
        XCTAssertEqual(state.position, state.duration)
        let effects = reduce(&state, .command(.seek(42)))
        XCTAssertEqual(state.position, 42)
        XCTAssertTrue(effects.contains(.seek(42)))
    }

    func testPauseAndResumeFollowPhase() {
        var state = playing()
        _ = reduce(&state, .command(.pause))
        XCTAssertEqual(state.phase, .paused)
        _ = reduce(&state, .command(.play))
        XCTAssertEqual(state.phase, .playing)
    }

    func testFailedPlayRetriesSameSong() {
        var state = started(3, index: 1)
        _ = reduce(&state, .resolveFailed(state.generation, .noSource))
        XCTAssertEqual(state.phase, .failed(.noSource))
        let effects = reduce(&state, .command(.play))
        XCTAssertEqual(state.index, 1)
        XCTAssertEqual(state.phase, .resolving)
        XCTAssertTrue(hasResolve(effects))
    }

    func testStopClearsQueueAndOnlyStopClearsSnapshot() {
        var state = playing()
        let effects = reduce(&state, .command(.stop))
        XCTAssertNil(state.queue)
        XCTAssertEqual(state.phase, .idle)
        XCTAssertTrue(effects.contains(.stopAudio))
        // 清快照只由 stop 触发；其它事件即使队列为空也不许清（冷启动丢断点的根因）
        XCTAssertTrue(effects.contains(.clearSnapshot))
        XCTAssertFalse(effects.contains(.persistSnapshot))
    }

    func testSetModeToShuffleBuildsDeterministicOrder() {
        var state = playing(5, index: 2)
        _ = reduce(&state, .command(.setMode(.shuffle)))
        XCTAssertEqual(state.shuffleOrder.count, 5)
        XCTAssertEqual(Set(state.shuffleOrder).count, 5)
        XCTAssertEqual(state.shuffleCursor, state.shuffleOrder.firstIndex(of: 2))
    }

    // MARK: - 全事件表可穷举（NFR-TEST）

    func testEveryEventIsHandledWithoutCrash() {
        let events: [PlaybackEvent] = [
            .startQueue(queue(3), index: 0, intent: .userTap),
            .userTappedRow(1),
            .command(.play), .command(.pause), .command(.toggle),
            .command(.next), .command(.previous), .command(.seek(10)),
            .command(.setMode(.shuffle)), .command(.stop),
            .itemReady(state0Generation), .itemEnded(state0Generation),
            .tick(state0Generation, position: 100, duration: 200),
            .interruption(true), .interruption(false),
            .audioRouteChanged(.bluetooth), .audioRouteLost,
            .enterBackground, .enterForeground,
            .prefetchReady(1, audio()), .prefetchFailed(1, .timeout),
        ]
        var state = PlaybackState.idle()
        for event in events {
            _ = reduce(&state, event)
        }
        XCTAssertNotNil(state)
    }

    private var state0Generation: UInt64 { 1 }
}
