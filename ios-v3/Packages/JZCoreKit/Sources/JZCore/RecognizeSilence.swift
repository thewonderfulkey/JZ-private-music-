import Foundation

/// 一次采集的响度画像（FR-REC-009「几乎没听到声音」；只读内存 PCM，不写盘）。
public struct RecognizeCaptureLevel: Equatable, Sendable {
    /// 去掉首尾瞬态后的整段 AC-RMS（0…1，满量程）。
    public let rms: Float
    /// 达到有效窗门槛的累计时长（秒）。
    public let activeSeconds: TimeInterval
    /// 是否判「几乎没听到声音」。
    public let isTooQuiet: Bool
    /// 各窗 AC-RMS 的中位数 / 最大值（只给诊断标定用，不参与判定：底噪看中位数，瞬态看最大值）。
    public let windowRMSMedian: Float
    public let windowRMSMax: Float
    /// 各 `RecognizePolicies.silenceCalibrationThresholds` 下的有效秒数（同序；只给诊断标定用）。
    public let calibrationActiveSeconds: [TimeInterval]

    public init(rms: Float, activeSeconds: TimeInterval, isTooQuiet: Bool,
                windowRMSMedian: Float = 0, windowRMSMax: Float = 0,
                calibrationActiveSeconds: [TimeInterval] = []) {
        self.rms = rms
        self.activeSeconds = activeSeconds
        self.isTooQuiet = isTooQuiet
        self.windowRMSMedian = windowRMSMedian
        self.windowRMSMax = windowRMSMax
        self.calibrationActiveSeconds = calibrationActiveSeconds
    }

    /// 诊断行字段（`recognize.capture:` / `recognize.capture.early:` 共用；只进内存 ring，不落盘）：
    /// `peak=…,rms=…,active=…,wmed=…,wmax=…,act0.004=…,act0.010=…,act0.020=…`。
    /// `active` 是当前判定门槛下的有效秒数；`act<门槛>` 是各标定探针门槛下的有效秒数（字段名自带门槛，
    /// 探针表改了字段名跟着变）。真机标定直接读这一行，不再靠猜。
    public func diagnosticFields(peak: Float) -> String {
        var fields = [
            String(format: "peak=%.4f", peak),
            String(format: "rms=%.4f", rms),
            String(format: "active=%.2f", activeSeconds),
            String(format: "wmed=%.4f", windowRMSMedian),
            String(format: "wmax=%.4f", windowRMSMax),
        ]
        for (index, threshold) in RecognizePolicies.silenceCalibrationThresholds.enumerated()
        where index < calibrationActiveSeconds.count {
            fields.append(String(format: "act%.3f=%.2f", threshold, calibrationActiveSeconds[index]))
        }
        return fields.joined(separator: ",")
    }
}

/// 静音判据（替代旧的「整段单个最响样本 peak < 0.008」）。
///
/// - 按 `silenceWindowSeconds` 切窗，先裁掉首尾 `silenceEdgeTrimSeconds`（引擎启停/触碰的瞬态）；
/// - 每窗去掉直流分量后算 AC-RMS，≥ `silenceWindowRMSThreshold`（0.010，约 -40dBFS）记为有效窗；
/// - 有效窗累计时长（按样本数算，不用窗数凑）不足 `silenceMinimumActiveSeconds` → 太小声。
///
/// 单个 click/瞬态最多落到一两个窗（首尾的还会被裁掉），不会再把近乎无声的采集送去通道；
/// 正常外放/小音量人声是持续信号，有效时长远高于门槛。门槛都来自 `RecognizePolicies`（G01）。
/// 窗口 RMS 的中位数/最大值与各探针门槛下的有效秒数只进诊断行（真机标定用），不参与判定。
public enum RecognizeSilenceRule {
    public static func analyze(pcm: Data) -> RecognizeCaptureLevel {
        let sampleCount = pcm.count / 2
        guard sampleCount > 0 else {
            return RecognizeCaptureLevel(
                rms: 0, activeSeconds: 0, isTooQuiet: true,
                windowRMSMedian: 0, windowRMSMax: 0,
                calibrationActiveSeconds: Array(repeating: 0,
                                                count: RecognizePolicies.silenceCalibrationThresholds.count))
        }
        let rate = RecognizePolicies.sampleRate
        let windowSamples = max(1, Int(RecognizePolicies.silenceWindowSeconds * Double(rate)))
        let trimSamples = max(0, Int(RecognizePolicies.silenceEdgeTrimSeconds * Double(rate)))
        let trimmed = sampleCount > trimSamples * 2 + windowSamples
        let start = trimmed ? trimSamples : 0
        let end = trimmed ? sampleCount - trimSamples : sampleCount

        var windowRMSValues: [Float] = []
        var windowSampleCounts: [Int] = []
        var overallSum = 0.0
        var overallSumSq = 0.0
        var overallCount = 0
        var windowSum = 0.0
        var windowSumSq = 0.0
        var windowCount = 0

        func appendWindow() {
            guard windowCount > 0 else { return }
            windowRMSValues.append(acRMS(sum: windowSum, sumSq: windowSumSq, count: windowCount))
            windowSampleCounts.append(windowCount)
            windowSum = 0
            windowSumSq = 0
            windowCount = 0
        }

        pcm.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            for index in start..<end {
                let rawSample = raw.loadUnaligned(fromByteOffset: index * 2, as: Int16.self)
                let value = Double(Int16(littleEndian: rawSample)) / 32768.0
                overallSum += value
                overallSumSq += value * value
                overallCount += 1
                windowSum += value
                windowSumSq += value * value
                windowCount += 1
                if windowCount == windowSamples {
                    appendWindow()
                }
            }
            // 末尾不足一窗的尾巴也按实际时长算，不吞掉最后一点声音。
            appendWindow()
        }

        func activeDuration(at threshold: Float) -> TimeInterval {
            var samples = 0
            for index in windowRMSValues.indices where windowRMSValues[index] >= threshold {
                samples += windowSampleCounts[index]
            }
            return Double(samples) / Double(rate)
        }

        let activeSeconds = activeDuration(at: RecognizePolicies.silenceWindowRMSThreshold)
        let calibration = RecognizePolicies.silenceCalibrationThresholds.map { activeDuration(at: $0) }
        let sorted = windowRMSValues.sorted()
        let median: Float
        if sorted.isEmpty {
            median = 0
        } else if sorted.count.isMultiple(of: 2) {
            median = (sorted[sorted.count / 2 - 1] + sorted[sorted.count / 2]) / 2
        } else {
            median = sorted[sorted.count / 2]
        }
        let tooQuiet = activeSeconds < RecognizePolicies.silenceMinimumActiveSeconds
        return RecognizeCaptureLevel(
            rms: acRMS(sum: overallSum, sumSq: overallSumSq, count: overallCount),
            activeSeconds: activeSeconds, isTooQuiet: tooQuiet,
            windowRMSMedian: median, windowRMSMax: sorted.last ?? 0,
            calibrationActiveSeconds: calibration)
    }

    /// 一窗的去直流 AC-RMS；常数/直流窗（方差 ≤ 0）算 0。
    private static func acRMS(sum: Double, sumSq: Double, count: Int) -> Float {
        guard count > 0 else { return 0 }
        let mean = sum / Double(count)
        let variance = sumSq / Double(count) - mean * mean
        guard variance > 0 else { return 0 }
        return Float(variance.squareRoot())
    }
}
