import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 助眠页顶部提示行（离线/取流/下载/启动失败；FR-SLEEP-008）。
///
/// 文案由引擎按 `FailureCopy` 拼好放在快照 `notice` 里，本行只展示并转发关闭命令；
/// 不自动消失（直到用户点「知道了」或下一次成功），不暴露 HTTP/系统错误。
@MainActor
struct SleepNoticeRow: View {
    let notice: SleepNotice
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.s) {
            Image(systemName: "exclamationmark.triangle")
                .font(Typography.subtitle)
                .foregroundStyle(Palette.accent)
                .accessibilityHidden(true)
            Text(notice.message)
                .font(Typography.subtitle)
                .foregroundStyle(Palette.primaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("sleep.notice")
            Spacer(minLength: Spacing.s)
            Button(action: onDismiss) {
                Text(SleepCopy.noticeDismiss)
                    .font(Typography.caption.weight(.semibold))
                    .foregroundStyle(Palette.accent)
                    .frame(minHeight: SleepMetrics.hitSide)
                    .padding(.horizontal, Spacing.xs)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("sleep.notice.dismiss")
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
        .overlay(
            RoundedRectangle(cornerRadius: Radius.row)
                .stroke(Palette.accent.opacity(SleepMetrics.selectedStrokeOpacity), lineWidth: 1)
        )
    }
}
