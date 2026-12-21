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
}
