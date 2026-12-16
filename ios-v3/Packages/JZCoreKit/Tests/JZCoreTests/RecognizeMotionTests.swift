import XCTest
@testable import JZCore

/// 识曲舞台动效纯函数（旧版 RecognizeMotion 移植）：常量、边界、非法输入、区间。
final class RecognizeMotionTests: XCTestCase {
    func testConstantsMatchLegacyValues() {
        XCTAssertEqual(RecognizeMotion.coreDiameter, 136)
        XCTAssertEqual(RecognizeMotion.haloDiameter, 160)
        XCTAssertEqual(RecognizeMotion.countdownDiameter, 204)
        XCTAssertEqual(RecognizeMotion.stageHeight, 236)
        XCTAssertEqual(RecognizeMotion.rippleCount, 3)
        XCTAssertEqual(RecognizeMotion.rippleCycle, 1.5)
        XCTAssertEqual(RecognizeMotion.rippleStagger, 0.42)
        XCTAssertEqual(RecognizeMotion.rippleMaxScale, 1.55)
        XCTAssertEqual(RecognizeMotion.rippleStroke, 2)
        XCTAssertEqual(RecognizeMotion.ripplePeakOpacity, 0.32)
        XCTAssertEqual(RecognizeMotion.barCount, 24)
        XCTAssertEqual(RecognizeMotion.barBaseLength, 3)
        XCTAssertEqual(RecognizeMotion.barMaxLength, 15)
        XCTAssertEqual(RecognizeMotion.barRadius, 80)
        XCTAssertEqual(RecognizeMotion.barWidth, 3)
        XCTAssertEqual(RecognizeMotion.barPeakOpacity, 0.75)
        XCTAssertEqual(RecognizeMotion.scanCycle, 1.1)
        XCTAssertEqual(RecognizeMotion.scanSpan, 0.18)
        XCTAssertEqual(RecognizeMotion.burstCycle, 0.55)
        XCTAssertEqual(RecognizeMotion.burstMaxScale, 1.55)
        XCTAssertEqual(RecognizeMotion.shakeDuration, 0.36)
        XCTAssertEqual(RecognizeMotion.shakeAmplitude, 6)
        XCTAssertEqual(RecognizeMotion.reduceFade, 0.15)
    }

    func testClamp01HandlesBoundsAndNonFinite() {
        XCTAssertEqual(RecognizeMotion.clamp01(0), 0)
        XCTAssertEqual(RecognizeMotion.clamp01(0.5), 0.5)
        XCTAssertEqual(RecognizeMotion.clamp01(1), 1)
        XCTAssertEqual(RecognizeMotion.clamp01(-3), 0)
        XCTAssertEqual(RecognizeMotion.clamp01(9), 1)
        XCTAssertEqual(RecognizeMotion.clamp01(.nan), 0)
        XCTAssertEqual(RecognizeMotion.clamp01(.infinity), 0)
        XCTAssertEqual(RecognizeMotion.clamp01(-.infinity), 0)
    }

    func testRippleProgressRangeWrapsAndInvalidInputs() {
        XCTAssertEqual(RecognizeMotion.rippleProgress(elapsed: 0, index: 0), 0, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.rippleProgress(elapsed: 0.75, index: 0), 0.5, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.rippleProgress(elapsed: 1.5, index: 0), 0, accuracy: 1e-9)
        // index 1 延后 0.42s 起步：t = 0.75 - 0.42 = 0.33 → 0.33 / 1.5 = 0.22。
        XCTAssertEqual(RecognizeMotion.rippleProgress(elapsed: 0.75, index: 1), 0.22, accuracy: 1e-9)
        // 负 elapsed 取模回绕到 (0, 1)。
        let negative = RecognizeMotion.rippleProgress(elapsed: -0.3, index: 0)
        XCTAssertGreaterThanOrEqual(negative, 0)
        XCTAssertLessThanOrEqual(negative, 1)
        XCTAssertEqual(negative, 0.8, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.rippleProgress(elapsed: 1, index: -1), 0)
        XCTAssertEqual(RecognizeMotion.rippleProgress(elapsed: .nan, index: 0), 0)
        XCTAssertEqual(RecognizeMotion.rippleProgress(elapsed: .infinity, index: 0), 0)
        for elapsed in stride(from: 0.0, through: 3.0, by: 0.13) {
            for index in 0..<3 {
                let p = RecognizeMotion.rippleProgress(elapsed: elapsed, index: index)
                XCTAssertGreaterThanOrEqual(p, 0)
                XCTAssertLessThanOrEqual(p, 1)
            }
        }
    }

