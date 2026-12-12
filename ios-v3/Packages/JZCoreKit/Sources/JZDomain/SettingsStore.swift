import Foundation
import JZCore

public struct SettingsChange: Equatable, Sendable {
    public let key: SettingKey
    public let value: SettingValue

    public init(key: SettingKey, value: SettingValue) {
        self.key = key
        self.value = value
    }
}

private actor SettingsWriter {
    private let store: JSONFileStore
    private let path: String
    private var lastGeneration = 0

    init(store: JSONFileStore, path: String) {
        self.store = store
        self.path = path
    }

    func submit(_ values: [String: SettingValue], generation: Int) async throws(AppFailure) {
        guard generation > lastGeneration else { return }
        lastGeneration = generation
        try await store.save(values, to: path)
    }

    func flush(_ values: [String: SettingValue], generation: Int) async throws(AppFailure) {
        guard generation >= lastGeneration else { return }
        lastGeneration = generation
        try await store.save(values, to: path)
    }
}

public final class SettingsStore: @unchecked Sendable {
    private let store: JSONFileStore
    private let path: String
    private let diagnostics: DiagnosticsPort?
    private let writer: SettingsWriter
    private let lock = NSLock()

    private var values: [SettingKey: SettingValue] = [:]
    private var generation = 0
    private var observers: [UUID: @Sendable (SettingsChange) -> Void] = [:]
    private var continuations: [UUID: AsyncStream<SettingsChange>.Continuation] = [:]

    public init(files: FileStore, path: String = MigrationPaths.settings,
                diagnostics: DiagnosticsPort? = nil) {
        self.store = JSONFileStore(files: files)
        self.path = path
        self.diagnostics = diagnostics
        self.writer = SettingsWriter(store: self.store, path: path)
        for key in SettingKey.allCases {
            values[key] = SettingsPolicies.defaultValue(for: key)
        }
    }

    public func load() async {
        switch await store.load([String: SettingValue].self, from: path) {
        case .loaded(let saved):
            apply(saved)
        case .recoveredFromBackup(let saved):
            apply(saved)
            diagnostics?.record("settings-recovered-from-backup", level: .warning)
        case .empty:
            break
        case .unrecoverable(let failure):
            diagnostics?.record("settings-unrecoverable:\(failure)", level: .error)
        }
    }

    public func flush() async throws(AppFailure) {
        let (snapshot, currentGeneration) = takeSnapshot()
        try await writer.flush(snapshot, generation: currentGeneration)
    }

    public func value(_ key: SettingKey) -> SettingValue {
        lock.lock()
        defer { lock.unlock() }
        return values[key] ?? SettingsPolicies.defaultValue(for: key)
    }

    public func bool(_ key: SettingKey) -> Bool { value(key).boolValue ?? false }
    public func int(_ key: SettingKey) -> Int { value(key).intValue ?? 0 }
    public func double(_ key: SettingKey) -> Double { value(key).doubleValue ?? 0 }
    public func string(_ key: SettingKey) -> String { value(key).stringValue ?? "" }
    public func intMap(_ key: SettingKey) -> [String: Int] { value(key).intMapValue ?? [:] }
    public func data(_ key: SettingKey) -> Data { value(key).dataValue ?? Data() }

    public func set(_ key: SettingKey, _ value: SettingValue) {
        let clamped = SettingsPolicies.clamp(value, for: key)
        lock.lock()
        values[key] = clamped
        generation += 1
        let currentGeneration = generation
        let snapshot = snapshotLocked()
        let handlers = Array(observers.values)
        let streams = Array(continuations.values)
        lock.unlock()

        let change = SettingsChange(key: key, value: clamped)
        for handler in handlers { handler(change) }
        for stream in streams { stream.yield(change) }

        Task { [writer, diagnostics] in
            do {
                try await writer.submit(snapshot, generation: currentGeneration)
            } catch {
                diagnostics?.record("settings-save-failed", level: .error)
            }
        }
    }

    @discardableResult
    public func observe(_ handler: @escaping @Sendable (SettingsChange) -> Void) -> UUID {
        let id = UUID()
        lock.lock()
        observers[id] = handler
        lock.unlock()
        return id
    }

    public func removeObserver(_ id: UUID) {
        lock.lock()
        observers[id] = nil
        lock.unlock()
    }

    public func changes() -> AsyncStream<SettingsChange> {
        AsyncStream { continuation in
            let id = UUID()
            lock.lock()
            continuations[id] = continuation
            lock.unlock()
            continuation.onTermination = { [weak self] _ in
                guard let self else { return }
                self.lock.lock()
                self.continuations[id] = nil
                self.lock.unlock()
            }
        }
    }

    private func apply(_ saved: [String: SettingValue]) {
        lock.lock()
        defer { lock.unlock() }
        for (rawKey, value) in saved {
            guard let key = SettingKey(rawValue: rawKey) else { continue }
            values[key] = SettingsPolicies.clamp(value, for: key)
        }
    }

    private func takeSnapshot() -> ([String: SettingValue], Int) {
        lock.lock()
        defer { lock.unlock() }
        generation += 1
        return (snapshotLocked(), generation)
    }

    private func snapshotLocked() -> [String: SettingValue] {
        var snapshot: [String: SettingValue] = [:]
        for (key, value) in values {
            snapshot[key.rawValue] = value
        }
        return snapshot
    }
}
