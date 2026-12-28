import Foundation
import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 下载页（FR-DL-008）：固定头部（「下载」标题 → 96 头图/摘要/播放全部·随机 → 定位/多选按钮行 → 搜索框）+
/// 三组列表 + 行 + 空态 + 编辑删除栏；三点菜单在导航栏左上角，保存位置只在设置页展示（2026-12-26 老板口径）。
/// 导入（T49 恢复 T31 前口径）：三点菜单/空态 → 导入页 → 页内点「选择文件」才弹系统选择器 → 进度/结果页。
@MainActor
public struct DownloadsScreen: View {
    private let model: DownloadModel
    private let library: LocalLibraryModel?
    /// 收藏状态与全站共用同一份 `FavoriteModel`（默认 nil 保持既有调用方；RootShellView 注入）。
    private let favorites: FavoriteModel?
    /// 当前播放曲（定位用；由根壳注入 player.current）。
    private let currentTrack: DisplayedTrack?
    private let onSelect: ([DisplayedTrack], TrackID) -> Void
    private let onPlayAll: ([DisplayedTrack]) -> Void
    private let onShuffle: ([DisplayedTrack]) -> Void

    @State private var asksDelete = false
    @State private var showsImport = false
    @State private var showsBatchWriteback = false
    /// 三点菜单浮层（T43：应用内菜单，不再用 SwiftUI Menu，避免高层临时窗口吞掉选择器呈现/拖出 1.5s 等待）。
    @State private var showsMoreMenu = false
    @State private var editingTrack: DisplayedTrack?
    @State private var locator = JZListLocator()
    /// 列表向下滚动后头部收缩为单行摘要条（仍显示且操作条/搜索框可用，T49 追加）。
    @State private var headerCollapsed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 搜索框聚焦时折叠头图与按钮行（搜索框本体保留在固定头部、不进条件块，G07 焦点不丢）：
    /// 键盘弹起后列表可视区有限，页头留着会把结果挤到屏幕外（U55 老问题）。
    @FocusState private var searchFocused: Bool

    public init(model: DownloadModel,
                library: LocalLibraryModel? = nil,
                favorites: FavoriteModel? = nil,
                currentTrack: DisplayedTrack? = nil,
                onSelect: @escaping ([DisplayedTrack], TrackID) -> Void = { _, _ in },
                onPlayAll: @escaping ([DisplayedTrack]) -> Void = { _ in },
                onShuffle: @escaping ([DisplayedTrack]) -> Void = { _ in }) {
        self.model = model
        self.library = library
        self.favorites = favorites
        self.currentTrack = currentTrack
        self.onSelect = onSelect
        self.onPlayAll = onPlayAll
        self.onShuffle = onShuffle
    }

    public var body: some View {
        ScrollViewReader { proxy in
            content(proxy: proxy)
        }
    }

