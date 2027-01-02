import UIKit
import UserNotifications
import JZCore
import JZPlatform

/// App 生命周期 + 下载完成通知 + App 图标长按快捷入口的系统回调（FR-SYS-006 / FR-APP-012 / T107 / T113）。
///
/// 通知点击/快捷入口不在这里改业务状态：只把 `.openDownloads` / `.startRecognition` 投进
/// `IntentInbox`（与 3 个快捷指令同一条 "回前台再执行" 的路），由 `AppIntentRouter` 切换页面
/// （G28 R2 允许 AppDelegate 投递这两条；通知点击必须是 `.openDownloads`）。
///
/// T113：SwiftUI 是 scene 生命周期——App 图标长按「听歌识曲」在 **SceneDelegate** 到达
/// （冷启动 `scene(_:willConnectTo:options:)` 的 `connectionOptions.shortcutItem`，热启动
/// `windowScene(_:performActionFor:)`）；AppDelegate 的 `launchOptions[.shortcutItem]` 与
/// `application(_:performActionFor:)` 在 scene App 里收不到（真机 r63：点快捷入口只放开屏、不动）。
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

    /// 向 SwiftUI App 提供我们的 SceneDelegate（Apple 文档：UIApplicationDelegateAdaptor「场景委托」）。
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        if connectingSceneSession.role == .windowApplication {
            configuration.delegateClass = JZSceneDelegate.self
        }
        return configuration
    }

    /// 后台下载会话在 App 不在前台时完成：系统从这里把「收尾回调」交回来。
    func application(_ application: UIApplication,
                     handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        backgroundDownloads.setBackgroundEventsCompletion(completionHandler)
    }

    /// T131：App 正常终止/系统回收时尽力结束识曲实时活动（老板：杀掉 App 后灵动岛也要收起）。
    /// 注意：多任务划掉/强杀进程 iOS 不会回调这里（没有本地 API 能在强杀瞬间结束实时活动）；
    /// 强杀残留由下次启动清理 + 系统上限兜底，不引入服务器推送（详见需求文档）。
    func applicationWillTerminate(_ application: UIApplication) {
        RecognizeActivityPublisherLive.endAllOnTermination()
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

/// T113：scene 生命周期里接收 App 图标长按快捷入口（冷启动 + 热启动），
/// 只投 `.startRecognition` 进 `IntentInbox`（不在这里改业务状态；G28 R2）。
final class JZSceneDelegate: NSObject, UIWindowSceneDelegate {
    /// 冷启动：快捷入口随场景连接选项到达。
    func scene(_ scene: UIScene,
               willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        if let shortcut = connectionOptions.shortcutItem,
           AppShortcutPolicy.isRecognize(shortcut.type) {
            Task { await IntentInbox.shared.post(.startRecognition) }
        }
    }

    /// App 已在运行/后台：系统回调到 scene delegate。
    func windowScene(_ windowScene: UIWindowScene,
                     performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        guard AppShortcutPolicy.isRecognize(shortcutItem.type) else {
            completionHandler(false)
            return
        }
        Task { await IntentInbox.shared.post(.startRecognition) }
        completionHandler(true)
    }
}
