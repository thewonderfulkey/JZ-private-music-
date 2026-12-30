import SwiftUI
import JZCore
import JZDomain
import JZUI

/// T80 钢琴弹层：与现有音量弹层同版式（标题/滑杆/开关），无下载行（钢琴只在线取流+缓存当前/下一首）。
@MainActor
struct SleepPianoSheet: View {
    let model: SleepModel

    @Environment(\.dismiss) private var dismiss

    private var level: Float { model.pianoLevel }
    private var percent: Int { Int((level * 100).rounded()) }
    private var isOn: Bool { model.pianoIsOn }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            header
            sliderRow
            trackRow
            actionRow
            toggleButton
        }
        .padding(.horizontal, Spacing.l)
        .padding(.top, Spacing.m)
        .padding(.bottom, Spacing.s)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.background.ignoresSafeArea())
        .presentationDetents([.height(SleepMetrics.pianoSheetHeight)])
        .presentationBackground(Palette.background)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sleep.piano.sheet")
    }

    private var header: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "pianokeys")
                .font(Typography.sectionTitle)
                .foregroundStyle(Palette.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(SleepCopy.pianoName)
                    .font(Typography.sectionTitle)
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier("sleep.piano.sheetTitle")
                Text(SleepCopy.pianoEnglish)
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
            .accessibilityIdentifier("sleep.piano.done")
        }
        .frame(minHeight: SleepMetrics.hitSide)
    }

    private var sliderRow: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "speaker.fill")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            SleepLevelSlider(level: level,
                             identifier: "sleep.piano.slider",
                             accessibilityLabel: SleepCopy.soundAccessibilityLabel(
                                SleepCopy.pianoName, category: model.selectedCategoryName)) { newValue in
                Task { await model.setPianoLevel(newValue) }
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
                .accessibilityIdentifier("sleep.piano.volumeLevel")
        }
    }

    private var trackRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let currentText = model.pianoCurrentText {
                Text(currentText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("sleep.piano.sheetCurrent")
            } else {
                Text(SleepCopy.pianoSheetHint)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("sleep.piano.sheetHint")
            }
            if let nextText = model.pianoNextText {
                Text(SleepCopy.pianoTrackMeta(SleepCopy.pianoNext, nextText))
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier("sleep.piano.sheetNext")
            }
        }
        .frame(minHeight: SleepMetrics.hitSide, alignment: .leading)
    }

    private var actionRow: some View {
        HStack(spacing: Spacing.m) {
            Button {
                Haptics.tabChanged()
                Task { await model.pianoSkip() }
            } label: {
                Text(SleepCopy.pianoNext)
                    .font(Typography.caption.weight(.medium))
                    .foregroundStyle(Palette.accent)
                    .frame(minHeight: SleepMetrics.hitSide)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .accessibilityLabel(Text(SleepCopy.pianoNextAccessibility))
            .accessibilityIdentifier("sleep.piano.sheetNextButton")

            Button {
                Haptics.tabChanged()
                Task { await model.pianoNextBatch() }
            } label: {
                Text(SleepCopy.pianoNextBatch)
                    .font(Typography.caption.weight(.medium))
                    .foregroundStyle(Palette.accent)
                    .frame(minHeight: SleepMetrics.hitSide)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .accessibilityLabel(Text(SleepCopy.pianoNextBatchAccessibility))
            .accessibilityIdentifier("sleep.piano.sheetNextBatch")

            Button {
                Haptics.tabChanged()
                let next: SleepPianoMode = model.piano.mode == .sequential ? .shuffle : .sequential
                Task { await model.setPianoMode(next) }
            } label: {
                Text(SleepCopy.pianoModeButton(model.pianoModeText))
                    .font(Typography.caption.weight(.medium))
                    .foregroundStyle(Palette.accent)
                    .frame(minHeight: SleepMetrics.hitSide)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("sleep.piano.sheetMode")

            Spacer(minLength: 0)
        }
        .frame(minHeight: SleepMetrics.hitSide)
    }

    private var toggleButton: some View {
        Button {
            if isOn { Haptics.tabChanged() } else { Haptics.success() }
            Task {
                await model.togglePiano()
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
        .accessibilityIdentifier("sleep.piano.toggleLayer")
    }
}