    private func content(proxy: ScrollViewProxy) -> some View {
        // 参考收藏页：头部固定（标题/头图/按钮行/搜索框），List 在下方滚动；空库也保留头部
        // （r116 行为：`screen.downloads` 始终存在）。
        VStack(spacing: 0) {
            header(proxy: proxy)
            listContent(proxy: proxy)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if model.isEditing {
                DownloadDeleteBar(
                    count: model.selection.count,
                    isEnabled: !model.selection.isEmpty,
                    allVisibleSelected: model.allVisibleSelected,
                    deleteProgress: model.deleteProgress,
                    onToggleSelectAll: { model.toggleSelectAllVisible() },
                    onDelete: { asksDelete = true }
                )
            }
        }
        .background(Palette.background.ignoresSafeArea())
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
            showsMoreMenu = false
        }
        .overlay(alignment: .topLeading) {
            if showsMoreMenu, let library {
                DownloadMoreMenu(
                    writebackCount: model.selection.isEmpty ? 0 : model.selection.count,
                    onImport: {
                        showsMoreMenu = false
                        showsImport = true
                    },
                    onWriteback: {
                        showsMoreMenu = false
                        let targets = model.items
                            .filter { model.selection.contains($0.id.rawValue.uuidString) }
                            .map(\.track.id)
                        library.prepareWriteback(total: targets.count)
                        showsBatchWriteback = true
                        Task { await library.writeback(targets) }
                    },
                    onDismiss: { showsMoreMenu = false }
                )
            }
        }
        .onChange(of: model.query) { _, _ in model.pruneSelectionToVisible() }
        .overlay {
            if asksDelete {
                DownloadDeleteConfirm {
                    asksDelete = false
                } onConfirm: {
                    asksDelete = false
                    Task { await model.deleteSelected() }
                }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarLeading) {
                if library != nil {
                    moreButton
                }
            }
        }
        .jzToast(locator.toast)
        .sheet(isPresented: $showsImport) {
            if let library {
                ImportSheet(model: library) {
                    showsImport = false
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
    /// 固定头部（参考收藏页 `FavoritesScreen`）：页面标题 → 我的下载头图卡片 → 统一操作条（播放全部/随机/定位/多选）→
    /// 搜索框。列表向下滚动后自动收缩：隐藏大标题、头图卡片变单行摘要条（`compact`），操作条与搜索框仍保留；
    /// 搜索聚焦时折叠头图与操作条（搜索框本体保留、不进 if 块），给键盘让出列表空间；
    /// 空库同样保留头图（`screen.downloads` 始终存在）。
    private func header(proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: headerCollapsed ? Spacing.s : Spacing.m) {
            if !headerCollapsed {
                Text("下载")
                    .font(Typography.pageTitle)
                    .foregroundStyle(Palette.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.horizontal, Spacing.l)
                    .accessibilityIdentifier("downloads.title")
            }
            if !searchFocused {
                DownloadHeader(model: model, compact: headerCollapsed)
                DownloadActionBar(
                    isEditing: model.isEditing,
                    onPlayAll: { onPlayAll(model.playableTracks) },
                    onShuffle: { onShuffle(model.playableTracks) },
                    onLocate: {
                        searchFocused = false
                        locate(proxy: proxy)
                    },
                    onEdit: {
                        model.isEditing.toggle()
                        model.selection.removeAll()
                    }
                )
            }
            DownloadSearchRow(model: model, focus: $searchFocused)
        }
        .padding(.top, headerCollapsed ? Spacing.s : Spacing.xs)
        .padding(.bottom, Spacing.s)
        .background(Palette.background)
    }

    /// 列表滚动偏移驱动头部收缩/恢复（带回差，避免临界抖动；减弱动效时用淡入时长）。
    private func updateHeaderCollapse(_ offset: CGFloat) {
        let animation = Animation.easeInOut(
            duration: reduceMotion ? MotionPolicies.reduceMotionFade : MotionPolicies.stateChangeDuration
        )
        if !headerCollapsed, offset > DownloadsHeaderCollapse.collapseAt {
            withAnimation(animation) { headerCollapsed = true }
        } else if headerCollapsed, offset < DownloadsHeaderCollapse.expandAt {
            withAnimation(animation) { headerCollapsed = false }
        }
    }

    /// 左上三点按钮：开关应用内菜单（内容见 `DownloadMoreMenu`：导入本地音乐；选中时另有写回所选）。
    /// 存储自检与补全进度从下载页菜单移除（自动补全以歌曲为单位，左滑「歌曲信息」里可处理）。
    private var moreButton: some View {
        Button {
            showsMoreMenu.toggle()
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(Typography.body)
                .foregroundStyle(Palette.primaryText)
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier("downloads.more")
        .accessibilityLabel("更多")
    }

    /// 定位（U53 同一 `JZListLocator`）：当前曲被搜索词挡住时，先在下载库里确认它存在，
    /// 再清搜索词并延后一帧定位；否则交给 `locator` 给出「不在列表」Toast。
    private func locate(proxy: ScrollViewProxy) {
        let rows = model.sections.flatMap(\.items)
        let tracks = rows.map(\.track)
        let allTracks = DownloadListQuery.sortedAll(model.items).map(\.track)
        if let current = currentTrack,
           ListLocate.index(of: current, in: allTracks) != nil,
           ListLocate.index(of: current, in: tracks) == nil,
           !model.query.isEmpty {
            model.query = ""
            DispatchQueue.main.async { locate(proxy: proxy) }
            return
        }
        locator.locate(all: allTracks, visible: tracks, current: currentTrack) { index in
            guard rows.indices.contains(index) else { return }
            proxy.scrollTo(rows[index].id.rawValue, anchor: .center)
        }
    }

    /// List：失败横幅 + 三组；筛选无结果时结果区显示空态（头图/按钮/搜索框在固定头部）。
    private func listContent(proxy: ScrollViewProxy) -> some View {
        List {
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
                            .jzLocatedFlash(active: locator.isHighlighted(item.track.id))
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
        .modifier(DownloadsScrollCollapseObserver { offset in
            updateHeaderCollapse(offset)
        })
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

    /// G-3：空态保留「导入本地音乐」主按钮 + 引导；点按钮先打开导入页，由页内「选择文件」选音频。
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
            if let library {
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
            Text("换个关键词再试")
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
}

/// 列表滚动偏移观察（iOS 18+ `onScrollGeometryChange`；iOS 17 无该 API 时保持展开态）。
private struct DownloadsScrollCollapseObserver: ViewModifier {
    let onOffset: (CGFloat) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.onScrollGeometryChange(for: CGFloat.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top
            } action: { _, offset in
                onOffset(offset)
            }
        } else {
            content
        }
    }
}

private enum DownloadsHeaderCollapse {
    static let collapseAt: CGFloat = 36
    static let expandAt: CGFloat = 8
}
