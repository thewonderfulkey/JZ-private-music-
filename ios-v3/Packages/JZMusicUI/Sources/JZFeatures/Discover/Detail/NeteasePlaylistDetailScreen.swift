import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 网易歌单详情（S2）：头图/名称/创建者/首数/（>0 时）播放量/已载入说明 + 共享列表骨架；
/// 播放全部/随机/本页搜索/定位/心形；点行与起播 = 当前可见列（origin `.playlist`）；下拉刷新；失败态+重试。
///
/// 入口：Banner 卡（只有 playlistID + 标题）、首页网易歌单子行卡、歌单广场网易卡。
/// 三个入口都传 fallback（名称/封面/首数），加载期不空白、不显示 fake 0。
@MainActor
public struct NeteasePlaylistDetailScreen: View {
    @State private var model: NeteasePlaylistDetailModel
    private let player: PlayerModel
    private let favorites: FavoriteModel

    public init(playlistID: String,
                fallbackName: String = "",
                fallbackCoverURL: String? = nil,
                fallbackSongCount: Int? = nil,
                fallbackCreator: String = "",
                repository: any DiscoverRepositoryProtocol,
                player: PlayerModel,
                favorites: FavoriteModel) {
        _model = State(initialValue: NeteasePlaylistDetailModel(
            playlistID: playlistID,
            fallbackName: fallbackName,
            fallbackCoverURL: fallbackCoverURL,
            fallbackSongCount: fallbackSongCount,
            fallbackCreator: fallbackCreator,
            repository: repository
        ))
        self.player = player
        self.favorites = favorites
    }

    public var body: some View {
        DiscoverListScaffold(
            hero: { collapse in
                PlaylistDetailHero(name: model.title,
                                   metaText: model.metaText,
                                   coverURL: model.coverURL,
                                   playCountText: model.playCountText,
                                   loadedNote: model.loadedNote,
                                   screenIdentifier: "screen.neteasePlaylist",
                                   playCountIdentifier: "discover.neteasePlaylist.playCount",
                                   loadedIdentifier: "discover.neteasePlaylist.loaded",
                                   collapse: collapse)
            },
            phase: model.phase,
            tracks: model.tracks,
            notice: model.notice,
            rowIdentifier: "discover.neteasePlaylist.row",
            favoriteIdentifier: "discover.neteasePlaylist.row.favorite",
            favorites: favorites,
            player: player,
            origin: .playlist,
            // hero meta/「已载入 X / 共 N 首」已含数量：未筛选不重复计数行；本页搜索时显示筛选后计数。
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
