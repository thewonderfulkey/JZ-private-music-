import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 搜索状态行（G-8 / S-4）：旧版 `PlatformStatusRow` 口径——
/// 四家短名（`PlatformText.shortName`，单源）+ 条数；失败显式（橙三角 + 超时/失败）；空显式（0）；平台名半粗主色。
/// 不再显示内部「合并 N 条 / 去重 N 条」；无平台状态时（离线演示搜索）退回「共 N 首」（`rows.count` 口径）。
struct SearchStatusLine: View {
    let statuses: [PlatformStatus]
    let fallbackTotal: Int

    var body: some View {
        Group {
            if statuses.isEmpty {
                Text(SearchStatusText.fallbackTotal(fallbackTotal))
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier("search.status")
            } else {
                HStack(spacing: 0) {
                    ForEach(Array(statuses.enumerated()), id: \.offset) { index, status in
                        if index > 0 {
                            Text(" · ")
                                .font(Typography.caption)
                                .foregroundStyle(Palette.secondaryText)
                        }
                        platformItem(status)
                    }
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(SearchStatusText.accessibilityLabel(statuses))
                .accessibilityIdentifier("search.status")
            }
        }
    }

    private func platformItem(_ status: PlatformStatus) -> some View {
        let failed = status.failure != nil
        let empty = status.failure == nil && (status.resultCount ?? 0) == 0
        return HStack(spacing: 3) {
            Text(PlatformText.shortName(status.platform))
                .font(Typography.caption.weight(.semibold))
                .foregroundStyle(failed || empty ? Palette.secondaryText : Palette.primaryText)
            if let failure = status.failure {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(Typography.micro)
                    .foregroundStyle(Palette.warning)
                    .accessibilityHidden(true)
                Text(SearchStatusText.failureText(failure))
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
            } else {
                Text(SearchStatusText.value(for: status))
                    .font(Typography.caption)
                    .monospacedDigit()
                    .foregroundStyle(Palette.secondaryText)
            }
        }
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
    }
}
