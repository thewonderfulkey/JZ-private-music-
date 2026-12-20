import XCTest
@testable import JZCore

final class SplashTimelineTests: XCTestCase {
    func testThreeBeatTotalIsAboutOneAndHalfSeconds() {
        XCTAssertEqual(SplashTimeline.total, 1.50, accuracy: 1e-12)
        XCTAssertEqual(SplashTimeline.exit.end, 1.50, accuracy: 1e-12)
        XCTAssertEqual(SplashTimeline.startDelay, 0.08, accuracy: 1e-12)
        XCTAssertEqual(SplashTimeline.revealStart, SplashTimeline.exit.start)
        XCTAssertEqual(SplashTimeline.revealDuration, SplashTimeline.exit.duration)
    }

    func testReduceMotionTotalIs065() {
        XCTAssertEqual(SplashTimeline.reduceMotionHold, 0.35)
        XCTAssertEqual(SplashTimeline.reduceMotionFade, 0.30)
        XCTAssertEqual(SplashTimeline.reduceMotionTotal, 0.65, accuracy: 1e-12)
        XCTAssertTrue(SplashTimeline.isFinished(at: 0.65, reduceMotion: true))
        XCTAssertFalse(SplashTimeline.isFinished(at: 0.64, reduceMotion: true))
    }

    func testFirstFrameIsBlankPaperBeforeFirstStroke() {
        let first = SplashTimeline.snapshot(at: 0)
        XCTAssertEqual(first.band, 0, accuracy: 1e-12, "第一拍必须从空白纸起笔")
        XCTAssertEqual(first.entrance, 0, accuracy: 1e-12)
        XCTAssertEqual(first.cupLeft, 0, accuracy: 1e-12)
        XCTAssertEqual(first.cupRight, 0, accuracy: 1e-12)
        XCTAssertEqual(first.wave1, 0, accuracy: 1e-12)
        XCTAssertEqual(first.wave2, 0, accuracy: 1e-12)
    }

    func testThreeBeatsProgressInOrder() {
        let bandDone = SplashTimeline.snapshot(at: 0.60)
        XCTAssertGreaterThan(bandDone.band, 0.9, "0.55s 内头梁应落笔完成")
        let cups = SplashTimeline.snapshot(at: 1.10)
        XCTAssertGreaterThan(cups.cupLeft, 0.9, "左耳罩应戴上")
        XCTAssertGreaterThan(cups.cupRight, 0.9, "右耳罩应戴上")
        let sound = SplashTimeline.snapshot(at: 0.95)
        XCTAssertGreaterThan(sound.wave1, 0.0, "出声拍应有第一道声波")
        XCTAssertGreaterThan(sound.wave2, 0.0, "出声拍应有第二道声波（错开）")
        let exit = SplashTimeline.snapshot(at: 1.50)
        XCTAssertEqual(exit.exit, 1.0, accuracy: 1e-12, "1.50s 应完成退场")
        XCTAssertEqual(exit.markOpacity, 0.0, accuracy: 1e-9, "退场后图标应淡出")
    }

    func testReduceMotionSnapshotIsStaticCompleteMark() {
        let still = SplashTimeline.snapshot(at: 0, reduceMotion: true)
        XCTAssertEqual(still.band, 1)
        XCTAssertEqual(still.entrance, 1)
        XCTAssertEqual(still.cupLeft, 1)
        XCTAssertEqual(still.cupRight, 1)
        XCTAssertEqual(still.wave1, 0)
        XCTAssertEqual(still.wave2, 0)
        XCTAssertEqual(still.markOpacity, 1)
        // 0.35s 后开始淡出；0.65s 完全淡出。
        XCTAssertEqual(SplashTimeline.markOpacity(at: 0.35, reduceMotion: true), 1, accuracy: 1e-12)
        XCTAssertEqual(SplashTimeline.markOpacity(at: 0.65, reduceMotion: true), 0, accuracy: 1e-12)
    }

    func testRevealProgressMatchesExitBeat() {
        XCTAssertEqual(SplashTimeline.revealProgress(at: 0), 0, accuracy: 1e-12)
        XCTAssertEqual(SplashTimeline.revealProgress(at: 1.16), 0, accuracy: 1e-12)
        XCTAssertEqual(SplashTimeline.revealProgress(at: 1.50), 1, accuracy: 1e-12)
    }

    func testWaveCurvesStartInvisibleAndFadeOut() {
        XCTAssertEqual(SplashTimeline.waveOpacity(progress: 0), 0, accuracy: 1e-12)
        XCTAssertEqual(SplashTimeline.waveScale(progress: 0), 0.86, accuracy: 1e-12)
        XCTAssertLessThan(SplashTimeline.waveOpacity(progress: 1), 1e-9)
        XCTAssertGreaterThan(SplashTimeline.waveOpacity(progress: 0.2), 0)
    }
}
