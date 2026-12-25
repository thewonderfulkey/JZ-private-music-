import XCTest
@testable import JZCore

final class VisualPoliciesTests: XCTestCase {
    // MARK: 旧版实际按压/动效参数（老板拍板 P8/P9/P12）

    func testPressTimingMatchesOldAppActual() {
        XCTAssertEqual(PressTiming.minVisible, 0.16)
        XCTAssertEqual(PressTiming.washStartWidth, 0.52)
        XCTAssertEqual(PressTiming.washExpand, 0.16)
        XCTAssertEqual(PressTiming.washAlphaTap, 0.18)
        XCTAssertEqual(PressTiming.tapFade, 0.17)
        XCTAssertEqual(PressTiming.rowActionDelay, 0.30)
        XCTAssertEqual(PressTiming.pressScale, 0.95)
        XCTAssertEqual(PressTiming.pressDim, 0.78)
    }

    func testPressHoldAfterReleaseKeepsMinVisible() {
        XCTAssertEqual(PressTiming.holdAfterRelease(elapsed: 0.0), 0.16, accuracy: 1e-12)
        XCTAssertEqual(PressTiming.holdAfterRelease(elapsed: 0.10), 0.06, accuracy: 1e-12)
        XCTAssertEqual(PressTiming.holdAfterRelease(elapsed: 0.20), 0, accuracy: 1e-12)
        XCTAssertEqual(PressTiming.holdAfterRelease(elapsed: .nan), 0, accuracy: 1e-12)
    }

    func testLyricInteractionMetricsMatchApprovedDecision() {
        // P12：偏移 ±200ms、上限 ±2000ms；4s 自动回当前；逐字 140ms / 30fps。
        XCTAssertEqual(MotionPolicies.lyricOffsetStepMs, 200)
        XCTAssertEqual(MotionPolicies.lyricOffsetLimitMs, 2_000)
        XCTAssertEqual(MotionPolicies.lyricAutoReturnSeconds, 4.0)
        XCTAssertEqual(MotionPolicies.lyricWordMilliseconds, 140)
        XCTAssertEqual(MotionPolicies.lyricFrameInterval, 1.0 / 30.0, accuracy: 1e-12)
    }

    func testKeyMotionTokensMatchOldAppActual() {
        XCTAssertEqual(MotionPolicies.tabSwitchResponse, 0.33)
        XCTAssertEqual(MotionPolicies.tabSwitchDamping, 0.88)
        XCTAssertEqual(MotionPolicies.panelSwapResponse, 0.34)
        XCTAssertEqual(MotionPolicies.panelSwapDamping, 0.90)
        XCTAssertEqual(MotionPolicies.favoriteBounceDuration, 0.26)
        XCTAssertEqual(MotionPolicies.locateDuration, 0.38)
        XCTAssertEqual(MotionPolicies.locateSettleRows, 7)
        XCTAssertEqual(MotionPolicies.playerDismissDistance, 56)
        XCTAssertEqual(MotionPolicies.playerDismissPredicted, 170)
    }

    // MARK: 调参默认值 = 旧版实际（生产默认）

    func testTuningDefaultsMatchOldAppLayout() {
        let values = VisualTuningValues.default
        XCTAssertEqual(values.player.coverMaxSide, 290)
        XCTAssertEqual(values.player.coverCornerRadius, 22)
        XCTAssertEqual(values.player.titleFontSize, 28)
        XCTAssertEqual(values.player.titleFontWeight, .bold)
        XCTAssertEqual(values.player.artistFontSize, 20)
        XCTAssertEqual(values.player.playDiameter, 64)
        XCTAssertEqual(values.player.progressThickness, 4)
        XCTAssertEqual(values.player.backdropBlur, 46)
        XCTAssertEqual(values.lyrics.fontSize, 22)
        XCTAssertEqual(values.lyrics.otherFontSize, 17)
        XCTAssertEqual(values.lyrics.otherOpacity, 0.55)
        XCTAssertEqual(values.lyrics.currentWeight, .bold)
        XCTAssertEqual(values.chrome.tabBarHeight, 58)
        XCTAssertEqual(values.chrome.miniHeight, 56)
        XCTAssertEqual(values.chrome.miniCoverSide, 40)
        XCTAssertEqual(values.chrome.rowMinHeight, 72)
        XCTAssertEqual(values.chrome.rowArtworkSide, 52)
        XCTAssertEqual(values.chrome.rowArtworkRadius, 8)
    }

    func testTuningDocumentRoundTripsAndKeepsMetadata() throws {
        var values = VisualTuningValues.default
        values.player.titleFontSize = 30
        values.player.titleFontFamily = .songti
        values.lyrics.otherOpacity = 0.62
        values.chrome.tabBarHeight = 62
        let saved = Date(timeIntervalSince1970: 1_800_000_000)
        let data = try XCTUnwrap(VisualTuningCodec.encode(values,
                                                          appVersion: "2.5.1",
                                                          build: "2",
                                                          savedAt: saved,
                                                          timeZone: TimeZone(secondsFromGMT: 8 * 3600)!))
        let decoded = try XCTUnwrap(VisualTuningCodec.decode(data))
        XCTAssertEqual(decoded, values)
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(text.contains("\"schemaVersion\" : 1"))
        XCTAssertTrue(text.contains("\"appVersion\" : \"2.5.1\""))
        XCTAssertTrue(text.contains("\"build\" : \"2\""))
        XCTAssertTrue(text.contains("\"titleFontFamily\" : \"songti\""))
    }

    func testTuningDecodeRejectsUnknownSchemaAndGarbage() throws {
        let data = try XCTUnwrap(VisualTuningCodec.encode(.default, appVersion: "2.5.1",
                                                          build: "2", savedAt: Date()))
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
            .replacingOccurrences(of: "\"schemaVersion\" : 1", with: "\"schemaVersion\" : 99")
        XCTAssertNil(VisualTuningCodec.decode(Data(text.utf8)))
        XCTAssertNil(VisualTuningCodec.decode(Data("not json".utf8)))
    }

    func testTuningValuesAreIndependentCopies() {
        var edited = VisualTuningValues.default
        edited.player.titleFontSize = 40
        XCTAssertEqual(VisualTuningValues.default.player.titleFontSize, 28,
                       "修改调参副本不得污染默认值")
    }

    // MARK: - M8-11 歌词白底归属

    func testManualLyricBrowsingUsesFixedCenterPlateInsteadOfRowHighlight() {
        XCTAssertEqual(LyricsHighlightPolicy.rowHighlightIndex(manual: false, current: 5), 5)
        XCTAssertNil(LyricsHighlightPolicy.rowHighlightIndex(manual: true, current: 5),
                     "手动滑动时行内白底必须撤掉，不能跟着最近行来回跳")
        XCTAssertFalse(LyricsHighlightPolicy.showsCenterPlate(manual: false))
        XCTAssertTrue(LyricsHighlightPolicy.showsCenterPlate(manual: true),
                      "手动滑动开始后屏幕中央固定白底必须常显")
        XCTAssertNil(LyricsHighlightPolicy.rowHighlightIndex(manual: false, current: nil))
    }
}
