import XCTest
@testable import JZCore

/// U53：定位当前播放的唯一解析引擎（旧版 `SongLocator.locateCore` / `LocateGlide.plan` 同口径）。
final class ListLocateTests: XCTestCase {
    private func track(_ title: String,
                       artist: String = "周杰伦",
                       platform: String = "qq",
                       raw: String? = nil,
                       duration: TimeInterval = 240) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: platform, raw: raw ?? title),
                       title: title, artists: [artist], album: "叶惠美",
                       duration: duration, coverURL: nil, platform: .qq)
    }

    func testEmptyListAndNoCurrentUseCopy() {
        let current = track("晴天")
        XCTAssertEqual(ListLocate.resolve(all: [], visible: [], current: current),
                       .message(DiscoverCopy.listEmpty))
        XCTAssertEqual(ListLocate.resolve(all: [track("晴天")], visible: [], current: nil),
                       .message(DiscoverCopy.noNowPlaying))
    }

    func testNotInVisibleListReportsLocatedElsewhere() {
        let current = track("晴天")
        let other = track("稻香")
        let result = ListLocate.resolve(all: [other], visible: [other], current: current)
        XCTAssertEqual(result, .message(DiscoverCopy.locatedElsewhere("晴天")))
    }

    func testExactIDReturnsScroll() {
        let current = track("晴天")
        let other = track("稻香")
        XCTAssertEqual(ListLocate.resolve(all: [other, current], visible: [other, current], current: current),
                       .scroll(current.id))
    }

    func testSameRecordingOnAnotherPlatformStillLocates() {
        let current = track("晴天", platform: "qq", raw: "qq-1")
        let localCopy = track("晴天", platform: "local", raw: "local-1")
        XCTAssertEqual(ListLocate.resolve(all: [localCopy], visible: [localCopy], current: current),
                       .scroll(localCopy.id))
    }

    func testGlidePlanJumpsSevenRowsBeforeTarget() {
        let zero = ListLocate.glidePlan(target: 0, count: 10)
        XCTAssertNil(zero.jump)
        XCTAssertFalse(zero.animated)

        let middle = ListLocate.glidePlan(target: 20, count: 30)
        XCTAssertEqual(middle.jump, 13)
        XCTAssertTrue(middle.animated)

        let near = ListLocate.glidePlan(target: 2, count: 10)
        XCTAssertEqual(near.jump, 0)
        XCTAssertTrue(near.animated)

        let empty = ListLocate.glidePlan(target: 3, count: 0)
        XCTAssertNil(empty.jump)
        XCTAssertFalse(empty.animated)
    }
}
