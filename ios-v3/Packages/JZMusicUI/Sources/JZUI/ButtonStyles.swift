import SwiftUI
import JZCore

// MARK: - 旧版全局按压反馈（P8-A）：scale 0.95 / dim 0.78，最短可见 0.16s；按下/松手 spring

public struct JZPressButtonStyle: ButtonStyle {
    public var scale: Double
    public var dim: Double

    public init(scale: Double = PressTiming.pressScale, dim: Double = PressTiming.pressDim) {
        self.scale = scale
        self.dim = dim
    }

    public func makeBody(configuration: Configuration) -> some View {
        JZPressSurface(isPressed: configuration.isPressed, scale: CGFloat(scale), dim: dim) {
            configuration.label
        }
    }
}

public extension ButtonStyle where Self == JZPressButtonStyle {
    /// 普通按钮/卡片/图标按钮：缩放 0.95 + 压暗 0.78。
    static var jzPress: JZPressButtonStyle { JZPressButtonStyle() }
}

private struct JZPressSurface<Content: View>: View {
    let isPressed: Bool
    let scale: CGFloat
    let dim: Double
    @ViewBuilder let content: Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var pressedAt = Date()
    @State private var releaseTask: Task<Void, Never>?
    @State private var flashTask: Task<Void, Never>?
    @State private var flashProgress: CGFloat = 0
    @State private var flashAlpha: Double = 0
    @State private var measuredHeight: CGFloat = 0

    init(isPressed: Bool, scale: CGFloat, dim: Double, @ViewBuilder content: () -> Content) {
        self.isPressed = isPressed
        self.scale = scale
        self.dim = dim
        self.content = content()
    }

    var body: some View {
        content
            // 从背景读取控件尺寸，亮带本身用普通 overlay 贴合同一 bounds；
            // 不在 overlay 里放 GeometryReader（那会改变按钮命中/无障碍快照范围）。
            .background {
                GeometryReader { geo in
                    Color.clear
                        .onAppear { updateMeasuredHeight(geo.size.height) }
                        .onChange(of: geo.size.height) { _, height in
                            updateMeasuredHeight(height)
                        }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            // 所有按钮/卡片共用收藏行同款亮带（52%→100%、0.16s、18%、停 0.20s 淡出 0.17s）。
            // 不复制标签内容；按控件高度自动选胶囊/卡片圆角：
            // 32–52pt 的胶囊/圆形图标按钮用 Capsule，较高卡片用 Radius.card 圆角。
            .overlay {
                JZTapFlashBand(progress: flashProgress, alpha: flashAlpha)
                    .clipShape(overlayShape(height: measuredHeight))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .scaleEffect(!reduceMotion && shown ? scale : 1)
            .opacity(shown ? (reduceMotion ? min(dim, 0.7) : dim) : 1)
            .onAppear {
                if isPressed {
                    pressedAt = Date()
                    shown = true
                }
            }
            .onChange(of: isPressed) { old, pressed in
                releaseTask?.cancel()
                if pressed {
                    pressedAt = Date()
                    withAnimation(.spring(response: MotionPolicies.pressDownResponse,
                                          dampingFraction: MotionPolicies.pressDownDamping)) {
                        shown = true
                    }
                } else {
                    if old { triggerFlash() }
                    let elapsed = Date().timeIntervalSince(pressedAt)
                    let remain = PressTiming.holdAfterRelease(elapsed: elapsed)
                    releaseTask = Task { @MainActor in
                        if remain > 0 {
                            try? await Task.sleep(nanoseconds: UInt64(remain * 1_000_000_000))
                        }
                        guard !Task.isCancelled else { return }
                        withAnimation(.spring(response: MotionPolicies.pressUpResponse,
                                              dampingFraction: MotionPolicies.pressUpDamping)) {
                            shown = false
                        }
                    }
                }
            }
    }

    private func updateMeasuredHeight(_ height: CGFloat) {
        if measuredHeight != height { measuredHeight = height }
    }

    /// 控件形状（唯一判定）：矮控件=胶囊/圆形（Capsule 对等宽高即圆），高卡片=12pt 圆角。
    private func overlayShape(height: CGFloat) -> AnyShape {
        if height <= JZPressShapePolicy.capsuleMaxHeight {
            return AnyShape(Capsule())
        }
        return AnyShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    /// 与收藏行同款：松手后亮带 52%→100%、停 0.20s、淡出 0.17s；Reduce Motion 只淡入淡出。
    private func triggerFlash() {
        flashTask?.cancel()
        JZTapFlashDriver.begin(reduceMotion: reduceMotion,
                               setProgress: { flashProgress = $0 },
                               setAlpha: { flashAlpha = $0 })
        let hold: UInt64 = reduceMotion
            ? JZTapFlashDriver.reduceMotionHold
            : UInt64(PressTiming.washSettled * 1_000_000_000)
        flashTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: hold)
            guard !Task.isCancelled else { return }
            JZTapFlashDriver.fadeOut { flashAlpha = $0 }
        }
    }
}

// MARK: - 主按钮（既有；失败重试/下载确认/删除确认/保存位置 6 处使用）
// 旧版主按钮为朱砂实底 + 白字；这里保留胶囊外观，颜色跟随 Palette（浅色已是朱砂）。

public struct JZPrimaryButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        JZPressSurface(isPressed: configuration.isPressed, scale: 1, dim: 1) {
            configuration.label
                .font(Typography.body.weight(.semibold))
                .foregroundStyle(Palette.onAccent)
                .padding(.horizontal, Spacing.l)
                .padding(.vertical, Spacing.s)
                .background(Palette.accentFill)
                .clipShape(Capsule())
                .contentShape(Capsule())
                .opacity(configuration.isPressed ? JZPrimaryButtonMetrics.pressedOpacity : 1)
                .animation(.easeOut(duration: JZPrimaryButtonMetrics.pressAnimationTime),
                           value: configuration.isPressed)
        }
    }
}

