import SwiftUI
import JZCore
import JZUI

/// 底部混音条（仅当有已开层时由 `SleepScreen` 的 `safeAreaInset` 渲染；FR-SLEEP-002/007）。
///
/// 只读快照：标题（播放中 / 暂停 / 定时停后保留）+ 层名摘要 + 重置 + 播放/暂停。
/// 重置只发 `resetMix`；播放/暂停按当前相位发 `play`/`pause`（暂停中点层由引擎语义决定）。
@MainActor
struct SleepMixBar: View {
    let model: SleepModel

    var body: some View {
        HStack(spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(model.mixBarTitle)
                    .font(Typography.body.weight(.semibold))
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier("sleep.mixbar.title")
                Text(model.mixBarSummary)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier("sleep.mixbar.summary")
            }
            Spacer(minLength: Spacing.s)
            resetButton
            toggleButton
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .frame(maxWidth: .infinity)
        .background(Palette.surface)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(Palette.secondaryText.opacity(SleepMetrics.selectedStrokeOpacity))
                .frame(height: 0.5)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sleep.mixbar")
    }

    private var resetButton: some View {
        Button {
            Haptics.warning()
            Task { await model.resetMix() }
        } label: {
            Image(systemName: "arrow.counterclockwise")
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .frame(width: SleepMetrics.resetSide, height: SleepMetrics.resetSide)
                .background(Palette.background)
                .clipShape(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel(Text(SleepCopy.mixBarResetLabel))
        .accessibilityIdentifier("sleep.mixbar.reset")
    }

    private var toggleButton: some View {
        Button {
            Task {
                if model.isPlaying {
                    await model.pause()
                } else {
                    await model.play()
                }
            }
        } label: {
            Image(systemName: model.mixBarToggleSymbol)
                .font(Typography.body.weight(.semibold))
                .foregroundStyle(Palette.onAccent)
                .frame(width: SleepMetrics.mixBarToggleSide, height: SleepMetrics.mixBarToggleSide)
                .background(Palette.accentFill)
                .clipShape(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel(Text(model.mixBarToggleLabel))
        .accessibilityIdentifier("sleep.mixbar.toggle")
    }
}
