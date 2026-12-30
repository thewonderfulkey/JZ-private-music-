import Foundation
import XCTest
import JZCore
@testable import JZDomain

// MARK: - 夹具（真实 PlaybackEngine + 真实 HeartbeatEngine 端到端）

private let pbSeed = HeartbeatFixtures.track("pbSeed", title: "种子曲", artist: "种子歌手")
private let pbListA = HeartbeatFixtures.track("pbListA", title: "列表甲", artist: "列表歌手")
private let pbListB = HeartbeatFixtures.track("pbListB", title: "列表乙", artist: "列表歌手")

/// 12 首新候选：标题相同（特征对称）、歌手 新歌手1..6 轮转；顺序确定。
private func pbNewCandidates(count: Int = 12) -> [DisplayedTrack] {
    (0..<count).map { index in
        HeartbeatFixtures.track("pbNew\(index)", title: "新歌", artist: "新歌手\((index % 6) + 1)")
    }
}

/// 非冷启动 fixture：旧歌手的 3 首下载 → 画像 topArtists=[旧歌手]；搜索召回返回新候选。
private func pbSignals() -> HeartbeatSignals {
    let old = (0..<3).map { HeartbeatFixtures.track("pbOld\($0)", title: "老歌", artist: "旧歌手") }
    return HeartbeatSignals(
        downloads: old.map {
            DatedTrack(track: $0, at: HeartbeatFixtures.baseNow.addingTimeInterval(-20 * 86_400))
        },
        now: HeartbeatFixtures.baseNow)
}

/// 一个 `PlaybackEngine`（真实 reducer/effect/audio 事件）+ 一个 `HeartbeatEngine`（真实规划/接续），
/// 只替换外部端口（FakeAudio / FakePlaybackStreams / FakeSnapshots / 内存文件 / 假信号与假搜索/热榜）。
final class HeartbeatPlaybackHarness: @unchecked Sendable {
    let audio: FakeAudio
    let streams: FakePlaybackStreams
    let nowPlaying: FakeNowPlaying
    let snapshots: FakeSnapshots
    let playbackSettings: FakeSettings
    let heartbeatSettings: FakeHeartbeatSettings
    let signals: FakeHeartbeatSignals
    let hot: FakeHeartbeatHot
    let search: FakeHeartbeatSearch
    let store: HeartbeatSignalStore
    let diagnostics: HeartbeatDiagnostics
    let playback: PlaybackEngine
    let engine: HeartbeatEngine

    init(signals: HeartbeatSignals = pbSignals(),
         hotChart: [DisplayedTrack] = [],
         hotFailure: AppFailure? = nil,
         searchDefault: [DisplayedTrack] = [],
         searchResponses: [String: [DisplayedTrack]] = [:],
         mode: PlaybackMode = .heartbeat,
         snapshot: PlaybackSnapshot? = nil,
         oldShare: Double = 0.0,
         timing: HeartbeatTiming = HeartbeatTestTiming.fast) async {
        let audio = FakeAudio()
        let streams = FakePlaybackStreams()
        let nowPlaying = FakeNowPlaying()
        let snapshots = FakeSnapshots(initial: snapshot)
        let playbackSettings = FakeSettings(mode: mode)
        let diagnostics = HeartbeatDiagnostics()
        let playback = PlaybackEngine(audio: audio, streams: streams, nowPlaying: nowPlaying,
                                      session: FakeSession(), snapshots: snapshots,
                                      settings: playbackSettings, diagnostics: diagnostics)
        let heartbeatSettings = FakeHeartbeatSettings(share: oldShare)
        let signalReader = FakeHeartbeatSignals(signals)
        let hotReader = FakeHeartbeatHot(hotChart, failure: hotFailure)
        let searchReader = FakeHeartbeatSearch(responses: searchResponses,
                                               defaultSongs: searchDefault)
        let store = HeartbeatSignalStore(files: HeartbeatMemoryFiles(), diagnostics: diagnostics)
        let resolver = HeartbeatStreamResolver(streams: streams)
        let engine = HeartbeatEngine(signals: signalReader, hot: hotReader, search: searchReader,
                                     streams: resolver, settings: heartbeatSettings, store: store,
                                     playback: playback, diagnostics: diagnostics,
                                     clock: { HeartbeatFixtures.baseNow }, timing: timing)
        self.audio = audio
        self.streams = streams
        self.nowPlaying = nowPlaying
        self.snapshots = snapshots
        self.playbackSettings = playbackSettings
        self.heartbeatSettings = heartbeatSettings
        self.signals = signalReader
        self.hot = hotReader
        self.search = searchReader
        self.store = store
        self.diagnostics = diagnostics
        self.playback = playback
        self.engine = engine
    }

