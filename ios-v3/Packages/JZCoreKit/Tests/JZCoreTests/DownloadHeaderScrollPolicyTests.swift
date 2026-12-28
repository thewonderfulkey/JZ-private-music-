import XCTest
@testable import JZCore

final class DownloadHeaderScrollPolicyTests: XCTestCase {
    func testProgressFollowsOffsetContinuouslyAndClamps() {
        XCTAssertEqual(DownloadHeaderScrollPolicy.progress(offset: -40), 0)
        XCTAssertEqual(DownloadHeaderScrollPolicy.progress(offset: 0), 0)
        XCTAssertEqual(DownloadHeaderScrollPolicy.progress(offset: 60), 0.5, accuracy: 0.0001)
        XCTAssertEqual(DownloadHeaderScrollPolicy.progress(offset: 120), 1)
        XCTAssertEqual(DownloadHeaderScrollPolicy.progress(offset: 500), 1)
        XCTAssertEqual(DownloadHeaderScrollPolicy.progress(offset: .nan), 0)

        // 每一小步滚动都带来连续的小进度增量（不是阈值跳变）。
        var last = 0.0
        let step = 4.0
        for offset in stride(from: 0.0, through: 140.0, by: step) {
            let current = DownloadHeaderScrollPolicy.progress(offset: offset)
            XCTAssertGreaterThanOrEqual(current, last)
            XCTAssertLessThanOrEqual(current - last, step / DownloadHeaderScrollPolicy.collapseDistance + 0.0001)
            last = current
        }
        XCTAssertEqual(last, 1, accuracy: 0.0001)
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
