import Foundation
import XCTest
import JZCore
@testable import JZDomain

private let adminSearchPath = "Data/SearchHistory.json"
private let adminFavoritesPath = "Data/Favorites.json"
private let adminRecentPath = "Data/RecentPlays.json"
private let adminRecognizePath = "Data/RecognizeHistory.json"

private actor AdminMemoryFiles: FileStore {
    private var storage: [String: Data] = [:]

    func read(at path: String) async throws(AppFailure) -> Data {
        guard let data = storage[path] else { throw AppFailure.fileMissing }
        return data
    }

    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure) {
        storage[path] = data
    }

    func remove(at path: String) async throws(AppFailure) {
        guard storage.removeValue(forKey: path) != nil else { throw AppFailure.fileMissing }
    }

    func put(_ path: String, _ data: Data) { storage[path] = data }
    func raw(_ path: String) -> Data? { storage[path] }
    func has(_ path: String) -> Bool { storage[path] != nil }
}

private final class AdminDiagnostics: DiagnosticsPort, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [(message: String, level: DiagnosticLevel)] = []

    func record(_ event: String, level: DiagnosticLevel) {
        lock.lock()
        defer { lock.unlock() }
        storage.append((event, level))
    }

    var events: [(message: String, level: DiagnosticLevel)] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }
}

private func adminTrack(_ index: Int, platform: MusicPlatform = .qq) -> DisplayedTrack {
    DisplayedTrack(
        id: TrackID(platform: platform.rawValue, raw: "admin-\(index)"),
        title: "歌名\(index)",
        artists: ["歌手\(index)"],
        album: "专辑\(index)",
        duration: TimeInterval(index + 100),
        coverURL: nil,
        platform: platform
    )
}

private func makeAdminStore(_ files: AdminMemoryFiles,
                            diagnostics: (any DiagnosticsPort)? = nil) -> LibraryStore {
    LibraryStore(files: files, path: adminSearchPath,
                 favoritesPath: adminFavoritesPath, recentPath: adminRecentPath,
                 recognizePath: adminRecognizePath, diagnostics: diagnostics)
}

private func populate(_ store: LibraryStore) async -> (favorite: DisplayedTrack, recent: [DisplayedTrack], recognized: [DisplayedTrack]) {
    let favorite = adminTrack(1)
    let recent = [adminTrack(2), adminTrack(3)]
    let recognized = [adminTrack(4), adminTrack(5)]
    await store.recordSearch("晴天")
    await store.recordSearch("稻香")
    await store.recordSearch("晴天")
    await store.addFavorite(favorite)
    for track in recent.reversed() {
        await store.recordPlay(track)
    }
    for track in recognized.reversed() {
        await store.recordRecognized(track)
    }
    return (favorite, recent, recognized)
}

final class LibraryDataAdminTests: XCTestCase {
    func testCountsReflectEachDomain() async {
        let files = AdminMemoryFiles()
        let store = makeAdminStore(files)

        let initialSearch = await store.searchHistoryCount()
        let initialRecent = await store.recentPlayCount()
        let initialRecognize = await store.recognizeHistoryCount()
        XCTAssertEqual(initialSearch, 0)
        XCTAssertEqual(initialRecent, 0)
        XCTAssertEqual(initialRecognize, 0)

        let seeded = await populate(store)
        let searchCount = await store.searchHistoryCount()
        let recentCount = await store.recentPlayCount()
        let recognizeCount = await store.recognizeHistoryCount()
        let favorites = await store.favorites()
        let recentPlays = await store.recentPlays()
        let recognizeHistory = await store.recognizeHistory()
        let searchHistory = await store.searchHistory()

        XCTAssertEqual(searchCount, 2)
        XCTAssertEqual(recentCount, 2)
        XCTAssertEqual(recognizeCount, 2)
        XCTAssertEqual(searchHistory, ["晴天", "稻香"])
        XCTAssertEqual(favorites.map(\.track.id), [seeded.favorite.id])
        XCTAssertEqual(recentPlays.map(\.id), seeded.recent.map(\.id))
        XCTAssertEqual(recognizeHistory.map(\.id), seeded.recognized.map(\.id))
    }

