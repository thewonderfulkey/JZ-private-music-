import Foundation
import JZCore

/// `beginShareDownload` 的结果：
/// - 已下载且音质一致 → `.useExisting`（直接用用户下载文件，永不删）；
/// - 已下载但音质不一致 → `.qualityMismatch`（不下载、不分享，回音质选择）；
/// - 未下载 → `.started`（只建临时分享下载，不写下载记录）；
/// - 网络设置拒绝 → `.rejected`。
public enum ShareDownloadStart: Equatable, Sendable {
    case useExisting(DownloadedFile)
    case qualityMismatch(downloaded: QualityTier)
    case started(DownloadID)
    case rejected(AppFailure)
}

/// 分享临时下载端口（`DownloadEngine` extension 实现）：
/// 复用唯一取流/降档/验真/传输；临时项不进下载记录、下载列表、通知、未解决清单。
public protocol ShareSongServing: Sendable {
    /// 只读查询当前已下载文件（用于界面标明「已下载」档位与打开面板时刷新）。
    func downloadedFileForShare(for trackID: TrackID) async -> DownloadedFile?
    /// 当前分享临时项（不持久化；只给 UI/测试观察）。
    func shareItems() async -> [DownloadItem]
    func shareChanges() async -> AsyncStream<[DownloadItem]>
    func beginShareDownload(_ track: DisplayedTrack, quality: QualityTier) async -> ShareDownloadStart
    func confirmShareDownload(_ id: DownloadID) async
    func declineShareDownload(_ id: DownloadID) async
    func cancelShareDownload(_ id: DownloadID) async
    /// 分享结束/取消后调用：只清理该临时分享文件并移除临时项；已下载/本地 origin 文件绝不被删。
    func finishShareDownload(_ id: DownloadID) async
    /// 临时文件准备好后的本地 URL（由文件端口解析；已删除/不存在返回 nil）。
    func shareFileURL(for id: DownloadID) async -> URL?
}
