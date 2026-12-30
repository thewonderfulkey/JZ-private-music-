import Foundation
import Observation
import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 下载页（FR-DL-008）：固定头部（「下载」标题 → 头图卡片/摘要 → 收藏页同款胶囊操作行（播放全部/随机/定位）→ 搜索框）+
/// 三组列表 + 行 + 空态 + 编辑删除栏；三点菜单在导航栏左上角、「多选/完成」在右上角同一行，保存位置只在设置页展示。
/// 头部随列表滚动逐帧连续收缩（T50：标题/头图卡片随偏移插值变小，末段并入单行摘要条；操作行与搜索框保留可用；
/// T52：行程 120→240pt + ease-out，每帧更新经共享 `HeaderScrollCollapseState`（T54 起与探索/收藏列表共用）
/// 只驱动头部子视图重算，不重算整页/列表）。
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
    @State private var showsLosslessUpgrade = false
    @State private var losslessTargets: [TrackID] = []
    /// 三点菜单浮层（T43：应用内菜单，不再用 SwiftUI Menu，避免高层临时窗口吞掉选择器呈现/拖出 1.5s 等待）。
    @State private var showsMoreMenu = false
    @State private var editingTrack: DisplayedTrack?
    @State private var locator = JZListLocator()
    /// 列表滚动驱动的收缩状态（T52：`collapse` 0 展开 / 1 单行摘要条；只被头部容器读取，
    /// 每帧滚动不会让 `DownloadsScreen` 的 body 与 680 行 List 跟着重算）。
    @State private var headerScroll = HeaderScrollCollapseState()
    /// 搜索框焦点（只用于键盘/焦点管理：`.focused`、提交收键盘、定位/离开页清焦点）。
    /// T60（2026-12-28 老板口径，对齐收藏页）：聚焦**不得**隐藏或卸载大标题/头图卡/操作行——
    /// 搜索时头图与图标保持可见、直接搜；旧 M8-7「聚焦折叠页头」口径作废。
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
                    losslessCount: losslessMenuTargets.count,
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
                    onLosslessUpgrade: {
                        showsMoreMenu = false
                        losslessTargets = losslessMenuTargets
                        showsLosslessUpgrade = true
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
            // T51：多选移出操作行，放导航栏右上角与三点同一行（编辑态文案变「完成」并高亮）。
            ToolbarItemGroup(placement: .topBarTrailing) {
                editButton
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
        .sheet(isPresented: $showsLosslessUpgrade) {
            if let service = model.losslessUpgrade {
                LosslessUpgradeSheet(service: service, trackIDs: losslessTargets) {
                    showsLosslessUpgrade = false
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
    /// 固定头部容器（参考收藏页 `FavoritesScreen`）：大标题「下载」→ 我的下载头图卡片 → 收藏页同款胶囊操作行
    /// （播放全部/随机靠左、定位靠右）→ 搜索框。「多选/完成」在导航栏右上角（T51）。
    /// T52：`headerScroll` 是 `@Observable` 状态对象；只有 `DownloadHeaderContainer` 读 `collapse`，
    /// 逐帧滚动只重算头部子视图，`DownloadsScreen` body 与 List 不跟着重算。头部布局/口径与 T50 相同。
    private func header(proxy: ScrollViewProxy) -> some View {
        DownloadHeaderContainer(
            model: model,
            state: headerScroll,
            focus: $searchFocused,
            onPlayAll: { onPlayAll(model.playableTracks) },
            onShuffle: { onShuffle(model.playableTracks) },
            onLocate: {
                searchFocused = false
                locate(proxy: proxy)
            }
        )
    }

    /// 导航栏右上「多选/完成」（T51）：与左上三点同一行；编辑态变「完成」并高亮。
    private var editButton: some View {
        Button {
            model.isEditing.toggle()
            model.selection.removeAll()
        } label: {
            Text(model.isEditing ? "完成" : "多选")
                .font(Typography.subtitle.weight(.semibold))
                .foregroundStyle(model.isEditing ? Palette.accent : Palette.primaryText)
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier("downloads.edit")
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

    /// T76：⋯ 菜单的数量/目标——编辑态有选中只算所选里的候选，否则算全部候选。
    private var losslessMenuTargets: [TrackID] {
        let candidates = model.items.filter { LosslessUpgradeRules.isCandidate($0) }
        guard !model.selection.isEmpty else { return candidates.map(\.track.id) }
        return candidates
            .filter { model.selection.contains($0.id.rawValue.uuidString) }
            .map(\.track.id)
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

            // 空态看「有可展示记录」（真正开始下载/已完成/失败）；只有未开始下载（等待确认/解析/排队）
            // 的记录时不能误报「没有匹配的歌」。
            if !model.hasListedItems {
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
        .modifier(HeaderScrollCollapseObserver { offset in
            headerScroll.update(offset: offset)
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

/// 下载页固定头部容器（T52）：只在这里读 `state.collapse`，逐帧滚动只重算这一个子视图。
/// 结构（T49/T50/T51 不变）：大标题「下载」→ `DownloadHeader` 头图卡片 → 收藏页同款胶囊操作行
/// → 搜索框；搜索聚焦时**不**隐藏头图/操作行（T60 对齐收藏页，G07 焦点不丢）；空库同样保留头图。
/// T50：`collapse`（0...1 连续进度）逐帧驱动大标题与头图卡片缩小/淡出，末段并入紧凑摘要条；
/// 胶囊操作行与搜索框保持原大小可用（只随头部收缩上移）。
@MainActor
private struct DownloadHeaderContainer: View {
    private let model: DownloadModel
    private let state: HeaderScrollCollapseState
    private let focus: FocusState<Bool>.Binding
    private let onPlayAll: () -> Void
    private let onShuffle: () -> Void
    private let onLocate: () -> Void
    /// 大标题「下载」的自然行高（随动态字体缩放；用于随进度连续压缩其布局高度）。
    @ScaledMetric(relativeTo: .largeTitle) private var pageTitleHeight: CGFloat = 41

    init(model: DownloadModel,
         state: HeaderScrollCollapseState,
         focus: FocusState<Bool>.Binding,
         onPlayAll: @escaping () -> Void,
         onShuffle: @escaping () -> Void,
         onLocate: @escaping () -> Void) {
        self.model = model
        self.state = state
        self.focus = focus
        self.onPlayAll = onPlayAll
        self.onShuffle = onShuffle
        self.onLocate = onLocate
    }

    private var headerCollapse: CGFloat {
        state.collapse
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if headerCollapse < 1 {
                collapsingPageTitle
            }
            // T60：头部始终渲染（与 `FavoritesHeaderContainer` 同构）。
            // 旧 M8-7 的 `if !focus.wrappedValue` 会在点搜索框时整块卸载头图/操作行：
            // 图标消失且上方布局高度突变导致点击瞬间卡顿（老板 2026-12-28 群录屏）。
            DownloadHeader(model: model, collapse: headerCollapse)
                .padding(.bottom, collapseSpacing(expanded: Spacing.m, compact: Spacing.s))
            DownloadActionBar(
                onPlayAll: onPlayAll,
                onShuffle: onShuffle,
                onLocate: onLocate
            )
            .padding(.bottom, collapseSpacing(expanded: Spacing.m, compact: Spacing.s))
            DownloadSearchRow(model: model, focus: focus)
        }
        .padding(.top, collapseSpacing(expanded: Spacing.xs, compact: Spacing.s))
        .padding(.bottom, Spacing.s)
        .background(Palette.background)
    }

    /// 大标题随进度逐帧变小（高度按自然行高连续压缩、字号做等比缩小、末段淡出）；到 1 时由外层移除。
    private var collapsingPageTitle: some View {
        Text("下载")
            .font(Typography.pageTitle)
            .foregroundStyle(Palette.primaryText)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .fixedSize(horizontal: true, vertical: true)
            .scaleEffect(titleScale, anchor: .bottomLeading)
            .opacity(titleOpacity)
            .frame(height: pageTitleHeight * (1 - headerCollapse), alignment: .bottomLeading)
            .clipped()
            .padding(.horizontal, Spacing.l)
            .padding(.bottom, collapseSpacing(expanded: Spacing.m, compact: 0))
            .accessibilityIdentifier("downloads.title")
    }

    /// 与布局压缩同比例缩放（缩放后高度 = 剩余布局高度），避免被裁切；到 1 时正好缩没。
    private var titleScale: CGFloat {
        1 - headerCollapse
    }

    /// 标题先随滚动缩小，末段（0.7→1）再淡出：观感是“越滑越小，小到一定程度才变没”。
    private var titleOpacity: CGFloat {
        1 - CGFloat(DownloadHeaderScrollPolicy.smoothstep(Double(headerCollapse), from: 0.7, to: 1.0))
    }

    /// 头部各段间距随进度连续插值（展开 Spacing.m → 紧凑 Spacing.s，避免阈值切换跳一下）。
    private func collapseSpacing(expanded: CGFloat, compact: CGFloat) -> CGFloat {
        CGFloat(DownloadHeaderScrollPolicy.lerp(Double(expanded), Double(compact), Double(headerCollapse)))
    }
}

