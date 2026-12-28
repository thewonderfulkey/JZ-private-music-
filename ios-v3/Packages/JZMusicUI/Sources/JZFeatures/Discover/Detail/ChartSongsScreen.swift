import SwiftUI
import JZCore
import JZDomain
import JZUI

/// 榜单整页（S1 酷我热歌；S2 参数化支持网易热歌）：固定 header + 共享列表骨架；
/// 官方 1–100 原序、官方 rank 不随本页搜索改变；点行 / 播放全部 / 随机 = 当前可见列（origin `.chart`）；
/// 行心形写 `FavoriteModel`。
///
/// `source` 默认 `.kuwo`：S1 酷我调用点与 identifier（`screen.chart`/`discover.chart.row`）保持不变；
/// 网易热歌传 `.netease` → `screen.neteaseChart`/`discover.neteaseChart.row`/`.favorite`（其余控件沿用 `discover.list.*`）。
@MainActor
public struct ChartSongsScreen: View {
    @State private var model: ChartSongsModel
    private let source: ChartSongsSource
    private let player: PlayerModel
    private let favorites: FavoriteModel

    public init(repository: any DiscoverRepositoryProtocol,
                source: ChartSongsSource = .kuwo,
                player: PlayerModel,
                favorites: FavoriteModel) {
        _model = State(initialValue: ChartSongsModel(repository: repository, source: source))
        self.source = source
        self.player = player
        self.favorites = favorites
    }

    public var body: some View {
        DiscoverListScaffold(
            hero: { collapse in
                DiscoverListTitleHeader(title: source.title,
                                        screenIdentifier: source.screenIdentifier,
                                        meta: metaText,
                                        collapse: collapse)
            },
            phase: model.phase,
            tracks: model.tracks,
            ranks: model.ranks,
            notice: model.notice,
            rowIdentifier: source.rowIdentifier,
            favoriteIdentifier: source.favoriteIdentifier,
            favorites: favorites,
            player: player,
            origin: .chart,
            // 榜单 header meta 已含「共 N 首」：未筛选不重复计数行；本页搜索时显示筛选后计数。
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

    /// 加载/失败时只写真实来源；拿到结果后写「共 N 首 · 官方榜 · 每日更新」。
    private var metaText: String {
        switch model.phase {
        case .loading, .failed:
            return source.sourceMeta
        case .ready, .empty:
            return source.meta(count: model.total)
        }
    }
}
