import Foundation

/// 下载唯一标识（记录、后台会话、通知都用它对应）。
public struct DownloadID: Hashable, Codable, Sendable, CustomStringConvertible {
    public let rawValue: UUID

    public init(rawValue: UUID = UUID()) {
        self.rawValue = rawValue
    }

    public init?(string: String) {
        guard let uuid = UUID(uuidString: string) else { return nil }
        self.rawValue = uuid
    }

    public var description: String { rawValue.uuidString }
}

/// 下载状态机唯一状态表（架构 §4.11 七态 + `awaitingConfirmation`：
/// 「只拿到低档必须先问」要在提交字节之前停住，UI 需要一个可观察的暂停态）。
public enum DownloadStatus: String, Codable, Sendable, CaseIterable, Equatable {
    case queued
    case resolving
    case awaitingConfirmation
    case downloading
    case verifying
    case completed
    case failed
    case cancelled

    /// 旧版记录里的 `pending` 就是排队。
    public init(persisted: String) {
        switch persisted {
        case "pending": self = .queued
        default: self = DownloadStatus(rawValue: persisted) ?? .failed
        }
    }

    public var persistedValue: String {
        self == .queued ? "pending" : rawValue
    }

    public var isActive: Bool {
        switch self {
        case .queued, .resolving, .awaitingConfirmation, .downloading, .verifying: return true
        case .completed, .failed, .cancelled: return false
        }
    }

    public var isTerminal: Bool { !isActive }
}

/// 下载页三组（FR-DL-008，顺序固定：进行中 → 已完成 → 失败）。
public enum DownloadGroup: String, Sendable, CaseIterable, Equatable {
    case active
    case completed
    case failed

    public var title: String {
        switch self {
        case .active: return "进行中"
        case .completed: return "已完成"
        case .failed: return "失败"
        }
    }

    /// 下载页展示口径（2026-12-29 老板口径）：
    /// 只有真正开始下载（`downloading`/`verifying`）才进「进行中」；`queued`/`resolving`/
    /// `awaitingConfirmation` 还没开始传输（例如「只有标准，还要下载吗？」等确认），下载 Tab 不展示、
    /// 底栏角标也不计；`completed` 进「已完成」，`failed` 进「失败」（保留重试入口），`cancelled` 不展示。
    public static func group(for status: DownloadStatus) -> DownloadGroup? {
        switch status {
        case .downloading, .verifying:
            return .active
        case .completed:
            return .completed
        case .failed:
            return .failed
        case .queued, .resolving, .awaitingConfirmation, .cancelled:
            return nil
        }
    }
}

public struct DownloadProgress: Equatable, Sendable {
    public let receivedBytes: Int64
    public let expectedBytes: Int64?

    public init(receivedBytes: Int64, expectedBytes: Int64?) {
        self.receivedBytes = max(0, receivedBytes)
        self.expectedBytes = (expectedBytes ?? 0) > 0 ? expectedBytes : nil
    }

    public static let zero = DownloadProgress(receivedBytes: 0, expectedBytes: nil)

    public var fraction: Double {
        guard let expectedBytes, expectedBytes > 0 else { return 0 }
        return min(1, Double(receivedBytes) / Double(expectedBytes))
    }

    public var isFinished: Bool {
        guard let expectedBytes, expectedBytes > 0 else { return false }
        return receivedBytes >= expectedBytes
    }
}

/// 下载条目（内存投影；持久化只走 `DownloadRecordCodec`，不许第二份落盘格式）。
public struct DownloadItem: Identifiable, Equatable, Sendable {
    public let id: DownloadID
    public var track: DisplayedTrack
    public var requestedQuality: QualityTier
    public var actualQuality: QualityTier?
    public var backend: BackendID?
    public var container: AudioContainer?
    public var status: DownloadStatus
    public var progress: DownloadProgress
    public var fileName: String?
    public var localPath: String?
    public var failure: AppFailure?
    public var createdAt: Date
    public var finishedAt: Date?
    public var confirmedLowerQuality: Bool
    public var fileMissing: Bool
    public var origin: AudioOrigin?
    /// 元数据来源 / 手填锁定字段（M5-S3：导入与编辑共用，落盘经 `DownloadRecordCodec` 映射到记录里的 `song.meta`）
    public var trackMeta: TrackMeta?
    /// 文件里此刻真实有什么（M5-S3：对齐检查与「以文件为准」的唯一依据）
    public var fileFacts: LocalFileFacts?

