import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 下载页（FR-DL-008）：固定 header（首数 / 体积 / 保存路径 / 播放全部 / 随机 / 本页搜索 /
/// 歌手筛选 / 编辑 / 未解决 / 保存位置）+ 三组列表 + 行 + 空态 + 编辑删除栏。
@MainActor
public struct DownloadsScreen: View {
    private let model: DownloadModel
    private let library: LocalLibraryModel?
    private let onSelect: ([DisplayedTrack], TrackID) -> Void
    private let onPlayAll: ([DisplayedTrack]) -> Void
    private let onShuffle: ([DisplayedTrack]) -> Void

    @State private var showsUnresolved = false
    @State private var showsSaveLocation = false
    @State private var asksDelete = false
    @State private var pickFolderAfterSheet = false
    @State private var showsImport = false
    @State private var showsStorageAudit = false
    @State private var showsBatchWriteback = false
    @State private var editingTrack: DisplayedTrack?

    public init(model: DownloadModel,
                library: LocalLibraryModel? = nil,
                onSelect: @escaping ([DisplayedTrack], TrackID) -> Void = { _, _ in },
                onPlayAll: @escaping ([DisplayedTrack]) -> Void = { _ in },
                onShuffle: @escaping ([DisplayedTrack]) -> Void = { _ in }) {
        self.model = model
        self.library = library
        self.onSelect = onSelect
        self.onPlayAll = onPlayAll
        self.onShuffle = onShuffle
    }

