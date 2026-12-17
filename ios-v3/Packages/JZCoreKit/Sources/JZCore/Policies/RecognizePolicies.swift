import Foundation

/// 识曲全部阈值 / 上限 / 秒数（NFR-ARCH-007：只在这里出现一次；G01 只允许 Policy 路径写数字）。
public enum RecognizePolicies {
    // MARK: 聆听时长（FR-REC-001 / FR-SET-005）

    public static let secondsChoices = SettingsPolicies.recognizeSecondsChoices
    public static let defaultSeconds = 12

    /// 只接受 12 / 15 / 20；其它值回默认 12（设置与引擎共用同一归一化）。
    public static func normalizedSeconds(_ raw: Int) -> Int {
        secondsChoices.contains(raw) ? raw : defaultSeconds
    }

    // MARK: 双通道时序（FR-REC-003）

    /// 早问第 6 秒只问酷狗；命中即提前收工。
    public static let earlyAskSeconds = 6

    // MARK: 结果闸与版本（FR-REC-004/005/007/008；D-01 / D-04）

    public static let durationTolerance = DurationTolerance.recognizePrimary
    public static let candidateLimit = 5
    public static let candidateSearchLimit = 20
    public static let titleSearchLimit = 30
    public static let otherVersionsLimit = 10

    /// 片段判定：绝对时长 < 90s，或比同歌参照短 40s。
    public static let clipAbsoluteSeconds: TimeInterval = 90
    public static let clipVsReferenceSeconds: TimeInterval = 40
    /// 同歌参照时长的分桶（秒）。
    public static let recordingBucketSeconds: TimeInterval = 5

    // MARK: 采集与指纹（FR-REC-002/009；NFR-PRIV-002）

    public static let sampleRate = 8_000
    public static let fingerprintWindowSeconds = 12
    public static let minimumCaptureSeconds = 1
    public static let minimumCaptureBytes = sampleRate * 2 * minimumCaptureSeconds
    public static let minimumNeteaseCaptureSeconds = 11
    public static let minimumNeteaseCaptureBytes = sampleRate * 2 * minimumNeteaseCaptureSeconds

    /// 静音判定（FR-REC-009；`RecognizeSilenceRule` 用）：不用「整段单个最响样本」——
    /// 窗 200ms、首尾各裁 0.5s 后按窗算 AC-RMS（去直流）；窗 RMS ≥ 0.010（约 -40dBFS）记有效；
    /// 有效累计不足 1s → 「几乎没听到声音」。单个 click 只占一两个窗，不会再把静音送去通道。
    /// 2026-12-17 真机二次标定：iPhone 安静房间实测底噪 rms≈0.0052（约 -45.7dBFS），旧线 0.004
    /// （-48dBFS，旧安卓线）低于底噪 → 调到 0.010（-40dBFS）；实测数字见 checklist §8.7。
    public static let silenceWindowSeconds: TimeInterval = 0.2
    public static let silenceEdgeTrimSeconds: TimeInterval = 0.5
    public static let silenceWindowRMSThreshold: Float = 0.010
    public static let silenceMinimumActiveSeconds: TimeInterval = 1
    /// 诊断标定探针门槛（只给 `recognize.capture*` 诊断行算「各门槛下的有效秒数」，不参与判定）：
    /// 旧线 0.004 / 当前 0.010 / 候选 0.020；下次真机标定直接看实测落在哪两档之间。
    public static let silenceCalibrationThresholds: [Float] = [0.004, 0.010, 0.020]
    /// 电平映射：`clamp01(rms * levelGain)`，再按 `levelSmoothing` 做一阶平滑。
    public static let levelGain = 5.5
    public static let levelSmoothing = 0.45

    // MARK: 拍子与平台超时（ticker / 指纹桥；适配器直接用这些名字，G01 不许在 Policy 外写秒数）

    public static let tickSeconds = 1
    public static let tickInterval = Duration.seconds(1)
    public static let fingerprintReadyTimeout = Duration.seconds(6)
    public static let fingerprintEncodeTimeout = Duration.seconds(15)
}
