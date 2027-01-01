import XCTest
import Foundation
import JZCore
@testable import JZDomain

/// T5 顺带修：随机连点排除当前曲（旧版 2.4.101 口径）。
/// 整列仍完整进队；只有洗牌后当前曲恰在第 0 位时改从首个不同曲起播。
private actor PIShufflePlayback: PlaybackControlling {
    private var state: PlaybackState = .idle()
    private var events: [PlaybackEvent] = []

    func setCurrent(_ track: DisplayedTrack?) {
        var next = PlaybackState.idle()
        if let track, let queue = QueueFactory.all([track], origin: .playlist) {
            next.queue = queue
            next.index = 0
            next.phase = .playing
        }
        state = next
    }

    func snapshot() async -> PlaybackState { state }

    func send(_ event: PlaybackEvent) async {
        events.append(event)
        if case .startQueue(let queue, let index, _) = event {
            state.queue = queue
            state.index = index
            state.phase = .playing
        }
    }

    func updates() async -> AsyncStream<PlaybackState> {
        AsyncStream { continuation in continuation.yield(self.state) }
    }

    func lastStart() -> (queue: PlayQueue, index: Int)? {
        for event in events.reversed() {
            if case .startQueue(let queue, let index, _) = event {
                return (queue, index)
            }
        }
        return nil
    }

    func recordedEvents() -> [PlaybackEvent] { events }
}

/// T32：记录 QueueStarter 发出的原始事件，用于断言「同曲只发 adoptQueue」/「失败回退 startQueue」。
private actor PIAdoptPlayback: PlaybackControlling {
    private let state: PlaybackState
    private(set) var events: [PlaybackEvent] = []

    init(state: PlaybackState) { self.state = state }

    func snapshot() async -> PlaybackState { state }

    func send(_ event: PlaybackEvent) async { events.append(event) }

    func updates() async -> AsyncStream<PlaybackState> { AsyncStream { _ in } }
}

/// T117：状态随事件变化（adoptQueue 保持暂停、startQueue 进 resolving、.command(.play) 回 playing），
/// 用于验证显式「播放」动作真的把同曲暂停的当前曲恢复播放。
private actor PIEnsurePlayback: PlaybackControlling {
    private var state: PlaybackState
    private(set) var events: [PlaybackEvent] = []

    init(state: PlaybackState) { self.state = state }

    func snapshot() async -> PlaybackState { state }

    func send(_ event: PlaybackEvent) async {
        events.append(event)
        switch event {
        case .adoptQueue(let queue, let index):
            state.queue = queue
            state.index = index
        case .startQueue(let queue, let index, _):
            state.queue = queue
            state.index = index
            state.phase = .resolving
        case .command(.play):
            if state.phase == .paused { state.phase = .playing }
        default:
            break
        }
    }

    func updates() async -> AsyncStream<PlaybackState> { AsyncStream { _ in } }
}

final class QueueStarterShuffleTests: XCTestCase {
    private func tracks(_ count: Int) -> [DisplayedTrack] {
        (0..<count).map { index in
            DisplayedTrack(id: TrackID(platform: "qq", raw: "\(index)"), title: "歌\(index)",
                           artists: ["歌手"], album: "专辑", duration: 200,
                           coverURL: nil, platform: .qq)
        }
    }

    /// 对每个 seed，把“当前曲”设成该 seed 洗牌后的第 0 首；shuffleAll 必须改从首个不同曲起播。
    func testShuffleAllNeverStartsWithCurrentTrack() async {
        let visible = tracks(6)
        let engine = PIShufflePlayback()
        let starter = QueueStarter(engine: engine)

        for seedValue in UInt64(1)...UInt64(8) {
            let shuffled = try! XCTUnwrap(QueueFactory.shuffled(visible, origin: .myPlaylists,
                                                                seed: seedValue))
            let wouldBeFirst = shuffled.items[0]
            await engine.setCurrent(wouldBeFirst)
            await starter.shuffleAll(visible, origin: .myPlaylists)

            let started = await engine.lastStart()
            guard let started else { return XCTFail("seed \(seedValue) 没有 startQueue") }
            XCTAssertEqual(started.queue.origin, .myPlaylists)
            XCTAssertEqual(started.queue.count, visible.count, "整列进队，一首不丢")
            XCTAssertEqual(Set(started.queue.trackIDs), Set(visible.map(\.id)))
            XCTAssertNotEqual(started.queue.items[started.index].id, wouldBeFirst.id,
                              "seed \(seedValue)：随机不应以当前曲开局")
            let expectedIndex = started.queue.items.firstIndex { $0.id != wouldBeFirst.id }
            XCTAssertEqual(started.index, expectedIndex ?? 0)
        }
    }

