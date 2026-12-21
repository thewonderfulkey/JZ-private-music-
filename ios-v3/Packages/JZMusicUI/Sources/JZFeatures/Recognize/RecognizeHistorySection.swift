import SwiftUI
import JZCore
import JZUI

/// 「最近识过」区（FR-REC-010 / FR-FAV-006）：空态给 3 条使用提示；非空每行点播历史整列。
///
/// 历史只来自模型（引擎经 `LibraryStore.recognizeHistory()` 读出，最新在前、≤50）；
/// 空态/提示文案来自 `RecognizeCopy`，不在视图里写第二份。
/// U61：有历史时复用全站唯一的 `SongRow`（52 封面 + 平台胶囊 + 行最小高 72 + 亮带/0.30s；
/// 旧版 `RecognizeView.recentSection` 也直接用 `SongRow`）；空态按旧版做「第一次用？」+ 3 条提示
/// 的纯文本块（不套卡片）。行朗读标签保持「歌名，歌手」，`RecognizeUITests.titlePart` 口径不变。
@MainActor
struct RecognizeHistorySection: View {
    let history: [DisplayedTrack]
    let onPlay: (TrackID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(RecognizeCopy.historyTitle)
                .font(Typography.sectionTitle)
                .foregroundStyle(Palette.primaryText)
                .padding(.horizontal, Spacing.l)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("recognize.history.section")
            if history.isEmpty {
                emptyState
                    .padding(.horizontal, Spacing.l)
            } else {
                rows
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(RecognizeCopy.historyEmptyTitle)
                .font(Typography.caption.weight(.semibold))
                .foregroundStyle(Palette.primaryText)
            ForEach(RecognizeCopy.historyTips, id: \.self) { tip in
                Text("· \(tip)")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("recognize.history.empty")
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(Array(history.enumerated()), id: \.element.id) { index, track in
                row(index: index, track: track)
            }
        }
    }

    private func row(index: Int, track: DisplayedTrack) -> some View {
        SongRow(track: track,
                identifier: "recognize.history.row.\(index)",
                onTap: { onPlay(track.id) },
                accessibilityLabel: "\(track.title)，\(track.artistLine)")
            .accessibilityHint(Text(RecognizeA11y.playHistoryHint))
    }
}
