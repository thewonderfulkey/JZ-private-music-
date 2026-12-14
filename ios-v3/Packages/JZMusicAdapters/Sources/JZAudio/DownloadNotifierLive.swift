import Foundation
import JZCore
import JZDomain
#if canImport(UserNotifications)
import UserNotifications
#endif

/// 下载完成通知（`DownloadNotifying` 的唯一实现）。
///
/// 通知权限是可选能力：未授权/被拒只记一条诊断，绝不影响下载本身（FR-DL-005）。
/// 同一条记录只留一条通知：identifier 用 `DownloadPolicies.notificationIdentifierPrefix + 记录 ID`。
public final class DownloadNotifierLive: DownloadNotifying, @unchecked Sendable {
    private let diagnostics: (any DiagnosticsPort)?
    private let lock = NSLock()
    private var permissionDenialRecorded = false

    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
    }

    public func completed(_ item: DownloadItem) async {
        #if canImport(UserNotifications)
        await deliver(item)
        #else
        _ = item
        #endif
    }

    #if canImport(UserNotifications)
    /// UserNotifications 的系统调用统一放主线程：新版 SDK 把它标成主 actor 隔离时这里不用改。
    @MainActor
    private func deliver(_ item: DownloadItem) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            break
        case .notDetermined:
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound])
                guard granted else {
                    notePermissionDeniedOnce()
                    return
                }
            } catch {
                diagnostics?.record("download.notification-permission-failed:\(error)",
                                    level: .warning)
                notePermissionDeniedOnce()
                return
            }
        case .denied:
            notePermissionDeniedOnce()
            return
        @unknown default:
            notePermissionDeniedOnce()
            return
        }
        let content = UNMutableNotificationContent()
        content.title = "下载完成"
        content.body = "\(item.track.title) - \(item.track.artistLine)"
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: DownloadPolicies.notificationIdentifierPrefix + item.id.description,
            content: content,
            trigger: nil)
        do {
            try await center.add(request)
        } catch {
            diagnostics?.record("download.notification-add-failed:\(error)", level: .warning)
        }
    }
    #endif

    private func notePermissionDeniedOnce() {
        lock.lock()
        let alreadyRecorded = permissionDenialRecorded
        permissionDenialRecorded = true
        lock.unlock()
        guard !alreadyRecorded else { return }
        diagnostics?.record("download.notification-permission-denied", level: .warning)
    }
}
