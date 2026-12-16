import Foundation

/// 识曲舞台动效的纯函数与常量（旧版 `RecognizeMotion` 移植；无状态、无设备依赖，UI 只读）。
/// 放 `Policies/` 路径：动效时长/尺寸常量按 G01 集中在此（NFR-ARCH-007）。
/// 所有时间单位为秒；`scanRotation` 返回周期相位 0…1（不是弧度，旋转角 = 相位 * 2π）。
public enum RecognizeMotion {
    // MARK: 尺寸（pt）

    public static let coreDiameter: Double = 136
    public static let haloDiameter: Double = 160
    public static let countdownDiameter: Double = 204
    public static let stageHeight: Double = 236

    // MARK: 涟漪

    public static let rippleCount = 3
    public static let rippleCycle: Double = 1.5
    public static let rippleStagger: Double = 0.42
    public static let rippleMaxScale: Double = 1.55
    public static let rippleStroke: Double = 2
    public static let ripplePeakOpacity: Double = 0.32

    // MARK: 电平条

    public static let barCount = 24
    public static let barBaseLength: Double = 3
    public static let barMaxLength: Double = 15
    public static let barRadius: Double = 80
    public static let barWidth: Double = 3
    public static let barPeakOpacity: Double = 0.75

    // MARK: 辨认雷达

    public static let scanCycle: Double = 1.1
    public static let scanSpan: Double = 0.18

    // MARK: 成功脉冲 / 失败抖动

    public static let burstCycle: Double = 0.55
    public static let burstMaxScale: Double = 1.55
    public static let shakeDuration: Double = 0.36
    public static let shakeAmplitude: Double = 6

    // MARK: Reduce Motion 退化

    public static let reduceFade: Double = 0.15

    // MARK: 纯函数（非法/非有限输入一律安全）

    public static func clamp01(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }

    /// 第 `index` 圈涟漪的进度（0…1）；`elapsed`/`index` 非法返回 0。
    public static func rippleProgress(elapsed: Double, index: Int) -> Double {
        guard elapsed.isFinite, index >= 0 else { return 0 }
        let cycle = max(rippleCycle, 0.001)
        var t = elapsed - Double(index) * rippleStagger
        t = t.truncatingRemainder(dividingBy: cycle)
        if t < 0 { t += cycle }
        return clamp01(t / cycle)
    }

    public static func rippleScale(progress: Double) -> Double {
        let p = clamp01(progress)
        return 1 + (rippleMaxScale - 1) * p
    }

    public static func rippleOpacity(progress: Double) -> Double {
        ripplePeakOpacity * (1 - clamp01(progress))
    }

    /// 第 `index` 根电平条长度：基础长 + 最大增量 * 电平 * 摆动系数。
    public static func barLength(index: Int, level: Double, elapsed: Double) -> Double {
        let l = clamp01(level)
        let safeElapsed = elapsed.isFinite ? elapsed : 0
        let safeIndex = Double(max(index, 0))
        let phase = safeIndex * 0.73 + safeElapsed * 2.3
        let wobble = 0.55 + 0.45 * abs(sin(phase))
        let span = max(barMaxLength - barBaseLength, 0)
        return barBaseLength + span * l * wobble
    }

    public static func barOpacity(level: Double) -> Double {
        barPeakOpacity * (0.45 + 0.55 * clamp01(level))
    }

    /// 倒计时环进度（旧版签名：按剩余秒数）：`remaining == total` → 0，`remaining == 0` → 1。
    public static func countdownProgress(remaining: Double, total: Double) -> Double {
        guard total > 0, remaining.isFinite else { return 0 }
        return clamp01(1 - remaining / total)
    }

    /// 已听秒数版本：`elapsed == 0` → 0，`elapsed >= total` → 1。
    public static func countdownProgress(elapsed: Double, total: Double) -> Double {
        guard total > 0, elapsed.isFinite else { return 0 }
        return clamp01(elapsed / total)
    }

    /// 辨认雷达扫描相位 0…1（一个 `scanCycle` 走完一圈；角度 = 相位 * 2π）。
    public static func scanRotation(elapsed: Double) -> Double {
        guard elapsed.isFinite else { return 0 }
        let cycle = max(scanCycle, 0.001)
        var t = elapsed.truncatingRemainder(dividingBy: cycle)
        if t < 0 { t += cycle }
        return clamp01(t / cycle)
    }

    public static func burstScale(elapsed: Double) -> Double {
        let p = clamp01(elapsed / max(burstCycle, 0.001))
        let eased = 1 - pow(1 - p, 3)
        return 1 + (burstMaxScale - 1) * eased
    }

    public static func burstOpacity(elapsed: Double) -> Double {
        let p = clamp01(elapsed / max(burstCycle, 0.001))
        return 0.55 * (1 - p)
    }

    public static func shakeOffset(elapsed: Double) -> Double {
        let p = clamp01(elapsed / max(shakeDuration, 0.001))
        guard p < 1 else { return 0 }
        let envelope = 1 - p
        return shakeAmplitude * envelope * sin(p * .pi * 3)
    }

    /// 电平平滑（旧版：`prev * 0.55 + clamp01(rms * 5.5) * 0.45`；系数在 `RecognizePolicies`）。
    public static func smoothedLevel(previous: Double, rms: Double) -> Double {
        let boosted = clamp01(rms * RecognizePolicies.levelGain)
        let smoothing = RecognizePolicies.levelSmoothing
        return clamp01(clamp01(previous) * (1 - smoothing) + boosted * smoothing)
    }
}
