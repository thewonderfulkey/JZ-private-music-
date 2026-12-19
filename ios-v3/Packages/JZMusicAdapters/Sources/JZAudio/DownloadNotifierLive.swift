import Foundation
import JZCore
import JZDomain
#if canImport(UserNotifications)
import UserNotifications
#endif

/// 下载完成通知（`DownloadNotifying` 的唯一实现）。
///
/// 通知权限是可选能力：未授权/被拒只记一条诊断，绝不影响下载本身（FR-DL-005）。
/// 权限时机（K8）：入队时由 `prepare()` 提前问一次（`.notDetermined` 才问）；完成时若权限仍未决定
/// 再兜底请求（极快完成/后台完成/未走 enqueue 的导入）。同一条记录只留一条通知：
/// identifier 用 `DownloadPolicies.notificationIdentifierPrefix + 记录 ID`。
public final class DownloadNotifierLive: DownloadNotifying, @unchecked Sendable {
    private let diagnostics: (any DiagnosticsPort)?
    private let lock = NSLock()
    private var permissionDenialRecorded = false
    private var permissionGrantRecorded = false

    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
    }

    /// 入队时准备通知权限：`.notDetermined` 才请求；被拒/失败只记诊断、不抛（协议不 throws）。
    public func prepare() async {
        #if canImport(UserNotifications)
        await deliverPrepare()
        #endif
    }

    public func completed(_ item: DownloadItem) async {
        #if canImport(UserNotifications)
        await deliver(item)
        #else
        _ = item
        #endif
    }

    #if canImport(UserNotifications)

    /// 权限准备：已授权/已拒绝只记一次结果诊断；`.notDetermined` 才发起系统请求。
    @MainActor
    private func deliverPrepare() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            notePermissionGrantedOnce()
        case .notDetermined:
            _ = await requestPermission(center)
        case .denied:
            notePermissionDeniedOnce()
        @unknown default:
            notePermissionDeniedOnce()
        }
    }

    /// UserNotifications 的系统调用统一放主线程：新版 SDK 把它标成主 actor 隔离时这里不用改。
    @MainActor
    private func deliver(_ item: DownloadItem) async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            break
        case .notDetermined:
            // 兜底：极快完成/后台完成/未走 enqueue 的导入可能没经过 `prepare()`。
            guard await requestPermission(center) else { return }
        case .denied:
            notePermissionDeniedOnce()
            return
        @unknown default:
            notePermissionDeniedOnce()
            return
        }
        let content = UNMutableNotificationContent()
        content.title = FailureCopy.downloadDone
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

    /// 请求授权并把结果落成诊断；返回是否授权（被拒/失败返回 false，不抛）。
    @MainActor
    private func requestPermission(_ center: UNUserNotificationCenter) async -> Bool {
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            if granted {
                notePermissionGrantedOnce()
            } else {
                notePermissionDeniedOnce()
            }
            return granted
        } catch {
            // 既有失败事件保留完整错误；`notification.prepare:failed:<token>` 给稳定短标记。
            diagnostics?.record("download.notification-permission-failed:\(error)", level: .warning)
            diagnostics?.record("notification.prepare:failed:\(Self.failureToken(error))", level: .warning)
            return false
        }
    }

    /// 诊断 token：稳定短标记（不把系统错误全文塞进事件名）。
    private static func failureToken(_ error: Error) -> String {
        let nsError = error as NSError
        let domain = nsError.domain.isEmpty ? "error" : nsError.domain
        return "\(domain):\(nsError.code)"
    }
    #endif

    /// 首次授权只记一次：`notification.prepare:authorized`。
    private func notePermissionGrantedOnce() {
        lock.lock()
        let alreadyRecorded = permissionGrantRecorded
        permissionGrantRecorded = true
        lock.unlock()
        guard !alreadyRecorded else { return }
        diagnostics?.record("notification.prepare:authorized", level: .info)
    }

    /// 首次拒绝只记一次：保留既有拒绝事件名，并记 `notification.prepare:denied`。
    private func notePermissionDeniedOnce() {
        lock.lock()
        let alreadyRecorded = permissionDenialRecorded
        permissionDenialRecorded = true
        lock.unlock()
        guard !alreadyRecorded else { return }
        diagnostics?.record("download.notification-permission-denied", level: .warning)
        diagnostics?.record("notification.prepare:denied", level: .warning)
    }
}