    /// 与 App 组合根同序：playback.start → setHeartbeatNext → engine.start。
    func start() async {
        await playback.start()
        await playback.setHeartbeatNext(engine)
        await engine.start()
    }

    func waitUntil(timeoutMs: Int = 4_000,
                   _ condition: @escaping @Sendable () async -> Bool) async -> Bool {
        let deadline = ContinuousClock().now.advanced(by: .milliseconds(timeoutMs))
        while ContinuousClock().now < deadline {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return await condition()
    }

    @discardableResult
    func waitForUpcoming(_ count: Int = 1, timeoutMs: Int = 4_000) async -> Bool {
        await waitUntil(timeoutMs: timeoutMs) { await self.engine.upcoming.count >= count }
    }

    /// 等音频 load 次数达到 `count` 并推 `.ready` 进入 playing（FakeAudio 的订阅可能稍后才挂上，故带重试）。
    func readyLoaded(count: Int, duration: TimeInterval) async -> Bool {
        let loaded = await waitUntil { await self.audio.loadedURLs.count >= count }
        guard loaded else { return false }
        for _ in 0..<40 {
            let phase = await self.playback.snapshot().phase
            if phase == .playing { return true }
            await self.audio.emit(.ready(duration: duration))
            if await waitUntil(timeoutMs: 120, { await self.playback.snapshot().phase == .playing }) {
                return true
            }
        }
        return false
    }

    /// 推 `.ended`（曲终）：由 PlaybackEngine 询问心动引擎并消费 ready pick。
    func emitEndedAndWait(currentTrack: DisplayedTrack, loadedCount: Int) async -> Bool {
        await audio.emit(.ended)
        let ok = await readyLoaded(count: loadedCount, duration: currentTrack.duration)
        let current = await playback.snapshot().currentItem?.id
        return ok && current == currentTrack.id
    }

    /// 用户点行（唯一入口：整列队列、当前项=所点行；与 `QueueStarter.play(from:tapped:origin:)` 同口径）。
    /// 注：`PlaybackEngine` 只有 `.startQueue` 才建队列；`.userTappedRow` 只用于队列已存在时移动当前项。
    func tapRow(_ tracks: [DisplayedTrack], index: Int, loadedCount: Int) async -> Bool {
        guard let queue = QueueFactory.all(tracks, origin: .search),
              index >= 0, index < queue.count else { return false }
        await playback.send(.startQueue(queue, index: index, intent: .userTap))
        return await readyLoaded(count: loadedCount, duration: tracks[index].duration)
    }

    /// 按「下一首」（PlaybackEngine `.command(.next)` → 心动 provider / 回退原逻辑）。
    func pressNext(loadedCount: Int?, duration: TimeInterval) async -> Bool {
        await playback.send(.command(.next))
        if let loadedCount {
            return await readyLoaded(count: loadedCount, duration: duration)
        }
        try? await Task.sleep(for: .milliseconds(40))
        return true
    }

    func queueIDs() async -> [TrackID] {
        let queue = await playback.snapshot().queue?.items ?? []
        return queue.map(\.id)
    }

    func currentItem() async -> DisplayedTrack? {
        await playback.snapshot().currentItem
    }
}

// MARK: - 端到端：曲终 / 下一首 / 回退 / 队列语义 / 手动点歌 / 重启恢复

final class HeartbeatPlaybackTests: XCTestCase {
    // MARK: S2-6/S2-7：曲终消费 ready pick；队列只追加；intent=.heartbeat

