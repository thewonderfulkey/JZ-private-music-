import Foundation
import XCTest
import JZCore
@testable import JZDomain

final class DiagnosticsExportBuilderTests: XCTestCase {
    private let fixedDate = Date(timeIntervalSince1970: 1_797_000_000)
    private let fixedISO = "2026-12-11T14:40:00Z"

    // MARK: - 夹具

    private func appInfo() -> DiagnosticsAppInfo {
        DiagnosticsAppInfo(version: "2.5.0", build: "1")
    }

    private func deviceInfo() -> DeviceInfo {
        DeviceInfo(modelIdentifier: "iPhone15,2", modelName: "iPhone",
                   systemName: "iOS", systemVersion: "18.1")
    }

    private func settingsSummary() -> DiagnosticsSettingsSummary {
        DiagnosticsSettingsSummary(appearance: "dark", lyricFont: "large",
                                   recognizeSeconds: 15, wifiOnlyDownload: true,
                                   backgroundDownload: false, iCloudBackup: false,
                                   lyricsCacheLimit: 250, playbackCacheLimit: 75,
                                   carAutoPlay: true, heartbeatOldShare: 0.5,
                                   playMode: "shuffle")
    }

    private func log(_ index: Int, level: DiagnosticLevel = .info,
                     event: String? = nil) -> DiagnosticEntry {
        DiagnosticEntry(level: level, event: event ?? "event-\(index)",
                        at: fixedDate.addingTimeInterval(TimeInterval(index)))
    }

    private func failure(_ index: Int,
                         kind: DiagnosticsDownloadFailureKind = .failed) -> DiagnosticsDownloadFailure {
        let failure: AppFailure = kind == .failed ? .offline : .fileMissing
        return DiagnosticsDownloadFailure(title: "失败歌\(index)", artist: "歌手\(index)",
                                          kind: kind,
                                          failureCode: AppFailureCode.encode(failure),
                                          reason: FailureCopy.message(for: failure))
    }

    private func favorite(_ index: Int, title: String? = nil) -> DiagnosticsFavorite {
        DiagnosticsFavorite(title: title ?? "收藏歌\(index)", artist: "歌手\(index)",
                            album: "专辑\(index)", platform: MusicPlatform.qq.rawValue,
                            trackID: "qq-fav-\(index)")
    }

    private func recent(_ index: Int) -> DiagnosticsRecentPlay {
        DiagnosticsRecentPlay(title: "最近歌\(index)", artist: "歌手\(index)",
                              album: "专辑\(index)", platform: MusicPlatform.netease.rawValue,
                              trackID: "netease-play-\(index)")
    }

    private func makeInput(
        logs: [DiagnosticEntry]? = nil,
        downloadFailures: [DiagnosticsDownloadFailure]? = nil,
        favorites: [DiagnosticsFavorite]? = nil,
        recentPlays: [DiagnosticsRecentPlay]? = nil,
        lastLaunch: LaunchState? = LaunchState(stage: "ready", cleanExit: true, updatedAt: nil),
        generatedAt: Date? = nil
    ) -> DiagnosticsExportInput {
        DiagnosticsExportInput(
            generatedAt: generatedAt ?? fixedDate,
            app: appInfo(),
            device: deviceInfo(),
            lastLaunch: lastLaunch,
            settings: settingsSummary(),
            logs: logs ?? [log(0, event: "app.launch"),
                           log(1, level: .warning, event: "download.failed")],
            downloadFailures: downloadFailures ?? [failure(1, kind: .failed),
                                                   failure(2, kind: .fileMissing)],
            favorites: favorites ?? [favorite(1), favorite(2)],
            recentPlays: recentPlays ?? [recent(1)]
        )
    }

    private func decode(_ data: Data) throws -> DiagnosticsReport {
        try JSONDecoder().decode(DiagnosticsReport.self, from: data)
    }

