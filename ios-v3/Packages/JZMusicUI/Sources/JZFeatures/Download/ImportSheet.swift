import Foundation
import SwiftUI
import UniformTypeIdentifiers
import JZCore
import JZDomain
import JZUI

/// 导入本地音乐（FR-LIB-001）：文件选择器 + App 目录浏览两条入口，进度与结果同一份报告。
///
/// 只读 `LocalLibraryModel` 的投影、只发命令：拷文件 / 建记录 / 去重都在 Domain 侧（G20）。
@MainActor
public struct ImportSheet: View {
    private let model: LocalLibraryModel
    private let onClose: () -> Void

    @State private var isPickerPresented = false
    @State private var selectedPaths: Set<String> = []

    public init(model: LocalLibraryModel, onClose: @escaping () -> Void) {
        self.model = model
        self.onClose = onClose
    }

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.l) {
                    pickerSection
                    appFolderSection
                    progressSection
                    resultSection
                }
                .padding(Spacing.l)
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle("导入本地音乐")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭", action: onClose)
                        .accessibilityIdentifier("import.close")
                }
            }
        }
        .fileImporter(isPresented: $isPickerPresented,
                      allowedContentTypes: [.audio, .item],
                      allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls):
                Task { await model.importFiles(urls) }
            case .failure:
                model.alertText = FailureCopy.message(for: .unknown("import-picker"))
            }
        }
        .task {
            await model.start()
            await model.loadAppFolder()
        }
    }

    // MARK: - 选择文件导入

    private var pickerSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text("选择文件导入")
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("import.section.files")
            Text("从「文件」里挑音频：\(supportedExtensionText)")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
            Button {
                isPickerPresented = true
            } label: {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "folder.badge.plus")
                    Text("选择文件")
                }
                .font(Typography.body)
                .foregroundStyle(Palette.surface)
                .padding(.horizontal, Spacing.l)
                .padding(.vertical, Spacing.s)
                .background(Palette.accent)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("import.pickFile")
        }
    }

    private var supportedExtensionText: String {
        LocalLibraryPolicies.Import.supportedExtensions.keys.sorted().joined(separator: " / ")
    }

    // MARK: - 从 App 目录导入

    private var appFolderSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(spacing: Spacing.s) {
                Text("从 App 目录导入")
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityIdentifier("import.section.folder")
                Spacer(minLength: Spacing.s)
                Button {
                    Task { await model.loadAppFolder() }
                } label: {
                    Text("刷新")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.accent)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("import.folder.reload")
            }

            if model.appFolderFiles.isEmpty {
                Text("文件 App 里把歌放进「JZ 音乐」文件夹，这里会列出来")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier("import.folder.empty")
            } else {
                Button {
                    Task { await importSelected() }
                } label: {
                    Text("导入所选 \(selectedPaths.count) 首")
                        .font(Typography.body)
                        .foregroundStyle(Palette.surface)
                        .padding(.horizontal, Spacing.l)
                        .padding(.vertical, Spacing.s)
                        .background(Palette.accent)
                        .clipShape(Capsule())
                        .opacity(selectedPaths.isEmpty ? 0.4 : 1)
                }
                .buttonStyle(.plain)
                .disabled(selectedPaths.isEmpty)
                .accessibilityIdentifier("import.folder.import")

                ForEach(model.appFolderFiles) { candidate in
                    folderRow(candidate)
                }
            }
        }
    }

    private func folderRow(_ candidate: LocalImportCandidate) -> some View {
        let isSelected = selectedPaths.contains(candidate.id)
        return Button {
            toggle(candidate.id)
        } label: {
            HStack(spacing: Spacing.s) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(Typography.body)
                    .foregroundStyle(isSelected ? Palette.accent : Palette.secondaryText)
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text(candidate.fileName)
                        .font(Typography.body)
                        .foregroundStyle(Palette.primaryText)
                        .lineLimit(1)
                    Text(candidateSubtitle(candidate))
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                }
                Spacer(minLength: 0)
            }
            .padding(Spacing.m)
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.row))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("import.folder.row")
    }

    private func candidateSubtitle(_ candidate: LocalImportCandidate) -> String {
        candidate.container.fileExtension.uppercased() + " · " + ByteText.megabytes(candidate.bytes)
    }

    private func toggle(_ path: String) {
        if selectedPaths.contains(path) {
            selectedPaths.remove(path)
        } else {
            selectedPaths.insert(path)
        }
    }

    private func importSelected() async {
        let picked = model.appFolderFiles.filter { selectedPaths.contains($0.id) }
        guard !picked.isEmpty else { return }
        await model.importFromAppFolder(picked)
        selectedPaths.removeAll()
    }

    // MARK: - 进度

    @ViewBuilder
    private var progressSection: some View {
        if model.isImporting {
            VStack(alignment: .leading, spacing: Spacing.s) {
                ProgressView(value: model.importProgress?.fraction ?? 0)
                    .tint(Palette.accent)
                    .accessibilityIdentifier("import.progress")
                HStack(spacing: Spacing.s) {
                    Text(progressText)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .lineLimit(1)
                        .accessibilityIdentifier("import.progress.text")
                    Spacer(minLength: Spacing.s)
                    Button {
                        Task { await model.cancelImport() }
                    } label: {
                        Text("取消导入")
                            .font(Typography.caption)
                            .foregroundStyle(Palette.accent)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("import.cancel")
                }
            }
        }
    }

    private var progressText: String {
        let progress = model.importProgress
        var text = "\(progress?.finished ?? 0) / \(progress?.total ?? 0)"
        if let name = progress?.currentFileName, !name.isEmpty {
            text += " · " + name
        }
        return text
    }

    // MARK: - 结果

    @ViewBuilder
    private var resultSection: some View {
        if let report = model.lastImportReport {
            VStack(alignment: .leading, spacing: Spacing.s) {
                Text(report.summary)
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityIdentifier("import.report")
                ForEach(report.failures, id: \.fileName) { failure in
                    Text(failure.fileName + " · " + failure.reason.displayName)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .accessibilityIdentifier("import.failure")
                }
            }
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
                    Text("关闭")
                        .font(Typography.caption)
                        .foregroundStyle(Palette.accent)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("import.alert.close")
            }
            .padding(Spacing.m)
            .background(Palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: Radius.row))
        }
    }
}
