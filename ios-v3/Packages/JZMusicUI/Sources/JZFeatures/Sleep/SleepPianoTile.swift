import SwiftUI
import JZCore
import JZDomain
import JZUI

/// T80「钢琴」分类的助眠钢琴卡：复用现有 `SleepTile` 同款视觉（左 52 色块开关 / 名字 / 卡内迷你滑杆）。
///
/// 只读 `SleepModel` 的钢琴投影；动作只转发 `togglePiano/setPianoLevel`（不下载、不写标签、不另起视觉）。
@MainActor
struct SleepPianoTile: View {
    let model: SleepModel
    let onOpen: () -> Void

    private var isOn: Bool { model.pianoIsOn }
    private var isPreparing: Bool { model.pianoIsPreparing }
    private var level: Float { model.pianoLevel }

    var body: some View {
        HStack(spacing: 0) {
            toggleButton
            textColumn
        }
        .frame(height: SleepMetrics.tileHeight)
        .frame(maxWidth: .infinity)
        .background(cardBackground)
        .clipShape(cardShape)
        .overlay(cardBorder)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sleep.piano.tile")
    }

    private var textColumn: some View {
        VStack(alignment: .leading, spacing: SleepMetrics.tileTextSpacing) {
            nameRow
            sliderRow
        }
        .padding(.horizontal, SleepMetrics.tileTextPaddingH)
        .padding(.vertical, SleepMetrics.tileTextPaddingV)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var toggleButton: some View {
        Button {
            if isOn { Haptics.tabChanged() } else { Haptics.success() }
            Task { await model.togglePiano() }
        } label: {
            ZStack {
                Rectangle()
                    .fill(isOn ? Palette.accentFill : Palette.surface)
                if isPreparing {
                    ProgressView()
                        .tint(isOn ? Palette.onAccent : Palette.secondaryText)
                } else {
                    Image(systemName: "pianokeys")
                        .font(Typography.tabIcon)
                        .foregroundStyle(isOn ? Palette.onAccent : Palette.secondaryText)
                }
            }
            .frame(width: SleepMetrics.tileIconSide)
            .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel(SleepCopy.toggleLayerLabel(SleepCopy.pianoName, isOn: isOn))
        .accessibilityValue(isPreparing
            ? SleepCopy.soundLoadingAccessibilityValue(isOn: isOn)
            : SleepCopy.soundAccessibilityValue(isOn: isOn, level: level))
        .accessibilityIdentifier("sleep.piano.toggle")
    }

    private var nameRow: some View {
        HStack(spacing: Spacing.xs) {
            Button {
                onOpen()
            } label: {
                Text(SleepCopy.pianoName)
                    .font(Typography.caption.weight(isOn ? .semibold : .regular))
                    .foregroundStyle(isOn ? Palette.primaryText : Palette.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(SleepMetrics.nameMinScale)
                    .frame(minHeight: SleepMetrics.nameHitHeight, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .accessibilityLabel(Text(SleepCopy.pianoName))
            .accessibilityIdentifier("sleep.piano.name")
            Spacer(minLength: 0)
        }
    }

    private var sliderRow: some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: "speaker.fill")
                .font(Typography.micro)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            SleepMiniSlider(level: level,
                            tint: isOn ? Palette.accent : Palette.secondaryText,
                            identifier: "sleep.piano.level",
                            accessibilityLabel: SleepCopy.soundAccessibilityLabel(
                                SleepCopy.pianoName, category: model.selectedCategoryName)) { newValue in
                Task { await model.setPianoLevel(newValue) }
            }
        }
        .frame(height: SleepMetrics.miniSliderRowHeight)
    }

    private var cardShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
    }

    private var cardBackground: Color {
        isOn ? Palette.accentFill.opacity(SleepMetrics.selectedFillOpacity) : Palette.surface
    }

    private var cardBorder: some View {
        cardShape
            .strokeBorder(isOn ? Palette.accent.opacity(SleepMetrics.selectedStrokeOpacity) : Color.clear,
                          lineWidth: isOn ? 1 : 0)
    }
}

/// 钢琴分类下方的一行状态/动作（当前曲、下一首、顺序/随机）；样式沿用现有 caption/文字按钮。
@MainActor
struct SleepPianoControls: View {
    let model: SleepModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            if let currentText = model.pianoCurrentText {
                Text(currentText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("sleep.piano.current")
            } else if model.pianoIsPreparing {
                Text(SleepCopy.pianoLoading)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier("sleep.piano.loading")
            } else if !model.piano.hasPlaylist {
                Text(SleepCopy.pianoEmpty)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier("sleep.piano.empty")
            }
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
                .accessibilityIdentifier("sleep.piano.next")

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
                .accessibilityIdentifier("sleep.piano.nextBatch")

                Button {
                    Haptics.tabChanged()
                    let next: SleepPianoMode = model.piano.mode == .sequential ? .shuffle : .sequential
                    Task { await model.setPianoMode(next) }
                } label: {
                    Text(model.pianoModeText)
                        .font(Typography.caption.weight(.medium))
                        .foregroundStyle(Palette.accent)
                        .frame(minHeight: SleepMetrics.hitSide)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.jzPress)
                .accessibilityLabel(Text(SleepCopy.pianoModeButton(model.pianoModeText)))
                .accessibilityIdentifier("sleep.piano.mode")

                if model.piano.total > 0, model.piano.position > 0 {
                    Text(SleepCopy.pianoPosition(model.piano.position, model.piano.total))
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .monospacedDigit()
                        .accessibilityIdentifier("sleep.piano.position")
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
