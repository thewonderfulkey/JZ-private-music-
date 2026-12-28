import Foundation
import JZCore

// M8-6 T4：本地导入的类型/端口/文案聚合（从 `LocalLibraryModels.swift` 拆出，满足 G06 文件 600 行上限）。
// 公开面不变：外部仍 `import JZDomain` 使用这些类型；`LocalLibraryServing` 等既有协议留在原文件。

public enum ImportOrigin: String, Codable, Sendable, Equatable {
    case picker
    case appFolder
}

/// 文件所有权：外部先抢进 staging（可移动/回滚删）vs App 内已有（绝不复制/改名/删）。
public enum ImportOwnership: String, Codable, Sendable, Equatable {
    case externalStaged
    case inPlace
}

/// 选择器结果（FilePicking 端口；取消不报错，失败走 `LocalImportCopy` 文案）。
public enum FilePickOutcome: Equatable, Sendable {
    case picked([URL])
    case cancelled
    case failed(AppFailure)
}

/// 系统文件选择端口（Platform 实现 = UIKit `UIDocumentPickerViewController(forOpeningContentTypes: [.audio, .item],
/// asCopy: true)` 顶层模态）：多选文件；系统把选中文件复制成 `Documents/Inbox` 或 tmp 副本，由 `acquire` 先抢进 staging。
@MainActor
public protocol FilePicking: Sendable {
    func pickAudioFiles() async -> FilePickOutcome
}

/// 未注入选择器时的兜底（测试/旧接线）：明确失败，不静默。
/// 非全局 actor 的类型 + `nonisolated init`：让 `LocalLibrary.init` 的非隔离默认参数可构造；
/// 方法本身仍按 `FilePicking` 要求在主 actor 上执行。
public struct UnavailableFilePicking: FilePicking {
    public nonisolated init() {}
    @MainActor public func pickAudioFiles() async -> FilePickOutcome {
        .failed(.unknown("import-picker-unavailable"))
    }
}

/// 导入日志端口（Platform 实现 = `Documents/诊断/import.log` + Diagnostics）。
public protocol ImportLogging: Sendable {
    func record(_ event: String) async
}

public struct NoopImportLog: ImportLogging {
    public init() {}
    public func record(_ event: String) async {}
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

/// acquire 阶段产出的文件（外部 = 已抢进 staging；App 内 = 原文件就地）。
public struct AcquiredFile: Equatable, Sendable, Identifiable {
    public let url: URL
    public let originalName: String
    public let bytes: Int64
    public let container: AudioContainer
    public let ownership: ImportOwnership
    public let origin: ImportOrigin

    public var id: String { url.path }

    public init(url: URL, originalName: String, bytes: Int64, container: AudioContainer,
                ownership: ImportOwnership, origin: ImportOrigin) {
        self.url = url
        self.originalName = originalName
        self.bytes = bytes
        self.container = container
        self.ownership = ownership
        self.origin = origin
    }
}

/// acquire 结果：文件 + 逐文件失败 + 没赶上数量（预算/熔断）+ 是否提前停。
public struct ImportAcquireResult: Equatable, Sendable {
    public let files: [AcquiredFile]
    public let failures: [ImportFailure]
    public let missedCount: Int
    public let abortedEarly: Bool

    public init(files: [AcquiredFile] = [], failures: [ImportFailure] = [],
                missedCount: Int = 0, abortedEarly: Bool = false) {
        self.files = files
        self.failures = failures
        self.missedCount = missedCount
        self.abortedEarly = abortedEarly
    }
}

/// 进度阶段：先「取回」再「导入」（旧版 r167 两段口径）。
public enum ImportPhase: String, Sendable, Equatable {
    case acquiring
    case importing
}

public struct ImportProgress: Equatable, Sendable {
    public let phase: ImportPhase
    public let finished: Int
    public let total: Int
    public let currentFileName: String?

    public init(phase: ImportPhase = .importing, finished: Int, total: Int,
                currentFileName: String? = nil) {
        self.phase = phase
        self.finished = finished
        self.total = total
        self.currentFileName = currentFileName
    }

    public var fraction: Double {
        guard total > 0 else { return 0 }
        return min(1, Double(finished) / Double(total))
    }

    /// 两阶段合并后的总进度（T53）：取回占前一半、导入占后一半；进度条整批连续走完，
    /// 不会在“取回 100% → 导入 0%”的交界归零重来（0...1；total 为 0 时按 0）。
    public var totalFraction: Double {
        guard total > 0 else { return 0 }
        let done = min(1, max(0, Double(finished) / Double(total)))
        switch phase {
        case .acquiring: return 0.5 * done
        case .importing: return 0.5 + 0.5 * done
        }
    }
}

public enum ImportFailureReason: String, Sendable, Equatable, CaseIterable {
    case unsupportedType
    case tooLarge
    case unreadable
    case readFailed
    case permissionDenied
    case notDownloaded
    case tempExpired
    case batchOverflow
    case diskFull
    case storageFailed
    case busy
    case duplicate

    /// 用户文案唯一来源仍是 JZCore 的 `LocalImportCopy`（G15）。
    public var displayName: String { LocalImportCopy.failureTitle(rawValue) }
    public var nextStep: String { LocalImportCopy.failureNextStep(rawValue) }
}

public struct ImportFailure: Equatable, Sendable {
    public let fileName: String
    public let reason: ImportFailureReason
    /// 用户可读的短细节（如「没有读取权限」）；原始 NSError domain/code 进 `诊断/import.log`。
    public let detail: String?

    public init(fileName: String, reason: ImportFailureReason, detail: String? = nil) {
        self.fileName = fileName
        self.reason = reason
        self.detail = detail
    }

