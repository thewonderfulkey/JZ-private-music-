import SwiftUI
import JZDomain
import JZUI

/// 8 个分类胶囊横滑条（顺序 = `SleepSnapshot.categories`，默认自然）。
///
/// 只改 `SleepModel.selectedCategory`（展示态），不写引擎；胶囊标识 `sleep.category.<id>`。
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
            // U63：分类切换 stateChange 过渡（旧版同款；Reduce Motion 直接切）。
            .animation(reduceMotion ? nil : .easeInOut(duration: SleepMetrics.stateAnimation),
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
            model.selectedCategory = category.id
        } label: {
            HStack(spacing: Spacing.xs) {
                Image(systemName: category.symbol)
                    .font(Typography.caption)
                    .accessibilityHidden(true)
                Text(category.name)
                    .font(Typography.subtitle.weight(selected ? .semibold : .regular))
                    .lineLimit(1)
            }
            .foregroundStyle(selected ? Palette.onAccent : Palette.secondaryText)
            .padding(.horizontal, Spacing.m)
            .frame(minHeight: SleepMetrics.categoryCapsuleMinHeight)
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
