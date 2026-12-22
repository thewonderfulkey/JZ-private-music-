import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 导入歌单（M8-6 IMP）：设置 → 歌单 → 导入歌单（老板拍板的唯一导入入口）。
///
/// 结构对齐旧版 `ImportPlaylistView`：粘贴框 + 从剪贴板粘贴 + 导入按钮 + 进度 + 成功/失败提示 +
/// 支持范围说明 + 已导入列表（单删确认 / 清空确认）。
/// - 只读 `PlaylistImportModel`（引擎投影）并转发命令；不构造引擎、不读文件、不联网（G20/G22）；
/// - 文案全部来自 `PlaylistImportCopy`（正常态）/`FailureCopy`（失败态）（G15）；
/// - 导入成功只入库 + 提示，不自动播放、不跳详情（老板拍板）；
/// - 标识：`screen.playlistImport`（导航标题）+ `import.playlist.*`。
@MainActor
public struct ImportPlaylistScreen: View {
    private let model: PlaylistImportModel

    @State private var pendingConfirm: PendingConfirm?
    @State private var showingConfirm = false
    @State private var confirmTitle = ""
    @State private var confirmMessage = ""
    @State private var confirmActionTitle = ""

    public init(model: PlaylistImportModel) {
        self.model = model
    }

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                inputSection
                supportCard
                importedCard
            }
            .padding(.horizontal, Spacing.l)
            .padding(.top, Spacing.s)
            .padding(.bottom, Spacing.xl)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.background.ignoresSafeArea())
        .navigationTitle(PlaylistImportCopy.importTitle)
        .navigationBarTitleDisplayMode(.inline)
        // 容器标识：与 `discover.section.*` 同法（`.contain` 保留子节点可查/可点）。
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen.playlistImport")
        .task {
            model.clearNotices()
            await model.start()
        }
        .confirmationDialog(confirmTitle, isPresented: $showingConfirm,
                            titleVisibility: .visible) {
            Button(confirmActionTitle, role: .destructive) {
                confirmPending()
            }
            Button(PlaylistImportCopy.cancelAction, role: .cancel) {
                pendingConfirm = nil
            }
        } message: {
            Text(confirmMessage)
        }
    }

    // MARK: - 链接输入 + 粘贴 + 导入 + 进度/结果

    private var inputSection: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            TextField(PlaylistImportCopy.pastePlaceholder, text: linkBinding, axis: .vertical)
                .lineLimit(3...6)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .padding(Spacing.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Palette.surface)
                .clipShape(RoundedRectangle(cornerRadius: Radius.row))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.row)
                        .strokeBorder(Palette.secondaryText.opacity(0.18), lineWidth: 0.5)
                }
                .accessibilityIdentifier("import.playlist.input")

            HStack(spacing: Spacing.s) {
                Button {
                    Task { await model.pasteFromClipboard() }
                } label: {
                    Text(PlaylistImportCopy.pasteFromClipboard)
                        .font(Typography.caption.weight(.semibold))
                        .foregroundStyle(Palette.accent)
                        .padding(.horizontal, Spacing.m)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.jzPress)
                .disabled(model.isImporting)
                .accessibilityIdentifier("import.playlist.paste")

                Spacer(minLength: 0)

                importButton
            }

            if model.isImporting {
                progressRow
            }
            if let alertText = model.alertText {
                statusRow(alertText, kind: .failure, identifier: "import.playlist.error")
            }
            if let successText = model.successText {
                statusRow(successText, kind: .success, identifier: "import.playlist.success")
            }
        }
    }

    private var linkBinding: Binding<String> {
        Binding(get: { model.linkText },
                set: { model.linkText = $0 })
    }

    private var importButton: some View {
        Button {
            Task { await model.importLink() }
        } label: {
            Group {
                if model.isImporting {
                    ProgressView()
                        .tint(importButtonText)
                } else {
                    Text(PlaylistImportCopy.importButton)
                        .font(Typography.body.weight(.semibold))
                }
            }
            .foregroundStyle(importButtonText)
            .padding(.horizontal, Spacing.l)
            .frame(minHeight: 44)
            .background(Capsule().fill(importButtonFill))
            .contentShape(Capsule())
        }
        .buttonStyle(.jzPress)
        .disabled(!model.canImport)
        .accessibilityLabel(Text(PlaylistImportCopy.importButton))
        .accessibilityIdentifier("import.playlist.submit")
    }

    private var importButtonFill: Color {
        model.canImport ? Palette.accent : Palette.secondaryText.opacity(0.20)
    }

    private var importButtonText: Color {
        model.canImport ? Palette.onAccent : Palette.secondaryText
    }

    private var progressRow: some View {
        HStack(spacing: Spacing.s) {
            ProgressView()
                .tint(Palette.accent)
                .accessibilityHidden(true)
            Text(model.progressText)
                .font(Typography.caption)
                .foregroundStyle(Palette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("import.playlist.progress")
            Spacer(minLength: Spacing.s)
            Button {
                Task { await model.cancelImport() }
            } label: {
                Text(PlaylistImportCopy.cancelAction)
                    .font(Typography.caption.weight(.semibold))
                    .foregroundStyle(Palette.secondaryText)
                    .padding(.horizontal, Spacing.s)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .accessibilityIdentifier("import.playlist.cancel")
        }
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.xs)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
    }

    private enum StatusKind {
        case failure
        case success
    }

    private func statusRow(_ text: String, kind: StatusKind, identifier: String) -> some View {
        HStack(alignment: .top, spacing: Spacing.s) {
            Image(systemName: kind == .failure ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(Typography.caption)
                .foregroundStyle(kind == .failure ? Palette.warning : Palette.accent)
                .accessibilityHidden(true)
            Text(text)
                .font(Typography.caption)
                .foregroundStyle(Palette.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(identifier)
            Spacer(minLength: 0)
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.row))
    }

    // MARK: - 支持范围

    private var supportCard: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(PlaylistImportCopy.supportSectionTitle)
                .font(Typography.caption.weight(.semibold))
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("import.playlist.support.title")
            Text(PlaylistImportCopy.supportBody)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("import.playlist.support")
            Text(PlaylistImportCopy.privacyNote)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("import.playlist.privacy")
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card))
    }

    // MARK: - 已导入列表（单删确认 / 清空确认）

    private var importedCard: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(PlaylistImportCopy.importedSectionTitle(model.summaries.count))
                .font(Typography.caption.weight(.semibold))
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("import.playlist.listTitle")

            if model.summaries.isEmpty {
                Text(PlaylistImportCopy.importedEmpty)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .accessibilityIdentifier("import.playlist.empty")
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(model.summaries) { summary in
                        importedRow(summary)
                        if summary.id != model.summaries.last?.id {
                            Rectangle()
                                .fill(Palette.secondaryText.opacity(0.18))
                                .frame(height: 0.5)
                        }
                    }
                }
                clearButton
            }
        }
        .padding(Spacing.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface)
        .clipShape(RoundedRectangle(cornerRadius: Radius.card))
    }

    private func importedRow(_ summary: ImportedPlaylistSummary) -> some View {
        HStack(spacing: Spacing.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(summary.name)
                    .font(Typography.body)
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(1)
                Text(summary.metaLine)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("import.playlist.row")

            Button {
                presentDeleteConfirm(id: summary.id, name: summary.name)
            } label: {
                Image(systemName: "trash")
                    .font(Typography.caption)
                    .foregroundStyle(Palette.danger)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.jzPress)
            .disabled(model.isImporting)
            .accessibilityLabel(Text(PlaylistImportCopy.deleteAccessibilityLabel(summary.name)))
            .accessibilityIdentifier("import.playlist.row.delete")
        }
        .padding(.vertical, Spacing.xs)
    }

    private var clearButton: some View {
        Button {
            presentClearConfirm()
        } label: {
            Text(PlaylistImportCopy.clearButton(model.summaries.count))
                .font(Typography.caption.weight(.semibold))
                .foregroundStyle(Palette.danger)
                .padding(.horizontal, Spacing.m)
                .padding(.vertical, Spacing.s)
                .frame(minHeight: 44)
                .background(Capsule().fill(Palette.danger.opacity(0.10)))
                .overlay(Capsule().strokeBorder(Palette.danger.opacity(0.25), lineWidth: 0.5))
                .contentShape(Capsule())
        }
        .buttonStyle(.jzPress)
        .disabled(model.isImporting)
        .accessibilityIdentifier("import.playlist.clear")
    }

    // MARK: - 二次确认

    private enum PendingConfirm {
        case delete(id: String, name: String)
        case clear
    }

    private func presentDeleteConfirm(id: String, name: String) {
        confirmTitle = PlaylistImportCopy.deleteConfirmTitle(name)
        confirmMessage = PlaylistImportCopy.deleteConfirmMessage
        confirmActionTitle = PlaylistImportCopy.deleteConfirmAction
        pendingConfirm = .delete(id: id, name: name)
        showingConfirm = true
    }

    private func presentClearConfirm() {
        confirmTitle = PlaylistImportCopy.clearConfirmTitle(model.summaries.count)
        confirmMessage = PlaylistImportCopy.clearConfirmMessage
        confirmActionTitle = PlaylistImportCopy.clearConfirmAction
        pendingConfirm = .clear
        showingConfirm = true
    }

    private func confirmPending() {
        guard let pending = pendingConfirm else { return }
        pendingConfirm = nil
        switch pending {
        case .delete(let id, _):
            Task { _ = await model.remove(id: id) }
        case .clear:
            Task { _ = await model.removeAll() }
        }
    }
}
