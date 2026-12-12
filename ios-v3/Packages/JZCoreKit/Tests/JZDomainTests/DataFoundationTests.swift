import Foundation
import XCTest
@testable import JZCore
@testable import JZDomain

private actor FlakyFileStore: FileStore {
    private var storage: [String: Data]
    private(set) var writtenPaths: [String] = []
    private var failingWrites: Set<String> = []

    init(storage: [String: Data] = [:]) {
        self.storage = storage
    }

    func read(at path: String) async throws(AppFailure) -> Data {
        guard let data = storage[path] else { throw AppFailure.fileMissing }
        return data
    }

    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure) {
        if failingWrites.contains(path) { throw AppFailure.diskFull }
        storage[path] = data
        writtenPaths.append(path)
    }

    func remove(at path: String) async throws(AppFailure) {
        guard storage.removeValue(forKey: path) != nil else { throw AppFailure.fileMissing }
    }

    func failWrites(_ paths: Set<String>) { failingWrites = paths }
    func raw(_ path: String) -> Data? { storage[path] }
    func put(_ path: String, _ data: Data) { storage[path] = data }
}

private actor ChangeCollector {
    private(set) var changes: [SettingsChange] = []
    func append(_ change: SettingsChange) { changes.append(change) }
}

final class JSONFileStoreTests: XCTestCase {
    func testSaveThenLoadReturnsPayload() async throws {
        let files = FlakyFileStore()
        let store = JSONFileStore(files: files)
        try await store.save(["a": 1, "b": 2], to: "Data/Sample.json")

        let outcome = await store.load([String: Int].self, from: "Data/Sample.json")
        guard case .loaded(let payload) = outcome else {
            return XCTFail("应读到 payload，实际 \(outcome)")
        }
        XCTAssertEqual(payload, ["a": 1, "b": 2])
    }

    func testLoadMissingFileIsEmpty() async {
        let store = JSONFileStore(files: FlakyFileStore())
        let outcome = await store.load([String].self, from: "Data/None.json")
        guard case .empty = outcome else { return XCTFail("缺文件应返回 empty") }
    }

    func testFailedMainWriteKeepsPreviousContent() async throws {
        let files = FlakyFileStore()
        let store = JSONFileStore(files: files)
        try await store.save(["version": 1], to: "Data/Sample.json")
        await files.failWrites(["Data/Sample.json"])

        do {
            try await store.save(["version": 2], to: "Data/Sample.json")
            XCTFail("主文件写入失败必须抛错，不能静默")
        } catch {
            XCTAssertEqual(error, .diskFull)
        }
        await files.failWrites([])
        let outcome = await store.load([String: Int].self, from: "Data/Sample.json")
        guard case .loaded(let payload) = outcome else { return XCTFail("旧内容必须还在") }
        XCTAssertEqual(payload, ["version": 1])
    }

    func testCorruptMainRecoversFromBackup() async throws {
        let files = FlakyFileStore()
        let store = JSONFileStore(files: files)
        try await store.save(["version": 1], to: "Data/Sample.json")
        try await store.save(["version": 2], to: "Data/Sample.json")
        await files.put("Data/Sample.json", Data("{ 坏掉的 JSON".utf8))

        let outcome = await store.load([String: Int].self, from: "Data/Sample.json")
        guard case .recoveredFromBackup(let payload) = outcome else {
            return XCTFail("主文件坏了必须从 .bak 恢复，实际 \(outcome)")
        }
        XCTAssertEqual(payload, ["version": 1])
    }

    func testCorruptMainAndBackupIsUnrecoverable() async throws {
        let files = FlakyFileStore()
        let store = JSONFileStore(files: files)
        try await store.save(["version": 1], to: "Data/Sample.json")
        try await store.save(["version": 2], to: "Data/Sample.json")
        await files.put("Data/Sample.json", Data("坏".utf8))
        await files.put(JSONFileStore.backupPath(for: "Data/Sample.json"), Data("也坏".utf8))

        let outcome = await store.load([String: Int].self, from: "Data/Sample.json")
        guard case .unrecoverable(let failure) = outcome else {
            return XCTFail("主文件与备份都坏时应 unrecoverable")
        }
        XCTAssertEqual(failure, .decodeFailed)
    }

