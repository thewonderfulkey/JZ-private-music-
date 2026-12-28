import Foundation
import SwiftUI
import JZCore
import JZDomain
import JZUI

/// App 内文件夹导入（T48，2026-12-28 老板拍板 A：恢复旧版 App 内文件夹导入）。
///
/// 为什么有这一页：系统选择器 `asCopy:true` 要把选中的文件先整批复制进 App 的 tmp Inbox 才回调；
/// 选 App 自己 Documents 里的备份（690 首 ≈ 27GB）时复制会拖几十秒到数分钟甚至不回调、取消后残留
/// 半成品并让下一次选择器空白（KB-0026 2026-12-28）。App 自己的文件不需要经系统复制——直接列出来选。
///
/// 边界（与系统选择器导入同一套引擎，不新建第二套）：
/// - 候选 = Domain `LocalLibraryModel.folderCandidates`（Domain 扫描 App Documents 的音频并排除已入库路径），
///   视图不碰文件系统；只列未入库路径，已在曲库的同一首仍会在导入时按身份去重（最后统一报告）。
/// - 导入 = `onImport(urls)` → 下载页 `library.beginImport(urls)`（`ImportEngine.importFiles(urls)` 的
///   staged 路径：复制进 `Cache/ImportStaging` → 读标签 → 按身份去重 → 新的落库；不动源文件、不碰 Inbox）。
/// - 进度/结果由下载页随后弹出的 `ImportSheet` 展示：本页 `onImport` 后立刻 dismiss，下载页在
///   `onDismiss` 里再把 `showsImport` 置 true（避免两张 sheet 同时呈现/退场撞车）。
@MainActor
public struct AppFolderImportSheet: View {
    private let model: LocalLibraryModel
    private let onImport: ([URL]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selected: Set<String> = []

    public init(model: LocalLibraryModel, onImport: @escaping ([URL]) -> Void) {
        self.model = model
        self.onImport = onImport
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !model.folderCandidatesLoaded {
                    ProgressView()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityIdentifier("folderImport.loading")
                } else if model.folderCandidates.isEmpty {
                    emptyState
                } else {
                    summaryBar
                    list
                    bottomBar
                }
            }
            .background(Palette.background.ignoresSafeArea())
            .navigationTitle(LocalImportCopy.appFolderSheetTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(LocalImportCopy.close) { dismiss() }
                        .disabled(model.isImporting)
                        .accessibilityIdentifier("folderImport.close")
                }
            }
        }
        .task {
            // 每次打开重新扫一遍（上一次导入落库的文件会从候选里消失）。
            await model.refreshFolderCandidates()
        }
    }

    // MARK: - 摘要 + 全部导入

    private var summaryBar: some View {
        HStack(spacing: Spacing.s) {
            Text(LocalImportCopy.appFolderCountText(model.folderCandidates.count))
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("folderImport.count")
            Spacer(minLength: Spacing.s)
            Button {
                start(model.folderCandidates.map(\.url))
            } label: {
                Text(LocalImportCopy.appFolderImportAllTitle(model.folderCandidates.count))
                    .font(Typography.caption)
                    .foregroundStyle(Palette.onAccent)
                    .padding(.horizontal, Spacing.l)
                    .padding(.vertical, Spacing.s)
                    .background(Palette.accent)
                    .clipShape(Capsule())
                    .opacity(model.isImporting ? 0.5 : 1)
            }
            .buttonStyle(.jzPress)
            .disabled(model.isImporting)
            .accessibilityIdentifier("folderImport.importAll")
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
    }

    // MARK: - 列表

    private var list: some View {
        List {
            Section {
                ForEach(model.folderCandidates) { item in
                    row(item)
                }
            } header: {
                Text(LocalImportCopy.appFolderHint)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .textCase(nil)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Palette.background)
    }

    private func row(_ item: LocalImportCandidate) -> some View {
        let isSelected = selected.contains(item.id)
        return Button {
            toggle(item)
        } label: {
            HStack(spacing: Spacing.s) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(Typography.body)
                    .foregroundStyle(isSelected ? Palette.accent : Palette.secondaryText)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.fileName)
                        .font(Typography.body)
                        .foregroundStyle(Palette.primaryText)
                        .lineLimit(1)
                    Text(ByteText.text(item.bytes))
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier("folderImport.row")
        .accessibilityValue(isSelected ? "已选" : "未选")
    }

    // MARK: - 底栏（全选 + 导入所选）

    private var bottomBar: some View {
        HStack(spacing: Spacing.s) {
            Button(selected.count == model.folderCandidates.count
                   ? LocalImportCopy.appFolderDeselectAll
                   : LocalImportCopy.appFolderSelectAll) {
                toggleAll()
            }
            .font(Typography.caption)
            .foregroundStyle(Palette.accent)
            .padding(.horizontal, Spacing.l)
            .frame(minHeight: 44)
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("folderImport.selectAll")
            Text(LocalImportCopy.appFolderSelectedCountText(selected.count))
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityIdentifier("folderImport.selectedCount")
            Spacer(minLength: Spacing.s)
            Button {
                start(model.folderCandidates.filter { selected.contains($0.id) }.map(\.url))
            } label: {
                Text(LocalImportCopy.appFolderImportSelectedTitle(selected.count))
                    .font(Typography.body)
                    .foregroundStyle(Palette.surface)
                    .padding(.horizontal, Spacing.l)
                    .padding(.vertical, Spacing.s)
                    .background(Palette.accent)
                    .clipShape(Capsule())
                    .opacity(selected.isEmpty || model.isImporting ? 0.5 : 1)
            }
            .buttonStyle(.jzPress)
            .disabled(selected.isEmpty || model.isImporting)
            .accessibilityIdentifier("folderImport.importSelected")
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.s)
        .background(Palette.surface)
    }

    private var emptyState: some View {
        VStack(spacing: Spacing.s) {
            Image(systemName: "folder")
                .font(Typography.largeSymbol)
                .foregroundStyle(Palette.accent)
            Text(LocalImportCopy.appFolderEmpty)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Spacing.xl)
                .accessibilityIdentifier("folderImport.empty")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 选择

    private func toggle(_ item: LocalImportCandidate) {
        if selected.contains(item.id) {
            selected.remove(item.id)
        } else {
            selected.insert(item.id)
        }
    }

    private func toggleAll() {
        if selected.count == model.folderCandidates.count {
            selected.removeAll()
        } else {
            selected = Set(model.folderCandidates.map(\.id))
        }
    }

    /// 把选好的 URL 交给下载页：父层负责 `library.beginImport(urls)` 并在本页退场后打开进度/结果页。
    private func start(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        onImport(urls)
        dismiss()
    }
}