    func testRippleScaleAndOpacity() {
        XCTAssertEqual(RecognizeMotion.rippleScale(progress: 0), 1, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.rippleScale(progress: 1), 1.55, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.rippleScale(progress: 0.5), 1.275, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.rippleScale(progress: 5), 1.55, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.rippleScale(progress: -1), 1, accuracy: 1e-9)

        XCTAssertEqual(RecognizeMotion.rippleOpacity(progress: 0), 0.32, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.rippleOpacity(progress: 1), 0, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.rippleOpacity(progress: 0.5), 0.16, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.rippleOpacity(progress: 2), 0, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.rippleOpacity(progress: -2), 0.32, accuracy: 1e-9)
    }

    func testBarLengthAndOpacityBoundaries() {
        XCTAssertEqual(RecognizeMotion.barLength(index: 0, level: 0, elapsed: 0), 3, accuracy: 1e-9)
        // level=1、elapsed=0、index=0：wobble = 0.55 → 3 + 12 * 0.55 = 9.6。
        XCTAssertEqual(RecognizeMotion.barLength(index: 0, level: 1, elapsed: 0), 9.6, accuracy: 1e-9)
        // 非法输入不越界。
        for level in [-1.0, 0.0, 0.2, 0.6, 1.0, 9.0] {
            for elapsed in [-1.0, 0.0, 0.37, 5.0] {
                for index in [-2, 0, 5, 23] {
                    let length = RecognizeMotion.barLength(index: index, level: level, elapsed: elapsed)
                    XCTAssertGreaterThanOrEqual(length, 3)
                    XCTAssertLessThanOrEqual(length, 15.000_001)
                }
            }
        }
        XCTAssertEqual(RecognizeMotion.barLength(index: 0, level: .nan, elapsed: 0), 3, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.barLength(index: 0, level: 1, elapsed: .nan),
                       9.6, accuracy: 1e-9)
        // 负 index 与 0 等价。
        XCTAssertEqual(RecognizeMotion.barLength(index: -7, level: 0.5, elapsed: 0.3),
                       RecognizeMotion.barLength(index: 0, level: 0.5, elapsed: 0.3),
                       accuracy: 1e-9)

        XCTAssertEqual(RecognizeMotion.barOpacity(level: 0), 0.3375, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.barOpacity(level: 1), 0.75, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.barOpacity(level: 5), 0.75, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.barOpacity(level: -5), 0.3375, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.barOpacity(level: .nan), 0.3375, accuracy: 1e-9)
    }

    func testCountdownProgressBothSignatures() {
        // 旧版：按剩余秒数。
        XCTAssertEqual(RecognizeMotion.countdownProgress(remaining: 12, total: 12), 0, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.countdownProgress(remaining: 6, total: 12), 0.5, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.countdownProgress(remaining: 0, total: 12), 1, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.countdownProgress(remaining: 20, total: 12), 0, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.countdownProgress(remaining: -1, total: 12), 1, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.countdownProgress(remaining: 5, total: 0), 0)
        XCTAssertEqual(RecognizeMotion.countdownProgress(remaining: 5, total: -3), 0)
        XCTAssertEqual(RecognizeMotion.countdownProgress(remaining: .nan, total: 12), 0)

        // 已听秒数版本。
        XCTAssertEqual(RecognizeMotion.countdownProgress(elapsed: 0, total: 12), 0, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.countdownProgress(elapsed: 6, total: 12), 0.5, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.countdownProgress(elapsed: 12, total: 12), 1, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.countdownProgress(elapsed: 18, total: 12), 1, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.countdownProgress(elapsed: 5, total: 0), 0)
        XCTAssertEqual(RecognizeMotion.countdownProgress(elapsed: .nan, total: 12), 0)
        XCTAssertEqual(RecognizeMotion.countdownProgress(elapsed: .infinity, total: 12), 0)
    }

