import Observation
import JZCore
import JZDomain

/// 发现页主屏模型（FR-HOME-001/002/004/005/014）。
///
/// 只做三件事：持有引擎快照里已可见的 section/子行、订阅一次更新流、把下拉刷新 / 重试 / 回前台 / 关闭子行转给引擎。
/// 显隐、空、失败判定都在快照的 `display` 里算好（策略表唯一源），本模型与 Home 视图都不再判。
@MainActor
@Observable
public final class DiscoverModel {
    /// 当前要渲染的 section（按引擎给出的 D-09 顺序；不可见块已由 `visibleSections` 过滤）。
    public private(set) var sections: [DiscoverSectionSnapshot]
    /// 当前要渲染的子行（S2：歌单广场下的网易歌单子行；隐藏/关闭已由 `visibleSubRows` 过滤）。
    public private(set) var subRows: [DiscoverSubRowSnapshot]

    private let engine: DiscoverFeedEngine
    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private var subscribed = false

    /// `initial` 为 `AppContainer` 首帧同步取得的初值；订阅后以引擎快照的可见块为准。
    public init(engine: DiscoverFeedEngine, initial: [DiscoverSectionSnapshot],
                initialSubRows: [DiscoverSubRowSnapshot] = []) {
        self.engine = engine
        self.sections = DiscoverFeedSnapshot(sections: initial).visibleSections
        self.subRows = DiscoverFeedSnapshot(sections: [], subRows: initialSubRows).visibleSubRows
    }

    /// 首次调用订阅 `engine.updates()`（只订阅一次）；随后按本地日缓存策略启动自动取数。
    public func start() async {
        if !subscribed {
            subscribed = true
            let updates = await engine.updates()
            updatesTask = Task { [weak self] in
                for await snapshot in updates {
                    guard let self else { return }
                    self.sections = snapshot.visibleSections
                    self.subRows = snapshot.visibleSubRows
                }
            }
        }
        await engine.loadIfNeeded()
    }

    /// 下拉刷新：强制重取全部 section 与子行；失败时引擎保留旧内容并给出提示（FR-HOME-004）。
    public func refresh() async {
        await engine.refreshAll()
    }

    /// 单块重试（失败行 / 提示行）：只重取这一块（FR-HOME-002/014）。
    public func retry(_ id: DiscoverSectionID) async {
        await engine.retry(id)
    }

    /// 子行重试（失败行的「重试」）：只重取该子行。
    public func retrySubRow(_ id: DiscoverSubRowID) async {
        await engine.retrySubRow(id)
    }

    /// 关闭失败子行（仅失败行、仅本次会话；不持久化、不影响酷我与广场网易来源）。
    public func dismissSubRow(_ id: DiscoverSubRowID) async {
        await engine.dismissSubRow(id)
    }

    /// 取某个可见子行快照（隐藏/关闭的子行不在 `subRows` 里 → nil）。
    public func subRow(_ id: DiscoverSubRowID) -> DiscoverSubRowSnapshot? {
        subRows.first { $0.subRowID == id }
    }

    /// 回前台：本地重读；远程仅在跨本地日或尚未尝试时再取（FR-HOME-005）。
    public func handleForeground() async {
        await engine.handleForeground()
    }
}
