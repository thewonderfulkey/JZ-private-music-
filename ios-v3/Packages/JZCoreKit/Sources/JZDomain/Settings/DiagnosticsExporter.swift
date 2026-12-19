import Foundation
import JZCore

/// 一键导出诊断（FR-MULTI-004 / FR-DATA-007；K9）：
/// 读诊断/版本/设备/设置/启动/收藏/最近播放/下载 → 纯 builder 编码 →
/// 原子写到 `ExportPolicies.directory` 下的 `diagnostics-<UTC>.json`。
///
/// 口径：
/// - 诊断读点只有本文件这一行（同行 `diagnostics-read-ok`）；导出只写文件，不进任何业务分支；
/// - 不读收藏源文件、不写数据目录、不与收藏导出混用前缀；失败原样上抛并记一条诊断；
/// - 写失败/裁剪后仍超限都上抛 `AppFailure`，不吞错。
public struct DiagnosticsExporter: DiagnosticsExporting {
    private let files: any FileStore
    private let diagnostics: any DiagnosticsReading
    private let version: any AppVersionReading
    private let device: any DeviceInfoReading
    private let settings: SettingsStore
    private let launchState: any LaunchStateReading
    private let favorites: @Sendable () async -> [FavoriteEntry]
    private let recentPlays: @Sendable () async -> [DisplayedTrack]
    private let downloadItems: @Sendable () async -> [DownloadItem]
    private let events: (any DiagnosticsPort)?
    private let clock: @Sendable () -> Date

    public init(files: any FileStore,
                diagnostics: any DiagnosticsReading,
                version: any AppVersionReading,
                device: any DeviceInfoReading,
                settings: SettingsStore,
                launchState: any LaunchStateReading,
                favorites: @escaping @Sendable () async -> [FavoriteEntry],
                recentPlays: @escaping @Sendable () async -> [DisplayedTrack],
                downloadItems: @escaping @Sendable () async -> [DownloadItem],
                events: (any DiagnosticsPort)? = nil,
                clock: @escaping @Sendable () -> Date = { Date() }) {
        self.files = files
        self.diagnostics = diagnostics
        self.version = version
        self.device = device
        self.settings = settings
        self.launchState = launchState
        self.favorites = favorites
        self.recentPlays = recentPlays
        self.downloadItems = downloadItems
        self.events = events
        self.clock = clock
    }

    public func exportDiagnostics() async throws(AppFailure) -> DiagnosticsExportResult {
        let entries = await diagnostics.recentEntries(limit: ExportPolicies.maxDiagnosticsLogEntries) // diagnostics-read-ok 导出诊断只写入文件，不进任何业务分支
        let now = clock()
        let fileName = ExportPolicies.diagnosticsFileName(at: now)
        let path = ExportPolicies.directory + "/" + fileName
        do {
            let input = await makeInput(now: now, entries: entries)
            let data = try DiagnosticsExportBuilder.build(input)
            try await files.writeAtomically(data, to: path)
            events?.record("diagnostics.export:ok:\(data.count)", level: .info)
            return DiagnosticsExportResult(fileName: fileName, path: path, bytes: data.count)
        } catch {
            events?.record("diagnostics.export:failed:\(AppFailureCode.encode(error))",
                           level: .error)
            throw error
        }
    }

    // MARK: - 输入装配（只读，不写文件）

    private func makeInput(now: Date, entries: [DiagnosticEntry]) async -> DiagnosticsExportInput {
        let appVersion = await version.appVersion()
        let deviceInfo = await device.deviceInfo()
        let launch = await launchState.lastLaunch()
        let items = await downloadItems()
        let favoriteEntries = await favorites()
        let plays = await recentPlays()
        return DiagnosticsExportInput(
            generatedAt: now,
            app: DiagnosticsAppInfo(version: appVersion.version, build: appVersion.build),
            device: deviceInfo,
            lastLaunch: launch,
            settings: DiagnosticsSettingsSummary(settings: settings),
            logs: entries,
            downloadFailures: Self.downloadFailures(from: items),
            favorites: favoriteEntries.map { entry in
                DiagnosticsFavorite(title: entry.track.title,
                                    artist: entry.track.artistLine,
                                    album: entry.track.album,
                                    platform: entry.track.platform.rawValue,
                                    trackID: entry.track.id.key)
            },
            recentPlays: plays.map { track in
                DiagnosticsRecentPlay(title: track.title,
                                      artist: track.artistLine,
                                      album: track.album,
                                      platform: track.platform.rawValue,
                                      trackID: track.id.key)
            }
        )
    }

    /// 未解决清单 = 失败 + 已完成但文件丢失（`DownloadListQuery.unresolved` 唯一口径）。
    /// `kind`：已完成且缺文件（且没有别的失败值）→ `fileMissing`，其余 → `failed`。
    static func downloadFailures(from items: [DownloadItem]) -> [DiagnosticsDownloadFailure] {
        DownloadListQuery.unresolved(items).map { item in
            let failure = item.failure ?? .fileMissing
            let isFileMissing = item.needsRedownload && item.failure == nil
            return DiagnosticsDownloadFailure(
                title: item.track.title,
                artist: item.track.artistLine,
                kind: isFileMissing ? .fileMissing : .failed,
                failureCode: AppFailureCode.encode(failure),
                reason: FailureCopy.message(for: failure)
            )
        }
    }
}
