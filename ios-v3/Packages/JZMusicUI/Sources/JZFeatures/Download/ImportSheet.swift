import Foundation
import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 导入本地音乐（FR-LIB-001；M8-6 T4）：
/// - 「选择文件」= 库外音频：UIKit `UIDocumentPicker(asCopy:true)` 由 Platform 的 `FilePicking` 呈现
///   （本视图不用 SwiftUI `.fileImporter`；asCopy:false 在 iOS 27.2.1 真机 didPick 不回调，见 DocumentPickerLive）；
///   返回的 URL 由导入引擎统一分类：App 内列表 URL 就地认领；选择器（asCopy:true）返回系统临时副本，
///   按库外处理、逐首复制进 staging 再解析；一次处理全部、不截断；
/// - 「App 内已有音乐」= 就地认领（App 内全部歌曲的入口）：只列未认领、不复制/不改名/不删原文件、支持全选/搜索；
///   全选后点「认领所选」，一次处理全部、不截断；
/// - 进度按首更新（取回 / 导入两阶段）；报告置顶分组（真因 + 下一步）；取消不报错且有明确状态。
@MainActor
public struct ImportSheet: View {
    private let model: LocalLibraryModel
    private let onClose: () -> Void

    @State private var selectedPaths: Set<String> = []
    @State private var searchText = ""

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
                    pickerSection
                    appFolderSection
                }
                .padding(.horizontal, Spacing.l)
                .padding(.top, Spacing.l)
                .padding(.bottom, selectedPaths.isEmpty ? Spacing.l : 96)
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
            .safeAreaInset(edge: .bottom) {
                if !selectedPaths.isEmpty {
                    claimBar
                }
            }
        }
        .interactiveDismissDisabled(model.isImporting)
        .task {
            await model.start()
            await model.loadAppFolder()
        }
        .onChange(of: model.appFolderFiles) { _, next in
            let ids = Set(next.map(\.id))
            selectedPaths = selectedPaths.intersection(ids)
        }
    }

    // MARK: - 选择文件导入（外部）

    private var pickerSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(LocalImportCopy.pickerSectionTitle)
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("import.section.files")
            Text(LocalImportCopy.pickerHint)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
            Button {
                Task { await model.pickFiles() }
            } label: {
                HStack(spacing: Spacing.xs) {
                    Image(systemName: "folder.badge.plus")
                    Text(LocalImportCopy.pickerButton)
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
            .accessibilityIdentifier("import.pickFile")
        }
    }

    // MARK: - App 内已有音乐（就地认领）

    private var appFolderSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(spacing: Spacing.s) {
                Text(LocalImportCopy.appFolderCountTitle(model.appFolderFiles.count))
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityIdentifier("import.section.folder")
                Spacer(minLength: Spacing.s)
                Button {
                    Task { await model.loadAppFolder() }
                } label: {
                    Text(LocalImportCopy.reload)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.accent)
                }
                .buttonStyle(.jzPress)
                .disabled(model.isImporting)
                .accessibilityIdentifier("import.folder.reload")
            }
            Text(LocalImportCopy.appFolderHint)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)

            if model.appFolderFiles.isEmpty {
                Text(LocalImportCopy.appFolderEmpty)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .padding(Spacing.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Palette.surface)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.row))
                    .accessibilityIdentifier("import.folder.empty")
            } else {
                searchField
                HStack(spacing: Spacing.s) {
                    Button {
                        toggleSelectAllVisible()
                    } label: {
                        Text(allVisibleSelected ? LocalImportCopy.clearSelection : LocalImportCopy.selectAll)
                            .font(Typography.caption)
                            .foregroundStyle(Palette.accent)
                    }
                    .buttonStyle(.jzPress)
                    .disabled(model.isImporting)
                    .accessibilityIdentifier("import.folder.selectAll")
                    Spacer(minLength: Spacing.s)
                    if !selectedPaths.isEmpty {
                        Text("已选 \(selectedPaths.count) 首")
                            .font(Typography.caption)
                            .foregroundStyle(Palette.secondaryText)
                            .accessibilityIdentifier("import.folder.selectedCount")
                    }
                }
                if visibleCandidates.isEmpty {
                    Text(LocalImportCopy.searchEmpty)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .padding(Spacing.m)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Palette.surface)
                        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
                        .accessibilityIdentifier("import.folder.searchEmpty")
                } else {
                    LazyVStack(spacing: Spacing.xs) {
                        ForEach(visibleCandidates) { candidate in
                            candidateRow(candidate)
                        }
                    }
                }
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Palette.secondaryText)
            TextField(LocalImportCopy.searchPlaceholder, text: $searchText)
                .font(Typography.body)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("import.folder.search")
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
    }

    private func candidateRow(_ candidate: LocalImportCandidate) -> some View {
        let selected = selectedPaths.contains(candidate.id)
        return JZRowShell(
            identifier: "import.folder.row",
            accessibilityLabel: "\(candidate.fileName)，\(selected ? "已选" : "未选")，\(candidateSubtitle(candidate))",
            delaysAction: false,
            action: { toggle(candidate) }
        ) {
            HStack(spacing: Spacing.s) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(Typography.body)
                    .foregroundStyle(selected ? Palette.accent : Palette.secondaryText)
                    .frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(candidate.fileName)
                        .font(Typography.body)
                        .foregroundStyle(Palette.primaryText)
                        .lineLimit(1)
                    Text(candidateSubtitle(candidate))
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                }
                Spacer(minLength: Spacing.s)
            }
            .padding(.horizontal, Spacing.s)
            .padding(.vertical, Spacing.xs)
            .contentShape(Rectangle())
        }
        .frame(maxWidth: .infinity)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
        .disabled(model.isImporting)
    }

    private func candidateSubtitle(_ candidate: LocalImportCandidate) -> String {
        let ext = candidate.container.fileExtension.uppercased()
        let size = candidate.bytes > 0 ? ByteText.megabytes(candidate.bytes) : "0 B"
        return "\(ext) · \(size)"
    }

    private var claimBar: some View {
        HStack(spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text("已选 \(selectedPaths.count) 首")
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                Text(LocalImportCopy.claimHint)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: Spacing.s)
            Button {
                Task { await importSelected() }
            } label: {
                Text(LocalImportCopy.claimButtonTitle(count: selectedPaths.count))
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
            .accessibilityIdentifier("import.folder.import")
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .background(Palette.surface.ignoresSafeArea(edges: .bottom))
    }

    private var visibleCandidates: [LocalImportCandidate] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return model.appFolderFiles }
        return model.appFolderFiles.filter { $0.fileName.localizedCaseInsensitiveContains(query) }
    }

    private var allVisibleSelected: Bool {
        let visible = visibleCandidates
        return !visible.isEmpty && visible.allSatisfy { selectedPaths.contains($0.id) }
    }

    private func toggle(_ candidate: LocalImportCandidate) {
        if selectedPaths.contains(candidate.id) {
            selectedPaths.remove(candidate.id)
        } else {
            selectedPaths.insert(candidate.id)
        }
    }

    private func toggleSelectAllVisible() {
        let visible = visibleCandidates
        if allVisibleSelected {
            for candidate in visible { selectedPaths.remove(candidate.id) }
        } else {
            for candidate in visible { selectedPaths.insert(candidate.id) }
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
