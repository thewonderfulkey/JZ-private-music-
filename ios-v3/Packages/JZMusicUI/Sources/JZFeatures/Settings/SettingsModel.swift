import Foundation
import Observation
import JZCore
import JZDomain

@MainActor
@Observable
public final class SettingsModel {
    public private(set) var revision = 0
    public private(set) var lyricsCacheCount = 0
    public private(set) var playbackCacheUsage = MediaCacheUsage(count: 0, bytes: 0)
    public private(set) var dataSearchCount = 0
    public private(set) var dataRecentCount = 0
    public private(set) var dataRecognizeCount = 0
    public private(set) var heartbeatDislikedCount = 0
    public private(set) var backupReadback: Bool?
    public private(set) var appVersion = AppVersion(version: "—", build: "—")
    public private(set) var exportNote: String?
    /// M8-S1：关于页「导出诊断文件」的结果提示与进行中状态（与收藏导出 `exportNote` 分开；K10）。
    public private(set) var diagnosticsExportNote: String?
    public private(set) var isExportingDiagnostics = false
    /// 下载完成通知被系统权限拦下时的提示（`nil` = 无提示，设置页显示静态说明）。
    public private(set) var downloadNotificationNotice: String?

    private let settings: SettingsStore
    private let lyricsCache: any LyricsCachePort
    private let mediaCache: any MediaCacheAdmin
    private let library: any LibraryDataAdmin
    private let exporter: any FavoritesExporting
    private let diagnosticsExporter: any DiagnosticsExporting
    private let appVersionReader: any AppVersionReading
    private let backup: any BackupExclusionPort
    /// 下载完成通知唯一真值源（设置开关 + 系统权限；UI 只经本模型读写，不直接调系统权限）。
    private let downloadNotificationsCenter: DownloadNotificationCenter
    /// M7-S2：心动「不感兴趣」计数只读 + 一键恢复（Feature 不碰信号存储）。
    private let heartbeat: (any HeartbeatAdmin)?

    @ObservationIgnored private var started = false
    @ObservationIgnored private var changeTask: Task<Void, Never>?

    public init(settings: SettingsStore,
                lyricsCache: any LyricsCachePort,
                mediaCache: any MediaCacheAdmin,
                library: any LibraryDataAdmin,
                exporter: any FavoritesExporting,
                diagnosticsExporter: any DiagnosticsExporting,
                appVersion: any AppVersionReading,
                backup: any BackupExclusionPort,
                heartbeat: (any HeartbeatAdmin)? = nil,
                downloadNotifications: DownloadNotificationCenter) {
        self.settings = settings
        self.lyricsCache = lyricsCache
        self.mediaCache = mediaCache
        self.library = library
        self.exporter = exporter
        self.diagnosticsExporter = diagnosticsExporter
        self.appVersionReader = appVersion
        self.backup = backup
        self.downloadNotificationsCenter = downloadNotifications
        self.heartbeat = heartbeat
    }

    public var appearance: AppearanceMode {
        _ = revision
        return AppearanceMode(rawValue: settings.string(.appearance)) ?? .system
    }

    public var lyricFont: LyricFontChoice {
        _ = revision
        return LyricFontChoice(rawValue: settings.string(.lyricFont)) ?? .system
    }

    public var iCloudBackup: Bool {
        _ = revision
        return settings.bool(.iCloudBackup)
    }

    public var wifiOnlyDownload: Bool {
        _ = revision
        return settings.bool(.wifiOnlyDownload)
    }

    public var backgroundDownload: Bool {
        _ = revision
        return settings.bool(.backgroundDownload)
    }

    public var downloadNotifications: Bool {
        _ = revision
        return settings.bool(.downloadNotifications)
    }

    public var carAutoPlay: Bool {
        _ = revision
        return settings.bool(.carAutoPlay)
    }

    public var recognizeSeconds: Int {
        _ = revision
        return settings.int(.recognizeSeconds)
    }

    public var heartbeatOldShare: Double {
        _ = revision
        return settings.double(.heartbeatOldShare)
    }

    public var heartbeatFamiliarityText: String {
        SettingsPolicies.familiarityText(oldShare: heartbeatOldShare)
    }

    public var lyricsCacheLimit: Int {
        _ = revision
        return settings.int(.lyricsCacheLimit)
    }

    public var playbackCacheLimit: Int {
        _ = revision
        return settings.int(.playbackCacheLimit)
    }

    public func start() async {
        guard !started else { return }
        started = true
        let stream = settings.changes()
        changeTask = Task { [weak self] in
            for await change in stream {
                guard !Task.isCancelled else { return }
                self?.apply(change)
            }
        }
        let expectedExcluded = !settings.bool(.iCloudBackup)
        let currentExcluded = await backup.readExcludedFromBackup()
        if currentExcluded != expectedExcluded {
            _ = await backup.applyExcludedFromBackup(expectedExcluded)
        }
        // 启动对账：设置为开但系统通知权限已被撤下 → 关掉开关并提示去系统设置（不请求权限）。
        if await downloadNotificationsCenter.reconcile() {
            downloadNotificationNotice = DownloadNotificationCopy.permissionDenied
        }
        await refresh()
    }