    func testCountsReadFromDiskOnNewStore() async {
        let files = AdminMemoryFiles()
        let store = makeAdminStore(files)
        _ = await populate(store)

        let reloaded = makeAdminStore(files)
        let searchCount = await reloaded.searchHistoryCount()
        let recentCount = await reloaded.recentPlayCount()
        let recognizeCount = await reloaded.recognizeHistoryCount()
        XCTAssertEqual(searchCount, 2)
        XCTAssertEqual(recentCount, 2)
        XCTAssertEqual(recognizeCount, 2)
    }

    func testClearSearchHistoryZeroesOnlySearchHistory() async {
        let files = AdminMemoryFiles()
        let store = makeAdminStore(files)
        let seeded = await populate(store)
        let favoritesBefore = await files.raw(adminFavoritesPath)
        let recentBefore = await files.raw(adminRecentPath)
        let recognizeBefore = await files.raw(adminRecognizePath)

        await store.clearSearchHistory()

        let searchCount = await store.searchHistoryCount()
        let recentCount = await store.recentPlayCount()
        let recognizeCount = await store.recognizeHistoryCount()
        let searchHistory = await store.searchHistory()
        let favorites = await store.favorites()
        let favoritesAfter = await files.raw(adminFavoritesPath)
        let recentAfter = await files.raw(adminRecentPath)
        let recognizeAfter = await files.raw(adminRecognizePath)

        XCTAssertEqual(searchCount, 0)
        XCTAssertEqual(searchHistory, [])
        XCTAssertEqual(recentCount, 2)
        XCTAssertEqual(recognizeCount, 2)
        XCTAssertEqual(favorites.map(\.track.id), [seeded.favorite.id])
        XCTAssertEqual(favoritesAfter, favoritesBefore)
        XCTAssertEqual(recentAfter, recentBefore)
        XCTAssertEqual(recognizeAfter, recognizeBefore)

        let reloaded = makeAdminStore(files)
        let reloadedSearch = await reloaded.searchHistoryCount()
        let reloadedRecent = await reloaded.recentPlayCount()
        let reloadedRecognize = await reloaded.recognizeHistoryCount()
        let reloadedFavorites = await reloaded.favorites()
        XCTAssertEqual(reloadedSearch, 0)
        XCTAssertEqual(reloadedRecent, 2)
        XCTAssertEqual(reloadedRecognize, 2)
        XCTAssertEqual(reloadedFavorites.map(\.track.id), [seeded.favorite.id])
    }

    func testClearRecentPlaysZeroesOnlyRecentPlays() async {
        let files = AdminMemoryFiles()
        let store = makeAdminStore(files)
        let seeded = await populate(store)
        let favoritesBefore = await files.raw(adminFavoritesPath)
        let searchBefore = await files.raw(adminSearchPath)
        let recognizeBefore = await files.raw(adminRecognizePath)

        await store.clearRecentPlays()

        let searchCount = await store.searchHistoryCount()
        let recentCount = await store.recentPlayCount()
        let recognizeCount = await store.recognizeHistoryCount()
        let recentPlays = await store.recentPlays()
        let favorites = await store.favorites()
        let favoritesAfter = await files.raw(adminFavoritesPath)
        let searchAfter = await files.raw(adminSearchPath)
        let recognizeAfter = await files.raw(adminRecognizePath)

        XCTAssertEqual(recentCount, 0)
        XCTAssertEqual(recentPlays, [])
        XCTAssertEqual(searchCount, 2)
        XCTAssertEqual(recognizeCount, 2)
        XCTAssertEqual(favorites.map(\.track.id), [seeded.favorite.id])
        XCTAssertEqual(favoritesAfter, favoritesBefore)
        XCTAssertEqual(searchAfter, searchBefore)
        XCTAssertEqual(recognizeAfter, recognizeBefore)

        let reloaded = makeAdminStore(files)
        let reloadedRecent = await reloaded.recentPlayCount()
        let reloadedRecentPlays = await reloaded.recentPlays()
        let reloadedFavorites = await reloaded.favorites()
        XCTAssertEqual(reloadedRecent, 0)
        XCTAssertEqual(reloadedRecentPlays, [])
        XCTAssertEqual(reloadedFavorites.map(\.track.id), [seeded.favorite.id])
    }

