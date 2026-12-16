import XCTest
import Foundation
@testable import JZCore

/// 识曲静音判据（M7-S1 真机 r3b 修复）：窗口 AC-RMS + 有效时长，而不是「整段单个最响样本 peak」。
final class RecognizeSilenceTests: XCTestCase {
    private let rate = RecognizePolicies.sampleRate

    /// 交替 ±值的方波：AC-RMS = amplitude；base 为底噪，bursts 为指定时段（秒）。
    private func pcm(seconds: Double, base: Double = 0.0005,
                     bursts: [(at: Double, seconds: Double, amplitude: Double)] = []) -> Data {
        let count = Int(seconds * Double(rate))
        let baseValue = Int16(clamping: Int((max(base, 0) * 32767.0).rounded()))
        var samples = [Int16](repeating: 0, count: count)
        for index in 0..<count {
            let t = Double(index) / Double(rate)
            var value = baseValue
            for burst in bursts where t >= burst.at && t < burst.at + burst.seconds {
                value = Int16(clamping: Int((min(max(burst.amplitude, 0), 1) * 32767.0).rounded()))
            }
            samples[index] = index.isMultiple(of: 2) ? value : -value
        }
        return samples.withUnsafeBytes { Data($0) }
    }

    /// 纯直流（不交替）样本：AC-RMS 必须为 0。
    private func dcPCM(seconds: Double, value: Double) -> Data {
        let count = Int(seconds * Double(rate))
        let sample = Int16(clamping: Int((min(max(value, 0), 1) * 32767.0).rounded()))
        let samples = [Int16](repeating: sample, count: count)
        return samples.withUnsafeBytes { Data($0) }
    }

    func testNearSilenceIsTooQuiet() {
        let level = RecognizeSilenceRule.analyze(pcm: pcm(seconds: 12, base: 0.0005))
        XCTAssertTrue(level.isTooQuiet)
        XCTAssertEqual(level.activeSeconds, 0, accuracy: 1e-9)
        XCTAssertLessThan(level.rms, 0.001)
    }

    func testSingleTransientIsStillTooQuiet() {
        let click = pcm(seconds: 12, bursts: [(at: 5.0, seconds: 0.1, amplitude: 0.4)])
        let level = RecognizeSilenceRule.analyze(pcm: click)
        XCTAssertTrue(level.isTooQuiet, "单次 click（0.1s）不能解锁通道")
        XCTAssertLessThan(level.activeSeconds, RecognizePolicies.silenceMinimumActiveSeconds)
    }

    func testEdgeBurstsAreTrimmed() {
        let edge = pcm(seconds: 12, bursts: [
            (at: 0.0, seconds: 0.4, amplitude: 0.4),
            (at: 11.6, seconds: 0.4, amplitude: 0.4),
        ])
        XCTAssertTrue(RecognizeSilenceRule.analyze(pcm: edge).isTooQuiet)
    }

    func testSustainedLowVolumeIsNotTooQuiet() {
        let level = RecognizeSilenceRule.analyze(pcm: pcm(seconds: 12, base: 0.006))
        XCTAssertFalse(level.isTooQuiet, "持续小音量（RMS 0.006 > 0.004）不应误判为几乎没听到")
        XCTAssertGreaterThanOrEqual(level.activeSeconds, RecognizePolicies.silenceMinimumActiveSeconds)
    }

    func testThresholdBoundaryIsInclusiveAfterQuantization() {
        let below = RecognizeSilenceRule.analyze(pcm: pcm(seconds: 12, base: Double(131) / 32767.0))
        let above = RecognizeSilenceRule.analyze(pcm: pcm(seconds: 12, base: Double(132) / 32767.0))
        let threshold = RecognizePolicies.silenceWindowRMSThreshold
        XCTAssertLessThan(Float(Double(131) / 32767.0), threshold)
        XCTAssertGreaterThanOrEqual(Float(Double(132) / 32767.0), threshold)
        XCTAssertTrue(below.isTooQuiet)
        XCTAssertFalse(above.isTooQuiet)
    }

    func testDCOffsetAloneIsTooQuiet() {
        let level = RecognizeSilenceRule.analyze(pcm: dcPCM(seconds: 12, value: 0.3))
        XCTAssertTrue(level.isTooQuiet, "直流偏置不是声音")
        XCTAssertLessThan(level.rms, 0.001)
    }

    func testEmptyOrTooShortPCMIsTooQuiet() {
        XCTAssertTrue(RecognizeSilenceRule.analyze(pcm: Data()).isTooQuiet)
        XCTAssertTrue(RecognizeSilenceRule.analyze(pcm: pcm(seconds: 0.3, base: 0.3)).isTooQuiet)
    }

    func testThreeSecondAudibleIsNotTooQuiet() {
        let level = RecognizeSilenceRule.analyze(pcm: pcm(seconds: 3, base: 0.25))
        XCTAssertFalse(level.isTooQuiet)
        XCTAssertGreaterThanOrEqual(level.rms, RecognizePolicies.silenceWindowRMSThreshold)
    }
}
