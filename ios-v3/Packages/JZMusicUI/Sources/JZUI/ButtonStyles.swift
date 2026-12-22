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
    /// 轻按：卡片/行内小按钮（0.985 / 0.92）。
    static var jzPressSubtle: JZPressButtonStyle {
        JZPressButtonStyle(scale: PressTiming.pressSubtleScale, dim: PressTiming.pressSubtleDim)
    }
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

    init(isPressed: Bool, scale: CGFloat, dim: Double, @ViewBuilder content: () -> Content) {
        self.isPressed = isPressed
        self.scale = scale
        self.dim = dim
        self.content = content()
    }

    var body: some View {
        content
            .scaleEffect(!reduceMotion && shown ? scale : 1)
            .opacity(shown ? (reduceMotion ? min(dim, 0.7) : dim) : 1)
            .onAppear {
                if isPressed {
                    pressedAt = Date()
                    shown = true
                }
            }
            .onChange(of: isPressed) { _, pressed in
                releaseTask?.cancel()
                if pressed {
                    pressedAt = Date()
                    withAnimation(.spring(response: MotionPolicies.pressDownResponse,
                                          dampingFraction: MotionPolicies.pressDownDamping)) {
                        shown = true
                    }
                } else {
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
}

// MARK: - 主按钮（既有；失败重试/下载确认/删除确认/保存位置 6 处使用）
// 旧版主按钮为朱砂实底 + 白字；这里保留胶囊外观，颜色跟随 Palette（浅色已是朱砂）。

public struct JZPrimaryButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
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

public extension View {
    func jzDangerButton() -> some View {
        buttonStyle(JZDangerButtonStyle())
    }
}

private enum JZPrimaryButtonMetrics {
    static let pressedOpacity: Double = 0.82
    static let pressAnimationTime: Double = 0.14
}
