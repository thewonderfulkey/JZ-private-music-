import Foundation
import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 导入本地音乐页（FR-LIB-001；多选文件导入，T49 恢复 T31 前口径）：
/// - 下载页三点菜单/空态先打开本页；用户在本页点「选择文件」才由 Platform 的 `FilePicking`
///   弹系统多选文件选择器（UIKit `[.audio, .item]` + `asCopy: true`；本视图不用 SwiftUI `.fileImporter`）；
///   选中后立即交给导入引擎，一次处理选中的全部文件、不截断；取消选择留在本页、不报错；
/// - 系统返回的 Inbox/tmp 副本一律先复制进 staging 再解析；歌名/歌手/专辑/封面/歌词/时长由现有读标引擎识别；
/// - 进度按首更新（取回 / 导入两阶段）；报告置顶分组（真因 + 下一步）；取消不报错且有明确状态；
/// - 本页不自动弹选择器（无 autoPick）；页内「选择文件」唯一入口标识 `import.pickFiles`。
@MainActor
public struct ImportSheet: View {
    private let model: LocalLibraryModel
    private let onClose: () -> Void

    public init(model: LocalLibraryModel, onClose: @escaping () -> Void) {
        self.model = model
        self.onClose = onClose
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.l) {
                    progressSection
                    resultSection
                    fileSection
                }
                .padding(.horizontal, Spacing.l)
                .padding(.top, Spacing.l)
                .padding(.bottom, Spacing.l)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle(LocalImportCopy.screenTitle)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(LocalImportCopy.close, action: onClose)
                        .disabled(model.isImporting)
                        .accessibilityIdentifier("import.close")
                }
            }
        }
        .interactiveDismissDisabled(model.isImporting)
        .onAppear {
            // 每次打开导入页清掉上一次的「已取消选择」提示（T53）。
            model.clearPickerNotice()
        }
        .task {
            await model.start()
        }
    }

    // MARK: - 选择文件（唯一系统选择器入口；选中后立即导入）

    private var fileSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(LocalImportCopy.fileSectionTitle)
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("import.section.files")
            Text(LocalImportCopy.fileHint)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
            Button {
                Task { _ = await model.pickAndBeginImport() }
            } label: {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "doc.badge.plus")
                    Text(LocalImportCopy.fileButton)
                }
                .font(Typography.body)
                .foregroundStyle(Palette.surface)
                .padding(.horizontal, Spacing.l)
                .padding(.vertical, Spacing.s)
                .background(Palette.accent)
                .clipShape(Capsule())
                .opacity(model.isImporting || model.isPicking ? 0.5 : 1)
            }
            .buttonStyle(.jzPress)
            .disabled(model.isImporting || model.isPicking)
            .accessibilityIdentifier("import.pickFiles")
            if model.isPicking {
                pickerWaitingNotice
            } else if model.pickerCancelled {
                Text(LocalImportCopy.pickerCancelledNotice)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier("import.picker.cancelled")
            }
            if let count = model.selectedFileCount {
                Text(LocalImportCopy.selectedFilesLine(count))
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier("import.selectedFiles")
            }
        }
    }

    // MARK: - 等待系统选择器 / 取回（T53 即时反馈）

    /// 点「选择文件」立刻出现；选择器在途、系统复制所选文件等回调期间都可见（选择器界面盖在它上面时不可见）。
    private var pickerWaitingNotice: some View {
        HStack(alignment: .top, spacing: Spacing.s) {
            ProgressView()
                .controlSize(.small)
            VStack(alignment: .leading, spacing: 2) {
                Text(LocalImportCopy.pickerWaitingText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityIdentifier("import.picker.waiting")
                Text(LocalImportCopy.pickerWaitingHint)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
            }
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
    }

    // MARK: - 进度

    @ViewBuilder
    private var progressSection: some View {
        if model.isImporting, let progress = model.importProgress {
            VStack(alignment: .leading, spacing: Spacing.s) {
                // T53：两阶段合并成一条连续进度（取回 0→50%，导入 50%→100%，不在交界归零）。
                ProgressView(value: progress.totalFraction)
                    .accessibilityIdentifier("import.progress")
                HStack(spacing: Spacing.s) {
                    Text(LocalImportCopy.progressText(phase: progress.phase.rawValue,
                                                      finished: progress.finished,
                                                      total: progress.total,
                                                      currentFileName: progress.currentFileName))
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                        .accessibilityIdentifier("import.progress.text")
                    Spacer(minLength: Spacing.s)
                    Button {
                        Task { await model.cancelImport() }
                    } label: {
                        Text(LocalImportCopy.cancelImport)
                            .font(Typography.caption)
                            .foregroundStyle(Palette.accent)
                    }
                    .buttonStyle(.jzPress)
                    .accessibilityIdentifier("import.cancel")
                }
            }
            .padding(Spacing.m)
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.row))
        }
    }

    // MARK: - 结果 / 失败提示

    @ViewBuilder
    private var resultSection: some View {
        if let report = model.lastImportReport {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text(LocalImportCopy.reportTitle)
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                Text(report.summary)
                    .font(Typography.body)
                    .foregroundStyle(report.failures.isEmpty && report.missedCount == 0 && report.overflowCount == 0
                                     ? Palette.primaryText : Palette.accent)
                    .accessibilityIdentifier("import.report")
                if report.cancelled {
                    Text(LocalImportCopy.cancelledNotice)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .accessibilityIdentifier("import.report.cancelled")
                }
                if let missed = report.missedNotice {
                    Text(missed)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .accessibilityIdentifier("import.report.missed")
                }
                if let overflow = report.overflowNotice {
                    Text(overflow)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .accessibilityIdentifier("import.report.overflow")
                }
                ForEach(report.failureGroups) { group in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(group.title)
                            .font(Typography.caption)
                            .foregroundStyle(Palette.primaryText)
                        Text(group.nextStep)
                            .font(Typography.caption)
                            .foregroundStyle(Palette.secondaryText)
                        ForEach(Array(group.entries.enumerated()), id: \.offset) { _, entry in
                            Text(LocalImportCopy.failureLine(fileName: entry.fileName,
                                                             reason: entry.reason,
                                                             detail: entry.detail))
                                .font(Typography.caption)
                                .foregroundStyle(Palette.secondaryText)
                                .accessibilityIdentifier("import.failure")
                        }
                    }
                }
            }
            .padding(Spacing.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.row))
        }
        if let alertText = model.alertText {
            HStack(spacing: Spacing.s) {
                Text(alertText)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityIdentifier("import.alert")
                Spacer(minLength: Spacing.s)
                Button {
                    model.dismissAlert()
                } label: {
                    Text(LocalImportCopy.close)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.accent)
                }
                .buttonStyle(.jzPress)
                .accessibilityIdentifier("import.alert.close")
            }
            .padding(Spacing.m)
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.row))
        }
    }
}