    public init(id: DownloadID = DownloadID(), track: DisplayedTrack,
                requestedQuality: QualityTier,
                actualQuality: QualityTier? = nil,
                backend: BackendID? = nil,
                container: AudioContainer? = nil,
                status: DownloadStatus = .queued,
                progress: DownloadProgress = .zero,
                fileName: String? = nil,
                localPath: String? = nil,
                failure: AppFailure? = nil,
                createdAt: Date = Date(),
                finishedAt: Date? = nil,
                confirmedLowerQuality: Bool = false,
                fileMissing: Bool = false,
                origin: AudioOrigin? = nil,
                trackMeta: TrackMeta? = nil,
                fileFacts: LocalFileFacts? = nil) {
        self.id = id
        self.track = track
        self.requestedQuality = requestedQuality
        self.actualQuality = actualQuality
        self.backend = backend
        self.container = container
        self.status = status
        self.progress = progress
        self.fileName = fileName
        self.localPath = localPath
        self.failure = failure
        self.createdAt = createdAt
        self.finishedAt = finishedAt
        self.confirmedLowerQuality = confirmedLowerQuality
        self.fileMissing = fileMissing
        self.origin = origin
        self.trackMeta = trackMeta
        self.fileFacts = fileFacts
    }

    /// 导入/编辑后要改的字段都在这里（不改状态机、不动进度）。
    public mutating func applyLocalEdit(track: DisplayedTrack, meta: TrackMeta?,
                                        facts: LocalFileFacts?) {
        self.track = track
        if let meta { self.trackMeta = meta }
        if let facts { self.fileFacts = facts }
    }

    /// 已完成但文件不在了：行上标「文件丢失」，可重新下载（FR-DL-015）。
    public var needsRedownload: Bool { status == .completed && fileMissing }

    public var isActive: Bool { status.isActive }

    public var group: DownloadGroup? { DownloadGroup.group(for: status) }
}

public struct DownloadRequest: Equatable, Sendable {
    public let track: DisplayedTrack
    public let quality: QualityTier

    public init(track: DisplayedTrack, quality: QualityTier) {
        self.track = track
        self.quality = quality
    }
}

/// 下载事件（用户、解析、进度、校验、启动对账都在这一张表里）。
public enum DownloadEvent: Equatable, Sendable {
    case enqueued(DownloadRequest)
    case startRequested
    case resolveSucceeded(ResolvedAudio)
    case resolveFailed(AppFailure)
    case confirmationAccepted
    case confirmationDeclined
    case progress(DownloadProgress)
    case transferCompleted(bytes: Int64)
    case transferFailed(AppFailure)
    case verifyPassed
    case verifyFailed(AppFailure)
    case cancelRequested
    case appRelaunched
    case filePresence(missing: Bool)
    case retryRequested
}

/// 状态机只描述"该做什么"，真正碰网络/文件/落盘的活由 Engine 执行。
public enum DownloadEffect: Equatable, Sendable {
    case resolve
    case startTransfer
    case verify
    case persist
    case removeFile
    case notifyCompleted
    case logIgnored(String)
}

/// 单条下载的状态机（纯函数，不碰 IO；非法迁移 = 忽略 + 记一条诊断）。
public struct DownloadMachine: Equatable, Sendable {
    public var item: DownloadItem?

    public init(item: DownloadItem? = nil) {
        self.item = item
    }

