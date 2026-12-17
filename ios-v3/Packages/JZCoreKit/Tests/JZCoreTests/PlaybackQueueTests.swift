import XCTest
@testable import JZCore

final class PlaybackQueueTests: XCTestCase {
    private func track(_ raw: String, duration: TimeInterval = 200) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: "qq", raw: raw), title: "歌\(raw)",
                       artists: ["歌手"], album: "专辑", duration: duration,
                       coverURL: nil, platform: .qq)
    }

    func testMakeUsesWholeVisibleColumnAsQueue() {
        let visible = (0..<5).map { track("\($0)") }
        let queue = QueueFactory.make(visible: visible, tapped: visible[2].id, origin: .search)
        XCTAssertEqual(queue?.items.count, 5)
        XCTAssertEqual(queue?.origin, .search)
        XCTAssertEqual(queue?.index(of: visible[2].id), 2)
    }

    func testMakeReturnsNilWhenTappedTrackIsNotInVisibleColumn() {
        let visible = (0..<3).map { track("\($0)") }
        let outsider = track("999")
        // 关键：点中的歌不在这一列 → nil，绝不退回"只播这一首"（FR-PLAY-003）
        XCTAssertNil(QueueFactory.make(visible: visible, tapped: outsider.id, origin: .search))
    }

    func testMakeReturnsNilForEmptyColumn() {
        XCTAssertNil(QueueFactory.make(visible: [], tapped: track("0").id, origin: .search))
        XCTAssertNil(QueueFactory.all([], origin: .search))
    }

    func testAllKeepsOrderAndOrigin() {
        let visible = (0..<4).map { track("\($0)") }
        let queue = QueueFactory.all(visible, origin: .chart)
        XCTAssertEqual(queue?.trackIDs, visible.map(\.id))
        XCTAssertEqual(queue?.origin, .chart)
    }

    func testShuffledLosesNoTrackAndIsDeterministicForSameSeed() {
        let visible = (0..<20).map { track("\($0)") }
        let first = QueueFactory.shuffled(visible, origin: .playlist, seed: 42)
        let second = QueueFactory.shuffled(visible, origin: .playlist, seed: 42)
        XCTAssertEqual(first?.items, second?.items)
        XCTAssertEqual(Set(first?.trackIDs ?? []).count, visible.count)
        XCTAssertEqual(first?.items.count, visible.count)
    }

    func testShuffledDiffersAcrossSeeds() {
        let visible = (0..<20).map { track("\($0)") }
        let a = QueueFactory.shuffled(visible, origin: .playlist, seed: 1)
        let b = QueueFactory.shuffled(visible, origin: .playlist, seed: 2)
        XCTAssertNotEqual(a?.trackIDs, b?.trackIDs)
    }

    func testAppendedSkipsDuplicates() {
        let base = QueueFactory.all((0..<3).map { track("\($0)") }, origin: .recognize)!
        let extra = [track("1"), track("7"), track("8")]
        let merged = QueueFactory.appended(base, with: extra)
        XCTAssertEqual(merged.items.count, 5)
        XCTAssertEqual(merged.origin, .recognize)
        XCTAssertEqual(merged.trackIDs.map(\.raw), ["0", "1", "2", "7", "8"])
    }

    func testModeCycleFollowsFixedOrder() {
        XCTAssertEqual(PlaybackMode.repeatOne.cycled, .repeatAll)
        XCTAssertEqual(PlaybackMode.repeatAll.cycled, .shuffle)
        XCTAssertEqual(PlaybackMode.shuffle.cycled, .heartbeat)
        XCTAssertEqual(PlaybackMode.heartbeat.cycled, .repeatOne)
        XCTAssertEqual(PlaybackMode.allCases.map(\.rawValue),
                       ["repeatOne", "repeatAll", "shuffle", "heartbeat"])
    }

    /// T8：心动图标用 `sparkles`，不与收藏心形混淆（只改 `PlaybackMode.symbolName` 一处）。
    func testHeartbeatModeUsesSparklesSymbol() {
        XCTAssertEqual(PlaybackMode.heartbeat.symbolName, "sparkles")
        XCTAssertEqual(PlaybackMode.repeatOne.symbolName, "repeat.1")
        XCTAssertEqual(PlaybackMode.repeatAll.symbolName, "repeat")
        XCTAssertEqual(PlaybackMode.shuffle.symbolName, "shuffle")
    }
}
