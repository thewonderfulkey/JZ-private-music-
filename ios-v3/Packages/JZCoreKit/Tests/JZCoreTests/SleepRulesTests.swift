import XCTest
@testable import JZCore

/// 助眠纯规则：30s 线性淡出、等响度混音、层包络、定时 clamp/倒计时（FR-SLEEP-002/004；G01/G03/G06）。
final class SleepRulesTests: XCTestCase {
    // MARK: - FadePlanner（线性 30s：0→1、15→0.5、30→0、>30→0、负值→1）

    func testFadePlannerStartsAtOneEndsAtZeroLinearly() {
        XCTAssertEqual(FadePlanner.master(elapsed: 0), 1, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.master(elapsed: 15), 0.5, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.master(elapsed: 30), 0, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.master(elapsed: 31), 0, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.master(elapsed: 300), 0, accuracy: 0.0001)
    }

    func testFadePlannerIsMonotonicNonIncreasing() {
        var previous: Float = 2
        for step in 0...60 {
            let elapsed = Double(step) * 0.5
            let value = FadePlanner.master(elapsed: elapsed)
            XCTAssertLessThanOrEqual(value, previous, "elapsed=\(elapsed)")
            XCTAssertGreaterThanOrEqual(value, 0, "elapsed=\(elapsed)")
            XCTAssertLessThanOrEqual(value, 1, "elapsed=\(elapsed)")
            previous = value
        }
        XCTAssertEqual(previous, 0, accuracy: 0.0001)
    }

    func testFadePlannerClampsNegativeElapsedToOne() {
        XCTAssertEqual(FadePlanner.master(elapsed: -0.1), 1, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.master(elapsed: -30), 1, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.master(elapsed: -3_600), 1, accuracy: 0.0001)
    }

    func testFadePlannerClampsNegativeAndOverrun() {
        XCTAssertEqual(FadePlanner.master(elapsed: -0.5), 1, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.master(elapsed: 30.5), 0, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.master(elapsed: 0, duration: 12), 1, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.master(elapsed: 12, duration: 12), 0, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.master(elapsed: 99, duration: 12), 0, accuracy: 0.0001)
    }

    func testFadePlannerQuarterPointsAreLinear() {
        XCTAssertEqual(FadePlanner.master(elapsed: 7.5), 0.75, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.master(elapsed: 22.5), 0.25, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.master(elapsed: 1), Float(29.0 / 30.0), accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.master(elapsed: 29), Float(1.0 / 30.0), accuracy: 0.0001)
    }

    func testFadePlannerUsesPolicyFadeDurationByDefault() {
        XCTAssertEqual(SleepPolicies.fadeOutSeconds, 30)
        XCTAssertEqual(FadePlanner.master(elapsed: SleepPolicies.fadeOutSeconds / 2), 0.5, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.master(elapsed: SleepPolicies.fadeOutSeconds), 0, accuracy: 0.0001)
    }

    func testFadePlannerRespectsCustomDuration() {
        XCTAssertEqual(FadePlanner.master(elapsed: 5, duration: 10), 0.5, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.master(elapsed: 10, duration: 10), 0, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.master(elapsed: 11, duration: 10), 0, accuracy: 0.0001)
    }

    func testFadePlannerDegenerateDurationIsSilent() {
        XCTAssertEqual(FadePlanner.master(elapsed: -1, duration: 0), 0, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.master(elapsed: 0, duration: 0), 0, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.master(elapsed: 0, duration: -5), 0, accuracy: 0.0001)
    }

    func testFadePlannerNeverProducesNonFiniteVolume() {
        XCTAssertEqual(FadePlanner.master(elapsed: .infinity), 0, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.master(elapsed: -.infinity), 1, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.master(elapsed: .nan), 1, accuracy: 0.0001)
        XCTAssertTrue(FadePlanner.master(elapsed: .nan).isFinite)
    }

    func testFadePlannerRemainingSeconds() {
        XCTAssertEqual(FadePlanner.remainingSeconds(elapsed: 0), 30, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.remainingSeconds(elapsed: 10), 20, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.remainingSeconds(elapsed: 29.5), 0.5, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.remainingSeconds(elapsed: 30), 0, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.remainingSeconds(elapsed: 45), 0, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.remainingSeconds(elapsed: -5), 30, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.remainingSeconds(elapsed: 2, duration: 10), 8, accuracy: 0.0001)
        XCTAssertEqual(FadePlanner.remainingSeconds(elapsed: 0, duration: 0), 0, accuracy: 0.0001)
    }

