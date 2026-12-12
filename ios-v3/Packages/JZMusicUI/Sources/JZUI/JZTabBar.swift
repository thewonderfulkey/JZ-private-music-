import SwiftUI

public struct JZTabBarItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let systemImage: String

    public init(id: String, title: String, systemImage: String) {
        self.id = id
        self.title = title
        self.systemImage = systemImage
    }
}

public struct JZTabBar: View {
    private let items: [JZTabBarItem]
    @Binding private var selection: String

    public init(items: [JZTabBarItem], selection: Binding<String>) {
        self.items = items
        self._selection = selection
    }

    public var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                Button {
                    selection = item.id
                } label: {
                    VStack(spacing: Spacing.xs) {
                        Image(systemName: item.systemImage)
                            .font(.system(size: 20, weight: .regular))
                        Text(item.title)
                            .font(Typography.caption)
                    }
                    .frame(maxWidth: .infinity)
                    .foregroundStyle(selection == item.id ? Palette.accent : Palette.secondaryText)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tab.\(item.id)")
            }
        }
        .padding(.vertical, Spacing.s)
        .background(Palette.surface)
    }
}
