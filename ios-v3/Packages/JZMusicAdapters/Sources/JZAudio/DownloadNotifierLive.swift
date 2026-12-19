import Foundation
import JZCore
import JZDomain
#if canImport(UserNotifications)
import UserNotifications
#endif

/// 下载完成通知（`DownloadNotifying` 的唯一实现）。
///
/// 是否发通知只由 `DownloadNotificationCenter.deliveringEnabled()` 判定（设置开关开 && 系统已授权）；
/// 本类不请求权限、不做兜底请求、不直接读设置。通知权限是可选能力：未授权/关闭/失败只记诊断，
/// 绝不影响下载本身（FR-DL-005）。同一条记录只留一条通知：
/// identifier 用 `DownloadPolicies.notificationIdentifierPrefix + 记录 ID`。
public final class DownloadNotifierLive: DownloadNotifying, @unchecked Sendable {
    private let center: DownloadNotificationCenter
    private let diagnostics: (any DiagnosticsPort)?

    public init(center: DownloadNotificationCenter, diagnostics: (any DiagnosticsPort)? = nil) {
        self.center = center
        self.diagnostics = diagnostics
    }

    public func completed(_ item: DownloadItem) async {
        #if canImport(UserNotifications)
        guard await center.deliveringEnabled() else { return }
        await deliver(item)
        #else
        _ = item
        #endif
    }

    #if canImport(UserNotifications)

    /// UserNotifications 的系统调用统一放主线程：新版 SDK 把它标成主 actor 隔离时这里不用改。
    @MainActor
    private func deliver(_ item: DownloadItem) async {
        let content = UNMutableNotificationContent()
        content.title = FailureCopy.downloadDone
        content.body = "\(item.track.title) - \(item.track.artistLine)"
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: DownloadPolicies.notificationIdentifierPrefix + item.id.description,
            content: content,
            trigger: nil)
        do {
            try await UNUserNotificationCenter.current().add(request)
        } catch {
            diagnostics?.record("download.notification-add-failed:\(error)", level: .warning)
        }
    }
    #endif
}