    func testEndedConsumesReadyPickAndOnlyAppends() async {
        let hot1 = HeartbeatFixtures.track("pbHot1", title: "热一", artist: "热歌手甲")
        let hot2 = HeartbeatFixtures.track("pbHot2", title: "热二", artist: "热歌手乙")
        let harness = await HeartbeatPlaybackHarness(signals: HeartbeatSignals(now: HeartbeatFixtures.baseNow),
                                                     hotChart: [hot1, hot2])
        await harness.start()
        let started = await harness.tapRow([pbSeed, pbListA], index: 0, loadedCount: 1)
        XCTAssertTrue(started, "起播种子曲")
        let ready = await harness.waitForUpcoming(2)
        XCTAssertTrue(ready, "起播后延迟规划填满 upcoming(2)")

        let consumedFirst = await harness.emitEndedAndWait(currentTrack: hot1, loadedCount: 2)
        XCTAssertTrue(consumedFirst, "曲终 → 消费 ready pick 并起播")
        let queueAfterFirst = await harness.queueIDs()
        XCTAssertEqual(queueAfterFirst, [pbSeed.id, pbListA.id, hot1.id],
                       "只追加到队尾：旧前缀逐项不变")
        let stateAfterFirst = await harness.playback.snapshot()
        XCTAssertEqual(stateAfterFirst.startIntent, .heartbeat, "推荐曲起播 intent=.heartbeat")
        XCTAssertEqual(stateAfterFirst.index, 2)
        let pickFirst = await harness.engine.currentPick
        XCTAssertEqual(pickFirst?.track.id, hot1.id, "currentPick = 正在播的推荐（理由条）")
        XCTAssertEqual(pickFirst?.channel, .hot)
        XCTAssertEqual(pickFirst?.chartRank, 1)
        XCTAssertEqual(pickFirst?.reasonText, "热歌榜第 1 名")
        let upcomingAfterFirst = await harness.engine.upcoming
        XCTAssertEqual(upcomingAfterFirst.map(\.track.id), [hot2.id], "消费后 upcoming 只剩第二首")

        // 再播完一首：仍只追加、旧前缀不变。
        let consumedSecond = await harness.emitEndedAndWait(currentTrack: hot2, loadedCount: 3)
        XCTAssertTrue(consumedSecond)
        let queueAfterSecond = await harness.queueIDs()
        XCTAssertEqual(queueAfterSecond, [pbSeed.id, pbListA.id, hot1.id, hot2.id])
        XCTAssertEqual(Array(queueAfterSecond.prefix(3)), queueAfterFirst, "追加前后旧前缀逐项不变")
        let pickSecond = await harness.engine.currentPick
        XCTAssertEqual(pickSecond?.track.id, hot2.id)
        XCTAssertEqual(pickSecond?.chartRank, 2)
        XCTAssertEqual(pickSecond?.reasonText, "热歌榜第 2 名")
        let stateAfterSecond = await harness.playback.snapshot()
        XCTAssertEqual(stateAfterSecond.startIntent, .heartbeat)

        // D-06：候选预取与推荐起播都只走 `.heartbeat` 播放意图（不经 Quality/升档）。
        let intents = await harness.streams.intents
        let heartbeatIntents = intents.filter { $0 == .heartbeat }
        XCTAssertGreaterThanOrEqual(heartbeatIntents.count, 4,
                                    "候选试流（热榜 2 首）+ 两次推荐起播都是 intent=.heartbeat")
        let targets = await harness.streams.targets
        XCTAssertTrue(targets.contains { $0.display.id == hot1.id }, "预取目标=候选展示身份")
        XCTAssertTrue(targets.contains { $0.display.id == hot2.id })
        XCTAssertTrue(intents.allSatisfy { $0 == .userTap || $0 == .heartbeat },
                      "只有种子起播(userTap)与心动路径(heartbeat)；无其它档位/意图")
        await harness.engine.stop()
    }

    // MARK: S2-6/S2-7：用户/锁屏「下一首」先问 provider；点 upcoming 播放；append-only

