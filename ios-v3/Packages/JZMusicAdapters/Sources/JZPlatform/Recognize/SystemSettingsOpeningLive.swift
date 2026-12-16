import Foundation
import JZCore
import JZDomain
#if canImport(UIKit)
import UIKit
#endif

#if canImport(UIKit)

/// 「去设置」端口实现（JZPlatform）：把用户带到本 App 的系统设置页（麦克风权限，FR-REC-009）。
///
/// G02：视图层禁止 `import UIKit` 与 `URL(string:)`，所以「去设置」只经 `SystemSettingsOpening`
/// 端口由 `RecognizeModel` 调用；真正的 `UIApplication.openSettingsURLString` 只在这里。
/// 打开失败不崩：记录诊断后返回（端口无返回值；UI 已离开识曲页，权限状态在回前台后由模型刷新）。
public final class SystemSettingsOpeningLive: SystemSettingsOpening, @unchecked Sendable {
    private let diagnostics: (any DiagnosticsPort)?

    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
    }

    @MainActor
    public func openAppSettings() async {
        guard let url = URL(string: UIApplication.openSettingsURLString) else {
            diagnostics?.record("system-settings.invalid-url", level: .warning)
            return
        }
        let opened: Bool = await withCheckedContinuation { continuation in
            UIApplication.shared.open(url, options: [:]) { success in
                continuation.resume(returning: success)
            }
        }
        if !opened {
            diagnostics?.record("system-settings.open-failed", level: .warning)
        }
    }
}

#else

/// 非 Apple 平台的占位实现（Linux 编译用）：无系统设置可跳，记一条诊断。
public final class SystemSettingsOpeningLive: SystemSettingsOpening, @unchecked Sendable {
    private let diagnostics: (any DiagnosticsPort)?

    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
    }

    public func openAppSettings() async {
        diagnostics?.record("system-settings.unavailable", level: .warning)
    }
}

#endif
