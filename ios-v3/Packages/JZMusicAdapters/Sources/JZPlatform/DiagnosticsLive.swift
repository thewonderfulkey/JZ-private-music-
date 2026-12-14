import Foundation
import JZCore
import JZDomain

public final class DiagnosticsLive: DiagnosticsPort, DiagnosticsReading, @unchecked Sendable {
    public typealias Entry = DiagnosticEntry

    private let lock = NSLock()
    private let capacity: Int
    private var entries: [DiagnosticEntry] = []

    public init(capacity: Int = DiagnosticsPolicy.bufferEntries) {
        self.capacity = capacity
    }

    public func record(_ event: String, level: DiagnosticLevel) {
        let entry = DiagnosticEntry(level: level, event: event, at: Date())
        lock.lock()
        defer { lock.unlock() }
        entries.append(entry)
        if entries.count > capacity {
            entries.removeFirst(entries.count - capacity)
        }
    }

    public func recent(_ limit: Int) -> [Entry] {
        lock.lock()
        defer { lock.unlock() }
        return Array(entries.suffix(limit))
    }

    public func recentEntries(limit: Int) async -> [DiagnosticEntry] {
        recent(max(0, limit))
    }
}
