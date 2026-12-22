import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 搜索联想浮层（B-1 / S-1 / S-2；旧版 `SearchTabView.suggestionPanel` 同款）：
/// - 覆盖在历史/结果内容之上（不替换内容）；从搜索框下方展开；
/// - 最多 `SearchPagingPolicy.suggestionLimit`（8）条、高 ≤ 330；标题 + 歌手副行（`Suggestion.subtitle`）；
/// - 行高 44、整行亮带（`JZRowShell`，0.30s 动作延迟）、分隔线缩进；
/// - 点行即提交搜索并收起（由 `SearchModel.chooseSuggestion` 负责搜索/历史）。
struct SearchSuggestionsOverlay: View {
    let suggestions: [Suggestion]
    let onPick: (Suggestion) -> Void

    private var items: [Suggestion] {
        Array(suggestions.prefix(SearchPagingPolicy.suggestionLimit))
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, suggestion in
                    // 整行亮带（M8-6 行契约）：行内容铺满整行宽，亮带才覆盖整行；点行 0.30s 后提交。
                    JZRowShell(identifier: "search.suggestion",
                               accessibilityLabel: rowLabel(suggestion),
                               delaysAction: true,
                               action: { onPick(suggestion) }) {
                        row(suggestion)
                    }
                    .accessibilityHint("用这个词搜索")
                    if index < items.count - 1 {
                        Divider()
                            .overlay(Palette.secondaryText.opacity(0.18))
                            .padding(.leading, Spacing.l + 22)
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .frame(maxHeight: SearchLayout.suggestionMaxHeight)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
            .strokeBorder(Palette.primaryText.opacity(0.08), lineWidth: 0.5))
        .shadow(color: Color.black.opacity(0.12), radius: 14, y: 6)
        .padding(.horizontal, Spacing.l)
        .padding(.top, Spacing.xs)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("search.suggestions")
    }

    private func row(_ suggestion: Suggestion) -> some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "magnifyingglass")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(suggestion.text)
                    .font(Typography.subtitle)
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(1)
                let subtitle = suggestion.subtitle
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(Typography.micro)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Spacing.l)
        .frame(minHeight: SearchLayout.rowHeight)
        // 铺满整行宽：亮带（JZRowShell 的 button label 背景）覆盖整行，而不只内容宽度。
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func rowLabel(_ suggestion: Suggestion) -> String {
        let subtitle = suggestion.subtitle
        return subtitle.isEmpty ? "搜索 \(suggestion.text)" : "搜索 \(suggestion.text)，\(subtitle)"
    }
}
