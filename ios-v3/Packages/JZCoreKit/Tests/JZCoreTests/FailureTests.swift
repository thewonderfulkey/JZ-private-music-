import XCTest
@testable import JZCore

final class FailureTests: XCTestCase {
    func testFailureCasesCombineAssociatedValuesInEquality() {
        XCTAssertEqual(AppFailure.httpStatus(503), AppFailure.httpStatus(503))
        XCTAssertNotEqual(AppFailure.httpStatus(503), AppFailure.httpStatus(404))
        XCTAssertEqual(AppFailure.permissionDenied(.microphone), AppFailure.permissionDenied(.microphone))
        XCTAssertNotEqual(AppFailure.permissionDenied(.microphone), AppFailure.permissionDenied(.files))
        XCTAssertEqual(AppFailure.platformUnavailable(.kuwo), AppFailure.platformUnavailable(.kuwo))
        XCTAssertNotEqual(AppFailure.platformUnavailable(.kuwo), AppFailure.platformUnavailable(.qq))
        XCTAssertNotEqual(AppFailure.unknown("a"), AppFailure.unknown("b"))
    }

    func testSimplestFailuresAreDistinct() {
        XCTAssertNotEqual(AppFailure.offline, AppFailure.timeout)
        XCTAssertNotEqual(AppFailure.noSource, AppFailure.identityRejected)
        XCTAssertNotEqual(AppFailure.fakeHTTP200, AppFailure.decodeFailed)
    }

    func testMusicPlatformCoversOnlineSourcesPlusLocalFiles() {
        XCTAssertEqual(MusicPlatform.allCases, [.netease, .qq, .kuwo, .kugou, .local])
        XCTAssertEqual(MusicPlatform.onlineCases, [.netease, .qq, .kuwo, .kugou])
        XCTAssertFalse(MusicPlatform.local.isOnline)
        XCTAssertTrue(MusicPlatform.qq.isOnline)
    }

    func testPlatformRawValuesAreStable() {
        XCTAssertEqual(MusicPlatform.netease.rawValue, "netease")
        XCTAssertEqual(MusicPlatform.qq.rawValue, "qq")
        XCTAssertEqual(MusicPlatform.kuwo.rawValue, "kuwo")
        XCTAssertEqual(MusicPlatform.kugou.rawValue, "kugou")
        XCTAssertEqual(MusicPlatform.local.rawValue, "local")
    }
}
