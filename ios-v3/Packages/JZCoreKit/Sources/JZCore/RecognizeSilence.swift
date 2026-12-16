import Foundation

/// 一次采集的响度画像（FR-REC-009「几乎没听到声音」；只读内存 PCM，不写盘）。
public struct RecognizeCaptureLevel: Equatable, Sendable {
    /// 去掉首尾瞬态后的整段 AC-RMS（0…1，满量程）。
    public let rms: Float
    /// 达到有效窗门槛的累计时长（秒）。
    public let activeSeconds: TimeInterval
    /// 是否判「几乎没听到声音」。
    public let isTooQuiet: Bool

    public init(rms: Float, activeSeconds: TimeInterval, isTooQuiet: Bool) {
        self.rms = rms
        self.activeSeconds = activeSeconds
        self.isTooQuiet = isTooQuiet
    }
}

/// 静音判据（替代旧的「整段单个最响样本 peak < 0.008」）。
///
/// - 按 `silenceWindowSeconds` 切窗，先裁掉首尾 `silenceEdgeTrimSeconds`（引擎启停/触碰的瞬态）；
/// - 每窗去掉直流分量后算 AC-RMS，≥ `silenceWindowRMSThreshold`（约 -48dBFS）记为有效窗；
/// - 有效窗累计时长不足 `silenceMinimumActiveSeconds` → 太小声。
///
/// 单个 click/瞬态最多落到一两个窗（首尾的还会被裁掉），不会再把近乎无声的采集送去通道；
/// 正常外放/小音量人声是持续信号，有效时长远高于门槛。门槛都来自 `RecognizePolicies`（G01）。
public enum RecognizeSilenceRule {
    public static func analyze(pcm: Data) -> RecognizeCaptureLevel {
        let sampleCount = pcm.count / 2
        guard sampleCount > 0 else {
            return RecognizeCaptureLevel(rms: 0, activeSeconds: 0, isTooQuiet: true)
        }
        let rate = RecognizePolicies.sampleRate
        let windowSamples = max(1, Int(RecognizePolicies.silenceWindowSeconds * Double(rate)))
        let trimSamples = max(0, Int(RecognizePolicies.silenceEdgeTrimSeconds * Double(rate)))
        let trimmed = sampleCount > trimSamples * 2 + windowSamples
        let start = trimmed ? trimSamples : 0
        let end = trimmed ? sampleCount - trimSamples : sampleCount
        let windowSeconds = Double(windowSamples) / Double(rate)
        let threshold = RecognizePolicies.silenceWindowRMSThreshold

        var activeWindows = 0
        var activeSeconds = 0.0
        var windows = 0
        var overallSum = 0.0
        var overallSumSq = 0.0
        var overallCount = 0
        var windowSum = 0.0
        var windowSumSq = 0.0
        var windowCount = 0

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
                    if windowIsActive(sum: windowSum, sumSq: windowSumSq, count: windowCount,
                                      threshold: threshold) {
                        activeWindows += 1
                        activeSeconds += windowSeconds
                    }
                    windows += 1
                    windowSum = 0
                    windowSumSq = 0
                    windowCount = 0
                }
            }
            // 末尾不足一窗的尾巴也按实际时长算，不吞掉最后一点声音。
            if windowCount > 0 {
                if windowIsActive(sum: windowSum, sumSq: windowSumSq, count: windowCount,
                                  threshold: threshold) {
                    activeWindows += 1
                    activeSeconds += Double(windowCount) / Double(rate)
                }
                windows += 1
            }
        }

        let mean = overallCount > 0 ? overallSum / Double(overallCount) : 0
        let variance = overallCount > 0 ? overallSumSq / Double(overallCount) - mean * mean : 0
        let rms = Float(variance > 0 ? variance.squareRoot() : 0)
        let minimumActiveWindows = max(
            1, Int((RecognizePolicies.silenceMinimumActiveSeconds
                    / RecognizePolicies.silenceWindowSeconds).rounded(.up)))
        let tooQuiet = windows == 0 || activeWindows < minimumActiveWindows
        return RecognizeCaptureLevel(rms: rms, activeSeconds: activeSeconds, isTooQuiet: tooQuiet)
    }

    private static func windowIsActive(sum: Double, sumSq: Double, count: Int, threshold: Float) -> Bool {
        guard count > 0 else { return false }
        let mean = sum / Double(count)
        let variance = sumSq / Double(count) - mean * mean
        guard variance > 0 else { return false }
        return Float(variance.squareRoot()) >= threshold
    }
}
