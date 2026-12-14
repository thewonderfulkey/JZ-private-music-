import SwiftUI

public struct JZPrimaryButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Typography.body)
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

private enum JZPrimaryButtonMetrics {
    static let pressedOpacity: Double = 0.82
    static let pressAnimationTime: Double = 0.14
}
