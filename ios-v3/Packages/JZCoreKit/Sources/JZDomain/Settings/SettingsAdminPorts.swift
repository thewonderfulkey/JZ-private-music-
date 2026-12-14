import Foundation
import JZCore

public struct MediaCacheUsage: Equatable, Sendable {
    public let count: Int
    public let bytes: Int64

    public init(count: Int, bytes: Int64) {
        self.count = count
        self.bytes = bytes
    }
}

public protocol MediaCacheAdmin: Sendable {
    func usage() async -> MediaCacheUsage
    func clear() async
}

public protocol LibraryDataAdmin: Sendable {
    func searchHistoryCount() async -> Int
    func recentPlayCount() async -> Int
    func recognizeHistoryCount() async -> Int
    func clearSearchHistory() async
    func clearRecentPlays() async
    func clearRecognizeHistory() async
}

public struct DiagnosticEntry: Equatable, Sendable {
    public let level: DiagnosticLevel
    public let event: String
    public let at: Date

    public init(level: DiagnosticLevel, event: String, at: Date) {
        self.level = level
        self.event = event
        self.at = at
    }
}

public protocol DiagnosticsReading: Sendable {
    func recentEntries(limit: Int) async -> [DiagnosticEntry]
}

public struct AppVersion: Equatable, Sendable {
    public let version: String
    public let build: String

    public init(version: String, build: String) {
        self.version = version
        self.build = build
    }

    public var display: String {
        "\(version) (\(build))"
    }
}

public protocol AppVersionReading: Sendable {
    func appVersion() async -> AppVersion
}

public protocol ClipboardWriting: Sendable {
    func write(_ text: String) async
}

public struct BackupExclusionStatus: Equatable, Sendable {
    public let excluded: Bool
    public let applied: Int
    public let failed: Int

    public init(excluded: Bool, applied: Int, failed: Int) {
        self.excluded = excluded
        self.applied = applied
        self.failed = failed
    }
}

public protocol BackupExclusionPort: Sendable {
    func applyExcludedFromBackup(_ excluded: Bool) async -> BackupExclusionStatus
    func readExcludedFromBackup() async -> Bool?
}

public struct FavoritesExportResult: Equatable, Sendable {
    public let fileName: String
    public let path: String
    public let bytes: Int

    public init(fileName: String, path: String, bytes: Int) {
        self.fileName = fileName
        self.path = path
        self.bytes = bytes
    }
}

public protocol FavoritesExporting: Sendable {
    func exportFavorites() async throws(AppFailure) -> FavoritesExportResult
}
