import Foundation
import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 导入本地音乐（FR-LIB-001；文件夹导入）：
/// - 唯一入口「选择文件夹导入」：UIKit `UIDocumentPicker(forOpeningContentTypes: [.folder], asCopy: false)`
///   由 Platform 的 `FilePicking` 呈现（本视图不用 SwiftUI `.fileImporter`）；
///   选中后立即交给导入引擎，一次递归处理整个文件夹、不截断；
/// - 库目录内的文件就地认领（不复制、不改名、不删源），库外的逐首复制进 staging 再解析；
///   歌名/歌手/专辑/封面/歌词/时长由现有读标引擎识别；
/// - 进度按首更新（取回 / 导入两阶段）；报告置顶分组（真因 + 下一步）；取消不报错且有明确状态。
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
                    folderSection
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
        .task {
            await model.start()
        }
    }

    // MARK: - 选择文件夹导入（唯一入口）

    private var folderSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(LocalImportCopy.folderSectionTitle)
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("import.section.folder")
            Text(LocalImportCopy.folderHint)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
            Button {
                Task { await model.pickFolder() }
            } label: {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "folder.badge.plus")
                    Text(LocalImportCopy.folderButton)
                }
                .font(Typography.body)
                .foregroundStyle(Palette.surface)
                .padding(.horizontal, Spacing.l)
                .padding(.vertical, Spacing.s)
                .background(Palette.accent)
                .clipShape(Capsule())
                .opacity(model.isImporting ? 0.5 : 1)
            }
            .buttonStyle(.jzPress)
            .disabled(model.isImporting)
            .accessibilityIdentifier("import.pickFolder")
            if let folderName = model.selectedFolderName {
                Text(LocalImportCopy.selectedFolderLine(folderName))
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                    .accessibilityIdentifier("import.selectedFolder")
            }
        }
    }

    // MARK: - 进度

    @ViewBuilder
    private var progressSection: some View {
        if model.isImporting, let progress = model.importProgress {
            VStack(alignment: .leading, spacing: Spacing.s) {
                ProgressView(value: progress.fraction)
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
