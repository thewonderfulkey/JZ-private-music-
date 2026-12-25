import Foundation

/// 歌曲行扩散亮带时间线（唯一实现；与 `PressTiming` 同一组常量）。
///
/// - 非 Reduce Motion：`0 → washExpand` 把亮带从 52% 宽 ease-in-out 铺到 100%；
///   同时 `0 → washAlphaIn` 把 alpha 从 0.10 升到 0.18；停到 `washSettled`；
///   再在 `tapFade` 内淡出到 0；
/// - Reduce Motion：不铺宽，整块 0.18 常显 `reduceMotionHold`，再在 `tapFade` 内淡出。
///
/// 采样只依赖已过时间（由 `JZTapFlashDriver` 按 16ms 节拍逐帧写入状态）。
/// 不用 SwiftUI `withAnimation` 驱动：M8-11 真机录屏逐帧确认 `List` 行内 `withAnimation`
/// 不会让 `scaleEffect` 铺宽（收藏页是 ScrollView 才正常），只剩整行「闪一下」。
public enum TapFlashTimeline {
    /// Reduce Motion 的整块常显时长（旧行壳 0.19s；与扫宽结束后的停留接近）。
    public static let reduceMotionHold: Double = 0.19
    public static let reducedTotalDuration: Double = reduceMotionHold + PressTiming.tapFade
    public static let totalDuration: Double = PressTiming.washSettled + PressTiming.tapFade

    public static func totalDuration(reduceMotion: Bool) -> Double {
        reduceMotion ? reducedTotalDuration : totalDuration
    }

    /// 返回该时刻的亮带宽度比例（progress）与不透明度（alpha）。
    /// 时间线之前保持起始宽度且透明；结束后为铺满但透明（不可见）。
    public static func sample(elapsed: Double, reduceMotion: Bool) -> (progress: Double, alpha: Double) {
        guard elapsed.isFinite, elapsed > 0 else {
            return reduceMotion ? (1, 0) : (PressTiming.washStartWidth, 0)
        }
        if reduceMotion {
            let fade = min(max((elapsed - reduceMotionHold) / PressTiming.tapFade, 0), 1)
            let alpha = elapsed < reduceMotionHold
                ? PressTiming.washAlphaTap
                : PressTiming.washAlphaTap * (1 - easeOut(fade))
            return (1, max(0, alpha))
        }
        let expand = min(elapsed / PressTiming.washExpand, 1)
        let progress = min(
            PressTiming.washStartWidth
                + (1 - PressTiming.washStartWidth) * easeInOut(expand),
            1
        )
        let alpha: Double
        if elapsed < PressTiming.washAlphaIn {
            let rise = elapsed / PressTiming.washAlphaIn
            alpha = PressTiming.washAlphaIn
                + (PressTiming.washAlphaTap - PressTiming.washAlphaIn) * easeOut(rise)
        } else if elapsed < PressTiming.washSettled {
            alpha = PressTiming.washAlphaTap
        } else {
            let fade = min((elapsed - PressTiming.washSettled) / PressTiming.tapFade, 1)
            alpha = PressTiming.washAlphaTap * (1 - easeOut(fade))
        }
        return (progress, max(0, alpha))
    }

    private static func easeInOut(_ t: Double) -> Double {
        let x = min(max(t, 0), 1)
        return x * x * (3 - 2 * x)
    }

    private static func easeOut(_ t: Double) -> Double {
        let x = min(max(t, 0), 1)
        let inv = 1 - x
        return 1 - inv * inv * inv
    }
}