    func testCommandNextAsksProviderAndPlayNowUpcomingAppends() async {
        let candidates = pbNewCandidates()
        let harness = await HeartbeatPlaybackHarness(signals: pbSignals(),
                                                     searchDefault: candidates)
        await harness.start()
        let started = await harness.tapRow([pbSeed, pbListA], index: 0, loadedCount: 1)
        XCTAssertTrue(started)
        let ready = await harness.waitForUpcoming(1)
        XCTAssertTrue(ready)

        let pressed = await harness.pressNext(loadedCount: 2, duration: candidates[0].duration)
        XCTAssertTrue(pressed, "心动模式下 .command(.next) 经 provider 消费推荐")
        let currentAfterNext = await harness.currentItem()
        XCTAssertEqual(currentAfterNext?.id, candidates[0].id)
        let queueAfterNext = await harness.queueIDs()
        XCTAssertEqual(queueAfterNext, [pbSeed.id, pbListA.id, candidates[0].id],
                       "用户下一首也走 heartbeatAdvance 追加（未播尾巴 listA 保留、跳过播放）")
        let stateAfterNext = await harness.playback.snapshot()
        XCTAssertEqual(stateAfterNext.startIntent, .heartbeat)
        XCTAssertEqual(stateAfterNext.index, 2)
        let pickAfterNext = await harness.engine.currentPick
        XCTAssertEqual(pickAfterNext?.track.id, candidates[0].id)

        // 队列弹层「即将播放」点播：从 upcoming 取出 → currentPick → heartbeatAdvance。
        let refilled = await harness.waitForUpcoming(1)
        XCTAssertTrue(refilled)
        let upcoming = await harness.engine.upcoming
        let target = upcoming[0]
        await harness.engine.playNowUpcoming(target.track.id)
        let played = await harness.readyLoaded(count: 3, duration: target.track.duration)
        XCTAssertTrue(played)
        let currentAfterPlayNow = await harness.currentItem()
        XCTAssertEqual(currentAfterPlayNow?.id, target.track.id)
        let queueAfterPlayNow = await harness.queueIDs()
        XCTAssertEqual(queueAfterPlayNow, [pbSeed.id, pbListA.id, candidates[0].id, target.track.id],
                       "点播只追加到队尾")
        XCTAssertEqual(Array(queueAfterPlayNow.prefix(3)), queueAfterNext, "旧前缀不变")
        let stateAfterPlayNow = await harness.playback.snapshot()
        XCTAssertEqual(stateAfterPlayNow.startIntent, .heartbeat)
        let pickAfterPlayNow = await harness.engine.currentPick
        XCTAssertEqual(pickAfterPlayNow?.track.id, target.track.id)
        let remaining = await harness.engine.upcoming
        XCTAssertFalse(remaining.contains { $0.track.id == target.track.id })
        await harness.engine.stop()
    }

    // MARK: S2-7/T11：手动点歌 adoptSeed；未播尾巴跳过；下一首仍为推荐

    func testManualTapAdoptsSeedAndSkipsListTail() async {
        let candidates = pbNewCandidates()
        let harness = await HeartbeatPlaybackHarness(signals: pbSignals(),
                                                     searchDefault: candidates)
        await harness.start()
        let started = await harness.tapRow([pbSeed, pbListA, pbListB], index: 0, loadedCount: 1)
        XCTAssertTrue(started)
        let ready = await harness.waitForUpcoming(1)
        XCTAssertTrue(ready)

        // 点行 = 整列队列，当前项=所点行（listB）；旧队列保留。
        let tapped = await harness.tapRow([pbSeed, pbListA, pbListB], index: 2, loadedCount: 2)
        XCTAssertTrue(tapped)
        let queueAfterTap = await harness.queueIDs()
        XCTAssertEqual(queueAfterTap, [pbSeed.id, pbListA.id, pbListB.id], "点行=整列队列")
        let adopted = await harness.waitUntil { await harness.engine.seed?.id == pbListB.id }
        XCTAssertTrue(adopted, "手动点歌 adoptSeed：seed=该曲")
        let snapshotAfterTap = await harness.engine.snapshot()
        XCTAssertNil(snapshotAfterTap.currentPick, "手点曲不造假理由")
        let loadedAfterTap = await harness.audio.loadedURLs.count
        XCTAssertEqual(loadedAfterTap, 2, "只播种子 + 所点行（未播尾巴 listA 跳过）")

        // 下一首：仍是推荐（清 upcoming、重规划；排除队列/已播），只追加到队尾。
        let refilled = await harness.waitForUpcoming(1)
        XCTAssertTrue(refilled)
        let upcoming = await harness.engine.upcoming
        XCTAssertFalse(upcoming.contains { $0.track.id == pbListA.id || $0.track.id == pbListB.id },
                       "推荐排除队列（含未播尾巴）")
        let pressed = await harness.pressNext(loadedCount: 3, duration: candidates[0].duration)
        XCTAssertTrue(pressed)
        let currentAfterNext = await harness.currentItem()
        XCTAssertNotNil(currentAfterNext)
        let recID = currentAfterNext!.id
        XCTAssertFalse([pbSeed.id, pbListA.id, pbListB.id].contains(recID), "下一首仍是推荐而非列表尾巴")
        let queueAfterNext = await harness.queueIDs()
        XCTAssertEqual(Array(queueAfterNext.prefix(3)), [pbSeed.id, pbListA.id, pbListB.id],
                       "旧前缀不变（只追加）")
        XCTAssertEqual(queueAfterNext.count, 4)
        XCTAssertEqual(queueAfterNext.last, recID)
        let stateAfterNext = await harness.playback.snapshot()
        XCTAssertEqual(stateAfterNext.startIntent, .heartbeat)
        let pickAfterNext = await harness.engine.currentPick
        XCTAssertEqual(pickAfterNext?.track.id, recID)
        let seedAfterNext = await harness.engine.seed
        XCTAssertEqual(seedAfterNext?.id, pbListB.id, "推荐消费不改 seed")
        await harness.engine.stop()
    }

