import Foundation
import JZCore

/// 编辑 / 锁定 / 对齐三处共用的字段定义（唯一一份，`LocalLibraryPolicies.Alignment.Field`）。
public typealias MetadataField = LocalLibraryPolicies.Alignment.Field

// `LocalFileFacts`（文件真值）定义在 `JZCore/FileFacts.swift`：下载记录的内存投影也要带它，
// 领域层直接复用同一个类型，不另造一份。

/// 写回输入：列表侧此刻的值（下载记录里的展示字段）+ 要写进文件的封面字节。
public struct TagFieldSet: Equatable, Sendable {
    public var title: String
    public var artist: String
    public var album: String
    public var lyrics: String?
    public var coverData: Data?
    public var container: AudioContainer
    public var duration: TimeInterval?

    public init(title: String, artist: String, album: String, lyrics: String? = nil,
                coverData: Data? = nil, container: AudioContainer, duration: TimeInterval? = nil) {
        self.title = title
        self.artist = artist
        self.album = album
        self.lyrics = lyrics
        self.coverData = coverData
        self.container = container
        self.duration = duration
    }
}

/// 写回结果（FR-LIB-005/006）：自报成功不算，回读一致才算 `written`。
public enum WritebackOutcome: Equatable, Sendable {
    /// 原地写成功且回读逐字段一致
    case written
    /// 不支持原地写（wav/ogg/ape/…）：标签写进旁车，明确告知
    case sidecarOnly
    /// 失败（原文件保留、字节不变）
    case failed(AppFailure)

    public var isSuccess: Bool {
        switch self {
        case .written, .sidecarOnly: return true
        case .failed: return false
        }
    }
}

/// 对齐检查的一行（FR-LIB-004）：逐字段 一致 / 不一致 / 缺失 / 空。
public struct AlignmentRow: Equatable, Sendable, Identifiable {
    public let field: MetadataField
    public let state: LocalLibraryPolicies.Alignment.State
    public let recordValue: String?
    public let fileValue: String?

    public var id: String { field.rawValue }

    public init(field: MetadataField, state: LocalLibraryPolicies.Alignment.State,
                recordValue: String?, fileValue: String?) {
        self.field = field
        self.state = state
        self.recordValue = recordValue
        self.fileValue = fileValue
    }
}

public struct AlignmentReport: Equatable, Sendable {
    public let trackID: TrackID
    public let rows: [AlignmentRow]
    public let fileUnreadable: Bool

    public init(trackID: TrackID, rows: [AlignmentRow], fileUnreadable: Bool = false) {
        self.trackID = trackID
        self.rows = rows
        self.fileUnreadable = fileUnreadable
    }

    public var hasDifference: Bool {
        rows.contains { $0.state != .equal }
    }

    public var mismatchedFields: [MetadataField] {
        rows.filter { $0.state == .different || $0.state == .missing }
            .map(\.field)
    }
}

/// 补全队列的一格状态（FR-LIB-002：有状态，不是常驻重跑）。
public enum CompletionStage: String, Codable, Sendable, Equatable, CaseIterable {
    case pending
    case processing
    case done
    case failed

    public var displayName: String {
        switch self {
        case .pending: return "等待补全"
        case .processing: return "补全中"
        case .done: return "已补全"
        case .failed: return "补全失败"
        }
    }
}

/// 一条补全任务：按 `TrackID` 认（下载记录里的同一首）。
public struct CompletionTask: Codable, Equatable, Sendable, Identifiable {
    public var trackID: TrackID
    public var stage: CompletionStage
    public var attempts: Int
    public var lastError: String?
    public var updatedAt: Date

    public var id: String { trackID.key }

    public init(trackID: TrackID, stage: CompletionStage = .pending, attempts: Int = 0,
                lastError: String? = nil, updatedAt: Date = Date()) {
        self.trackID = trackID
        self.stage = stage
        self.attempts = attempts
        self.lastError = lastError
        self.updatedAt = updatedAt
    }
}

