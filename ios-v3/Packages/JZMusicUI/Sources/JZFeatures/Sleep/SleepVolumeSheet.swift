import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 单条环境音的音量 / 下载弹层（220pt；点卡片名字打开，不直接下载）。
///
/// 高度 220（U63 对齐旧版）：4 行 44 命中控件实测内容 207pt，在 220 内容区居中后上下各约 6.5pt，
/// 滑杆/下载/开关层均可见可点（几何实测见 `SleepMetrics.volumeSheetHeight`）。
/// 只读 `SleepModel` 快照：名字/英文名、音量滑杆与读数、下载状态与下载/删除、开关这一层。
/// 文案来自 `SleepCopy`；下载/删除/开关层只转发命令，不改快照。
@MainActor
struct SleepVolumeSheet: View {
    let model: SleepModel
    let sound: SleepSound

    @Environment(\.dismiss) private var dismiss

    private var level: Float { model.level(sound.id) }
    private var percent: Int { Int((level * 100).rounded()) }
    private var isDownloaded: Bool { model.isDownloaded(sound.id) }
    private var isDownloading: Bool { model.isDownloading(sound.id) }
    private var isOn: Bool { model.isOn(sound.id) }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            header
            sliderRow
            downloadRow
            toggleButton
        }
        .padding(.horizontal, Spacing.l)
        .padding(.top, Spacing.m)
        .padding(.bottom, Spacing.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.background.ignoresSafeArea())
        .presentationDetents([.height(SleepMetrics.volumeSheetHeight)])
        // U63：整张弹层统一纸底（与队列/音源/更多同一做法），不留下系统底色的上下条带。
        .presentationBackground(Palette.background)
    }

    // MARK: - 标题行（中文名 / 英文名 / 完成）

    private var header: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: sound.symbol)
                .font(Typography.sectionTitle)
                .foregroundStyle(Palette.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(sound.name)
                    .font(Typography.sectionTitle)
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier("sleep.volume.sheet")
                Text(sound.english)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: Spacing.s)
            Button {
                dismiss()
            } label: {
                Text(SleepCopy.volumeDone)
                    .font(Typography.subtitle.weight(.semibold))
                    .foregroundStyle(Palette.accent)
                    .frame(minHeight: SleepMetrics.hitSide)
                    .padding(.horizontal, Spacing.xs)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("sleep.volume.done")
        }
        .frame(minHeight: SleepMetrics.hitSide)
    }

    // MARK: - 音量滑杆 + 读数

    private var sliderRow: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "speaker.fill")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            SleepLevelSlider(level: level,
                             identifier: "sleep.volume.slider",
                             accessibilityLabel: SleepCopy.soundAccessibilityLabel(
                                sound.name, category: model.selectedCategoryName)) { newValue in
                Task { await model.setLevel(sound.id, newValue) }
            }
            Image(systemName: "speaker.wave.3.fill")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            Text(SleepCopy.volumeLevel(percent))
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .monospacedDigit()
                .frame(minWidth: SleepMetrics.levelReadoutWidth, alignment: .trailing)
                .accessibilityIdentifier("sleep.volume.level")
        }
    }

    // MARK: - 下载状态 + 下载/删除

    private var downloadRow: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: isDownloaded ? "checkmark.circle.fill" : "arrow.down.circle")
                .font(Typography.subtitle)
                .foregroundStyle(isDownloaded ? Palette.accent : Palette.secondaryText)
                .accessibilityHidden(true)
            Text(isDownloaded ? SleepCopy.volumeDownloaded : SleepCopy.volumeNotDownloaded)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Spacing.s)
            if isDownloading {
                ProgressView()
                    .controlSize(.mini)
                    .tint(Palette.secondaryText)
                Text(SleepCopy.volumeDownloading)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
            } else if isDownloaded {
                Button {
                    Task { await model.removeDownload(sound.id) }
                } label: {
                    Text(SleepCopy.volumeDelete)
                        .font(Typography.subtitle)
                        .foregroundStyle(Palette.accent)
                        .frame(minHeight: SleepMetrics.hitSide)
                        .padding(.horizontal, Spacing.xs)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.jzPress)
                .accessibilityIdentifier("sleep.volume.remove")
            } else {
                Button {
                    Task { await model.download(sound.id) }
                } label: {
                    Text(SleepCopy.volumeDownload)
                        .font(Typography.subtitle)
                        .foregroundStyle(Palette.accent)
                        .frame(minHeight: SleepMetrics.hitSide)
                        .padding(.horizontal, Spacing.xs)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.jzPress)
                .accessibilityIdentifier("sleep.volume.download")
            }
        }
        .frame(minHeight: SleepMetrics.hitSide)
    }

    // MARK: - 开关这一层（切层后收起弹层）

    private var toggleButton: some View {
        Button {
            if isOn { Haptics.tabChanged() } else { Haptics.success() }
            Task {
                await model.toggleLayer(sound.id)
                dismiss()
            }
        } label: {
            Text(isOn ? SleepCopy.volumeTurnOff : SleepCopy.volumeTurnOn)
                .font(Typography.subtitle.weight(.semibold))
                .foregroundStyle(isOn ? Palette.onAccent : Palette.primaryText)
                .frame(maxWidth: .infinity, minHeight: SleepMetrics.hitSide)
                .background(isOn ? Palette.accentFill : Palette.surface)
                .clipShape(Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier("sleep.volume.toggleLayer")
    }
}