    // MARK: - SleepMixRule（默认 0.70、clamp、trim=1/√n、生效音量、层包络）

    func testDefaultLevelIs07() {
        XCTAssertEqual(SleepMixRule.defaultLevel, 0.7, accuracy: 0.0001)
        XCTAssertEqual(SleepMixRule.defaultLevel, SleepPolicies.defaultLayerVolume)
    }

    func testClampLevelClampsToUnitRange() {
        XCTAssertEqual(SleepMixRule.clampLevel(-0.3), 0)
        XCTAssertEqual(SleepMixRule.clampLevel(0), 0)
        XCTAssertEqual(SleepMixRule.clampLevel(0.35), 0.35, accuracy: 0.0001)
        XCTAssertEqual(SleepMixRule.clampLevel(1), 1)
        XCTAssertEqual(SleepMixRule.clampLevel(2.5), 1)
    }

    func testClampLevelHandlesInfinityAndNaN() {
        XCTAssertEqual(SleepMixRule.clampLevel(.infinity), 1)
        XCTAssertEqual(SleepMixRule.clampLevel(-.infinity), 0)
        XCTAssertEqual(SleepMixRule.clampLevel(.nan), 0)
    }

    func testLoudnessTrimUsesInverseSqrt() {
        XCTAssertEqual(SleepMixRule.trim(activeCount: 1), 1, accuracy: 0.0001)
        XCTAssertEqual(SleepMixRule.trim(activeCount: 2), 0.70710678, accuracy: 0.0001)
        XCTAssertEqual(SleepMixRule.trim(activeCount: 3), 0.57735027, accuracy: 0.0001)
        XCTAssertEqual(SleepMixRule.trim(activeCount: 4), 0.5, accuracy: 0.0001)
        XCTAssertEqual(SleepMixRule.trim(activeCount: 9), 1.0 / 3.0, accuracy: 0.0001)
        XCTAssertEqual(SleepMixRule.trim(activeCount: 16), 0.25, accuracy: 0.0001)
    }

    func testTrimTreatsNonPositiveActiveCountAsOne() {
        XCTAssertEqual(SleepMixRule.trim(activeCount: 0), 1, accuracy: 0.0001)
        XCTAssertEqual(SleepMixRule.trim(activeCount: -5), 1, accuracy: 0.0001)
    }

    func testTrimIsMonotonicallyDecreasing() {
        var previous = SleepMixRule.trim(activeCount: 1)
        for count in 2...12 {
            let current = SleepMixRule.trim(activeCount: count)
            XCTAssertLessThan(current, previous, "count=\(count)")
            previous = current
        }
    }

    func testEffectiveVolumeMatchesLegacyFormula() {
        // 旧公式：node.volume = clamp(envelope * level * master * trim, 0, 1)
        XCTAssertEqual(SleepMixRule.effectiveVolume(level: 0.7, envelope: 1, master: 1, activeCount: 1),
                       0.7, accuracy: 0.0001)
        let threeLayers = Float(0.7 / 3.0.squareRoot())
        XCTAssertEqual(SleepMixRule.effectiveVolume(level: 0.7, envelope: 1, master: 1, activeCount: 3),
                       threeLayers, accuracy: 0.0001)
        XCTAssertEqual(SleepMixRule.effectiveVolume(level: 0.8, envelope: 0.5, master: 0.5, activeCount: 4),
                       Float(0.8 * 0.5 * 0.5 * 0.5), accuracy: 0.0001)
        XCTAssertEqual(SleepMixRule.effectiveVolume(level: 0.7, envelope: 1, master: 1, activeCount: 0),
                       0.7, accuracy: 0.0001)
    }

    func testEffectiveVolumeClampsTo0And1() {
        XCTAssertEqual(SleepMixRule.effectiveVolume(level: 8, envelope: 1, master: 1, activeCount: 1), 1)
        XCTAssertEqual(SleepMixRule.effectiveVolume(level: -1, envelope: 1, master: 1, activeCount: 1), 0)
        XCTAssertEqual(SleepMixRule.effectiveVolume(level: 0.7, envelope: 0, master: 1, activeCount: 1), 0)
        XCTAssertEqual(SleepMixRule.effectiveVolume(level: 0.7, envelope: 1, master: 0, activeCount: 1), 0)
        XCTAssertEqual(SleepMixRule.effectiveVolume(level: .nan, envelope: 1, master: 1, activeCount: 1), 0)
    }

