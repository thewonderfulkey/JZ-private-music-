import SwiftUI
import JZCore
import JZUI

/// 「其他版本」一行（`recognize.other.row.N`；徽标 `recognize.other.badge.N` 只有平台证据非空才出现）。
///
/// 老板 2026-12-24 拍板：其他版本行与全站行统一，直接复用 `SongRow`（52 封面 / 总高 80 /
/// 整行亮带 / 0.30s 延迟）。版本徽标走 SongRow 的可选标题徽标（默认 nil），时长由 SongRow 显示；
/// 行标识、徽标标识、朗读标签与播放提示保持原口径；不再自建 44 封面 / 72 行高视觉。
/// 视图类型名带 `View` 后缀，避免遮蔽 JZCore 的数据类型 `RecognizeVersionRow`。
@MainActor
struct RecognizeVersionRowView: View {
    let index: Int
    let row: RecognizeVersionRow
    let onTap: () -> Void

    var body: some View {
        SongRow(track: row.track,
                identifier: "recognize.other.row.\(index)",
                onTap: onTap,
                accessibilityLabel: "\(row.track.title)，\(row.track.artistLine)",
                showsPlatformChip: false,
                titleBadge: row.badge,
                titleBadgeIdentifier: badgeIdentifier)
            .accessibilityHint(Text(RecognizeA11y.playVersionHint))
    }

    /// 只有平台证据非空才暴露徽标标识（与旧版「徽标只有非空才出现」一致）。
    private var badgeIdentifier: String? {
        guard let badge = row.badge, !badge.isEmpty else { return nil }
        return "recognize.other.badge.\(index)"
    }
}
