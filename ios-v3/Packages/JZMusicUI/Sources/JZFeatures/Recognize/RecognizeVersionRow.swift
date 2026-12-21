import SwiftUI
import JZCore
import JZUI

/// 「其他版本」一行（`recognize.other.row.N`；徽标 `recognize.other.badge.N` 只有平台证据非空才出现）。
///
/// U61 / M8-6 T1 对齐旧版 `RecognizeView.versionRow`：44 封面 + 歌名 17 + 歌手·专辑 15 + 徽标 + 等宽时长；
/// 行最小高 72；整行一个 `JZRowButton`（亮带 + 0.30s 延迟，旧版 `tapFlash + RowTap`）——
/// 亮带覆盖到徽标/时长下方（整行反馈）。徽标/时长不参与点击且必须保留独立无障碍标识，因此用
/// 「布局占位 + 顶层 overlay」：隐藏副本只负责把行 Button 撑到整行宽，可见副本在 overlay 里供读屏/用例；
/// 点徽标/时长仍落到底层行 Button（与旧版整行可点一致），不嵌套 Button。
/// 视图类型名带 `View` 后缀，避免遮蔽 JZCore 的数据类型 `RecognizeVersionRow`。
@MainActor
struct RecognizeVersionRowView: View {
    let index: Int
    let row: RecognizeVersionRow
    let onTap: () -> Void

    var body: some View {
        JZRowButton(identifier: "recognize.other.row.\(index)",
                    accessibilityLabel: "\(row.track.title)，\(row.track.artistLine)",
                    action: onTap) {
            HStack(spacing: Spacing.m) {
                artwork
                titles
                Spacer(minLength: Spacing.s)
                // 只占位：让整行 Button 的命中区/亮带覆盖到徽标+时长下方；不参与读屏。
                accessory(visible: false)
                    .hidden()
            }
            .padding(.vertical, Spacing.xs)
            .frame(minHeight: RecognizeRowStyle.rowMinHeight)
            .contentShape(Rectangle())
        }
        .overlay(alignment: .trailing) {
            accessory(visible: true)
                .allowsHitTesting(false)
        }
        .accessibilityHint(Text(RecognizeA11y.playVersionHint))
    }

    private var titles: some View {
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
    }

    /// 44 封面（旧版 `SongArtwork(song:size:44, radius: 8)`；无图由 `TrackArtwork` 纸面占位/兜底）。
    private var artwork: some View {
        TrackArtwork(track: row.track,
                     side: RecognizeRowStyle.artworkSide,
                     cornerRadius: Radius.artwork)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func accessory(visible: Bool) -> some View {
        HStack(spacing: Spacing.s) {
            if let badge = row.badge, !badge.isEmpty {
                if visible {
                    badgeView(badge)
                        .accessibilityIdentifier("recognize.other.badge.\(index)")
                } else {
                    badgeView(badge)
                }
            }
            durationView
        }
        .accessibilityHidden(!visible)
    }

    private func badgeView(_ badge: String) -> some View {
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
    }

    private var durationView: some View {
        Text(RecognizeFormatting.duration(row.track.duration))
            .font(Typography.caption.monospacedDigit())
            .foregroundStyle(Palette.secondaryText)
            .lineLimit(1)
    }

    /// 歌手 · 专辑（专辑为空时只显示歌手）。
    private var subtitle: String {
        guard !row.track.album.isEmpty else { return row.track.artistLine }
        return "\(row.track.artistLine) · \(row.track.album)"
    }
}
