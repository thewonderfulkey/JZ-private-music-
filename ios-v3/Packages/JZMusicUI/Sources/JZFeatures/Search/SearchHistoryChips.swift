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
        // 标题行含 44pt 高的「清空」命中框，行距收紧（视觉上标题与胶囊间距与旧版接近）；胶囊行距 0（胶囊在 44 框内居中）。
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(spacing: Spacing.s) {
                Text("最近搜索")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Spacing.s)
                Button(action: onClear) {
                    Text("清空")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .padding(.horizontal, Spacing.xs)
                        .frame(minWidth: SearchLayout.hitTarget, minHeight: SearchLayout.hitTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.jzPress)
                .accessibilityHint("清空全部最近搜索")
                .accessibilityIdentifier("search.history.clear")
            }
            LazyVGrid(columns: columns, alignment: .leading, spacing: 0) {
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
                            .frame(minWidth: SearchLayout.hitTarget, minHeight: SearchLayout.hitTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.jzPress)
                    .accessibilityHint("重新搜索这个词")
                    .accessibilityIdentifier("search.history.chip")
                }
            }
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.m)
    }
}
