import XCTest
@testable import JZCore

final class TimeTests: XCTestCase {
    func testDeadlineInFutureHasPositiveRemainingInsideBudget() {
        let budget = Duration.seconds(3)
        let deadline = Deadline.after(budget)
        XCTAssertGreaterThan(deadline.remaining, .zero)
        XCTAssertLessThanOrEqual(deadline.remaining, budget)
    }

    func testCheckPassesForFutureDeadline() throws {
        try Deadline.after(.seconds(1)).check()
    }

    func testCheckThrowsTimeoutForPastDeadline() {
        let deadline = Deadline.after(.milliseconds(-10))
        XCTAssertThrowsError(try deadline.check()) { error in
            XCTAssertEqual(error as? AppFailure, .timeout)
        }
    }

    func testCappedTakesTheEarlierDeadline() {
        let early = Deadline.after(.seconds(1))
        let late = Deadline.after(.seconds(5))
        XCTAssertEqual(early.capped(by: late), early)
        XCTAssertEqual(late.capped(by: early), early)
    }

    func testDeadlinesAreOrdered() {
        let early = Deadline.after(.seconds(1))
        let late = Deadline.after(.seconds(2))
        XCTAssertLessThan(early, late)
    }

    func testDurationConvertsToTimeInterval() {
        XCTAssertEqual(Duration.seconds(2).timeInterval, 2, accuracy: 0.000_001)
        XCTAssertEqual(Duration.milliseconds(2500).timeInterval, 2.5, accuracy: 0.000_001)
    }

    func testTimeBudgetMatchesRequirementTable() {
        XCTAssertEqual(TimeBudget.searchAllPlatforms, .seconds(8))
        XCTAssertEqual(TimeBudget.firstAudio, .seconds(8))
        XCTAssertEqual(TimeBudget.streamPerBackend, .seconds(3))
        XCTAssertEqual(TimeBudget.crossPlatformRescue, .seconds(4))
        XCTAssertEqual(TimeBudget.lyrics, .seconds(8))
        XCTAssertEqual(TimeBudget.suggestion, .milliseconds(2500))
        XCTAssertEqual(TimeBudget.image, .seconds(10))
        XCTAssertEqual(TimeBudget.streamSniff, .seconds(2))
        XCTAssertEqual(TimeBudget.recognizeChannel, .seconds(6))
        // 2026-12-29 T74：下载选档单独的慢腿/嗅探预算（实测妖狐 API 3.49s、https Range 3.27s）。
        XCTAssertEqual(TimeBudget.downloadResolve, .seconds(25))
        XCTAssertEqual(TimeBudget.downloadStreamPerBackend, .seconds(5))
        XCTAssertEqual(TimeBudget.downloadStreamAdapterAttempt, .seconds(4))
        XCTAssertEqual(TimeBudget.downloadStreamSniff, .seconds(5))
        XCTAssertEqual(TimeBudget.downloadStreamSniffAttempt, .seconds(4))
    }

    func testStreamTimingProfilesKeepPlaybackAndDownloadSeparate() {
        XCTAssertEqual(StreamTimingProfile.playback.perBackend, TimeBudget.streamPerBackend)
        XCTAssertEqual(StreamTimingProfile.playback.adapterAttempt, TimeBudget.streamAdapterAttempt)
        XCTAssertEqual(StreamTimingProfile.playback.sniff, TimeBudget.streamSniff)
        XCTAssertEqual(StreamTimingProfile.playback.sniffAttempt, TimeBudget.streamSniffAttempt)
        XCTAssertEqual(StreamTimingProfile.download.perBackend, TimeBudget.downloadStreamPerBackend)
        XCTAssertEqual(StreamTimingProfile.download.adapterAttempt, TimeBudget.downloadStreamAdapterAttempt)
        XCTAssertEqual(StreamTimingProfile.download.sniff, TimeBudget.downloadStreamSniff)
        XCTAssertEqual(StreamTimingProfile.download.sniffAttempt, TimeBudget.downloadStreamSniffAttempt)
        XCTAssertNotEqual(StreamTimingProfile.playback, StreamTimingProfile.download,
                          "下载选档与在线播放不得共用一套预算（在线起播等待不变，D-03）")
    }
}
