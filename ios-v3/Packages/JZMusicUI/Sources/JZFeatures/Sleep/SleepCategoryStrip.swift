import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 8 个分类胶囊横滑条（顺序 = `SleepSnapshot.categories`，默认自然）。
///
/// 只改 `SleepModel.selectedCategory`（展示态）并触发一次后台预热（引擎不因预热改层/音量/phase/owner）；
/// 胶囊标识 `sleep.category.<id>`。
/// U63 视觉对齐旧版：13pt medium 文字 + 图标、内边距 12/7、选中朱砂底纸色字、未选浮纸底次文字；
/// 外层 44pt 命中区；切换动画走 `MotionPolicies.stateChangeDuration`（snappy 0.26；Reduce Motion 直切）。
@MainActor
struct SleepCategoryStrip: View {
    let model: SleepModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: Spacing.s) {
                ForEach(model.snapshot.categories) { category in
                    capsule(category)
                }
            }
            .padding(.horizontal, Spacing.l)
            .padding(.vertical, Spacing.xs)
            // U63/U64：分类切换 `stateChange` 过渡（旧版同款；Reduce Motion 直接切）。
            .animation(reduceMotion ? nil : .snappy(duration: MotionPolicies.stateChangeDuration),
                       value: model.selectedCategory)
        }
        .scrollIndicators(.hidden)
        // 先声明容器元素再挂 id：避免容器 id 继承给每个胶囊、盖掉 `sleep.category.<id>`。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("sleep.category.strip")
    }

    private func capsule(_ category: SleepCategory) -> some View {
        let selected = model.selectedCategory == category.id
        return Button {
            // 切分类只改展示态 + 后台预热该分类（不写引擎层/音量；见 SleepModel.selectCategory）。
            model.selectCategory(category.id)
        } label: {
            HStack(spacing: Spacing.xs) {
                Image(systemName: category.symbol)
                    .font(Typography.caption)
                    .accessibilityHidden(true)
                Text(category.name)
                    .font(Typography.caption.weight(.medium))
                    .lineLimit(1)
            }
            .foregroundStyle(selected ? Palette.onAccent : Palette.secondaryText)
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, SleepMetrics.categoryCapsuleVerticalPadding)
            .background(selected ? Palette.accentFill : Palette.surface)
            .clipShape(Capsule())
            .frame(minHeight: SleepMetrics.hitSide)
            .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityAddTraits(selected ? AccessibilityTraits.isSelected : AccessibilityTraits())
        .accessibilityIdentifier("sleep.category.\(category.id.rawValue)")
    }
}