    func testClearRecognizeHistoryZeroesOnlyRecognizeHistory() async {
        let files = AdminMemoryFiles()
        let store = makeAdminStore(files)
        let seeded = await populate(store)
        let favoritesBefore = await files.raw(adminFavoritesPath)
        let searchBefore = await files.raw(adminSearchPath)
        let recentBefore = await files.raw(adminRecentPath)

        await store.clearRecognizeHistory()

        let searchCount = await store.searchHistoryCount()
        let recentCount = await store.recentPlayCount()
        let recognizeCount = await store.recognizeHistoryCount()
        let recognizeHistory = await store.recognizeHistory()
        let favorites = await store.favorites()
        let favoritesAfter = await files.raw(adminFavoritesPath)
        let searchAfter = await files.raw(adminSearchPath)
        let recentAfter = await files.raw(adminRecentPath)

        XCTAssertEqual(recognizeCount, 0)
        XCTAssertEqual(recognizeHistory, [])
        XCTAssertEqual(searchCount, 2)
        XCTAssertEqual(recentCount, 2)
        XCTAssertEqual(favorites.map(\.track.id), [seeded.favorite.id])
        XCTAssertEqual(favoritesAfter, favoritesBefore)
        XCTAssertEqual(searchAfter, searchBefore)
        XCTAssertEqual(recentAfter, recentBefore)

        let reloaded = makeAdminStore(files)
        let reloadedRecognize = await reloaded.recognizeHistoryCount()
        let reloadedRecognizeHistory = await reloaded.recognizeHistory()
        let reloadedFavorites = await reloaded.favorites()
        XCTAssertEqual(reloadedRecognize, 0)
        XCTAssertEqual(reloadedRecognizeHistory, [])
        XCTAssertEqual(reloadedFavorites.map(\.track.id), [seeded.favorite.id])
    }

    func testClearingAllThreeDataGroupsKeepsFavoritesAndPersistsEmptyLists() async {
        let files = AdminMemoryFiles()
        let store = makeAdminStore(files)
        let seeded = await populate(store)
        let favoritesBefore = await files.raw(adminFavoritesPath)

        await store.clearSearchHistory()
        await store.clearRecentPlays()
        await store.clearRecognizeHistory()

        let searchCount = await store.searchHistoryCount()
        let recentCount = await store.recentPlayCount()
        let recognizeCount = await store.recognizeHistoryCount()
        let favorites = await store.favorites()
        let favoriteState = await store.favoriteState()
        let favoritesAfter = await files.raw(adminFavoritesPath)

        XCTAssertEqual(searchCount, 0)
        XCTAssertEqual(recentCount, 0)
        XCTAssertEqual(recognizeCount, 0)
        XCTAssertEqual(favorites.map(\.track.id), [seeded.favorite.id])
        XCTAssertEqual(favoriteState.ids, [seeded.favorite.id])
        XCTAssertEqual(favoritesAfter, favoritesBefore)

        let reloaded = makeAdminStore(files)
        let reloadedSearch = await reloaded.searchHistoryCount()
        let reloadedRecent = await reloaded.recentPlayCount()
        let reloadedRecognize = await reloaded.recognizeHistoryCount()
        let reloadedFavorites = await reloaded.favorites()
        let searchHistory = await reloaded.searchHistory()
        let recentPlays = await reloaded.recentPlays()
        let recognizeHistory = await reloaded.recognizeHistory()
        XCTAssertEqual(reloadedSearch, 0)
        XCTAssertEqual(reloadedRecent, 0)
        XCTAssertEqual(reloadedRecognize, 0)
        XCTAssertEqual(searchHistory, [])
        XCTAssertEqual(recentPlays, [])
        XCTAssertEqual(recognizeHistory, [])
        XCTAssertEqual(reloadedFavorites.map(\.track.id), [seeded.favorite.id])
    }

