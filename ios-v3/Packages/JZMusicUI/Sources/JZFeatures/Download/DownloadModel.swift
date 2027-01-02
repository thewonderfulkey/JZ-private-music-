import Foundation
import Observation
import JZCore
import JZDomain

/// 下载面板阶段：全部从 `items` + `pendingID` 推导，面板自己不存第二份状态。
public enum DownloadPanelPhase: Equatable {
    case choosingTier
    case preparing
    case confirming(DownloadItem)
    /// T130：库里已有同一录音的已完成条目，等用户选（两份并存 / 覆盖本地 / 取消）。
    case duplicate(DownloadDuplicatePrompt)
    case downloading(DownloadItem)
    case verifying(DownloadItem)
    case completed(DownloadItem)
    case failed(AppFailure)
}

/// 页面横幅提示：文案只来自 `FailureCopy`（G15）。
public enum DownloadAlert: Equatable {
    case saveLocationFailed
    case rejected(AppFailure)

    public var text: String {
        switch self {
        case .saveLocationFailed: return FailureCopy.downloadSaveLocationFailed
        case .rejected(let failure): return FailureCopy.message(for: failure)
        }
    }

    public var identifier: String {
        switch self {
        case .saveLocationFailed: return "downloads.saveLocation.failed"
        case .rejected: return "downloads.alert"
        }
    }
}

/// 下载页的一组（三组顺序固定：进行中 → 已完成 → 失败；空组不出现）。
public struct DownloadListSection: Identifiable, Equatable {
    public let group: DownloadGroup
    public let items: [DownloadItem]

    public var id: String { group.rawValue }
}

/// 批量删除的只读进度投影：`done` 是已完成的删除数，`total` 是本次快照的选择数。
public struct DownloadDeleteProgress: Equatable, Sendable {
    public let done: Int
    public let total: Int

    public init(done: Int, total: Int) {
        self.done = max(0, done)
        self.total = max(0, total)
    }

    public var fraction: Double {
        guard total > 0 else { return 0 }
        return min(1, max(0, Double(done) / Double(total)))
    }
}

/// 发给 `DownloadServing` 的一次入队方式（T130：确认结果路由）。
private enum DuplicateEnqueueMode {
    case normal
    case keepBoth
    case replace([DownloadID])
}

/// 下载功能唯一状态入口（FR-DL-001）：播放页 / 结果行 / 收藏页 / 下载页都读这一份。
@MainActor
@Observable
public final class DownloadModel {
    public private(set) var items: [DownloadItem] = []
    public private(set) var revision = 0

    public var query = ""
    public var isEditing = false
    public var selection: Set<String> = []
    public var alert: DownloadAlert?
    public var isPickingFolder = false
    /// 批量删除进行中的进度（`nil` 表示当前没有批量删除在跑）。
    public private(set) var deleteProgress: DownloadDeleteProgress?
    /// 批量删除进行中（重入保护的唯一依据，与 `deleteProgress` 同源）。
    public var isDeleting: Bool { deleteProgress != nil }

    public private(set) var selectedTrack: DisplayedTrack?
    public private(set) var pendingID: DownloadID?
    /// T130：已存在词条的确认态（唯一来源是 `DownloadDuplicateRules.prompt`；非 nil 时面板不自动收起）。
    public private(set) var duplicatePrompt: DownloadDuplicatePrompt?
    public private(set) var saveLocation: DownloadSaveLocation?
    public private(set) var unresolvedText = ""

    private(set) var isRequesting = false
    private(set) var requestFailure: AppFailure?

    private let service: any DownloadServing
    /// T76 无损升级服务（可选：demo/旧接线不注入时不显示入口，不影响下载本身）。
    public let losslessUpgrade: (any LosslessUpgradeServing)?
    /// T123：下载页列表底部的继续加载行露脸时，是否自动加载下一页（旧版口径，默认 true）。
    /// 仅 DEBUG UI 夹具可用 `JZ_DEMO_DOWNLOAD_PAGING_NO_AUTO=1` 关掉，以便确定性断言
    /// footer「已显示 X / 681 首」与手动「继续加载」每次 +24；真实用户路径保持自动加载。
    public let autoLoadsNextPage: Bool

    @ObservationIgnored private var started = false
    @ObservationIgnored private var listener: Task<Void, Never>?
    @ObservationIgnored private var autoDismissTask: Task<Void, Never>?

    public init(service: any DownloadServing,
                losslessUpgrade: (any LosslessUpgradeServing)? = nil,
                autoLoadsNextPage: Bool = true) {
        self.service = service
        self.losslessUpgrade = losslessUpgrade
        self.autoLoadsNextPage = autoLoadsNextPage
    }

    /// 默认档：跟设置里的音质口径一致（`SettingsPolicies.defaultQuality`）。
    public nonisolated static var defaultQuality: QualityTier {
        QualityTier(rawValue: SettingsPolicies.defaultQuality) ?? .lossless
    }

    // MARK: - 生命周期