public struct CompletionStatus: Equatable, Sendable {
    public let pending: Int
    public let processing: Int
    public let done: Int
    public let failed: Int

    public init(pending: Int = 0, processing: Int = 0, done: Int = 0, failed: Int = 0) {
        self.pending = pending
        self.processing = processing
        self.done = done
        self.failed = failed
    }

    public var total: Int { pending + processing + done + failed }
    public var isIdle: Bool { pending == 0 && processing == 0 }
}

/// 导入候选（App 目录浏览用；文件选择器直接给 URL）。
public struct LocalImportCandidate: Equatable, Sendable, Identifiable {
    public let url: URL
    public let fileName: String
    public let bytes: Int64
    public let container: AudioContainer

    public var id: String { url.path }

    public init(url: URL, fileName: String, bytes: Int64, container: AudioContainer) {
        self.url = url
        self.fileName = fileName
        self.bytes = bytes
        self.container = container
    }
}

/// 已拷进暂存目录的文件（取消/失败清暂存，正式目录不残留，FR-LIB-001）。
public struct StagedImport: Equatable, Sendable, Identifiable {
    public let url: URL
    public let fileName: String
    public let bytes: Int64
    public let container: AudioContainer

    public var id: String { url.path }

    public init(url: URL, fileName: String, bytes: Int64, container: AudioContainer) {
        self.url = url
        self.fileName = fileName
        self.bytes = bytes
        self.container = container
    }
}

public struct ImportProgress: Equatable, Sendable {
    public let finished: Int
    public let total: Int
    public let currentFileName: String?

    public init(finished: Int, total: Int, currentFileName: String? = nil) {
        self.finished = finished
        self.total = total
        self.currentFileName = currentFileName
    }

    public var fraction: Double {
        guard total > 0 else { return 0 }
        return min(1, Double(finished) / Double(total))
    }
}

public enum ImportFailureReason: String, Sendable, Equatable {
    case unsupportedType
    case tooLarge
    case unreadable
    case storageFailed
    case duplicate

    public var displayName: String {
        switch self {
        case .unsupportedType: return "不支持的格式"
        case .tooLarge: return "文件太大"
        case .unreadable: return "读不了这个文件"
        case .storageFailed: return "存不进 App 目录"
        case .duplicate: return "已经在列表里"
        }
    }
}

public struct ImportFailure: Equatable, Sendable {
    public let fileName: String
    public let reason: ImportFailureReason

    public init(fileName: String, reason: ImportFailureReason) {
        self.fileName = fileName
        self.reason = reason
    }
}

public struct ImportReport: Equatable, Sendable {
    public let importedIDs: [DownloadID]
    public let duplicates: [String]
    public let failures: [ImportFailure]
    public let cancelled: Bool

    public init(importedIDs: [DownloadID] = [], duplicates: [String] = [],
                failures: [ImportFailure] = [], cancelled: Bool = false) {
        self.importedIDs = importedIDs
        self.duplicates = duplicates
        self.failures = failures
        self.cancelled = cancelled
    }

    public var importedCount: Int { importedIDs.count }

    public var summary: String {
        if cancelled {
            return "已取消（导入完成 \(importedCount) 首）"
        }
        var parts: [String] = []
        if importedCount > 0 { parts.append("导入 \(importedCount) 首") }
        if !duplicates.isEmpty { parts.append("跳过重复 \(duplicates.count) 首") }
        if !failures.isEmpty { parts.append("失败 \(failures.count) 首") }
        return parts.isEmpty ? "没有可导入的文件" : parts.joined(separator: "，")
    }
}

public struct WritebackProgress: Equatable, Sendable {
    public let finished: Int
    public let total: Int
    public let currentTitle: String?
    public let stopped: Bool

    public init(finished: Int, total: Int, currentTitle: String? = nil, stopped: Bool = false) {
        self.finished = finished
        self.total = total
        self.currentTitle = currentTitle
        self.stopped = stopped
    }
}

public struct WritebackFailure: Equatable, Sendable {
    public let trackID: TrackID
    public let failure: AppFailure