    func testClearingEmptyStoreIsHarmlessAndPersists() async {
        let files = AdminMemoryFiles()
        let store = makeAdminStore(files)

        await store.clearSearchHistory()
        await store.clearRecentPlays()
        await store.clearRecognizeHistory()

        let searchCount = await store.searchHistoryCount()
        let recentCount = await store.recentPlayCount()
        let recognizeCount = await store.recognizeHistoryCount()
        XCTAssertEqual(searchCount, 0)
        XCTAssertEqual(recentCount, 0)
        XCTAssertEqual(recognizeCount, 0)
        for path in [adminSearchPath, adminRecentPath, adminRecognizePath] {
            let persisted = await files.has(path)
            XCTAssertTrue(persisted, "清空后应落盘空列表：\(path)")
        }
        let reloaded = makeAdminStore(files)
        let reloadedSearch = await reloaded.searchHistoryCount()
        let reloadedRecent = await reloaded.recentPlayCount()
        let reloadedRecognize = await reloaded.recognizeHistoryCount()
        XCTAssertEqual(reloadedSearch, 0)
        XCTAssertEqual(reloadedRecent, 0)
        XCTAssertEqual(reloadedRecognize, 0)
    }

    func testCorruptDomainCountsZeroWithoutAffectingOthers() async {
        let files = AdminMemoryFiles()
        let store = makeAdminStore(files)
        let seeded = await populate(store)
        await files.put(adminRecentPath, Data("{ 坏掉的 JSON".utf8))
        await files.put(JSONFileStore.backupPath(for: adminRecentPath), Data("{ 备份也坏了".utf8))

        let diagnostics = AdminDiagnostics()
        let reader = makeAdminStore(files, diagnostics: diagnostics)
        let searchCount = await reader.searchHistoryCount()
        let recentCount = await reader.recentPlayCount()
        let recognizeCount = await reader.recognizeHistoryCount()
        let favorites = await reader.favorites()

        XCTAssertEqual(searchCount, 2)
        XCTAssertEqual(recentCount, 0)
        XCTAssertEqual(recognizeCount, 2)
        XCTAssertEqual(favorites.map(\.track.id), [seeded.favorite.id])
        let events = diagnostics.events
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.message, "library-recent-unreadable:decodeFailed")
        XCTAssertEqual(events.first?.level, DiagnosticLevel.warning)
    }

    /// 搜索历史带日期（M7-S2）：设置页计数/清空/重载在带日期载荷下不变。
    func testDatedSearchHistoryCountClearAndReload() async {
        let files = AdminMemoryFiles()
        let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
        let store = LibraryStore(files: files, path: adminSearchPath,
                                 favoritesPath: adminFavoritesPath, recentPath: adminRecentPath,
                                 recognizePath: adminRecognizePath, now: { fixedNow })
        await store.recordSearch("晴天")
        await store.recordSearch("稻香")
        let count = await store.searchHistoryCount()
        let entries = await store.searchHistoryEntries()
        let history = await store.searchHistory()
        XCTAssertEqual(count, 2)
        XCTAssertEqual(history, ["稻香", "晴天"])
        XCTAssertEqual(entries.map(\.keyword), ["稻香", "晴天"])
        XCTAssertEqual(entries.map(\.recordedAt), [fixedNow, fixedNow])

        await store.clearSearchHistory()
        let clearedCount = await store.searchHistoryCount()
        let clearedEntries = await store.searchHistoryEntries()
        XCTAssertEqual(clearedCount, 0)
        XCTAssertTrue(clearedEntries.isEmpty)

        let reloaded = LibraryStore(files: files, path: adminSearchPath,
                                    favoritesPath: adminFavoritesPath, recentPath: adminRecentPath,
                                    recognizePath: adminRecognizePath, now: { fixedNow })
        let reloadedCount = await reloaded.searchHistoryCount()
        let reloadedEntries = await reloaded.searchHistoryEntries()
        XCTAssertEqual(reloadedCount, 0)
        XCTAssertTrue(reloadedEntries.isEmpty)
    }
}