    /// 幂等：只订阅一次 `changes()`，重复调用直接返回。
    public func start() async {
        guard !started else { return }
        started = true
        await refresh()
        saveLocation = await service.saveLocation()
        let changes = await service.changes()
        listener = Task { [weak self] in
            for await next in changes {
                guard let self else { return }
                await self.apply(next)
            }
        }
    }

    public func refresh() async {
        apply(await service.items())
    }

    /// 回前台对账文件是否还在（FR-DL-015）。
    public func refreshFilePresence() async {
        await service.refreshFilePresence()
        await refresh()
    }

    // MARK: - 面板

    public var isPanelPresented: Bool { selectedTrack != nil || pendingID != nil }

    public var panelItem: DownloadItem? {
        guard let pendingID else { return nil }
        return items.first { $0.id == pendingID }
    }

    public var panelPhase: DownloadPanelPhase {
        if let requestFailure { return .failed(requestFailure) }
        if let duplicatePrompt { return .duplicate(duplicatePrompt) }
        if isRequesting { return .preparing }
        guard let item = panelItem else { return .choosingTier }
        switch item.status {
        case .queued, .resolving:
            return .preparing
        case .awaitingConfirmation:
            return .confirming(item)
        case .downloading:
            return .downloading(item)
        case .verifying:
            return .verifying(item)
        case .completed:
            return .completed(item)
        case .failed:
            return .failed(item.failure ?? .unknown("download-panel"))
        case .cancelled:
            return .failed(.cancelled)
        }
    }

    /// 四个入口先打开面板（三档选择），用户点档位后再发 `request`。
    public func open(track: DisplayedTrack) {
        selectedTrack = track
        pendingID = nil
        duplicatePrompt = nil
        requestFailure = nil
        isRequesting = false
    }

    /// 发下载：档位留空 = 用设置里的默认档；面板跟这一次的 `pendingID` 走，不影响队列里别的下载。
    /// T130：真正入队前先查库中已有同一录音的已完成条目，有则停在确认态（不触网、不改库）。
    public func request(track: DisplayedTrack, quality: QualityTier = DownloadModel.defaultQuality) async {
        await start()
        selectedTrack = track
        pendingID = nil
        requestFailure = nil
        duplicatePrompt = nil
        isRequesting = false
        let existing = await service.duplicateEntries(for: track)
        guard selectedTrack == track else { return }
        if let prompt = DownloadDuplicateRules.prompt(items: existing, track: track, quality: quality) {
            duplicatePrompt = prompt
            return
        }
        await enqueue(track: track, quality: quality, mode: .normal)
    }

    /// T130：处理已存在提示的三选一（取消 = 收起提示，不下载、不删文件）。
    public func resolveDuplicate(_ choice: DownloadDuplicateChoice) async {
        guard let prompt = duplicatePrompt else { return }
        duplicatePrompt = nil
        guard let plan = prompt.plan(for: choice) else {
            closePanel()
            return
        }
        switch choice {
        case .cancel:
            closePanel()
        case .keepBoth:
            await enqueue(track: plan.track, quality: plan.quality, mode: .keepBoth)
        case .replace:
            await enqueue(track: plan.track, quality: plan.quality,
                          mode: .replace(plan.deleteIDs))
        }
    }

    public func confirm() async {
        guard let pendingID else { return }
        await service.confirm(pendingID)
    }

    public func decline() async {
        guard let pendingID else { return }
        await service.decline(pendingID)
        closePanel()
    }

    /// 面板里的取消 = 显式取消本次下载并收起面板。
    public func cancelPending() async {
        guard let pendingID else {
            closePanel()
            return
        }
        await service.cancel(pendingID)
        closePanel()
    }

    /// 只清面板态（下载继续跑），取消要显式点取消。
    public func closePanel() {
        autoDismissTask?.cancel()
        autoDismissTask = nil
        selectedTrack = nil
        pendingID = nil
        duplicatePrompt = nil
        requestFailure = nil
        isRequesting = false
    }

    public func dismissAlert() {
        alert = nil
    }

    // MARK: - 行操作

    public func cancel(_ id: DownloadID) async {
        await service.cancel(id)
        if pendingID == id {
            closePanel()
        }
    }

    public func delete(_ id: DownloadID) async {
        await service.delete(id)
        await refresh()
    }

    @discardableResult
    public func retry(_ id: DownloadID) async -> DownloadEnqueueResult {
        let result = await service.retry(id)
        if case .rejected(let failure) = result {
            alert = .rejected(failure)
        }
        return result
    }

    public func retryUnresolved() async {
        for item in DownloadListQuery.unresolved(items) {
            _ = await service.retry(item.id)
        }
        await refresh()
        _ = await copyUnresolved()
    }

    // MARK: - 编辑多选

    public func isSelected(_ id: DownloadID) -> Bool {
        selection.contains(id.rawValue.uuidString)
    }

    public func toggleSelection(_ id: DownloadID) {
        let key = id.rawValue.uuidString
        if selection.contains(key) {
            selection.remove(key)
        } else {
            selection.insert(key)
        }
    }