    func testScanRotationPhaseNotRadians() {
        XCTAssertEqual(RecognizeMotion.scanRotation(elapsed: 0), 0, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.scanRotation(elapsed: 0.55), 0.5, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.scanRotation(elapsed: 1.1), 0, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.scanRotation(elapsed: 2.2), 0, accuracy: 1e-9)
        let wrapped = RecognizeMotion.scanRotation(elapsed: -0.55)
        XCTAssertEqual(wrapped, 0.5, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.scanRotation(elapsed: .nan), 0)
        XCTAssertEqual(RecognizeMotion.scanRotation(elapsed: .infinity), 0)
        for elapsed in stride(from: 0.0, through: 3.0, by: 0.17) {
            let p = RecognizeMotion.scanRotation(elapsed: elapsed)
            XCTAssertGreaterThanOrEqual(p, 0)
            XCTAssertLessThanOrEqual(p, 1)
        }
    }

    func testBurstConstantsAndBounds() {
        XCTAssertEqual(RecognizeMotion.burstScale(elapsed: 0), 1, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.burstScale(elapsed: RecognizeMotion.burstCycle), 1.55, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.burstScale(elapsed: 99), 1.55, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.burstScale(elapsed: -1), 1, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.burstScale(elapsed: .nan), 1, accuracy: 1e-9)

        XCTAssertEqual(RecognizeMotion.burstOpacity(elapsed: 0), 0.55, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.burstOpacity(elapsed: RecognizeMotion.burstCycle), 0, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.burstOpacity(elapsed: 99), 0, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.burstOpacity(elapsed: -1), 0.55, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.burstOpacity(elapsed: .nan), 0.55, accuracy: 1e-9)
        for elapsed in stride(from: 0.0, through: 1.2, by: 0.07) {
            XCTAssertGreaterThanOrEqual(RecognizeMotion.burstOpacity(elapsed: elapsed), 0)
            XCTAssertLessThanOrEqual(RecognizeMotion.burstOpacity(elapsed: elapsed), 0.55 + 1e-9)
        }
    }

    func testShakeOffsetEnvelopeAndPeak() {
        XCTAssertEqual(RecognizeMotion.shakeOffset(elapsed: 0), 0, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.shakeOffset(elapsed: RecognizeMotion.shakeDuration), 0, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.shakeOffset(elapsed: 99), 0, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.shakeOffset(elapsed: -1), 0, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.shakeOffset(elapsed: .nan), 0, accuracy: 1e-9)
        // p = 1/6 → sin(pi/2) = 1 → 6 * (5/6) = 5。
        let peak = RecognizeMotion.shakeOffset(elapsed: RecognizeMotion.shakeDuration / 6)
        XCTAssertEqual(peak, 5, accuracy: 1e-9)
        for elapsed in stride(from: 0.0, through: RecognizeMotion.shakeDuration, by: 0.02) {
            let offset = RecognizeMotion.shakeOffset(elapsed: elapsed)
            XCTAssertGreaterThanOrEqual(offset, -RecognizeMotion.shakeAmplitude - 1e-9)
            XCTAssertLessThanOrEqual(offset, RecognizeMotion.shakeAmplitude + 1e-9)
        }
    }

    func testSmoothedLevelUsesPoliciesGainAndSmoothing() {
        XCTAssertEqual(RecognizeMotion.smoothedLevel(previous: 0, rms: 0), 0, accuracy: 1e-9)
        // rms * 5.5 被 clamp01 到 1 → 0 * 0.55 + 1 * 0.45 = 0.45。
        XCTAssertEqual(RecognizeMotion.smoothedLevel(previous: 0, rms: 1), 0.45, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.smoothedLevel(previous: 1, rms: 0), 0.55, accuracy: 1e-9)
        // 0.2 * 0.55 + clamp01(0.1 * 5.5 = 0.55) * 0.45 = 0.11 + 0.2475 = 0.3575。
        XCTAssertEqual(RecognizeMotion.smoothedLevel(previous: 0.2, rms: 0.1), 0.3575, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.smoothedLevel(previous: 2, rms: 0), 0.55, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.smoothedLevel(previous: -1, rms: 0), 0, accuracy: 1e-9)
        XCTAssertEqual(RecognizeMotion.smoothedLevel(previous: 0, rms: .nan), 0, accuracy: 1e-9)
        for rms in stride(from: 0.0, through: 0.5, by: 0.05) {
            let level = RecognizeMotion.smoothedLevel(previous: 0.5, rms: rms)
            XCTAssertGreaterThanOrEqual(level, 0)
            XCTAssertLessThanOrEqual(level, 1)
        }
    }
}
