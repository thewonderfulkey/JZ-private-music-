import SwiftUI
import JZCore
import JZUI

/// 下载页三点菜单（T43）：**应用内浮层**，替代 SwiftUI `Menu`。
///
/// 为什么不用系统 `Menu`：系统菜单本体是一个高于 normal 层的临时窗口，点「导入本地音乐」瞬间它还在退场；
/// 这时呈现导入页/系统选择器会被 UIKit 忽略（UI #39 复现）。改成同一窗口里的浮层后没有临时窗口，
/// 点项即关浮层、立刻打开导入页，零等待。标识 `downloads.import` / `downloads.writebackSelected` 保留。
@MainActor
struct DownloadMoreMenu: View {
    let writebackCount: Int
    let losslessCount: Int
    let onImport: () -> Void
    let onWriteback: () -> Void
    let onLosslessUpgrade: () -> Void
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
                if writebackCount > 0 {
                    Divider()
                        .opacity(0.3)
                        .padding(.horizontal, 12)
                    menuRow(title: "写回所选 \(writebackCount) 首",
                            systemImage: "square.and.arrow.down.on.square",
                            identifier: "downloads.writebackSelected",
                            action: onWriteback)
                }
                if losslessCount > 0 {
                    Divider()
                        .opacity(0.3)
                        .padding(.horizontal, 12)
                    menuRow(title: "无损升级 \(losslessCount) 首",
                            systemImage: "arrow.triangle.2.circlepath",
                            identifier: "downloads.losslessUpgrade",
                            action: onLosslessUpgrade)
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
