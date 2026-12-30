import SwiftUI
import JZCore
import JZUI

/// 助眠页右上下载/存储菜单（FR-SLEEP-005；标题文案在 `SleepCopy`）。
///
/// 三个动作都只转发给 `SleepModel`：整类下载、清播放缓存、删全部下载（仅当有下载项；无二次确认，旧行为）。
/// 菜单项在系统 UIMenu 里可能不暴露 identifier，UI 用例同时按可见文案兜底匹配。
@MainActor
struct SleepLibraryMenu: View {
    let model: SleepModel

    private var isDownloading: Bool { !model.snapshot.assets.downloading.isEmpty }
    private var hasDownloads: Bool { !model.snapshot.assets.downloaded.isEmpty }

    var body: some View {
        Menu {
            // 钢琴只在线取流/缓存当前下一首，不提供整类下载入口。
            if model.selectedCategory != .piano {
                Button {
                    Haptics.success()
                    Task { await model.downloadCategory(model.selectedCategory) }
                } label: {
                    Label(SleepCopy.downloadCategoryTitle(model.selectedCategoryName),
                          systemImage: "arrow.down.to.line")
                }
                .accessibilityIdentifier("sleep.library.downloadCategory")
            }

            Button {
                Haptics.tabChanged()
                Task { await model.clearCache() }
            } label: {
                Label(SleepCopy.clearCacheTitle, systemImage: "trash")
            }
            .accessibilityIdentifier("sleep.library.clearCache")

            if hasDownloads {
                Button(role: .destructive) {
                    Task { await model.removeAllDownloads() }
                } label: {
                    Label(SleepCopy.removeAllDownloadsTitle, systemImage: "trash.fill")
                }
                .accessibilityIdentifier("sleep.library.removeAll")
            }
        } label: {
            Image(systemName: isDownloading ? "arrow.down.circle.fill" : "arrow.down.circle")
                .font(Typography.subtitle)
                .foregroundStyle(isDownloading ? Palette.accent : Palette.primaryText)
                .frame(width: SleepMetrics.hitSide, height: SleepMetrics.hitSide)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(SleepCopy.libraryMenuLabel))
        .accessibilityIdentifier("sleep.library.menu")
    }
}
