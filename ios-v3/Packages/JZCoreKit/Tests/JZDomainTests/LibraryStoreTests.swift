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

private final class LibraryStoreClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date

    init(_ start: Date) { self.value = start }

    func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return value
    }

    func advance(by interval: TimeInterval) {
        lock.lock()
        value = value.addingTimeInterval(interval)
        lock.unlock()
    }
}

private let storeBaseDate = Date(timeIntervalSince1970: 1_800_000_000)

/// 迁移引擎最小假件（只用于「迁移写出的 [String] 搜索历史可被 LibraryStore 读回」一条）。
private actor MigrationLegacyStub: LegacySource {
    private let files: [String: Data]

    init(files: [String: Data]) { self.files = files }

    func exists(_ path: String) async -> Bool { files[path] != nil }

    func read(_ path: String) async throws(AppFailure) -> Data {
        guard let data = files[path] else { throw AppFailure.fileMissing }
        return data
    }

    func list(_ path: String) async -> [LegacyFileEntry] { [] }

    func size(of path: String) async -> Int64? { files[path].map { Int64($0.count) } }
}

private struct MigrationEmptyPrefs: LegacyPreferences {
    func value(forKey key: String) async -> SettingValue? { nil }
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

    // MARK: - 搜索历史带日期（M7-S2：兼容旧 [String] / 回填 / 清空 / 重载 / 20 条 / 去重）

    func testRecordSearchStampsInjectedNowAndPersistsDatedEntries() async throws {
        let files = MemoryFileStore()
        let clock = LibraryStoreClock(storeBaseDate)
        let store = LibraryStore(files: files, path: searchHistoryPath, now: { clock.now() })

        await store.recordSearch("晴天")
        clock.advance(by: 100)
        await store.recordSearch("稻香")
        clock.advance(by: 50)
        await store.recordSearch("晴天") // 去重并移到最前，日期刷新为当前 now

        let history = await store.searchHistory()
        XCTAssertEqual(history, ["晴天", "稻香"], "searchHistory() 仍 [String]")
        let entries = await store.searchHistoryEntries()
        XCTAssertEqual(entries, [
            SearchHistoryEntry(keyword: "晴天", recordedAt: storeBaseDate.addingTimeInterval(150)),
            SearchHistoryEntry(keyword: "稻香", recordedAt: storeBaseDate.addingTimeInterval(100)),
        ])

        // 持久化写新格式 `[SearchHistoryEntry]`（Envelope payload）。
        let raw = await files.raw(searchHistoryPath)
        let data = try XCTUnwrap(raw)
        let envelope = try JSONDecoder().decode(Envelope<[SearchHistoryEntry]>.self, from: data)
        XCTAssertEqual(envelope.payload, entries)

        // 新实例重载：日期原样保留。
        let reloaded = LibraryStore(files: files, path: searchHistoryPath,
                                    now: { storeBaseDate.addingTimeInterval(9_999) })
        let reloadedHistory = await reloaded.searchHistory()
        let reloadedEntries = await reloaded.searchHistoryEntries()
        XCTAssertEqual(reloadedHistory, ["晴天", "稻香"])
        XCTAssertEqual(reloadedEntries, entries)
    }

    func testLegacyStringPayloadBackfillsDatesNewestToOldest() async throws {
        let files = MemoryFileStore()
        // 旧格式（迁移器/旧版）：`[String]`，无日期。
        try await JSONFileStore(files: files).save(["旧词一", "旧词二", "旧词三"], to: searchHistoryPath)
        let clock = LibraryStoreClock(storeBaseDate)
        let store = LibraryStore(files: files, path: searchHistoryPath, now: { clock.now() })

        let history = await store.searchHistory()
        XCTAssertEqual(history, ["旧词一", "旧词二", "旧词三"], "旧 [String] 仍可读")

        let entries = await store.searchHistoryEntries()
        let step = HeartbeatPolicies.searchBackfillStepDays * HeartbeatPolicies.secondsPerDay
        XCTAssertEqual(entries, [
            SearchHistoryEntry(keyword: "旧词一", recordedAt: storeBaseDate),
            SearchHistoryEntry(keyword: "旧词二", recordedAt: storeBaseDate.addingTimeInterval(-step)),
            SearchHistoryEntry(keyword: "旧词三", recordedAt: storeBaseDate.addingTimeInterval(-step * 2)),
        ], "最新=now，越旧每项 -1.5 天")
        XCTAssertEqual(HeartbeatPolicies.searchBackfillStepDays, 1.5)
        XCTAssertEqual(HeartbeatPolicies.searchBackfillMaxDays, 30.0)
    }