    func testNewerSchemaIsRejected() async {
        let files = FlakyFileStore()
        await files.put("Data/Sample.json", Data(#"{"schema":99,"savedAt":0,"payload":["a"]}"#.utf8))
        let store = JSONFileStore(files: files)

        let outcome = await store.load([String].self, from: "Data/Sample.json")
        guard case .unrecoverable(let failure) = outcome else {
            return XCTFail("更高 schema 必须明确报错，不能猜")
        }
        XCTAssertEqual(failure, .unknown("schema-newer"))
    }
}

final class SettingsStoreTests: XCTestCase {
    func testDefaultsBeforeAnySave() {
        let store = SettingsStore(files: FlakyFileStore())
        XCTAssertEqual(store.string(.appearance), "system")
        XCTAssertEqual(store.int(.lyricsCacheLimit), 200)
        XCTAssertEqual(store.int(.playbackCacheLimit), 50)
        XCTAssertEqual(store.int(.recognizeSeconds), 12)
        XCTAssertEqual(store.bool(.wifiOnlyDownload), true)
        XCTAssertEqual(store.string(.playMode), "listLoop")
    }

    func testSetPersistsAndReloads() async throws {
        let files = FlakyFileStore()
        let store = SettingsStore(files: files)
        store.set(.appearance, .string("dark"))
        store.set(.lyricsCacheLimit, .int(500))
        store.set(.lyricOffsetBySong, .intMap(["qq_1": 120]))
        try await store.flush()

        let reloaded = SettingsStore(files: files)
        await reloaded.load()
        XCTAssertEqual(reloaded.string(.appearance), "dark")
        XCTAssertEqual(reloaded.int(.lyricsCacheLimit), 500)
        XCTAssertEqual(reloaded.intMap(.lyricOffsetBySong), ["qq_1": 120])
    }

    func testClampingOnSet() {
        let store = SettingsStore(files: FlakyFileStore())
        store.set(.lyricsCacheLimit, .int(99_999))
        XCTAssertEqual(store.int(.lyricsCacheLimit), 1000)
        store.set(.playbackCacheLimit, .int(1))
        XCTAssertEqual(store.int(.playbackCacheLimit), 5)
        store.set(.recognizeSeconds, .int(42))
        XCTAssertEqual(store.int(.recognizeSeconds), 12)
        store.set(.heartbeatOldShare, .double(5))
        XCTAssertEqual(store.double(.heartbeatOldShare), 0.6, accuracy: 0.0001)
    }

    func testTwoConsumersSeeSameValueAndChanges() async {
        let store = SettingsStore(files: FlakyFileStore())
        let collector = ChangeCollector()
        let token = store.observe { change in
            Task { await collector.append(change) }
        }

        let streamA = store.changes()
        let streamB = store.changes()
        store.set(.wifiOnlyDownload, .bool(false))

        var iteratorA = streamA.makeAsyncIterator()
        var iteratorB = streamB.makeAsyncIterator()
        let first = await iteratorA.next()
        let second = await iteratorB.next()
        XCTAssertEqual(first?.key, .wifiOnlyDownload)
        XCTAssertEqual(second?.value, .bool(false))
        XCTAssertEqual(store.bool(.wifiOnlyDownload), false)

        // 观察者回调是异步投递的，给它一个调度窗口
        for _ in 0..<20 where await collector.changes.isEmpty {
            await Task.yield()
        }
        let observed = await collector.changes
        XCTAssertEqual(observed.count, 1)
        XCTAssertEqual(observed.first?.value, .bool(false))
        store.removeObserver(token)
    }
}
