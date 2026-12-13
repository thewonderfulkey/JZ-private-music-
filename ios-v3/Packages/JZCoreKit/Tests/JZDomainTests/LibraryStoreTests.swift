import Foundation
import XCTest
@testable import JZCore
@testable import JZDomain

private let searchHistoryPath = "Data/SearchHistory.json"

private actor MemoryFileStore: FileStore {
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

    func has(_ path: String) -> Bool {
        files[path] != nil
    }
}

private final class DiagnosticRecorder: DiagnosticsPort, @unchecked Sendable {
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

final class LibraryStoreTests: XCTestCase {
    func testMissingOrEmptyFileGivesEmptyHistory() async {
        let missingFiles = MemoryFileStore()
        let missingStore = LibraryStore(files: missingFiles, path: searchHistoryPath)
        let missingHistory = await missingStore.searchHistory()
        XCTAssertEqual(missingHistory, [])

        let emptyFiles = MemoryFileStore()
        await emptyFiles.put(searchHistoryPath, Data())
        let emptyStore = LibraryStore(files: emptyFiles, path: searchHistoryPath)
        let emptyHistory = await emptyStore.searchHistory()
        XCTAssertEqual(emptyHistory, [])
    }

    func testRecordDedupesAndMovesKeywordToFront() async {
        let files = MemoryFileStore()
        let store = LibraryStore(files: files, path: searchHistoryPath)

        await store.recordSearch("晴天")
        await store.recordSearch("稻香")
        await store.recordSearch("晴天")
        let history = await store.searchHistory()

        XCTAssertEqual(history, ["晴天", "稻香"])
    }

    func testHistoryIsCappedAtTwentyNewestFirst() async {
        let files = MemoryFileStore()
        let store = LibraryStore(files: files, path: searchHistoryPath)

        for index in 0..<25 {
            await store.recordSearch("h\(index)")
        }
        let history = await store.searchHistory()

        XCTAssertEqual(SearchPagingPolicy.historyLimit, 20)
        XCTAssertEqual(history.count, 20)
        XCTAssertEqual(history, (5...24).reversed().map { "h\($0)" })
    }

    func testClearSearchHistoryEmptiesAndPersists() async {
        let files = MemoryFileStore()
        let store = LibraryStore(files: files, path: searchHistoryPath)
        await store.recordSearch("晴天")
        await store.recordSearch("稻香")

        await store.clearSearchHistory()
        let history = await store.searchHistory()
        XCTAssertEqual(history, [])

        let persisted = await files.has(searchHistoryPath)
        XCTAssertTrue(persisted)

        let reloaded = LibraryStore(files: files, path: searchHistoryPath)
        let reloadedHistory = await reloaded.searchHistory()
        XCTAssertEqual(reloadedHistory, [])
    }

    func testHistorySurvivesNewStoreInstance() async {
        let files = MemoryFileStore()
        let store = LibraryStore(files: files, path: searchHistoryPath)
        await store.recordSearch("晴天")
        await store.recordSearch("  稻香  ")

        let reloaded = LibraryStore(files: files, path: searchHistoryPath)
        let history = await reloaded.searchHistory()
        XCTAssertEqual(history, ["稻香", "晴天"])
    }

    func testBlankKeywordIsNotRecorded() async {
        let files = MemoryFileStore()
        let store = LibraryStore(files: files, path: searchHistoryPath)

        await store.recordSearch("   ")
        await store.recordSearch("\n\t")
        await store.recordSearch("")
        let history = await store.searchHistory()

        XCTAssertEqual(history, [])
        let wroteFile = await files.has(searchHistoryPath)
        XCTAssertFalse(wroteFile)

        await store.recordSearch("晴天")
        let updated = await store.searchHistory()
        XCTAssertEqual(updated, ["晴天"])
    }

    func testCorruptFileGivesEmptyHistoryAndDiagnostic() async {
        let files = MemoryFileStore()
        await files.put(searchHistoryPath, Data("{ 坏掉的 JSON".utf8))
        let diagnostics = DiagnosticRecorder()
        let store = LibraryStore(files: files, path: searchHistoryPath, diagnostics: diagnostics)

        let history = await store.searchHistory()
        XCTAssertEqual(history, [])

        let events = diagnostics.events
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.message, "search-history-load-failed-decodeFailed")
        XCTAssertEqual(events.first?.level, DiagnosticLevel.warning)

        await store.recordSearch("晴天")
        let recovered = await store.searchHistory()
        XCTAssertEqual(recovered, ["晴天"])

        let reloaded = LibraryStore(files: files, path: searchHistoryPath)
        let reloadedHistory = await reloaded.searchHistory()
        XCTAssertEqual(reloadedHistory, ["晴天"])
    }

    func testLoadTruncatesOversizedStoredHistory() async throws {
        let files = MemoryFileStore()
        let seeded = (0..<25).map { "h\($0)" }
        try await JSONFileStore(files: files).save(seeded, to: searchHistoryPath)

        let store = LibraryStore(files: files, path: searchHistoryPath)
        let history = await store.searchHistory()

        XCTAssertEqual(history.count, SearchPagingPolicy.historyLimit)
        XCTAssertEqual(history, Array(seeded.prefix(SearchPagingPolicy.historyLimit)))
    }
}
