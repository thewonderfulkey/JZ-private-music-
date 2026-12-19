import Foundation
import JZCore

/// 设备摘要（K9）：只含型号标识/型号名/系统名/系统版本；不含用户自定义设备名。
public struct DeviceInfo: Codable, Equatable, Sendable {
    public let modelIdentifier: String
    public let modelName: String
    public let systemName: String
    public let systemVersion: String

    public init(modelIdentifier: String, modelName: String, systemName: String,
                systemVersion: String) {
        self.modelIdentifier = modelIdentifier
        self.modelName = modelName
        self.systemName = systemName
        self.systemVersion = systemVersion
    }
}

/// 设备信息读取端口（`DeviceInfoLive` 实现；测试注入假件）。
public protocol DeviceInfoReading: Sendable {
    func deviceInfo() async -> DeviceInfo
}

/// App 版本/构建号摘要。
public struct DiagnosticsAppInfo: Codable, Equatable, Sendable {
    public let version: String
    public let build: String

    public init(version: String, build: String) {
        self.version = version
        self.build = build
    }
}

/// 设置摘要（K9 的 11 个类型化键；逐键读 `SettingsStore`，不 dump 设置文件，
/// 不含书签/歌词偏移表/缓存本体）。
public struct DiagnosticsSettingsSummary: Codable, Equatable, Sendable {
    public let appearance: String
    public let lyricFont: String
    public let recognizeSeconds: Int
    public let wifiOnlyDownload: Bool
    public let backgroundDownload: Bool
    public let iCloudBackup: Bool
    public let lyricsCacheLimit: Int
    public let playbackCacheLimit: Int
    public let carAutoPlay: Bool
    public let heartbeatOldShare: Double
    public let playMode: String

    public init(appearance: String, lyricFont: String, recognizeSeconds: Int,
                wifiOnlyDownload: Bool, backgroundDownload: Bool, iCloudBackup: Bool,
                lyricsCacheLimit: Int, playbackCacheLimit: Int, carAutoPlay: Bool,
                heartbeatOldShare: Double, playMode: String) {
        self.appearance = appearance
        self.lyricFont = lyricFont
        self.recognizeSeconds = recognizeSeconds
        self.wifiOnlyDownload = wifiOnlyDownload
        self.backgroundDownload = backgroundDownload
        self.iCloudBackup = iCloudBackup
        self.lyricsCacheLimit = lyricsCacheLimit
        self.playbackCacheLimit = playbackCacheLimit
        self.carAutoPlay = carAutoPlay
        self.heartbeatOldShare = heartbeatOldShare
        self.playMode = playMode
    }

    /// 从 `SettingsStore` 逐键类型化读取（默认值/夹取由 `SettingsStore` 与 `SettingsPolicies` 负责）。
    public init(settings: SettingsStore) {
        self.init(
            appearance: settings.string(.appearance),
            lyricFont: settings.string(.lyricFont),
            recognizeSeconds: settings.int(.recognizeSeconds),
            wifiOnlyDownload: settings.bool(.wifiOnlyDownload),
            backgroundDownload: settings.bool(.backgroundDownload),
            iCloudBackup: settings.bool(.iCloudBackup),
            lyricsCacheLimit: settings.int(.lyricsCacheLimit),
            playbackCacheLimit: settings.int(.playbackCacheLimit),
            carAutoPlay: settings.bool(.carAutoPlay),
            heartbeatOldShare: settings.double(.heartbeatOldShare),
            playMode: settings.string(.playMode)
        )
    }
}

/// 一条诊断日志（`at` = UTC ISO8601 字符串，带 Z；`event` 超过
/// `ExportPolicies.maxDiagnosticsEventCharacters` 时截断）。
public struct DiagnosticsLogEntry: Codable, Equatable, Sendable {
    public let level: DiagnosticLevel
    public let at: String
    public let event: String

    public init(level: DiagnosticLevel, at: String, event: String) {
        self.level = level
        self.at = at
        self.event = event
    }
}

/// 下载未解决条目的类别（K9）：失败 / 已完成但文件丢失。
public enum DiagnosticsDownloadFailureKind: String, Codable, Equatable, Sendable {
    case failed
    case fileMissing
}

/// 一条下载未解决记录（失败 + 文件丢失；不含本地路径/直链/签名）。
public struct DiagnosticsDownloadFailure: Codable, Equatable, Sendable {
    public let title: String
    public let artist: String
    public let kind: DiagnosticsDownloadFailureKind
    public let failureCode: String
    public let reason: String

    public init(title: String, artist: String, kind: DiagnosticsDownloadFailureKind,
                failureCode: String, reason: String) {
        self.title = title
        self.artist = artist
        self.kind = kind
        self.failureCode = failureCode
        self.reason = reason
    }
}

