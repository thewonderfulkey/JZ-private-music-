import Foundation
import XCTest
import JZCore
@testable import JZDomain

private let launchDate0 = Date(timeIntervalSince1970: 1_800_000_000)
private let launchDate1 = Date(timeIntervalSince1970: 1_800_000_005)
private let launchDate2 = Date(timeIntervalSince1970: 1_800_000_010)

private actor LaunchMemoryFiles: FileStore {
    private var storage: [String: Data] = [:]
    private var failingWrites: Set<String> = []

    func read(at path: String) async throws(AppFailure) -> Data {
        guard let data = storage[path] else { throw AppFailure.fileMissing }
        return data
    }

    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure) {
        if failingWrites.contains(path) { throw AppFailure.diskFull }
        storage[path] = data
    }

    func remove(at path: String) async throws(AppFailure) {
        guard storage.removeValue(forKey: path) != nil else { throw AppFailure.fileMissing }
    }

    func put(_ path: String, _ data: Data) { storage[path] = data }
    func failWrites(_ paths: Set<String>) { failingWrites = paths }
    func raw(_ path: String) -> Data? { storage[path] }
    func has(_ path: String) -> Bool { storage[path] != nil }
}

private final class LaunchDiagnostics: DiagnosticsPort, @unchecked Sendable {
    struct Event: Equatable {
        let message: String
        let level: DiagnosticLevel
    }

    private let lock = NSLock()
    private var storage: [Event] = []

    func record(_ event: String, level: DiagnosticLevel) {
        lock.lock()
        defer { lock.unlock() }
        storage.append(Event(message: event, level: level))
    }

    var events: [Event] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

private final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var now: Date

    init(_ start: Date) {
        self.now = start
    }

    func set(_ date: Date) {
        lock.lock()
        now = date
        lock.unlock()
    }

    func read() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return now
    }
}

private func storedState(_ files: LaunchMemoryFiles) async -> LaunchState? {
    await LaunchStateStore(files: files).lastLaunch()
}

final class LaunchStateStoreTests: XCTestCase {
    func testFirstLaunchStartsFromNilAndPersistsLaunching() async {
        let files = LaunchMemoryFiles()
        let diagnostics = LaunchDiagnostics()
        let store = LaunchStateStore(files: files, diagnostics: diagnostics, clock: { launchDate0 })

        let previous = await store.begin()
        XCTAssertNil(previous)

        let exists = await files.has(LaunchPolicies.statePath)
        XCTAssertTrue(exists, "首次启动应把 launching 落盘")
        let stored = await storedState(files)
        XCTAssertEqual(stored, LaunchState(stage: LaunchStage.launching.rawValue,
                                           cleanExit: false, updatedAt: launchDate0))
        XCTAssertEqual(diagnostics.events, [])
    }

    func testLastLaunchBeforeBeginDoesNotStartLaunch() async {
        let files = LaunchMemoryFiles()
        let store = LaunchStateStore(files: files, clock: { launchDate0 })

        let last = await store.lastLaunch()
        XCTAssertNil(last)
        let exists = await files.has(LaunchPolicies.statePath)
        XCTAssertFalse(exists)

        _ = await store.begin()
        let stored = await storedState(files)
        XCTAssertEqual(stored?.stage, LaunchStage.launching.rawValue)
    }

    func testRecordPersistsEveryStage() async {
        let files = LaunchMemoryFiles()
        let clock = TestClock(launchDate0)
        let store = LaunchStateStore(files: files, clock: { clock.read() })
        _ = await store.begin()

        let stages: [LaunchStage] = [
            .settingsLoaded, .playbackStarted, .libraryStarted, .downloadsStarted, .ready,
        ]
        var expectedDate = launchDate0
        for stage in stages {
            expectedDate = expectedDate.addingTimeInterval(5)
            clock.set(expectedDate)
            await store.record(stage)

            let stored = await storedState(files)
            XCTAssertEqual(stored?.stage, stage.rawValue)
            XCTAssertEqual(stored?.cleanExit, false)
            XCTAssertEqual(stored?.updatedAt, expectedDate)
        }
    }

