import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 最新单曲整页（S1-7）：固定 header + 共享列表骨架；保持仓库给的发行日倒序、不二次排序；
/// 无 rank；点行 / 播放全部 / 随机 = 当前可见列（origin `.discover`）。
@MainActor
public struct NewSongsScreen: View {
    @State private var model: NewSongsModel
    private let player: PlayerModel
    private let favorites: FavoriteModel

    public init(repository: any DiscoverRepositoryProtocol,
                player: PlayerModel,
                favorites: FavoriteModel) {
        _model = State(initialValue: NewSongsModel(repository: repository))
        self.player = player
        self.favorites = favorites
    }

    public var body: some View {
        DiscoverListScaffold(
            hero: { collapse in
                DiscoverListTitleHeader(title: DiscoverCopy.newReleasesTitle,
                                        screenIdentifier: "screen.newSongs",
                                        meta: metaText,
                                        collapse: collapse)
            },
            phase: model.phase,
            tracks: model.tracks,
            notice: model.notice,
            rowIdentifier: "discover.newSongs.row",
            favoriteIdentifier: "discover.newSongs.row.favorite",
            favorites: favorites,
            player: player,
            origin: .discover,
            // header meta 已含「共 N 首」：未筛选不重复计数行；本页搜索时显示筛选后计数。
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

    private var metaText: String {
        switch model.phase {
        case .loading, .failed:
            return DiscoverCopy.newReleasesSource
        case .ready, .empty:
            return DiscoverCopy.newSongsMeta(model.total)
        }
    }
}
