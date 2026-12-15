import Foundation
import JZCore

/// 发现页首页引擎：每块独立状态 + 每日缓存跳过 + 最多 4 路并发 + 快照流（plan §2.4）。
///
/// 口径（FR-HOME-002/004/005/014）：
/// - 初始状态来自 `DiscoverPrimedCache`（同步 prime）：有缓存 → `.loaded`（含旧日）；无 → `.loading`。
/// - 远程 section = `DiscoverPolicies.rule(for:).cachesDaily`；本地 section（最近播放/我的歌单）每次重读。
/// - 自动取数（`loadIfNeeded` / `handleForeground`）：远程当天已成功（`cachedDay == today`）或已尝试
///   （`attemptedDay == today`，失败也算）→ 跳过（零请求）；否则 `force=false` 加载，有旧内容不切骨架。
/// - 手动（`refreshAll` / `retry`）：全部/单块 `force=true`，期间不清空、不切骨架；失败保留旧内容 → `.stale`。
/// - 只输出带 loader 的 section，按 D-09 顺序；`display` 一律由 `DiscoverDisplayPolicy` 计算（唯一策略源）。
/// - 单块失败不影响其他块；每块状态变化即 `yield` 快照（`updates()` 订阅先收到当前快照）。
/// - S2：子行（`DiscoverSubRowLoader`：网易歌单子行）状态与调度委托 `DiscoverSubRowTracker`，
///   与 section 同缓存日/并发/取消/重试口径；`display` 由 `DiscoverSubRowDisplayPolicy` 计算；
///   关闭只作用于失败行、仅本次会话（`dismissSubRow`）。
public actor DiscoverFeedEngine {
    private struct PendingLoad: Sendable {
        let target: PendingTarget
        let force: Bool
        let isDaily: Bool
    }

    /// 带 loader 的 section（D-09 顺序；供 `initialSnapshot`/诊断使用）。
    public nonisolated let loaderIDs: [DiscoverSectionID]
    /// 带 loader 的子行（固定顺序；S2 目前只有网易歌单子行）。
    public nonisolated let subRowIDs: [DiscoverSubRowID]

    private let loaders: [DiscoverSectionID: DiscoverSectionLoader]
    private let orderedLoaders: [DiscoverSectionLoader]
    private let subRowLoaders: [DiscoverSubRowID: DiscoverSubRowLoader]
    private let orderedSubRowLoaders: [DiscoverSubRowLoader]
    private let now: @Sendable () -> Date
    private let calendar: Calendar

    private var states: [DiscoverSectionID: DiscoverSectionState]
    private var cachedDays: [DiscoverSectionID: LocalDay] = [:]
    private var attemptedDays: [DiscoverSectionID: LocalDay] = [:]
    private var subRows: DiscoverSubRowTracker

    private var continuations: [UUID: AsyncStream<DiscoverFeedSnapshot>.Continuation] = [:]

    public init(loaders: [DiscoverSectionLoader],
                primed: DiscoverPrimedCache = [:],
                subRowLoaders: [DiscoverSubRowLoader] = [],
                primedSubRows: DiscoverPrimedSubRows = [:],
                now: @escaping @Sendable () -> Date = Date.init,
                calendar: Calendar = .current) {
        var byID: [DiscoverSectionID: DiscoverSectionLoader] = [:]
        for loader in loaders { byID[loader.id] = loader }
        let orderedIDs = DiscoverPolicies.ordered(Array(byID.keys))
        var ordered: [DiscoverSectionLoader] = []
        var initialStates: [DiscoverSectionID: DiscoverSectionState] = [:]
        var initialCachedDays: [DiscoverSectionID: LocalDay] = [:]
        for id in orderedIDs {
            guard let loader = byID[id] else { continue }
            ordered.append(loader)
            if let entry = primed[id], entry.content.sectionID == id {
                initialStates[id] = .loaded(entry.content)
                initialCachedDays[id] = entry.day
            } else {
                initialStates[id] = .loading
            }
        }

        var subByID: [DiscoverSubRowID: DiscoverSubRowLoader] = [:]
        for loader in subRowLoaders { subByID[loader.id] = loader }
        let tracker = DiscoverSubRowTracker(loaders: subRowLoaders, primed: primedSubRows)

        self.loaderIDs = orderedIDs
        self.subRowIDs = tracker.ids
        self.loaders = byID
        self.orderedLoaders = ordered
        self.subRowLoaders = subByID
        self.orderedSubRowLoaders = tracker.ids.compactMap { subByID[$0] }
        self.states = initialStates
        self.cachedDays = initialCachedDays
        self.subRows = tracker
        self.now = now
        self.calendar = calendar
    }

    // MARK: - 首帧同步初值

    /// 首帧同步初值（`AppContainer` 在构造模型前调用）：有缓存 → `.loaded`（含旧日）；
    /// 无缓存 → `.loading`；`display` 由策略表算出（未实现模块没有 loader → 不出现在快照）。
    public nonisolated static func initialSnapshot(loaderIDs: [DiscoverSectionID],
                                                   primed: DiscoverPrimedCache,
                                                   subRowIDs: [DiscoverSubRowID] = [],
                                                   primedSubRows: DiscoverPrimedSubRows = [:])
        -> DiscoverFeedSnapshot {
        let ordered = DiscoverPolicies.ordered(loaderIDs)
        let sections = ordered.map { id -> DiscoverSectionSnapshot in
            let state: DiscoverSectionState
            if let entry = primed[id], entry.content.sectionID == id {
                state = .loaded(entry.content)
            } else {
                state = .loading
            }
            return makeSnapshot(id: id, state: state)
        }
        let orderedSubRows = DiscoverSubRowID.allCases.filter { subRowIDs.contains($0) }
        let subRowSnapshots = orderedSubRows.map { id -> DiscoverSubRowSnapshot in
            let state: DiscoverSubRowState
            if let entry = primedSubRows[id] {
                state = .loaded(entry.items)
            } else {
                state = .loading
            }
            return DiscoverSubRowTracker.snapshot(id: id, state: state)
        }
        return DiscoverFeedSnapshot(sections: sections, subRows: subRowSnapshots)
    }

    // MARK: - 读取与订阅

    public func snapshot() -> DiscoverFeedSnapshot {
        let sections = orderedLoaders.map {
            Self.makeSnapshot(id: $0.id, state: states[$0.id] ?? .loading)
        }
        return DiscoverFeedSnapshot(sections: sections, subRows: subRows.snapshots)
    }

    /// 订阅快照：订阅成功先立刻收到当前快照，之后每次状态变化收到一次。
    public func updates() -> AsyncStream<DiscoverFeedSnapshot> {
        let current = snapshot()
        return AsyncStream { continuation in
            let id = UUID()
            continuations[id] = continuation
            continuation.yield(current)
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeObserver(id) }
            }
        }
    }

    // MARK: - 自动加载（冷启 / 回前台）

    /// 冷启后自动取数：本地 section 重读；远程 section 当天已缓存或已尝试 → 跳过（零请求）。
    public func loadIfNeeded() async {
        await runAutomaticLoads()
    }

    /// 回前台：本地 section 重读；远程仅当 `cachedDay != today` 且 `attemptedDay != today` 才加载。
    public func handleForeground() async {
        await runAutomaticLoads()
    }

    // MARK: - 手动刷新 / 重试

    /// 下拉刷新：全部 loader 强制重取（远程 `force=true`，本地重读）；期间不清空、不切骨架。
    /// 已关闭的失败子行保持隐藏（关闭仅本次会话；不因刷新复活）。
    public func refreshAll() async {
        let day = today()
        var pending = orderedLoaders.map {
            PendingLoad(target: .section($0), force: true,
                        isDaily: DiscoverPolicies.rule(for: $0.id).cachesDaily)
        }
        pending += orderedSubRowLoaders.compactMap { loader -> PendingLoad? in
            guard !subRows.isDismissed(loader.id) else { return nil }
            return PendingLoad(target: .subRow(loader), force: true,
                               isDaily: DiscoverSubRowDisplayPolicy.rule(for: loader.id).cachesDaily)
        }
        await run(pending, day: day)
    }

    /// 单块重试：`force=true`，语义同 refreshAll 的单块版本；未知 id 无操作。
    public func retry(_ id: DiscoverSectionID) async {
        guard let loader = loaders[id] else { return }
        let day = today()
        await run([PendingLoad(target: .section(loader), force: true,
                               isDaily: DiscoverPolicies.rule(for: id).cachesDaily)], day: day)
    }

    /// 子行重试（失败行的「重试」）：`force=true`；已关闭的子行不复活（仅本次会话关闭）。
    public func retrySubRow(_ id: DiscoverSubRowID) async {
        guard let loader = subRowLoaders[id], !subRows.isDismissed(id) else { return }
        let day = today()
        await run([PendingLoad(target: .subRow(loader), force: true,
                               isDaily: DiscoverSubRowDisplayPolicy.rule(for: id).cachesDaily)],
                  day: day)
    }

    /// 关闭失败子行（仅失败行可关闭：`.failed` 或空数据失败行；仅本次会话、不持久化、不影响酷我与广场网易来源）。
    public func dismissSubRow(_ id: DiscoverSubRowID) async {
        guard subRows.dismiss(id) else { return }
        publish()
    }

    // MARK: - 调度

    private func runAutomaticLoads() async {
        let day = today()
        var pending: [PendingLoad] = []
        for loader in orderedLoaders {
            let isDaily = DiscoverPolicies.rule(for: loader.id).cachesDaily
            if isDaily {
                if cachedDays[loader.id] == day || attemptedDays[loader.id] == day { continue }
                // 调度时即记 attemptedDay：失败尝试也算「今天已取过」，并发的第二次自动加载也跳过。
                attemptedDays[loader.id] = day
                pending.append(PendingLoad(target: .section(loader), force: false, isDaily: true))
            } else {
                pending.append(PendingLoad(target: .section(loader), force: false, isDaily: false))
            }
        }
        for loader in orderedSubRowLoaders where subRows.shouldAutoLoad(loader.id, day: day) {
            pending.append(PendingLoad(target: .subRow(loader), force: false,
                                       isDaily: DiscoverSubRowDisplayPolicy.rule(for: loader.id).cachesDaily))
        }
        await run(pending, day: day)
    }

    /// 按 D-09 顺序分块（每块 ≤ `DiscoverLimits.maxConcurrentLoads`），块内并发、块间串行；子行排在 section 之后。
    /// 每块完成即回写状态并 publish（不必等全部加载完）。
    /// 取消语义：视图任务被取消（如刚进发现页就 push 详情）时，子任务继承取消；取消结果不得写成失败、
    /// 不得污染 `attemptedDay`；未启动的块回滚预记的 `attemptedDay`，下次自动加载可重试。
    private func run(_ pending: [PendingLoad], day: LocalDay) async {
        let ordered = pending.sorted { $0.target.orderIndex < $1.target.orderIndex }
        if Task.isCancelled {
            rollbackAttemptedDays(for: ordered)
            return
        }
        var start = 0
        while start < ordered.count {
            if Task.isCancelled {
                rollbackAttemptedDays(for: Array(ordered[start...]))
                return
            }
            let end = min(start + DiscoverLimits.maxConcurrentLoads, ordered.count)
            let chunk = Array(ordered[start..<end])
            await withTaskGroup(of: Void.self) { group in
                for item in chunk {
                    let target = item.target
                    let force = item.force
                    group.addTask { [weak self] in
                        switch target {
                        case .section(let loader):
                            let result = await loader.load(force)
                            let cancelled = Task.isCancelled
                            await self?.apply(result, id: loader.id, day: day,
                                              taskCancelled: cancelled)
                        case .subRow(let loader):
                            let result = await loader.load(force)
                            let cancelled = Task.isCancelled
                            await self?.applySubRow(result, id: loader.id, day: day,
                                                    taskCancelled: cancelled)
                        }
                    }
                }
                await group.waitForAll()
            }
            start = end
        }
    }

    /// 取消不是失败：`.failure(.cancelled)` 或整轮任务已取消时，不写 failed/stale；
    /// 有内容保留内容（原状态不动），无内容回 `.loading`；清掉 attemptedDay 允许下次自动加载重试。
    private func apply(_ result: Result<DiscoverSectionContent, AppFailure>,
                       id: DiscoverSectionID, day: LocalDay, taskCancelled: Bool) {
        if isCancellation(result, taskCancelled: taskCancelled) {
            attemptedDays[id] = nil
            let current = states[id] ?? .loading
            if current.content == nil, current != .loading {
                states[id] = .loading
                publish()
            }
            return
        }

        let isRemote = DiscoverPolicies.rule(for: id).cachesDaily
        let outcome: Result<DiscoverSectionContent, AppFailure>
        switch result {
        case .success(let content):
            // loader 返回别的 section → 视为失败，不把错块写进本块（防串块/假内容）。
            outcome = content.sectionID == id
                ? .success(content)
                : .failure(.unknown("discover-section-mismatch"))
        case .failure(let failure):
            outcome = .failure(failure)
        }

        let newState: DiscoverSectionState
        switch outcome {
        case .success(let content):
            newState = .loaded(content)
            if isRemote {
                cachedDays[id] = day
                attemptedDays[id] = day
            }
        case .failure(let failure):
            if let old = states[id]?.content {
                newState = .stale(old, failure)
            } else {
                newState = .failed(failure)
            }
        }

        guard states[id] != newState else { return }
        states[id] = newState
        publish()
    }

    private func applySubRow(_ result: Result<[PlaylistSummary], AppFailure>,
                             id: DiscoverSubRowID, day: LocalDay, taskCancelled: Bool) {
        if subRows.apply(result, id: id, day: day, taskCancelled: taskCancelled) {
            publish()
        }
    }

    /// 取消判定：loader 明确回 `.cancelled`，或整轮任务已取消时的失败结果（适配器可能把取消映射成别的失败）。
    private func isCancellation(_ result: Result<DiscoverSectionContent, AppFailure>,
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

    /// 只回滚「本次自动加载预记的远程目标」；强制加载不预记 attemptedDay，也不动旧值。
    private func rollbackAttemptedDays(for pending: [PendingLoad]) {
        for item in pending where !item.force && item.isDaily {
            switch item.target {
            case .section(let loader):
                attemptedDays[loader.id] = nil
            case .subRow(let loader):
                subRows.rollbackAttempted(loader.id)
            }
        }
    }

    private func publish() {
        let current = snapshot()
        for continuation in continuations.values {
            continuation.yield(current)
        }
    }

    private func removeObserver(_ id: UUID) {
        continuations[id] = nil
    }

    private func today() -> LocalDay {
        LocalDay.today(now: now(), calendar: calendar)
    }

    private nonisolated static func makeSnapshot(id: DiscoverSectionID,
                                                 state: DiscoverSectionState)
        -> DiscoverSectionSnapshot {
        let rule = DiscoverPolicies.rule(for: id)
        let display = DiscoverDisplayPolicy.display(runtime: state.runtime, rule: rule)
        return DiscoverSectionSnapshot(sectionID: id, state: state, display: display)
    }
}

/// 一次调度目标：section 或子行（子行排在 section 之后，共享同一并发上限/取消/回滚口径）。
private enum PendingTarget: Sendable {
    case section(DiscoverSectionLoader)
    case subRow(DiscoverSubRowLoader)

    var orderIndex: Int {
        switch self {
        case .section(let loader):
            return DiscoverPolicies.index(of: loader.id)
        case .subRow(let loader):
            let index = DiscoverSubRowID.allCases.firstIndex(of: loader.id) ?? 0
            return 100 + index
        }
    }
}
