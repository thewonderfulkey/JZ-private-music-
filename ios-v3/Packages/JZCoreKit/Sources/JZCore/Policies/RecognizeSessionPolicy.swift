import Foundation

/// 持续识别会话（T107）一轮结束时的归类：与 `RecognizeState` 一一对应（Domain 负责映射）。
public enum RecognizeSessionOutcome: Equatable, Sendable {
    case idle
    case listening
    case resolving
    case result
    case noMatch
    case failed
}

/// 持续识别会话的续轮判定唯一策略（T107；FR-REC-002 口径变更）：
/// - 只有「没听出来（noMatch）」自动再听一轮；
/// - `result` / `failed` / `idle` 停（权限拒绝/采集失败/通道失败仍按现有错误提示停止，不自动重试）；
/// - `listening` / `resolving` 不是续轮判定点（防御式返回 false）。
public enum RecognizeSessionPolicy {
    public static func shouldContinue(after outcome: RecognizeSessionOutcome) -> Bool {
        outcome == .noMatch
    }
}
