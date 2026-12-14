import UIKit
import JZPlatform

final class AppDelegate: NSObject, UIApplicationDelegate {
    private let backgroundDownloads = BackgroundDownloadTransfer.shared

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        _ = backgroundDownloads
        return true
    }

    /// 后台下载会话在 App 不在前台时完成：系统从这里把「收尾回调」交回来。
    func application(_ application: UIApplication,
                     handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        backgroundDownloads.setBackgroundEventsCompletion(completionHandler)
    }
}
