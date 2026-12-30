import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 当前分类的 2 列声音网格（`LazyVGrid`；列数/间距对齐旧版：列距 12、行距 16）。
/// T80：`钢琴`分类显示同款「助眠钢琴」卡 + 当前曲/下一首/顺序随机控制（不读 84 条静态目录）。
@MainActor
struct SleepSoundGrid: View {
    let model: SleepModel
    let onOpenVolume: (SleepSound) -> Void
    let onOpenPiano: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: Spacing.m, alignment: .top),
              count: SleepMetrics.gridColumns)
    }

    var body: some View {
        Group {
            if model.selectedCategory == .piano {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    SleepPianoTile(model: model, onOpen: onOpenPiano)
                    SleepPianoControls(model: model)
                }
            } else {
                LazyVGrid(columns: columns, alignment: .leading, spacing: Spacing.l) {
                    ForEach(model.soundsInSelectedCategory) { sound in
                        SleepTile(model: model,
                                  sound: sound,
                                  categoryName: model.selectedCategoryName,
                                  onOpenVolume: onOpenVolume)
                    }
                }
            }
        }
        .padding(.horizontal, Spacing.l)
        // U63/U64：切分类时网格跟着旧版 `stateChange`（snappy 0.26）过渡；Reduce Motion 直接切。
        .animation(reduceMotion ? nil : .snappy(duration: MotionPolicies.stateChangeDuration),
                   value: model.selectedCategory)
    }
}
