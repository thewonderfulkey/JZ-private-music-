import XCTest
import Foundation
import JZCore
@testable import JZDomain

private actor GenreFiles: FileStore {
    private var storage: [String: Data] = [:]

    func read(at path: String) async throws(AppFailure) -> Data {
        guard let data = storage[path] else { throw AppFailure.fileMissing }
        return data
    }

    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure) {
        storage[path] = data
    }

    func remove(at path: String) async throws(AppFailure) {
        storage[path] = nil
    }
}

private actor GenreTags: TagReadingPort {
    private var factsByPath: [String: LocalFileFacts] = [:]
    private var calls: [String] = []

    init(facts: [String: LocalFileFacts] = [:]) {
        factsByPath = facts
    }

    func facts(atPath path: String) async -> LocalFileFacts? {
        calls.append(path)
        return factsByPath[path]
    }

    func coverData(atPath path: String) async -> Data? { nil }

    func callCount() -> Int { calls.count }
}

private actor GenreLocator: LocalAudioLocating {
    private let url: URL?
    init(url: URL?) { self.url = url }
    func localURL(for track: TrackID) async -> URL? { url }
}

final class GenreStoreTests: XCTestCase {
    private let track = TrackID(platform: "qq", raw: "genre-1")
    private let path = "/tmp/genre-test.flac"

    func testLocalGenreReadsOnceAndCaches() async {
        let files = GenreFiles()
        let tags = GenreTags(facts: [path: LocalFileFacts(genre: "Rock", container: .flac)])
        let store = GenreStore(files: files, reader: tags,
                               locator: GenreLocator(url: URL(fileURLWithPath: path)))
        let first = await store.genres(for: track)
        let second = await store.genres(for: track)
        XCTAssertEqual(first, ["摇滚"])
        XCTAssertEqual(second, ["摇滚"])
        let calls = await tags.callCount()
        XCTAssertEqual(calls, 1, "本地 GENRE 命中后应走缓存，不重复读文件")
        let record = await store.record(for: track)
        XCTAssertEqual(record?.source, .localFile)
        XCTAssertEqual(record?.locked, false)
    }

    func testLocalUnknownGenreStaysUncategorized() async {
        let files = GenreFiles()
        let tags = GenreTags(facts: [path: LocalFileFacts(genre: "Vocal", container: .flac)])
        let store = GenreStore(files: files, reader: tags,
                               locator: GenreLocator(url: URL(fileURLWithPath: path)))
        let result = await store.genres(for: track)
        XCTAssertEqual(result, [])
        XCTAssertEqual(GenreVocabulary.display(result), ["未分类"])
    }

    func testUserGenresLockNormalizeAndBlockExternal() async {
        let files = GenreFiles()
        let tags = GenreTags(facts: [path: LocalFileFacts(genre: "Rock", container: .flac)])
        let store = GenreStore(files: files, reader: tags,
                               locator: GenreLocator(url: URL(fileURLWithPath: path)))
        let saved = await store.setUserGenres(["Jazz", "国风", "Pop", "Blues"], for: track)
        XCTAssertEqual(saved, ["爵士", "国风", "流行"])
        let record = await store.record(for: track)
        XCTAssertEqual(record?.source, .user)
        XCTAssertEqual(record?.locked, true)
        let applied = await store.storeExternal(["Rock"], source: .itunes, for: track)
        XCTAssertFalse(applied, "用户锁定后外部补全不得覆盖")
        let current = await store.genres(for: track)
        XCTAssertEqual(current, ["爵士", "国风", "流行"])
        let invalid = await store.setUserGenres(["NotAGenre"], for: track)
        XCTAssertEqual(invalid, ["爵士", "国风", "流行"], "归一化为空时不得清掉已有标签")
    }

    func testExternalOnlyFillsWhenEmpty() async {
        let files = GenreFiles()
        let store = GenreStore(files: files)
        let first = await store.storeExternal(["Rock", "Pop"], source: .itunes, for: track)
        XCTAssertTrue(first)
        let genres = await store.genres(for: track)
        XCTAssertEqual(genres, ["摇滚", "流行"])
        let second = await store.storeExternal(["Jazz"], source: .lastFM, for: track)
        XCTAssertFalse(second, "已有标签后外部来源不得覆盖")
        let record = await store.record(for: track)
        XCTAssertEqual(record?.source, .itunes)
    }

    func testEmptyExternalRecordsCheckWithoutOverwriting() async {
        let files = GenreFiles()
        let tags = GenreTags(facts: [path: LocalFileFacts(genre: "Blues", container: .flac)])
        let store = GenreStore(files: files, reader: tags,
                               locator: GenreLocator(url: URL(fileURLWithPath: path)))
        let applied = await store.storeExternal(["Vocal"], source: .itunes, for: track)
        XCTAssertFalse(applied)
        let genres = await store.genres(for: track)
        XCTAssertEqual(genres, ["蓝调"], "空外部结果不得挡住本地 GENRE")
    }

    func testClearUserLockRestoresLocalGenre() async {
        let files = GenreFiles()
        let tags = GenreTags(facts: [path: LocalFileFacts(genre: "Rock", container: .flac)])
        let store = GenreStore(files: files, reader: tags,
                               locator: GenreLocator(url: URL(fileURLWithPath: path)))
        _ = await store.setUserGenres(["Jazz"], for: track)
        let locked = await store.genres(for: track)
        XCTAssertEqual(locked, ["爵士"])
        await store.clearUserLock(for: track)
        let cleared = await store.record(for: track)
        XCTAssertNil(cleared)
        let restored = await store.genres(for: track)
        XCTAssertEqual(restored, ["摇滚"])
        let calls = await tags.callCount()
        XCTAssertEqual(calls, 1, "锁定期间不读本地文件；解除锁定后的读取才回退本地 GENRE")
    }

    func testPersistsAcrossStoreInstances() async {
        let files = GenreFiles()
        let first = GenreStore(files: files)
        _ = await first.setUserGenres(["Pop"], for: track)
        let second = GenreStore(files: files)
        let genres = await second.genres(for: track)
        XCTAssertEqual(genres, ["流行"])
        let record = await second.record(for: track)
        XCTAssertEqual(record?.source, .user)
        XCTAssertEqual(record?.locked, true)
    }

    func testUserSourceCannotBeSetThroughExternal() async {
        let files = GenreFiles()
        let store = GenreStore(files: files)
        let applied = await store.storeExternal(["Rock"], source: .user, for: track)
        XCTAssertFalse(applied)
        let genres = await store.genres(for: track)
        XCTAssertEqual(genres, [])
    }
}