    public var body: some View {
        VStack(spacing: 0) {
            DownloadHeader(
                model: model,
                onPlayAll: { onPlayAll(model.playableTracks) },
                onShuffle: { onShuffle(model.playableTracks) },
                onUnresolved: {
                    Task {
                        await model.copyUnresolved()
                        showsUnresolved = true
                    }
                },
                onSaveLocation: { showsSaveLocation = true },
                onImport: { showsImport = true }
            )
            if let alert = model.alert {
                DownloadAlertBanner(alert: alert) {
                    model.dismissAlert()
                }
            }
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if model.isEditing {
                DownloadDeleteBar(
                    count: model.selection.count,
                    isEnabled: !model.selection.isEmpty
                ) {
                    asksDelete = true
                }
            }
        }
        .background(Palette.background.ignoresSafeArea())
        .task {
            await model.start()
            await model.refreshFilePresence()
            await library?.start()
        }
        .overlay {
            if asksDelete {
                DownloadDeleteConfirm {
                    asksDelete = false
                } onConfirm: {
                    Task {
                        await model.deleteSelected()
                        asksDelete = false
                    }
                }
            }
        }
        .sheet(isPresented: $showsUnresolved) {
            DownloadUnresolvedSheet(model: model) {
                showsUnresolved = false
            }
        }
        .sheet(isPresented: $showsSaveLocation, onDismiss: presentFolderPickerIfNeeded) {
            DownloadSaveLocationSheet(model: model) {
                showsSaveLocation = false
            } onPick: {
                pickFolderAfterSheet = true
                showsSaveLocation = false
            }
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                if let library {
                    moreMenu(library, pendingCompletion: library.completion.pending)
                }
            }
        }
        .sheet(isPresented: $showsImport) {
            if let library {
                ImportSheet(model: library) {
                    showsImport = false
                }
            }
        }
        .sheet(isPresented: $showsStorageAudit) {
            if let library {
                StorageAuditSheet(model: library) {
                    showsStorageAudit = false
                }
            }
        }
        .sheet(isPresented: $showsBatchWriteback) {
            if let library {
                BatchWritebackSheet(model: library) {
                    showsBatchWriteback = false
                }
            }
        }
        .sheet(item: $editingTrack) { track in
            if let library {
                MetadataEditorScreen(model: library, track: track) {
                    editingTrack = nil
                }
            }
        }
    }

    /// 右上角「⋯」：导入 / 存储自检 / 补全进度（没有补全任务时这一行不出现）。
    private func moreMenu(_ library: LocalLibraryModel,
                          pendingCompletion: Int) -> some View {
        Menu {
            Button {
                showsImport = true
            } label: {
                Label(LocalImportCopy.importsMenuTitle, systemImage: "square.and.arrow.down")
            }
            .accessibilityIdentifier("downloads.import")

            Button {
                showsStorageAudit = true
            } label: {
                Label("存储自检", systemImage: "externaldrive")
            }
            .accessibilityIdentifier("downloads.storageAudit")

            if pendingCompletion > 0 {
                Button {
                    Task { await library.runCompletion() }
                } label: {
                    Label("补全进度 \(pendingCompletion)", systemImage: "wand.and.stars")
                }
                .accessibilityIdentifier("downloads.completion")
            }

            if !model.selection.isEmpty {
                Button {
                    let targets = model.items
                        .filter { model.selection.contains($0.id.rawValue.uuidString) }
                        .map(\.track.id)
                    library.prepareWriteback(total: targets.count)
                    showsBatchWriteback = true
                    Task { await library.writeback(targets) }
                } label: {
                    Label("写回所选 \(model.selection.count) 首",
                          systemImage: "square.and.arrow.down.on.square")
                }
                .accessibilityIdentifier("downloads.writebackSelected")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
        }
        .accessibilityIdentifier("downloads.more")
        .accessibilityLabel("更多")
    }

    @ViewBuilder
    private var content: some View {
        if model.items.isEmpty {
            emptyState
        } else if model.sections.isEmpty {
            noMatchState
        } else {
            sectionList
        }
    }

    private var sectionList: some View {
        List {
            ForEach(model.sections) { section in
                Section {
                    ForEach(section.items) { item in
                        DownloadRow(
                            item: item,
                            isEditing: model.isEditing,
                            isSelected: model.isSelected(item.id),
                            onTap: { tap(item) },
                            onCancel: { Task { await model.cancel(item.id) } },
                            onDelete: { Task { await model.delete(item.id) } },
                            onRetry: { Task { _ = await model.retry(item.id) } }
                        )
                        .contextMenu {
                            rowMenu(item)
                        }
                        .id(item.id.rawValue)
                    }
                } header: {
                    Text(section.group.title)
                        .font(Typography.caption)
                        .foregroundStyle(Palette.secondaryText)
                        .accessibilityIdentifier(groupIdentifier(section.group))
                }
            }
        }
        .listStyle(.plain)
        .jzListBackground()
    }

    private func groupIdentifier(_ group: DownloadGroup) -> String {
        switch group {
        case .active: return "downloads.group.active"
        case .completed: return "downloads.group.completed"
        case .failed: return "downloads.group.failed"
        }
    }

    /// 已完成行右键菜单：编辑信息 / 对齐检查（同一屏，第二个入口直接落到对齐区）。
    @ViewBuilder
    private func rowMenu(_ item: DownloadItem) -> some View {
        if let library, item.status == .completed {
            Button("编辑信息") {
                library.beginEditing(item.track.id)
                editingTrack = item.track
            }
            .accessibilityIdentifier("downloads.row.edit")

            Button("对齐检查") {
                library.beginEditing(item.track.id)
                editingTrack = item.track
            }
            .accessibilityIdentifier("downloads.row.alignment")
        }
    }

    /// G-3：空态不再只有一句「还没有下载的歌」——恢复「导入本地音乐」主按钮 + 引导；
    /// 旧曲库/App 内已有音乐走就地认领，不复制、不改名。
    private var emptyState: some View {
        VStack(spacing: Spacing.s) {
            Image(systemName: "arrow.down.circle")
                .font(Typography.largeSymbol)
                .foregroundStyle(Palette.accent)
            Text("还没有下载的歌")
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("downloads.empty")
            Text(LocalImportCopy.emptyStateHint)
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Spacing.xl)
            if library != nil {
                Button {
                    showsImport = true
                } label: {
                    HStack(spacing: Spacing.xs) {
                        Image(systemName: "square.and.arrow.down")
                        Text(LocalImportCopy.emptyStateCTA)
                    }
                }
                .jzPrimaryButton()
                .padding(.top, Spacing.xs)
                .accessibilityIdentifier("downloads.empty.import")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var noMatchState: some View {
        VStack(spacing: Spacing.s) {
            Text("没有匹配的歌")
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
                .accessibilityIdentifier("downloads.search.empty")
            Text("换个关键词或筛选再试")
                .font(Typography.caption)
                .foregroundStyle(Palette.secondaryText)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func tap(_ item: DownloadItem) {
        if model.isEditing {
            model.toggleSelection(item.id)
            return
        }
        if item.needsRedownload {
            Task { _ = await model.retry(item.id) }
            return
        }
        switch item.status {
        case .completed:
            onSelect(model.playableTracks, item.track.id)
        case .failed:
            Task { _ = await model.retry(item.id) }
        default:
            break
        }
    }

    private func presentFolderPickerIfNeeded() {
        guard pickFolderAfterSheet else { return }
        pickFolderAfterSheet = false
        model.isPickingFolder = true
    }
}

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
            .buttonStyle(.plain)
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
            .buttonStyle(.plain)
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
                        .buttonStyle(.bordered)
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
