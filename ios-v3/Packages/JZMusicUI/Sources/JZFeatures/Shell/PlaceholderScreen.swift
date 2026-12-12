import SwiftUI
import JZUI

struct PlaceholderScreen: View {
    let tab: AppTab

    var body: some View {
        VStack(spacing: Spacing.l) {
            Image(systemName: tab.systemImage)
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(Palette.accent)
            Text(tab.title)
                .font(Typography.title)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("screen.\(tab.rawValue)")
            Text("M0 骨架")
                .font(Typography.body)
                .foregroundStyle(Palette.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
