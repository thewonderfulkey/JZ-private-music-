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

private final class GenreClock: @unchecked Sendable {
    var now: Date
    init(_ now: Date) { self.now = now }
}

private actor GenreLookupStub: GenreLookupProviding {
    private var results: [GenreLookupResult?]
    private var calls: [GenreLookupSeed] = []

    init(_ results: [GenreLookupResult?]) {
        self.results = results
    }

    func lookup(_ seed: GenreLookupSeed) async -> GenreLookupResult? {
        calls.append(seed)
        guard !results.isEmpty else { return nil }
        return results.removeFirst()
    }

    func callCount() -> Int { calls.count }
}

final class GenreStoreTests: XCTestCase {
    private let track = TrackID(platform: "qq", raw: "genre-1")
    private let path = "/tmp/genre-test.flac"
    private let seed = GenreLookupSeed(title: "晴天", artists: ["周杰伦"], album: "叶惠美", duration: 269)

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

    func testLocalYearBecomesDecadeTag() async {
        let files = GenreFiles()
        let tags = GenreTags(facts: [path: LocalFileFacts(genre: "Rock", year: 2003, container: .flac)])
        let store = GenreStore(files: files, reader: tags,
                               locator: GenreLocator(url: URL(fileURLWithPath: path)))
        let result = await store.genres(for: track)
        XCTAssertEqual(result, ["摇滚", "2000年代"])
        let record = await store.record(for: track)
        XCTAssertEqual(record?.releaseYear, 2003)
        XCTAssertEqual(record?.source, .localFile)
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

    func testExternalSupplementsWithoutRemovingExisting() async {
        let files = GenreFiles()
        let store = GenreStore(files: files)
        let first = await store.storeExternal(["Rock", "Pop"], source: .itunes, for: track)
        XCTAssertTrue(first)
        let genres = await store.genres(for: track)
        XCTAssertEqual(genres, ["摇滚", "流行"])
        let second = await store.storeExternal(["Jazz"], source: .lastFM, for: track)
        XCTAssertTrue(second, "外部只补缺/加标签：已有标签保留并追加新标签")
        let merged = await store.genres(for: track)
        XCTAssertEqual(merged, ["摇滚", "流行", "爵士"])
        let record = await store.record(for: track)
        XCTAssertEqual(record?.source, .itunes)
        XCTAssertEqual(record?.externalSource, .lastFM)
    }

    func testExternalEnrichmentMergesLocalAndITunesAndRespectsTTL() async {
        let files = GenreFiles()
        let clock = GenreClock(Date(timeIntervalSince1970: 0))
        let tags = GenreTags(facts: [path: LocalFileFacts(genre: "Rock", container: .flac)])
        let locator = GenreLocator(url: URL(fileURLWithPath: path))
        let stub = GenreLookupStub([
            GenreLookupResult(tags: ["Pop"], source: .itunes),
            GenreLookupResult(tags: ["Jazz"], source: .itunes),
        ])
        let store = GenreStore(files: files, reader: tags, locator: locator,
                               lookups: [stub], now: { clock.now })
        let first = await store.genres(for: track, seed: seed)
        XCTAssertEqual(first, ["摇滚", "流行"])
        let record = await store.record(for: track)
        XCTAssertEqual(record?.source, .localFile)
        XCTAssertEqual(record?.externalSource, .itunes)
        XCTAssertNotNil(record?.externalCheckedAt)
        let callsAfterFirst = await stub.callCount()
        XCTAssertEqual(callsAfterFirst, 1)

        // 同一会话内再次加载不重复请求（会话去重）。
        _ = await store.genres(for: track, seed: seed)
        let callsAfterSecond = await stub.callCount()
        XCTAssertEqual(callsAfterSecond, 1)

        // 新实例、未过 TTL：不重复请求。
        let fresh = GenreStore(files: files, reader: tags, locator: locator,
                               lookups: [stub], now: { clock.now })
        _ = await fresh.genres(for: track, seed: seed)
        let callsBeforeTTL = await stub.callCount()
        XCTAssertEqual(callsBeforeTTL, 1)

        // 过 TTL 且标签仍不足 5 个：补查一次并追加。
        clock.now = clock.now.addingTimeInterval(GenrePolicies.externalRefreshInterval + 1)
        let afterTTL = await fresh.genres(for: track, seed: seed)
        XCTAssertEqual(afterTTL, ["摇滚", "流行", "爵士"])
        let callsAfterTTL = await stub.callCount()
        XCTAssertEqual(callsAfterTTL, 2)
    }

    func testExternalEnrichmentStopsAtFiveTagsWithoutRepeat() async {
        let files = GenreFiles()
        let tags = GenreTags(facts: [path: LocalFileFacts(genre: "Rock", container: .flac)])
        let stub = GenreLookupStub([
            GenreLookupResult(tags: ["Mandopop", "Mandarin", "healing", "piano"],
                              releaseYear: 2003, source: .itunes),
        ])
        let store = GenreStore(files: files, reader: tags,
                               locator: GenreLocator(url: URL(fileURLWithPath: path)),
                               lookups: [stub])
        let result = await store.genres(for: track, seed: seed)
        XCTAssertEqual(result, ["摇滚", "华语流行", "华语", "治愈", "钢琴", "2000年代"])
        XCTAssertGreaterThanOrEqual(result.count, GenrePolicies.targetMinimumTags)
        let record = await store.record(for: track)
        XCTAssertEqual(record?.releaseYear, 2003)
        XCTAssertEqual(record?.externalSource, .itunes)
        _ = await store.genres(for: track, seed: seed)
        let calls = await stub.callCount()
        XCTAssertEqual(calls, 1, "已达目标线后不再请求外部")
    }

    func testMultipleExternalSourcesMergeUntilCoreCoverage() async {
        let files = GenreFiles()
        let itunes = GenreLookupStub([
            GenreLookupResult(tags: ["Pop"], releaseYear: 2003, source: .itunes),
        ])
        let qq = GenreLookupStub([
            GenreLookupResult(tags: ["国语"], source: .qq),
        ])
        let kugou = GenreLookupStub([
            GenreLookupResult(tags: ["国语"], source: .kugou),
        ])
        let store = GenreStore(files: files, lookups: [itunes, qq, kugou])
        let result = await store.genres(for: track, seed: seed)
        XCTAssertEqual(result, ["流行", "2000年代", "华语"],
                       "iTunes 给曲风+年代，QQ 给语种；曲风+语种+年代齐了即停")
        let record = await store.record(for: track)
        XCTAssertEqual(record?.externalSource, .qq)
        XCTAssertEqual(record?.externalSources, [.itunes, .qq])
        let kugouCalls = await kugou.callCount()
        XCTAssertEqual(kugouCalls, 0, "已具备基础覆盖后不再多打平台接口")
        let qqCalls = await qq.callCount()
        XCTAssertEqual(qqCalls, 1)
    }

    func testExternalSourcesDisplayListWithoutLosingSingleSource() async {
        let files = GenreFiles()
        let store = GenreStore(files: files)
        _ = await store.storeExternal(["Pop"], source: .itunes, for: track)
        _ = await store.storeExternal(["国语"], source: .qq, for: track)
        let record = await store.record(for: track)
        XCTAssertEqual(record?.externalSources, [.itunes, .qq])
        XCTAssertEqual(record?.source, .itunes, "首个外部来源仍是主来源")
        XCTAssertEqual(record?.externalSource, .qq, "最近一次补入来源保留")
    }

    func testLockedOrUnseededTrackNeverCallsLookup() async {
        let files = GenreFiles()
        let stub = GenreLookupStub([GenreLookupResult(tags: ["Pop"], source: .itunes)])
        let store = GenreStore(files: files, lookups: [stub])
        _ = await store.genres(for: track)
        let unseededCalls = await stub.callCount()
        XCTAssertEqual(unseededCalls, 0, "没有录音种子不触发外部补全")
        _ = await store.setUserGenres(["Rock"], for: track)
        let locked = await store.genres(for: track, seed: seed)
        XCTAssertEqual(locked, ["摇滚"])
        let lockedCalls = await stub.callCount()
        XCTAssertEqual(lockedCalls, 0, "用户锁定后不触发外部补全")
    }

    func testFailedLookupNotRetriedInSameSession() async {
        let files = GenreFiles()
        let stub = GenreLookupStub([nil, nil])
        let store = GenreStore(files: files, lookups: [stub])
        _ = await store.genres(for: track, seed: seed)
        _ = await store.genres(for: track, seed: seed)
        let calls = await stub.callCount()
        XCTAssertEqual(calls, 1, "同一会话失败不重复请求")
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

    func testDecodesLegacyGenreRecordWithoutNewFields() throws {
        let legacy = """
        {"schema":1,"savedAt":0,"payload":{"qq_genre-1":{"tags":["摇滚"],"source":"localFile","locked":false}}}
        """
        let envelope = try JSONDecoder().decode(Envelope<[String: GenreRecord]>.self,
                                                from: Data(legacy.utf8))
        XCTAssertEqual(envelope.payload["qq_genre-1"]?.tags, ["摇滚"])
        XCTAssertNil(envelope.payload["qq_genre-1"]?.externalCheckedAt)
        XCTAssertNil(envelope.payload["qq_genre-1"]?.releaseYear)
    }
}
