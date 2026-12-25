import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 下载页（FR-DL-008）：系统大标题「下载」（滚动自动折叠）+ 搜索抽屉（本页搜索）+
/// List 首行页头（96 头图 / 摘要 / 播放全部·随机 / 保存位置与路径 / 带曲数歌手胶囊，随列表滚走）
/// + 三组列表 + 行 + 空态 + 编辑删除栏；导入与整理在导航栏菜单，编辑在右上。
@MainActor
public struct DownloadsScreen: View {
    private let model: DownloadModel
    private let library: LocalLibraryModel?
    /// 收藏状态与全站共用同一份 `FavoriteModel`（默认 nil 保持既有调用方；RootShellView 注入）。
    private let favorites: FavoriteModel?
    private let onSelect: ([DisplayedTrack], TrackID) -> Void
    private let onPlayAll: ([DisplayedTrack]) -> Void
    private let onShuffle: ([DisplayedTrack]) -> Void

    @State private var showsSaveLocation = false
    @State private var asksDelete = false
    @State private var pickFolderAfterSheet = false
    @State private var showsImport = false
    @State private var showsArtistPicker = false
    @State private var showsStorageAudit = false
    @State private var showsBatchWriteback = false
    @State private var editingTrack: DisplayedTrack?
    /// 搜索框聚焦时折叠 List 首行页头（96 卡/路径/歌手条）：键盘弹起后列表可视区只剩 ~200pt，
    /// 页头留着会把结果挤到屏幕外（U55 老问题；页头仍在卡片里，搜索框在 safeAreaInset 不丢焦点）。
    @FocusState private var searchFocused: Bool

    public init(model: DownloadModel,
                library: LocalLibraryModel? = nil,
                favorites: FavoriteModel? = nil,
                onSelect: @escaping ([DisplayedTrack], TrackID) -> Void = { _, _ in },
                onPlayAll: @escaping ([DisplayedTrack]) -> Void = { _ in },
                onShuffle: @escaping ([DisplayedTrack]) -> Void = { _ in }) {
        self.model = model
        self.library = library
        self.favorites = favorites
        self.onSelect = onSelect
        self.onPlayAll = onPlayAll
        self.onShuffle = onShuffle
    }

