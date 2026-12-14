import Foundation
import XCTest
@testable import JZCore
@testable import JZDomain

private let metadataQueuePath = "Data/MetadataQueue.json"

private actor QueueMemoryFileStore: FileStore {
    private var files: [String: Data] = [:]

    func read(at path: String) async throws(AppFailure) -> Data {
        guard let data = files[path] else { throw AppFailure.fileMissing }
        return data
    }

    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure) {
        files[path] = data
    }

    func remove(at path: String) async throws(AppFailure) {
        guard files.removeValue(forKey: path) != nil else { throw AppFailure.fileMissing }
    }

    func put(_ path: String, _ data: Data) {
        files[path] = data
    }

    func raw(_ path: String) -> Data? {
        files[path]
    }
}

private final class QueueDiagnosticRecorder: DiagnosticsPort, @unchecked Sendable {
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

private func queueTrackID(_ index: Int) -> TrackID {
    TrackID(platform: "local", raw: "file-\(index)")
}

private func decodeQueue(_ data: Data) throws -> Envelope<[CompletionTask]> {
    try JSONDecoder().decode(Envelope<[CompletionTask]>.self, from: data)
}

final class MetadataCompletionQueueTests: XCTestCase {
    func testEnqueueKeepsOnlyOneTaskPerTrackID() async {
        let queue = MetadataCompletionQueue(files: QueueMemoryFileStore())
        await queue.enqueue([queueTrackID(0), queueTrackID(1), queueTrackID(0)])

        let status = await queue.status()
        XCTAssertEqual(status.pending, 2)
        XCTAssertEqual(status.total, 2)

        await queue.enqueue([queueTrackID(1)])
        let after = await queue.status()
        XCTAssertEqual(after.pending, 2)
        XCTAssertEqual(after.total, 2)
    }

    func testDoneAndFailedTasksAreNotRequeued() async {
        let queue = MetadataCompletionQueue(files: QueueMemoryFileStore())
        await queue.enqueue([queueTrackID(0), queueTrackID(1)])
        await queue.markDone(queueTrackID(0))
        for _ in 0..<LocalLibraryPolicies.Completion.maxAttempts {
            await queue.markFailed(queueTrackID(1), error: "匹配不到")
        }

        await queue.enqueue([queueTrackID(0), queueTrackID(1)])
        let status = await queue.status()
        XCTAssertEqual(status.done, 1)
        XCTAssertEqual(status.failed, 1)
        XCTAssertEqual(status.pending, 0)
        XCTAssertEqual(status.processing, 0)
    }

    func testPendingIsFirstInFirstOutAndRespectsLimit() async {
        let queue = MetadataCompletionQueue(files: QueueMemoryFileStore())
        await queue.enqueue([queueTrackID(0), queueTrackID(1), queueTrackID(2)])

        let all = await queue.pending(limit: 100)
        XCTAssertEqual(all, [queueTrackID(0), queueTrackID(1), queueTrackID(2)])

        let firstTwo = await queue.pending(limit: 2)
        XCTAssertEqual(firstTwo, [queueTrackID(0), queueTrackID(1)])

        let budgeted = await queue.pending(limit: LocalLibraryPolicies.Completion.perRunBudget)
        XCTAssertEqual(budgeted.count, 3)

        let none = await queue.pending(limit: 0)
        XCTAssertEqual(none, [])
    }

    func testProcessingTaskReloadsAsPending() async {
        let files = QueueMemoryFileStore()
        let first = MetadataCompletionQueue(files: files)
        await first.enqueue([queueTrackID(0), queueTrackID(1)])
        await first.markProcessing(queueTrackID(0))
        let beforeReload = await first.status()
        XCTAssertEqual(beforeReload.processing, 1)
        XCTAssertEqual(beforeReload.pending, 1)

        let second = MetadataCompletionQueue(files: files)
        await second.load()
        let status = await second.status()
        XCTAssertEqual(status.processing, 0)
        XCTAssertEqual(status.pending, 2)

        let pending = await second.pending(limit: 100)
        XCTAssertEqual(Set(pending), Set([queueTrackID(0), queueTrackID(1)]))
    }

    func testDoneTaskSurvivesReloadAndDoesNotRerun() async {
        let files = QueueMemoryFileStore()
        let first = MetadataCompletionQueue(files: files)
        await first.enqueue([queueTrackID(0), queueTrackID(1)])
        await first.markDone(queueTrackID(0))

        let second = MetadataCompletionQueue(files: files)
        await second.load()
        let status = await second.status()
        XCTAssertEqual(status.done, 1)
        XCTAssertEqual(status.pending, 1)

        let pending = await second.pending(limit: 100)
        XCTAssertEqual(pending, [queueTrackID(1)])

        await second.enqueue([queueTrackID(0)])
        let after = await second.status()
        XCTAssertEqual(after.done, 1)
        XCTAssertEqual(after.pending, 1)
    }

    func testFailureBelowLimitReturnsToPending() async {
        let queue = MetadataCompletionQueue(files: QueueMemoryFileStore())
        await queue.enqueue([queueTrackID(0)])
        await queue.markProcessing(queueTrackID(0))
        await queue.markFailed(queueTrackID(0), error: "没搜到可信结果")

        let status = await queue.status()
        XCTAssertEqual(status.pending, 1)
        XCTAssertEqual(status.failed, 0)
        let pending = await queue.pending(limit: 10)
        XCTAssertEqual(pending, [queueTrackID(0)])
    }

