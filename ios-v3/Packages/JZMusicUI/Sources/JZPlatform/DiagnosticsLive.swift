import Foundation
import JZCore
import JZDomain

public actor DiagnosticsLive: DiagnosticsPort {
    public struct Entry: Sendable, Equatable {
        public let level: DiagnosticLevel
        public let event: String
        public let at: Date

        public init(level: DiagnosticLevel, event: String, at: Date) {
            self.level = level
            self.event = event
            self.at = at
        }
    }

    private let capacity: Int
    private var entries: [Entry] = []

    public init(capacity: Int = DiagnosticsPolicy.bufferEntries) {
        self.capacity = capacity
    }

    public func record(_ event: String, level: DiagnosticLevel) {
        entries.append(Entry(level: level, event: event, at: Date()))
        if entries.count > capacity {
            entries.removeFirst(entries.count - capacity)
        }
    }

    public func recent(_ limit: Int) -> [Entry] {
        Array(entries.suffix(limit))
    }
}