    public var line: String {
        LocalImportCopy.failureLine(fileName: fileName, reason: reason.rawValue, detail: detail)
    }
}

public struct ImportReport: Equatable, Sendable {
    public let importedIDs: [DownloadID]
    public let duplicates: [String]
    public let failures: [ImportFailure]
    public let cancelled: Bool
    /// 没赶上（先抢预算用完 / 连续 ENOENT 熔断）的数量（不逐条塞 failures）
    public let missedCount: Int
    public let abortedEarly: Bool
    /// 超出单批上限、未参与抢取/导入的数量
    public let overflowCount: Int

    public init(importedIDs: [DownloadID] = [], duplicates: [String] = [],
                failures: [ImportFailure] = [], cancelled: Bool = false,
                missedCount: Int = 0, abortedEarly: Bool = false,
                overflowCount: Int = 0) {
        self.importedIDs = importedIDs
        self.duplicates = duplicates
        self.failures = failures
        self.cancelled = cancelled
        self.missedCount = missedCount
        self.abortedEarly = abortedEarly
        self.overflowCount = overflowCount
    }

    public var importedCount: Int { importedIDs.count }

    public var failureEntries: [LocalImportCopy.ImportFailureEntry] {
        failures.map { LocalImportCopy.ImportFailureEntry(fileName: $0.fileName,
                                                          reason: $0.reason.rawValue,
                                                          detail: $0.detail) }
    }

    public var failureGroups: [LocalImportCopy.ImportFailureGroup] {
        LocalImportCopy.failureGroups(failureEntries)
    }

    public var summary: String {
        LocalImportCopy.reportSummary(imported: importedCount,
                                      duplicates: duplicates.count,
                                      entries: failureEntries,
                                      cancelled: cancelled,
                                      missedCount: missedCount,
                                      overflowCount: overflowCount)
    }

    public var missedNotice: String? {
        missedCount > 0 ? LocalImportCopy.missedNotice(count: missedCount, abortedEarly: abortedEarly) : nil
    }

    public var overflowNotice: String? {
        overflowCount > 0 ? LocalImportCopy.overflowNotice(count: overflowCount) : nil
    }

    public var hasNotices: Bool {
        missedNotice != nil || overflowNotice != nil || !failureGroups.isEmpty
    }
}

/// 导入需要的文件端口（不污染下载端口：下载引擎仍只依赖 `DownloadFilePort`）。
/// `DownloadFileWriter` 是唯一实现；`commitNew` 目标存在必须抛 `AppFailure.unknown("destination-exists")`，
/// 禁止先删再放；`read` 用来就地认领时保留旧歌词旁车。
public protocol ImportFilePorting: DownloadFilePort {
    func commitNew(tempURL: URL, path: String) async throws(AppFailure) -> String
    func read(at path: String) async -> Data?
    /// Documents 根目录（由 Platform 提供；JZDomain 不硬编码 Apple-only `URL.documentsDirectory`，Linux 可测）。
    func baseDirectoryURL() async -> URL
}

/// 导入源（Platform 实现，M8-6 T4）：
/// - 选择器返回的每个文件都先按外部处理（security scope、属性、iCloud 判定、复制进 staging）；Inbox/tmp 副本不就地认领；
/// - 复用的扫描接口只用于盘上已占用文件名避让（UI 不再暴露 App 内歌曲列表）；
/// - 引擎不再直接摸源 URL。
public protocol LocalImportSourceing: Sendable {
    /// App 内可认领的音频（内部引擎测试/旧认领接口用；`LocalLibraryServing` 已不暴露给 UI）。
    func appFolderAudioFiles(extraDirectory: URL?) async -> [LocalImportCandidate]
    /// 库目录（Documents 根 + Download/Music + 自定义位置）里已被占用的完整文件名。
    func existingLibraryFileNames(extraDirectory: URL?) async -> Set<String>
    /// 把选择器返回的多个文件逐首复制进 staging；`onProgress` 发「正在取回」。
    /// `extraDirectory` 是自定义保存位置（命名避让/扫描口径一致）。
    func acquire(_ urls: [URL],
                 extraDirectory: URL?,
                 onProgress: @escaping @Sendable (ImportProgress) async -> Void,
                 isCancelled: @escaping @Sendable () async -> Bool) async -> ImportAcquireResult
    /// 旧签名（无自定义保存位置）：既有实现/测试仍可只实现这一条，默认实现转发到上面的新口径。
    func acquire(_ urls: [URL],
                 onProgress: @escaping @Sendable (ImportProgress) async -> Void,
                 isCancelled: @escaping @Sendable () async -> Bool) async -> ImportAcquireResult
    /// 只删外部先抢的暂存；`.inPlace` 永不删除。
    func discardStaged(_ acquired: AcquiredFile) async
    func clearStagingArea() async
}

public extension LocalImportSourceing {
    /// 没实现新签名的源（测试 fake / 旧适配器）沿用旧 `acquire`；真实源实现新签名以识别自定义保存位置。
    func acquire(_ urls: [URL],
                 extraDirectory: URL?,
                 onProgress: @escaping @Sendable (ImportProgress) async -> Void,
                 isCancelled: @escaping @Sendable () async -> Bool) async -> ImportAcquireResult {
        await acquire(urls, onProgress: onProgress, isCancelled: isCancelled)
    }
}

public extension DownloadBreadcrumb {
    /// 便捷重载：依赖 `DownloadSaveLocation`（JZDomain），文案逻辑仍在 JZCore `LocalImportCopy.swift`。
    static func text(for location: DownloadSaveLocation?) -> String {
        guard let location else { return DownloadBreadcrumb.defaultText }
        return text(isDefault: location.isDefault, displayName: location.displayName)
    }
}

/// 读标签（平台层：AVFoundation/文件头解析；缺字段返回 nil，不猜）。
