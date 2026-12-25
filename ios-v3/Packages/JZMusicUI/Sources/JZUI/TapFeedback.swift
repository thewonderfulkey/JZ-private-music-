import SwiftUI
import JZCore

/// 歌曲行点击亮带（唯一实现）：仅由 `SongRow` 的 `JZRowShell(feedback: .diffuse)` 使用。
///
/// 旧版 `TapFlashBand` 口径（`PressTiming`）：
/// - 松手后从 52% 宽从中间向两边铺到 100%（0.16s），18% 主文字色，停 0.20s 后 0.17s 淡出；
/// - Reduce Motion：不扫宽，直接 18% 整块淡入再淡出。
/// - 视图本身不持有时序状态；调用方（`JZRowShell`）用同一组常量驱动。
/// - 普通按钮/卡片/非歌曲行只走 `JZPressButtonStyle` 的缩放+压暗，不套用本亮带。
public struct JZTapFlashBand: View {
    public var progress: CGFloat
    public var alpha: Double

    public init(progress: CGFloat, alpha: Double) {
        self.progress = progress
        self.alpha = alpha
    }

    public var body: some View {
        Rectangle()
            .fill(Palette.primaryText)
            .scaleEffect(x: max(progress, 0.001), y: 1, anchor: .center)
            .opacity(alpha)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// 一次点击亮带的驱动状态（`JZRowShell` 的歌曲行扩散反馈使用）：开始/取消/收尾都走同一套时序。
@MainActor
struct JZTapFlashDriver {
    static func begin(reduceMotion: Bool,
                      setProgress: (CGFloat) -> Void,
                      setAlpha: (Double) -> Void) {
        if reduceMotion {
            var reset = Transaction()
            reset.disablesAnimations = true
            withTransaction(reset) {
                setProgress(1)
                setAlpha(PressTiming.washAlphaTap)
            }
            return
        }
        var reset = Transaction()
        reset.disablesAnimations = true
        withTransaction(reset) {
            setProgress(CGFloat(PressTiming.washStartWidth))
            setAlpha(PressTiming.washAlphaIn)
        }
        withAnimation(.easeInOut(duration: PressTiming.washExpand)) {
            setProgress(1)
        }
        withAnimation(.easeOut(duration: PressTiming.washAlphaIn)) {
            setAlpha(PressTiming.washAlphaTap)
        }
    }

    static func fadeOut(setAlpha: (Double) -> Void) {
        withAnimation(.easeOut(duration: PressTiming.tapFade)) { setAlpha(0) }
    }

    /// Reduce Motion 的停留时长（旧行壳 0.19s；与扫宽结束后的停留接近）。
    static let reduceMotionHold: UInt64 = 190_000_000
}