    func testShuffleAllKeepsFirstWhenNotCurrent() async {
        let visible = tracks(5)
        let engine = PIShufflePlayback()
        let starter = QueueStarter(engine: engine)
        let shuffled = try! XCTUnwrap(QueueFactory.shuffled(visible, origin: .myPlaylists, seed: 1))
        let first = shuffled.items[0]
        let other = try! XCTUnwrap(visible.first { $0.id != first.id })
        await engine.setCurrent(other)
        await starter.shuffleAll(visible, origin: .myPlaylists)

        let started = await engine.lastStart()
        XCTAssertEqual(started?.index, 0, "第 0 位本来就不是当前曲 → 不改起播位")
        XCTAssertNotEqual(started?.queue.items.first?.id, other.id)
    }

    func testShuffleAllWhenCurrentNotInVisibleStartsAtZero() async {
        let visible = tracks(4)
        let outside = DisplayedTrack(id: TrackID(platform: "qq", raw: "outside"), title: "别处",
                                     artists: ["歌手"], album: "专辑", duration: 200,
                                     coverURL: nil, platform: .qq)
        let engine = PIShufflePlayback()
        await engine.setCurrent(outside)
        let starter = QueueStarter(engine: engine)
        await starter.shuffleAll(visible, origin: .myPlaylists)

        let started = await engine.lastStart()
        XCTAssertEqual(started?.index, 0)
        XCTAssertEqual(started?.queue.count, visible.count)
    }

    func testShuffleAllSingleTrackStillStartsAtZero() async {
        let visible = tracks(1)
        let engine = PIShufflePlayback()
        await engine.setCurrent(visible[0])
        let starter = QueueStarter(engine: engine)
        await starter.shuffleAll(visible, origin: .myPlaylists)

        let started = await engine.lastStart()
        XCTAssertEqual(started?.index, 0)
        XCTAssertEqual(started?.queue.items, visible)
    }

    /// T93：列表「随机」是一次性打乱队列，不得发送 setMode(.shuffle) 改写播放模式。
    func testShuffleAllOnlyStartsQueueAndNeverChangesPlayMode() async {
        let visible = tracks(6)
        let engine = PIShufflePlayback()
        let starter = QueueStarter(engine: engine)
        await starter.shuffleAll(visible, origin: .favorites)

        let events = await engine.recordedEvents()
        let changedMode = events.contains { event in
            if case .command(.setMode(_)) = event { return true }
            return false
        }
        XCTAssertFalse(changedMode, "列表随机不得改写播放模式（默认/已选模式保持不变）")
        XCTAssertEqual(events.count, 1, "列表随机只发一条 startQueue（队列本身已打乱）")
        guard let first = events.first,
              case .startQueue(let queue, _, let intent) = first else {
            return XCTFail("第一条事件必须是 startQueue")
        }
        XCTAssertEqual(queue.origin, .favorites)
        XCTAssertEqual(queue.count, visible.count)
        XCTAssertEqual(intent, .userTap)
    }

    // MARK: - T32：再点当前播放歌曲只换队列

    private func resolvedAudio() -> ResolvedAudio {
        ResolvedAudio(url: URL(string: "https://x.example/a.mp3")!, backend: "test",
                      facts: AudioFacts(container: .mp3, totalBytes: 8_000_000,
                                        measuredKbps: 320, measuredDuration: 200,
                                        method: .rangeSniff),
                      identity: .same(.exactTitle), origin: .network)
    }

    private func playbackState(queue: PlayQueue, index: Int, phase: PlaybackPhase,
                               resolved: ResolvedAudio?,
                               lastFailure: AppFailure? = nil) -> PlaybackState {
        var state = PlaybackState.idle()
        state.queue = queue
        state.index = index
        state.phase = phase
        state.resolved = resolved
        state.lastFailure = lastFailure
        state.position = 42
        state.duration = 200
        state.generation = 3
        return state
    }

    func testPlayOnCurrentPlayingSongSendsAdoptQueueOnly() async {
        let visible = tracks(4)
        let currentQueue = QueueFactory.all(visible, origin: .search)!
        let engine = PIAdoptPlayback(state: playbackState(queue: currentQueue, index: 1,
                                                          phase: .playing,
                                                          resolved: resolvedAudio()))
        let starter = QueueStarter(engine: engine)
        let newVisible = [tracks(5)[4], visible[1], visible[2]]
        let expected = QueueFactory.all(newVisible, origin: .playlist)!

        let result = await starter.play(from: newVisible, tapped: visible[1].id,
                                        origin: .playlist)

        XCTAssertTrue(result)
        let events = await engine.events
        XCTAssertEqual(events, [.adoptQueue(expected, index: 1)],
                       "同曲已加载：只发 adoptQueue，不重新 startQueue/resolve")
    }

