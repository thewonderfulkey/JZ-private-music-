import SwiftUI
import JZCore
import JZUI

/// 底部混音条（仅当有已开层时由 `SleepScreen` 的 `safeAreaInset` 渲染；FR-SLEEP-002/007）。
///
/// 只读快照：标题（播放中 / 暂停 / 定时停后保留）+ 层名摘要 + 重置 + 播放/暂停。
/// 重置只发 `resetMix`；播放/暂停按当前相位发 `play`/`pause`（暂停中点层由引擎语义决定）。
/// U63 视觉对齐旧版 `SleepView.bottomBar`：纸浮卡圆角 20 + 阴影 0.12/12/y4、内边距 16/12、
/// 外距 16/底 12；左「小标题（13 次文字）+ 大摘要（15 medium 主文字）」；重置 40 圆（外 44 命中、
/// 15 semibold 次文字图标）；播放/暂停 46 朱砂圆 + 17 bold 纸色图标。
@MainActor
struct SleepMixBar: View {
    let model: SleepModel

    var body: some View {
        HStack(spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text(model.mixBarTitle)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier("sleep.mixbar.title")
                Text(model.mixBarSummary)
                    .font(Typography.subtitle.weight(.medium))
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier("sleep.mixbar.summary")
            }
            Spacer(minLength: Spacing.s)
            resetButton
            toggleButton
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.m)
        .background(
            RoundedRectangle(cornerRadius: Radius.sheet, style: .continuous)
                .fill(Palette.surface)
                .shadow(color: Color.black.opacity(SleepMetrics.mixBarShadowOpacity),
                        radius: SleepMetrics.mixBarShadowRadius,
                        y: SleepMetrics.mixBarShadowY)
        )
        .padding(.horizontal, Spacing.l)
        .padding(.bottom, Spacing.m)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sleep.mixbar")
    }

    private var resetButton: some View {
        Button {
            Haptics.warning()
            Task { await model.resetMix() }
        } label: {
            Image(systemName: "arrow.counterclockwise")
                .font(Typography.subtitle.weight(.semibold))
                .foregroundStyle(Palette.secondaryText)
                .frame(width: SleepMetrics.mixBarResetSide, height: SleepMetrics.mixBarResetSide)
                .background(Palette.background)
                .clipShape(Circle())
                .frame(width: SleepMetrics.mixBarResetHitSide, height: SleepMetrics.mixBarResetHitSide)
                .contentShape(Rectangle())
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
                .font(Typography.body.weight(.bold))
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
