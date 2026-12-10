import SwiftUI






extension View {

    func readableWidth() -> some View {
        modifier(ReadableWidthModifier())
    }
}

private struct ReadableWidthModifier: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        if sizeClass == .regular {
            content
                .frame(maxWidth: LayoutRules.maxContentWidth)
                .frame(maxWidth: .infinity)
        } else {
            content
        }
    }
}