    public func deleteSelected() async {
        guard !isDeleting else { return }
        // ids 先快照：删除过程中 apply/prune 会继续裁剪 selection，但这一批要删完。
        let ids = selection.compactMap { DownloadID(string: $0) }
        if !ids.isEmpty {
            deleteProgress = DownloadDeleteProgress(done: 0, total: ids.count)
            for (index, id) in ids.enumerated() {
                await service.delete(id)
                deleteProgress = DownloadDeleteProgress(done: index + 1, total: ids.count)
            }
        }
        selection.removeAll()
        isEditing = false
        await refresh()
        deleteProgress = nil
    }

    // MARK: - 列表查询

    public var visibleItems: [DownloadItem] {
        DownloadListQuery.visible(items, keyword: query, artist: nil)
    }

    public var sections: [DownloadListSection] {
        DownloadListQuery.groups(visibleItems).map {
            DownloadListSection(group: $0.group, items: $0.items)
        }
    }

    /// 播放全部 / 随机 / 点行播放的范围：只看当前筛选里的已完成且文件在的。
    public var playableTracks: [DisplayedTrack] {
        DownloadListQuery.sortedAll(visibleItems)
            .filter { $0.status == .completed && !$0.fileMissing }
            .map(\.track)
    }

    /// 进行中的下载数（与「进行中」分组同口径：仅 downloading/verifying；未开始下载的
    /// queued/resolving/awaitingConfirmation 不计）：底栏角标唯一投影，纯计算、不改任何下载状态机逻辑；
    /// 口径真值源是 `DownloadGroup.group(for:)`（经 `DownloadListQuery.activeCount`）。
    public var activeCount: Int {
        DownloadListQuery.activeCount(items)
    }

    /// 是否有可展示的下载记录（`queued/resolving/awaitingConfirmation`/`cancelled` 不算）。
    public var hasListedItems: Bool {
        DownloadListQuery.hasListed(items)
    }

    public var completedCount: Int {
        DownloadListQuery.completedCount(items)
    }

    public var completedBytes: Int64 {
        DownloadListQuery.completedBytes(items)
    }

    /// 已完成条目的总时长（秒；头图摘要「N 首 · 时长 · 体积」用，口径与 `completedCount` 同一查询）。
    public var completedSeconds: Int {
        DownloadListQuery.completedSeconds(items)
    }

    public var unresolvedCount: Int {
        DownloadListQuery.unresolved(items).count
    }

    // MARK: - 保存位置 / 未解决清单

    public func setSaveLocation(url: URL) async {
        do {
            saveLocation = try await service.setSaveLocation(url: url)
            alert = nil
        } catch {
            alert = .saveLocationFailed
        }
    }

    public func resetSaveLocation() async {
        await service.resetSaveLocation()
        saveLocation = await service.saveLocation()
        alert = nil
    }

    @discardableResult
    public func copyUnresolved() async -> String {
        let text = await service.unresolvedText()
        unresolvedText = text
        return text
    }

    // MARK: - 内部

    /// T130：入队统一走这里（普通 / 确认后强制并存 / 确认后删旧再下）。
    private func enqueue(track: DisplayedTrack, quality: QualityTier,
                         mode: DuplicateEnqueueMode) async {
        isRequesting = true
        let result: DownloadEnqueueResult
        switch mode {
        case .normal:
            result = await service.enqueue(track, quality: quality)
        case .keepBoth:
            result = await service.enqueueKeepingBoth(track, quality: quality)
        case .replace(let deleteIDs):
            result = await service.enqueueReplacingDuplicates(track, quality: quality,
                                                              deleteIDs: deleteIDs)
        }
        isRequesting = false
        switch result {
        case .queued(let id), .alreadyDownloaded(let id):
            pendingID = id
            await refresh()
        case .rejected(let failure):
            requestFailure = failure
        }
    }

    private func apply(_ next: [DownloadItem]) {
        items = next
        revision += 1
        let alive = Set(next.map { $0.id.rawValue.uuidString })
        if !selection.isSubset(of: alive) {
            selection = selection.intersection(alive)
        }
        pruneSelectionToVisible()
        scheduleAutoDismissIfNeeded()
    }

    /// U47/U68（旧版 DownloadSheet 同款）：这次下载**真正开始后** 1.8s 自动收发面板；
    /// 失败/待确认/选择档位不动（失败原因要留给人看）。只影响面板显隐，下载继续跑。
    private func scheduleAutoDismissIfNeeded() {
        guard let item = panelItem else {
            autoDismissTask?.cancel()
            autoDismissTask = nil
            return
        }
        let started: Bool
        switch item.status {
        case .downloading, .verifying, .completed: started = true
        default: started = false
        }
        guard started else {
            autoDismissTask?.cancel()
            autoDismissTask = nil
            return
        }
        guard autoDismissTask == nil else { return }
        let id = item.id
        autoDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(MotionPolicies.downloadPanelAutoDismissSeconds * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            self.autoDismissTask = nil
            guard self.pendingID == id else { return }
            switch self.panelPhase {
            case .downloading, .verifying, .completed:
                self.closePanel()
            default:
                break
            }
        }
    }
}
