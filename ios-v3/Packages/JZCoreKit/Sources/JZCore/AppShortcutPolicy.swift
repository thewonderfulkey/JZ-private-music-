import Foundation

/// App 图标长按快捷入口（`UIApplicationShortcutItem`）的唯一口径（T107）。
///
/// Info.plist `UIApplicationShortcutItems[].UIApplicationShortcutItemType` 必须与 `recognizeType` 一致；
/// 快捷入口只投 `AppIntentRequest.startRecognition`，执行仍走 `AppIntentRouter`（G28 R2）。
public enum AppShortcutPolicy {
    public static let recognizeType = "com.jz.musichelper.recognize"

    public static func isRecognize(_ shortcutType: String) -> Bool {
        shortcutType == recognizeType
    }
}