    func testPlayOnCurrentPausedSongWithResolvedAudioAdoptsQueue() async {
        let visible = tracks(3)
        let currentQueue = QueueFactory.all(visible, origin: .search)!
        let engine = PIAdoptPlayback(state: playbackState(queue: currentQueue, index: 0,
                                                          phase: .paused,
                                                          resolved: resolvedAudio()))
        let starter = QueueStarter(engine: engine)
        let newVisible = [visible[2], visible[0]]
        let expected = QueueFactory.all(newVisible, origin: .favorites)!

        let result = await starter.play(from: newVisible, tapped: visible[0].id,
                                        origin: .favorites)

        XCTAssertTrue(result)
        let events = await engine.events
        XCTAssertEqual(events, [.adoptQueue(expected, index: 1)])
    }

    func testPlayOnCurrentSongStartsQueueWhenFailedOrNotLoaded() async {
        let visible = tracks(3)
        let queue = QueueFactory.all(visible, origin: .search)!
        let cases: [(PlaybackPhase, ResolvedAudio?, AppFailure?)] = [
            (.failed(.noSource), nil, .noSource),
            (.paused, nil, nil),
            (.playing, nil, nil),
            (.playing, resolvedAudio(), .timeout),
            (.resolving, resolvedAudio(), nil),
        ]
        for (phase, resolved, failure) in cases {
            let engine = PIAdoptPlayback(state: playbackState(queue: queue, index: 1,
                                                              phase: phase,
                                                              resolved: resolved,
                                                              lastFailure: failure))
            let starter = QueueStarter(engine: engine)
            let result = await starter.play(from: visible, tapped: visible[1].id,
                                            origin: .search)
            XCTAssertTrue(result)
            let events = await engine.events
            XCTAssertEqual(events, [.startQueue(queue, index: 1, intent: .userTap)],
                           "phase=\(phase) 不可复用当前曲，必须正常重新取流")
        }
    }

    // MARK: - T117：显式「播放」动作（识曲结果卡 / 灵动岛结果）必须真的播起来

    func testPlayAndStartResumesPausedCurrentSongWithoutRefetching() async {
        let visible = tracks(3)
        let currentQueue = QueueFactory.all(visible, origin: .search)!
        let engine = PIEnsurePlayback(state: playbackState(queue: currentQueue, index: 0,
                                                           phase: .paused,
                                                           resolved: resolvedAudio()))
        let starter = QueueStarter(engine: engine)
        let newVisible = [visible[2], visible[0]]
        let expected = QueueFactory.all(newVisible, origin: .recognize)!

        let result = await starter.playAndStart(from: newVisible, tapped: visible[0].id,
                                                origin: .recognize)

        XCTAssertTrue(result)
        let events = await engine.events
        XCTAssertEqual(events, [.adoptQueue(expected, index: 1), .command(.play)],
                       "同曲暂停：换队列 + 恢复播放，不重新取流（T32 列表点行仍只 adoptQueue）")
        let phase = await engine.snapshot().phase
        XCTAssertEqual(phase, .playing)
    }

    func testPlayAndStartOnPlayingCurrentSongDoesNotSendPlay() async {
        let visible = tracks(3)
        let currentQueue = QueueFactory.all(visible, origin: .search)!
        let engine = PIEnsurePlayback(state: playbackState(queue: currentQueue, index: 1,
                                                           phase: .playing,
                                                           resolved: resolvedAudio()))
        let starter = QueueStarter(engine: engine)
        let newVisible = [tracks(5)[4], visible[1], visible[2]]
        let expected = QueueFactory.all(newVisible, origin: .playlist)!

        let result = await starter.playAndStart(from: newVisible, tapped: visible[1].id,
                                                origin: .playlist)

        XCTAssertTrue(result)
        let events = await engine.events
        XCTAssertEqual(events, [.adoptQueue(expected, index: 1)],
                       "正在播放的同曲：只换队列，不再多发播放命令")
        let phase = await engine.snapshot().phase
        XCTAssertEqual(phase, .playing)
    }

    func testPlayAndStartOnAnotherSongStartsQueueWithoutExtraPlay() async {
        let visible = tracks(3)
        let currentQueue = QueueFactory.all(visible, origin: .search)!
        let engine = PIEnsurePlayback(state: playbackState(queue: currentQueue, index: 1,
                                                           phase: .paused,
                                                           resolved: resolvedAudio()))
        let starter = QueueStarter(engine: engine)
        let expected = QueueFactory.all(visible, origin: .recognize)!

        let result = await starter.playAndStart(from: visible, tapped: visible[0].id,
                                                origin: .recognize)

        XCTAssertTrue(result)
        let events = await engine.events
        XCTAssertEqual(events, [.startQueue(expected, index: 0, intent: .userTap)],
                       "换曲：正常 startQueue（解析成功即播放），不再补播放命令")
        let phase = await engine.snapshot().phase
        XCTAssertEqual(phase, .resolving)
    }
}
