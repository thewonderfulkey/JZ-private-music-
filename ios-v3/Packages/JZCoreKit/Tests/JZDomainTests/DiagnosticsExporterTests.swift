import Foundation
import XCTest
import JZCore
@testable import JZDomain

private let exporterFixedDate = Date(timeIntervalSince1970: 1_797_000_000)
private let exporterDeviceInfo = DeviceInfo(modelIdentifier: "iPhone15,2", modelName: "iPhone",
                                            systemName: "iOS", systemVersion: "18.1")

private actor ExporterMemoryFiles: FileStore {
    private var storage: [String: Data] = [:]
    private var failingWrites: [String: AppFailure] = [:]
    private var writtenPaths: [String] = []
    private var readPaths: [String] = []

    func read(at path: String) async throws(AppFailure) -> Data {
        readPaths.append(path)
        guard let data = storage[path] else { throw AppFailure.fileMissing }
        return data
    }

    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure) {
        if let failure = failingWrites[path] { throw failure }
        storage[path] = data
        writtenPaths.append(path)
    }

    func remove(at path: String) async throws(AppFailure) {
        guard storage.removeValue(forKey: path) != nil else { throw AppFailure.fileMissing }
    }

    func put(_ data: Data, at path: String) { storage[path] = data }
    func raw(at path: String) -> Data? { storage[path] }
    func failWrite(at path: String, with failure: AppFailure) { failingWrites[path] = failure }
    func successfulWrites() -> [String] { writtenPaths }
    func reads() -> [String] { readPaths }
}

private actor ExporterFakeDiagnostics: DiagnosticsReading {
    private let entries: [DiagnosticEntry]
    private(set) var recentCalls = 0
    private(set) var lastLimit: Int?

    init(entries: [DiagnosticEntry]) { self.entries = entries }

    func recentEntries(limit: Int) async -> [DiagnosticEntry] {
        recentCalls += 1
        lastLimit = limit
        return Array(entries.suffix(limit))
    }
}

private struct ExporterFakeVersion: AppVersionReading {
    let version: String
    let build: String
    func appVersion() async -> AppVersion { AppVersion(version: version, build: build) }
}

private struct ExporterFakeDevice: DeviceInfoReading {
    let info: DeviceInfo
    func deviceInfo() async -> DeviceInfo { info }
}

private struct ExporterFakeLaunch: LaunchStateReading {
    let state: LaunchState?
    func lastLaunch() async -> LaunchState? { state }
}

private actor ExporterSourceBox {
    private(set) var favoritesCalls = 0
    private(set) var recentCalls = 0
    private(set) var downloadCalls = 0

    func hitFavorites() { favoritesCalls += 1 }
    func hitRecents() { recentCalls += 1 }
    func hitDownloads() { downloadCalls += 1 }
}

final class DiagnosticsExporterTests: XCTestCase {
    // MARK: - 夹具

    private func expectedSummary() -> DiagnosticsSettingsSummary {
        DiagnosticsSettingsSummary(appearance: "dark", lyricFont: "extraLarge",
                                   recognizeSeconds: 20, wifiOnlyDownload: false,
                                   backgroundDownload: true, iCloudBackup: true,
                                   lyricsCacheLimit: 300, playbackCacheLimit: 100,
                                   carAutoPlay: false, heartbeatOldShare: 0.25,
                                   playMode: "shuffle")
    }

    /// 经 `SettingsStore` 类型化设置（非默认值）；用独立内存盘，避免污染 exporter 的 FileStore。
    private func makeSettings() -> SettingsStore {
        let settings = SettingsStore(files: MemoryDownloadFileStore())
        settings.set(.appearance, .string("dark"))
        settings.set(.lyricFont, .string("extraLarge"))
        settings.set(.recognizeSeconds, .int(20))
        settings.set(.wifiOnlyDownload, .bool(false))
        settings.set(.backgroundDownload, .bool(true))
        settings.set(.iCloudBackup, .bool(true))
        settings.set(.lyricsCacheLimit, .int(300))
        settings.set(.playbackCacheLimit, .int(100))
        settings.set(.carAutoPlay, .bool(false))
        settings.set(.heartbeatOldShare, .double(0.25))
        settings.set(.playMode, .string("shuffle"))
        return settings
    }

