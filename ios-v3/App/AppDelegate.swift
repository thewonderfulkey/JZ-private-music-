import UIKit
import UserNotifications
import JZCore
import JZPlatform

/// App 生命周期 + 下载完成通知的系统回调（FR-SYS-006 / FR-APP-012）。
///
/// 通知点击不在这里改业务状态：只把 `.openDownloads` 投进 `IntentInbox`（与 3 个快捷指令同一条
/// "回前台再执行" 的路），由 `AppIntentRouter` 切到下载页（G28 R2 允许 AppDelegate 投递）。
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    private let backgroundDownloads = BackgroundDownloadTransfer.shared

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        _ = backgroundDownloads
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    /// 后台下载会话在 App 不在前台时完成：系统从这里把「收尾回调」交回来。
    func application(_ application: UIApplication,
                     handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        backgroundDownloads.setBackgroundEventsCompletion(completionHandler)
    }

    /// App 在前台时也显示下载完成横幅（系统默认前台不显示；默认只影响展示，不影响下载）。
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    /// 点通知 → 回前台落下载页（当前只有下载完成通知）。
    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        Task { await IntentInbox.shared.post(.openDownloads) }
        completionHandler()
    }
}