    func testLegacyBackfillCapAndTwentyLimit() async throws {
        let now = storeBaseDate
        let keys = (0..<25).map { "h\($0)" }
        let backfilled = LibraryRules.backfilledSearchHistory(keys, now: now)
        let step = HeartbeatPolicies.searchBackfillStepDays * HeartbeatPolicies.secondsPerDay
        let cap = HeartbeatPolicies.searchBackfillMaxDays * HeartbeatPolicies.secondsPerDay
        XCTAssertEqual(backfilled.count, 25)
        XCTAssertEqual(backfilled[19].recordedAt, now.addingTimeInterval(-step * 19))
        XCTAssertEqual(backfilled[20].recordedAt, now.addingTimeInterval(-cap), "第 21 项起封顶 30 天")
        XCTAssertEqual(backfilled[24].recordedAt, now.addingTimeInterval(-cap), "封顶 30 天不再变旧")

        // 旧载荷超过 20 条：读入截断到 20（保持「最新在前」），日期按截断后的列表序回填。
        let files = MemoryFileStore()
        try await JSONFileStore(files: files).save(keys, to: searchHistoryPath)
        let store = LibraryStore(files: files, path: searchHistoryPath, now: { now })
        let history = await store.searchHistory()
        let entries = await store.searchHistoryEntries()
        XCTAssertEqual(history, Array(keys.prefix(SearchPagingPolicy.historyLimit)))
        XCTAssertEqual(entries.count, SearchPagingPolicy.historyLimit)
        XCTAssertEqual(entries[0].recordedAt, now)
        XCTAssertEqual(entries[19].recordedAt, now.addingTimeInterval(-step * 19))
    }

    func testLegacyMigrationStyleStringPayloadReadableAndUpgradedOnNextWrite() async throws {
        let files = MemoryFileStore()
        // 与 `MigrationEngine` 写搜索历史同格式：JSONFileStore + `[String]`。
        try await JSONFileStore(files: files).save(["迁移旧词", "更旧词"], to: searchHistoryPath)
        let clock = LibraryStoreClock(storeBaseDate)
        let store = LibraryStore(files: files, path: searchHistoryPath, now: { clock.now() })

        let initial = await store.searchHistoryEntries()
        let step = HeartbeatPolicies.searchBackfillStepDays * HeartbeatPolicies.secondsPerDay
        XCTAssertEqual(initial, [
            SearchHistoryEntry(keyword: "迁移旧词", recordedAt: storeBaseDate),
            SearchHistoryEntry(keyword: "更旧词", recordedAt: storeBaseDate.addingTimeInterval(-step)),
        ])

        clock.advance(by: 60)
        await store.recordSearch("新词")
        let upgraded = await store.searchHistoryEntries()
        XCTAssertEqual(upgraded, [
            SearchHistoryEntry(keyword: "新词", recordedAt: storeBaseDate.addingTimeInterval(60)),
            SearchHistoryEntry(keyword: "迁移旧词", recordedAt: storeBaseDate),
            SearchHistoryEntry(keyword: "更旧词", recordedAt: storeBaseDate.addingTimeInterval(-step)),
        ])

        // 写回后落盘为新格式（旧 [String] 可读 → 下一次写升级）；重载日期不丢。
        let raw = await files.raw(searchHistoryPath)
        let data = try XCTUnwrap(raw)
        let envelope = try JSONDecoder().decode(Envelope<[SearchHistoryEntry]>.self, from: data)
        XCTAssertEqual(envelope.payload, upgraded)
        let reloaded = LibraryStore(files: files, path: searchHistoryPath,
                                    now: { storeBaseDate.addingTimeInterval(100) })
        let reloadedEntries = await reloaded.searchHistoryEntries()
        XCTAssertEqual(reloadedEntries, upgraded)
    }

    func testLegacyStringBackupRecoversWhenMainIsCorrupt() async throws {
        let files = MemoryFileStore()
        await files.put(searchHistoryPath, Data("{ 坏掉的主文件".utf8))
        try await JSONFileStore(files: files).save(["备份旧词"],
                                                   to: JSONFileStore.backupPath(for: searchHistoryPath))
        let store = LibraryStore(files: files, path: searchHistoryPath, now: { storeBaseDate })
        let history = await store.searchHistory()
        let entries = await store.searchHistoryEntries()
        XCTAssertEqual(history, ["备份旧词"], "主文件坏、备份为旧 [String] → 仍能恢复")
        XCTAssertEqual(entries, [SearchHistoryEntry(keyword: "备份旧词", recordedAt: storeBaseDate)])
    }

