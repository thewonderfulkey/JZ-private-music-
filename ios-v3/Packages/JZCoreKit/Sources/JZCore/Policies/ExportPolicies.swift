import Foundation

public enum ExportPolicies {
    public static let directory = "诊断"
    public static let favoritesPrefix = "favorites-"
    public static let fileExtension = "json"

    // MARK: - 导出诊断（K9；FR-MULTI-004 / FR-DATA-007）

    /// 诊断文件名前缀：与 `favoritesPrefix` 不同（K10：两套导出不混）。
    public static let diagnosticsPrefix = "diagnostics-"
    /// 单份诊断文件上限：必须严格小于该值（K9：< 5,000,000 字节）。
    public static let maxDiagnosticsBytes = 5_000_000
    /// 诊断只取最近 200 条日志（与 `DiagnosticsPolicy` 缓冲同源）。
    public static let maxDiagnosticsLogEntries = DiagnosticsPolicy.bufferEntries
    /// 下载未解决清单（失败 + 文件丢失）最多 200 条。
    public static let maxDiagnosticsFailures = 200
    /// 单条日志 event 截断到 2000 字符。
    public static let maxDiagnosticsEventCharacters = 2_000
    /// 诊断 JSON 的 schema 版本。
    public static let diagnosticsSchemaVersion = 1
    /// 诊断 JSON 的 format 标识。
    public static let diagnosticsFormat = "jz-diagnostics"

    public static func favoritesFileName(at date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let stamp = formatter.string(from: date).replacingOccurrences(of: ":", with: "-")
        return favoritesPrefix + stamp + "." + fileExtension
    }

    /// 诊断文件名：`diagnostics-<UTC ISO8601，冒号换连字符>.json`（与收藏导出同格式、前缀不同）。
    public static func diagnosticsFileName(at date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let stamp = formatter.string(from: date).replacingOccurrences(of: ":", with: "-")
        return diagnosticsPrefix + stamp + "." + fileExtension
    }
}
