import SwiftUI
import JZUI

struct SearchStatusLine: View {
    let text: String

    var body: some View {
        Text(text)
            .font(Typography.caption)
            .foregroundStyle(Palette.secondaryText)
            .accessibilityIdentifier("search.status")
    }
}

struct SearchHistoryChips: View {
    let history: [String]
    let onPick: (String) -> Void
    let onClear: () -> Void

    private let columns = [GridItem(.adaptive(minimum: 88), spacing: Spacing.s)]

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack {
                Text("最近搜索")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                Spacer()
                Button("清空", action: onClear)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier("search.history.clear")
            }
            LazyVGrid(columns: columns, alignment: .leading, spacing: Spacing.s) {
                ForEach(Array(history.enumerated()), id: \.offset) { _, keyword in
                    Button {
                        onPick(keyword)
                    } label: {
                        Text(keyword)
                            .font(Typography.caption)
                            .foregroundStyle(Palette.primaryText)
                            .lineLimit(1)
                            .padding(.horizontal, Spacing.m)
                            .padding(.vertical, Spacing.s)
                            .background(Palette.surface)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("search.history.chip")
                }
            }
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.m)
    }
}