    func testEffectiveVolumeDuringFadeAtHalfMaster() {
        // 到点 15s：master=0.5；3 层、默认 0.7、包络已满 → 0.7*0.5/√3
        let volume = SleepMixRule.effectiveVolume(level: 0.7, envelope: 1,
                                                  master: FadePlanner.master(elapsed: 15),
                                                  activeCount: 3)
        XCTAssertEqual(volume, Float(0.7 * 0.5 / 3.0.squareRoot()), accuracy: 0.0001)
    }

    func testEnvelopeFadesInWithStepUntilOne() {
        let step = SleepPolicies.layerFadeStep
        var envelope: Float = 0
        for _ in 0..<15 {
            envelope = SleepMixRule.advanceEnvelope(envelope, isOn: true, step: step)
        }
        XCTAssertEqual(envelope, 1, accuracy: 0.0001)
    }

    func testEnvelopeFadesOutWithStepUntilZero() {
        let step = SleepPolicies.layerFadeStep
        var envelope: Float = 1
        for _ in 0..<15 {
            envelope = SleepMixRule.advanceEnvelope(envelope, isOn: false, step: step)
        }
        XCTAssertEqual(envelope, 0, accuracy: 0.0001)
    }

    func testEnvelopeAdvanceClampsAndReachesTarget() {
        let step = SleepPolicies.layerFadeStep
        XCTAssertEqual(SleepMixRule.advanceEnvelope(0, isOn: true, step: step), step, accuracy: 0.0001)
        XCTAssertEqual(SleepMixRule.advanceEnvelope(0.5, isOn: true, step: step), 0.5 + step, accuracy: 0.0001)
        XCTAssertEqual(SleepMixRule.advanceEnvelope(0.95, isOn: true, step: step), 1, accuracy: 0.0001)
        XCTAssertEqual(SleepMixRule.advanceEnvelope(1, isOn: true, step: step), 1, accuracy: 0.0001)
        XCTAssertEqual(SleepMixRule.advanceEnvelope(1, isOn: false, step: step), 1 - step, accuracy: 0.0001)
        XCTAssertEqual(SleepMixRule.advanceEnvelope(0.05, isOn: false, step: step), 0, accuracy: 0.0001)
        XCTAssertEqual(SleepMixRule.advanceEnvelope(0, isOn: false, step: step), 0, accuracy: 0.0001)
    }

    func testEnvelopeAdvanceConvergesInHalfSecondAtThirtyHertz() {
        // 30Hz tick × 15 拍（step=1/15）≈ 0.5s 走完 0→1
        XCTAssertEqual(SleepPolicies.tickSeconds * Double(1 / SleepPolicies.layerFadeStep),
                       0.5, accuracy: 0.0001)
    }

    func testEnvelopeAdvanceTreatsStepAsMagnitude() {
        let step = SleepPolicies.layerFadeStep
        XCTAssertEqual(SleepMixRule.advanceEnvelope(0.5, isOn: true, step: -step), 0.5 + step, accuracy: 0.0001)
        XCTAssertEqual(SleepMixRule.advanceEnvelope(0.5, isOn: false, step: -step), 0.5 - step, accuracy: 0.0001)
    }

    func testEnvelopeAdvanceClampsOutOfRangeCurrent() {
        let step = SleepPolicies.layerFadeStep
        XCTAssertEqual(SleepMixRule.advanceEnvelope(2, isOn: true, step: step), 1, accuracy: 0.0001)
        XCTAssertEqual(SleepMixRule.advanceEnvelope(-0.5, isOn: true, step: step), 0, accuracy: 0.0001)
        XCTAssertEqual(SleepMixRule.advanceEnvelope(-0.5, isOn: false, step: step), 0, accuracy: 0.0001)
    }

    // MARK: - SleepTimerRules（clamp 1...720、剩余秒数）

