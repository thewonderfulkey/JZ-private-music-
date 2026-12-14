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
    public private(set) var appFolderFiles: [LocalImportCandidate] = []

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

    /// App 目录里的音频候选（空 = 文件 App 里还没放进来）。
    public func loadAppFolder() async {
        appFolderFiles = await service.appFolderAudioFiles()
    }

    public func importFiles(_ urls: [URL]) async {
        guard !urls.isEmpty else { return }
        isImporting = true
        lastImportReport = nil
        importProgress = ImportProgress(finished: 0, total: urls.count)
        let report = await service.importFiles(urls)
        lastImportReport = report
        isImporting = false
        appFolderFiles = await service.appFolderAudioFiles()
        await refreshCompletion()
    }

    /// App 目录多选后导入：走的还是同一个 `importFiles`（不另开一条导入路径）。
    public func importFromAppFolder(_ candidates: [LocalImportCandidate]) async {
        await importFiles(candidates.map(\.url))
    }

    public func cancelImport() async {
        await service.cancelImport()
        isImporting = false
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
        if next.total > 0 {
            isImporting = next.finished < next.total
        }
    }

    private func apply(writebackProgress next: WritebackProgress) {
        writebackProgress = next
    }
}
