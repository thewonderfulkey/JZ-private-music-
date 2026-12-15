import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 酷我热歌整页（S1-6）：固定 header + 共享列表骨架；官方 1–100 原序、官方 rank 不随本页搜索改变；
/// 点行 / 播放全部 / 随机 = 当前可见列（origin `.chart`）；行心形写 `FavoriteModel`。
@MainActor
public struct ChartSongsScreen: View {
    @State private var model: ChartSongsModel
    private let player: PlayerModel
    private let favorites: FavoriteModel

    public init(repository: any DiscoverRepositoryProtocol,
                player: PlayerModel,
                favorites: FavoriteModel) {
        _model = State(initialValue: ChartSongsModel(repository: repository))
        self.player = player
        self.favorites = favorites
    }

    public var body: some View {
        DiscoverListScaffold(
            hero: DiscoverListTitleHeader(title: DiscoverCopy.kuwoHotTitle,
                                          screenIdentifier: "screen.chart",
                                          meta: metaText),
            phase: model.phase,
            tracks: model.tracks,
            ranks: model.ranks,
            notice: model.notice,
            rowIdentifier: "discover.chart.row",
            favoriteIdentifier: "discover.chart.row.favorite",
            favorites: favorites,
            player: player,
            origin: .chart,
            onRetry: { Task { await model.retry() } },
            onRefresh: { await model.refresh() }
        )
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.start() }
    }

    /// 加载/失败时只写真实来源；拿到结果后写「共 N 首 · 酷我官方榜 · 每日更新」。
    private var metaText: String {
        switch model.phase {
        case .loading, .failed:
            return DiscoverCopy.kuwoHotSource
        case .ready, .empty:
            return DiscoverCopy.kuwoChartMeta(model.total)
        }
    }
}
