import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 发现页「我的歌单」模块（M8-6 IMP；FR-HOME-012）。
///
/// - 只在已有导入歌单时出现：显隐/空/失败由策略表决定（`DiscoverPolicies.rule(for: .myPlaylists)`：
///   loading/empty/failure 全 hidden、`cachesDaily=false` 本地 section 每次重读），本视图不判空/不判显隐；
/// - D-09 位置：最近播放之后、最新单曲之前（顺序由 `DiscoverSectionID.sectionOrder` 与 loader 注册决定）；
/// - 标题「我的歌单」+ `N 个` + 「查看全部」→ `MyPlaylistsScreen`；横滑 300×100 卡（`PlaylistImportCard`）→ 详情；
/// - 模块只读：不放入口/空态引导（导入唯一入口 = 设置 → 歌单 → 导入歌单）；
/// - 数据变更后的刷新由 `PlaylistImportModel.onChanged → DiscoverModel.retry(.myPlaylists)` 驱动（不轮询）。
@MainActor
struct DiscoverHomeMyPlaylistsSection: View {
    let summaries: [ImportedPlaylistSummary]
    let playlistImport: PlaylistImportModel
    let player: PlayerModel
    let favorites: FavoriteModel

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            DiscoverHomeHeader(title: PlaylistImportCopy.title,
                               meta: PlaylistImportCopy.moduleCount(summaries.count),
                               viewAllIdentifier: "discover.viewAll.myPlaylists") {
                MyPlaylistsScreen(model: playlistImport, player: player, favorites: favorites)
            }
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: Spacing.m) {
                    ForEach(summaries) { summary in
                        NavigationLink {
                            ImportedPlaylistDetailScreen(playlistID: summary.id,
                                                         model: playlistImport,
                                                         player: player,
                                                         favorites: favorites)
                        } label: {
                            PlaylistImportCard(summary: summary)
                        }
                        .buttonStyle(.jzPressSubtle)
                        .accessibilityIdentifier("discover.myPlaylists.card")
                        .accessibilityLabel(
                            "\(summary.name)，\(summary.songCount) 首，\(summary.platformDisplayName)"
                        )
                    }
                }
                .padding(.horizontal, Spacing.l)
            }
            .scrollIndicators(.never)
        }
    }
}
