import SwiftUI
import JZCore
import JZUI

/// 「其他版本」一行（`recognize.other.row.N`；徽标 `recognize.other.badge.N` 只有平台证据非空才出现）。
///
/// U61 对齐旧版 `RecognizeView.versionRow`：44 封面 + 歌名 17 + 歌手·专辑 15 + 徽标 + 等宽时长；
/// 行最小高 72、整行命中；点行走 `JZRowButton`（亮带 + 0.30s 延迟，旧版 `tapFlash + RowTap`）。
/// 结构同 `SongRow`「行按钮与徽标/时长并列、绝不嵌套」：徽标/时长是行按钮的兄弟节点，
/// 点行只触发 `onTap`（起播整列其它版本），不会误触。视图类型名带 `View` 后缀，避免遮蔽
/// JZCore 的数据类型 `RecognizeVersionRow`。
@MainActor
struct RecognizeVersionRowView: View {
    let index: Int
    let row: RecognizeVersionRow
    let onTap: () -> Void

    var body: some View {
        HStack(spacing: Spacing.s) {
            JZRowButton(identifier: "recognize.other.row.\(index)",
                        accessibilityLabel: "\(row.track.title)，\(row.track.artistLine)",
                        action: onTap) {
                HStack(spacing: Spacing.m) {
                    artwork
                    VStack(alignment: .leading, spacing: Spacing.xs) {
                        Text(row.track.title)
                            .font(Typography.body)
                            .foregroundStyle(Palette.primaryText)
                            .lineLimit(1)
                        Text(subtitle)
                            .font(Typography.subtitle)
                            .foregroundStyle(Palette.secondaryText)
                            .lineLimit(1)
                    }
                    Spacer(minLength: Spacing.s)
                }
                .padding(.vertical, Spacing.xs)
                .frame(minHeight: RecognizeRowStyle.rowMinHeight)
                .contentShape(Rectangle())
            }
            .accessibilityHint(Text(RecognizeA11y.playVersionHint))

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

    /// 44 封面（旧版 `SongArtwork(song:size:44, radius: 8)`；无图由 `RemoteImage` 纸面占位）。
    private var artwork: some View {
        ZStack {
            RoundedRectangle(cornerRadius: Radius.artwork, style: .continuous)
                .fill(Palette.surface)
            RemoteImage(urlString: row.track.coverURL, contentMode: .fill)
        }
        .frame(width: RecognizeRowStyle.artworkSide, height: RecognizeRowStyle.artworkSide)
        .clipShape(RoundedRectangle(cornerRadius: Radius.artwork, style: .continuous))
        .accessibilityHidden(true)
    }

    /// 歌手 · 专辑（专辑为空时只显示歌手）。
    private var subtitle: String {
        guard !row.track.album.isEmpty else { return row.track.artistLine }
        return "\(row.track.artistLine) · \(row.track.album)"
    }
}