/// 收藏摘要条目（紧凑；最多 `LibraryLimits.favorites` 条）。
public struct DiagnosticsFavorite: Codable, Equatable, Sendable {
    public let title: String
    public let artist: String
    public let album: String
    public let platform: String
    public let trackID: String

    public init(title: String, artist: String, album: String, platform: String,
                trackID: String) {
        self.title = title
        self.artist = artist
        self.album = album
        self.platform = platform
        self.trackID = trackID
    }
}

/// 最近播放摘要条目（紧凑；最多 `LibraryLimits.recentPlays` 条）。
public struct DiagnosticsRecentPlay: Codable, Equatable, Sendable {
    public let title: String
    public let artist: String
    public let album: String
    public let platform: String
    public let trackID: String

    public init(title: String, artist: String, album: String, platform: String,
                trackID: String) {
        self.title = title
        self.artist = artist
        self.album = album
        self.platform = platform
        self.trackID = trackID
    }
}

/// 上一次启动摘要（无上次记录时整个字段省略）。
public struct DiagnosticsLaunchInfo: Codable, Equatable, Sendable {
    public let stage: String
    public let cleanExit: Bool

    public init(stage: String, cleanExit: Bool) {
        self.stage = stage
        self.cleanExit = cleanExit
    }
}

/// 各清单的「总数 / 入文件数 / 是否裁剪过」（`truncated` = 任一清单有丢弃）。
public struct DiagnosticsCounts: Codable, Equatable, Sendable {
    public let logsTotal: Int
    public let logsIncluded: Int
    public let downloadFailuresTotal: Int
    public let downloadFailuresIncluded: Int
    public let favoritesTotal: Int
    public let favoritesIncluded: Int
    public let recentPlaysTotal: Int
    public let recentPlaysIncluded: Int
    public let truncated: Bool

    public init(logsTotal: Int, logsIncluded: Int,
                downloadFailuresTotal: Int, downloadFailuresIncluded: Int,
                favoritesTotal: Int, favoritesIncluded: Int,
                recentPlaysTotal: Int, recentPlaysIncluded: Int,
                truncated: Bool) {
        self.logsTotal = logsTotal
        self.logsIncluded = logsIncluded
        self.downloadFailuresTotal = downloadFailuresTotal
        self.downloadFailuresIncluded = downloadFailuresIncluded
        self.favoritesTotal = favoritesTotal
        self.favoritesIncluded = favoritesIncluded
        self.recentPlaysTotal = recentPlaysTotal
        self.recentPlaysIncluded = recentPlaysIncluded
        self.truncated = truncated
    }
}

/// 导出诊断文件的根对象（K9；字段名 camelCase，时间戳为 UTC ISO8601 字符串）。
public struct DiagnosticsReport: Codable, Equatable, Sendable {
    public let format: String
    public let schemaVersion: Int
    public let generatedAt: String
    public let app: DiagnosticsAppInfo
    public let device: DeviceInfo
    public let lastLaunch: DiagnosticsLaunchInfo?
    public let settings: DiagnosticsSettingsSummary
    public let logs: [DiagnosticsLogEntry]
    public let downloadFailures: [DiagnosticsDownloadFailure]
    public let favorites: [DiagnosticsFavorite]
    public let recentPlays: [DiagnosticsRecentPlay]
    public let counts: DiagnosticsCounts

    public init(format: String, schemaVersion: Int, generatedAt: String,
                app: DiagnosticsAppInfo, device: DeviceInfo,
                lastLaunch: DiagnosticsLaunchInfo?,
                settings: DiagnosticsSettingsSummary,
                logs: [DiagnosticsLogEntry],
                downloadFailures: [DiagnosticsDownloadFailure],
                favorites: [DiagnosticsFavorite],
                recentPlays: [DiagnosticsRecentPlay],
                counts: DiagnosticsCounts) {
        self.format = format
        self.schemaVersion = schemaVersion
        self.generatedAt = generatedAt
        self.app = app
        self.device = device
        self.lastLaunch = lastLaunch
        self.settings = settings
        self.logs = logs
        self.downloadFailures = downloadFailures
        self.favorites = favorites
        self.recentPlays = recentPlays
        self.counts = counts
    }
}

/// 一次导出诊断的结果（与 `FavoritesExportResult` 分开，避免收藏/诊断语义混淆）。
public struct DiagnosticsExportResult: Codable, Equatable, Sendable {
    public let fileName: String
    public let path: String
    public let bytes: Int

    public init(fileName: String, path: String, bytes: Int) {
        self.fileName = fileName
        self.path = path
        self.bytes = bytes
    }
}

/// 导出诊断端口（`SettingsModel` 只依赖它；测试注入假件）。
public protocol DiagnosticsExporting: Sendable {
    func exportDiagnostics() async throws(AppFailure) -> DiagnosticsExportResult
}
