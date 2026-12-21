import SwiftUI
import JZUI

/// 搜索历史（B-2 / S-3）：旧版 `SectionHeader` + `FlowLayout(spacing: 8)` 紧凑流式。
/// - 标题「最近搜索」回 `sectionTitle`（20 半粗）；「清空」保持 44pt 命中区、旧版珊瑚色强调；
/// - 胶囊：subheadline 15、左右 12 / 上下 7、`Palette.surface` 底、0.08 描边；长词两行内完整换行，不横向溢出；
/// - 标识不变：`search.history.clear` / `search.history.chip`。
struct SearchHistoryChips: View {
    let history: [String]
    let onPick: (String) -> Void
    let onClear: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(alignment: .center, spacing: Spacing.s) {
                Text("最近搜索")
                    .font(Typography.sectionTitle)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Spacing.s)
                Button(action: onClear) {
                    Text("清空")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.accent)
                        .padding(.horizontal, Spacing.xs)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.jzPress)
                .accessibilityHint("清空全部最近搜索")
                .accessibilityIdentifier("search.history.clear")
            }
            FlowLayout(spacing: Spacing.s) {
                ForEach(Array(history.enumerated()), id: \.offset) { _, keyword in
                    Button {
                        onPick(keyword)
                    } label: {
                        Text(keyword)
                            .font(Typography.subtitle)
                            .foregroundStyle(Palette.primaryText)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .padding(.horizontal, Spacing.m)
                            .padding(.vertical, 7)
                            .background(Palette.surface)
                            .clipShape(Capsule())
                            .overlay(Capsule().strokeBorder(Palette.primaryText.opacity(0.08),
                                                            lineWidth: 0.5))
                    }
                    .buttonStyle(.jzPress)
                    .accessibilityHint("重新搜索这个词")
                    .accessibilityIdentifier("search.history.chip")
                }
            }
        }
        .padding(.horizontal, Spacing.l)
        .padding(.top, Spacing.xs)
        .padding(.bottom, Spacing.m)
    }
}