    // MARK: S2-7：退出/重进心动

    func testLeaveHeartbeatKeepsQueueAndReenterSeedsCurrent() async {
        let candidates = pbNewCandidates()
        let harness = await HeartbeatPlaybackHarness(signals: pbSignals(),
                                                     searchDefault: candidates)
        await harness.start()
        let started = await harness.tapRow([pbSeed, pbListA], index: 0, loadedCount: 1)
        XCTAssertTrue(started)
        let ready = await harness.waitForUpcoming(1)
        XCTAssertTrue(ready)

        await harness.playback.send(.command(.setMode(.repeatAll)))
        let left = await harness.waitUntil { await harness.engine.snapshot().isActive == false }
        XCTAssertTrue(left, "切回列表循环 → 退出心动（deactivate）")
        let afterLeave = await harness.engine.snapshot()
        XCTAssertTrue(afterLeave.upcoming.isEmpty)
        XCTAssertNil(afterLeave.currentPick)
        XCTAssertNil(afterLeave.notice)
        let queueAfterLeave = await harness.queueIDs()
        XCTAssertEqual(queueAfterLeave, [pbSeed.id, pbListA.id], "退出保留队列、不结束当前曲")
        let currentAfterLeave = await harness.currentItem()
        XCTAssertEqual(currentAfterLeave?.id, pbSeed.id)
        let seedAfterLeave = await harness.engine.seed
        XCTAssertNil(seedAfterLeave)

        await harness.playback.send(.command(.setMode(.heartbeat)))
        let reentered = await harness.waitUntil { await harness.engine.snapshot().isActive }
        XCTAssertTrue(reentered, "重新进入心动 → activate")
        let seedAfterReenter = await harness.engine.seed
        XCTAssertEqual(seedAfterReenter?.id, pbSeed.id, "重进 seed=当前曲")
        let refilled = await harness.waitForUpcoming(1)
        XCTAssertTrue(refilled)
        let pressed = await harness.pressNext(loadedCount: 2, duration: candidates[0].duration)
        XCTAssertTrue(pressed)
        let currentAfterNext = await harness.currentItem()
        XCTAssertEqual(currentAfterNext?.id, candidates[0].id, "重进后下一首仍是推荐（不是 listA）")
        let queueAfterNext = await harness.queueIDs()
        XCTAssertEqual(queueAfterNext, [pbSeed.id, pbListA.id, candidates[0].id], "重进只追加")
        let stateAfterNext = await harness.playback.snapshot()
        XCTAssertEqual(stateAfterNext.startIntent, .heartbeat)
        await harness.engine.stop()
    }

    // MARK: 重启恢复：初始 snapshot 为心动模式 → start 自动激活并衔接

