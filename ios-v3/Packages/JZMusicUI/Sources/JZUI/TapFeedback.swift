import SwiftUI
import JZCore

/// 全局点击亮带（唯一实现）：收藏/列表行与所有 `.jzPress` 按钮/卡片共用。
///
/// 旧版 `TapFlashBand` 口径（`PressTiming`）：
/// - 松手后从 52% 宽从中间向两边铺到 100%（0.16s），18% 主文字色，停 0.20s 后 0.17s 淡出；
/// - Reduce Motion：不扫宽，直接 18% 整块淡入再淡出。
/// - 视图本身不持有时序状态；调用方（`JZRowShell` / `JZPressSurface`）用同一组常量驱动。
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

/// 按钮亮带形状策略（M8-10 复核）：矮控件（胶囊/圆形图标/范围胶囊）用 Capsule 裁切，
/// 高控件（发现卡片等）用 Radius.card 圆角；避免固定 12pt 圆角在胶囊四角溢出。
public enum JZPressShapePolicy {
    public static let capsuleMaxHeight: CGFloat = 52
}

/// 一次点击亮带的驱动状态（`JZPressSurface` 使用）：开始/取消/收尾都走同一套时序。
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