public extension View {
    func jzPrimaryButton() -> some View {
        buttonStyle(JZPrimaryButtonStyle())
    }
}

/// 次按钮（取消 / 重试 / 恢复默认等）：保留纸底胶囊描边外观，按压反馈与全局 `.jzPress`
/// 同一套（缩放 0.95 + 压暗 0.78 + 最短可见；旧版 `RowPressButtonStyle`/`.press` 口径）。
public struct JZSecondaryButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        JZPressSurface(isPressed: configuration.isPressed,
                       scale: PressTiming.pressScale, dim: PressTiming.pressDim) {
            configuration.label
                .font(Typography.body.weight(.semibold))
                .foregroundStyle(Palette.accent)
                .padding(.horizontal, Spacing.l)
                .padding(.vertical, Spacing.s)
                .background(Capsule().fill(Palette.surface))
                .overlay(Capsule().strokeBorder(Palette.primaryText.opacity(0.12), lineWidth: 0.5))
                .contentShape(Capsule())
        }
    }
}

public extension View {
    func jzSecondaryButton() -> some View {
        buttonStyle(JZSecondaryButtonStyle())
    }
}

/// 危险动作主按钮（U70；旧版 `role: .destructive`）：系统红实底 + 白字胶囊，按压态与主按钮同参数。
public struct JZDangerButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        JZPressSurface(isPressed: configuration.isPressed, scale: 1, dim: 1) {
            configuration.label
                .font(Typography.body.weight(.semibold))
                .foregroundStyle(Color.white)
                .padding(.horizontal, Spacing.l)
                .padding(.vertical, Spacing.s)
                .background(Palette.danger)
                .clipShape(Capsule())
                .contentShape(Capsule())
                .opacity(configuration.isPressed ? JZPrimaryButtonMetrics.pressedOpacity : 1)
                .animation(.easeOut(duration: JZPrimaryButtonMetrics.pressAnimationTime),
                           value: configuration.isPressed)
        }
    }
}

public extension View {
    func jzDangerButton() -> some View {
        buttonStyle(JZDangerButtonStyle())
    }
}

private enum JZPrimaryButtonMetrics {
    static let pressedOpacity: Double = 0.82
    static let pressAnimationTime: Double = 0.14
}