    func testDatedEntriesCapAtTwentyNewestFirstAndClear() async throws {
        let files = MemoryFileStore()
        let clock = LibraryStoreClock(storeBaseDate)
        let store = LibraryStore(files: files, path: searchHistoryPath, now: { clock.now() })

        for index in 0..<25 {
            await store.recordSearch("d\(index)")
            clock.advance(by: 10)
        }
        let entries = await store.searchHistoryEntries()
        let history = await store.searchHistory()
        let count = await store.searchHistoryCount()
        XCTAssertEqual(count, SearchPagingPolicy.historyLimit)
        XCTAssertEqual(entries.count, 20)
        XCTAssertEqual(history, (5...24).reversed().map { "d\($0)" }, "最新在前、20 条上限")
        XCTAssertEqual(entries.first?.keyword, "d24")
        XCTAssertEqual(entries.first?.recordedAt, storeBaseDate.addingTimeInterval(24 * 10))
        XCTAssertEqual(entries.last?.keyword, "d5")
        XCTAssertEqual(entries.last?.recordedAt, storeBaseDate.addingTimeInterval(5 * 10))

        // 去重：大小写不敏感，保留最新写法与时间。
        let dedupeFiles = MemoryFileStore()
        let dedupeClock = LibraryStoreClock(storeBaseDate)
        let dedupeStore = LibraryStore(files: dedupeFiles, path: searchHistoryPath,
                                       now: { dedupeClock.now() })
        await dedupeStore.recordSearch("Hello")
        dedupeClock.advance(by: 10)
        await dedupeStore.recordSearch("World")
        dedupeClock.advance(by: 10)
        await dedupeStore.recordSearch("hello")
        let deduped = await dedupeStore.searchHistoryEntries()
        let dedupedKeywords = await dedupeStore.searchHistory()
        XCTAssertEqual(dedupedKeywords, ["hello", "World"])
        XCTAssertEqual(deduped.count, 2)
        XCTAssertEqual(deduped[0].recordedAt, storeBaseDate.addingTimeInterval(20))

        // 清空：entries/字符串/计数全空，落盘新格式空数组，重载为空。
        await store.clearSearchHistory()
        let clearedEntries = await store.searchHistoryEntries()
        let clearedHistory = await store.searchHistory()
        let clearedCount = await store.searchHistoryCount()
        XCTAssertEqual(clearedEntries, [])
        XCTAssertEqual(clearedHistory, [])
        XCTAssertEqual(clearedCount, 0)
        let raw = await files.raw(searchHistoryPath)
        let data = try XCTUnwrap(raw)
        let envelope = try JSONDecoder().decode(Envelope<[SearchHistoryEntry]>.self, from: data)
        XCTAssertEqual(envelope.payload, [])
        let reloaded = LibraryStore(files: files, path: searchHistoryPath)
        let reloadedEntries = await reloaded.searchHistoryEntries()
        let reloadedCount = await reloaded.searchHistoryCount()
        XCTAssertEqual(reloadedEntries, [])
        XCTAssertEqual(reloadedCount, 0)
    }

    /// `MigrationEngine` 仍写 `[String]`（`Data/SearchHistory.json`）：`LibraryStore` 兼容读回并按列表序回填日期。
    func testMigrationEngineStringPayloadIsReadableWithBackfilledDates() async throws {
        let files = MemoryFileStore()
        let legacy = MigrationLegacyStub(
            files: [LegacyLayout.searchHistory: Data(#"["迁移一","迁移二"]"#.utf8)])
        let engine = MigrationEngine(files: files, legacy: legacy,
                                     preferences: MigrationEmptyPrefs())
        let report = await engine.run()
        XCTAssertEqual(report.category(.searchHistory)?.status, "ok")
        XCTAssertEqual(report.category(.searchHistory)?.read, 2)

        // 迁移产物 = JSONFileStore Envelope + `[String]`（迁移器不写日期；M9 对齐前的兼容口径）。
        let raw = await files.raw(searchHistoryPath)
        let data = try XCTUnwrap(raw)
        let migrated = try JSONDecoder().decode(Envelope<[String]>.self, from: data)
        XCTAssertEqual(migrated.payload, ["迁移一", "迁移二"])

        let store = LibraryStore(files: files, path: searchHistoryPath, now: { storeBaseDate })
        let history = await store.searchHistory()
        let entries = await store.searchHistoryEntries()
        let step = HeartbeatPolicies.searchBackfillStepDays * HeartbeatPolicies.secondsPerDay
        XCTAssertEqual(history, ["迁移一", "迁移二"])
        XCTAssertEqual(entries, [
            SearchHistoryEntry(keyword: "迁移一", recordedAt: storeBaseDate),
            SearchHistoryEntry(keyword: "迁移二", recordedAt: storeBaseDate.addingTimeInterval(-step)),
        ])
    }
}