    func testTimerClampCustomRange() {
        XCTAssertEqual(SleepTimerRules.clampMinutes(1), 1)
        XCTAssertEqual(SleepTimerRules.clampMinutes(15), 15)
        XCTAssertEqual(SleepTimerRules.clampMinutes(720), 720)
        XCTAssertEqual(SleepTimerRules.clampMinutes(0), 1)
        XCTAssertEqual(SleepTimerRules.clampMinutes(-30), 1)
        XCTAssertEqual(SleepTimerRules.clampMinutes(721), 720)
        XCTAssertEqual(SleepTimerRules.clampMinutes(10_000), 720)
    }

    func testTimerClampCoversAllChoices() {
        for minutes in SleepPolicies.timerChoices {
            XCTAssertEqual(SleepTimerRules.clampMinutes(minutes), minutes)
            XCTAssertTrue(SleepPolicies.customTimerRange.contains(minutes))
        }
    }

    func testTimerClampMatchesPolicyRange() {
        XCTAssertEqual(SleepTimerRules.clampMinutes(Int.min), SleepPolicies.customTimerRange.lowerBound)
        XCTAssertEqual(SleepTimerRules.clampMinutes(Int.max), SleepPolicies.customTimerRange.upperBound)
        XCTAssertEqual(SleepTimerRules.clampMinutes(SleepPolicies.customTimerRange.lowerBound - 1),
                       SleepPolicies.customTimerRange.lowerBound)
        XCTAssertEqual(SleepTimerRules.clampMinutes(SleepPolicies.customTimerRange.upperBound + 1),
                       SleepPolicies.customTimerRange.upperBound)
    }

    func testRemainingSecondsCountsDownFromDeadline() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(SleepTimerRules.remainingSeconds(endsAt: now.addingTimeInterval(60), now: now), 60)
        XCTAssertEqual(SleepTimerRules.remainingSeconds(endsAt: now.addingTimeInterval(90), now: now), 90)
        XCTAssertEqual(SleepTimerRules.remainingSeconds(endsAt: now.addingTimeInterval(1), now: now), 1)
        XCTAssertEqual(SleepTimerRules.remainingSeconds(endsAt: now.addingTimeInterval(60 * 720), now: now), 43_200)
    }

    func testRemainingSecondsRoundsUpSoTimerShowsFullMinuteAtStart() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        // 刚设 1 分钟定时：剩余 59.2s 仍应显示 1:00（向上取整），不立刻变 0:59
        XCTAssertEqual(SleepTimerRules.remainingSeconds(endsAt: now.addingTimeInterval(59.2), now: now), 60)
        XCTAssertEqual(SleepTimerRules.remainingSeconds(endsAt: now.addingTimeInterval(0.1), now: now), 1)
        XCTAssertEqual(SleepTimerRules.remainingSeconds(endsAt: now.addingTimeInterval(0.9), now: now), 1)
        XCTAssertEqual(SleepTimerRules.remainingSeconds(endsAt: now.addingTimeInterval(59.0), now: now), 59)
    }

    func testRemainingSecondsAtOrAfterDeadlineIsZero() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(SleepTimerRules.remainingSeconds(endsAt: now, now: now), 0)
        XCTAssertEqual(SleepTimerRules.remainingSeconds(endsAt: now.addingTimeInterval(-0.2), now: now), 0)
        XCTAssertEqual(SleepTimerRules.remainingSeconds(endsAt: now.addingTimeInterval(-3_600), now: now), 0)
    }

    func testRemainingSecondsWithoutTimerIsZero() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(SleepTimerRules.remainingSeconds(endsAt: nil, now: now), 0)
    }

    func testRemainingSecondsAcceptsNonOptionalDeadline() {
        let now = Date(timeIntervalSince1970: 500)
        let deadline = now.addingTimeInterval(30)
        XCTAssertEqual(SleepTimerRules.remainingSeconds(endsAt: deadline, now: now), 30)
    }

    func testRemainingSecondsFeedsCountdownCopy() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        func countdown(_ offset: TimeInterval) -> String {
            SleepCopy.timerCountdown(SleepTimerRules.remainingSeconds(endsAt: now.addingTimeInterval(offset),
                                                                      now: now))
        }
        XCTAssertEqual(countdown(60), "1:00")
        XCTAssertEqual(countdown(90), "1:30")
        XCTAssertEqual(countdown(59), "0:59")
        XCTAssertEqual(countdown(0), "0:00")
        XCTAssertEqual(countdown(-5), "0:00")
    }
}