    public func refresh() async {
        lyricsCacheCount = await lyricsCache.count()
        playbackCacheUsage = await mediaCache.usage()
        dataSearchCount = await library.searchHistoryCount()
        dataRecentCount = await library.recentPlayCount()
        dataRecognizeCount = await library.recognizeHistoryCount()
        heartbeatDislikedCount = await heartbeat?.dislikedCount() ?? 0
        appVersion = await appVersionReader.appVersion()
        backupReadback = await backup.readExcludedFromBackup()
        revision += 1
    }

    public func setAppearance(_ value: AppearanceMode) {
        settings.set(.appearance, .string(value.rawValue))
        revision += 1
    }

    public func setLyricFont(_ value: LyricFontChoice) {
        settings.set(.lyricFont, .string(value.rawValue))
        revision += 1
    }

    public func setICloudBackup(_ enabled: Bool) async {
        settings.set(.iCloudBackup, .bool(enabled))
        revision += 1
        _ = await backup.applyExcludedFromBackup(!enabled)
        backupReadback = await backup.readExcludedFromBackup()
    }

    public func setWifiOnlyDownload(_ enabled: Bool) {
        settings.set(.wifiOnlyDownload, .bool(enabled))
        revision += 1
    }

    public func setBackgroundDownload(_ enabled: Bool) {
        settings.set(.backgroundDownload, .bool(enabled))
        revision += 1
    }

    /// 设置页「下载完成通知」开关：开 → 需要时请求一次系统权限；被拒保持关并给提示；关 → 只停发通知。
    public func setDownloadNotifications(_ enabled: Bool) async {
        switch await downloadNotificationsCenter.setEnabled(enabled) {
        case .enabled, .disabled:
            downloadNotificationNotice = nil
        case .denied:
            downloadNotificationNotice = DownloadNotificationCopy.permissionDenied
        }
        revision += 1
    }

    public func setCarAutoPlay(_ enabled: Bool) {
        settings.set(.carAutoPlay, .bool(enabled))
        revision += 1
    }

    public func setRecognizeSeconds(_ seconds: Int) {
        settings.set(.recognizeSeconds, .int(seconds))
        revision += 1
    }

    public func setHeartbeatOldShare(_ share: Double) {
        settings.set(.heartbeatOldShare, .double(share))
        revision += 1
    }

    /// 一键恢复被减少推荐的歌：走引擎唯一入口，随后重读计数（按钮 disabled 由 count==0 决定）。
    public func restoreHeartbeatDislikes() async {
        guard let heartbeat else { return }
        await heartbeat.restoreNotInterested()
        heartbeatDislikedCount = await heartbeat.dislikedCount()
        revision += 1
    }

    public func setLyricsCacheLimit(_ limit: Int) {
        settings.set(.lyricsCacheLimit, .int(limit))
        revision += 1
    }

    public func setPlaybackCacheLimit(_ limit: Int) {
        settings.set(.playbackCacheLimit, .int(limit))
        revision += 1
    }

    public func clearLyricsCache() async {
        await lyricsCache.clear()
        lyricsCacheCount = await lyricsCache.count()
        revision += 1
    }

    public func clearPlaybackCache() async {
        await mediaCache.clear()
        playbackCacheUsage = await mediaCache.usage()
        revision += 1
    }

    public func clearSearchHistory() async {
        await library.clearSearchHistory()
        dataSearchCount = await library.searchHistoryCount()
        revision += 1
    }

    public func clearRecentPlays() async {
        await library.clearRecentPlays()
        dataRecentCount = await library.recentPlayCount()
        revision += 1
    }

    public func clearRecognizeHistory() async {
        await library.clearRecognizeHistory()
        dataRecognizeCount = await library.recognizeHistoryCount()
        revision += 1
    }

    public func exportFavorites() async {
        do {
            let result = try await exporter.exportFavorites()
            exportNote = FailureCopy.exportFavoritesDone(result.fileName)
        } catch {
            let failure = error as? AppFailure
            exportNote = failure == .fileMissing
                ? FailureCopy.exportFavoritesEmpty
                : FailureCopy.exportFavoritesFailed
        }
    }

    /// M8-S1：关于页「导出诊断文件」（FR-MULTI-004 / FR-DATA-007）。
    /// 文件读写与诊断事件都在 `DiagnosticsExporting` 实现里；这里只维护进行中状态与结果提示，
    /// 失败统一映射成 `FailureCopy.exportDiagnosticsFailed`（不把内部错误码暴露给用户）。
    public func exportDiagnostics() async {
        guard !isExportingDiagnostics else { return }
        isExportingDiagnostics = true
        defer { isExportingDiagnostics = false }
        do {
            let result = try await diagnosticsExporter.exportDiagnostics()
            diagnosticsExportNote = FailureCopy.exportDiagnosticsDone(result.fileName)
        } catch {
            diagnosticsExportNote = FailureCopy.exportDiagnosticsFailed
        }
    }

    private func apply(_ change: SettingsChange) {
        revision += 1
    }
}
