import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 助眠页顶部错误胶囊（离线/取流/下载/启动失败；FR-SLEEP-008；U63 视觉对齐旧版 `SleepView` 顶部胶囊）。
///
/// 朱砂底 + 纸色字、顶部居中的常驻胶囊（旧版：`overlay(alignment: .top)` + 朱砂 `Capsule` + 纸色
/// `footnote`，点掉才消失）；v3 保留独立「知道了」关闭键（`sleep.notice.dismiss`，44pt 命中）
/// 与文案标识 `sleep.notice`。文案由引擎按 `FailureCopy` 拼好放在快照 `notice` 里，本行只展示并转发
/// 关闭命令；不自动消失（直到用户点「知道了」或下一次成功），不暴露 HTTP/系统错误。
@MainActor
struct SleepNoticeRow: View {
    let notice: SleepNotice
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: Spacing.s) {
            Image(systemName: "exclamationmark.triangle")
                .font(Typography.caption)
                .foregroundStyle(Palette.onAccent)
                .accessibilityHidden(true)
            Text(notice.message)
                .font(Typography.caption)
                .foregroundStyle(Palette.onAccent)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("sleep.notice")
            Button(action: onDismiss) {
                Text(SleepCopy.noticeDismiss)
                    .font(Typography.caption.weight(.semibold))
                    .foregroundStyle(Palette.onAccent)
                    .frame(minHeight: SleepMetrics.hitSide)
                    .padding(.horizontal, Spacing.xs)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("sleep.notice.dismiss")
        }
        .padding(.leading, Spacing.m)
        .padding(.trailing, Spacing.xs)
        .background(Capsule().fill(Palette.accentFill))
    }
}
