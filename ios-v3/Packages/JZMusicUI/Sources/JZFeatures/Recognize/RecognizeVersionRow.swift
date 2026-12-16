import SwiftUI
import JZCore
import JZUI

/// 「其他版本」一行（`recognize.other.row.N`；徽标 `recognize.other.badge.N` 只有平台证据非空才出现）。
///
/// 结构同 `SongRow`「行按钮与心形并列、绝不嵌套」：徽标/时长是行按钮的兄弟节点，
/// 点行只触发 `onTap`（起播整列其它版本），不会误触。视图类型名带 `View` 后缀，避免遮蔽
/// JZCore 的数据类型 `RecognizeVersionRow`。
@MainActor
struct RecognizeVersionRowView: View {
    let index: Int
    let row: RecognizeVersionRow
    let onTap: () -> Void

    var body: some View {
        HStack(spacing: Spacing.s) {
            Button(action: onTap) {
                HStack(spacing: Spacing.m) {
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text(row.track.title)
                            .font(Typography.body)
                            .foregroundStyle(Palette.primaryText)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(Typography.caption)
                            .foregroundStyle(Palette.secondaryText)
                            .lineLimit(1)
                    }
                    Spacer(minLength: Spacing.s)
                }
                .contentShape(Rectangle())
                .padding(.vertical, Spacing.s)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(row.track.title)，\(row.track.artistLine)")
            .accessibilityIdentifier("recognize.other.row.\(index)")

            if let badge = row.badge, !badge.isEmpty {
                Text(badge)
                    .font(Typography.badge)
                    .foregroundStyle(Palette.accent)
                    .fixedSize()
                    .padding(.horizontal, Spacing.s)
                    .padding(.vertical, Spacing.xs)
                    .overlay(
                        Capsule().strokeBorder(Palette.accent.opacity(RecognizeRowStyle.badgeBorderOpacity),
                                               lineWidth: RecognizeRowStyle.badgeLineWidth)
                    )
                    .accessibilityIdentifier("recognize.other.badge.\(index)")
            }

            Text(RecognizeFormatting.duration(row.track.duration))
                .font(Typography.caption.monospacedDigit())
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
        }
    }

    /// 歌手 · 专辑（专辑为空时只显示歌手）。
    private var subtitle: String {
        guard !row.track.album.isEmpty else { return row.track.artistLine }
        return "\(row.track.artistLine) · \(row.track.album)"
    }
}
