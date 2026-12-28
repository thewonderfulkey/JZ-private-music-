import SwiftUI
import JZCore
import JZUI

/// 下载页三点菜单（T43）：**应用内浮层**，替代 SwiftUI `Menu`。
///
/// 为什么不用系统 `Menu`：系统菜单本体是一个高于 normal 层的临时窗口，点「导入本地音乐」瞬间它还在退场；
/// 这时 present 系统文件选择器会被 UIKit 忽略（UI #39 复现），上一轮只能用"等高层窗口消失"兜底
/// （最长 1.5s → 真机点击到选择器约 2 秒的延迟，老板 T43 反馈）。改成同一窗口里的浮层后没有临时窗口，
/// 点项即关浮层、立刻 present，零等待。标识 `downloads.import` / `downloads.writebackSelected` 保留。
@MainActor
struct DownloadMoreMenu: View {
    let writebackCount: Int
    let onImport: () -> Void
    let onImportAppFolder: () -> Void
    let onWriteback: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.black.opacity(0.18)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { onDismiss() }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 0) {
                menuRow(title: LocalImportCopy.importsMenuTitle,
                        systemImage: "square.and.arrow.down",
                        identifier: "downloads.import",
                        action: onImport)
                Divider()
                    .opacity(0.3)
                    .padding(.horizontal, 12)
                // T48（2026-12-28 老板拍板 A）：App 自己 Documents 里的音频直接列出导入，
                // 不经系统选择器整批复制（asCopy 选 690 首会拖很久/不回调）。
                menuRow(title: LocalImportCopy.appFolderMenuTitle,
                        systemImage: "folder",
                        identifier: "downloads.importAppFolder",
                        action: onImportAppFolder)
                if writebackCount > 0 {
                    Divider()
                        .opacity(0.3)
                        .padding(.horizontal, 12)
                    menuRow(title: "写回所选 \(writebackCount) 首",
                            systemImage: "square.and.arrow.down.on.square",
                            identifier: "downloads.writebackSelected",
                            action: onWriteback)
                }
            }
            .padding(.vertical, 6)
            .frame(width: 250, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Palette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5)
            )
            .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
            .padding(.leading, 12)
            .padding(.top, 4)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("downloads.menu")
        }
    }

    private func menuRow(title: String, systemImage: String,
                         identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: Spacing.s) {
                Image(systemName: systemImage)
                Text(title)
                Spacer(minLength: 0)
            }
            .font(Typography.body)
            .foregroundStyle(Palette.primaryText)
            .padding(.horizontal, 14)
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier(identifier)
    }
}
