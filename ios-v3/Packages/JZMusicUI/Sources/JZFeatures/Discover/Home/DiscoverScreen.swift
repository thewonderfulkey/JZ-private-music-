import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 发现页主屏（FR-HOME-001~014）。
///
/// - 首帧先出「发现」标题与搜索入口，不等网络；各模块由 `model.sections` 按 D-09 顺序给出。
/// - 三态只渲染快照里的 `display`（`.skeleton` / `.failure` / `.content`），本屏不自判空/显隐/失败。
/// - 下拉刷新走 `model.refresh()`；回前台在 `.active` 时走 `model.handleForeground()`。
@MainActor
public struct DiscoverScreen: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: DiscoverModel
    private let searchModel: SearchModel
    private let player: PlayerModel
    private let favorites: FavoriteModel
    private let downloads: DownloadModel
    private let recent: any RecentPlayRecording
    private let repository: DiscoverRepository
    /// M8-6 IMP：我的歌单模块/整页/详情共用的唯一视图模型；变更刷新由它的 `onChanged` 回调驱动。
    private let playlistImport: PlaylistImportModel
    private let onOpenSidebar: () -> Void

    public init(model: DiscoverModel, searchModel: SearchModel, player: PlayerModel,
                favorites: FavoriteModel, downloads: DownloadModel,
                recent: any RecentPlayRecording, repository: DiscoverRepository,
                playlistImport: PlaylistImportModel,
                onOpenSidebar: @escaping () -> Void = {}) {
        _model = State(initialValue: model)
        self.searchModel = searchModel
        self.player = player
        self.favorites = favorites
        self.downloads = downloads
        self.recent = recent
        self.repository = repository
        self.playlistImport = playlistImport
        self.onOpenSidebar = onOpenSidebar
    }

    public var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Spacing.xl) {
                topBlock
                ForEach(model.sections) { section in
                    sectionView(section)
                    // 网易歌单子行（S2）：作为「歌单广场」的平行兄弟块紧跟其后；酷我内容/失败/骨架三种状态都显示。
                    // 显隐/关闭已由引擎 `visibleSubRows` 过滤（dismissed → nil），这里只按 `display` 渲染，不自判。
                    if section.sectionID == .playlistSquare,
                       let subRow = model.subRow(.neteasePlaylists) {
                        DiscoverHomeNeteasePlaylistSubRow(
                            subRow: subRow,
                            repository: repository,
                            player: player,
                            favorites: favorites,
                            onRetry: { Task { await model.retrySubRow(.neteasePlaylists) } },
                            onDismiss: { Task { await model.dismissSubRow(.neteasePlaylists) } }
                        )
                    }
                }
            }
            .padding(.top, Spacing.s)
            .padding(.bottom, Spacing.xl)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Palette.background.ignoresSafeArea())
        .refreshable { await model.refresh() }
        .task { await model.start() }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await model.handleForeground() }
        }
    }

    // MARK: - 标题 + 搜索入口（首帧即有，不等网络）

    private var topBlock: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            HStack(spacing: Spacing.s) {
                Button(action: onOpenSidebar) {
                    Image(systemName: "line.3.horizontal")
                        .font(Typography.title)
                        .foregroundStyle(Palette.primaryText)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.jzPress)
                .accessibilityLabel(SleepCopy.openSidebarLabel)
                .accessibilityIdentifier("discover.sidebar.button")

                Text("发现")
                    .font(Typography.pageTitle)
                    .foregroundStyle(Palette.primaryText)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("screen.discover")

                Spacer(minLength: 0)
            }
            searchEntry
        }
        .padding(.horizontal, Spacing.l)
    }

    private var searchEntry: some View {
        // M8-S1：搜索页改为值路由（`DiscoverRoute.search`）；目的地与起播回调统一由 `RootShellView` 的
        // `navigationDestination` 装配（与 Intent/深链/播放页歌手同一入口），本屏不再自行构造 SearchScreen。
        NavigationLink(value: DiscoverRoute.search(keyword: nil, scope: .all)) {
            HStack(spacing: Spacing.s) {
                Image(systemName: "magnifyingglass")
                    .font(Typography.body)
                    .foregroundStyle(Palette.secondaryText)
                Text(DiscoverCopy.searchPlaceholder)
                    .font(Typography.body)
                    .foregroundStyle(Palette.secondaryText)
                    .lineLimit(1)
                Spacer(minLength: 0)
                // U24：旧版搜索胶囊右侧「四家一起找」。
                Text(DiscoverCopy.searchCapsuleHint)
                    .font(Typography.caption)
                    .foregroundStyle(Palette.accent)
                    .lineLimit(1)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Spacing.m)
            .frame(minHeight: 44)
            .background(Palette.surface)
            .clipShape(Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.jzPress)
        .accessibilityIdentifier("search.entry")
    }

    // MARK: - 模块渲染（只读快照给出的 display）

    @ViewBuilder
    private func sectionView(_ section: DiscoverSectionSnapshot) -> some View {
        switch section.display {
        case .skeleton:
            DiscoverSkeletonBlock(sectionID: section.sectionID)
        case .failure(let reason):
            DiscoverHomeFailureRow(sectionID: section.sectionID, reason: reason) {
                Task { await model.retry(section.sectionID) }
            }
        case .content(let notice):
            contentBlock(section, notice: notice)
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func contentBlock(_ section: DiscoverSectionSnapshot, notice: String?) -> some View {
        if let content = section.content {
            VStack(alignment: .leading, spacing: Spacing.s) {
                if let notice {
                    DiscoverHomeNoticeRow(sectionID: section.sectionID, message: notice) {
                        Task { await model.retry(section.sectionID) }
                    }
                }
                DiscoverHomeModuleView(content: content, player: player, favorites: favorites,
                                       recent: recent, repository: repository,
                                       playlistImport: playlistImport,
                                       onRecentCleared: {
                    // 清空最近播放后立即重读本块（不靠 pop 时 `.task` 是否重跑；不轮询）
                    Task { await model.retry(.recentPlays) }
                })
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("discover.section.\(section.sectionID.rawValue)")
        }
    }
}
