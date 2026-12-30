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
    private let rateLimited: Bool

    init(_ results: [GenreLookupResult?], rateLimited: Bool = false) {
        self.results = results
        self.rateLimited = rateLimited
    }

    func lookup(_ seed: GenreLookupSeed) async -> GenreLookupResult? {
        await lookupOutcome(seed).result
    }

    func lookupOutcome(_ seed: GenreLookupSeed) async -> GenreLookupOutcome {
        calls.append(seed)
        if rateLimited { return GenreLookupOutcome(rateLimited: true) }
        guard !results.isEmpty else { return GenreLookupOutcome() }
        return GenreLookupOutcome(result: results.removeFirst())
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
        let first = await store.cachedGenres(for: track)
        let second = await store.cachedGenres(for: track)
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
        let result = await store.cachedGenres(for: track)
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
        let result = await store.cachedGenres(for: track)
        XCTAssertEqual(result, [])
        XCTAssertEqual(GenreVocabulary.display(result), ["未分类"])
    }

    /// T89：旧手动锁定/手动来源记录在加载迁移时一次性丢弃，回到自动（本地 GENRE 重新生效）。
    func testLegacyManualLockedRecordsMigrateToAutomatic() async {
        let files = GenreFiles()
        let legacy = """
        {"schema":1,"savedAt":0,"payload":{
          "qq_genre-1":{"tags":["爵士"],"source":"user","locked":true},
          "qq_genre-2":{"tags":["流行"],"source":"itunes","locked":false},
          "qq_genre-3":{"tags":["摇滚"],"source":"localFile","locked":true}
        }}
        """
        do {
            try await files.writeAtomically(Data(legacy.utf8), to: GenrePolicies.storePath)
        } catch {
            XCTFail("预置旧 GenreStore 失败：\(error)")
        }
        let tags = GenreTags(facts: [path: LocalFileFacts(genre: "Rock", container: .flac)])
        let store = GenreStore(files: files, reader: tags,
                               locator: GenreLocator(url: URL(fileURLWithPath: path)))
        let manual = await store.record(for: track)
        XCTAssertNil(manual, "旧手动来源记录必须丢弃")
        let lockedLocal = await store.record(for: TrackID(platform: "qq", raw: "genre-3"))
        XCTAssertNil(lockedLocal, "旧 locked 记录必须丢弃")
        let kept = await store.record(for: TrackID(platform: "qq", raw: "genre-2"))
        XCTAssertEqual(kept?.tags, ["流行"], "自动来源记录保留")
        let restored = await store.cachedGenres(for: track)
        XCTAssertEqual(restored, ["摇滚"], "丢弃手动记录后回到本地 GENRE 自动结果")
        let all = try? await files.read(at: GenrePolicies.storePath)
        let text = all.flatMap { String(data: $0, encoding: .utf8) } ?? ""
        XCTAssertFalse(text.contains("\"source\":\"user\""), "迁移结果不得再含手动来源")
        XCTAssertFalse(text.contains("\"locked\":true"), "迁移结果不得再含锁定记录")
    }

    func testExternalSupplementsWithoutRemovingExisting() async {
        let files = GenreFiles()
        let store = GenreStore(files: files)
        let first = await store.storeExternal(["Rock", "Pop"], source: .itunes, for: track)
        XCTAssertTrue(first)
        let genres = await store.cachedGenres(for: track)
        XCTAssertEqual(genres, ["摇滚", "流行"])
        let second = await store.storeExternal(["Jazz"], source: .lastFM, for: track)
        XCTAssertTrue(second, "外部只补缺/加标签：已有标签保留并追加新标签")
        let merged = await store.cachedGenres(for: track)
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
        let first = await store.enrichIfNeeded(for: track, seed: seed)
        XCTAssertEqual(first.tags, ["摇滚", "流行"])
        XCTAssertTrue(first.didLookup)
        let record = await store.record(for: track)
        XCTAssertEqual(record?.source, .localFile)
        XCTAssertEqual(record?.externalSource, .itunes)
        XCTAssertNotNil(record?.externalCheckedAt)
        let callsAfterFirst = await stub.callCount()
        XCTAssertEqual(callsAfterFirst, 1)

        // 同一会话内再次加载不重复请求（会话去重）。
        _ = await store.enrichIfNeeded(for: track, seed: seed)
        let callsAfterSecond = await stub.callCount()
        XCTAssertEqual(callsAfterSecond, 1)

        // 新实例、未过 TTL：不重复请求。
        let fresh = GenreStore(files: files, reader: tags, locator: locator,
                               lookups: [stub], now: { clock.now })
        _ = await fresh.enrichIfNeeded(for: track, seed: seed)
        let callsBeforeTTL = await stub.callCount()
        XCTAssertEqual(callsBeforeTTL, 1)

        // 过 TTL 且标签仍不足 5 个：补查一次并追加。
        clock.now = clock.now.addingTimeInterval(GenrePolicies.externalRefreshInterval + 1)
        let afterTTL = await fresh.enrichIfNeeded(for: track, seed: seed)
        XCTAssertEqual(afterTTL.tags, ["摇滚", "流行", "爵士"])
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
        let outcome = await store.enrichIfNeeded(for: track, seed: seed)
        XCTAssertEqual(outcome.tags, ["摇滚", "华语流行", "华语", "治愈", "钢琴", "2000年代"])
        XCTAssertGreaterThanOrEqual(outcome.tags.count, GenrePolicies.targetMinimumTags)
        let record = await store.record(for: track)
        XCTAssertEqual(record?.releaseYear, 2003)
        XCTAssertEqual(record?.externalSource, .itunes)
        _ = await store.enrichIfNeeded(for: track, seed: seed)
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
        let outcome = await store.enrichIfNeeded(for: track, seed: seed)
        XCTAssertEqual(outcome.tags, ["流行", "2000年代", "华语"],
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

    func testCachedReadAndCoveredTrackNeverCallLookup() async {
        let files = GenreFiles()
        let stub = GenreLookupStub([GenreLookupResult(tags: ["Pop"], source: .itunes)])
        let store = GenreStore(files: files, lookups: [stub])
        _ = await store.cachedGenres(for: track)
        let cachedCalls = await stub.callCount()
        XCTAssertEqual(cachedCalls, 0, "只读缓存不触发外部补全")
        _ = await store.storeExternal(["Mandopop", "Mandarin", "healing", "piano"],
                                      source: .itunes, for: track, releaseYear: 2003)
        let covered = await store.enrichIfNeeded(for: track, seed: seed)
        XCTAssertFalse(covered.didLookup, "已达目标线不再触发外部补全")
        let coveredCalls = await stub.callCount()
        XCTAssertEqual(coveredCalls, 0)
    }

    func testFailedLookupNotRetriedInSameSession() async {
        let files = GenreFiles()
        let stub = GenreLookupStub([nil, nil])
        let store = GenreStore(files: files, lookups: [stub])
        _ = await store.enrichIfNeeded(for: track, seed: seed)
        _ = await store.enrichIfNeeded(for: track, seed: seed)
        let calls = await stub.callCount()
        XCTAssertEqual(calls, 1, "同一会话失败不重复请求")
    }

    func testRateLimitedStopsRemainingProvidersAndReports() async {
        let files = GenreFiles()
        let limited = GenreLookupStub([], rateLimited: true)
        let later = GenreLookupStub([GenreLookupResult(tags: ["Pop"], source: .itunes)])
        let store = GenreStore(files: files, lookups: [limited, later])
        let outcome = await store.enrichIfNeeded(for: track, seed: seed)
        XCTAssertTrue(outcome.rateLimited, "403/429 必须回报给后台队列立即停")
        XCTAssertTrue(outcome.didLookup)
        let limitedCalls = await limited.callCount()
        XCTAssertEqual(limitedCalls, 1)
        let laterCalls = await later.callCount()
        XCTAssertEqual(laterCalls, 0, "限流后不得继续打后续来源")
        let record = await store.record(for: track)
        XCTAssertNil(record, "限流结果不写检查时间/空记录")
        _ = await store.enrichIfNeeded(for: track, seed: seed)
        let limitedCallsAfter = await limited.callCount()
        XCTAssertEqual(limitedCallsAfter, 1, "同会话限流后不重复打")
    }

    func testNoResultRecordsCheckTimeAndSkipsFreshStoreWithinTTL() async {
        let files = GenreFiles()
        let clock = GenreClock(Date(timeIntervalSince1970: 0))
        let stub = GenreLookupStub([nil, nil])
        let store = GenreStore(files: files, lookups: [stub], now: { clock.now })
        let outcome = await store.enrichIfNeeded(for: track, seed: seed)
        XCTAssertEqual(outcome.tags, [])
        XCTAssertTrue(outcome.didLookup)
        let record = await store.record(for: track)
        XCTAssertEqual(record?.source, .auto)
        XCTAssertNotNil(record?.externalCheckedAt)
        let fresh = GenreStore(files: files, lookups: [stub], now: { clock.now })
        _ = await fresh.enrichIfNeeded(for: track, seed: seed)
        let calls = await stub.callCount()
        XCTAssertEqual(calls, 1, "无结果也记检查时间：TTL 内新实例不再请求")
    }

    func testEmptyExternalRecordsCheckWithoutOverwriting() async {
        let files = GenreFiles()
        let tags = GenreTags(facts: [path: LocalFileFacts(genre: "Blues", container: .flac)])
        let store = GenreStore(files: files, reader: tags,
                               locator: GenreLocator(url: URL(fileURLWithPath: path)))
        let applied = await store.storeExternal(["Vocal"], source: .itunes, for: track)
        XCTAssertFalse(applied)
        let genres = await store.cachedGenres(for: track)
        XCTAssertEqual(genres, ["蓝调"], "空外部结果不得挡住本地 GENRE")
    }

    func testPersistsAcrossStoreInstances() async {
        let files = GenreFiles()
        let first = GenreStore(files: files)
        _ = await first.storeExternal(["Pop"], source: .itunes, for: track)
        let second = GenreStore(files: files)
        let genres = await second.cachedGenres(for: track)
        XCTAssertEqual(genres, ["流行"])
        let record = await second.record(for: track)
        XCTAssertEqual(record?.source, .itunes)
        XCTAssertEqual(record?.locked, false)
    }

    func testUserSourceCannotBeSetThroughExternal() async {
        let files = GenreFiles()
        let store = GenreStore(files: files)
        let applied = await store.storeExternal(["Rock"], source: .user, for: track)
        XCTAssertFalse(applied)
        let genres = await store.cachedGenres(for: track)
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