    private func jsonObject(_ data: Data) throws -> [String: Any] {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AppFailure.unknown("not-json-object")
        }
        return object
    }

    private func allKeys(in value: Any) -> Set<String> {
        if let dict = value as? [String: Any] {
            var keys = Set(dict.keys)
            for nested in dict.values { keys.formUnion(allKeys(in: nested)) }
            return keys
        }
        if let array = value as? [Any] {
            return array.reduce(into: Set<String>()) { result, item in
                result.formUnion(allKeys(in: item))
            }
        }
        return []
    }

    // MARK: - 契约字段 / 可解码

    func testReportHasAllContractFieldsAndDecodes() throws {
        let data = try DiagnosticsExportBuilder.build(makeInput())
        let report = try decode(data)

        XCTAssertEqual(report.format, ExportPolicies.diagnosticsFormat)
        XCTAssertEqual(report.schemaVersion, ExportPolicies.diagnosticsSchemaVersion)
        XCTAssertEqual(report.generatedAt, fixedISO)
        XCTAssertEqual(report.app, DiagnosticsAppInfo(version: "2.5.0", build: "1"))
        XCTAssertEqual(report.device, deviceInfo())
        XCTAssertEqual(report.lastLaunch, DiagnosticsLaunchInfo(stage: "ready", cleanExit: true))
        XCTAssertEqual(report.settings, settingsSummary())
        XCTAssertEqual(report.logs.count, 2)
        XCTAssertEqual(report.logs[0].level, .info)
        XCTAssertEqual(report.logs[0].event, "app.launch")
        XCTAssertEqual(report.logs[1].level, .warning)
        XCTAssertEqual(report.logs[1].event, "download.failed")
        XCTAssertEqual(report.downloadFailures.count, 2)
        XCTAssertEqual(report.favorites.count, 2)
        XCTAssertEqual(report.recentPlays.count, 1)
        XCTAssertEqual(report.counts.logsTotal, 2)
        XCTAssertEqual(report.counts.logsIncluded, 2)
        XCTAssertEqual(report.counts.favoritesTotal, 2)
        XCTAssertEqual(report.counts.recentPlaysTotal, 1)
        XCTAssertEqual(report.counts.downloadFailuresTotal, 2)
        XCTAssertFalse(report.counts.truncated)

        let object = try jsonObject(data)
        XCTAssertEqual(Set(object.keys), [
            "format", "schemaVersion", "generatedAt", "app", "device", "lastLaunch",
            "settings", "logs", "downloadFailures", "favorites", "recentPlays", "counts"
        ])
        let settings = try XCTUnwrap(object["settings"] as? [String: Any])
        XCTAssertEqual(Set(settings.keys), [
            "appearance", "lyricFont", "recognizeSeconds", "wifiOnlyDownload",
            "backgroundDownload", "iCloudBackup", "lyricsCacheLimit", "playbackCacheLimit",
            "carAutoPlay", "heartbeatOldShare", "playMode"
        ])
        XCTAssertEqual(settings["appearance"] as? String, "dark")
        XCTAssertEqual(settings["lyricFont"] as? String, "large")
        XCTAssertEqual(settings["recognizeSeconds"] as? Int, 15)
        XCTAssertEqual(settings["wifiOnlyDownload"] as? Bool, true)
        XCTAssertEqual(settings["backgroundDownload"] as? Bool, false)
        XCTAssertEqual(settings["iCloudBackup"] as? Bool, false)
        XCTAssertEqual(settings["lyricsCacheLimit"] as? Int, 250)
        XCTAssertEqual(settings["playbackCacheLimit"] as? Int, 75)
        XCTAssertEqual(settings["carAutoPlay"] as? Bool, true)
        XCTAssertEqual(settings["heartbeatOldShare"] as? Double, 0.5)
        XCTAssertEqual(settings["playMode"] as? String, "shuffle")
        let logs = try XCTUnwrap(object["logs"] as? [[String: Any]])
        XCTAssertEqual(Set(try XCTUnwrap(logs.first).keys), ["level", "at", "event"])
        let favorites = try XCTUnwrap(object["favorites"] as? [[String: Any]])
        XCTAssertEqual(Set(try XCTUnwrap(favorites.first).keys),
                       ["title", "artist", "album", "platform", "trackID"])
        let recents = try XCTUnwrap(object["recentPlays"] as? [[String: Any]])
        XCTAssertEqual(Set(try XCTUnwrap(recents.first).keys),
                       ["title", "artist", "album", "platform", "trackID"])
        let counts = try XCTUnwrap(object["counts"] as? [String: Any])
        XCTAssertEqual(Set(counts.keys), [
            "logsTotal", "logsIncluded", "downloadFailuresTotal", "downloadFailuresIncluded",
            "favoritesTotal", "favoritesIncluded", "recentPlaysTotal", "recentPlaysIncluded",
            "truncated"
        ])
    }

    func testTimestampsAreUTCISO8601WithZ() throws {
        let report = try decode(try DiagnosticsExportBuilder.build(makeInput()))
        let pattern = "^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}Z$"
        XCTAssertNotNil(report.generatedAt.range(of: pattern, options: .regularExpression),
                        "generatedAt 应为 UTC ISO8601 带 Z：\(report.generatedAt)")
        XCTAssertEqual(report.generatedAt, fixedISO)
        for entry in report.logs {
            XCTAssertNotNil(entry.at.range(of: pattern, options: .regularExpression),
                            "日志时间应为 UTC ISO8601 带 Z：\(entry.at)")
        }
        XCTAssertEqual(report.logs[0].at, "2026-12-11T14:40:00Z")
        XCTAssertEqual(report.logs[1].at, "2026-12-11T14:40:01Z")
    }

    // MARK: - 确定性 / 格式

    func testDeterministicSameInputSameBytes() throws {
        let first = try DiagnosticsExportBuilder.build(makeInput())
        let second = try DiagnosticsExportBuilder.build(makeInput())
        XCTAssertEqual(first, second, "同输入必须同字节")
        XCTAssertNotNil(String(data: first, encoding: .utf8), "应为合法 UTF-8")

        let logs = (0..<5).map { log($0) }
        let favorites = (0..<3).map { favorite($0) }
        let third = try DiagnosticsExportBuilder.build(makeInput(logs: logs, favorites: favorites))
        let fourth = try DiagnosticsExportBuilder.build(makeInput(logs: logs, favorites: favorites))
        XCTAssertEqual(third, fourth)
    }

    func testOutputIsPrettyPrintedSortedAndKeepsSlashes() throws {
        let input = makeInput(logs: [log(0, event: "car.autoplay:resume a/b")])
        let data = try DiagnosticsExportBuilder.build(input)
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(text.contains("\n"), "应为 prettyPrinted 多行 JSON")
        XCTAssertTrue(text.contains("a/b"), "withoutEscapingSlashes 保留斜杠")
        XCTAssertFalse(text.contains("a\\/b"))
        let appRange = try XCTUnwrap(text.range(of: "\"app\""))
        let countsRange = try XCTUnwrap(text.range(of: "\"counts\""))
        XCTAssertLessThan(appRange.lowerBound, countsRange.lowerBound, "sortedKeys 按字母序")
    }

    // MARK: - 截断与上限

    func testLogsCappedAtPolicyLimitKeepingNewest() throws {
        let limit = ExportPolicies.maxDiagnosticsLogEntries
        let total = limit + 50
        let entries = (0..<total).map { log($0) }
        let report = try decode(try DiagnosticsExportBuilder.build(makeInput(logs: entries)))
        XCTAssertEqual(report.logs.count, limit)
        XCTAssertEqual(report.logs.first?.event, "event-\(total - limit)", "保留最近 N 条")
        XCTAssertEqual(report.logs.last?.event, "event-\(total - 1)")
        XCTAssertEqual(report.counts.logsTotal, total)
        XCTAssertEqual(report.counts.logsIncluded, limit)
        XCTAssertTrue(report.counts.truncated)
    }

    func testEventTruncatedToPolicyLimit() throws {
        let limit = ExportPolicies.maxDiagnosticsEventCharacters
        let long = String(repeating: "长", count: limit + 100)
        let exact = String(repeating: "短", count: limit)
        let report = try decode(try DiagnosticsExportBuilder.build(makeInput(logs: [
            DiagnosticEntry(level: .error, event: long, at: fixedDate),
            DiagnosticEntry(level: .info, event: exact, at: fixedDate)
        ])))
        XCTAssertEqual(report.logs[0].event.count, limit)
        XCTAssertEqual(report.logs[0].event, String(long.prefix(limit)))
        XCTAssertEqual(report.logs[1].event, exact, "刚好等于上限不截断")
        XCTAssertFalse(report.counts.truncated, "单条事件截断不算清单裁剪")
    }

    func testDownloadFailuresIncludeFailedAndFileMissing() throws {
        let data = try DiagnosticsExportBuilder.build(makeInput(downloadFailures: [
            failure(0, kind: .failed), failure(1, kind: .fileMissing)
        ]))
        let report = try decode(data)
        XCTAssertEqual(report.downloadFailures.count, 2)
        XCTAssertEqual(report.downloadFailures[0].kind, .failed)
        XCTAssertEqual(report.downloadFailures[0].failureCode, AppFailureCode.encode(.offline))
        XCTAssertEqual(report.downloadFailures[0].reason, FailureCopy.message(for: .offline))
        XCTAssertEqual(report.downloadFailures[1].kind, .fileMissing)
        XCTAssertEqual(report.downloadFailures[1].failureCode,
                       AppFailureCode.encode(.fileMissing))
        XCTAssertEqual(report.downloadFailures[1].reason, FailureCopy.message(for: .fileMissing))

        let object = try jsonObject(data)
        let failures = try XCTUnwrap(object["downloadFailures"] as? [[String: Any]])
        XCTAssertEqual(failures[0]["kind"] as? String, "failed")
        XCTAssertEqual(failures[1]["kind"] as? String, "fileMissing")
        XCTAssertEqual(Set(try XCTUnwrap(failures.first).keys),
                       ["title", "artist", "kind", "failureCode", "reason"])
    }

    func testDownloadFailuresCappedKeepingNewest() throws {
        let limit = ExportPolicies.maxDiagnosticsFailures
        let total = limit + 5
        let failures = (0..<total).map { failure($0) }
        let report = try decode(try DiagnosticsExportBuilder.build(makeInput(
            downloadFailures: failures)))
        XCTAssertEqual(report.downloadFailures.count, limit)
        XCTAssertEqual(report.downloadFailures.first?.title, "失败歌5", "保留最近 N 条")
        XCTAssertEqual(report.downloadFailures.last?.title, "失败歌\(total - 1)")
        XCTAssertEqual(report.counts.downloadFailuresTotal, total)
        XCTAssertEqual(report.counts.downloadFailuresIncluded, limit)
        XCTAssertTrue(report.counts.truncated)
    }

    func testFavoritesAndRecentPlaysCappedToLibraryLimits() throws {
        let favoriteTotal = LibraryLimits.favorites + 3
        let recentTotal = LibraryLimits.recentPlays + 5
        let report = try decode(try DiagnosticsExportBuilder.build(makeInput(
            favorites: (0..<favoriteTotal).map { favorite($0) },
            recentPlays: (0..<recentTotal).map { recent($0) }
        )))
        XCTAssertEqual(report.favorites.count, LibraryLimits.favorites)
        XCTAssertEqual(report.favorites.first?.title, "收藏歌0")
        XCTAssertEqual(report.favorites.last?.title, "收藏歌\(LibraryLimits.favorites - 1)")
        XCTAssertEqual(report.recentPlays.count, LibraryLimits.recentPlays)
        XCTAssertEqual(report.recentPlays.first?.title, "最近歌0")
        XCTAssertEqual(report.counts.favoritesTotal, favoriteTotal)
        XCTAssertEqual(report.counts.favoritesIncluded, LibraryLimits.favorites)
        XCTAssertEqual(report.counts.recentPlaysTotal, recentTotal)
        XCTAssertEqual(report.counts.recentPlaysIncluded, LibraryLimits.recentPlays)
        XCTAssertTrue(report.counts.truncated)
    }

    func testEmptyListsAreValidReport() throws {
        let data = try DiagnosticsExportBuilder.build(makeInput(
            logs: [], downloadFailures: [], favorites: [], recentPlays: [], lastLaunch: nil))
        let report = try decode(data)
        XCTAssertEqual(report.format, ExportPolicies.diagnosticsFormat)
        XCTAssertEqual(report.schemaVersion, ExportPolicies.diagnosticsSchemaVersion)
        XCTAssertEqual(report.logs, [])
        XCTAssertEqual(report.downloadFailures, [])
        XCTAssertEqual(report.favorites, [])
        XCTAssertEqual(report.recentPlays, [])
        XCTAssertNil(report.lastLaunch)
        XCTAssertEqual(report.counts, DiagnosticsCounts(
            logsTotal: 0, logsIncluded: 0,
            downloadFailuresTotal: 0, downloadFailuresIncluded: 0,
            favoritesTotal: 0, favoritesIncluded: 0,
            recentPlaysTotal: 0, recentPlaysIncluded: 0, truncated: false))
        XCTAssertFalse(report.counts.truncated)
        let object = try jsonObject(data)
        XCTAssertNil(object["lastLaunch"], "无上次启动记录时整个字段省略")
        XCTAssertNotNil(object["format"])
    }

    // MARK: - 超限确定性裁剪

    func testTrimsLogsThenFavoritesThenRecentWhenOverByteLimit() throws {
        let bigTitle = String(repeating: "长", count: 1_500)
        let bigFavorites = (0..<LibraryLimits.favorites).map {
            favorite($0, title: "\($0)-\(bigTitle)")
        }
        let logs = (0..<ExportPolicies.maxDiagnosticsLogEntries).map {
            log($0, event: "log-\($0)")
        }
        let recentPlays = (0..<LibraryLimits.recentPlays).map { recent($0) }
        let data = try DiagnosticsExportBuilder.build(makeInput(
            logs: logs, downloadFailures: [failure(1)],
            favorites: bigFavorites, recentPlays: recentPlays))
        XCTAssertLessThan(data.count, ExportPolicies.maxDiagnosticsBytes,
                          "超限输入必须裁剪到 < 上限")

        let report = try decode(data)
        XCTAssertEqual(report.format, ExportPolicies.diagnosticsFormat)
        XCTAssertTrue(report.counts.truncated)
        XCTAssertEqual(report.counts.favoritesTotal, LibraryLimits.favorites)
        XCTAssertLessThan(report.counts.favoritesIncluded, report.counts.favoritesTotal)
        XCTAssertGreaterThan(report.counts.favoritesIncluded, 0)
        XCTAssertEqual(report.counts.logsTotal, ExportPolicies.maxDiagnosticsLogEntries)
        XCTAssertEqual(report.counts.logsIncluded, 0, "先丢最旧日志：日志在收藏之前被丢光")
        XCTAssertEqual(report.counts.recentPlaysIncluded, LibraryLimits.recentPlays,
                       "收藏裁到上限内后不再动最近播放")
        XCTAssertEqual(report.favorites.first?.title, bigFavorites[0].title,
                       "保留收藏头部（最新）")
        XCTAssertEqual(report.downloadFailures.count, 1)
    }

    func testThrowsWhenStillOverLimitAfterAllTrimming() throws {
        let huge = String(repeating: "超", count: 10_000)
        let failures = (0..<ExportPolicies.maxDiagnosticsFailures).map { _ in
            DiagnosticsDownloadFailure(title: huge, artist: "歌手", kind: .failed,
                                       failureCode: "unknown", reason: "原因")
        }
        let input = makeInput(logs: [], downloadFailures: failures,
                              favorites: [], recentPlays: [])
        do {
            _ = try DiagnosticsExportBuilder.build(input)
            XCTFail("裁剪后仍超限必须抛 diagnostics-too-large")
        } catch let failure {
            XCTAssertEqual(failure, .unknown("diagnostics-too-large"))
        }
    }

    // MARK: - 敏感字段 / 白名单

    func testOutputFieldWhitelistAndNoSensitiveValues() throws {
        let data = try DiagnosticsExportBuilder.build(makeInput())
        let raw = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertFalse(raw.contains("http"))
        XCTAssertFalse(raw.contains("://"))
        XCTAssertFalse(raw.contains("token"))
        XCTAssertFalse(raw.contains("Authorization"))
        XCTAssertFalse(raw.contains("localPath"))
        XCTAssertFalse(raw.contains("streamURL"))
        XCTAssertFalse(raw.contains("sign="))

        let object = try jsonObject(data)
        let allowed: Set<String> = [
            "format", "schemaVersion", "generatedAt", "app", "device", "lastLaunch",
            "settings", "logs", "downloadFailures", "favorites", "recentPlays", "counts",
            "version", "build",
            "modelIdentifier", "modelName", "systemName", "systemVersion",
            "stage", "cleanExit",
            "appearance", "lyricFont", "recognizeSeconds", "wifiOnlyDownload",
            "backgroundDownload", "iCloudBackup", "lyricsCacheLimit", "playbackCacheLimit",
            "carAutoPlay", "heartbeatOldShare", "playMode",
            "level", "at", "event",
            "title", "artist", "album", "platform", "trackID",
            "kind", "failureCode", "reason",
            "logsTotal", "logsIncluded", "downloadFailuresTotal", "downloadFailuresIncluded",
            "favoritesTotal", "favoritesIncluded", "recentPlaysTotal", "recentPlaysIncluded",
            "truncated"
        ]
        let keys = allKeys(in: object)
        XCTAssertTrue(keys.isSubset(of: allowed),
                      "出现白名单外字段：\(keys.subtracting(allowed))")
        XCTAssertEqual(Set(object.keys).count, 12, "顶层字段固定 12 个")
    }
}
