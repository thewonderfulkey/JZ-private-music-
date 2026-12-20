import SwiftUI
import JZDomain
import JZUI

/// 当前分类的 2 列声音网格（`LazyVGrid`；列数来自 `SleepMetrics`）。
@MainActor
struct SleepSoundGrid: View {
    let model: SleepModel
    let onOpenVolume: (SleepSound) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: Spacing.m, alignment: .top),
              count: SleepMetrics.gridColumns)
    }

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: Spacing.m) {
            ForEach(model.soundsInSelectedCategory) { sound in
                SleepTile(model: model,
                          sound: sound,
                          categoryName: model.selectedCategoryName,
                          onOpenVolume: onOpenVolume)
            }
        }
        .padding(.horizontal, Spacing.l)
        // U63：切分类时网格跟着 stateChange 过渡（Reduce Motion 直接切）。
        .animation(reduceMotion ? nil : .easeInOut(duration: SleepMetrics.stateAnimation),
                   value: model.selectedCategory)
    }
}
