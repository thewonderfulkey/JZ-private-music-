import Foundation
import JZCore

/// 已落盘的文件（本地播放用；不向视图暴露直链）。
public struct DownloadedFile: Equatable, Sendable {
    public let trackID: TrackID
    public let url: URL
    public let fileName: String
    public let bytes: Int64
    public let quality: QualityTier
    public let backend: BackendID?
    public let container: AudioContainer?

    public init(trackID: TrackID, url: URL, fileName: String, bytes: Int64,
                quality: QualityTier, backend: BackendID?, container: AudioContainer?) {
        self.trackID = trackID
        self.url = url
        self.fileName = fileName
        self.bytes = bytes
        self.quality = quality
        self.backend = backend
        self.container = container
    }
}

/// 一次传输（引擎把已过闸的地址交给传输层，传输层只负责把字节搬到位）。
public struct DownloadTransfer: Equatable, Sendable {
    public let id: DownloadID
    public let url: URL
    public let headers: [String: String]
    public let destinationPath: String

    public init(id: DownloadID, url: URL, headers: [String: String], destinationPath: String) {
        self.id = id
        self.url = url
        self.headers = headers
        self.destinationPath = destinationPath
    }
}

public enum DownloadTransferEvent: Equatable, Sendable {
    case progress(DownloadID, DownloadProgress)
    case completed(DownloadID, path: String, bytes: Int64)
    case failed(DownloadID, AppFailure)
}

/// 后台传输端口（iOS 实现 = URLSession background；测试 = 假件）。
public protocol DownloadTransporting: Sendable {
    func start(_ transfer: DownloadTransfer) async throws(AppFailure)
    func cancel(_ id: DownloadID) async
    func events() async -> AsyncStream<DownloadTransferEvent>
    /// 冷启动对账：后台会话里还在跑/已完成但没交接的任务（没有就返回空）。
    func reconcile() async -> [DownloadTransferEvent]
}

/// 文件端口（目录、保存位置、落盘、删除、读头都在实现层）。
public protocol DownloadFilePort: Sendable {
    func destinationPath(for fileName: String) async -> String
    func adopt(tempURL: URL, path: String) async throws(AppFailure) -> String
    func write(_ data: Data, path: String) async throws(AppFailure) -> String
    func exists(at path: String) async -> Bool
    func size(at path: String) async -> Int64?
    func head(at path: String, bytes: Int) async -> [UInt8]
    func remove(at path: String) async
    func url(for path: String) async -> URL?
    func saveLocation() async -> DownloadSaveLocation
    func setSaveLocation(url: URL) async throws(AppFailure) -> DownloadSaveLocation
    func resetSaveLocation() async
    // MARK: - T106 分享临时文件（独立系统临时目录，绝不写用户下载目录）
    /// 临时分享文件路径：系统临时目录下 `JZShare/<requestID>/<fileName>`。
    func shareTempPath(for requestID: DownloadID, fileName: String) async -> String
    /// T108：把播放缓存/已有音频复制进分享临时目录（目标必须在 `JZShare` 内；
    /// 不改源文件、不重新取流）；返回是否复制成功。
    func copyIntoShareTemp(from source: URL, to path: String) async -> Bool
    /// 只允许删除分享临时根目录内的文件；越界路径必须拒绝并返回 false。
    @discardableResult
    func removeShareTemp(at path: String) async -> Bool
    /// 启动清理遗留的分享临时目录（只清 `JZShare` 根，不碰用户下载目录）。
    func cleanupShareTemps() async
}

/// 完成通知（可选能力；权限/开关只由 `DownloadNotificationCenter` 判定，拒绝/关闭不影响下载）。
public protocol DownloadNotifying: Sendable {
    func completed(_ item: DownloadItem) async
}

/// 蜂窝判定（「仅 Wi-Fi」拦截用，与播放的离线判定分开）。
public protocol DownloadNetworkPort: Sendable {
    func isCellular() async -> Bool
}

/// 下载相关设置（仅 Wi-Fi / 后台下载），由 SettingsStore 适配。
public protocol DownloadSettingsPort: Sendable {
    func wifiOnlyDownload() async -> Bool
    func backgroundDownload() async -> Bool
}

public enum DownloadEnqueueResult: Equatable, Sendable {
    case queued(DownloadID)
    case alreadyDownloaded(DownloadID)
    case rejected(AppFailure)

    public var id: DownloadID? {
        switch self {
        case .queued(let id), .alreadyDownloaded(let id): return id
        case .rejected: return nil
        }
    }
}

/// 下载唯一入口（FR-DL-001）：播放页 / 结果行 / 收藏页 / 下载页都调这一套。
public protocol DownloadServing: Sendable {
    func start() async
    func enqueue(_ track: DisplayedTrack, quality: QualityTier) async -> DownloadEnqueueResult
    /// T130：库里已有同一录音的已完成且文件在的条目（同一 TrackID 也算；同录音只委托 IdentityEngine）。
    func duplicateEntries(for track: DisplayedTrack) async -> [DownloadItem]
    /// T130：用户确认「仍然下载（两份并存）」：强制新建一份，不复用既有同 TrackID 记录。
    func enqueueKeepingBoth(_ track: DisplayedTrack, quality: QualityTier) async -> DownloadEnqueueResult
    /// T130：用户确认「覆盖本地（删旧再下）」：先删提示里列出的同录音已完成条目，再新建下载。
    func enqueueReplacingDuplicates(_ track: DisplayedTrack, quality: QualityTier,
                                    deleteIDs: [DownloadID]) async -> DownloadEnqueueResult
    func confirm(_ id: DownloadID) async
    func decline(_ id: DownloadID) async
    func cancel(_ id: DownloadID) async
    func delete(_ id: DownloadID) async
    func retry(_ id: DownloadID) async -> DownloadEnqueueResult
    func items() async -> [DownloadItem]
    func changes() async -> AsyncStream<[DownloadItem]>
    func downloadedFile(for id: TrackID) async -> DownloadedFile?
    func refreshFilePresence() async
    func unresolved() async -> [DownloadItem]
    func unresolvedText() async -> String
    func saveLocation() async -> DownloadSaveLocation
    func setSaveLocation(url: URL) async throws(AppFailure) -> DownloadSaveLocation
    func resetSaveLocation() async
}

/// T130 默认实现：给 demo/测试假件用（真实 App 走 `DownloadEngine` 的覆盖实现）。
public extension DownloadServing {
    func duplicateEntries(for track: DisplayedTrack) async -> [DownloadItem] {
        DownloadDuplicateRules.matches(items: await items(), track: track)
    }

    func enqueueKeepingBoth(_ track: DisplayedTrack, quality: QualityTier) async -> DownloadEnqueueResult {
        await enqueue(track, quality: quality)
    }

    func enqueueReplacingDuplicates(_ track: DisplayedTrack, quality: QualityTier,
                                    deleteIDs: [DownloadID]) async -> DownloadEnqueueResult {
        for id in deleteIDs { await delete(id) }
        return await enqueue(track, quality: quality)
    }
}
