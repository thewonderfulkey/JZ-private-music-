import XCTest
import Foundation
@testable import JZCore

/// 识曲静音判据（M7-S1 真机 r3b 修复）：窗口 AC-RMS + 有效时长，而不是「整段单个最响样本 peak」。
/// 2026-12-17 二次真机标定：iPhone 安静环境实测底噪 ~0.0052（旧门槛 0.004 太敏感）→ 门槛改为 0.010（约 -40dBFS）。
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

    /// 2026-12-17 真机 r3b（安静房间）：诊断实测 rms=0.0052、active=11.63s——旧门槛 0.004（-48dBFS）
    /// 在这台 iPhone 上永远判不成「几乎没听到声音」。新门槛下这样的持续底噪必须判太小声。
    func testQuietRoomNoiseFloorIsTooQuiet() {
        let level = RecognizeSilenceRule.analyze(pcm: pcm(seconds: 12, base: 0.0052))
        XCTAssertTrue(level.isTooQuiet)
        XCTAssertLessThan(level.rms, RecognizePolicies.silenceWindowRMSThreshold)
    }

    func testSustainedAudibleLowVolumeIsNotTooQuiet() {
        let level = RecognizeSilenceRule.analyze(pcm: pcm(seconds: 12, base: 0.02))
        XCTAssertFalse(level.isTooQuiet, "持续可听音量（RMS 0.02 > 门槛）不应误判为几乎没听到")
        XCTAssertGreaterThanOrEqual(level.activeSeconds, RecognizePolicies.silenceMinimumActiveSeconds)
    }

    func testThresholdBoundaryIsInclusiveAfterQuantization() {
        let threshold = RecognizePolicies.silenceWindowRMSThreshold
        let steps = Double(threshold) * 32767.0
        let belowAmplitude = Double(Int(steps.rounded(.down))) / 32767.0
        let aboveAmplitude = Double(Int(steps.rounded(.down)) + 1) / 32767.0
        XCTAssertLessThan(Float(belowAmplitude), threshold)
        XCTAssertGreaterThanOrEqual(Float(aboveAmplitude), threshold)
        let below = RecognizeSilenceRule.analyze(pcm: pcm(seconds: 12, base: belowAmplitude))
        let above = RecognizeSilenceRule.analyze(pcm: pcm(seconds: 12, base: aboveAmplitude))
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

    /// 真机 r3b 二次标定画像：安静底噪 0.0052 + 一次 0.02 级瞬态（实测 peak=0.0196）→ 仍是太小声；
    /// 分布把「底噪 + 瞬态」和「持续有声」拉开：中位数低于门槛、最大值被瞬态顶过门槛、有效时长只有 0.2s。
    func testQuietRoomWithOccasionalClickIsTooQuiet() {
        let click = pcm(seconds: 12, base: 0.0052, bursts: [(at: 5.0, seconds: 0.1, amplitude: 0.02)])
        let level = RecognizeSilenceRule.analyze(pcm: click)
        XCTAssertTrue(level.isTooQuiet)
        XCTAssertLessThan(level.activeSeconds, RecognizePolicies.silenceMinimumActiveSeconds)
        XCTAssertLessThan(level.windowRMSMedian, RecognizePolicies.silenceWindowRMSThreshold)
        XCTAssertGreaterThanOrEqual(level.windowRMSMax, RecognizePolicies.silenceWindowRMSThreshold)
    }

    /// 小音量人声（持续 2s、0.02 级）不能被当成「几乎没听到声音」。
    func testTwoSecondLowVolumeSpeechIsNotTooQuiet() {
        let speech = pcm(seconds: 12, base: 0.0005, bursts: [(at: 5.0, seconds: 2.0, amplitude: 0.02)])
        let level = RecognizeSilenceRule.analyze(pcm: speech)
        XCTAssertFalse(level.isTooQuiet, "持续 2s 的 0.02 级人声应算听到声音")
        XCTAssertGreaterThanOrEqual(level.activeSeconds, 2.0 - 1e-6)
    }

    /// 标定分布：安静底噪下 wmed/wmax 都在门槛下、旧线 0.004 计满 11s；持续可听音下三档都计满 11s。
    /// （12s 采集裁掉首尾各 0.5s → 11s 参与统计。）
    func testCalibrationDistributionSeparatesNoiseFloorFromAudible() {
        XCTAssertEqual(RecognizePolicies.silenceCalibrationThresholds, [0.004, 0.010, 0.020])
        let noise = RecognizeSilenceRule.analyze(pcm: pcm(seconds: 12, base: 0.0052))
        XCTAssertEqual(noise.windowRMSMedian, 0.0052, accuracy: 0.0002)
        XCTAssertEqual(noise.windowRMSMax, 0.0052, accuracy: 0.0002)
        XCTAssertEqual(noise.calibrationActiveSeconds.count, 3)
        XCTAssertEqual(noise.calibrationActiveSeconds[0], 11.0, accuracy: 1e-6, "旧线 0.004 下底噪全算有效（真机 active≈11.6）")
        XCTAssertEqual(noise.calibrationActiveSeconds[1], 0, accuracy: 1e-6, "新线 0.010 下底噪不算有效")
        XCTAssertEqual(noise.calibrationActiveSeconds[2], 0, accuracy: 1e-6)

        let audible = RecognizeSilenceRule.analyze(pcm: pcm(seconds: 12, base: 0.25))
        XCTAssertEqual(audible.windowRMSMedian, 0.25, accuracy: 0.001)
        XCTAssertEqual(audible.windowRMSMax, 0.25, accuracy: 0.001)
        for seconds in audible.calibrationActiveSeconds {
            XCTAssertEqual(seconds, 11.0, accuracy: 1e-6, "持续可听音三档都应计满 11s")
        }
    }

    /// 诊断行字段固定且自描述：`peak/rms/active/wmed/wmax/act0.004/act0.010/act0.020`（真机标定按名字读数）。
    func testDiagnosticFieldsExposeCalibrationNumbers() {
        let level = RecognizeSilenceRule.analyze(pcm: pcm(seconds: 12, base: 0.0052))
        let fields = level.diagnosticFields(peak: 0.0196)
        XCTAssertTrue(
            fields.hasPrefix("peak=0.0196,rms=0.0052,active=0.00,wmed=0.0052,wmax=0.0052,act0.004=11.00,act0.010=0.00,act0.020=0.00"),
            "实际：\(fields)")
        let empty = RecognizeSilenceRule.analyze(pcm: Data()).diagnosticFields(peak: 0)
        XCTAssertTrue(empty.contains("act0.004=0.00") && empty.contains("act0.010=0.00")
                        && empty.contains("act0.020=0.00"),
                      "空采集也要带齐探针字段：\(empty)")
    }
}
