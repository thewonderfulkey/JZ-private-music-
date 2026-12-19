import Foundation
import JZDomain
#if canImport(UserNotifications)
import UserNotifications
#endif

/// 下载完成通知的系统权限适配器（`DownloadNotificationPermissioning` 的唯一 live 实现）。
///
/// 映射口径：系统 `.authorized` / `.provisional` / `.ephemeral` → `.authorized`；
/// `.denied` → `.denied`；`.notDetermined` → `.notDetermined`；未知状态按 `.denied`（不擅自请求）。
/// 权限只在用户于设置页打开开关时由 `DownloadNotificationCenter` 请求（`[.alert, .sound]`）；
/// 本类自身不在启动 / 入队 / 下载完成时请求权限。
public struct DownloadNotificationPermissionLive: DownloadNotificationPermissioning, Sendable {
    public init() {}

    public func status() async -> DownloadNotificationPermission {
        #if canImport(UserNotifications)
        return await Self.systemPermission()
        #else
        return .denied
        #endif
    }

    public func request() async -> DownloadNotificationPermission {
        #if canImport(UserNotifications)
        do {
            let granted = try await Self.requestSystemAuthorization()
            return granted ? .authorized : .denied
        } catch {
            return .denied
        }
        #else
        return .denied
        #endif
    }

    #if canImport(UserNotifications)

    @MainActor
    private static func systemPermission() async -> DownloadNotificationPermission {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        return map(settings.authorizationStatus)
    }

    @MainActor
    private static func requestSystemAuthorization() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
    }

    private static func map(_ status: UNAuthorizationStatus) -> DownloadNotificationPermission {
        switch status {
        case .authorized, .provisional, .ephemeral: return .authorized
        case .denied: return .denied
        case .notDetermined: return .notDetermined
        @unknown default: return .denied
        }
    }
    #endif
}
