import UIKit // gate-g02-ok 仅用于触觉反馈（JZUI 组件层；旧版同款 11 种）；不碰业务/网络/文件

/// 触觉反馈（旧版 `Haptics` 11 种 · 实际调用 54 处；老板拍板 P8-A：全按旧版实际）。
/// 克制原则：只在「改变了什么」时给一下；行/卡片普通点击不给触觉（靠亮带/按压反馈）。
public enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let selection = UISelectionFeedbackGenerator()
    private static let notification = UINotificationFeedbackGenerator()

    public static func prepare() {
        light.prepare()
        medium.prepare()
        selection.prepare()
    }

    public static func playbackToggle() { light.impactOccurred() }
    public static func trackChange() { light.impactOccurred() }
    public static func favorite() { light.impactOccurred() }
    public static func lyricSeek() { light.impactOccurred() }
    public static func refresh() { light.impactOccurred() }
    public static func tabChanged() { selection.selectionChanged() }
    public static func scrubTick() { selection.selectionChanged() }
    public static func listeningStart() { medium.impactOccurred() }
    public static func success() { notification.notificationOccurred(.success) }
    public static func warning() { notification.notificationOccurred(.warning) }
    public static func error() { notification.notificationOccurred(.error) }
}