    public init(trackID: TrackID, failure: AppFailure) {
        self.trackID = trackID
        self.failure = failure
    }
}

public struct WritebackReport: Equatable, Sendable {
    public let written: [TrackID]
    public let sidecarOnly: [TrackID]
    public let failed: [WritebackFailure]

    public init(written: [TrackID] = [], sidecarOnly: [TrackID] = [],
                failed: [WritebackFailure] = []) {
        self.written = written
        self.sidecarOnly = sidecarOnly
        self.failed = failed
    }

    public var isSuccess: Bool { failed.isEmpty }

    public var summary: String {
        var parts: [String] = []
        if !written.isEmpty { parts.append("写入 \(written.count) 首") }
        if !sidecarOnly.isEmpty { parts.append("只写旁车 \(sidecarOnly.count) 首") }
        if !failed.isEmpty { parts.append("失败 \(failed.count) 首") }
        return parts.isEmpty ? "没有可写回的歌" : parts.joined(separator: "，")
    }
}

/// 存储自检的垃圾类别（FR-DATA-004）。
public enum StorageAuditCategory: String, CaseIterable, Sendable, Equatable {
    /// 记录里没有、目录里有（下载/导入都删过记录但文件没删掉）
    case orphans
    /// 废纸篓/回收目录
    case trash
    /// 导入暂存残留
    case staging
    /// tmp 临时文件
    case tmp

    public var displayName: String {
        switch self {
        case .orphans: return "孤儿文件"
        case .trash: return "废纸篓"
        case .staging: return "导入暂存"
        case .tmp: return "临时文件"
        }
    }
}

public struct StorageAuditItem: Equatable, Sendable, Identifiable {
    public let category: StorageAuditCategory
    public let path: String
    public let bytes: Int64

    public var id: String { path }

    public init(category: StorageAuditCategory, path: String, bytes: Int64) {
        self.category = category
        self.path = path
        self.bytes = bytes
    }
}

public struct StorageAuditReport: Equatable, Sendable {
    public let directoryBytes: [String: Int64]
    public let items: [StorageAuditItem]
    public let scannedAt: Date

    public init(directoryBytes: [String: Int64] = [:], items: [StorageAuditItem] = [],
                scannedAt: Date = Date()) {
        self.directoryBytes = directoryBytes
        self.items = items
        self.scannedAt = scannedAt
    }

    public func bytes(for category: StorageAuditCategory) -> Int64 {
        items.filter { $0.category == category }.reduce(0) { $0 + $1.bytes }
    }

    public var garbageBytes: Int64 {
        items.reduce(0) { $0 + $1.bytes }
    }

    public var isEmpty: Bool { items.isEmpty }
}

// MARK: - 端口

/// 导入源（文件选择器给的 URL / App 目录浏览 / 拷进暂存）。
public protocol LocalImportSourceing: Sendable {
    func appFolderAudioFiles() async -> [LocalImportCandidate]
    func stage(_ url: URL) async throws(AppFailure) -> StagedImport
    func discardStaged(_ staged: StagedImport) async
    func clearStagingArea() async
}

/// 读标签（平台层：AVFoundation/文件头解析；缺字段返回 nil，不猜）。
public protocol TagReadingPort: Sendable {
    func facts(atPath path: String) async -> LocalFileFacts?
    /// 从文件里取封面字节（JPEG/PNG）；没有就 nil。导入时存旁车用（FR-LIB-002）。
    func coverData(atPath path: String) async -> Data?
}

/// 补全入队（`MetadataCompletionQueue` 实现；导入引擎只依赖这一个窄协议）。
public protocol CompletionQueueing: Sendable {
    func enqueue(_ trackIDs: [TrackID]) async
}

/// 写标签（平台层：原地写帧 + 回读校验；只旁车容器返回 `.sidecarOnly`）。
public protocol TagWritingPort: Sendable {
    func write(_ fields: TagFieldSet, toPath path: String) async -> WritebackOutcome
    func readBack(atPath path: String) async -> LocalFileFacts?
}

