import XCTest
import JZCore
@testable import JZDomain

private actor MemoryLyricsFileStore: FileStore {
    private var files: [String: Data] = [:]

    func read(at path: String) async throws(AppFailure) -> Data {
        guard let data = files[path] else { throw AppFailure.fileMissing }
        return data
    }

    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure) {
        files[path] = data
    }

    func remove(at path: String) async throws(AppFailure) {
        files[path] = nil
    }
}

final class LyricsCacheStoreTests: XCTestCase {
    private func entry(_ title: String, savedAt: Date,
                       identity: String = "晴天") -> LyricsCacheEntry {
        let ref = RecordingRef(title: identity, artists: ["周杰伦"], duration: 269)
        let document = LyricsDocument(
            lines: [LyricLine(startMs: 0, text: title)],
            source: .qq, alignment: nil, declaredDuration: 269
        )
        return LyricsCacheEntry(identity: ref, document: document, savedAt: savedAt)
    }

    func testStoredEntryComesBackWithIdentity() async {
        let files = MemoryLyricsFileStore()
        let cache = LyricsCacheStore(files: files)
        let track = TrackID(platform: "qq", raw: "abc")
        await cache.store(entry("第一版", savedAt: Date()), for: track)

        let hit = await cache.entry(for: track)
        XCTAssertEqual(hit?.document.lines.first?.text, "第一版")
        XCTAssertEqual(hit?.identity.title, "晴天")
    }

    func testClearEmptiesAndKeepsZeroCount() async {
        let files = MemoryLyricsFileStore()
        let cache = LyricsCacheStore(files: files)
        await cache.store(entry("a", savedAt: Date()), for: TrackID(platform: "qq", raw: "1"))
        await cache.store(entry("b", savedAt: Date()), for: TrackID(platform: "qq", raw: "2"))
        let before = await cache.count()
        XCTAssertEqual(before, 2)
        await cache.clear()
        let after = await cache.count()
        XCTAssertEqual(after, 0)
    }

    func testLimitEvictsOldestFirst() async {
        let files = MemoryLyricsFileStore()
        let settings = SettingsStore(files: files, path: "Data/Settings.json")
        settings.set(.lyricsCacheLimit, .int(50))
        let cache = LyricsCacheStore(files: files, settings: settings)
        let now = Date()
        for index in 0 ..< 51 {
            let track = TrackID(platform: "qq", raw: "\(index)")
            let savedAt = now.addingTimeInterval(TimeInterval(index - 100))
            await cache.store(entry("\(index)", savedAt: savedAt), for: track)
        }
        let count = await cache.count()
        XCTAssertEqual(count, 50, "超过上限必须淘汰")
        let oldest = await cache.entry(for: TrackID(platform: "qq", raw: "0"))
        XCTAssertNil(oldest, "被淘汰的应是最早的那条")
        let newest = await cache.entry(for: TrackID(platform: "qq", raw: "50"))
        XCTAssertNotNil(newest)
    }

    func testEntrySurvivesNewStoreInstance() async {
        let files = MemoryLyricsFileStore()
        let first = LyricsCacheStore(files: files)
        let track = TrackID(platform: "kugou", raw: "xyz")
        await first.store(entry("持久化", savedAt: Date()), for: track)

        let second = LyricsCacheStore(files: files)
        let hit = await second.entry(for: track)
        XCTAssertEqual(hit?.document.lines.first?.text, "持久化")
    }

    func testLimitIsClampedToFiftyThroughThousand() async {
        let files = MemoryLyricsFileStore()
        let settings = SettingsStore(files: files, path: "Data/Settings.json")
        settings.set(.lyricsCacheLimit, .int(5))
        let cache = LyricsCacheStore(files: files, settings: settings)
        let lower = await cache.limit()
        XCTAssertEqual(lower, LyricsPolicies.cacheMinimumLimit)

        settings.set(.lyricsCacheLimit, .int(99_999))
        let upper = await cache.limit()
        XCTAssertEqual(upper, LyricsPolicies.cacheMaximumLimit)
    }
}

final class LyricsOffsetStoreTests: XCTestCase {
    func testOffsetIsPerSong() async {
        let files = MemoryLyricsFileStore()
        let settings = SettingsStore(files: files, path: "Data/Settings.json")
        let store = LyricsOffsetStore(settings: settings)
        let first = TrackID(platform: "qq", raw: "1")
        let second = TrackID(platform: "qq", raw: "2")

        await store.setOffset(LyricsOffset(milliseconds: 1_000), for: first)
        let firstOffset = await store.offset(for: first)
        let secondOffset = await store.offset(for: second)
        XCTAssertEqual(firstOffset.milliseconds, 1_000)
        XCTAssertEqual(secondOffset.milliseconds, 0, "别的歌不许串偏移")
    }

    func testZeroOffsetRemovesTheEntry() async {
        let files = MemoryLyricsFileStore()
        let settings = SettingsStore(files: files, path: "Data/Settings.json")
        let store = LyricsOffsetStore(settings: settings)
        let track = TrackID(platform: "qq", raw: "1")

        await store.setOffset(LyricsOffset(milliseconds: -500), for: track)
        XCTAssertEqual(settings.intMap(.lyricOffsetBySong).count, 1)
        await store.setOffset(.zero, for: track)
        XCTAssertEqual(settings.intMap(.lyricOffsetBySong).count, 0)
    }

    func testClearAllRemovesEverySong() async {
        let files = MemoryLyricsFileStore()
        let settings = SettingsStore(files: files, path: "Data/Settings.json")
        let store = LyricsOffsetStore(settings: settings)
        await store.setOffset(LyricsOffset(milliseconds: 300), for: TrackID(platform: "qq", raw: "1"))
        await store.setOffset(LyricsOffset(milliseconds: 600), for: TrackID(platform: "qq", raw: "2"))
        await store.clearAll()
        XCTAssertTrue(settings.intMap(.lyricOffsetBySong).isEmpty)
    }

    func testOffsetPersistsThroughSettingsReload() async {
        let files = MemoryLyricsFileStore()
        let settings = SettingsStore(files: files, path: "Data/Settings.json")
        await settings.load()
        let store = LyricsOffsetStore(settings: settings)
        let track = TrackID(platform: "qq", raw: "9")
        await store.setOffset(LyricsOffset(milliseconds: 250), for: track)
        do {
            try await settings.flush()
        } catch {
            XCTFail("设置落盘失败：\(error)")
        }

        let reloaded = SettingsStore(files: files, path: "Data/Settings.json")
        await reloaded.load()
        let persisted = await LyricsOffsetStore(settings: reloaded).offset(for: track)
        XCTAssertEqual(persisted.milliseconds, 250)
    }
}
