import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 歌手页（S1-12）：头像/名字/别名/`DiscoverCopy.artistMeta`（>0 才显示）+ 共享列表骨架
/// （播放全部/随机/本页搜索/定位/心形）；50/页手动「显示更多」+ 进度 + 更多失败重试 + 到头文案；
/// 点行 / 播放全部 / 随机 = 当前可见列（origin `.artist`）；下拉刷新。
@MainActor
public struct ArtistDetailScreen: View {
    @State private var model: ArtistDetailModel
    private let artist: ArtistSummary
    private let player: PlayerModel
    private let favorites: FavoriteModel
    private let rowIdentifier: String
    private let favoriteIdentifier: String
    private let titleIdentifier: String
    private let navigationTitleText: String

    public init(artist: ArtistSummary,
                repository: any DiscoverRepositoryProtocol,
                player: PlayerModel,
                favorites: FavoriteModel,
                rowIdentifier: String = "discover.artist.row",
                favoriteIdentifier: String = "discover.artist.row.favorite",
                titleIdentifier: String = "screen.artist",
                navigationTitleText: String = "") {
        _model = State(initialValue: ArtistDetailModel(artist: artist, repository: repository))
        self.artist = artist
        self.player = player
        self.favorites = favorites
        self.rowIdentifier = rowIdentifier
        self.favoriteIdentifier = favoriteIdentifier
        self.titleIdentifier = titleIdentifier
        self.navigationTitleText = navigationTitleText
    }

    public var body: some View {
        DiscoverListScaffold(
            hero: { collapse in
                ArtistDetailHero(artist: artist,
                                 meta: DiscoverCopy.artistMeta(fans: artist.fans,
                                                               songCount: artist.songCount,
                                                               albumCount: artist.albumCount),
                                 titleIdentifier: titleIdentifier,
                                 collapse: collapse)
            },
            phase: model.phase,
            tracks: model.tracks,
            notice: model.notice,
            rowIdentifier: rowIdentifier,
            favoriteIdentifier: favoriteIdentifier,
            favorites: favorites,
            player: player,
            origin: .artist,
            // 歌手页 header 已有总曲数、底部已有「已显示 X / 总数」：未筛选不再重复「共 20 首」；
            // 本页搜索时显示筛选后计数。
            countText: { shown, total, filtering in
                filtering ? DiscoverCopy.listCount(shown: shown, total: total) : nil
            },
            footer: AnyView(footer),
            onRetry: { Task { await model.retry() } },
            onRefresh: { await model.refresh() }
        )
        .navigationTitle(navigationTitleText)
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.start() }
    }

    /// 尾部：进度（常驻）+ 显示更多 / 加载中 spinner / 更多失败重试 / 已全部加载。
    private var footer: some View {
        DiscoverLoadMoreFooter(
            progressText: DiscoverCopy.artistProgress(shown: model.tracks.count,
                                                      total: model.progressTotal),
            progressIdentifier: "discover.artist.progress",
            failureText: model.moreFailure.map { _ in
                DiscoverCopy.artistMoreFailed(shown: model.tracks.count,
                                              total: model.progressTotal)
            },
            isLoadingMore: model.isLoadingMore,
            hasMore: model.hasMore,
            manualMoreTitle: DiscoverCopy.artistLoadMore,
            manualMoreIdentifier: "discover.artist.more",
            endText: model.hasMore ? nil : DiscoverCopy.artistAllLoaded(model.tracks.count),
            endIdentifier: "discover.artist.allLoaded",
            onMore: { Task { await model.loadMore() } },
            onRetry: { Task { await model.retryMore() } }
        )
    }
}
