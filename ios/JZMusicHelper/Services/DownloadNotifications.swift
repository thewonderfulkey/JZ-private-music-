import Foundation
import UserNotifications








enum DownloadNotifications {

    private static let askedKey = "download.notifyAsked.v1"


    static func requestIfNeeded() {
        let d = UserDefaults.standard
        guard !d.bool(forKey: askedKey) else { return }
        d.set(true, forKey: askedKey)
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }
}