/// 本地目录快照（存储自检用；只读，不删）。
public struct LocalFileEntry: Equatable, Sendable {
    public let relativePath: String
    public let bytes: Int64
    public let modifiedAt: Date

    public init(relativePath: String, bytes: Int64, modifiedAt: Date) {
        self.relativePath = relativePath
        self.bytes = bytes
        self.modifiedAt = modifiedAt
    }
}

public protocol LocalStorageAuditing: Sendable {
    /// 受检目录的全量文件（相对 Documents）
    func entries() async -> [LocalFileEntry]
    func directoryBytes() async -> [String: Int64]
    func remove(relativePaths: [String]) async
    func ensureDirectory(_ relativePath: String) async
}

/// 补全匹配（补全队列用；内部复用 SearchEngine + IdentityEngine，不新造身份口径）。
public protocol MetadataMatching: Sendable {
    /// 用文件里已有的字段去搜一首更完整的（返回 nil = 没找到可信的）。
    /// 返回值喂给记录侧展示字段（不是文件真值）：文件真值只由读标/写回决定。
    func match(for facts: LocalFileFacts) async -> DisplayedTrack?
}

/// 本地库对下载记录的唯一写口（列表仍只有下载记录一处，导入不新建列表文件）。
public protocol LocalRecordWriting: Sendable {
    func records() async -> [DownloadItem]
    func record(for id: TrackID) async -> DownloadItem?
    func insertImported(_ drafts: [ImportedRecordDraft]) async -> [DownloadID]
    func updateTrack(_ id: TrackID, track: DisplayedTrack) async
    func updateLocalState(_ id: TrackID, meta: TrackMeta?, facts: LocalFileFacts?) async
}

/// 一条导入记录（还没进列表）。
public struct ImportedRecordDraft: Equatable, Sendable {
    public var track: DisplayedTrack
    public var fileName: String
    public var localPath: String
    public var bytes: Int64
    public var container: AudioContainer
    public var facts: LocalFileFacts
    public var meta: TrackMeta?

    public init(track: DisplayedTrack, fileName: String, localPath: String, bytes: Int64,
                container: AudioContainer, facts: LocalFileFacts, meta: TrackMeta? = nil) {
        self.track = track
        self.fileName = fileName
        self.localPath = localPath
        self.bytes = bytes
        self.container = container
        self.facts = facts
        self.meta = meta
    }
}

/// 本地导入唯一入口（FR-LIB-001：UI 只许拿这一套，不许自己拷文件/自己写记录）。
public protocol LocalLibraryServing: Sendable {
    // 导入
    func start() async
    func appFolderAudioFiles() async -> [LocalImportCandidate]
    func importFiles(_ urls: [URL]) async -> ImportReport
    func importProgress() async -> AsyncStream<ImportProgress>
    func cancelImport() async

    // 对齐 / 写回
    func alignment(for trackID: TrackID) async -> AlignmentReport?
    func refreshFileFacts(for trackID: TrackID) async -> AlignmentReport?
    func adoptFileTruth(for trackID: TrackID) async -> AlignmentReport?
    func writeback(_ trackIDs: [TrackID]) async -> WritebackReport
    func writebackProgress() async -> AsyncStream<WritebackProgress>
    func stopWriteback() async

    // 编辑 / 锁定
    func editMetadata(for trackID: TrackID, title: String, artist: String, album: String,
                      lyrics: String?, cover: Data?) async -> AlignmentReport?
    func lockedFields(for trackID: TrackID) async -> Set<MetadataField>
    func setLocked(_ field: MetadataField, locked: Bool, for trackID: TrackID) async
    func rematch(for trackID: TrackID) async -> AlignmentReport?

    // 补全
    func completionStatus() async -> CompletionStatus
    func runCompletion() async -> CompletionStatus

    // 存储自检
    func storageAudit() async -> StorageAuditReport
    func cleanStorage(_ categories: Set<StorageAuditCategory>) async -> StorageAuditReport
}
