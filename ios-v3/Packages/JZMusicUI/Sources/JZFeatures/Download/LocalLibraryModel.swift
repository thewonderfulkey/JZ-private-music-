import Foundation
import Observation
import JZCore
import JZDomain

/// 本地导入 / 编辑 / 锁 / 对齐 / 写回 / 补全 / 存储自检的唯一状态入口（FR-LIB-001~008、FR-DATA-004）。
///
/// 只拿 `any LocalLibraryServing`：导入引擎、标签读写、补全队列都在 Domain 侧，
/// 视图与模型不碰文件系统、不自己拼写回参数（G20）。
@MainActor
@Observable
public final class LocalLibraryModel {
    // MARK: - 导入

    public private(set) var importProgress: ImportProgress?
    public private(set) var lastImportReport: ImportReport?
    public private(set) var isImporting = false
    /// 最近一次选择器返回的文件数（只展示；不在视图里读文件系统）。
    public private(set) var selectedFileCount: Int?
    /// App 内文件夹导入候选（T48）：App 自己 Documents 下还没入库的音频；只列不导入。
    public private(set) var folderCandidates: [LocalImportCandidate] = []
    /// 候选列表是否已经刷过一次（区分「加载中」与「真的没有」）。
    public private(set) var folderCandidatesLoaded = false

    // MARK: - 编辑 / 对齐

    /// 正在编辑的曲目（`TrackID.key`）：打开编辑器登记，关闭时注销。
    public var selectedEditors: Set<String> = []
    public private(set) var alignment: [TrackID: AlignmentReport] = [:]
    public private(set) var locked: [TrackID: Set<MetadataField>] = [:]

    // MARK: - 写回 / 补全 / 存储自检

    public private(set) var writebackProgress: WritebackProgress?
    public private(set) var writebackReport: WritebackReport?
    public private(set) var isWritingBack = false
    public private(set) var completion = CompletionStatus()
    public private(set) var audit = StorageAuditReport()

    /// 用户可见的失败提示：文案只来自 `FailureCopy`（G15）。
    public var alertText: String?

    private let service: any LocalLibraryServing

    @ObservationIgnored private var started = false
    /// 一次导入从开始到服务层返回（取消后仍可能在收尾）：防止取消瞬间又发起第二批。
    @ObservationIgnored private var isRunning = false
    /// 系统选择器在屏幕上期间不再发起第二次选择（取消/失败回调由服务层恢复）。
    @ObservationIgnored private var isPicking = false
    @ObservationIgnored private var cancelRequested = false
    @ObservationIgnored private var importListener: Task<Void, Never>?
    @ObservationIgnored private var writebackListener: Task<Void, Never>?

    public init(service: any LocalLibraryServing) {
        self.service = service
    }

    // MARK: - 生命周期

    /// 幂等：只订阅一次导入 / 写回两条进度流，重复调用直接返回。
    public func start() async {
        guard !started else { return }
        started = true
        await service.start()
        completion = await service.completionStatus()
        let imports = await service.importProgress()
        importListener = Task { [weak self] in
            for await next in imports {
                guard let self else { return }
                await self.apply(importProgress: next)
            }
        }
        let writes = await service.writebackProgress()
        writebackListener = Task { [weak self] in
            for await next in writes {
                guard let self else { return }
                await self.apply(writebackProgress: next)
            }
        }
    }

    // MARK: - 导入

    /// 系统多选文件选择器（唯一导入入口）：由 Platform 的 UIKit `[.audio, .item]` + `asCopy: true` 适配器呈现。
    /// 取消不报错；失败给 `LocalImportCopy` 文案；选中只返回 `.picked(urls)`，**本方法不等待导入**。
    /// 需要「选中即导入」的调用方用 `pickAndBeginImport()`；下载页直接入口用后者，
    /// 避免先出现导入中间页再弹系统选择器（T36）。
    @discardableResult
    public func pickFiles() async -> FilePickOutcome {
        guard !isRunning, !isPicking else {
            alertText = LocalImportCopy.busyMessage
            return .failed(.unknown("import-busy"))
        }
        isPicking = true
        defer { isPicking = false }
        alertText = nil
        let outcome = await service.pickFiles()
        switch outcome {
        case .picked(let urls):
            selectedFileCount = urls.count
        case .cancelled:
            break
        case .failed(let failure):
            alertText = LocalImportCopy.pickerFailureMessage(failure)
        }
        return outcome
    }

    /// 系统选择器 → 选中后立刻在后台开始导入并返回（不等待导入完成）。
    /// 下载页用：点入口就直达选择器；`.picked` 后由页面打开进度/结果页，状态由本模型驱动。
    @discardableResult
    public func pickAndBeginImport() async -> FilePickOutcome {
        let outcome = await pickFiles()
        if case .picked(let urls) = outcome, !urls.isEmpty {
            beginImport(urls)
        }
        return outcome
    }

    /// 后台启动一次导入：与 `importFiles(_:)` 共用同一套状态准备/收尾与同一个导入引擎（不另造第二套）。
    /// 同步置好「导入中」首帧，调用方可以立刻打开进度/结果页观察实时进度。
    public func beginImport(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        guard !isRunning else {
            alertText = LocalImportCopy.busyMessage
            return
        }
        prepareImport(initial: ImportProgress(phase: .importing, finished: 0, total: urls.count))
        Task { [weak self] in
            guard let self else { return }
            let report = await self.service.importFiles(urls)
            await self.finishImport(report)
        }
    }