    func testMarkCleanExitMakesPreviousLaunchClean() async {
        let files = LaunchMemoryFiles()
        let clock = TestClock(launchDate0)
        let first = LaunchStateStore(files: files, clock: { clock.read() })
        _ = await first.begin()
        clock.set(launchDate1)
        await first.record(.ready)
        clock.set(launchDate2)
        await first.markCleanExit()

        let stored = await storedState(files)
        XCTAssertEqual(stored, LaunchState(stage: LaunchStage.ready.rawValue,
                                           cleanExit: true, updatedAt: launchDate2))

        let second = LaunchStateStore(files: files, clock: { clock.read() })
        let previous = await second.begin()
        XCTAssertEqual(previous, LaunchState(stage: LaunchStage.ready.rawValue,
                                             cleanExit: true, updatedAt: launchDate2))
        let lastLaunch = await second.lastLaunch()
        XCTAssertEqual(lastLaunch, previous)

        let inProgress = await storedState(files)
        XCTAssertEqual(inProgress?.stage, LaunchStage.launching.rawValue)
        XCTAssertEqual(inProgress?.cleanExit, false)
        XCTAssertEqual(inProgress?.updatedAt, launchDate2)
    }

    func testUnmarkedLaunchIsReportedAsNotClean() async {
        let files = LaunchMemoryFiles()
        let first = LaunchStateStore(files: files, clock: { launchDate0 })
        _ = await first.begin()
        await first.record(.playbackStarted)

        let reader = LaunchStateStore(files: files)
        let lastLaunch = await reader.lastLaunch()
        XCTAssertEqual(lastLaunch?.stage, LaunchStage.playbackStarted.rawValue)
        XCTAssertEqual(lastLaunch?.cleanExit, false)

        let second = LaunchStateStore(files: files, clock: { launchDate1 })
        let previous = await second.begin()
        XCTAssertEqual(previous?.stage, LaunchStage.playbackStarted.rawValue)
        XCTAssertEqual(previous?.cleanExit, false)
        let inProgress = await storedState(files)
        XCTAssertEqual(inProgress?.stage, LaunchStage.launching.rawValue)
        XCTAssertEqual(inProgress?.cleanExit, false)
        XCTAssertEqual(inProgress?.updatedAt, launchDate1)
    }

    func testNewStoreReadsBackFromSameFileStore() async {
        let files = LaunchMemoryFiles()
        let first = LaunchStateStore(files: files, clock: { launchDate0 })
        _ = await first.begin()
        await first.record(.libraryStarted)
        await first.markCleanExit()

        let reader = LaunchStateStore(files: files)
        let beforeBegin = await reader.lastLaunch()
        XCTAssertEqual(beforeBegin?.stage, LaunchStage.libraryStarted.rawValue)
        XCTAssertEqual(beforeBegin?.cleanExit, true)

        let started = await reader.begin()
        XCTAssertEqual(started, beforeBegin)

        let nextReader = LaunchStateStore(files: files)
        let nextLast = await nextReader.lastLaunch()
        XCTAssertEqual(nextLast?.stage, LaunchStage.launching.rawValue)
        XCTAssertEqual(nextLast?.cleanExit, false)
    }

    func testBeginIsIdempotent() async {
        let files = LaunchMemoryFiles()
        let store = LaunchStateStore(files: files, clock: { launchDate0 })

        let first = await store.begin()
        XCTAssertNil(first)
        await store.record(.ready)
        let second = await store.begin()
        XCTAssertNil(second)
        let storedAfterSecond = await storedState(files)
        XCTAssertEqual(storedAfterSecond?.stage, LaunchStage.ready.rawValue)
        XCTAssertEqual(storedAfterSecond?.cleanExit, false)

        let relaunched = LaunchStateStore(files: files, clock: { launchDate1 })
        let previous = await relaunched.begin()
        XCTAssertEqual(previous?.stage, LaunchStage.ready.rawValue)
        await relaunched.record(.playbackStarted)
        let before = await relaunched.lastLaunch()
        let again = await relaunched.begin()
        XCTAssertEqual(again, before)
        let storedAfterAgain = await storedState(files)
        XCTAssertEqual(storedAfterAgain?.stage, LaunchStage.playbackStarted.rawValue)
        XCTAssertEqual(storedAfterAgain?.cleanExit, false)
    }

    func testCorruptStateFileDegradesToNilWithDiagnostic() async {
        let files = LaunchMemoryFiles()
        await files.put(LaunchPolicies.statePath, Data("{ 坏掉的 JSON".utf8))
        let diagnostics = LaunchDiagnostics()
        let store = LaunchStateStore(files: files, diagnostics: diagnostics, clock: { launchDate0 })

        let previous = await store.begin()
        XCTAssertNil(previous)

        let events = diagnostics.events
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.message, "launch-state-unreadable:decodeFailed")
        XCTAssertEqual(events.first?.level, DiagnosticLevel.warning)

