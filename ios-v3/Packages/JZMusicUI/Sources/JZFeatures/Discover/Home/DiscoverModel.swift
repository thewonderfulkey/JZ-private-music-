import Observation
import JZCore
import JZDomain

/// 发现页主屏模型（FR-HOME-001/002/004/005/014）。
///
/// 只做三件事：持有引擎快照里已可见的 section、订阅一次更新流、把下拉刷新 / 重试 / 回前台转给引擎。
/// 显隐、空、失败判定都在快照的 `display` 里算好（策略表唯一源），本模型与 Home 视图都不再判。
@MainActor
@Observable
public final class DiscoverModel {
    /// 当前要渲染的 section（按引擎给出的 D-09 顺序；不可见块已由 `visibleSections` 过滤）。
    public private(set) var sections: [DiscoverSectionSnapshot]

    private let engine: DiscoverFeedEngine
    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private var subscribed = false

    /// `initial` 为 `AppContainer` 首帧同步取得的 section 初值；订阅后以引擎快照的可见块为准。
    public init(engine: DiscoverFeedEngine, initial: [DiscoverSectionSnapshot]) {
        self.engine = engine
        self.sections = DiscoverFeedSnapshot(sections: initial).visibleSections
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
                }
            }
        }
        await engine.loadIfNeeded()
    }

    /// 下拉刷新：强制重取全部 section；失败时引擎保留旧内容并给出提示（FR-HOME-004）。
    public func refresh() async {
        await engine.refreshAll()
    }

    /// 单块重试（失败行 / 提示行）：只重取这一块（FR-HOME-002/014）。
    public func retry(_ id: DiscoverSectionID) async {
        await engine.retry(id)
    }

    /// 回前台：本地重读；远程仅在跨本地日或尚未尝试时再取（FR-HOME-005）。
    public func handleForeground() async {
        await engine.handleForeground()
    }
}