    /// 刷新 App 内文件夹导入候选（T48）：扫描/已认领过滤都在 Domain（`appFolderCandidates()`），
    /// 视图只读这个投影；选中的导入仍走 `beginImport(urls)`（同一条导入引擎路径，不经系统选择器）。
    public func refreshFolderCandidates() async {
        folderCandidates = await service.appFolderCandidates()
        folderCandidatesLoaded = true
    }

    /// 选中的文件 URL 导入（全部先抢进 staging 再解析，一次处理全部）；等待导入完成的调用方用。
    public func importFiles(_ urls: [URL]) async {
        guard !urls.isEmpty else { return }
        await runImport(initial: ImportProgress(phase: .importing, finished: 0, total: urls.count)) {
            await self.service.importFiles(urls)
        }
    }

    public func cancelImport() async {
        cancelRequested = true
        isImporting = false
        await service.cancelImport()
    }

    private func runImport(initial: ImportProgress,
                           _ operation: @escaping @MainActor () async -> ImportReport) async {
        guard !isRunning else {
            alertText = LocalImportCopy.busyMessage
            return
        }
        prepareImport(initial: initial)
        let report = await operation()
        await finishImport(report)
    }

    private func prepareImport(initial: ImportProgress) {
        cancelRequested = false
        isRunning = true
        isImporting = true
        lastImportReport = nil
        alertText = nil
        importProgress = initial
    }

    private func finishImport(_ report: ImportReport) async {
        lastImportReport = report
        isImporting = false
        isRunning = false
        cancelRequested = false
        await refreshCompletion()
    }

    // MARK: - 对齐 / 编辑 / 锁定

    public func report(for trackID: TrackID) -> AlignmentReport? {
        alignment[trackID]
    }

    /// 打开编辑器 / 写回后对账：重新读一遍文件真值再出对齐报告（文件是真相，D-18）。
    public func refreshAlignment(for trackID: TrackID) async {
        if let report = await service.refreshFileFacts(for: trackID) {
            alignment[trackID] = report
        }
        locked[trackID] = await service.lockedFields(for: trackID)
    }

    public func adoptFileTruth(for trackID: TrackID) async {
        if let report = await service.adoptFileTruth(for: trackID) {
            alignment[trackID] = report
        }
    }

    public func rematch(for trackID: TrackID) async {
        if let report = await service.rematch(for: trackID) {
            alignment[trackID] = report
        }
    }

    /// 保存手填字段：歌名必填，空歌名直接不提交（保存按钮在视图里已禁用）。
    public func edit(trackID: TrackID, title: String, artist: String, album: String,
                     lyrics: String?, cover: Data?) async {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }
        let trimmedArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedAlbum = album.trimmingCharacters(in: .whitespacesAndNewlines)
        if let report = await service.editMetadata(for: trackID, title: trimmedTitle,
                                                   artist: trimmedArtist, album: trimmedAlbum,
                                                   lyrics: lyrics, cover: cover) {
            alignment[trackID] = report
        }
        locked[trackID] = await service.lockedFields(for: trackID)
    }

    public func isLocked(_ field: MetadataField, for trackID: TrackID) -> Bool {
        locked[trackID]?.contains(field) ?? false
    }

    /// 锁定开关：只动这一首的这一字段，其余字段不受影响（FR-LIB-003）。
    public func toggleLock(_ field: MetadataField, for trackID: TrackID) async {
        let next = !isLocked(field, for: trackID)
        await service.setLocked(field, locked: next, for: trackID)
        locked[trackID] = await service.lockedFields(for: trackID)
    }

    public func beginEditing(_ trackID: TrackID) {
        selectedEditors.insert(trackID.key)
    }

    public func endEditing(_ trackID: TrackID) {
        selectedEditors.remove(trackID.key)
    }

    // MARK: - 写回

    /// 让批量写回弹层先看到「进行中」，避免闪一下上一次的报告。
    public func prepareWriteback(total: Int) {
        writebackReport = nil
        writebackProgress = WritebackProgress(finished: 0, total: total)
        isWritingBack = true
    }

    public func writeback(_ ids: [TrackID]) async {
        guard !ids.isEmpty else { return }
        prepareWriteback(total: ids.count)
        let report = await service.writeback(ids)
        writebackReport = report
        isWritingBack = false
        for id in ids {
            await refreshAlignment(for: id)
        }
    }

    public func stopWriteback() async {
        await service.stopWriteback()
        isWritingBack = false
    }

    // MARK: - 补全

    public func refreshCompletion() async {
        completion = await service.completionStatus()
    }

    public func runCompletion() async {
        completion = await service.runCompletion()
    }

    // MARK: - 存储自检

    public func refreshAudit() async {
        audit = await service.storageAudit()
    }

    public func clean(_ categories: Set<StorageAuditCategory>) async {
        guard !categories.isEmpty else { return }
        audit = await service.cleanStorage(categories)
    }

    // MARK: - 提示

    public func dismissAlert() {
        alertText = nil
    }

    // MARK: - 内部

    private func apply(importProgress next: ImportProgress) {
        importProgress = next
        // 用户已点取消：服务层还在收尾（当前文件处理完/暂存清理），进度继续更新但不再把「导入中」翻回 true。
        guard !cancelRequested else {
            isImporting = false
            return
        }
        switch next.phase {
        case .acquiring:
            // 取回阶段结束（finished==total）时紧接着会进入导入阶段或直接返回报告；
            // 这里保持 importing=true，避免 UI 在阶段交界闪一下「未导入」。
            isImporting = true
        case .importing:
            if next.total > 0 { isImporting = next.finished < next.total }
        }
    }

    private func apply(writebackProgress next: WritebackProgress) {
        writebackProgress = next
    }
}
