import Foundation
import JZCore

/// 自定义搭配组合落盘（唯一路径 `SleepPolicies.presetsPath`；`JSONFileStore` 原子写 + `.bak` 兜底）。
///
/// 口径（拍板 D5/D11 + 调研 §4.2）：
/// - 只存自定义组合：内置 6 套来自 `SleepCatalog`，永不落盘；载入时强制按自定义处理并丢弃内置 id/空 mix；
/// - 空文件 → 空列表；`.bak` 恢复 → 用备份并记诊断；主文件与备份都坏 → 空列表 + 诊断（不崩，不冒充成功）；
/// - 写盘失败向上 throw（由 `SleepEngine` 转提示 + 诊断），不在这里吞掉。
///
/// 诊断（只写不参与判断）：
/// - `sleep.preset:recovered:backup`（从备份恢复，warning）
/// - `sleep.preset:load:failed:<token>`（主文件与备份都不可用，error）
public actor SleepPresetStore: SleepPresetStoring {
    private let store: JSONFileStore
    private let diagnostics: any DiagnosticsPort
    private let path: String

    public init(files: any FileStore, diagnostics: any DiagnosticsPort) {
        self.store = JSONFileStore(files: files)
        self.diagnostics = diagnostics
        self.path = SleepPolicies.presetsPath
    }

    public func load() async -> [SleepPreset] {
        let outcome = await store.load([SleepPreset].self, from: path)
        switch outcome {
        case .empty:
            return []
        case .loaded(let presets):
            return SleepPresetRules.customOnly(presets)
        case .recoveredFromBackup(let presets):
            diagnostics.record("sleep.preset:recovered:backup", level: .warning)
            return SleepPresetRules.customOnly(presets)
        case .unrecoverable(let failure):
            diagnostics.record("sleep.preset:load:failed:\(sleepFailureToken(failure))", level: .error)
            return []
        }
    }

    public func save(_ presets: [SleepPreset]) async throws(AppFailure) {
        try await store.save(SleepPresetRules.customOnly(presets), to: path)
    }
}

/// 诊断用失败 token（只用于诊断文本，不面向用户；用户文案只走 `FailureCopy`）。
func sleepFailureToken(_ failure: AppFailure) -> String {
    switch failure {
    case .offline: return "offline"
    case .timeout: return "timeout"
    case .cancelled: return "cancelled"
    case .noSource: return "noSource"
    case .identityRejected: return "identityRejected"
    case .decodeFailed: return "decode"
    case .placeholderRejected: return "placeholder"
    case .encryptedRejected: return "encrypted"
    case .fakeHTTP200: return "markup"
    case .permissionDenied: return "permission"
    case .diskFull: return "diskFull"
    case .fileMissing: return "fileMissing"
    case .verifyFailed: return "verify"
    case .interrupted: return "interrupted"
    case .cellularBlocked: return "cellularBlocked"
    case .platformUnavailable(let platform): return "platform:\(platform.rawValue)"
    case .httpStatus(let code): return "http:\(code)"
    case .unknown(let code): return code.isEmpty ? "unknown" : "unknown:\(code)"
    }
}
