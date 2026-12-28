import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 酷我歌单详情（S1-10）：头图/名称/创建者/首数/播放量/已载入说明 + 共享列表骨架；
/// 播放全部/随机/本页搜索/定位；点行与起播 = 当前可见列（origin `.playlist`）；下拉刷新；失败态+重试。
@MainActor
public struct PlaylistDetailScreen: View {
    @State private var model: PlaylistDetailModel
    private let player: PlayerModel
    private let favorites: FavoriteModel

    public init(summary: PlaylistSummary,
                repository: any DiscoverRepositoryProtocol,
                player: PlayerModel,
                favorites: FavoriteModel) {
        _model = State(initialValue: PlaylistDetailModel(summary: summary, repository: repository))
        self.player = player
        self.favorites = favorites
    }

    public var body: some View {
        DiscoverListScaffold(
            hero: { collapse in
                PlaylistDetailHero(name: model.title,
                                   metaText: DiscoverCopy.playlistMeta(songCount: model.totalSongCount,
                                                                      creator: model.creator),
                                   coverURL: model.coverURL,
                                   playCountText: "\(DiscoverCopy.shortCount(model.playCount)) 次播放",
                                   loadedNote: model.loadedNote,
                                   screenIdentifier: "screen.playlist",
                                   playCountIdentifier: "discover.playlist.playCount",
                                   loadedIdentifier: "discover.playlist.loaded",
                                   collapse: collapse)
            },
            phase: model.phase,
            tracks: model.tracks,
            notice: model.notice,
            rowIdentifier: "discover.playlist.row",
            favoriteIdentifier: "discover.playlist.row.favorite",
            favorites: favorites,
            player: player,
            origin: .playlist,
            // 歌单 hero meta 已含「N 首」：未筛选不重复计数行；本页搜索时显示筛选后计数。
            countText: { shown, total, filtering in
                filtering ? DiscoverCopy.listCount(shown: shown, total: total) : nil
            },
            onRetry: { Task { await model.retry() } },
            onRefresh: { await model.refresh() }
        )
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.start() }
    }
}
