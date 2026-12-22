import SwiftUI
import JZCore
import JZUI

/// 无缓存失败：单块失败行（图标 + 原因 + 重试），不占位假内容（FR-HOME-002/003）。
/// 原因与重试文案只来自 `FailureCopy`（G15）。
@MainActor
struct DiscoverHomeFailureRow: View {
    let sectionID: DiscoverSectionID
    let reason: String
    let onRetry: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.m) {
            Image(systemName: "exclamationmark.triangle")
                .font(Typography.body)
                .foregroundStyle(Palette.warning)
                .accessibilityHidden(true)
            Text(reason)
                .font(Typography.subtitle)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(2)
                .accessibilityIdentifier("discover.failure.\(sectionID.rawValue)")
            Spacer(minLength: Spacing.s)
            Button(action: onRetry) {
                Text(FailureCopy.retry)
                    .font(Typography.subtitle)
                    .foregroundStyle(Palette.accent)
                    .frame(minHeight: 44)
                    .padding(.horizontal, Spacing.s)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("discover.retry.\(sectionID.rawValue)")
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 有旧内容刷新失败：行内提示 + 重试；旧内容继续显示、不闪骨架（FR-HOME-004/014）。
@MainActor
struct DiscoverHomeNoticeRow: View {
    let sectionID: DiscoverSectionID
    let message: String
    let onRetry: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.s) {
            Image(systemName: "exclamationmark.circle")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            Text(message)
                .font(Typography.caption)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(2)
                .accessibilityIdentifier("discover.notice.\(sectionID.rawValue)")
            Spacer(minLength: Spacing.s)
            Button(action: onRetry) {
                Text(FailureCopy.retry)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.accent)
                    .frame(minHeight: 44)
                    .padding(.horizontal, Spacing.s)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("discover.notice.retry.\(sectionID.rawValue)")
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.xs)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
        .padding(.horizontal, Spacing.l)
    }
}
