import SwiftUI
import JZCore
import JZUI

/// 「最近识过」区（FR-REC-010 / FR-FAV-006）：空态给 3 条使用提示；非空每行点播历史整列。
///
/// 历史只来自模型（引擎经 `LibraryStore.recognizeHistory()` 读出，最新在前、≤50）；
/// 空态/提示文案来自 `RecognizeCopy`，不在视图里写第二份。
@MainActor
struct RecognizeHistorySection: View {
    let history: [DisplayedTrack]
    let onPlay: (TrackID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(RecognizeCopy.historyTitle)
                .font(Typography.sectionTitle)
                .foregroundStyle(Palette.primaryText)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("recognize.history.section")
            if history.isEmpty {
                emptyState
            } else {
                rows
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(RecognizeCopy.historyEmptyTitle)
                .font(Typography.subtitle.weight(.semibold))
                .foregroundStyle(Palette.primaryText)
            ForEach(RecognizeCopy.historyTips, id: \.self) { tip in
                Text("· \(tip)")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.m)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row, style: .continuous))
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
        Button {
            onPlay(track.id)
        } label: {
            HStack(spacing: Spacing.m) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(track.title)
                        .font(Typography.body)
                        .foregroundStyle(Palette.primaryText)
                        .lineLimit(1)
                    Text(track.artistLine)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: Spacing.s)
                Text(RecognizeFormatting.duration(track.duration))
                    .font(Typography.caption.monospacedDigit())
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
            }
            .contentShape(Rectangle())
            .padding(.vertical, Spacing.s)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(track.title)，\(track.artistLine)")
        .accessibilityIdentifier("recognize.history.row.\(index)")
    }
}
