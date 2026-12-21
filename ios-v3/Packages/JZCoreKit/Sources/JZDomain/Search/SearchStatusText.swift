import Foundation
import JZCore

/// 搜索状态行文案（G-8 / S-4）：只回旧版口径——四家短名 + 条数；失败/空显式；**不再暴露**「合并 N 条/去重 N 条」。
/// 平台短名唯一源 `PlatformText.shortName`；失败词唯一源 `FailureCopy`（超时 / 失败）。
public enum SearchStatusText {
    /// 无平台状态时（如离线演示搜索只回歌曲）的兜底总数，走 `rows.count` 口径。
    public static func fallbackTotal(_ count: Int) -> String {
        "共 \(count) 首"
    }

    public static func failureText(_ failure: AppFailure) -> String {
        failure == .timeout ? FailureCopy.timedOut : FailureCopy.failed
    }

    /// 单个平台的值：条数（0 也显式写 0）/ 失败词。
    public static func value(for status: PlatformStatus) -> String {
        if let failure = status.failure { return failureText(failure) }
        return "\(status.resultCount ?? 0)"
    }

    /// 旧版同一行：`QQ 20 · 网易 0 · 酷我 超时 · 酷狗 失败`；空状态列表返回空串。
    public static func line(_ statuses: [PlatformStatus]) -> String {
        statuses.map { "\(PlatformText.shortName($0.platform)) \(value(for: $0))" }
            .joined(separator: " · ")
    }

    /// VoiceOver 合并朗读：`QQ 20，网易 0，酷我 超时，酷狗 失败`。
    public static func accessibilityLabel(_ statuses: [PlatformStatus]) -> String {
        statuses.map { "\(PlatformText.shortName($0.platform)) \(value(for: $0))" }
            .joined(separator: "，")
    }
}