        let stored = await storedState(files)
        XCTAssertEqual(stored, LaunchState(stage: LaunchStage.launching.rawValue,
                                           cleanExit: false, updatedAt: launchDate0))
    }

    func testCorruptMainAndBackupDegradeToNilWithDiagnostic() async {
        let files = LaunchMemoryFiles()
        let first = LaunchStateStore(files: files, clock: { launchDate0 })
        _ = await first.begin()
        await first.record(.ready)
        await first.markCleanExit()
        let backupPath = JSONFileStore.backupPath(for: LaunchPolicies.statePath)
        let backupExists = await files.has(backupPath)
        XCTAssertTrue(backupExists)
        await files.put(LaunchPolicies.statePath, Data("{ 坏掉的 JSON".utf8))
        await files.put(backupPath, Data("{ 备份也坏了".utf8))

        let diagnostics = LaunchDiagnostics()
        let relaunched = LaunchStateStore(files: files, diagnostics: diagnostics, clock: { launchDate1 })
        let previous = await relaunched.begin()
        XCTAssertNil(previous)

        let events = diagnostics.events
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.message, "launch-state-unreadable:decodeFailed")
        XCTAssertEqual(events.first?.level, DiagnosticLevel.warning)
        let stored = await storedState(files)
        XCTAssertEqual(stored?.stage, LaunchStage.launching.rawValue)
        XCTAssertEqual(stored?.cleanExit, false)
        XCTAssertEqual(stored?.updatedAt, launchDate1)
    }

    func testCorruptMainRecoversFromValidBackup() async {
        let files = LaunchMemoryFiles()
        let first = LaunchStateStore(files: files, clock: { launchDate0 })
        _ = await first.begin()
        await first.record(.ready)
        await first.markCleanExit()
        let backupPath = JSONFileStore.backupPath(for: LaunchPolicies.statePath)
        await files.put(LaunchPolicies.statePath, Data("{ 坏掉的 JSON".utf8))

        let diagnostics = LaunchDiagnostics()
        let relaunched = LaunchStateStore(files: files, diagnostics: diagnostics, clock: { launchDate1 })
        let previous = await relaunched.begin()
        XCTAssertEqual(previous?.stage, LaunchStage.ready.rawValue)
        XCTAssertEqual(previous?.cleanExit, false)
        XCTAssertEqual(diagnostics.events, [])
        let stored = await storedState(files)
        XCTAssertEqual(stored?.stage, LaunchStage.launching.rawValue)
    }

    func testSaveFailureRecordsDiagnosticWithoutThrowing() async {
        let files = LaunchMemoryFiles()
        await files.failWrites([LaunchPolicies.statePath])
        let diagnostics = LaunchDiagnostics()
        let store = LaunchStateStore(files: files, diagnostics: diagnostics, clock: { launchDate0 })

        let previous = await store.begin()
        XCTAssertNil(previous)
        await store.record(.ready)

        let stored = await storedState(files)
        XCTAssertNil(stored)
        let events = diagnostics.events
        XCTAssertEqual(events.count, 2)
        XCTAssertEqual(events.map(\.message), ["launch-state-save-failed", "launch-state-save-failed"])
        XCTAssertEqual(events.map(\.level), [.warning, .warning])
    }

    func testForegroundResetsCleanExitAndCrashAfterReturnIsNotClean() async {
        let files = LaunchMemoryFiles()
        let clock = TestClock(launchDate0)
        let store = LaunchStateStore(files: files, clock: { clock.read() })
        _ = await store.begin()
        clock.set(launchDate1)
        await store.record(.ready)
        clock.set(launchDate2)
        await store.markCleanExit()
        let afterBackground = await storedState(files)
        XCTAssertEqual(afterBackground?.cleanExit, true)
        XCTAssertEqual(afterBackground?.stage, LaunchStage.ready.rawValue)

        clock.set(launchDate2.addingTimeInterval(1))
        await store.markForeground()
        let afterForeground = await storedState(files)
        XCTAssertEqual(afterForeground?.cleanExit, false)
        XCTAssertEqual(afterForeground?.stage, LaunchStage.ready.rawValue)
        XCTAssertEqual(afterForeground?.updatedAt, launchDate2.addingTimeInterval(1))

        let next = LaunchStateStore(files: files, clock: { launchDate0 })
        let previous = await next.begin()
        XCTAssertEqual(previous?.cleanExit, false)
        XCTAssertEqual(previous?.stage, LaunchStage.ready.rawValue)

        let second = LaunchStateStore(files: files, clock: { launchDate1 })
        _ = await second.begin()
        await second.record(.playbackStarted)
        let beforeNoop = await storedState(files)
        await second.markForeground()
        let afterNoop = await storedState(files)
        XCTAssertEqual(beforeNoop?.updatedAt, launchDate1)
        XCTAssertEqual(afterNoop?.updatedAt, launchDate1)
        XCTAssertEqual(afterNoop?.cleanExit, false)
        XCTAssertEqual(afterNoop?.stage, LaunchStage.playbackStarted.rawValue)
    }
}
