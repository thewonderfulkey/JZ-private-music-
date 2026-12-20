import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 单个环境音卡片（2 列网格单元；FR-SLEEP-002）。
///
/// - 左侧 52pt 图标块是开关（`sleep.tile.<id>.toggle`）；准备中/下载中显示 spinner；
/// - 名字是按钮（`sleep.tile.<id>.name`，点开音量/下载弹层，不直接下载）；
/// - 卡内滑杆始终可调（未开层也能先调；`sleep.tile.<id>.level`）；
/// - 下载完成徽标用 `Palette.accent`（`sleep.tile.<id>.downloaded`）。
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
        HStack(spacing: Spacing.s) {
            toggleButton
            VStack(alignment: .leading, spacing: Spacing.xs) {
                nameRow
                SleepLevelSlider(level: level,
                                 identifier: "sleep.tile.\(sound.id.rawValue).level",
                                 accessibilityLabel: SleepCopy.soundAccessibilityLabel(sound.name,
                                                                                       category: categoryName)) { newValue in
                    Task { await model.setLevel(sound.id, newValue) }
                }
            }
        }
        .padding(Spacing.s)
        .frame(maxWidth: .infinity, minHeight: SleepMetrics.tileMinHeight, alignment: .leading)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card))
        .overlay(cardBorder)
        // 整卡作为容器元素（不合并）：开关/名字/滑杆/下载徽标各自可读可点，避免旧「点卡片中心没反应」误报。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sleep.tile.\(sound.id.rawValue)")
    }

    // MARK: - 左侧开关

    private var showsSpinner: Bool { isPreparing || isDownloading }

    private var toggleButton: some View {
        Button {
            // U64（旧版 SleepView 同款）：关掉一层 tabChanged；打开一层 success。
            if isOn { Haptics.tabChanged() } else { Haptics.success() }
            Task { await model.toggleLayer(sound.id) }
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: Radius.row)
                    .fill(isOn ? Palette.accentFill : Palette.background)
                if showsSpinner {
                    ProgressView()
                        .tint(isOn ? Palette.onAccent : Palette.secondaryText)
                } else {
                    Image(systemName: sound.symbol)
                        .font(Typography.sectionTitle)
                        .foregroundStyle(isOn ? Palette.onAccent : Palette.secondaryText)
                }
            }
            .frame(width: SleepMetrics.tileIconSide, height: SleepMetrics.tileIconSide)
            .contentShape(RoundedRectangle(cornerRadius: Radius.row))
        }
        .buttonStyle(.jzPress)
        .accessibilityLabel(SleepCopy.toggleLayerLabel(sound.name, isOn: isOn))
        .accessibilityValue(SleepCopy.soundAccessibilityValue(isOn: isOn, level: level))
        .accessibilityIdentifier("sleep.tile.\(sound.id.rawValue).toggle")
    }

    // MARK: - 名字 + 下载徽标

    private var nameRow: some View {
        HStack(spacing: Spacing.xs) {
            Button {
                onOpenVolume(sound)
            } label: {
                Text(sound.name)
                    .font(Typography.subtitle.weight(isOn ? .semibold : .regular))
                    .foregroundStyle(Palette.primaryText)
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
                    .font(Typography.micro)
                    .foregroundStyle(Palette.accent)
                    .accessibilityLabel(SleepCopy.downloadedBadgeLabel)
                    .accessibilityIdentifier("sleep.tile.\(sound.id.rawValue).downloaded")
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - 选中样式（令牌全部来自 Palette）

    private var cardBackground: Color {
        isOn ? Palette.accentFill.opacity(SleepMetrics.selectedFillOpacity) : Palette.surface
    }

    private var cardBorder: some View {
        RoundedRectangle(cornerRadius: Radius.card)
            .stroke(isOn ? Palette.accent.opacity(SleepMetrics.selectedStrokeOpacity) : Color.clear,
                    lineWidth: isOn ? 1 : 0)
    }
}