    func testRestoreInHeartbeatActivatesAndNextConsumesPick() async {
        let hot1 = HeartbeatFixtures.track("pbHot1", title: "热一", artist: "热歌手甲")
        let hot2 = HeartbeatFixtures.track("pbHot2", title: "热二", artist: "热歌手乙")
        let restored = PlaybackSnapshot(items: [pbSeed, pbListA], origin: .search, index: 0,
                                        position: 30, duration: pbSeed.duration, mode: .heartbeat,
                                        savedAt: HeartbeatFixtures.baseNow,
                                        completedNaturally: false)
        // T85：播放模式只以 SettingsStore.playMode 为真值；重启时设置与快照一致才是心跳模式。
        let harness = await HeartbeatPlaybackHarness(signals: HeartbeatSignals(now: HeartbeatFixtures.baseNow),
                                                     hotChart: [hot1, hot2],
                                                     mode: .heartbeat, snapshot: restored)
        await harness.start()
        let paused = await harness.playback.snapshot()
        XCTAssertEqual(paused.phase, .paused, "恢复为暂停态，不自动播")
        XCTAssertEqual(paused.position, 30, "记忆进度保留")
        let loadedBefore = await harness.audio.loadedURLs
        XCTAssertTrue(loadedBefore.isEmpty, "重开不自动取流")
        await harness.playback.send(.command(.play))
        let loaded = await harness.readyLoaded(count: 1, duration: pbSeed.duration)
        XCTAssertTrue(loaded, "点播放后恢复快照起播（position=30 续播）")
        let restoredPositions = await harness.audio.loadedPositions
        XCTAssertEqual(restoredPositions, [30], "续播位置来自快照")

        let active = await harness.waitUntil { await harness.engine.snapshot().isActive }
        XCTAssertTrue(active, "恢复态 mode==heartbeat → engine.start 自动 activate")
        let seed = await harness.engine.seed
        XCTAssertEqual(seed?.id, pbSeed.id, "重启后 seed=当前曲")
        let ready = await harness.waitForUpcoming(1)
        XCTAssertTrue(ready)
        let modeOnCount = harness.diagnostics.messages.filter { $0 == "heartbeat.mode:on" }.count
        XCTAssertEqual(modeOnCount, 1, "start 幂等只激活一次")

        let pressed = await harness.pressNext(loadedCount: 2, duration: hot1.duration)
        XCTAssertTrue(pressed)
        let current = await harness.currentItem()
        XCTAssertEqual(current?.id, hot1.id, "恢复后下一首仍是推荐")
        let queue = await harness.queueIDs()
        XCTAssertEqual(queue, [pbSeed.id, pbListA.id, hot1.id], "恢复后只追加")
        let state = await harness.playback.snapshot()
        XCTAssertEqual(state.startIntent, .heartbeat)
        await harness.engine.stop()
    }

    // MARK: T11 回退：列表下一项 / 末尾停（不回绕）/ 单曲重播；不静默停

    func testFallbackListOrderWhenPlanFails() async {
        let harness = await HeartbeatPlaybackHarness(signals: HeartbeatSignals(now: HeartbeatFixtures.baseNow),
                                                     hotFailure: .offline)
        await harness.start()
        let started = await harness.tapRow([pbSeed, pbListA], index: 0, loadedCount: 1)
        XCTAssertTrue(started)
        let initialIdle = await harness.waitUntil { await self_isPlanningIdle(harness) }
        XCTAssertTrue(initialIdle, "首次规划（冷启动离线，空）有界结束")

        let pressed = await harness.pressNext(loadedCount: 2, duration: pbListA.duration)
        XCTAssertTrue(pressed, "规划失败 → 回退列表下一项（不静默停）")
        let current = await harness.currentItem()
        XCTAssertEqual(current?.id, pbListA.id, "列表有下一项 → index+1（listA）")
        let queue = await harness.queueIDs()
        XCTAssertEqual(queue, [pbSeed.id, pbListA.id], "回退不追加（非 heartbeatAdvance）")
        let state = await harness.playback.snapshot()
        XCTAssertEqual(state.startIntent, .userTap, "回退走原列表推进（不是推荐）")
        let snapshot = await harness.engine.snapshot()
        XCTAssertEqual(snapshot.notice, HeartbeatCopy.fallbackListOrder)
        XCTAssertNil(snapshot.currentPick, "回退列表项不造假理由")
        let seed = await harness.engine.seed
        XCTAssertEqual(seed?.id, pbSeed.id, "回退不 adoptSeed")
        let idle = await harness.waitUntil { await self_isPlanningIdle(harness) }
        XCTAssertTrue(idle, "失败后规划有界结束（不无限转圈）")
        let finalSnapshot = await harness.engine.snapshot()
        XCTAssertEqual(finalSnapshot.notice, HeartbeatCopy.fallbackListOrder, "回退提示保留（不静默）")
        XCTAssertTrue(harness.diagnostics.contains("heartbeat.fallback:list"))
        await harness.engine.stop()
    }

