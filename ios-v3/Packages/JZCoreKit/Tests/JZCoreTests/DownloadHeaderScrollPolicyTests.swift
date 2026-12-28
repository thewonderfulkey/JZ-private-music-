import XCTest
@testable import JZCore

final class DownloadHeaderScrollPolicyTests: XCTestCase {
    func testProgressFollowsOffsetContinuouslyAndClamps() {
        XCTAssertEqual(DownloadHeaderScrollPolicy.progress(offset: -40), 0)
        XCTAssertEqual(DownloadHeaderScrollPolicy.progress(offset: 0), 0)
        // T52：行程 240pt + ease-out（t = offset/240，进度 = t*(2-t)）。
        // 60pt → t=0.25 → 0.4375；120pt → t=0.5 → 0.75；180pt → t=0.75 → 0.9375。
        XCTAssertEqual(DownloadHeaderScrollPolicy.progress(offset: 60), 0.4375, accuracy: 0.0001)
        XCTAssertEqual(DownloadHeaderScrollPolicy.progress(offset: 120), 0.75, accuracy: 0.0001)
        XCTAssertEqual(DownloadHeaderScrollPolicy.progress(offset: 180), 0.9375, accuracy: 0.0001)
        XCTAssertEqual(DownloadHeaderScrollPolicy.progress(offset: 240), 1)
        XCTAssertEqual(DownloadHeaderScrollPolicy.progress(offset: 500), 1)
        XCTAssertEqual(DownloadHeaderScrollPolicy.progress(offset: .nan), 0)
        XCTAssertEqual(DownloadHeaderScrollPolicy.progress(offset: -.infinity), 0)

        // 每一小步滚动都带来连续的小进度增量（不是阈值跳变）；ease-out 起点斜率 2 ⇒ 单步增量 ≤ 2*step/240。
        var last = 0.0
        let step = 4.0
        for offset in stride(from: 0.0, through: 260.0, by: step) {
            let current = DownloadHeaderScrollPolicy.progress(offset: offset)
            XCTAssertGreaterThanOrEqual(current, last)
            XCTAssertLessThanOrEqual(current - last,
                                     2 * step / DownloadHeaderScrollPolicy.collapseDistance + 0.0001)
            last = current
        }
        XCTAssertEqual(last, 1, accuracy: 0.0001)
    }

    func testCollapseDistanceIsLongerTravelThanT50() {
        // T52：行程 240pt（T50 是 120pt，约 2 倍）——一次普通下滑仍留有余量。
        XCTAssertEqual(DownloadHeaderScrollPolicy.collapseDistance, 240)
        XCTAssertEqual(DownloadHeaderScrollPolicy.progress(offset: DownloadHeaderScrollPolicy.collapseDistance / 2),
                       0.75, accuracy: 0.0001)
    }

    func testEaseOutShapeIsMonotonicAndGentleAtEnd() {
        XCTAssertEqual(DownloadHeaderScrollPolicy.easeOut(0), 0)
        XCTAssertEqual(DownloadHeaderScrollPolicy.easeOut(0.25), 0.4375, accuracy: 0.0001)
        XCTAssertEqual(DownloadHeaderScrollPolicy.easeOut(0.5), 0.75, accuracy: 0.0001)
        XCTAssertEqual(DownloadHeaderScrollPolicy.easeOut(1), 1)
        XCTAssertEqual(DownloadHeaderScrollPolicy.easeOut(-1), 0)
        XCTAssertEqual(DownloadHeaderScrollPolicy.easeOut(2), 1)
        // 单调不减，且末段增量小于首段（收拢柔和）。
        var last = -1.0
        for i in 0...20 {
            let t = 0.05 * Double(i)
            let value = DownloadHeaderScrollPolicy.easeOut(t)
            XCTAssertGreaterThanOrEqual(value, last)
            last = value
        }
        let firstHalf = DownloadHeaderScrollPolicy.easeOut(0.25) - DownloadHeaderScrollPolicy.easeOut(0)
        let lastHalf = DownloadHeaderScrollPolicy.easeOut(1) - DownloadHeaderScrollPolicy.easeOut(0.75)
        XCTAssertGreaterThan(firstHalf, lastHalf)
    }

    func testLerpInterpolatesGeometryAndClamps() {
        XCTAssertEqual(DownloadHeaderScrollPolicy.lerp(80, 28, 0), 80, accuracy: 0.0001)
        XCTAssertEqual(DownloadHeaderScrollPolicy.lerp(80, 28, 0.5), 54, accuracy: 0.0001)
        XCTAssertEqual(DownloadHeaderScrollPolicy.lerp(80, 28, 1), 28, accuracy: 0.0001)
        XCTAssertEqual(DownloadHeaderScrollPolicy.lerp(80, 28, -1), 80, accuracy: 0.0001)
        XCTAssertEqual(DownloadHeaderScrollPolicy.lerp(80, 28, 2), 28, accuracy: 0.0001)
    }

    func testSmoothstepCrossfadeWindow() {
        XCTAssertEqual(DownloadHeaderScrollPolicy.smoothstep(0.2, from: 0.4, to: 0.9), 0)
        XCTAssertEqual(DownloadHeaderScrollPolicy.smoothstep(0.9, from: 0.4, to: 0.9), 1)
        XCTAssertEqual(DownloadHeaderScrollPolicy.smoothstep(0.65, from: 0.4, to: 0.9), 0.5,
                       accuracy: 0.0001)
        var last = -1.0
        for i in 0...20 {
            let value = DownloadHeaderScrollPolicy.smoothstep(0.4 + 0.025 * Double(i),
                                                             from: 0.4, to: 0.9)
            XCTAssertGreaterThanOrEqual(value, last)
            last = value
        }
        XCTAssertEqual(last, 1, accuracy: 0.0001)
        // 退化区间：不崩，按是否越过终点返回 0/1。
        XCTAssertEqual(DownloadHeaderScrollPolicy.smoothstep(0.5, from: 0.5, to: 0.5), 1)
        XCTAssertEqual(DownloadHeaderScrollPolicy.smoothstep(0.4, from: 0.5, to: 0.5), 0)
    }
}
