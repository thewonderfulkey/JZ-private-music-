import Foundation
import JZCore

/// 导出诊断的纯输入：时间由调用方注入，清单由 exporter 读好后传入；
/// 不含任何 IO 端口，builder 只做映射、截断与编码。
public struct DiagnosticsExportInput: Sendable {
    public let generatedAt: Date
    public let app: DiagnosticsAppInfo
    public let device: DeviceInfo
    public let lastLaunch: LaunchState?
    public let settings: DiagnosticsSettingsSummary
    public let logs: [DiagnosticEntry]
    public let downloadFailures: [DiagnosticsDownloadFailure]
    public let favorites: [DiagnosticsFavorite]
    public let recentPlays: [DiagnosticsRecentPlay]

    public init(generatedAt: Date, app: DiagnosticsAppInfo, device: DeviceInfo,
                lastLaunch: LaunchState?, settings: DiagnosticsSettingsSummary,
                logs: [DiagnosticEntry],
                downloadFailures: [DiagnosticsDownloadFailure],
                favorites: [DiagnosticsFavorite],
                recentPlays: [DiagnosticsRecentPlay]) {
        self.generatedAt = generatedAt
        self.app = app
        self.device = device
        self.lastLaunch = lastLaunch
        self.settings = settings
        self.logs = logs
        self.downloadFailures = downloadFailures
        self.favorites = favorites
        self.recentPlays = recentPlays
    }
}

/// 导出诊断纯 builder（K9 / G29 R2）：只做映射 + 确定性 JSON 编码，同输入同字节。
///
/// 口径：
/// - 日志取最近 `ExportPolicies.maxDiagnosticsLogEntries` 条（输入已按时间升序），
///   `event` 截断到 `ExportPolicies.maxDiagnosticsEventCharacters`；
/// - 失败清单取最近 `ExportPolicies.maxDiagnosticsFailures` 条；收藏取前
///   `LibraryLimits.favorites` 条（最新在前）；最近播放取前 `LibraryLimits.recentPlays` 条；
/// - 编码结果必须 `< ExportPolicies.maxDiagnosticsBytes`；超限时确定性裁剪：
///   先丢最旧日志（每次保留最近一半）→ 再丢收藏尾部 → 再丢最近播放尾部；
///   仍超则抛 `AppFailure.unknown("diagnostics-too-large")`；
/// - `counts` 记录各清单总数/入文件数，`truncated` = 任一清单有丢弃。
public enum DiagnosticsExportBuilder {
    public static func build(_ input: DiagnosticsExportInput) throws(AppFailure) -> Data {
        let totals = ExportTotals(logs: input.logs.count,
                                  downloadFailures: input.downloadFailures.count,
                                  favorites: input.favorites.count,
                                  recentPlays: input.recentPlays.count)
        var draft = ExportDraft(
            logs: Array(input.logs.suffix(ExportPolicies.maxDiagnosticsLogEntries)).map { entry in
                DiagnosticsLogEntry(level: entry.level,
                                    at: ExportTimestamp.iso8601(entry.at),
                                    event: clippedEvent(entry.event))
            },
            downloadFailures: Array(input.downloadFailures
                .suffix(ExportPolicies.maxDiagnosticsFailures)),
            favorites: Array(input.favorites.prefix(LibraryLimits.favorites)),
            recentPlays: Array(input.recentPlays.prefix(LibraryLimits.recentPlays))
        )
        let generatedAt = ExportTimestamp.iso8601(input.generatedAt)
        var data = try encode(input, generatedAt: generatedAt, draft: draft, totals: totals)
        while data.count >= ExportPolicies.maxDiagnosticsBytes, !draft.logs.isEmpty {
            draft.logs = Array(draft.logs.suffix(draft.logs.count / 2))
            data = try encode(input, generatedAt: generatedAt, draft: draft, totals: totals)
        }
        while data.count >= ExportPolicies.maxDiagnosticsBytes, !draft.favorites.isEmpty {
            draft.favorites = Array(draft.favorites.prefix(draft.favorites.count / 2))
            data = try encode(input, generatedAt: generatedAt, draft: draft, totals: totals)
        }
        while data.count >= ExportPolicies.maxDiagnosticsBytes, !draft.recentPlays.isEmpty {
            draft.recentPlays = Array(draft.recentPlays.prefix(draft.recentPlays.count / 2))
            data = try encode(input, generatedAt: generatedAt, draft: draft, totals: totals)
        }
        guard data.count < ExportPolicies.maxDiagnosticsBytes else {
            throw AppFailure.unknown("diagnostics-too-large")
        }
        return data
    }

    private static func encode(_ input: DiagnosticsExportInput, generatedAt: String,
                               draft: ExportDraft, totals: ExportTotals) throws(AppFailure) -> Data {
        let report = DiagnosticsReport(
            format: ExportPolicies.diagnosticsFormat,
            schemaVersion: ExportPolicies.diagnosticsSchemaVersion,
            generatedAt: generatedAt,
            app: input.app,
            device: input.device,
            lastLaunch: input.lastLaunch.map {
                DiagnosticsLaunchInfo(stage: $0.stage, cleanExit: $0.cleanExit)
            },
            settings: input.settings,
            logs: draft.logs,
            downloadFailures: draft.downloadFailures,
            favorites: draft.favorites,
            recentPlays: draft.recentPlays,
            counts: DiagnosticsCounts(
                logsTotal: totals.logs,
                logsIncluded: draft.logs.count,
                downloadFailuresTotal: totals.downloadFailures,
                downloadFailuresIncluded: draft.downloadFailures.count,
                favoritesTotal: totals.favorites,
                favoritesIncluded: draft.favorites.count,
                recentPlaysTotal: totals.recentPlays,
                recentPlaysIncluded: draft.recentPlays.count,
                truncated: totals.logs > draft.logs.count
                    || totals.downloadFailures > draft.downloadFailures.count
                    || totals.favorites > draft.favorites.count
                    || totals.recentPlays > draft.recentPlays.count
            )
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        do {
            return try encoder.encode(report)
        } catch {
            throw AppFailure.unknown("diagnostics-encode")
        }
    }

    private static func clippedEvent(_ event: String) -> String {
        guard event.count > ExportPolicies.maxDiagnosticsEventCharacters else { return event }
        return String(event.prefix(ExportPolicies.maxDiagnosticsEventCharacters))
    }
}

private struct ExportTotals: Sendable {
    let logs: Int
    let downloadFailures: Int
    let favorites: Int
    let recentPlays: Int
}

private struct ExportDraft {
    var logs: [DiagnosticsLogEntry]
    var downloadFailures: [DiagnosticsDownloadFailure]
    var favorites: [DiagnosticsFavorite]
    var recentPlays: [DiagnosticsRecentPlay]
}

/// 时间格式唯一处：UTC ISO8601（`Z` 结尾、秒精度），与 `ExportPolicies.diagnosticsFileName(at:)` 同格式。
private enum ExportTimestamp {
    static func iso8601(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter.string(from: date)
    }
}
