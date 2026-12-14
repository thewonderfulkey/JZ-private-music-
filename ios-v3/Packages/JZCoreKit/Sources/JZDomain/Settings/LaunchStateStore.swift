import Foundation
import JZCore

public struct LaunchState: Equatable, Sendable, Codable {
    public let stage: String
    public let cleanExit: Bool
    public let updatedAt: Date?

    public init(stage: String, cleanExit: Bool, updatedAt: Date?) {
        self.stage = stage
        self.cleanExit = cleanExit
        self.updatedAt = updatedAt
    }
}

public protocol LaunchStateReading: Sendable {
    func lastLaunch() async -> LaunchState?
}

public protocol LaunchStageRecording: Sendable {
    @discardableResult
    func begin() async -> LaunchState?
    func record(_ stage: LaunchStage) async
    func markCleanExit() async
    func markForeground() async
}

public actor LaunchStateStore: LaunchStateReading, LaunchStageRecording {
    private let json: JSONFileStore
    private let path: String
    private let diagnostics: (any DiagnosticsPort)?
    private let clock: @Sendable () -> Date
    private var previous: LaunchState?
    private var current: LaunchState?
    private var didBegin = false

    public init(files: any FileStore,
                path: String = LaunchPolicies.statePath,
                diagnostics: (any DiagnosticsPort)? = nil,
                clock: @escaping @Sendable () -> Date = { Date() }) {
        self.json = JSONFileStore(files: files)
        self.path = path
        self.diagnostics = diagnostics
        self.clock = clock
    }

    @discardableResult
    public func begin() async -> LaunchState? {
        if didBegin { return previous }
        let stored = await readStored()
        previous = stored
        didBegin = true
        let next = LaunchState(stage: LaunchStage.launching.rawValue, cleanExit: false,
                               updatedAt: clock())
        current = next
        await save(next)
        return previous
    }

    public func record(_ stage: LaunchStage) async {
        let next = LaunchState(stage: stage.rawValue, cleanExit: current?.cleanExit ?? false,
                               updatedAt: clock())
        current = next
        await save(next)
    }

    public func markCleanExit() async {
        let stage = current?.stage ?? LaunchStage.ready.rawValue
        let next = LaunchState(stage: stage, cleanExit: true, updatedAt: clock())
        current = next
        await save(next)
    }

    public func markForeground() async {
        guard current?.cleanExit == true else { return }
        let stage = current?.stage ?? LaunchStage.ready.rawValue
        let next = LaunchState(stage: stage, cleanExit: false, updatedAt: clock())
        current = next
        await save(next)
    }

    public func lastLaunch() async -> LaunchState? {
        if didBegin { return previous }
        return await readStored()
    }

    private func readStored() async -> LaunchState? {
        switch await json.load(LaunchState.self, from: path) {
        case .loaded(let state), .recoveredFromBackup(let state):
            return state
        case .empty:
            return nil
        case .unrecoverable(let failure):
            diagnostics?.record("launch-state-unreadable:\(failure)", level: .warning)
            return nil
        }
    }

    private func save(_ state: LaunchState) async {
        do {
            try await json.save(state, to: path)
        } catch {
            diagnostics?.record("launch-state-save-failed", level: .warning)
        }
    }
}