    @discardableResult
    public mutating func reduce(_ event: DownloadEvent, now: Date = Date()) -> [DownloadEffect] {
        switch event {
        case .enqueued(let request):
            guard item == nil else {
                return [.logIgnored("enqueue-existing")]
            }
            item = DownloadItem(track: request.track, requestedQuality: request.quality,
                                createdAt: now)
            return [.persist]

        case .startRequested:
            guard var current = item, current.status == .queued else {
                return [.logIgnored("start")]
            }
            current.status = .resolving
            item = current
            return [.resolve, .persist]

        case .resolveSucceeded(let audio):
            guard var current = item, current.status == .resolving else {
                return [.logIgnored("resolve-succeeded")]
            }
            let tier = QualityPicker.tier(for: audio.facts.measuredKbps,
                                          container: audio.facts.container)
            current.actualQuality = tier
            current.backend = audio.backend
            current.container = audio.facts.container
            current.origin = audio.origin
            if tier.rank < current.requestedQuality.rank, !current.confirmedLowerQuality {
                current.status = .awaitingConfirmation
                item = current
                return [.persist]
            }
            current.status = .downloading
            current.progress = DownloadProgress(receivedBytes: 0,
                                                expectedBytes: audio.facts.totalBytes)
            item = current
            return [.startTransfer, .persist]

        case .resolveFailed(let failure):
            guard var current = item, current.status == .resolving else {
                return [.logIgnored("resolve-failed")]
            }
            current.status = .failed
            current.failure = failure
            current.finishedAt = now
            item = current
            return [.persist]

        case .confirmationAccepted:
            guard var current = item, current.status == .awaitingConfirmation else {
                return [.logIgnored("confirm-accepted")]
            }
            current.confirmedLowerQuality = true
            current.status = .downloading
            item = current
            return [.startTransfer, .persist]

        case .confirmationDeclined:
            guard var current = item, current.status == .awaitingConfirmation else {
                return [.logIgnored("confirm-declined")]
            }
            current.status = .cancelled
            current.finishedAt = now
            item = current
            return [.persist]

        case .progress(let progress):
            guard var current = item, current.status == .downloading else {
                return []
            }
            current.progress = progress
            item = current
            return [.persist]

        case .transferCompleted(let bytes):
            guard var current = item, current.status == .downloading else {
                return [.logIgnored("transfer-completed")]
            }
            current.status = .verifying
            current.progress = DownloadProgress(receivedBytes: bytes,
                                                expectedBytes: current.progress.expectedBytes)
            item = current
            return [.verify, .persist]

        case .verifyPassed:
            guard var current = item, current.status == .verifying else {
                return [.logIgnored("verify-passed")]
            }
            current.status = .completed
            current.failure = nil
            current.fileMissing = false
            current.finishedAt = now
            if let expected = current.progress.expectedBytes, expected > 0 {
                current.progress = DownloadProgress(receivedBytes: expected,
                                                    expectedBytes: expected)
            }
            item = current
            return [.persist, .notifyCompleted]

        case .transferFailed(let failure):
            guard var current = item, current.status == .downloading else {
                return [.logIgnored("transfer-failed")]
            }
            current.status = .failed
            current.failure = failure
            current.finishedAt = now
            item = current
            return [.removeFile, .persist]

        case .verifyFailed(let failure):
            guard var current = item, current.status == .verifying else {
                return [.logIgnored("verify-failed")]
            }
            current.status = .failed
            current.failure = failure
            current.finishedAt = now
            item = current
            return [.removeFile, .persist]

        case .cancelRequested:
            guard var current = item, current.status.isActive else {
                return [.logIgnored("cancel")]
            }
            current.status = .cancelled
            current.finishedAt = now
            item = current
            return [.removeFile, .persist]

        case .appRelaunched:
            guard var current = item,
                  current.status.isActive,
                  current.status != .queued else {
                return []
            }
            current.status = .failed
            current.failure = .interrupted
            current.finishedAt = now
            item = current
            return [.persist]

        case .filePresence(let missing):
            guard var current = item, current.status == .completed,
                  current.fileMissing != missing else {
                return []
            }
            current.fileMissing = missing
            item = current
            return [.persist]

        case .retryRequested:
            guard var current = item,
                  current.status == .failed || (current.status == .completed && current.fileMissing) else {
                return [.logIgnored("retry")]
            }
            current.status = .queued
            current.failure = nil
            current.progress = .zero
            current.finishedAt = nil
            item = current
            return [.persist]
        }
    }
}

/// 失败值的落盘编码（记录里只存一个稳定字符串；不允许把 `AppFailure` 的调试描述写盘）。
public enum AppFailureCode {
    public static func encode(_ failure: AppFailure) -> String {
        switch failure {
        case .offline: return "offline"
        case .timeout: return "timeout"
        case .cancelled: return "cancelled"
        case .noSource: return "noSource"
        case .identityRejected: return "identityRejected"
        case .decodeFailed: return "decodeFailed"
        case .placeholderRejected: return "placeholderRejected"
        case .encryptedRejected: return "encryptedRejected"
        case .fakeHTTP200: return "fakeHTTP200"
        case .permissionDenied(let kind): return "permissionDenied.\(kind.rawValue)"
        case .diskFull: return "diskFull"
        case .fileMissing: return "fileMissing"
        case .verifyFailed: return "verifyFailed"
        case .interrupted: return "interrupted"
        case .cellularBlocked: return "cellularBlocked"
        case .platformUnavailable(let platform): return "platformUnavailable.\(platform.rawValue)"
        case .httpStatus(let code): return "httpStatus.\(code)"
        case .unknown(let tag): return "unknown.\(tag)"
        }
    }

    public static func decode(_ code: String) -> AppFailure? {
        if let http = prefix(code, "httpStatus."), let value = Int(http) {
            return .httpStatus(value)
        }
        if let platform = prefix(code, "platformUnavailable."),
           let value = MusicPlatform(rawValue: platform) {
            return .platformUnavailable(value)
        }
        if let kind = prefix(code, "permissionDenied."),
           let value = PermissionKind(rawValue: kind) {
            return .permissionDenied(value)
        }
        if let tag = prefix(code, "unknown.") {
            return .unknown(tag)
        }
        switch code {
        case "offline": return .offline
        case "timeout": return .timeout
        case "cancelled": return .cancelled
        case "noSource": return .noSource
        case "identityRejected": return .identityRejected
        case "decodeFailed": return .decodeFailed
        case "placeholderRejected": return .placeholderRejected
        case "encryptedRejected": return .encryptedRejected
        case "fakeHTTP200": return .fakeHTTP200
        case "diskFull": return .diskFull
        case "fileMissing": return .fileMissing
        case "verifyFailed": return .verifyFailed
        case "interrupted": return .interrupted
        case "cellularBlocked": return .cellularBlocked
        default: return nil
        }
    }

    private static func prefix(_ code: String, _ head: String) -> String? {
        guard code.hasPrefix(head) else { return nil }
        return String(code.dropFirst(head.count))
    }
}
