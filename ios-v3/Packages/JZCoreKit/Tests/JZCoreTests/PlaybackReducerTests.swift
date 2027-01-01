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

    private func audio(duration: TimeInterval = 200, kbps: Int64 = 320,
                       url: String = "https://x.example/a.mp3") -> ResolvedAudio {
        ResolvedAudio(url: URL(string: url)!, backend: "test",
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

    private func resolveIndex(_ effects: [PlaybackEffect]) -> Int? {
        for effect in effects {
            if case .resolve(let index, _) = effect { return index }
        }
        return nil
    }

    private func seekEffect(_ effects: [PlaybackEffect])
        -> (position: TimeInterval, generation: UInt64, token: UInt64)? {
        for effect in effects {
            if case .seek(let position, let generation, let token) = effect {
                return (position, generation, token)
            }
        }
        return nil
    }

    private func loadEffect(_ effects: [PlaybackEffect])
        -> (audio: ResolvedAudio, position: TimeInterval, generation: UInt64)? {
        for effect in effects {
            if case .load(let audio, let position, let generation) = effect {
                return (audio, position, generation)
            }
        }
        return nil
    }

    private func pauseBeforeResolve(_ effects: [PlaybackEffect]) -> Bool {
        guard let pause = effects.firstIndex(of: .pause),
              let resolve = effects.firstIndex(where: {
                  if case .resolve = $0 { return true } else { return false }
              }) else { return false }
        return pause < resolve
    }

    private func started(_ count: Int = 5, index: Int = 0) -> PlaybackState {
        var state = PlaybackState.idle()
        _ = reduce(&state, .startQueue(queue(count), index: index, intent: .userTap))
        return state
    }

    /// 默认 `.repeatAll`；预取窗口为最后 20 秒内（1...20s，FR-PLAY-007 / T33）。
    private func playing(_ count: Int = 5, index: Int = 0,
                         mode: PlaybackMode = .repeatAll) -> PlaybackState {
        var state = started(count, index: index)
        state.mode = mode
        _ = reduce(&state, .resolveSucceeded(state.generation, audio()))
        _ = reduce(&state, .itemReady(state.generation))
        return state
    }

    private func playingShuffle(_ count: Int = 5, index: Int = 0) -> PlaybackState {
        var state = started(count, index: index)
        _ = reduce(&state, .command(.setMode(.shuffle)))
        _ = reduce(&state, .resolveSucceeded(state.generation, audio()))
        _ = reduce(&state, .itemReady(state.generation))
        return state
    }

    /// 与 reducer 的 `shuffleNext` 同口径的预期下一首（轮内下一项 / 轮末重洗首曲）。
    private func expectedShuffleNext(_ state: PlaybackState) -> Int? {
        let count = state.shuffleOrder.count
        guard count > 0 else { return nil }
        if state.shuffleCursor + 1 < count {
            return state.shuffleOrder[state.shuffleCursor + 1]
        }
        return PlaybackShuffle.order(count: count, current: state.index,
                                     seed: state.generation &+ 1).first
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

    // MARK: - 心动追加与起播（M7-S2 FR-HB-007 / T1）

    func testHeartbeatAdvanceAppendsAndPlaysWithHeartbeatIntent() {
        var state = playing(3, index: 2, mode: .heartbeat)
        let oldItems = state.queue!.items
        let oldGeneration = state.generation
        state.consecutiveNoSource = 2
        state.prefetch = PrefetchState(index: 2, phase: .resolving, attempts: 1)
        let added = track("hb-1")

        let effects = reduce(&state, .heartbeatAdvance(added))

        XCTAssertEqual(state.queue?.items.count, 4, "只追加一首")
        XCTAssertEqual(Array(state.queue!.items.prefix(3)), oldItems, "旧前缀逐项不变")
        XCTAssertEqual(state.queue?.items.last, added)
        XCTAssertEqual(state.index, 3, "跳到新尾")
        XCTAssertEqual(state.startIntent, .heartbeat)
        XCTAssertEqual(state.phase, .resolving)
        XCTAssertEqual(state.position, 0)
        XCTAssertEqual(state.generation, oldGeneration + 1, "generation 递增（旧回调作废）")
        XCTAssertEqual(state.consecutiveNoSource, 0)
        XCTAssertEqual(state.prefetch, PrefetchState(), "清掉上一首的预取状态")
        XCTAssertTrue(effects.contains(.cancelPrefetch))
        XCTAssertEqual(resolveIndex(effects), 3)
        XCTAssertTrue(hasPersist(effects))
        XCTAssertTrue(effects.contains(.updateNowPlaying))
    }

    func testHeartbeatAdvanceJumpsToExistingIndexWithoutDuplicateAppend() {
        var state = playing(3, index: 2, mode: .heartbeat)
        let existing = state.queue!.items[1]
        let oldItems = state.queue!.items
        let oldGeneration = state.generation

        let effects = reduce(&state, .heartbeatAdvance(existing))

        XCTAssertEqual(state.queue?.items, oldItems, "已在队列 → 不重复 append、不改顺序")
        XCTAssertEqual(state.index, 1, "跳到已有下标")
        XCTAssertEqual(state.startIntent, .heartbeat)
        XCTAssertEqual(state.generation, oldGeneration + 1)
        XCTAssertEqual(resolveIndex(effects), 1)
        XCTAssertTrue(hasPersist(effects))
    }

    func testHeartbeatAdvanceRepeatedTrackAppendsOnlyOnce() {
        var state = playing(2, index: 1, mode: .heartbeat)
        let added = track("hb-repeat")
        _ = reduce(&state, .heartbeatAdvance(added))
        XCTAssertEqual(state.queue?.items.count, 3)
        XCTAssertEqual(state.index, 2)
        let queueAfterFirst = state.queue

        _ = reduce(&state, .heartbeatAdvance(added))

        XCTAssertEqual(state.queue, queueAfterFirst, "同一首再次推进不重复 append")
        XCTAssertEqual(state.index, 2)
    }

    func testHeartbeatAdvanceCreatesHeartbeatQueueWhenNoQueue() {
        var state = PlaybackState.idle(mode: .heartbeat)
        let added = track("hb-first")

        let effects = reduce(&state, .heartbeatAdvance(added))

        XCTAssertEqual(state.queue?.items, [added])
        XCTAssertEqual(state.queue?.origin, .heartbeat, "无队列时以心动来源建队列")
        XCTAssertEqual(state.index, 0)
        XCTAssertEqual(state.startIntent, .heartbeat)
        XCTAssertEqual(state.generation, 1)
        XCTAssertEqual(resolveIndex(effects), 0)
        XCTAssertTrue(hasPersist(effects))
    }

    func testItemEndedAtTailAfterHeartbeatAdvanceStillStops() {
        var state = playing(2, index: 1, mode: .heartbeat)
        _ = reduce(&state, .heartbeatAdvance(track("hb-1")))
        let tailIndex = state.index
        let effects = reduce(&state, .itemEnded(state.generation))
        XCTAssertEqual(state.index, tailIndex, "追加后的末尾仍不回绕")
        XCTAssertEqual(state.phase, .paused)
        XCTAssertFalse(hasResolve(effects))
    }

    func testHeartbeatPreviousMovesBack() {
        var state = playing(4, index: 2, mode: .heartbeat)
        _ = reduce(&state, .command(.previous))
        XCTAssertEqual(state.index, 1)
        XCTAssertEqual(state.startIntent, .userTap)

        state = playing(3, index: 0, mode: .heartbeat)
        let effects = reduce(&state, .command(.previous))
        XCTAssertEqual(state.index, 0, "第一首再上一首：停在当前")
        XCTAssertFalse(hasResolve(effects))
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

    // MARK: - 预取（FR-PLAY-007 / T33）

    func testPrefetchTriggersInsideLastTwentySecondsWindow() {
        var state = playing(3, index: 0)
        let effects = reduce(&state, .tick(state.generation, position: 185, duration: 200))
        XCTAssertTrue(hasPrefetch(effects))
        XCTAssertEqual(state.prefetch.phase, .resolving)
        XCTAssertEqual(state.prefetch.index, 1)
    }

    func testPrefetchWindowBoundariesInclusive() {
        // 剩余 20s / 15s / 1s 都在 1...20 内；剩余 25s / 0.5s 不在。
        for (position, expected) in [(180.0, true), (185.0, true), (199.0, true),
                                     (175.0, false), (199.5, false)] {
            var state = playing(3, index: 0)
            let effects = reduce(&state, .tick(state.generation, position: position, duration: 200))
            XCTAssertEqual(hasPrefetch(effects), expected, "position=\(position)")
        }
    }

    func testPrefetchDoesNotTriggerOutsideWindow() {
        var state = playing(3, index: 0)
        let effects = reduce(&state, .tick(state.generation, position: 10, duration: 200))
        XCTAssertFalse(hasPrefetch(effects))
    }

    func testPrefetchRetriesThenFails() {
        var state = playing(3, index: 0)
        _ = reduce(&state, .tick(state.generation, position: 185, duration: 200))
        let index = state.prefetch.index!
        let token = state.prefetch.token
        var effects = reduce(&state, .prefetchFailed(token: token, index: index, failure: .timeout))
        XCTAssertTrue(hasPrefetch(effects))
        effects = reduce(&state, .prefetchFailed(token: token, index: index, failure: .timeout))
        XCTAssertFalse(hasPrefetch(effects))
        XCTAssertEqual(state.prefetch.phase, .failed)
    }

    func testPrefetchDoesNotRetryNonTransientFailure() {
        for failure in [AppFailure.noSource, .httpStatus(403), .httpStatus(429), .cancelled] {
            var state = playing(3, index: 0)
            _ = reduce(&state, .tick(state.generation, position: 185, duration: 200))
            let index = state.prefetch.index!
            let token = state.prefetch.token
            let effects = reduce(&state, .prefetchFailed(token: token, index: index, failure: failure))
            XCTAssertFalse(hasPrefetch(effects), "\(failure) 不得自动重试（红线/非瞬态）")
            XCTAssertEqual(state.prefetch.phase, .failed)
        }
    }

    func testResolveFailedAfterAudioLoadedReResolvesSameSongAndBlacklistsSource() {
        var state = playing(2, index: 0)
        let failed = audio()
        state.resolved = failed
        state.phase = .loading
        let track = state.currentTrackID!
        let generation = state.generation
        let effects = reduce(&state, .resolveFailed(generation, .decodeFailed))
        XCTAssertEqual(state.index, 0, "不换歌")
        XCTAssertEqual(state.phase, .resolving)
        XCTAssertNil(state.resolved)
        XCTAssertNil(state.lastFailure)
        XCTAssertEqual(state.blacklist.count(for: track), 1)
        XCTAssertGreaterThan(state.generation, generation)
        XCTAssertTrue(effects.contains {
            if case .resolve(let index, _) = $0 { return index == 0 }
            return false
        }, "同曲重新取流（由引擎带上黑名单）")
        XCTAssertFalse(effects.contains {
            if case .load = $0 { return true }
            return false
        })
    }

    func testResolveFailedOfflineDoesNotSwitchSource() {
        var state = playing(2, index: 0)
        state.resolved = audio()
        state.phase = .loading
        let track = state.currentTrackID!
        let generation = state.generation
        _ = reduce(&state, .resolveFailed(generation, .offline))
        XCTAssertEqual(state.phase, .failed(.offline))
        XCTAssertEqual(state.blacklist.count(for: track), 0, "离线不换源（FR-SRC-008）")
    }

    /// FR-PLAY-007：通用预取只在列表循环 / 随机触发；心动（HB 自己预取）与单曲循环不触发。
    func testPrefetchSkippedInHeartbeatAndRepeatOne() {
        for mode in [PlaybackMode.heartbeat, .repeatOne] {
            var state = playing(3, index: 0, mode: mode)
            let effects = reduce(&state, .tick(state.generation, position: 185, duration: 200))
            XCTAssertFalse(hasPrefetch(effects), "\(mode) 不触发通用预取")
            XCTAssertEqual(state.prefetch, PrefetchState(), "\(mode) 预取状态保持 idle")
        }
    }

    func testPrefetchTriggersInRepeatAllAndShuffle() {
        var repeatState = playing(3, index: 0, mode: .repeatAll)
        var effects = reduce(&repeatState,
                             .tick(repeatState.generation, position: 185, duration: 200))
        XCTAssertTrue(hasPrefetch(effects), "repeatAll 在最后 20s 窗口触发通用预取")
        XCTAssertEqual(repeatState.prefetch.index, 1)

        var shuffleState = playingShuffle(5, index: 0)
        if shuffleState.shuffleCursor == shuffleState.shuffleOrder.count - 1 {
            _ = reduce(&shuffleState, .command(.previous))
            _ = reduce(&shuffleState, .resolveSucceeded(shuffleState.generation, audio()))
            _ = reduce(&shuffleState, .itemReady(shuffleState.generation))
        }
        let expected = expectedShuffleNext(shuffleState)
        effects = reduce(&shuffleState,
                         .tick(shuffleState.generation, position: 185, duration: 200))
        XCTAssertTrue(hasPrefetch(effects), "shuffle 在最后 20s 窗口触发通用预取")
        XCTAssertEqual(shuffleState.prefetch.index, expected)
    }

    func testPrefetchTargetsRepeatAllNextIndexIncludingWrap() {
        var state = playing(3, index: 2, mode: .repeatAll)
        let effects = reduce(&state, .tick(state.generation, position: 185, duration: 200))
        XCTAssertTrue(hasPrefetch(effects))
        XCTAssertEqual(state.prefetch.index, 0, "列表循环最后一首的下一首是队首")
    }

    func testPrefetchTargetsActualShuffleNextIncludingReshuffle() {
        // 轮内：目标 = 当前随机顺序里的下一首，而不是 index+1。
        var state = playingShuffle(6, index: 0)
        if state.shuffleCursor == state.shuffleOrder.count - 1 {
            _ = reduce(&state, .command(.previous))
            _ = reduce(&state, .resolveSucceeded(state.generation, audio()))
            _ = reduce(&state, .itemReady(state.generation))
        }
        let inRound = expectedShuffleNext(state)
        XCTAssertNotNil(inRound)
        let effects = reduce(&state, .tick(state.generation, position: 185, duration: 200))
        XCTAssertTrue(hasPrefetch(effects))
        XCTAssertEqual(state.prefetch.index, inRound)

        // 轮末：目标 = 重洗后的确定性首曲，且推进时选中同一首。
        var wrapState = playingShuffle(4, index: 0)
        while wrapState.shuffleCursor < wrapState.shuffleOrder.count - 1 {
            _ = reduce(&wrapState, .itemEnded(wrapState.generation))
        }
        _ = reduce(&wrapState, .resolveSucceeded(wrapState.generation, audio()))
        _ = reduce(&wrapState, .itemReady(wrapState.generation))
        let finishedIndex = wrapState.index
        let generationBefore = wrapState.generation
        let reseeded = PlaybackShuffle.order(count: 4, current: finishedIndex,
                                             seed: generationBefore &+ 1)
        let expectedWrap = reseeded.first
        let prefetchEffects = reduce(&wrapState,
                                     .tick(wrapState.generation, position: 190, duration: 200))
        XCTAssertTrue(hasPrefetch(prefetchEffects))
        XCTAssertEqual(wrapState.prefetch.index, expectedWrap, "轮末预取=重洗后首曲")

        let wrapToken = wrapState.prefetch.token
        _ = reduce(&wrapState, .prefetchReady(token: wrapToken, index: expectedWrap!,
                                              audio: audio(duration: 190)))
        let advanceEffects = reduce(&wrapState, .itemEnded(wrapState.generation))
        XCTAssertEqual(wrapState.index, expectedWrap, "推进与预取选中同一首")
        XCTAssertEqual(wrapState.shuffleOrder, reseeded, "重洗顺序与推进一致")
        XCTAssertEqual(wrapState.shuffleCursor, 0)
        XCTAssertTrue(hasLoad(advanceEffects))
        XCTAssertFalse(hasResolve(advanceEffects))
    }

    func testShufflePrefetchPlanStaysAuthoritativeAfterRetryGenerationChange() {
        var state = playingShuffle(4, index: 0)
        while state.shuffleCursor < state.shuffleOrder.count - 1 {
            _ = reduce(&state, .itemEnded(state.generation))
        }
        _ = reduce(&state, .resolveSucceeded(state.generation, audio()))
        _ = reduce(&state, .itemReady(state.generation))
        let finishedIndex = state.index
        let planSeed = state.generation &+ 1
        let planned = PlaybackShuffle.order(count: 4, current: finishedIndex,
                                            seed: planSeed)[0]
        _ = reduce(&state, .tick(state.generation, position: 190, duration: 200))
        XCTAssertEqual(state.prefetch.index, planned)
        XCTAssertEqual(state.prefetch.wrapSeed, planSeed)
        let prefetched = audio(duration: 190, url: "https://x.example/plan.mp3")
        let planToken = state.prefetch.token
        _ = reduce(&state, .prefetchReady(token: planToken, index: planned, audio: prefetched))

        // 离线失败后重试：generation 变化，但队列/模式/当前歌没变，计划仍应有效。
        _ = reduce(&state, .resolveFailed(state.generation, .offline))
        XCTAssertEqual(state.phase, .failed(.offline))
        XCTAssertEqual(state.prefetch.index, planned)
        _ = reduce(&state, .command(.play))
        _ = reduce(&state, .resolveSucceeded(state.generation, audio()))
        _ = reduce(&state, .itemReady(state.generation))

        let effects = reduce(&state, .itemEnded(state.generation))
        XCTAssertTrue(hasLoad(effects), "计划下一首优先：重试后仍直接消费预取")
        XCTAssertFalse(hasResolve(effects))
        XCTAssertEqual(state.index, planned)
        XCTAssertEqual(state.resolved, prefetched)
        XCTAssertEqual(state.shuffleOrder,
                       PlaybackShuffle.order(count: 4, current: finishedIndex, seed: planSeed))
        XCTAssertEqual(state.shuffleCursor, 0)
    }

    func testPrefetchReadyIsConsumedOnItemEndedWithoutResolve() {
        var state = playing(3, index: 0)
        _ = reduce(&state, .tick(state.generation, position: 185, duration: 200))
        let target = state.prefetch.index!
        XCTAssertEqual(target, 1)
        let token = state.prefetch.token
        let prefetched = audio(duration: 180, url: "https://x.example/prefetch.mp3")
        _ = reduce(&state, .prefetchReady(token: token, index: target, audio: prefetched))
        XCTAssertEqual(state.prefetch.phase, .ready)
        let generationBefore = state.generation

        let effects = reduce(&state, .itemEnded(state.generation))

        XCTAssertEqual(state.index, 1)
        XCTAssertEqual(state.phase, .loading)
        XCTAssertEqual(state.resolved, prefetched)
        XCTAssertEqual(state.position, 0)
        XCTAssertEqual(state.duration, 180, "duration 取预取音频实测时长")
        XCTAssertEqual(state.startIntent, .autoNext)
        XCTAssertEqual(state.generation, generationBefore + 1)
        XCTAssertEqual(state.prefetch, PrefetchState())
        XCTAssertFalse(hasResolve(effects))
        let load = loadEffect(effects)
        XCTAssertEqual(load?.audio, prefetched)
        XCTAssertEqual(load?.position, 0)
        XCTAssertEqual(load?.generation, state.generation)
        XCTAssertTrue(effects.contains(.cancelPrefetch))
        XCTAssertTrue(effects.contains(.pause), "旧音频在播先暂停")
        XCTAssertTrue(effects.contains(.updateNowPlaying))
        XCTAssertTrue(effects.contains(.persistSnapshot))
    }

    func testPrefetchReadyIsConsumedOnNextCommandWithoutResolve() {
        var state = playing(3, index: 0)
        _ = reduce(&state, .tick(state.generation, position: 185, duration: 200))
        let target = state.prefetch.index!
        let token = state.prefetch.token
        let prefetched = audio(duration: 190, url: "https://x.example/next.mp3")
        _ = reduce(&state, .prefetchReady(token: token, index: target, audio: prefetched))

        let effects = reduce(&state, .command(.next))

        XCTAssertEqual(state.index, 1)
        XCTAssertEqual(state.phase, .loading)
        XCTAssertEqual(state.resolved, prefetched)
        XCTAssertEqual(state.startIntent, .userTap)
        XCTAssertFalse(hasResolve(effects))
        let load = loadEffect(effects)
        XCTAssertEqual(load?.audio, prefetched)
        XCTAssertEqual(load?.position, 0)
    }

    func testPrefetchNotReadyFallsBackToResolve() {
        var state = playing(3, index: 0)
        _ = reduce(&state, .tick(state.generation, position: 185, duration: 200))
        XCTAssertEqual(state.prefetch.phase, .resolving)

        let effects = reduce(&state, .itemEnded(state.generation))

        XCTAssertEqual(state.index, 1)
        XCTAssertEqual(state.phase, .resolving)
        XCTAssertEqual(resolveIndex(effects), 1)
        XCTAssertFalse(hasLoad(effects))
        XCTAssertEqual(state.prefetch, PrefetchState())
        XCTAssertTrue(effects.contains(.cancelPrefetch))
    }

    func testPrefetchFailedFallsBackToResolve() {
        var state = playing(3, index: 0)
        _ = reduce(&state, .tick(state.generation, position: 185, duration: 200))
        let index = state.prefetch.index!
        let token = state.prefetch.token
        _ = reduce(&state, .prefetchFailed(token: token, index: index, failure: .timeout))
        _ = reduce(&state, .prefetchFailed(token: token, index: index, failure: .timeout))
        XCTAssertEqual(state.prefetch.phase, .failed)

        let effects = reduce(&state, .itemEnded(state.generation))

        XCTAssertEqual(state.index, 1)
        XCTAssertEqual(state.phase, .resolving)
        XCTAssertEqual(resolveIndex(effects), 1)
        XCTAssertFalse(hasLoad(effects))
        XCTAssertEqual(state.prefetch, PrefetchState())
    }

    func testPrefetchTargetMismatchFallsBackToResolve() {
        var state = playing(4, index: 0)
        state.prefetch = PrefetchState(index: 2, phase: .ready, attempts: 0,
                                       audio: audio(duration: 190,
                                                    url: "https://x.example/wrong.mp3"))

        let effects = reduce(&state, .itemEnded(state.generation))

        XCTAssertEqual(state.index, 1, "推进仍按当前模式选下一首")
        XCTAssertEqual(resolveIndex(effects), 1, "目标不一致回退 resolve")
        XCTAssertFalse(hasLoad(effects))
        XCTAssertEqual(state.prefetch, PrefetchState())
    }

    func testPrefetchReadyIsNotConsumedByManualRowOrBackward() {
        var rowState = playing(4, index: 0)
        _ = reduce(&rowState, .tick(rowState.generation, position: 185, duration: 200))
        let rowToken = rowState.prefetch.token
        _ = reduce(&rowState, .prefetchReady(token: rowToken, index: rowState.prefetch.index!,
                                             audio: audio(duration: 190,
                                                          url: "https://x.example/row.mp3")))
        let rowEffects = reduce(&rowState, .userTappedRow(2))
        XCTAssertEqual(rowState.index, 2)
        XCTAssertEqual(resolveIndex(rowEffects), 2, "手动点行重新 resolve")
        XCTAssertFalse(hasLoad(rowEffects))
        XCTAssertEqual(rowState.prefetch, PrefetchState())

        var backState = playing(4, index: 2)
        _ = reduce(&backState, .tick(backState.generation, position: 185, duration: 200))
        let backToken = backState.prefetch.token
        _ = reduce(&backState, .prefetchReady(token: backToken, index: backState.prefetch.index!,
                                              audio: audio(duration: 190,
                                                           url: "https://x.example/back.mp3")))
        let backEffects = reduce(&backState, .command(.previous))
        XCTAssertEqual(backState.index, 1)
        XCTAssertEqual(resolveIndex(backEffects), 1, "上一首不消费 forward 预取")
        XCTAssertFalse(hasLoad(backEffects))
        XCTAssertEqual(backState.prefetch, PrefetchState())
    }

    func testQueueChangeCancelsPrefetch() {
        var state = playing(4, index: 0)
        _ = reduce(&state, .tick(state.generation, position: 185, duration: 200))
        let token = state.prefetch.token
        _ = reduce(&state, .prefetchReady(token: token, index: state.prefetch.index!,
                                          audio: audio(duration: 190)))
        XCTAssertEqual(state.prefetch.phase, .ready)

        let effects = reduce(&state, .startQueue(queue(3), index: 1, intent: .userTap))

        XCTAssertEqual(state.prefetch, PrefetchState())
        XCTAssertTrue(effects.contains(.cancelPrefetch))
        XCTAssertTrue(hasResolve(effects))
        XCTAssertFalse(hasLoad(effects))
    }

    func testSetModeCancelsPrefetch() {
        var state = playing(4, index: 0)
        _ = reduce(&state, .tick(state.generation, position: 185, duration: 200))
        let token = state.prefetch.token
        _ = reduce(&state, .prefetchReady(token: token, index: state.prefetch.index!,
                                          audio: audio(duration: 190)))

        let effects = reduce(&state, .command(.setMode(.repeatOne)))

        XCTAssertEqual(state.mode, .repeatOne)
        XCTAssertEqual(state.prefetch, PrefetchState())
        XCTAssertTrue(effects.contains(.cancelPrefetch))
        XCTAssertTrue(effects.contains(.persistSnapshot))
    }

    func testRestoreAndStopCancelPrefetch() {
        var state = playing(4, index: 0)
        _ = reduce(&state, .tick(state.generation, position: 185, duration: 200))
        XCTAssertEqual(state.prefetch.phase, .resolving)

        var restored = state
        let snapshot = PlaybackSnapshot(items: (0..<3).map { track("\($0)") }, origin: .search,
                                        index: 1, position: 30, duration: 200,
                                        mode: .repeatAll, savedAt: Date(),
                                        completedNaturally: false)
        let restoreEffects = reduce(&restored, .restore(snapshot))
        XCTAssertEqual(restored.prefetch, PrefetchState())
        XCTAssertTrue(restoreEffects.contains(.cancelPrefetch))

        let stopEffects = reduce(&state, .command(.stop))
        XCTAssertEqual(state.prefetch, PrefetchState())
        XCTAssertTrue(stopEffects.contains(.cancelPrefetch))
    }

    func testDuplicateItemEndedConsumesPrefetchOnlyOnce() {
        var state = playing(3, index: 0)
        _ = reduce(&state, .tick(state.generation, position: 185, duration: 200))
        let target = state.prefetch.index!
        let token = state.prefetch.token
        _ = reduce(&state, .prefetchReady(token: token, index: target, audio: audio(duration: 190)))
        let endedGeneration = state.generation

        let first = reduce(&state, .itemEnded(endedGeneration))
        XCTAssertTrue(hasLoad(first))
        let afterFirst = state
        let duplicate = reduce(&state, .itemEnded(endedGeneration))
        XCTAssertTrue(duplicate.isEmpty, "重复的旧代 itemEnded 丢弃")
        XCTAssertEqual(state, afterFirst)
        XCTAssertEqual(state.index, target)
        XCTAssertEqual(state.phase, .loading)
    }

    // MARK: - 再点当前曲：只换队列（T32）

    func testAdoptQueueReplacesWholeQueueAndKeepsCurrentPlayback() {
        var state = playing(3, index: 0)
        _ = reduce(&state, .tick(state.generation, position: 42, duration: 200))
        let currentAudio = state.resolved
        let generationBefore = state.generation
        state.startIntent = .autoNext
        state.prefetch = PrefetchState(index: 1, phase: .ready, audio: audio(duration: 180))

        let visible = [track("9"), track("0"), track("8"), track("7")]
        let newQueue = QueueFactory.all(visible, origin: .playlist)!
        let effects = reduce(&state, .adoptQueue(newQueue, index: 1))

        XCTAssertEqual(state.queue, newQueue, "队列换成这次点中的整列")
        XCTAssertEqual(state.queue?.items, visible)
        XCTAssertEqual(state.index, 1, "index 指向新队列中的当前曲")
        XCTAssertEqual(state.phase, .playing)
        XCTAssertEqual(state.position, 42, "进度保持")
        XCTAssertEqual(state.duration, 200)
        XCTAssertEqual(state.resolved, currentAudio, "已解析音频保持")
        XCTAssertEqual(state.generation, generationBefore, "不开启新解析代次")
        XCTAssertEqual(state.startIntent, .userTap, "用户再次点中当前曲")
        XCTAssertEqual(state.prefetch, PrefetchState(), "旧预取作废")
        XCTAssertTrue(effects.contains(.cancelPrefetch))
        XCTAssertTrue(effects.contains(.updateNowPlaying))
        XCTAssertTrue(effects.contains(.persistSnapshot))
        XCTAssertFalse(hasResolve(effects))
        XCTAssertFalse(hasLoad(effects))
        XCTAssertFalse(effects.contains(.play))
    }

    func testAdoptQueueRebuildsShuffleOrderForNewQueue() {
        var state = playingShuffle(4, index: 0)
        _ = reduce(&state, .tick(state.generation, position: 42, duration: 200))
        let visible = [track("x"), track("y"), track("0"), track("z")]
        let newQueue = QueueFactory.all(visible, origin: .search)!

        _ = reduce(&state, .adoptQueue(newQueue, index: 2))

        XCTAssertEqual(state.mode, .shuffle)
        XCTAssertEqual(state.queue, newQueue)
        XCTAssertEqual(state.index, 2)
        XCTAssertEqual(state.shuffleOrder.count, 4)
        XCTAssertEqual(Set(state.shuffleOrder), Set(0..<4), "不重复不丢")
        XCTAssertEqual(state.shuffleCursor, state.shuffleOrder.firstIndex(of: 2))
        XCTAssertEqual(state.shuffleOrder[state.shuffleCursor], 2, "当前曲位于随机顺序游标")
    }

    func testAdoptQueueIgnoredForOtherTrackUnloadedOrFailed() {
        var state = playing(3, index: 0)
        let before = state
        let otherQueue = QueueFactory.all([track("9"), track("8")], origin: .search)!
        XCTAssertTrue(reduce(&state, .adoptQueue(otherQueue, index: 0)).isEmpty,
                      "目标不是当前曲不 adopt")
        XCTAssertEqual(state, before)

        var unloaded = started(3, index: 0)
        let sameQueue = QueueFactory.all([track("0"), track("1")], origin: .search)!
        XCTAssertTrue(reduce(&unloaded, .adoptQueue(sameQueue, index: 0)).isEmpty,
                      "未加载不 adopt")
        XCTAssertEqual(unloaded.phase, .resolving)
        XCTAssertNil(unloaded.resolved)

        var failed = started(3, index: 0)
        _ = reduce(&failed, .resolveFailed(failed.generation, .noSource))
        let failedBefore = failed
        XCTAssertTrue(reduce(&failed, .adoptQueue(sameQueue, index: 0)).isEmpty,
                      "失败态不 adopt")
        XCTAssertEqual(failed, failedBefore)
    }

    func testAdoptQueueCancelsPrefetch() {
        var state = playing(4, index: 0)
        _ = reduce(&state, .tick(state.generation, position: 185, duration: 200))
        let token = state.prefetch.token
        _ = reduce(&state, .prefetchReady(token: token, index: state.prefetch.index!,
                                          audio: audio(duration: 190)))
        XCTAssertEqual(state.prefetch.phase, .ready)
        let visible = [track("0"), track("9"), track("8")]
        let newQueue = QueueFactory.all(visible, origin: .playlist)!

        let effects = reduce(&state, .adoptQueue(newQueue, index: 0))

        XCTAssertEqual(state.prefetch, PrefetchState())
        XCTAssertTrue(effects.contains(.cancelPrefetch))
        XCTAssertFalse(hasResolve(effects))
        XCTAssertFalse(hasLoad(effects))
    }

    func testStalePrefetchTokenAfterAdoptQueueSameIndexIsDropped() {
        var state = playing(3, index: 0)
        let generationBefore = state.generation
        _ = reduce(&state, .tick(state.generation, position: 185, duration: 200))
        let oldToken = state.prefetch.token
        let oldIndex = state.prefetch.index!
        XCTAssertEqual(oldIndex, 1)

        // 换队列但 generation 不变（adoptQueue 复用当前音频）
        let newVisible = [track("0"), track("9"), track("8")]
        let newQueue = QueueFactory.all(newVisible, origin: .playlist)!
        let adoptEffects = reduce(&state, .adoptQueue(newQueue, index: 0))
        XCTAssertFalse(hasResolve(adoptEffects))
        XCTAssertEqual(state.generation, generationBefore, "adoptQueue 不推进 generation")
        XCTAssertEqual(state.prefetch, PrefetchState())

        // 新队列同 index 生成新计划：只有 token 能区分新旧
        _ = reduce(&state, .tick(state.generation, position: 185, duration: 200))
        let newToken = state.prefetch.token
        let newIndex = state.prefetch.index!
        XCTAssertEqual(newIndex, oldIndex, "新旧计划 index 相同")
        XCTAssertNotEqual(newToken, oldToken, "计划 token 单调递增")
        XCTAssertEqual(state.prefetch.phase, .resolving)

        // 旧 token 的 ready / failed 迟到：都不得作用于新计划
        let staleAudio = audio(duration: 190, url: "https://x.example/stale.mp3")
        let staleEffects = reduce(&state, .prefetchReady(token: oldToken, index: oldIndex,
                                                         audio: staleAudio))
        XCTAssertTrue(staleEffects.isEmpty)
        XCTAssertEqual(state.prefetch.phase, .resolving, "旧 token 不得把新计划变 ready")
        XCTAssertNil(state.prefetch.audio)
        let staleFailure = reduce(&state, .prefetchFailed(token: oldToken, index: oldIndex,
                                                          failure: .timeout))
        XCTAssertTrue(staleFailure.isEmpty)
        XCTAssertEqual(state.prefetch.attempts, 0)
        XCTAssertEqual(state.prefetch.phase, .resolving)

        // 当前 token 正常就绪并被消费，装载的是新队列下一首的新音频
        let freshAudio = audio(duration: 175, url: "https://x.example/fresh.mp3")
        _ = reduce(&state, .prefetchReady(token: newToken, index: newIndex, audio: freshAudio))
        XCTAssertEqual(state.prefetch.phase, .ready)
        XCTAssertEqual(state.prefetch.audio, freshAudio)
        let effects = reduce(&state, .itemEnded(state.generation))
        XCTAssertTrue(hasLoad(effects))
        XCTAssertFalse(hasResolve(effects))
        XCTAssertEqual(loadEffect(effects)?.audio, freshAudio)
        XCTAssertEqual(state.index, newIndex)
        XCTAssertEqual(state.currentItem, track("9"), "新队列同 index 的下一首是新曲")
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

    // MARK: - T87 解析阶段自动重试策略

    func testResolveRetryPolicyRetriesTransientButNotRedLineFailures() {
        XCTAssertTrue(PlaybackPolicies.isResolveRetryable(.noSource))
        XCTAssertTrue(PlaybackPolicies.isResolveRetryable(.timeout))
        XCTAssertTrue(PlaybackPolicies.isResolveRetryable(.decodeFailed))
        XCTAssertTrue(PlaybackPolicies.isResolveRetryable(.httpStatus(503)))
        XCTAssertFalse(PlaybackPolicies.isResolveRetryable(.httpStatus(429)))
        XCTAssertFalse(PlaybackPolicies.isResolveRetryable(.httpStatus(403)))
        XCTAssertFalse(PlaybackPolicies.isResolveRetryable(.offline))
        XCTAssertFalse(PlaybackPolicies.isResolveRetryable(.cancelled))
        XCTAssertFalse(PlaybackPolicies.isResolveRetryable(.identityRejected))
        XCTAssertFalse(PlaybackPolicies.isResolveRetryable(.unknown("bili-seed-unresolved")))
        XCTAssertEqual(PlaybackPolicies.maxResolveRetries, 1)
    }

    // MARK: - 当前曲记忆（M8-S1 r2；FR-APP-008 / FR-PLAY-012）

    func testRestoreKeepsSettingsModeAndIgnoresLegacySnapshotMode() {
        var state = PlaybackState.idle(mode: .repeatAll)
        let snapshot = PlaybackSnapshot(items: (0..<3).map { track("\($0)") }, origin: .search,
                                        index: 1, position: 30, duration: 200,
                                        mode: .shuffle, savedAt: Date(),
                                        completedNaturally: false)
        _ = reduce(&state, .restore(snapshot))
        XCTAssertEqual(state.mode, .repeatAll, "旧快照的 mode 不得覆盖已读入的设置模式")
        XCTAssertEqual(state.index, 1)
        XCTAssertEqual(state.phase, .paused)
    }

    func testRestoreLoadsMemoryAsPausedWithoutResolveOrPlay() {
        var state = PlaybackState.idle()
        let snapshot = PlaybackSnapshot(items: (0..<3).map { track("\($0)") }, origin: .search,
                                        index: 1, position: 30, duration: 200,
                                        mode: .repeatAll, savedAt: Date(),
                                        completedNaturally: false)
        let effects = reduce(&state, .restore(snapshot))
        XCTAssertEqual(state.index, 1)
        XCTAssertEqual(state.position, 30)
        XCTAssertEqual(state.phase, .paused)
        XCTAssertEqual(state.startIntent, .restore)
        XCTAssertNil(state.resolved, "重开不预先取流/不自动播")
        XCTAssertEqual(state.currentItem, track("1"))
        XCTAssertEqual(effects, [.cancelPrefetch, .updateNowPlaying])
    }

    func testRestoreKeepsAnyProgressIncludingShortAndNearEnd() {
        for position in [0.0, 2.0, 195.0, 199.5] {
            var state = PlaybackState.idle()
            let snapshot = PlaybackSnapshot(items: [track("0")], origin: .search, index: 0,
                                            position: position, duration: 200, mode: .repeatAll,
                                            savedAt: Date(), completedNaturally: false)
            _ = reduce(&state, .restore(snapshot))
            XCTAssertEqual(state.phase, .paused, "pos=\(position) 仍应恢复当前曲（暂停）")
            XCTAssertEqual(state.position, position, "pos=\(position) 原进度保留")
            XCTAssertNil(state.resolved)
        }
    }

    func testRestoreNormalizesCompletedMemoryToZero() {
        let completed = PlaybackSnapshot(items: [track("0")], origin: .search, index: 0,
                                         position: 30, duration: 200, mode: .repeatAll,
                                         savedAt: Date(), completedNaturally: true)
        var state = PlaybackState.idle()
        let effects = reduce(&state, .restore(completed))
        XCTAssertEqual(state.phase, .paused)
        XCTAssertEqual(state.position, 0, "自然播完仍记住歌，进度归 0")
        XCTAssertEqual(state.currentItem, track("0"))
        XCTAssertEqual(effects, [.cancelPrefetch, .updateNowPlaying])

        let endedAtTail = PlaybackSnapshot(items: [track("0")], origin: .search, index: 0,
                                           position: 200, duration: 200, mode: .repeatAll,
                                           savedAt: Date(), completedNaturally: false)
        var tailState = PlaybackState.idle()
        _ = reduce(&tailState, .restore(endedAtTail))
        XCTAssertEqual(tailState.phase, .paused)
        XCTAssertEqual(tailState.position, 0, "末尾快照同样归 0")
    }

    func testRestoreRejectsOnlyInvalidQueueMemory() {
        let bad: [PlaybackSnapshot] = [
            PlaybackSnapshot(items: [], origin: .search, index: 0, position: 30, duration: 200,
                             mode: .repeatAll, savedAt: Date(), completedNaturally: false),
            PlaybackSnapshot(items: [track("0")], origin: .search, index: -1, position: 30,
                             duration: 200, mode: .repeatAll, savedAt: Date(),
                             completedNaturally: false),
            PlaybackSnapshot(items: [track("0")], origin: .search, index: 1, position: 30,
                             duration: 200, mode: .repeatAll, savedAt: Date(),
                             completedNaturally: false),
        ]
        for snapshot in bad {
            var state = PlaybackState.idle()
            XCTAssertTrue(reduce(&state, .restore(snapshot)).isEmpty)
            XCTAssertEqual(state.phase, .idle)
            XCTAssertNil(state.queue)
        }
    }

    func testPlayFromRestoredPauseStartsAtSavedProgress() {
        var state = PlaybackState.idle()
        let snapshot = PlaybackSnapshot(items: [track("0")], origin: .search, index: 0,
                                        position: 30, duration: 200, mode: .repeatAll,
                                        savedAt: Date(), completedNaturally: false)
        _ = reduce(&state, .restore(snapshot))
        let effects = reduce(&state, .command(.play))
        XCTAssertEqual(state.phase, .resolving)
        XCTAssertEqual(state.position, 30, "点播放从记忆进度续播")
        XCTAssertTrue(hasResolve(effects))
        XCTAssertEqual(resolveIndex(effects), 0)
    }

    func testPlayFromCompletedPauseRestartsFromZero() {
        var state = playing()
        state.phase = .paused
        state.duration = 200
        state.position = 200
        let effects = reduce(&state, .command(.play))
        XCTAssertEqual(state.position, 0, "自然播完/停在末尾后点播放从头放")
        XCTAssertEqual(state.phase, .playing)
        XCTAssertEqual(seekEffect(effects)?.position, 0)
        XCTAssertEqual(state.pendingSeekToken, state.seekRevision, "从头重播也记在途令牌")
        XCTAssertTrue(effects.contains(.play))
        XCTAssertTrue(hasPersist(effects))
    }

    // MARK: - 控制（FR-PLAY-001/002）

    func testSeekClampsWithinDuration() {
        var state = playing()
        XCTAssertEqual(seekEffect(reduce(&state, .command(.seek(-5))))?.position, 0)
        XCTAssertEqual(seekEffect(reduce(&state, .command(.seek(9_999))))?.position, state.duration)
        let effects = reduce(&state, .command(.seek(42)))
        XCTAssertEqual(seekEffect(effects)?.position, 42)
        XCTAssertEqual(state.position, 0, "未确认落点前不得把请求目标当已确认位置")
    }

    // MARK: - seek 在途（问题 8）

    func testSeekSetsTargetAndRecordsInFlightToken() {
        var state = playing()
        let revision = state.seekRevision
        let effects = reduce(&state, .command(.seek(42)))
        XCTAssertEqual(state.position, 0, "音频确认前不改已确认位置")
        XCTAssertEqual(state.seekRevision, revision + 1, "每次接受 seek 递增修订号")
        XCTAssertEqual(state.pendingSeekToken, state.seekRevision)
        let seek = seekEffect(effects)
        XCTAssertEqual(seek?.position, 42)
        XCTAssertEqual(seek?.generation, state.generation)
        XCTAssertEqual(seek?.token, state.seekRevision)
    }

    func testTickDuringSeekInFlightIsIgnored() {
        var state = playing()
        let effects = reduce(&state, .command(.seek(120)))
        let token = seekEffect(effects)?.token
        XCTAssertEqual(token, state.pendingSeekToken)

        let tickEffects = reduce(&state, .tick(state.generation, position: 5, duration: 200))
        XCTAssertEqual(state.position, 0, "在途旧位置 tick 不得覆盖已确认位置")
        XCTAssertEqual(state.pendingSeekToken, token, "在途标记保持到真实落地")
        XCTAssertTrue(tickEffects.isEmpty, "被忽略的 tick 不得触发预取")
    }

    func testTickNearSeekTargetIsStillIgnoredUntilAudioConfirms() {
        var state = playing()
        _ = reduce(&state, .command(.seek(120)))
        let nearTarget = 120 + PlaybackPolicies.seekToleranceSeconds / 2
        _ = reduce(&state, .tick(state.generation, position: nearTarget, duration: 200))
        XCTAssertNotNil(state.pendingSeekToken, "旧 tick 即使落在目标容差内也不能冒充音频落点")
        XCTAssertEqual(state.position, 0)

        _ = reduce(&state, .seekSettled(generation: state.generation,
                                        token: state.pendingSeekToken ?? 0,
                                        position: nearTarget))
        XCTAssertNil(state.pendingSeekToken)
        XCTAssertEqual(state.position, nearTarget, accuracy: 0.001)

        _ = reduce(&state, .tick(state.generation, position: 123, duration: 210))
        XCTAssertEqual(state.position, 123)
        XCTAssertEqual(state.duration, 210)
    }

    func testSeekSettledClearsInFlightAndThenTicksApply() {
        var state = playing()
        let effects = reduce(&state, .command(.seek(120)))
        guard let token = seekEffect(effects)?.token else {
            return XCTFail("seek 必须有带令牌的 effect")
        }
        let settled = reduce(&state, .seekSettled(generation: state.generation, token: token,
                                                  position: 120))
        XCTAssertEqual(settled, [.updateNowPlaying],
                       "T122：seek 落点确认后要把锁屏/控制中心进度推到新位置")
        XCTAssertNil(state.pendingSeekToken)

        _ = reduce(&state, .tick(state.generation, position: 123, duration: 210))
        XCTAssertEqual(state.position, 123)
        XCTAssertEqual(state.duration, 210)
    }

    func testSeekSettledWritesAudioConfirmedPositionNotRequestedTarget() {
        var state = playing()
        let effects = reduce(&state, .command(.seek(120)))
        guard let token = seekEffect(effects)?.token else {
            return XCTFail("seek 必须有带令牌的 effect")
        }
        _ = reduce(&state, .seekSettled(generation: state.generation, token: token,
                                        position: 118.75))
        XCTAssertNil(state.pendingSeekToken)
        XCTAssertEqual(state.position, 118.75, accuracy: 0.001,
                       "确认位置必须用音频返回的实际落点，而不是请求目标")
    }

    func testStaleSeekSettledAndOldGenerationAreIgnored() {
        var state = playing()
        let first = reduce(&state, .command(.seek(30)))
        let firstToken = seekEffect(first)?.token
        let second = reduce(&state, .command(.seek(90)))
        guard let secondToken = seekEffect(second)?.token, let firstToken else {
            return XCTFail("两次 seek 都必须有令牌")
        }
        XCTAssertNotEqual(firstToken, secondToken)
        XCTAssertEqual(state.seekRevision, 2)

        _ = reduce(&state, .seekSettled(generation: state.generation, token: firstToken,
                                        position: 30))
        XCTAssertEqual(state.pendingSeekToken, secondToken, "旧令牌落地不得清掉最新 seek")
        XCTAssertEqual(state.position, 0, "旧令牌落点不得写入")
        _ = reduce(&state, .tick(state.generation, position: 5, duration: 200))
        XCTAssertEqual(state.position, 0, "最新 seek 在途期间 tick 仍被忽略")

        _ = reduce(&state, .seekSettled(generation: state.generation + 1, token: secondToken,
                                        position: 90))
        XCTAssertEqual(state.pendingSeekToken, secondToken, "旧代次落地同样忽略")

        _ = reduce(&state, .seekSettled(generation: state.generation, token: secondToken,
                                        position: 90))
        XCTAssertNil(state.pendingSeekToken)
        XCTAssertEqual(state.position, 90)
        _ = reduce(&state, .tick(state.generation, position: 91, duration: 200))
        XCTAssertEqual(state.position, 91, "落地后 tick 恢复生效")
    }

    func testConsecutiveSeeksOnlyLatestWins() {
        var state = playing()
        let first = reduce(&state, .command(.seek(30)))
        guard let firstToken = seekEffect(first)?.token else {
            return XCTFail("第一次 seek 必须有令牌")
        }
        let second = reduce(&state, .command(.seek(140)))
        guard let secondToken = seekEffect(second)?.token else {
            return XCTFail("第二次 seek 必须有令牌")
        }
        XCTAssertEqual(state.position, 0, "连续 seek 也只在确认后改位置")
        XCTAssertEqual(state.pendingSeekToken, secondToken)

        _ = reduce(&state, .seekSettled(generation: state.generation, token: firstToken,
                                        position: 30))
        _ = reduce(&state, .tick(state.generation, position: 10, duration: 200))
        XCTAssertEqual(state.position, 0, "旧 seek 不得写入，在途 tick 仍忽略")

        _ = reduce(&state, .seekSettled(generation: state.generation, token: secondToken,
                                        position: 140))
        XCTAssertNil(state.pendingSeekToken)
        XCTAssertEqual(state.position, 140)
        _ = reduce(&state, .tick(state.generation, position: 141, duration: 200))
        XCTAssertEqual(state.position, 141)
    }

    func testSeekIgnoredOutsidePlayingOrPausedDoesNotBumpRevision() {
        var state = started(3)
        let effects = reduce(&state, .command(.seek(10)))
        XCTAssertTrue(effects.isEmpty)
        XCTAssertEqual(state.seekRevision, 0)
        XCTAssertNil(state.pendingSeekToken)
    }

    func testPauseKeepsPendingSeekButStopFailureAndSwitchClearIt() {
        var state = playing()
        _ = reduce(&state, .command(.seek(50)))
        _ = reduce(&state, .command(.pause))
        XCTAssertNotNil(state.pendingSeekToken,
                        "pause 不清在途 seek：排队的最新 seek 仍须落地，恢复后不能回跳")

        state = playing()
        _ = reduce(&state, .command(.seek(50)))
        let revision = state.seekRevision
        _ = reduce(&state, .command(.stop))
        XCTAssertNil(state.pendingSeekToken, "stop 清在途 seek")
        XCTAssertEqual(state.seekRevision, revision, "stop 后修订号不回退，旧完成不会撞上新 seek")

        state = playing()
        _ = reduce(&state, .command(.seek(50)))
        _ = reduce(&state, .resolveFailed(state.generation, .noSource))
        XCTAssertNil(state.pendingSeekToken, "失败清在途 seek")

        state = playing(4, index: 1)
        _ = reduce(&state, .command(.seek(50)))
        _ = reduce(&state, .command(.next))
        XCTAssertNil(state.pendingSeekToken, "切歌清在途 seek")
    }

    // MARK: - 切歌先停旧歌（问题 10）

    func testNextWhilePlayingPausesBeforeResolve() {
        var state = playing(4, index: 1)
        let effects = reduce(&state, .command(.next))
        XCTAssertTrue(pauseBeforeResolve(effects), "playing 切歌：pause 必须在 resolve 之前")
        XCTAssertEqual(Array(effects.prefix(2)), [.cancelPrefetch, .pause])
        XCTAssertEqual(state.phase, .resolving)
        XCTAssertEqual(state.index, 2)
    }

    func testUserTappedRowWhilePlayingPausesBeforeResolve() {
        var state = playing(4, index: 0)
        let effects = reduce(&state, .userTappedRow(2))
        XCTAssertTrue(pauseBeforeResolve(effects), "playing 点行：pause 必须在 resolve 之前")
        XCTAssertEqual(state.index, 2)
    }

    func testAutoAndHeartbeatAdvanceWhilePlayingPauseBeforeResolve() {
        var state = playing(4, index: 0)
        let ended = reduce(&state, .itemEnded(state.generation))
        XCTAssertTrue(pauseBeforeResolve(ended), "自动推进也必须先停旧歌")

        var heartbeat = playing(4, index: 1, mode: .heartbeat)
        let effects = reduce(&heartbeat, .heartbeatAdvance(track("hb-next")))
        XCTAssertTrue(pauseBeforeResolve(effects), "心动接续也必须先停旧歌")
    }

    func testStartDoesNotPauseFromIdleOrPaused() {
        var idle = PlaybackState.idle()
        let idleEffects = reduce(&idle, .startQueue(queue(3), index: 0, intent: .userTap))
        XCTAssertFalse(idleEffects.contains(.pause), "idle 起播没有旧音频可停")

        var paused = playing(3, index: 0)
        _ = reduce(&paused, .command(.pause))
        let rowEffects = reduce(&paused, .userTappedRow(1))
        XCTAssertFalse(rowEffects.contains(.pause), "paused 切歌不重复 pause")
        XCTAssertTrue(hasResolve(rowEffects))

        let queueEffects = reduce(&paused, .startQueue(queue(3), index: 2, intent: .userTap))
        XCTAssertFalse(queueEffects.contains(.pause), "paused 换队列不重复 pause")
        XCTAssertTrue(hasResolve(queueEffects))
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
            .adoptQueue(queue(3), index: 0),
            .userTappedRow(1),
            .command(.play), .command(.pause), .command(.toggle),
            .command(.next), .command(.previous), .command(.seek(10)),
            .command(.setMode(.shuffle)), .command(.stop),
            .itemReady(state0Generation), .itemEnded(state0Generation),
            .tick(state0Generation, position: 100, duration: 200),
            .seekSettled(generation: state0Generation, token: 0, position: 10),
            .interruption(true), .interruption(false),
            .audioRouteChanged(.bluetooth), .audioRouteLost,
            .enterBackground, .enterForeground,
            .prefetchReady(token: 0, index: 1, audio: audio()),
            .prefetchFailed(token: 0, index: 1, failure: .timeout),
            .heartbeatAdvance(track("hb-event")),
        ]
        var state = PlaybackState.idle()
        for event in events {
            _ = reduce(&state, event)
        }
        XCTAssertNotNil(state)
    }

    private var state0Generation: UInt64 { 1 }
}

/// 预取窗口/模式纯规则（FR-PLAY-007 / T33）。
final class PrefetchRulesTests: XCTestCase {
    func testPrefetchOnlyRepeatAllAndShuffle() {
        for mode in [PlaybackMode.repeatAll, .shuffle] {
            XCTAssertTrue(PrefetchRules.shouldPrefetch(remaining: 15, index: 0,
                                                       queueCount: 2, mode: mode),
                          "\(mode) 在窗口内应预取")
        }
        for mode in [PlaybackMode.heartbeat, .repeatOne] {
            XCTAssertFalse(PrefetchRules.shouldPrefetch(remaining: 15, index: 0,
                                                        queueCount: 2, mode: mode),
                           "\(mode) 不触发通用预取")
        }
    }

    func testPrefetchWindowIsLastTwentySecondsInclusive() {
        XCTAssertTrue(PrefetchRules.shouldPrefetch(remaining: 20, index: 0,
                                                   queueCount: 2, mode: .repeatAll))
        XCTAssertTrue(PrefetchRules.shouldPrefetch(remaining: 15, index: 0,
                                                   queueCount: 2, mode: .repeatAll))
        XCTAssertTrue(PrefetchRules.shouldPrefetch(remaining: 1, index: 0,
                                                   queueCount: 2, mode: .repeatAll))
        XCTAssertFalse(PrefetchRules.shouldPrefetch(remaining: 20.1, index: 0,
                                                    queueCount: 2, mode: .repeatAll))
        XCTAssertFalse(PrefetchRules.shouldPrefetch(remaining: 0.9, index: 0,
                                                    queueCount: 2, mode: .repeatAll))
        XCTAssertFalse(PrefetchRules.shouldPrefetch(remaining: 25, index: 0,
                                                    queueCount: 2, mode: .repeatAll))
    }

    func testPrefetchEveryModeWithNextHasTarget() {
        XCTAssertTrue(PrefetchRules.shouldPrefetch(remaining: 15, index: 1,
                                                   queueCount: 2, mode: .repeatAll),
                      "列表循环最后一首会回绕到队首，有下一首可预取")
        XCTAssertTrue(PrefetchRules.shouldPrefetch(remaining: 15, index: 1,
                                                   queueCount: 2, mode: .shuffle),
                      "随机最后一格会重洗，有下一首可预取")
        XCTAssertFalse(PrefetchRules.shouldPrefetch(remaining: 15, index: 0,
                                                    queueCount: 1, mode: .shuffle),
                       "只有一首没有下一首")
        XCTAssertFalse(PrefetchRules.shouldPrefetch(remaining: 15, index: 0,
                                                    queueCount: 1, mode: .repeatAll),
                       "只有一首没有下一首")
        XCTAssertFalse(PrefetchRules.shouldPrefetch(remaining: 15, index: 3,
                                                    queueCount: 2, mode: .repeatAll),
                       "下标越界不预取")
    }
}