    func testFailureAtLimitBecomesFailedWithPersistedAttempts() async throws {
        let files = QueueMemoryFileStore()
        let queue = MetadataCompletionQueue(files: files)
        await queue.enqueue([queueTrackID(0)])
        for _ in 0..<LocalLibraryPolicies.Completion.maxAttempts {
            await queue.markFailed(queueTrackID(0), error: "接口失败")
        }

        let status = await queue.status()
        XCTAssertEqual(status.failed, 1)
        XCTAssertEqual(status.pending, 0)

        guard let data = await files.raw(metadataQueuePath) else {
            return XCTFail("队列表应已落盘")
        }
        let envelope = try decodeQueue(data)
        let task = try XCTUnwrap(envelope.payload.first)
        XCTAssertEqual(task.stage, .failed)
        XCTAssertEqual(task.attempts, LocalLibraryPolicies.Completion.maxAttempts)
        XCTAssertEqual(task.lastError, "接口失败")
    }

    func testRetryFailedResetsAttemptsAndReturnsToPending() async throws {
        let files = QueueMemoryFileStore()
        let queue = MetadataCompletionQueue(files: files)
        await queue.enqueue([queueTrackID(0)])
        for _ in 0..<LocalLibraryPolicies.Completion.maxAttempts {
            await queue.markFailed(queueTrackID(0), error: "接口失败")
        }

        await queue.retryFailed()
        let status = await queue.status()
        XCTAssertEqual(status.pending, 1)
        XCTAssertEqual(status.failed, 0)

        guard let data = await files.raw(metadataQueuePath) else {
            return XCTFail("队列表应已落盘")
        }
        let task = try XCTUnwrap(try decodeQueue(data).payload.first)
        XCTAssertEqual(task.attempts, 0)
        XCTAssertNil(task.lastError)
    }

    func testQueueCapDropsOldestDoneThenOldestFailed() async {
        let queue = MetadataCompletionQueue(files: QueueMemoryFileStore())
        let ids = (0..<LocalLibraryPolicies.Completion.maxQueue).map { queueTrackID($0) }
        await queue.enqueue(ids)
        let full = await queue.status()
        XCTAssertEqual(full.total, LocalLibraryPolicies.Completion.maxQueue)

        await queue.markFailed(ids[0], error: "写不进文件")
        for _ in 1..<LocalLibraryPolicies.Completion.maxAttempts {
            await queue.markFailed(ids[0], error: "写不进文件")
        }
        await queue.markDone(ids[1])
        let mixed = await queue.status()
        XCTAssertEqual(mixed.failed, 1)
        XCTAssertEqual(mixed.done, 1)

        await queue.enqueue([queueTrackID(1000)])
        let afterDoneDrop = await queue.status()
        XCTAssertEqual(afterDoneDrop.done, 0)
        XCTAssertEqual(afterDoneDrop.failed, 1)
        XCTAssertEqual(afterDoneDrop.total, LocalLibraryPolicies.Completion.maxQueue)

        await queue.enqueue([queueTrackID(1001)])
        let afterFailedDrop = await queue.status()
        XCTAssertEqual(afterFailedDrop.failed, 0)
        XCTAssertEqual(afterFailedDrop.pending, LocalLibraryPolicies.Completion.maxQueue)
        XCTAssertEqual(afterFailedDrop.total, LocalLibraryPolicies.Completion.maxQueue)
    }

    func testRemoveDropsOnlyGivenTasks() async {
        let queue = MetadataCompletionQueue(files: QueueMemoryFileStore())
        await queue.enqueue([queueTrackID(0), queueTrackID(1)])
        await queue.remove([queueTrackID(0)])

        let status = await queue.status()
        XCTAssertEqual(status.pending, 1)
        let pending = await queue.pending(limit: 10)
        XCTAssertEqual(pending, [queueTrackID(1)])
    }

    func testQueuePersistsVersionedEnvelopeAtDefaultPath() async throws {
        let files = QueueMemoryFileStore()
        let queue = MetadataCompletionQueue(files: files)
        await queue.enqueue([queueTrackID(0)])

        guard let data = await files.raw(metadataQueuePath) else {
            return XCTFail("队列必须落盘到 \(metadataQueuePath)")
        }
        let envelope = try decodeQueue(data)
        XCTAssertEqual(envelope.schema, Envelope<[CompletionTask]>.currentSchema)
        XCTAssertEqual(envelope.payload.map(\.trackID), [queueTrackID(0)])
        XCTAssertEqual(envelope.payload.first?.stage, .pending)
        XCTAssertEqual(envelope.payload.first?.attempts, 0)
    }

    func testCorruptQueueFileBecomesEmptyWithWarning() async {
        let files = QueueMemoryFileStore()
        await files.put(metadataQueuePath, Data("不是 JSON".utf8))
        let recorder = QueueDiagnosticRecorder()
        let queue = MetadataCompletionQueue(files: files, diagnostics: recorder)

        await queue.load()
        let status = await queue.status()
        XCTAssertEqual(status.total, 0)
        let events = recorder.events
        XCTAssertTrue(events.contains {
            $0.level == .warning && $0.message.hasPrefix("metadata-queue-unreadable")
        })

        await queue.enqueue([queueTrackID(0)])
        let after = await queue.status()
        XCTAssertEqual(after.pending, 1)
    }
}