    private func exportTrack(_ index: Int, platform: MusicPlatform = .qq,
                             title: String? = nil) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: platform.rawValue, raw: "export-\(index)"),
                       title: title ?? "导出歌\(index)", artists: ["歌手\(index)"],
                       album: "专辑\(index)", duration: 210, coverURL: nil, platform: platform)
    }

    /// 未解决清单来源：失败 + 文件丢失（含「缺文件且带失败值」要归 failed）；正常完成/进行中不出现。
    private func sampleItems() -> [DownloadItem] {
        [
            DownloadItem(track: exportTrack(1, title: "失败歌1"), requestedQuality: .standard,
                         status: .failed, failure: .offline, createdAt: exporterFixedDate),
            DownloadItem(track: exportTrack(2, title: "丢文件歌2"), requestedQuality: .standard,
                         status: .completed, createdAt: exporterFixedDate, fileMissing: true),
            DownloadItem(track: exportTrack(3, title: "缺文件带失败3"), requestedQuality: .standard,
                         status: .completed, failure: .offline, createdAt: exporterFixedDate,
                         fileMissing: true),
            DownloadItem(track: exportTrack(4, title: "正常完成4"), requestedQuality: .standard,
                         status: .completed, createdAt: exporterFixedDate),
            DownloadItem(track: exportTrack(5, title: "进行中5"), requestedQuality: .standard,
                         status: .downloading, createdAt: exporterFixedDate),
            DownloadItem(track: exportTrack(6, title: "校验失败6"), requestedQuality: .standard,
                         status: .failed, failure: .verifyFailed, createdAt: exporterFixedDate)
        ]
    }

    private func expectedFailures() -> [DiagnosticsDownloadFailure] {
        [
            DiagnosticsDownloadFailure(title: "失败歌1", artist: "歌手1", kind: .failed,
                                       failureCode: AppFailureCode.encode(.offline),
                                       reason: FailureCopy.message(for: .offline)),
            DiagnosticsDownloadFailure(title: "丢文件歌2", artist: "歌手2", kind: .fileMissing,
                                       failureCode: AppFailureCode.encode(.fileMissing),
                                       reason: FailureCopy.message(for: .fileMissing)),
            DiagnosticsDownloadFailure(title: "缺文件带失败3", artist: "歌手3", kind: .failed,
                                       failureCode: AppFailureCode.encode(.offline),
                                       reason: FailureCopy.message(for: .offline)),
            DiagnosticsDownloadFailure(title: "校验失败6", artist: "歌手6", kind: .failed,
                                       failureCode: AppFailureCode.encode(.verifyFailed),
                                       reason: FailureCopy.message(for: .verifyFailed))
        ]
    }

    private func expectedFavorites(_ entries: [FavoriteEntry]) -> [DiagnosticsFavorite] {
        entries.map { entry in
            DiagnosticsFavorite(title: entry.track.title, artist: entry.track.artistLine,
                                album: entry.track.album,
                                platform: entry.track.platform.rawValue,
                                trackID: entry.track.id.key)
        }
    }

    private func expectedRecentPlays(_ tracks: [DisplayedTrack]) -> [DiagnosticsRecentPlay] {
        tracks.map { track in
            DiagnosticsRecentPlay(title: track.title, artist: track.artistLine,
                                  album: track.album, platform: track.platform.rawValue,
                                  trackID: track.id.key)
        }
    }

    private func makeExporter(
        files: ExporterMemoryFiles,
        diagnostics: ExporterFakeDiagnostics,
        events: FakeDiagnostics = FakeDiagnostics(),
        items: [DownloadItem] = [],
        favoriteEntries: [FavoriteEntry] = [],
        playTracks: [DisplayedTrack] = [],
        launch: LaunchState? = LaunchState(stage: "ready", cleanExit: false, updatedAt: nil),
        clock: @escaping @Sendable () -> Date = { exporterFixedDate }
    ) -> (DiagnosticsExporter, ExporterSourceBox) {
        let box = ExporterSourceBox()
        let exporter = DiagnosticsExporter(
            files: files,
            diagnostics: diagnostics,
            version: ExporterFakeVersion(version: "2.5.0", build: "1"),
            device: ExporterFakeDevice(info: exporterDeviceInfo),
            settings: makeSettings(),
            launchState: ExporterFakeLaunch(state: launch),
            favorites: { await box.hitFavorites(); return favoriteEntries },
            recentPlays: { await box.hitRecents(); return playTracks },
            downloadItems: { await box.hitDownloads(); return items },
            events: events,
            clock: clock
        )
        return (exporter, box)
    }

    // MARK: - 导出主路径

    func testExportWritesPolicyPathWithBuilderBytesAndMappedFields() async throws {
        let files = ExporterMemoryFiles()
        let entries = [
            DiagnosticEntry(level: .info, event: "app.launch", at: exporterFixedDate),
            DiagnosticEntry(level: .warning, event: "download.failed",
                            at: exporterFixedDate.addingTimeInterval(1))
        ]
        let favoriteTracks = [exportTrack(7, platform: .qq), exportTrack(8, platform: .netease)]
        let favoriteEntries = favoriteTracks.map {
            FavoriteEntry(track: $0, addedAt: exporterFixedDate)
        }
        let playTracks = [exportTrack(9, platform: .kuwo)]
        let items = sampleItems()
        let diagnostics = ExporterFakeDiagnostics(entries: entries)
        let events = FakeDiagnostics()
        let launch = LaunchState(stage: "ready", cleanExit: false, updatedAt: exporterFixedDate)
        let (exporter, box) = makeExporter(
            files: files, diagnostics: diagnostics, events: events, items: items,
            favoriteEntries: favoriteEntries, playTracks: playTracks, launch: launch)

        let result = try await exporter.exportDiagnostics()

        let expectedFileName = ExportPolicies.diagnosticsFileName(at: exporterFixedDate)
        let expectedPath = ExportPolicies.directory + "/" + expectedFileName
        XCTAssertEqual(result.fileName, expectedFileName)
        XCTAssertEqual(result.path, expectedPath)
        let written = await files.raw(at: expectedPath)
        let data = try XCTUnwrap(written)
        XCTAssertEqual(result.bytes, data.count)

        // 字节必须与纯 builder 对同一输入的结果逐字节一致（映射/截断/格式化都在 builder）。
        let expectedInput = DiagnosticsExportInput(
            generatedAt: exporterFixedDate,
            app: DiagnosticsAppInfo(version: "2.5.0", build: "1"),
            device: exporterDeviceInfo,
            lastLaunch: launch,
            settings: expectedSummary(),
            logs: entries,
            downloadFailures: expectedFailures(),
            favorites: expectedFavorites(favoriteEntries),
            recentPlays: expectedRecentPlays(playTracks)
        )
        let expectedData = try DiagnosticsExportBuilder.build(expectedInput)
        XCTAssertEqual(data, expectedData, "导出字节必须与纯 builder 一致")

        let report = try JSONDecoder().decode(DiagnosticsReport.self, from: data)
        XCTAssertEqual(report.settings, expectedSummary(), "设置摘要走类型化读取")
        XCTAssertEqual(report.lastLaunch, DiagnosticsLaunchInfo(stage: "ready", cleanExit: false))
        XCTAssertEqual(report.downloadFailures, expectedFailures())
        XCTAssertEqual(report.favorites, expectedFavorites(favoriteEntries))
        XCTAssertEqual(report.recentPlays, expectedRecentPlays(playTracks))
        XCTAssertEqual(report.logs.count, 2)
        XCTAssertEqual(report.counts.logsTotal, 2)
        XCTAssertEqual(report.counts.downloadFailuresTotal, 4)
        XCTAssertEqual(report.counts.favoritesTotal, 2)
        XCTAssertEqual(report.counts.recentPlaysTotal, 1)

        // 诊断只读一次，limit 取策略常量；三类来源各读一次；只写诊断路径；成功事件带字节数。
        let recentCalls = await diagnostics.recentCalls
        XCTAssertEqual(recentCalls, 1, "导出诊断只读一次诊断缓冲")
        let lastLimit = await diagnostics.lastLimit
        XCTAssertEqual(lastLimit, ExportPolicies.maxDiagnosticsLogEntries)
        let favoriteCalls = await box.favoritesCalls
        let recentSourceCalls = await box.recentCalls
        let downloadCalls = await box.downloadCalls
        XCTAssertEqual(favoriteCalls, 1)
        XCTAssertEqual(recentSourceCalls, 1)
        XCTAssertEqual(downloadCalls, 1)
        let writes = await files.successfulWrites()
        XCTAssertEqual(writes, [expectedPath], "只写诊断文件")
        XCTAssertEqual(events.recorded, ["diagnostics.export:ok:\(data.count)"])
    }

    func testExportPathUsesDiagnosticsDirectoryAndPrefix() async throws {
        let files = ExporterMemoryFiles()
        let diagnostics = ExporterFakeDiagnostics(entries: [])
        let (exporter, _) = makeExporter(files: files, diagnostics: diagnostics)

        let result = try await exporter.exportDiagnostics()

        XCTAssertEqual(result.fileName, ExportPolicies.diagnosticsFileName(at: exporterFixedDate))
        XCTAssertTrue(result.fileName.hasPrefix(ExportPolicies.diagnosticsPrefix))
        XCTAssertTrue(result.fileName.hasSuffix("Z." + ExportPolicies.fileExtension))
        XCTAssertEqual(result.path, ExportPolicies.directory + "/" + result.fileName)
        XCTAssertNotEqual(ExportPolicies.diagnosticsPrefix, ExportPolicies.favoritesPrefix)
        XCTAssertFalse(result.fileName.hasPrefix(ExportPolicies.favoritesPrefix))
        let writes = await files.successfulWrites()
        XCTAssertEqual(writes, [result.path])
    }

    // MARK: - 空清单

    func testEmptyLogsAndSourcesExportValidReport() async throws {
        let files = ExporterMemoryFiles()
        let diagnostics = ExporterFakeDiagnostics(entries: [])
        let events = FakeDiagnostics()
        let (exporter, _) = makeExporter(files: files, diagnostics: diagnostics,
                                         events: events, launch: nil)

        let result = try await exporter.exportDiagnostics()

        let written = await files.raw(at: result.path)
        let data = try XCTUnwrap(written)
        let report = try JSONDecoder().decode(DiagnosticsReport.self, from: data)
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
        XCTAssertEqual(events.recorded, ["diagnostics.export:ok:\(data.count)"])
        let lastLimit = await diagnostics.lastLimit
        XCTAssertEqual(lastLimit, ExportPolicies.maxDiagnosticsLogEntries,
                       "空日志也要调一次读取（limit 由策略给）")
    }

    // MARK: - 隔离：不读收藏源 / 不覆盖旧文件 / 不写别处

    func testDoesNotTouchFavoritesSourceOrOverwriteExistingDiagnostics() async throws {
        let files = ExporterMemoryFiles()
        let favoritesSource = "Library/Favorites.json"
        let oldDiagnosticsPath = ExportPolicies.directory + "/"
            + ExportPolicies.diagnosticsFileName(at: exporterFixedDate.addingTimeInterval(-60))
        let sourceBytes = Data("{\"favorites\":true}".utf8)
        let oldBytes = Data("{\"old\":true}".utf8)
        await files.put(sourceBytes, at: favoritesSource)
        await files.put(oldBytes, at: oldDiagnosticsPath)
        let diagnostics = ExporterFakeDiagnostics(entries: [
            DiagnosticEntry(level: .info, event: "app.launch", at: exporterFixedDate)
        ])
        let favoriteEntries = [FavoriteEntry(track: exportTrack(1), addedAt: exporterFixedDate)]
        let (exporter, _) = makeExporter(files: files, diagnostics: diagnostics,
                                         favoriteEntries: favoriteEntries)

        let result = try await exporter.exportDiagnostics()

        let sourceAfter = await files.raw(at: favoritesSource)
        XCTAssertEqual(sourceAfter, sourceBytes, "收藏源文件必须原样不动")
        let oldAfter = await files.raw(at: oldDiagnosticsPath)
        XCTAssertEqual(oldAfter, oldBytes, "旧诊断文件不被覆盖")
        let reads = await files.reads()
        XCTAssertEqual(reads, [], "exporter 不从 FileStore 读任何文件（收藏/最近走注入闭包）")
        let writes = await files.successfulWrites()
        XCTAssertEqual(writes, [result.path], "只新增本次诊断文件")
        XCTAssertNotEqual(result.path, oldDiagnosticsPath)
        XCTAssertEqual(result.path, ExportPolicies.directory + "/" + result.fileName)

        let written = await files.raw(at: result.path)
        let data = try XCTUnwrap(written)
        let report = try JSONDecoder().decode(DiagnosticsReport.self, from: data)
        XCTAssertEqual(report.favorites.count, 1, "收藏摘要来自注入闭包，不来自收藏源文件")
        XCTAssertEqual(report.favorites.first?.trackID, "qq_export-1")
    }

    // MARK: - 失败路径

    func testWriteFailuresPropagateUnchangedAndRecordFailureEvent() async throws {
        let target = ExportPolicies.directory + "/"
            + ExportPolicies.diagnosticsFileName(at: exporterFixedDate)
        for failure in [AppFailure.diskFull, AppFailure.permissionDenied(.files)] {
            let files = ExporterMemoryFiles()
            await files.failWrite(at: target, with: failure)
            let diagnostics = ExporterFakeDiagnostics(entries: [])
            let events = FakeDiagnostics()
            let (exporter, _) = makeExporter(files: files, diagnostics: diagnostics,
                                             events: events)

            do {
                _ = try await exporter.exportDiagnostics()
                XCTFail("写失败必须上抛，实际未抛 \(failure)")
            } catch let thrown {
                XCTAssertEqual(thrown, failure, "写失败原样上抛")
            }
            let written = await files.raw(at: target)
            XCTAssertNil(written, "写失败不留半截文件")
            let writes = await files.successfulWrites()
            XCTAssertEqual(writes, [])
            let reads = await diagnostics.recentCalls
            XCTAssertEqual(reads, 1)
            XCTAssertEqual(events.recorded,
                           ["diagnostics.export:failed:\(AppFailureCode.encode(failure))"])
        }
    }

    func testTooLargeExportPropagatesAndRecordsFailureToken() async throws {
        let files = ExporterMemoryFiles()
        let diagnostics = ExporterFakeDiagnostics(entries: [])
        let events = FakeDiagnostics()
        let huge = String(repeating: "超", count: 10_000)
        let items = (0..<ExportPolicies.maxDiagnosticsFailures).map { index in
            DownloadItem(track: exportTrack(index, title: huge), requestedQuality: .standard,
                         status: .failed, failure: .offline, createdAt: exporterFixedDate)
        }
        let (exporter, _) = makeExporter(files: files, diagnostics: diagnostics,
                                         events: events, items: items, launch: nil)

        do {
            _ = try await exporter.exportDiagnostics()
            XCTFail("裁剪后仍超限必须上抛")
        } catch let failure {
            XCTAssertEqual(failure, .unknown("diagnostics-too-large"))
        }
        let writes = await files.successfulWrites()
        XCTAssertTrue(writes.isEmpty, "超限失败不落盘")
        let reads = await diagnostics.recentCalls
        XCTAssertEqual(reads, 1)
        XCTAssertEqual(events.recorded,
                       ["diagnostics.export:failed:unknown.diagnostics-too-large"])
    }

    // MARK: - 默认时钟

    func testDefaultClockUsesPolicyFileName() async throws {
        let files = ExporterMemoryFiles()
        let exporter = DiagnosticsExporter(
            files: files,
            diagnostics: ExporterFakeDiagnostics(entries: []),
            version: ExporterFakeVersion(version: "2.5.0", build: "1"),
            device: ExporterFakeDevice(info: exporterDeviceInfo),
            settings: makeSettings(),
            launchState: ExporterFakeLaunch(state: nil),
            favorites: { [] },
            recentPlays: { [] },
            downloadItems: { [] }
        )

        let result = try await exporter.exportDiagnostics()

        XCTAssertTrue(result.fileName.hasPrefix(ExportPolicies.diagnosticsPrefix))
        XCTAssertTrue(result.fileName.hasSuffix("Z." + ExportPolicies.fileExtension))
        XCTAssertEqual(result.path, ExportPolicies.directory + "/" + result.fileName)
        let written = await files.raw(at: result.path)
        XCTAssertNotNil(written)
    }
}
