import Foundation
import JZCore
import JZDomain

/// 下载设置适配（`DownloadSettingsPort`）：真值源只有 `SettingsStore` 的两个键，
/// 默认值统一取 `SettingsPolicies.defaultValue`（不在调用点写第二份开关口径）。
public struct DownloadSettingsAdapter: DownloadSettingsPort, Sendable {
    private let settings: SettingsStore
    private let diagnostics: (any DiagnosticsPort)?

    public init(settings: SettingsStore, diagnostics: (any DiagnosticsPort)? = nil) {
        self.settings = settings
        self.diagnostics = diagnostics
    }

    public func wifiOnlyDownload() async -> Bool {
        bool(.wifiOnlyDownload, diagnostic: "download-settings.wifi-only")
    }

    public func backgroundDownload() async -> Bool {
        bool(.backgroundDownload, diagnostic: "download-settings.background")
    }

    private func bool(_ key: SettingKey, diagnostic: String) -> Bool {
        if let value = settings.value(key).boolValue {
            return value
        }
        diagnostics?.record("\(diagnostic)-invalid-value", level: .warning)
        return SettingsPolicies.defaultValue(for: key).boolValue ?? false
    }
}
