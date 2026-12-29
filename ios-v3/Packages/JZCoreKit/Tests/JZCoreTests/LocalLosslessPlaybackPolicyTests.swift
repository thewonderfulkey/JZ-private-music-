import XCTest
@testable import JZCore

final class LocalLosslessPlaybackPolicyTests: XCTestCase {
    func testOnlyLocalFlacUsesFrameAccurateBackend() {
        XCTAssertTrue(LocalLosslessPlaybackPolicy.usesFrameAccurateBackend(
            url: URL(fileURLWithPath: "/tmp/a.flac")))
        XCTAssertTrue(LocalLosslessPlaybackPolicy.usesFrameAccurateBackend(
            url: URL(fileURLWithPath: "/tmp/A.FLAC")))
        XCTAssertFalse(LocalLosslessPlaybackPolicy.usesFrameAccurateBackend(
            url: URL(string: "https://x.example/a.flac")!))
        XCTAssertFalse(LocalLosslessPlaybackPolicy.usesFrameAccurateBackend(
            url: URL(fileURLWithPath: "/tmp/a.mp3")))
        XCTAssertFalse(LocalLosslessPlaybackPolicy.usesFrameAccurateBackend(
            url: URL(fileURLWithPath: "/tmp/a.m4a")))
        XCTAssertFalse(LocalLosslessPlaybackPolicy.usesFrameAccurateBackend(
            url: URL(fileURLWithPath: "/tmp/a")))
    }

    func testFrameConversionClampsAndRoundsToNearestSample() {
        XCTAssertEqual(LocalLosslessPlaybackPolicy.frame(
            for: 1.0, sampleRate: 96_000, frameCount: 9_600_000), 96_000)
        XCTAssertEqual(LocalLosslessPlaybackPolicy.frame(
            for: 1.000_005, sampleRate: 96_000, frameCount: 9_600_000), 96_000)
        XCTAssertEqual(LocalLosslessPlaybackPolicy.frame(
            for: 1.000_01, sampleRate: 96_000, frameCount: 9_600_000), 96_001)
        XCTAssertEqual(LocalLosslessPlaybackPolicy.frame(
            for: -3, sampleRate: 96_000, frameCount: 9_600_000), 0)
        XCTAssertEqual(LocalLosslessPlaybackPolicy.frame(
            for: 500, sampleRate: 96_000, frameCount: 9_600_000), 9_600_000)
        XCTAssertEqual(LocalLosslessPlaybackPolicy.frame(
            for: .nan, sampleRate: 96_000, frameCount: 9_600_000), 0)
    }

    func testFrameConversionGuardsInvalidSampleRateOrLength() {
        XCTAssertEqual(LocalLosslessPlaybackPolicy.frame(
            for: 10, sampleRate: 0, frameCount: 1_000), 0)
        XCTAssertEqual(LocalLosslessPlaybackPolicy.frame(
            for: 10, sampleRate: 48_000, frameCount: 0), 0)
    }

    func testSecondsConversion() {
        XCTAssertEqual(LocalLosslessPlaybackPolicy.seconds(
            forFrame: 96_000, sampleRate: 96_000), 1.0, accuracy: 0.000_001)
        XCTAssertEqual(LocalLosslessPlaybackPolicy.seconds(
            forFrame: 4_000, sampleRate: 44_100), 4_000 / 44_100, accuracy: 0.000_001)
        XCTAssertEqual(LocalLosslessPlaybackPolicy.seconds(
            forFrame: -1, sampleRate: 44_100), 0)
        XCTAssertEqual(LocalLosslessPlaybackPolicy.seconds(
            forFrame: 1_000, sampleRate: 0), 0)
    }

    func testPositionIsSegmentStartPlusPlayedFrames() {
        let position = LocalLosslessPlaybackPolicy.position(
            segmentStartFrame: 3_552_000, playedFrames: 96_000,
            frameCount: 23_881_920, sampleRate: 96_000)
        XCTAssertEqual(position, 38.0, accuracy: 0.000_001)
    }

    func testPositionClampsToFileBounds() {
        XCTAssertEqual(LocalLosslessPlaybackPolicy.position(
            segmentStartFrame: 0, playedFrames: -5,
            frameCount: 96_000, sampleRate: 96_000), 0)
        XCTAssertEqual(LocalLosslessPlaybackPolicy.position(
            segmentStartFrame: 96_000, playedFrames: 96_000,
            frameCount: 96_000, sampleRate: 96_000), 1.0, accuracy: 0.000_001)
    }

    func testRemainingFramesClampsToBounds() {
        XCTAssertEqual(LocalLosslessPlaybackPolicy.remainingFrames(
            from: 0, frameCount: 96_000), 96_000)
        XCTAssertEqual(LocalLosslessPlaybackPolicy.remainingFrames(
            from: 36_000, frameCount: 96_000), 60_000)
        XCTAssertEqual(LocalLosslessPlaybackPolicy.remainingFrames(
            from: 96_000, frameCount: 96_000), 0)
        XCTAssertEqual(LocalLosslessPlaybackPolicy.remainingFrames(
            from: -10, frameCount: 96_000), 96_000)
        XCTAssertEqual(LocalLosslessPlaybackPolicy.remainingFrames(
            from: 500_000, frameCount: 96_000), 0)
    }
}
