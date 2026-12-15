import Foundation
import JZCore

/// 子行（S2：歌单广场下的网易歌单子行）状态：与 section 同一套语义（loading/loaded/stale/failed），
/// 另有 `dismissed`（关闭仅作用于失败行、仅本次会话）。
enum DiscoverSubRowState: Equatable, Sendable {
    case loading
    case loaded([PlaylistSummary])
    case stale([PlaylistSummary], AppFailure)
    case failed(AppFailure)
    case dismissed

    var items: [PlaylistSummary]? {
        switch self {
        case .loaded(let items), .stale(let items, _): return items
        case .loading, .failed, .dismissed: return nil
        }
    }
}

/// 子行状态机（独立类型，供 `DiscoverFeedEngine` 委托；满足 G06 单类型 ≤400 行）。
///
/// 口径与 section 完全一致（FR-HOME-002/004/005/014）：
/// - 本地日：当日已成功/已尝试 → 自动加载零请求；跨日/回前台再取；
/// - 取消不是失败：`.failure(.cancelled)` 或整轮任务取消 → 不写 failed/stale，清 attemptedDay；
/// - 有旧内容失败 → `.stale`（旧内容+提示）；无内容失败/空 → 失败行（策略表映射）；
/// - `dismiss` 只对失败行（`.failed` 或空数据）生效；关闭只改本子行状态、仅本次会话、不持久化。
struct DiscoverSubRowTracker: Sendable {
    private let order: [DiscoverSubRowID]
    private var states: [DiscoverSubRowID: DiscoverSubRowState]
    private var cachedDays: [DiscoverSubRowID: LocalDay] = [:]
    private var attemptedDays: [DiscoverSubRowID: LocalDay] = [:]

    init(loaders: [DiscoverSubRowLoader], primed: DiscoverPrimedSubRows) {
        var ids: [DiscoverSubRowID] = []
        var initial: [DiscoverSubRowID: DiscoverSubRowState] = [:]
        var initialDays: [DiscoverSubRowID: LocalDay] = [:]
        let present = Set(loaders.map(\.id))
        for id in DiscoverSubRowID.allCases where present.contains(id) {
            ids.append(id)
            if let entry = primed[id] {
                initial[id] = .loaded(entry.items)
                initialDays[id] = entry.day
            } else {
                initial[id] = .loading
            }
        }
        self.order = ids
        self.states = initial
        self.cachedDays = initialDays
    }

    var ids: [DiscoverSubRowID] { order }

    func state(for id: DiscoverSubRowID) -> DiscoverSubRowState {
        states[id] ?? .loading
    }

    func isDismissed(_ id: DiscoverSubRowID) -> Bool {
        states[id] == .dismissed
    }

    /// 自动加载调度判定：返回 false 表示今日已成功/已尝试、或已关闭 → 跳过（零请求）。
    /// 返回 true 时已预记 `attemptedDay`（失败尝试也算今天已取过；取消时由 `rollbackAttempted` 回滚）。
    mutating func shouldAutoLoad(_ id: DiscoverSubRowID, day: LocalDay) -> Bool {
        guard states[id] != .dismissed else { return false }
        guard DiscoverSubRowDisplayPolicy.rule(for: id).cachesDaily else { return true }
        if cachedDays[id] == day || attemptedDays[id] == day { return false }
        attemptedDays[id] = day
        return true
    }

    mutating func rollbackAttempted(_ id: DiscoverSubRowID) {
        attemptedDays[id] = nil
    }

    /// 回写一次加载结果；返回是否需要 publish（状态是否变化）。
    @discardableResult
    mutating func apply(_ result: Result<[PlaylistSummary], AppFailure>,
                        id: DiscoverSubRowID, day: LocalDay, taskCancelled: Bool) -> Bool {
        if isCancellation(result, taskCancelled: taskCancelled) {
            attemptedDays[id] = nil
            let current = states[id] ?? .loading
            if current.items == nil, current != .loading, current != .dismissed {
                states[id] = .loading
                return true
            }
            return false
        }
        // 关闭是本次会话的终态：已关闭的子行不被任何在途结果复活。
        if states[id] == .dismissed { return false }

        let isRemote = DiscoverSubRowDisplayPolicy.rule(for: id).cachesDaily
        let newState: DiscoverSubRowState
        switch result {
        case .success(let items):
            newState = .loaded(items)
            if isRemote {
                cachedDays[id] = day
                attemptedDays[id] = day
            }
        case .failure(let failure):
            if let old = states[id]?.items, !old.isEmpty {
                newState = .stale(old, failure)
            } else {
                newState = .failed(failure)
            }
        }
        guard states[id] != newState else { return false }
        states[id] = newState
        return true
    }

    /// 关闭失败子行：只允许 `.failed` 或空数据（`.loaded([])`/`.stale([])`，策略映射为失败行）；返回是否变化。
    @discardableResult
    mutating func dismiss(_ id: DiscoverSubRowID) -> Bool {
        guard let current = states[id] else { return false }
        let dismissible: Bool
        switch current {
        case .failed:
            dismissible = true
        case .loaded(let items), .stale(let items, _):
            dismissible = items.isEmpty
        case .loading, .dismissed:
            dismissible = false
        }
        guard dismissible else { return false }
        states[id] = .dismissed
        return true
    }

    var snapshots: [DiscoverSubRowSnapshot] {
        order.map { Self.snapshot(id: $0, state: states[$0] ?? .loading) }
    }

    private func isCancellation(_ result: Result<[PlaylistSummary], AppFailure>,
                                 taskCancelled: Bool) -> Bool {
        switch result {
        case .success:
            return false
        case .failure(.cancelled):
            return true
        case .failure:
            return taskCancelled
        }
    }

    static func snapshot(id: DiscoverSubRowID,
                         state: DiscoverSubRowState) -> DiscoverSubRowSnapshot {
        let rule = DiscoverSubRowDisplayPolicy.rule(for: id)
        let items: [PlaylistSummary]
        let runtime: DiscoverSubRowRuntime
        switch state {
        case .loading:
            items = []
            runtime = .loading
        case .loaded(let loaded):
            items = loaded
            runtime = .loaded(isEmpty: loaded.isEmpty)
        case .stale(let stale, _):
            items = stale
            runtime = .stale(isEmpty: stale.isEmpty)
        case .failed(let failure):
            items = []
            runtime = .failed(failure)
        case .dismissed:
            items = []
            runtime = .dismissed
        }
        let display = DiscoverSubRowDisplayPolicy.display(runtime: runtime, rule: rule)
        return DiscoverSubRowSnapshot(subRowID: id, items: items, display: display)
    }
}
