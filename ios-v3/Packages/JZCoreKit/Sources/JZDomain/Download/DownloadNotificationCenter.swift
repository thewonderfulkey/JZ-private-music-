import Foundation
import JZCore

/// 下载完成通知的系统权限状态。
///
/// live 适配器把系统 `.provisional` / `.ephemeral` 统一映射为 `.authorized`（能送达即可），
/// 其余状态一一对应；未知系统状态按 `.denied` 处理（不擅自请求）。
public enum DownloadNotificationPermission: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
}

/// 系统通知权限端口（live 实现 = JZAudio 的 `DownloadNotificationPermissionLive`；
/// demo / 测试注入假件，不碰真实 `UNUserNotificationCenter`）。
public protocol DownloadNotificationPermissioning: Sendable {
    /// 只读当前系统权限状态，绝不弹窗/请求。
    func status() async -> DownloadNotificationPermission
    /// 发起一次系统授权请求（仅设置页开关打开且 `.notDetermined` 时由中心调用）。
    func request() async -> DownloadNotificationPermission
}

/// 设置页切换「下载完成通知」开关的结果。
public enum DownloadNotificationToggleResult: Equatable, Sendable {
    /// 开关已打开（系统已授权）。
    case enabled
    /// 开关已关闭（只停止发通知，不撤销系统授权）。
    case disabled
    /// 系统权限被拒/请求未通过：开关保持关，提示去系统设置。
    case denied
}

/// 下载完成通知的唯一真值源：设置开关（`SettingKey.downloadNotifications`）+ 系统权限。
///
/// 口径（单一真值源；通知是可选能力，不影响下载本身）：
/// - 默认关；首次安装 / 首次下载 / 下载完成都不自动请求权限；
/// - 只有用户在设置页把开关打开时才请求一次（`.notDetermined` 才问；`.denied` 下不再请求）；
/// - 被拒或请求失败 → 设置保持关并返回 `.denied`，不重复请求；
/// - 关闭开关只写 `false`，不撤销系统授权、不触碰权限端口；
/// - `deliveringEnabled()` 是下载完成时是否发通知的唯一判据（设置开 && 系统已授权）；
/// - 启动 `reconcile()` 在系统权限被撤（设置开但非 authorized）时把设置关掉，不请求权限。
public actor DownloadNotificationCenter {
    private let settings: SettingsStore
    private let permission: any DownloadNotificationPermissioning
    private let diagnostics: (any DiagnosticsPort)?

    public init(settings: SettingsStore,
                permission: any DownloadNotificationPermissioning,
                diagnostics: (any DiagnosticsPort)? = nil) {
        self.settings = settings
        self.permission = permission
        self.diagnostics = diagnostics
    }

    /// 设置页开关当前值（唯一来源 = `SettingsStore`）。
    public func isEnabled() -> Bool {
        settings.bool(.downloadNotifications)
    }

    /// 下载完成时是否真的发通知：设置开 && 系统已授权。
    ///
    /// 权限状态在 `await` 期间可能变化，因此授权判定后再读一次设置（单一真值源，避免用旧值放行）。
    public func deliveringEnabled() async -> Bool {
        guard settings.bool(.downloadNotifications) else { return false }
        guard await permission.status() == .authorized else { return false }
        return settings.bool(.downloadNotifications)
    }

    /// 启动对账：设置为开但系统非 authorized → 关掉设置并返回 `true`（不请求权限）。
    /// 设置本来关着/系统仍授权 → 不改任何状态，返回 `false`。
    public func reconcile() async -> Bool {
        guard settings.bool(.downloadNotifications) else { return false }
        guard await permission.status() != .authorized else { return false }
        settings.set(.downloadNotifications, .bool(false))
        diagnostics?.record("notification.reconcile:disabled", level: .warning)
        return true
    }

    /// 用户在设置页切换开关：
    /// - 关：写 `false`，不请求权限（也不撤销系统授权）；
    /// - 开：已授权直接写 `true`；`.notDetermined` 请求一次；`.denied` 直接写 `false` 不请求；
    ///   请求未通过/失败写 `false` 并返回 `.denied`。
    public func setEnabled(_ enabled: Bool) async -> DownloadNotificationToggleResult {
        guard enabled else {
            settings.set(.downloadNotifications, .bool(false))
            diagnostics?.record("notification.toggle:disabled", level: .info)
            return .disabled
        }
        switch await permission.status() {
        case .authorized:
            settings.set(.downloadNotifications, .bool(true))
            diagnostics?.record("notification.toggle:enabled", level: .info)
            return .enabled
        case .denied:
            settings.set(.downloadNotifications, .bool(false))
            diagnostics?.record("notification.toggle:denied", level: .warning)
            return .denied
        case .notDetermined:
            let requested = await permission.request()
            guard requested == .authorized else {
                settings.set(.downloadNotifications, .bool(false))
                diagnostics?.record("notification.toggle:denied", level: .warning)
                return .denied
            }
            settings.set(.downloadNotifications, .bool(true))
            diagnostics?.record("notification.toggle:enabled", level: .info)
            return .enabled
        }
    }
}