    func testFallbackAtEndPausesWithNoticeNoWrap() async {
        let harness = await HeartbeatPlaybackHarness(signals: HeartbeatSignals(now: HeartbeatFixtures.baseNow),
                                                     hotFailure: .offline)
        await harness.start()
        let started = await harness.tapRow([pbSeed, pbListA], index: 1, loadedCount: 1)
        XCTAssertTrue(started)
        let playing = await harness.waitUntil {
            let state = await harness.playback.snapshot()
            return state.currentItem?.id == pbListA.id && state.phase == .playing
        }
        XCTAssertTrue(playing)
        _ = await harness.waitUntil { await self_isPlanningIdle(harness) }

        let pressed = await harness.pressNext(loadedCount: nil, duration: pbListA.duration)
        XCTAssertTrue(pressed)
        let state = await harness.playback.snapshot()
        XCTAssertEqual(state.index, 1, "到末尾不回绕：index 仍在末尾（不回第 1 首）")
        XCTAssertEqual(state.phase, .paused, "末尾停住（paused）")
        XCTAssertEqual(state.currentItem?.id, pbListA.id, "仍停在最后一首，不回 pbSeed")
        let loaded = await harness.audio.loadedURLs.count
        XCTAssertEqual(loaded, 1, "不加载第 1 首（不 wrap）")
        let snapshot = await harness.engine.snapshot()
        XCTAssertEqual(snapshot.notice, HeartbeatCopy.fallbackAtEnd, "末尾停住必有提示")
        XCTAssertNil(snapshot.currentPick)
        let queue = await harness.queueIDs()
        XCTAssertEqual(queue, [pbSeed.id, pbListA.id])
        XCTAssertTrue(harness.diagnostics.contains("heartbeat.fallback:end"))
        let idle = await harness.waitUntil { await self_isPlanningIdle(harness) }
        XCTAssertTrue(idle, "末尾 paused 后重规划有界结束（不无限转圈）")
        let finalSnapshot = await harness.engine.snapshot()
        XCTAssertEqual(finalSnapshot.notice, HeartbeatCopy.fallbackAtEnd, "提示保留")
        await harness.engine.stop()
    }

    func testFallbackSingleTrackReplaysCurrent() async {
        let harness = await HeartbeatPlaybackHarness(signals: HeartbeatSignals(now: HeartbeatFixtures.baseNow),
                                                     hotFailure: .offline)
        await harness.start()
        let started = await harness.tapRow([pbSeed], index: 0, loadedCount: 1)
        XCTAssertTrue(started)
        _ = await harness.waitUntil { await self_isPlanningIdle(harness) }

        let pressed = await harness.pressNext(loadedCount: 2, duration: pbSeed.duration)
        XCTAssertTrue(pressed, "单曲队列 → 重播当前（经 heartbeatAdvance(current)）")
        let state = await harness.playback.snapshot()
        XCTAssertEqual(state.currentItem?.id, pbSeed.id)
        XCTAssertEqual(state.index, 0)
        XCTAssertEqual(state.startIntent, .heartbeat, "重播当前走 heartbeatAdvance")
        let queue = await harness.queueIDs()
        XCTAssertEqual(queue, [pbSeed.id], "单曲重播不重复追加")
        let snapshot = await harness.engine.snapshot()
        XCTAssertEqual(snapshot.notice, HeartbeatCopy.fallbackReplayCurrent)
        XCTAssertNil(snapshot.currentPick)
        XCTAssertTrue(harness.diagnostics.contains("heartbeat.fallback:replay"))
        let idle = await harness.waitUntil { await self_isPlanningIdle(harness) }
        XCTAssertTrue(idle)
        let finalSnapshot = await harness.engine.snapshot()
        XCTAssertEqual(finalSnapshot.notice, HeartbeatCopy.fallbackReplayCurrent)
        await harness.engine.stop()
    }
}

// MARK: - 测试内小工具（避免在闭包内直接写 await 比较）

private func self_isPlanningIdle(_ harness: HeartbeatPlaybackHarness) async -> Bool {
    let snapshot = await harness.engine.snapshot()
    return !snapshot.isPlanning
}
