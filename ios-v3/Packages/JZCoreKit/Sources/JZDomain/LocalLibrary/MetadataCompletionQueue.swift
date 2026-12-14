import Foundation
import JZCore

/// 元数据补全队列（FR-LIB-002）：有状态、有上限、有失败上限，可落盘恢复。
///
/// 口径（`LocalLibraryPolicies.Completion`）：
/// - 同一个 `TrackID` 只一条；`done` 不再入队，`failed` 不自动重入（只有 `retryFailed` 显式重试）。
/// - `pending` 按 `updatedAt` 升序出队（先来先做）；`processing` 是本轮正在做的标记，
///   进程中断后重新 `load` 会回到 `pending`，任务不丢。
/// - 超过 `maxQueue` 时先丢最旧的 `done`，再丢最旧的 `failed`；`pending` 保留。
/// - 单条失败累计到 `maxAttempts` 才进入 `failed`，未到上限回到 `pending` 等下一轮。
/// - 落盘只走 `JSONFileStore`（`Envelope` 版本化）；读坏 → 空队列 + 警告诊断，写坏 → 错误诊断，都不崩。
public actor MetadataCompletionQueue: CompletionQueueing {
    private let store: JSONFileStore
    private let path: String
    private let diagnostics: (any DiagnosticsPort)?

    private var tasks: [CompletionTask] = []
    private var loaded = false

    public init(files: any FileStore,
                path: String = LocalLibraryPolicies.Completion.queuePath,
                diagnostics: (any DiagnosticsPort)? = nil) {
        self.store = JSONFileStore(files: files)
        self.path = path
        self.diagnostics = diagnostics
    }

    public func load() async {
        await ensureLoaded()
    }

    public func enqueue(_ trackIDs: [TrackID]) async {
        await ensureLoaded()
        let now = Date()
        var appended = false
        for trackID in trackIDs where !tasks.contains(where: { $0.trackID == trackID }) {
            tasks.append(CompletionTask(trackID: trackID, stage: .pending, attempts: 0,
                                        lastError: nil, updatedAt: now))
            appended = true
        }
        guard appended else { return }
        enforceCapacity()
        await persist()
    }

    public func status() async -> CompletionStatus {
        await ensureLoaded()
        return CompletionStatus(pending: count(.pending), processing: count(.processing),
                                done: count(.done), failed: count(.failed))
    }

    public func pending(limit: Int) async -> [TrackID] {
        await ensureLoaded()
        guard limit > 0 else { return [] }
        let ordered = tasks.enumerated()
            .filter { $0.element.stage == .pending }
            .sorted { lhs, rhs in
                if lhs.element.updatedAt != rhs.element.updatedAt {
                    return lhs.element.updatedAt < rhs.element.updatedAt
                }
                return lhs.offset < rhs.offset
            }
        return ordered.prefix(limit).map { $0.element.trackID }
    }

    public func markProcessing(_ id: TrackID) async {
        await ensureLoaded()
        guard let index = index(of: id) else {
            reportUnknown(id)
            return
        }
        guard tasks[index].stage == .pending else { return }
        tasks[index].stage = .processing
        tasks[index].updatedAt = Date()
        await persist()
    }

    public func markDone(_ id: TrackID) async {
        await ensureLoaded()
        guard let index = index(of: id) else {
            reportUnknown(id)
            return
        }
        guard tasks[index].stage != .done else { return }
        tasks[index].stage = .done
        tasks[index].lastError = nil
        tasks[index].updatedAt = Date()
        enforceCapacity()
        await persist()
    }

    public func markFailed(_ id: TrackID, error: String) async {
        await ensureLoaded()
        guard let index = index(of: id) else {
            reportUnknown(id)
            return
        }
        guard tasks[index].stage != .done else { return }
        let attempts = min(tasks[index].attempts + 1, LocalLibraryPolicies.Completion.maxAttempts)
        tasks[index].attempts = attempts
        tasks[index].lastError = error
        tasks[index].updatedAt = Date()
        tasks[index].stage = attempts >= LocalLibraryPolicies.Completion.maxAttempts
            ? .failed
            : .pending
        enforceCapacity()
        await persist()
    }

    public func remove(_ ids: [TrackID]) async {
        await ensureLoaded()
        let removing = Set(ids)
        let before = tasks.count
        tasks.removeAll { removing.contains($0.trackID) }
        guard tasks.count != before else { return }
        await persist()
    }

    public func retryFailed() async {
        await ensureLoaded()
        let now = Date()
        var changed = false
        for index in tasks.indices where tasks[index].stage == .failed {
            tasks[index].stage = .pending
            tasks[index].attempts = 0
            tasks[index].lastError = nil
            tasks[index].updatedAt = now
            changed = true
        }
        guard changed else { return }
        enforceCapacity()
        await persist()
    }

    // MARK: - 落盘 / 恢复

    private func ensureLoaded() async {
        guard !loaded else { return }
        let outcome = await store.load([CompletionTask].self, from: path)
        guard !loaded else { return }
        var normalized = NormalizedTasks(tasks: [], changed: false)
        switch outcome {
        case .loaded(let stored), .recoveredFromBackup(let stored):
            normalized = normalize(stored)
            tasks = normalized.tasks
        case .empty:
            tasks = []
        case .unrecoverable(let failure):
            tasks = []
            diagnostics?.record("metadata-queue-unreadable:\(failure)", level: .warning)
        }
        loaded = true
        if normalized.changed {
            await persist()
        }
    }

    private struct NormalizedTasks {
        var tasks: [CompletionTask]
        var changed: Bool
    }

    /// 读回的数据可能来自旧版本或被手改：去重、`processing` 归回 `pending`、按上限裁剪。
    private func normalize(_ stored: [CompletionTask]) -> NormalizedTasks {
        var unique: [CompletionTask] = []
        var indexByID: [TrackID: Int] = [:]
        var changed = false
        for task in stored {
            guard let existing = indexByID[task.trackID] else {
                indexByID[task.trackID] = unique.count
                unique.append(task)
                continue
            }
            changed = true
            if preferred(task, over: unique[existing]) {
                unique[existing] = task
            }
        }
        for index in unique.indices where unique[index].stage == .processing {
            unique[index].stage = .pending
            changed = true
        }
        let pruned = Self.pruned(unique, limit: LocalLibraryPolicies.Completion.maxQueue)
        if pruned.count != unique.count {
            changed = true
        }
        return NormalizedTasks(tasks: pruned, changed: changed)
    }

    /// 同一 `TrackID` 重复时保留更靠后的阶段（done > failed > processing > pending），
    /// 同阶段保留更新的 `updatedAt` —— 已完成的活不会被重跑，失败次数也不会被旧数据抹掉。
    private func preferred(_ candidate: CompletionTask, over current: CompletionTask) -> Bool {
        let candidateRank = stageRank(candidate.stage)
        let currentRank = stageRank(current.stage)
        if candidateRank != currentRank {
            return candidateRank > currentRank
        }
        return candidate.updatedAt > current.updatedAt
    }

    private func stageRank(_ stage: CompletionStage) -> Int {
        switch stage {
        case .pending: return 0
        case .processing: return 1
        case .failed: return 2
        case .done: return 3
        }
    }

    private func persist() async {
        do {
            try await store.save(tasks, to: path)
        } catch let failure {
            diagnostics?.record("metadata-queue-save-failed:\(failure)", level: .error)
        }
    }

    // MARK: - 上限裁剪

    private func enforceCapacity() {
        tasks = Self.pruned(tasks, limit: LocalLibraryPolicies.Completion.maxQueue)
    }

    /// 超上限：先淘汰最旧的 `done`，再淘汰最旧的 `failed`；`pending` 一条都不丢。
    private static func pruned(_ input: [CompletionTask], limit: Int) -> [CompletionTask] {
        var result = input
        while result.count > limit {
            if let index = oldestIndex(in: result, stage: .done) {
                result.remove(at: index)
            } else if let index = oldestIndex(in: result, stage: .failed) {
                result.remove(at: index)
            } else {
                break
            }
        }
        return result
    }

    private static func oldestIndex(in tasks: [CompletionTask],
                                    stage: CompletionStage) -> Int? {
        var found: Int?
        for index in tasks.indices where tasks[index].stage == stage {
            guard let current = found else {
                found = index
                continue
            }
            if tasks[index].updatedAt < tasks[current].updatedAt {
                found = index
            }
        }
        return found
    }

    // MARK: - 查询

    private func index(of id: TrackID) -> Int? {
        tasks.firstIndex { $0.trackID == id }
    }

    private func count(_ stage: CompletionStage) -> Int {
        tasks.filter { $0.stage == stage }.count
    }

    private func reportUnknown(_ id: TrackID) {
        diagnostics?.record("metadata-queue-unknown-task:\(id.key)", level: .warning)
    }
}
