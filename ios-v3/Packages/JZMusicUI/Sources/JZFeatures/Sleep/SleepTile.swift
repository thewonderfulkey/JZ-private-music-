import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 单个环境音卡片（2 列网格单元；FR-SLEEP-002；U63 视觉对齐旧版 `SleepTile`）。
///
/// - 左侧 52pt 色块（占满整卡高度、贴合左缘；开=朱砂 + 纸色图标，关=浮纸与卡底同色）是开关
///   （`sleep.tile.<id>.toggle`）；准备中/下载中显示 spinner；
/// - 名字 13pt（开 semibold 主文字 / 关 regular 次文字）是按钮（`sleep.tile.<id>.name`，点开音量/下载弹层，不直接下载）；
/// - 卡内 11pt 圆点迷你滑杆始终可调（未开层也能先调；`sleep.tile.<id>.level`）；
/// - 下载完成徽标（`sleep.tile.<id>.downloaded`）。
@MainActor
struct SleepTile: View {
    let model: SleepModel
    let sound: SleepSound
    let categoryName: String
    let onOpenVolume: (SleepSound) -> Void

    private var isOn: Bool { model.isOn(sound.id) }
    private var isPreparing: Bool { model.isPreparing(sound.id) }
    private var isDownloading: Bool { model.isDownloading(sound.id) }
    private var isDownloaded: Bool { model.isDownloaded(sound.id) }
    private var level: Float { model.level(sound.id) }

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
        // 整卡作为容器元素（不合并）：开关/名字/滑杆/下载徽标各自可读可点，避免旧「点卡片中心没反应」误报。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sleep.tile.\(sound.id.rawValue)")
    }

    // MARK: - 右侧：名字 + 下载徽标 + 滑杆

    private var textColumn: some View {
        VStack(alignment: .leading, spacing: SleepMetrics.tileTextSpacing) {
            nameRow
            sliderRow
        }
        .padding(.horizontal, SleepMetrics.tileTextPaddingH)
        .padding(.vertical, SleepMetrics.tileTextPaddingV)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 左侧 52 色块开关

    private var showsSpinner: Bool { isPreparing || isDownloading }

    private var toggleButton: some View {
        Button {
            // U64（旧版 SleepView 同款）：关掉一层 tabChanged；打开一层 success。
            if isOn { Haptics.tabChanged() } else { Haptics.success() }
            Task { await model.toggleLayer(sound.id) }
        } label: {
            ZStack {
                Rectangle()
                    .fill(isOn ? Palette.accentFill : Palette.surface)
                if showsSpinner {
                    ProgressView()
                        .tint(isOn ? Palette.onAccent : Palette.secondaryText)
                } else {
                    Image(systemName: sound.symbol)
                        // 旧版瓦片图标 20pt regular；现有令牌里固定图标字号是 `tabIcon`（19 regular）；
                        // 专属图标令牌需改 JZUI `DesignTokens`（不在本批写入范围）。
                        .font(Typography.tabIcon)
                        .foregroundStyle(isOn ? Palette.onAccent : Palette.secondaryText)
                }
            }
            .frame(width: SleepMetrics.tileIconSide)
            .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel(SleepCopy.toggleLayerLabel(sound.name, isOn: isOn))
        .accessibilityValue(isPreparing
            ? SleepCopy.soundLoadingAccessibilityValue(isOn: isOn)
            : SleepCopy.soundAccessibilityValue(isOn: isOn, level: level))
        .accessibilityIdentifier("sleep.tile.\(sound.id.rawValue).toggle")
    }

    // MARK: - 名字 + 下载徽标

    private var nameRow: some View {
        HStack(spacing: Spacing.xs) {
            Button {
                onOpenVolume(sound)
            } label: {
                Text(sound.name)
                    .font(Typography.caption.weight(isOn ? .semibold : .regular))
                    .foregroundStyle(isOn ? Palette.primaryText : Palette.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(SleepMetrics.nameMinScale)
                    .frame(minHeight: SleepMetrics.nameHitHeight, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .accessibilityLabel(Text(sound.name))
            .accessibilityIdentifier("sleep.tile.\(sound.id.rawValue).name")
            if isDownloaded {
                Image(systemName: "checkmark.circle.fill")
                    .font(Typography.micro.weight(.bold))
                    .foregroundStyle(Palette.accent)
                    .accessibilityLabel(SleepCopy.downloadedBadgeLabel)
                    .accessibilityIdentifier("sleep.tile.\(sound.id.rawValue).downloaded")
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - 卡内迷你滑杆（旧版 speaker.fill + MiniSlider）

    private var sliderRow: some View {
        HStack(spacing: Spacing.xs) {
            Image(systemName: "speaker.fill")
                .font(Typography.micro)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            SleepMiniSlider(level: level,
                            tint: isOn ? Palette.accent : Palette.secondaryText,
                            identifier: "sleep.tile.\(sound.id.rawValue).level",
                            accessibilityLabel: SleepCopy.soundAccessibilityLabel(sound.name,
                                                                                  category: categoryName)) { newValue in
                Task { await model.setLevel(sound.id, newValue) }
            }
        }
        .frame(height: SleepMetrics.miniSliderRowHeight)
    }

    // MARK: - 选中样式（令牌全部来自 Palette；旧版 0.10 底 + 0.45 描边）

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
