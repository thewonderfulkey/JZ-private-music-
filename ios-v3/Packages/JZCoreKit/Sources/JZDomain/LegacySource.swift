import Foundation
import JZCore

public struct LegacyFileEntry: Sendable, Equatable {
    public let name: String
    public let size: Int64

    public init(name: String, size: Int64) {
        self.name = name
        self.size = size
    }
}

public protocol LegacySource: Sendable {
    func exists(_ path: String) async -> Bool
    func read(_ path: String) async throws(AppFailure) -> Data
    func list(_ path: String) async -> [LegacyFileEntry]
    func size(of path: String) async -> Int64?
}

public protocol LegacyPreferences: Sendable {
    func value(forKey key: String) async -> SettingValue?
}