    public var body: some View {
        // List 仍是页面根滚动视图（大标题随列表自动折叠）；搜索抽屉固定在导航栏下方。
        // 空库也保留 List 头（r116 行为：头图/摘要/歌手条在空态同样可见，`screen.downloads` 始终存在）。
        listContent
        .safeAreaInset(edge: .top, spacing: 0) { searchRow }
        .safeAreaInset(edge: .bottom, spacing: 0) {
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
        .navigationTitle("下载")
        .navigationBarTitleDisplayMode(.large)
        .task {
            await model.start()
            await model.refreshFilePresence()
            await library?.start()
            // 幂等：与收藏页同一入口；注入时确保心形读到全站同一份收藏态。
            await favorites?.start()
        }
        .onDisappear {
            // TabView 切走/被整页替换时 TextField 可能仍在窗口里持有焦点，键盘会跟着到别的 Tab；离开就放弃焦点。
            searchFocused = false
        }
        .onChange(of: model.query) { _, _ in model.pruneSelectionToVisible() }
        .onChange(of: model.selectedArtist) { _, _ in model.pruneSelectionToVisible() }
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
        .sheet(isPresented: $showsSaveLocation, onDismiss: presentFolderPickerIfNeeded) {
            DownloadSaveLocationSheet(model: model) {
                showsSaveLocation = false
            } onPick: {
                pickFolderAfterSheet = true
                showsSaveLocation = false
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
                if library != nil {
                    Button {
                        showsImport = true
                    } label: {
                        Image(systemName: "square.and.arrow.down")
                            .font(Typography.body)
                            .foregroundStyle(Palette.primaryText)
                    }
                    .buttonStyle(.jzPress)
                    .accessibilityIdentifier("downloads.importEntry")
                    .accessibilityLabel(LocalImportCopy.importEntryTitle)
                }
                if let library {
                    moreMenu(library, pendingCompletion: library.completion.pending)
                }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                if model.isEditing {
                    selectAllButton
                }
                editButton
            }
        }
        .sheet(isPresented: $showsImport) {
            if let library {
                ImportSheet(model: library) {
                    showsImport = false
                }
            }
        }
        .sheet(isPresented: $showsArtistPicker) {
            DownloadArtistPickerSheet(model: model)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Palette.background)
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
}

@MainActor
extension DownloadsScreen {
    /// 搜索抽屉（旧版 `.searchable` 导航栏抽屉位置）：固定在导航栏下方、页头之上；
    /// 96 头图 / 路径 / 歌手胶囊作为 List 首行随列表滚走。
    private var searchRow: some View {
        DownloadSearchRow(model: model, focus: $searchFocused)
    }

    /// 左上「导入与整理」菜单（旧版 importMenu 同款）：导入 / 存储自检 / 补全进度 /
    /// 写回所选（没有补全任务或未选中时对应行不出现）。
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
        .buttonStyle(.jzPress)
        .accessibilityIdentifier("downloads.more")
        .accessibilityLabel("更多")
    }

    /// 多选态「全选 / 取消全选」：范围 = 当前可见行（搜索 + 歌手筛选后）。
    private var selectAllButton: some View {
        Button {
            model.toggleSelectAllVisible()
        } label: {
            Text(model.allVisibleSelected ? "取消全选" : "全选")
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier("downloads.selectAll")
        .accessibilityLabel(model.allVisibleSelected ? "取消全选" : "全选")
    }

    /// 右上「编辑 / 完成」：切换多选态并清空上次选择（旧版右上多选入口）。
    private var editButton: some View {
        Button {
            model.isEditing.toggle()
            model.selection.removeAll()
        } label: {
            Image(systemName: model.isEditing ? "checkmark" : "checklist")
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier("downloads.edit")
        .accessibilityLabel(model.isEditing ? "完成" : "编辑")
    }

    /// List：首行页头（随列表滚走）+ 失败横幅 + 三组；筛选无结果时头部保留、结果区显示空态。
    private var listContent: some View {
        List {
            if !searchFocused {
                DownloadHeader(
                    model: model,
                    onPlayAll: { onPlayAll(model.playableTracks) },
                    onShuffle: { onShuffle(model.playableTracks) },
                    onSaveLocation: { showsSaveLocation = true },
                    onArtistFilter: { showsArtistPicker = true }
                )
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            if let alert = model.alert {
                DownloadAlertBanner(alert: alert) {
                    model.dismissAlert()
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            if model.items.isEmpty {
                emptyState
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else if model.sections.isEmpty {
                noMatchState
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(model.sections) { section in
                    Section {
                        ForEach(section.items) { item in
                            DownloadRow(
                                item: item,
                                isEditing: model.isEditing,
                                isSelected: model.isSelected(item.id),
                                isFavorite: favorites?.isFavorite(item.track.id) ?? false,
                                onToggleFavorite: favoriteToggleAction(for: item),
                                onTap: { tap(item) },
                                onCancel: { Task { await model.cancel(item.id) } },
                                onDelete: { Task { await model.delete(item.id) } },
                                onEdit: editAction(for: item),
                                onRetry: { Task { _ = await model.retry(item.id) } }
                            )
                            .contextMenu {
                                rowMenu(item)
                            }
                            // 行契约：外层 `.contextMenu` 包一层后仍由调用点清零 List 默认 inset、
                            // 隐藏分隔线并透明背景（SongRow 内部也设了一次；这里保证 List 真生效）。
                            .listRowInsets(EdgeInsets())
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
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

    /// 行右键菜单：不可点的状态/音质·体积信息行（已完成行不再把这两项画在行内，统一从这里看）
    /// + 已完成行的编辑信息 / 对齐检查（同一屏，第二个入口直接落到对齐区）。
    @ViewBuilder
    private func rowMenu(_ item: DownloadItem) -> some View {
        Button {} label: {
            Text("\(DownloadRow.displayStatus(for: item)) · \(DownloadRow.displayMetadata(for: item))")
        }
        .disabled(true)
        .accessibilityIdentifier("downloads.row.info")
        if let library, item.status == .completed {
            Button("编辑信息") {
                beginEditing(item)
            }
            .accessibilityIdentifier("downloads.row.edit")

            Button("对齐检查") {
                beginEditing(item)
            }
            .accessibilityIdentifier("downloads.row.alignment")
        }
    }

    /// 左滑「歌曲信息」入口：只有已完成行提供；打开与长按菜单同一个 MetadataEditorScreen。
    private func editAction(for item: DownloadItem) -> (() -> Void)? {
        guard library != nil, item.status == .completed else { return nil }
        return { beginEditing(item) }
    }

    private func beginEditing(_ item: DownloadItem) {
        library?.beginEditing(item.track.id)
        editingTrack = item.track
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
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.xxxl)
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
        .frame(maxWidth: .infinity)
        .padding(.vertical, Spacing.xxxl)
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

    /// 下载行心形：与全站共用 `FavoriteModel`，切完由模型通知所有页面同步。
    private func favoriteToggleAction(for item: DownloadItem) -> (() -> Void)? {
        guard let model = favorites else { return nil }
        return { () -> Void in Task { await model.toggle(item.track) } }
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
