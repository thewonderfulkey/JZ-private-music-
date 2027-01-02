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
    /// T123（M8-26）：列表窗口。只决定渲染哪些行（首屏 8 → 每拍 +4 补到 80 → 触底/按钮 +24）；
    /// 完整筛选结果、组序、播放/全选/定位/统计一律不随窗口缩水（唯一策略在 JZCore `DownloadListPaging`）。
    @State private var visibleLimit = DownloadListPaging.firstFrame
    /// 首屏分块补行是否已排下一拍（旧版 `fillScheduled` 同款：每拍只补一块）。
    @State private var fillScheduled = false
    /// 触底自动加载去重：记录已经为哪个窗口排过自动加载（同一窗口只自动加一次，之后等用户再滑/再点）。
    @State private var autoLoadArmedLimit: Int?
    /// 懒挂载长按菜单/左滑动作的行（旧版 v2.4.53：只给「露过脸」的行挂，避免首屏/补行时给所有行挂修饰器）。
    @State private var armedRows: Set<String> = []
    @State private var pendingArm: Set<String> = []
    @State private var armFlushScheduled = false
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
        .onChange(of: model.query) { _, _ in
            model.pruneSelectionToVisible()
            resetPaging()
        }
        .onAppear { scheduleFill() }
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
    /// 再清搜索词并延后一帧定位；目标行还没进窗口时先扩窗（旧版 `revealRowForCurrentSong` 口径），
    /// 下一拍再滚动；否则交给 `locator` 给出「不在列表」Toast。
    private func locate(proxy: ScrollViewProxy) {
        // T123/T126：定位的完整顺序、索引与 `pagedItems` 必须是同一个展示顺序 displayOrdered
        // （active → completed → failed）；`sortedAll` 把 failed 排在 completed 前面，索引错位会让
        // 已完成目标过度扩窗、失败目标扩到不含自己的窗口（随后报「不在列表」）。
        let allItems = DownloadListQuery.displayOrdered(model.visibleItems)
        let allTracks = allItems.map(\.track)
        let rows = pagedItems
        let tracks = rows.map(\.track)
        if let current = currentTrack,
           ListLocate.index(of: current, in: allTracks) != nil,
           ListLocate.index(of: current, in: tracks) == nil,
           !model.query.isEmpty {
            model.query = ""
            DispatchQueue.main.async { locate(proxy: proxy) }
            return
        }
        if let current = currentTrack,
           let index = ListLocate.index(of: current, in: allTracks),
           ListLocate.index(of: current, in: tracks) == nil {
            let needed = DownloadListPaging.limitRevealing(index: index, in: allItems)
            if needed > visibleLimit {
                visibleLimit = needed
                DispatchQueue.main.async { locate(proxy: proxy) }
                return
            }
        }
        locator.locate(all: allTracks, visible: tracks, current: currentTrack) { index in
            guard rows.indices.contains(index) else { return }
            proxy.scrollTo(rows[index].id, anchor: .center)
        }
    }

    // MARK: - T123 分页窗口（只决定渲染哪些行）

    /// 完整筛选结果（排序唯一口径在 `DownloadListQuery`；播放/全选/定位/统计都用它）。
    private var sortedVisibleItems: [DownloadItem] {
        DownloadListQuery.displayOrdered(model.visibleItems)
    }

    /// 窗口内要渲染的行。
    private var pagedItems: [DownloadItem] {
        DownloadListPaging.page(sortedVisibleItems, limit: visibleLimit)
    }

    private var pagingRestCount: Int {
        // T126：补行每拍都要拿这个数；不排序（`restCount(visible:)` 与 `displayOrdered` 后的 restCount 同口径）。
        DownloadListPaging.restCount(visible: model.visibleItems)
    }

    /// 搜索/筛选变化：窗口回到首屏并重新分块补行（旧版 `.onChange(of: appliedQueryKey)` 同款）。
    private func resetPaging() {
        visibleLimit = DownloadListPaging.firstFrame
        autoLoadArmedLimit = nil
        fillScheduled = true
        DispatchQueue.main.async {
            fillScheduled = false
            fillStep()
        }
    }

    /// 首屏分块补行：每拍 +fillChunk，补到 fillTarget（`DispatchQueue.main.async` 让出一帧给 List 渲染，
    /// 不是业务定时器；旧版 `scheduleFill/fillStep` 同款）。
    /// T126：这里只用常量做是否排拍的前置闸（不重算 683 首排序）；真正的目标上限在 `fillStep` 里按
    /// 完整筛选结果算一次。
    private func scheduleFill() {
        guard !fillScheduled else { return }
        guard visibleLimit < DownloadListPaging.fillTarget else { return }
        fillScheduled = true
        DispatchQueue.main.async {
            fillScheduled = false
            fillStep()
        }
    }

    private func fillStep() {
        let target = min(DownloadListPaging.fillTarget, pagingRestCount)
        guard visibleLimit < target else { return }
        visibleLimit = DownloadListPaging.nextFillLimit(visibleLimit, target: target)
        scheduleFill()
    }

    /// 触底 / 点「继续加载」：窗口 +pageStep（不超过可加载总数）。
    private func loadMore() {
        let next = DownloadListPaging.nextLimit(visibleLimit, restCount: pagingRestCount)
        guard next != visibleLimit else { return }
        visibleLimit = next
    }

    /// 底部「继续加载」行露脸：同一窗口只自动加载一次（避免 onAppear 反复触发/加载中被重复触发）。
    private func autoLoadMoreIfNeeded() {
        guard model.autoLoadsNextPage else { return }
        guard autoLoadArmedLimit != visibleLimit else { return }
        guard DownloadListPaging.hasMore(sortedVisibleItems, limit: visibleLimit) else { return }
        autoLoadArmedLimit = visibleLimit
        DispatchQueue.main.async { loadMore() }
    }

    /// 懒挂载：行第一次露脸时把长按菜单/左滑动作挂上（同一拍内合并，避免每行各触发一次整页重算）。
    private func armOnAppear(_ item: DownloadItem) {
        let key = item.id.rawValue.uuidString
        guard !armedRows.contains(key) else { return }
        pendingArm.insert(key)
        guard !armFlushScheduled else { return }
        armFlushScheduled = true
        DispatchQueue.main.async {
            armFlushScheduled = false
            let batch = pendingArm
            pendingArm.removeAll()
            guard !batch.isEmpty else { return }
            armedRows.formUnion(batch)
        }
    }

    /// 行本体：已露过脸的行挂长按菜单与左滑动作；没露过脸的只有行本身（旧版 v2.4.53 口径）。
    @ViewBuilder
    private func pagedRow(_ item: DownloadItem) -> some View {
        let key = item.id.rawValue.uuidString
        let row = DownloadRow(
            item: item,
            isEditing: model.isEditing,
            isSelected: model.isSelected(item.id),
            isFavorite: favorites?.isFavorite(item.track) ?? false,
            showsSwipeActions: armedRows.contains(key),
            onToggleFavorite: favoriteToggleAction(for: item),
            onTap: { tap(item) },
            onCancel: { Task { await model.cancel(item.id) } },
            onDelete: { Task { await model.delete(item.id) } },
            onEdit: editAction(for: item),
            onRetry: { Task { _ = await model.retry(item.id) } }
        )
        .jzLocatedFlash(active: locator.isHighlighted(item.track.id))
        .onAppear { armOnAppear(item) }
        if armedRows.contains(key) {
            row.contextMenu { rowMenu(item) }
        } else {
            row
        }
    }

    /// List：失败横幅 + 三组；筛选无结果时结果区显示空态（头图/按钮/搜索框在固定头部）。
    /// T126：每次 body 求值只算一次完整排序/分组/窗口（首屏补行会让 body 连算 18 拍；原来一个 body
    /// 里多次读 `sortedVisibleItems` 会把 683 首的排序与分组重复算 5~6 次）。
    private func listContent(proxy: ScrollViewProxy) -> some View {
        let ordered = sortedVisibleItems
        let paged = DownloadListPaging.page(ordered, limit: visibleLimit)
        let sections = DownloadListQuery.groups(paged).map {
            DownloadListSection(group: $0.group, items: $0.items)
        }
        let hasMore = DownloadListPaging.hasMore(ordered, limit: visibleLimit)
        return List {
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
            } else if ordered.isEmpty {
                noMatchState
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(sections) { section in
                    Section {
                        ForEach(section.items) { item in
                            // 分页窗口：只渲染窗口内的行（T123）；长按/左滑对露过脸的行懒挂载。
                            pagedRow(item)
                                // 行契约：外层 `.contextMenu` 包一层后仍由调用点清零 List 默认 inset、
                                // 隐藏分隔线并透明背景（SongRow 内部也设了一次；这里保证 List 真生效）。
                                .listRowInsets(EdgeInsets())
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                        }
                    } header: {
                        Text(section.group.title)
                            .font(Typography.caption)
                            .foregroundStyle(Palette.secondaryText)
                            .accessibilityIdentifier(groupIdentifier(section.group))
                    }
                }
                if hasMore {
                    DownloadLoadMoreRow(
                        shown: paged.count,
                        total: ordered.count,
                        hidden: ordered.count - paged.count,
                        onLoadMore: { loadMore() }
                    )
                    .onAppear { autoLoadMoreIfNeeded() }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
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
