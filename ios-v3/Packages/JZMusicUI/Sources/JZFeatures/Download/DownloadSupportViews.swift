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

/// 编辑态底部删除栏：正常态 = 已选计数 + 全选 + 删除所选；删除中替换为进度条。
struct DownloadDeleteBar: View {
    private let count: Int
    private let isEnabled: Bool
    private let allVisibleSelected: Bool
    private let deleteProgress: DownloadDeleteProgress?
    private let onToggleSelectAll: () -> Void
    private let onDelete: () -> Void

    init(count: Int,
         isEnabled: Bool,
         allVisibleSelected: Bool,
         deleteProgress: DownloadDeleteProgress?,
         onToggleSelectAll: @escaping () -> Void,
         onDelete: @escaping () -> Void) {
        self.count = count
        self.isEnabled = isEnabled
        self.allVisibleSelected = allVisibleSelected
        self.deleteProgress = deleteProgress
        self.onToggleSelectAll = onToggleSelectAll
        self.onDelete = onDelete
    }

    var body: some View {
        Group {
            if let deleteProgress {
                deleteProgressContent(deleteProgress)
            } else {
                editingContent
            }
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .background(Palette.surface)
    }

    private var editingContent: some View {
        HStack(spacing: Spacing.s) {
            Text("已选 \(count) 首")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityIdentifier("downloads.selectedCount")
            Spacer(minLength: Spacing.s)
            selectAllButton
            deleteButton
        }
    }

    /// 次级描边胶囊：与主删除按钮区分，44pt 命中。
    private var selectAllButton: some View {
        Button(action: onToggleSelectAll) {
            HStack(spacing: Spacing.xs) {
                Image(systemName: "checkmark.circle")
                Text(allVisibleSelected ? "取消全选" : "全选")
            }
            .font(Typography.body)
            .foregroundStyle(Palette.accent)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, Spacing.s)
            .frame(minHeight: 44)
            .background(Capsule().fill(Palette.surface))
            .overlay(Capsule().strokeBorder(Palette.accent.opacity(0.35), lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier("downloads.selectAll")
        .accessibilityLabel(allVisibleSelected ? "取消全选" : "全选")
    }

    private var deleteButton: some View {
        Button(action: onDelete) {
            HStack(spacing: Spacing.xs) {
                Image(systemName: "trash")
                Text(FailureCopy.downloadBatchDelete)
            }
            .font(Typography.body)
            .foregroundStyle(Palette.surface)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, Spacing.m)
            .padding(.vertical, Spacing.s)
            .background(Palette.accent)
            .clipShape(Capsule())
        }
        .buttonStyle(.jzPress)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
        .accessibilityIdentifier("downloads.deleteSelected")
    }

    private func deleteProgressContent(_ progress: DownloadDeleteProgress) -> some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            ProgressView(value: progress.fraction)
                .tint(Palette.accent)
                .accessibilityIdentifier("downloads.deleteProgress")
            Text("正在删除 \(progress.done)/\(progress.total)")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("downloads.deleteProgress.text")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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

/// T123（M8-26）：下载页分页底部「继续加载」行（旧版 v2.4.53 同款文案/交互，唯一窗口口径在 JZCore `DownloadListPaging`）。
/// 行露脸由调用点触发自动加载；按钮始终可点（同一窗口自动加载一次后手动继续）。
struct DownloadLoadMoreRow: View {
    let shown: Int
    let total: Int
    let hidden: Int
    let onLoadMore: () -> Void

    var body: some View {
        VStack(spacing: Spacing.xs) {
            Text("已显示 \(shown) / \(total) 首")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("downloads.paging")
            Button(action: onLoadMore) {
                Label("继续加载 \(min(DownloadListPaging.pageStep, hidden)) 首（还有 \(hidden) 首没显示）",
                      systemImage: "arrow.down.circle")
                    .font(Typography.subtitle)
                    .padding(.horizontal, Spacing.m)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(Palette.surface))
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("downloads.loadMore")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.m)
    }
}
