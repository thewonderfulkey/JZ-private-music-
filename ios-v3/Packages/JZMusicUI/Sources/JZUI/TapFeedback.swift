import SwiftUI
import JZCore

/// 歌曲行点击亮带（唯一实现）：仅由 `SongRow` 的 `JZRowShell(feedback: .diffuse)` 使用。
///
/// 旧版 `TapFlashBand` 口径（`PressTiming` / `TapFlashTimeline`）：
/// - 松手后从 52% 宽从中间向两边铺到 100%（0.16s），18% 主文字色，停 0.20s 后 0.17s 淡出；
/// - Reduce Motion：不扫宽，直接 18% 整块淡入再淡出；
/// - **按真实时间逐帧驱动**（`JZTapFlashDriver`），不依赖 SwiftUI 隐式动画事务：
///   M8-11 真机逐帧确认 `List` 行内 `withAnimation` 不驱动 `scaleEffect`，只会瞬间闪成整行；
/// - 普通按钮/卡片/非歌曲行只走 `JZPressButtonStyle` 的缩放+压暗，不套用本亮带。
@MainActor
public struct JZTapFlashBand: View {
    /// 每次点击递增（0 = 尚未点击）；变化即重新播放整段扩散动画。
    public let trigger: Int
    public let reduceMotion: Bool
    @State private var progress: CGFloat = 0
    @State private var alpha: Double = 0
    @State private var playedTrigger = 0

    public init(trigger: Int, reduceMotion: Bool) {
        self.trigger = trigger
        self.reduceMotion = reduceMotion
    }

    public var body: some View {
        Rectangle()
            .fill(Palette.primaryText)
            .scaleEffect(x: max(progress, 0.001), y: 1, anchor: .center)
            .opacity(alpha)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: trigger) {
                guard trigger > 0, trigger != playedTrigger else { return }
                playedTrigger = trigger
                await JZTapFlashDriver.drive(reduceMotion: reduceMotion,
                                             setProgress: { progress = CGFloat($0) },
                                             setAlpha: { alpha = $0 })
            }
    }
}

/// 亮带时序驱动（唯一实现）：按 16ms 节拍把 `TapFlashTimeline` 的采样写入视图状态。
/// 只依赖状态更新与渲染，不依赖任何容器的隐式动画事务（List / ScrollView 表现一致）。
@MainActor
enum JZTapFlashDriver {
    static let tickNanoseconds: UInt64 = 16_000_000

    static func drive(reduceMotion: Bool,
                      setProgress: @escaping @MainActor (Double) -> Void,
                      setAlpha: @escaping @MainActor (Double) -> Void) async {
        let clock = ContinuousClock()
        let start = clock.now
        let total = TapFlashTimeline.totalDuration(reduceMotion: reduceMotion)
        while !Task.isCancelled {
            let elapsed = seconds(start.duration(to: clock.now))
            let sample = TapFlashTimeline.sample(elapsed: elapsed, reduceMotion: reduceMotion)
            setProgress(sample.progress)
            setAlpha(sample.alpha)
            if elapsed >= total { break }
            try? await Task.sleep(nanoseconds: tickNanoseconds)
        }
    }

    private static func seconds(_ duration: Duration) -> Double {
        let components = duration.components
        return Double(components.seconds) + Double(components.attoseconds) / 1e18
    }
}
