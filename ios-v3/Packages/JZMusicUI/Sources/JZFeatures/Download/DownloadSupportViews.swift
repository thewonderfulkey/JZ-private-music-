import SwiftUI
import JZCore
import JZUI

/// 页面横幅：保存位置失败 / 下载被拒（文案只来自 `FailureCopy`）。
struct DownloadAlertBanner: View {
    private let alert: DownloadAlert
    private let onDismiss: () -> Void

    init(alert: DownloadAlert, onDismiss: @escaping () -> Void) {
        self.alert = alert
        self.onDismiss = onDismiss
    }

    var body: some View {
        HStack(spacing: Spacing.s) {
            Text(alert.text)
                .font(Typography.caption)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier(alert.identifier)
            Spacer(minLength: Spacing.s)
            Button(action: onDismiss) {
                Text("关闭")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.accent)
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("downloads.alert.close")
        }
        .padding(Spacing.m)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
        .padding(.horizontal, Spacing.l)
        .padding(.bottom, Spacing.s)
    }
}

/// 编辑态底部删除栏。
struct DownloadDeleteBar: View {
    private let count: Int
    private let isEnabled: Bool
    private let onDelete: () -> Void

    init(count: Int, isEnabled: Bool, onDelete: @escaping () -> Void) {
        self.count = count
        self.isEnabled = isEnabled
        self.onDelete = onDelete
    }

    var body: some View {
        HStack(spacing: Spacing.s) {
            Text("已选 \(count) 首")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("downloads.selectedCount")
            Spacer(minLength: Spacing.s)
            Button(action: onDelete) {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "trash")
                    Text(FailureCopy.downloadBatchDelete)
                }
                .font(Typography.body)
                .foregroundStyle(Palette.surface)
                .padding(.horizontal, Spacing.l)
                .padding(.vertical, Spacing.s)
                .background(Palette.accent)
                .clipShape(Capsule())
            }
            .buttonStyle(.jzPress)
            .disabled(!isEnabled)
            .opacity(isEnabled ? 1 : 0.4)
            .accessibilityIdentifier("downloads.deleteSelected")
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .background(Palette.surface)
    }
}

/// 批量删除二次确认（自绘，确认按钮可被 XCUITest 用标识定位）。
struct DownloadDeleteConfirm: View {
    private let onCancel: () -> Void
    private let onConfirm: () -> Void

    init(onCancel: @escaping () -> Void, onConfirm: @escaping () -> Void) {
        self.onCancel = onCancel
        self.onConfirm = onConfirm
    }

    var body: some View {
        ZStack {
            // U68：遮罩统一 0.45。
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture(perform: onCancel)
            VStack(spacing: Spacing.l) {
                Text(FailureCopy.downloadDeleteConfirm)
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                    .multilineTextAlignment(.center)
                HStack(spacing: Spacing.m) {
                    Button("取消", action: onCancel)
                        .jzSecondaryButton()
                        .accessibilityIdentifier("downloads.deleteCancel")

                    Button(FailureCopy.downloadDelete, action: onConfirm)
                        .jzDangerButton()
                        .accessibilityIdentifier("downloads.deleteConfirm")
                }
            }
            .padding(Spacing.l)
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.card))
            .padding(Spacing.xl)
        }
    }
}
