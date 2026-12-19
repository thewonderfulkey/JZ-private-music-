import Foundation

/// 下载完成通知开关的用户可见文案唯一出处（G15 只扫 Features/JZUI 字面量；Features 只引用这里）。
///
/// 口径：默认关；只有用户在设置页打开开关时才请求系统通知权限；被拒后开关保持关并提示去系统设置。
/// 文案不含 G15 禁用词（失败/错误/无法/超时/重试/暂无/网络/请稍后/不可用/不能播放）。
public enum DownloadNotificationCopy {
    /// 设置页开关标题。
    public static let title = "下载完成通知"
    /// 设置页默认说明（无被拒提示时显示）。
    public static let detail = "打开后，下载完成时用系统通知提醒；关闭时只在 App 内显示。"
    /// 系统通知权限被关闭/被拒时的提示（开关保持关；App 不能再次弹窗）。
    public static let permissionDenied = "通知权限被关闭，请到系统设置 → JZ 音乐 里打开。"
}
