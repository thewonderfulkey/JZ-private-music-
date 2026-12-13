import Foundation
import Observation
import JZCore
import JZDomain

/// 收藏页的唯一状态入口：只读 `FavoriteState` 投影，写操作全部转发给 `FavoriteStoring`（FR-FAV-001）。
/// 视图不持集合、不自建收藏存储，心形与列表都读这一份状态（M5 计划 §3）。
@MainActor
@Observable
public final class FavoriteModel {
    /// 只读投影：所有心形都从这里判「是不是已收藏」。
    public private(set) var state: FavoriteState
    /// 收藏条目快照（最新在前）；列表按这个顺序展示。
    public private(set) var entries: [FavoriteEntry]

    private let store: any FavoriteStoring

    @ObservationIgnored private var started = false
    @ObservationIgnored private var listener: Task<Void, Never>?

    public init(store: any FavoriteStoring) {
        self.store = store
        self.state = .empty
        self.entries = []
    }

    /// 幂等：只订阅一次 `favoriteChanges()`，并完成首次加载；重复调用直接返回。
    public func start() async {
        guard !started else { return }
        started = true
        state = await store.favoriteState()
        entries = await store.favorites()
        let changes = await store.favoriteChanges()
        listener = Task { [weak self] in
            for await next in changes {
                guard let self else { return }
                await self.apply(next)
            }
        }
    }

    public func isFavorite(_ id: TrackID) -> Bool {
        state.contains(id)
    }

    public func toggle(_ track: DisplayedTrack) async {
        _ = await store.toggleFavorite(track)
    }

    public func remove(_ id: TrackID) async {
        await store.removeFavorite(id)
    }

    /// 收到变化后刷新投影，再按 store 的真实顺序重读快照（不本地维护第二份收藏）。
    private func apply(_ next: FavoriteState) async {
        state = next
        entries = await store.favorites()
    }
}
