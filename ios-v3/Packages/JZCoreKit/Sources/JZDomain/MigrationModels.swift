import Foundation
import JZCore

public enum MigrationPaths {
    public static let marker = "Data/Migration.json"
    public static let settings = "Data/Settings.json"

    public static func newFile(for category: DataCategory) -> String? {
        switch category {
        case .favorites: return "Data/Favorites.json"
        case .recentPlays: return "Data/RecentPlays.json"
        case .searchHistory: return "Data/SearchHistory.json"
        case .recognizeHistory: return "Data/RecognizeHistory.json"
        case .importedPlaylists: return "Data/ImportedPlaylists.json"
        case .downloadRecords: return "Data/Downloads.json"
        case .settings: return settings
        case .companions, .playbackCache: return nil
        }
    }
}

public enum StableHash {
    public static func fnv1a64(_ text: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return String(hash, radix: 16)
    }
}

public struct MigrationProgress: Sendable, Equatable {
    public let category: DataCategory
    public let index: Int
    public let total: Int

    public init(category: DataCategory, index: Int, total: Int) {
        self.category = category
        self.index = index
        self.total = total
    }
}

public struct MigrationReport: Codable, Equatable, Sendable {
    public enum Mode: String, Codable, Sendable {
        case dryRun = "dry-run"
        case run
    }

    public struct Category: Codable, Equatable, Sendable {
        public let category: DataCategory
        public let status: String
        public let read: Int
        public let copied: Int
        public let verified: Int
        public let filesExpected: Int
        public let filesPresent: Int
        public let issues: [String]

        public init(category: DataCategory, status: String, read: Int, copied: Int, verified: Int,
                    filesExpected: Int, filesPresent: Int, issues: [String]) {
            self.category = category
            self.status = status
            self.read = read
            self.copied = copied
            self.verified = verified
            self.filesExpected = filesExpected
            self.filesPresent = filesPresent
            self.issues = issues
        }
    }

    public let mode: Mode
    public let legacyFingerprint: String
    public let categories: [Category]

    public init(mode: Mode, legacyFingerprint: String, categories: [Category]) {
        self.mode = mode
        self.legacyFingerprint = legacyFingerprint
        self.categories = categories
    }

    public var completed: Bool {
        categories.allSatisfy { $0.status == "ok" || $0.status == "skipped" }
    }

    public func category(_ target: DataCategory) -> Category? {
        categories.first { $0.category == target }
    }
}

public struct MigrationMarker: Codable, Sendable {
    public struct CategoryState: Codable, Sendable {
        public var status: String
        public var read: Int
        public var copied: Int
        public var verified: Int
        public var filesExpected: Int
        public var filesPresent: Int
        public var issues: [String]
        public var at: Date

        public init(status: String, read: Int, copied: Int, verified: Int,
                    filesExpected: Int, filesPresent: Int, issues: [String], at: Date) {
            self.status = status
            self.read = read
            self.copied = copied
            self.verified = verified
            self.filesExpected = filesExpected
            self.filesPresent = filesPresent
            self.issues = issues
            self.at = at
        }
    }

    public var legacyFingerprint: String
    public var categories: [String: CategoryState]
    public var completedAt: Date?

    public init(legacyFingerprint: String, categories: [String: CategoryState] = [:], completedAt: Date? = nil) {
        self.legacyFingerprint = legacyFingerprint
        self.categories = categories
        self.completedAt = completedAt
    }
}
