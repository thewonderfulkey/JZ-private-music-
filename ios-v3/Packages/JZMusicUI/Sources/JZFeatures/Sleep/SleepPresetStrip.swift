import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 组合横滑条（内置 6 套 + 自定义在前；最后是保存当前混音的虚线卡）。
///
/// 只读 `SleepModel.presets`；点卡应用、点 ✕ 删除（无二次确认，旧行为）、点保存卡弹命名弹窗。
/// U63 视觉对齐旧版：卡 148×78 / 圆角 12 / 内边距 12、选中朱砂底纸色字、自定义卡带 `person.fill`、
/// 保存卡 `plus.circle.fill` + 朱砂虚线 [4,3]。
@MainActor
struct SleepPresetStrip: View {
    let model: SleepModel
    let onSave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                Text(SleepCopy.presetsTitle)
                    .font(Typography.sectionTitle)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Spacing.s)
                Text(SleepCopy.presetsHint)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
            }
            .padding(.horizontal, Spacing.l)
            ScrollView(.horizontal) {
                HStack(spacing: Spacing.m) {
                    ForEach(model.presets) { preset in
                        SleepPresetCard(model: model, preset: preset)
                    }
                    if model.canSavePreset {
                        saveCard
                    }
                }
                .padding(.horizontal, Spacing.l)
                .padding(.vertical, Spacing.xs)
            }
            .scrollIndicators(.hidden)
            // 先声明容器元素再挂 id：避免容器 id 继承给每张卡/删除按钮、盖掉 `sleep.preset.*`。
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("sleep.preset.strip")
        }
    }

    private var saveCard: some View {
        Button(action: onSave) {
            VStack(spacing: Spacing.xs) {
                Image(systemName: "plus.circle.fill")
                    .font(Typography.title)
                    .foregroundStyle(Palette.accent)
                    .accessibilityHidden(true)
                Text(SleepCopy.presetSaveCard)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(SleepMetrics.nameMinScale)
            }
            .frame(width: SleepMetrics.presetCardWidth, height: SleepMetrics.presetCardHeight)
            .overlay(
                RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                    .strokeBorder(Palette.accent.opacity(SleepMetrics.selectedStrokeOpacity),
                                  style: StrokeStyle(lineWidth: 1, dash: SleepMetrics.saveCardDash))
            )
            .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel(SleepCopy.presetSaveCard)
        .accessibilityIdentifier("sleep.preset.save")
    }
}

/// 单张组合卡：名字（+ 自定义 `person.fill`）+ 副行；自定义卡右上角带 ✕（点 ✕ 只删除、不触发应用）。
@MainActor
private struct SleepPresetCard: View {
    let model: SleepModel
    let preset: SleepPreset

    private var isSelected: Bool { model.presetIsSelected(preset) }
    private var caption: String { model.presetCaption(preset) }
    private var cardLabel: String {
        SleepCopy.soundAccessibilityLabel(preset.name, category: caption)
    }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Button {
                Haptics.success()
                Task { await model.applyPreset(preset.id) }
            } label: {
                cardContent
            }
            .buttonStyle(.jzPress)
            .accessibilityLabel(Text(cardLabel))
            .accessibilityIdentifier("sleep.preset.\(preset.id.rawValue)")
            if preset.isCustom {
                deleteButton
            }
        }
        .frame(width: SleepMetrics.presetCardWidth, height: SleepMetrics.presetCardHeight)
    }

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack(spacing: Spacing.xs) {
                Text(preset.name)
                    .font(Typography.body.weight(.semibold))
                    .foregroundStyle(isSelected ? Palette.onAccent : Palette.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(SleepMetrics.nameMinScale)
                if preset.isCustom {
                    Image(systemName: "person.fill")
                        .font(Typography.micro)
                        .foregroundStyle(isSelected ? Palette.onAccent : Palette.secondaryText)
                        .opacity(SleepMetrics.customBadgeOpacity)
                        .accessibilityHidden(true)
                }
            }
            Text(caption)
                .font(Typography.caption)
                .foregroundStyle(isSelected
                                 ? Palette.onAccent.opacity(SleepMetrics.captionDimOpacity)
                                 : Palette.secondaryText)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
        }
        .padding(.trailing, preset.isCustom ? SleepMetrics.presetDeleteReserve : 0)
        .padding(Spacing.m)
        .frame(width: SleepMetrics.presetCardWidth, height: SleepMetrics.presetCardHeight,
               alignment: .topLeading)
        .background(isSelected ? Palette.accentFill : Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Radius.card, style: .continuous))
    }

    private var deleteButton: some View {
        Button {
            Haptics.warning()
            Task { await model.deletePreset(preset.id) }
        } label: {
            Image(systemName: "xmark.circle.fill")
                .font(Typography.subtitle)
                .foregroundStyle(isSelected ? Palette.onAccent : Palette.secondaryText)
                .frame(width: SleepMetrics.deleteHitSide, height: SleepMetrics.deleteHitSide)
                .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel(Text(SleepCopy.deletePresetLabel(preset.name)))
        .accessibilityIdentifier("sleep.preset.delete.\(preset.id.rawValue)")
    }
}
