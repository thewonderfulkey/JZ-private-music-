import Foundation
import XCTest
import JZCore
@testable import JZDomain

// MARK: - 假件

private let searchHistoryFilePath = "Data/SearchHistory.json"
private let favoritesFilePath = "Data/Favorites.json"
private let recentPlaysFilePath = "Data/RecentPlays.json"
private let recognizeHistoryFilePath = "Data/RecognizeHistory.json"

private actor LibraryMemoryFiles: FileStore {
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

    func failWrites(_ paths: Set<String>) { failingWrites = paths }
    func put(_ path: String, _ data: Data) { storage[path] = data }
    func raw(_ path: String) -> Data? { storage[path] }
    func has(_ path: String) -> Bool { storage[path] != nil }
}

private final class LibraryDiagnostics: DiagnosticsPort, @unchecked Sendable {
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

private func makeTrack(_ index: Int, platform: MusicPlatform = .qq) -> DisplayedTrack {
    DisplayedTrack(
        id: TrackID(platform: platform.rawValue, raw: "track-\(index)"),
        title: "歌名\(index)",
        artists: ["歌手\(index)", "合唱\(index)"],
        album: "专辑\(index)",
        duration: TimeInterval(index * 3 + 1),
        coverURL: "https://example.com/cover-\(index).jpg",
        platform: platform
    )
}

private func makeStore(_ files: LibraryMemoryFiles,
                       diagnostics: (any DiagnosticsPort)? = nil) -> LibraryStore {
    LibraryStore(files: files, path: searchHistoryFilePath,
                 favoritesPath: favoritesFilePath, recentPath: recentPlaysFilePath,
                 recognizePath: recognizeHistoryFilePath, diagnostics: diagnostics)
}

/// 轮询等订阅表清理（终止回调里是 `Task`，不能假定立刻跑完）。
private func waitForFavoriteSubscribers(_ store: LibraryStore, count: Int) async -> Bool {
    for _ in 0..<500 {
        if await store.favoriteSubscriberCount == count { return true }
        await Task.yield()
    }
    return await store.favoriteSubscriberCount == count
}

/// 订阅 → 记下存活数 → 立刻释放流；流释放后终止回调应把 continuation 摘掉。
private func subscribeThenReleaseFavoriteChanges(_ store: LibraryStore) async -> Int {
    var stream: AsyncStream<FavoriteState>? = await store.favoriteChanges()
    let subscribed = await store.favoriteSubscriberCount
    stream = nil
    return subscribed
}

// MARK: - 收藏：增删幂等 / toggle / 快照

final class LibraryFavoritesTests: XCTestCase {
    func testAddFavoriteIsIdempotentAndNewestFirst() async {
        let files = LibraryMemoryFiles()
        let store = makeStore(files)
        let first = makeTrack(1)
        let second = makeTrack(2)

        await store.addFavorite(first)
        await store.addFavorite(second)
        await store.addFavorite(first)

        let entries = await store.favorites()
        XCTAssertEqual(entries.count, 2)
        XCTAssertEqual(entries.map(\.track.id), [first.id, second.id])
        XCTAssertEqual(entries.first?.track, first)

        await store.removeFavorite(first.id)
        await store.removeFavorite(first.id)
        let remaining = await store.favorites()
        XCTAssertEqual(remaining.map(\.track.id), [second.id])
    }

    func testToggleFavoriteReturnsPostState() async {
        let files = LibraryMemoryFiles()
        let store = makeStore(files)
        let track = makeTrack(3)

        let added = await store.toggleFavorite(track)
        XCTAssertTrue(added)
        let afterAdd = await store.favoriteState()
        XCTAssertEqual(afterAdd.ids, [track.id])

        let removed = await store.toggleFavorite(track)
        XCTAssertFalse(removed)
        let afterRemove = await store.favoriteState()
        XCTAssertEqual(afterRemove.ids, [])
    }

    /// T124（第二轮）：同一歌手日语/英文写法、同一录音，收藏按唯一身份引擎去重；
    /// 现场专辑版是另一条录音，必须保留两条。
    func testFavoritesDedupeSameRecordingAcrossArtistAliasesButKeepLiveVersion() async {
        let files = LibraryMemoryFiles()
        let store = makeStore(files)
        let originalQQ = DisplayedTrack(
            id: TrackID(platform: MusicPlatform.qq.rawValue, raw: "qq-lilas"),
            title: "LilaS", artists: ["SawanoHiroyuki[nZk]", "たかはしほのか"],
            album: "LilaS", duration: 245, coverURL: nil, platform: .qq)
        let originalNetease = DisplayedTrack(
            id: TrackID(platform: MusicPlatform.netease.rawValue, raw: "ne-lilas"),
            title: "LilaS", artists: ["SawanoHiroyuki[nZk]", "Honoka Takahashi"],
            album: "LilaS", duration: 246.3, coverURL: nil, platform: .netease)
        let live = DisplayedTrack(
            id: TrackID(platform: MusicPlatform.netease.rawValue, raw: "ne-lilas-live"),
            title: "LilaS", artists: ["SawanoHiroyuki[nZk]"],
            album: "SawanoHiroyuki Billboard Live 2023", duration: 246,
            coverURL: nil, platform: .netease)

        await store.addFavorite(originalQQ)
        await store.addFavorite(originalNetease)
        let deduped = await store.favorites()
        XCTAssertEqual(deduped.count, 1, "同歌手别名 + 同录音只留一条")
        XCTAssertEqual(deduped.first?.track.id, originalNetease.id, "后加入的别名行成为最新一条")

        await store.addFavorite(live)
        let withLive = await store.favorites()
        XCTAssertEqual(withLive.count, 2, "现场专辑版必须与 studio 分开保留")
        XCTAssertEqual(withLive.map(\.track.id), [live.id, originalNetease.id])

        let toggled = await store.toggleFavorite(originalQQ)
        XCTAssertFalse(toggled, "点同一录音的别名行心形应视为取消收藏")
        let afterToggle = await store.favorites()
        XCTAssertEqual(afterToggle.map(\.track.id), [live.id],
                       "取消别名收藏后 studio 行应消失，现场版保留")
    }

    func testStoredFavoriteDuplicatesAreSanitizedByIdentityOnLoad() async throws {
        let files = LibraryMemoryFiles()
        let originalQQ = DisplayedTrack(
            id: TrackID(platform: MusicPlatform.qq.rawValue, raw: "qq-lilas"),
            title: "LilaS", artists: ["SawanoHiroyuki[nZk]", "たかはしほのか"],
            album: "LilaS", duration: 245, coverURL: nil, platform: .qq)
        let originalNetease = DisplayedTrack(
            id: TrackID(platform: MusicPlatform.netease.rawValue, raw: "ne-lilas"),
            title: "LilaS", artists: ["SawanoHiroyuki[nZk]", "Honoka Takahashi"],
            album: "LilaS", duration: 246.3, coverURL: nil, platform: .netease)
        let json = JSONFileStore(files: files)
        try await json.save([FavoriteEntry(track: originalQQ, addedAt: Date()),
                             FavoriteEntry(track: originalNetease, addedAt: Date())],
                            to: favoritesFilePath)
        let entries = await makeStore(files).favorites()
        XCTAssertEqual(entries.map(\.track.id), [originalQQ.id],
                       "读盘时按同一身份引擎折叠旧重复收藏，保留最新的第一条")
    }

    func testFavoriteStoresFullDisplayedTrackSnapshot() async {
        let files = LibraryMemoryFiles()
        let store = makeStore(files)
        let track = DisplayedTrack(
            id: TrackID(platform: MusicPlatform.kuwo.rawValue, raw: "snap-1"),
            title: "雨爱", artists: ["杨丞琳", "李荣浩"], album: "Rainie & Love",
            duration: 262.5, coverURL: "https://example.com/yuai.jpg", platform: .kuwo
        )

        await store.addFavorite(track)
        let entries = await store.favorites()
        guard let entry = entries.first else { return XCTFail("收藏后应有一条快照") }

        XCTAssertEqual(entry.track.id, track.id)
        XCTAssertEqual(entry.track.title, "雨爱")
        XCTAssertEqual(entry.track.artists, ["杨丞琳", "李荣浩"])
        XCTAssertEqual(entry.track.album, "Rainie & Love")
        XCTAssertEqual(entry.track.duration, 262.5)
        XCTAssertEqual(entry.track.coverURL, "https://example.com/yuai.jpg")
        XCTAssertEqual(entry.track.platform, .kuwo)
        XCTAssertEqual(entry.track, track)
    }

    func testFavoritesSurviveNewStoreInstance() async {
        let files = LibraryMemoryFiles()
        let store = makeStore(files)
        let older = makeTrack(1)
        let newer = makeTrack(2)
        await store.addFavorite(older)
        await store.addFavorite(newer)

        let reloaded = makeStore(files)
        let entries = await reloaded.favorites()
        XCTAssertEqual(entries.map(\.track.id), [newer.id, older.id])
        XCTAssertEqual(entries.first?.track, newer)

        let state = await reloaded.favoriteState()
        XCTAssertEqual(state.ids, [newer.id, older.id])
    }

    // MARK: 收藏：状态投影 / 变更流 / 订阅清理

    func testFavoriteStateIDsAndRevisionIncreaseOnEveryWrite() async {
        let files = LibraryMemoryFiles()
        let store = makeStore(files)
        let first = makeTrack(1)
        let second = makeTrack(2)

        let initial = await store.favoriteState()
        XCTAssertEqual(initial, FavoriteState(ids: []))
        XCTAssertEqual(initial.revision, 0)

        await store.addFavorite(first)
        let afterFirst = await store.favoriteState()
        XCTAssertEqual(afterFirst.ids, [first.id])
        XCTAssertEqual(afterFirst.revision, 1)

        await store.addFavorite(second)
        let afterSecond = await store.favoriteState()
        XCTAssertEqual(afterSecond.ids, [first.id, second.id])
        XCTAssertEqual(afterSecond.revision, 2)

        await store.removeFavorite(first.id)
        let afterRemove = await store.favoriteState()
        XCTAssertEqual(afterRemove.ids, [second.id])
        XCTAssertEqual(afterRemove.revision, 3)
    }

    func testFavoriteChangesSendsCurrentStateThenEveryWrite() async {
        let files = LibraryMemoryFiles()
        let store = makeStore(files)
        let first = makeTrack(1)
        let second = makeTrack(2)

        let stream = await store.favoriteChanges()
        var iterator = stream.makeAsyncIterator()

        let initial = await iterator.next()
        XCTAssertEqual(initial, FavoriteState(ids: []))

        await store.addFavorite(first)
        let afterFirst = await iterator.next()
        XCTAssertEqual(afterFirst, FavoriteState(ids: [first.id], revision: 1))

        await store.addFavorite(second)
        let afterSecond = await iterator.next()
        XCTAssertEqual(afterSecond, FavoriteState(ids: [first.id, second.id], revision: 2))

        await store.removeFavorite(first.id)
        let afterRemove = await iterator.next()
        XCTAssertEqual(afterRemove, FavoriteState(ids: [second.id], revision: 3))

        let lateStream = await store.favoriteChanges()
        var lateIterator = lateStream.makeAsyncIterator()
        let lateInitial = await lateIterator.next()
        XCTAssertEqual(lateInitial, FavoriteState(ids: [second.id], revision: 3))
    }

    func testFavoriteChangesRemovesSubscriptionOnTermination() async {
        let files = LibraryMemoryFiles()
        let store = makeStore(files)

        let subscribed = await subscribeThenReleaseFavoriteChanges(store)
        XCTAssertEqual(subscribed, 1)

        let cleaned = await waitForFavoriteSubscribers(store, count: 0)
        XCTAssertTrue(cleaned, "流终止后 continuation 必须被清理")
    }

    // MARK: 收藏：上限 / 持久化降级

    func testFavoriteLimitIsEnforcedByLibraryRules() {
        XCTAssertEqual(LibraryLimits.favorites, 2_000)

        var entries: [FavoriteEntry] = []
        for index in 0...LibraryLimits.favorites {
            entries = LibraryRules.upsertFavorite(entries, with: makeTrack(index))
        }

        XCTAssertEqual(entries.count, LibraryLimits.favorites)
        XCTAssertEqual(entries.first?.track.id, makeTrack(LibraryLimits.favorites).id)
        XCTAssertEqual(entries.last?.track.id, makeTrack(1).id)
        XCTAssertEqual(Set(entries.map(\.track.id)).count, entries.count)
    }

    func testCorruptFavoritesFileGivesEmptyStateAndOneDiagnostic() async {
        let files = LibraryMemoryFiles()
        await files.put(favoritesFilePath, Data("{ 坏掉的 JSON".utf8))
        let diagnostics = LibraryDiagnostics()
        let store = makeStore(files, diagnostics: diagnostics)

        let state = await store.favoriteState()
        XCTAssertEqual(state.ids, [])
        XCTAssertEqual(state.revision, 0)

        let events = diagnostics.events
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.message, "library-favorites-unreadable:decodeFailed")
        XCTAssertEqual(events.first?.level, DiagnosticLevel.warning)

        let track = makeTrack(7)
        await store.addFavorite(track)
        let recovered = await store.favoriteState()
        XCTAssertEqual(recovered.ids, [track.id])

        let reloaded = makeStore(files)
        let reloadedState = await reloaded.favoriteState()
        XCTAssertEqual(reloadedState.ids, [track.id])
    }

    func testFavoritesRecoverFromBackupWhenMainIsCorrupt() async throws {
        let files = LibraryMemoryFiles()
        let older = makeTrack(1)
        let newer = makeTrack(2)
        let json = JSONFileStore(files: files)
        try await json.save([FavoriteEntry(track: older)], to: favoritesFilePath)
        try await json.save([FavoriteEntry(track: newer)], to: favoritesFilePath)
        await files.put(favoritesFilePath, Data("{ 坏掉的 JSON".utf8))

        let backupExists = await files.has(JSONFileStore.backupPath(for: favoritesFilePath))
        XCTAssertTrue(backupExists)

        let diagnostics = LibraryDiagnostics()
        let store = makeStore(files, diagnostics: diagnostics)
        let entries = await store.favorites()
        XCTAssertEqual(entries.map(\.track.id), [older.id])

        // 备份恢复成功不是错误，不记诊断。
        let events = diagnostics.events
        XCTAssertEqual(events, [])

        let outcome = await json.load([FavoriteEntry].self, from: favoritesFilePath)
        guard case .loaded(let restored) = outcome else {
            return XCTFail("备份恢复后主文件应被写回，实际 \(outcome)")
        }
        XCTAssertEqual(restored.map(\.track.id), [older.id])
    }

    func testFavoriteSaveFailureRecordsDiagnosticWithoutThrowing() async {
        let files = LibraryMemoryFiles()
        let diagnostics = LibraryDiagnostics()
        let store = makeStore(files, diagnostics: diagnostics)
        let track = makeTrack(9)
        await files.failWrites([favoritesFilePath])

        await store.addFavorite(track)
        let state = await store.favoriteState()
        XCTAssertEqual(state.ids, [track.id])
        XCTAssertEqual(state.revision, 1)

        let events = diagnostics.events
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.message, "library-favorites-save-failed:diskFull")
        XCTAssertEqual(events.first?.level, DiagnosticLevel.error)
    }

    // MARK: 最近播放

    func testRecentPlaysCapDedupeAndFrontOrder() async {
        XCTAssertEqual(LibraryLimits.recentPlays, 50)
        let files = LibraryMemoryFiles()
        let store = makeStore(files)

        for index in 0..<55 {
            await store.recordPlay(makeTrack(index))
        }
        let plays = await store.recentPlays()
        XCTAssertEqual(plays.count, LibraryLimits.recentPlays)
        XCTAssertEqual(plays.first?.id, makeTrack(54).id)
        XCTAssertEqual(plays.last?.id, makeTrack(5).id)

        await store.recordPlay(makeTrack(20))
        let afterReplay = await store.recentPlays()
        XCTAssertEqual(afterReplay.count, LibraryLimits.recentPlays)
        XCTAssertEqual(afterReplay.first?.id, makeTrack(20).id)
        XCTAssertEqual(Set(afterReplay.map(\.id)).count, LibraryLimits.recentPlays)
    }

    func testRecentPlaysSurviveNewStoreInstance() async {
        let files = LibraryMemoryFiles()
        let store = makeStore(files)
        let first = makeTrack(1)
        let second = makeTrack(2)
        let third = makeTrack(3)
        await store.recordPlay(first)
        await store.recordPlay(second)
        await store.recordPlay(third)

        let reloaded = makeStore(files)
        let plays = await reloaded.recentPlays()
        XCTAssertEqual(plays.map(\.id), [third.id, second.id, first.id])
    }

    func testClearRecentPlaysPersistsEmptyAndReloads() async {
        let files = LibraryMemoryFiles()
        let store = makeStore(files)
        await store.recordPlay(makeTrack(1))
        await store.recordPlay(makeTrack(2))
        await store.recordPlay(makeTrack(3))

        await store.clearRecentPlays()
        let cleared = await store.recentPlays()
        XCTAssertEqual(cleared, [])

        let fileExists = await files.has(recentPlaysFilePath)
        XCTAssertTrue(fileExists)

        let reloaded = makeStore(files)
        let afterReload = await reloaded.recentPlays()
        XCTAssertEqual(afterReload, [])
    }

    // MARK: 识曲历史

    func testRecognizeHistoryCapDedupeClearAndReload() async {
        XCTAssertEqual(LibraryLimits.recognizeHistory, 50)
        let files = LibraryMemoryFiles()
        let store = makeStore(files)

        for index in 0..<55 {
            await store.recordRecognized(makeTrack(index))
        }
        let history = await store.recognizeHistory()
        XCTAssertEqual(history.count, LibraryLimits.recognizeHistory)
        XCTAssertEqual(history.first?.id, makeTrack(54).id)
        XCTAssertEqual(history.last?.id, makeTrack(5).id)

        await store.recordRecognized(makeTrack(30))
        let afterReplay = await store.recognizeHistory()
        XCTAssertEqual(afterReplay.first?.id, makeTrack(30).id)
        XCTAssertEqual(afterReplay.count, LibraryLimits.recognizeHistory)

        await store.clearRecognizeHistory()
        let cleared = await store.recognizeHistory()
        XCTAssertEqual(cleared, [])

        let reloaded = makeStore(files)
        let afterReload = await reloaded.recognizeHistory()
        XCTAssertEqual(afterReload, [])
    }

    // MARK: 搜索历史回归 + 域隔离

    func testSearchHistoryRegressionAndDomainIsolation() async {
        let files = LibraryMemoryFiles()
        let store = makeStore(files)
        await store.recordSearch("晴天")
        await store.recordSearch("稻香")
        await store.recordSearch("晴天")
        let keywords = await store.searchHistory()
        XCTAssertEqual(keywords, ["晴天", "稻香"])

        await store.addFavorite(makeTrack(1))
        await store.recordPlay(makeTrack(2))
        await store.recordRecognized(makeTrack(3))

        for path in [searchHistoryFilePath, favoritesFilePath,
                     recentPlaysFilePath, recognizeHistoryFilePath] {
            let exists = await files.has(path)
            XCTAssertTrue(exists, "每个域应有独立落盘文件：\(path)")
        }

        let reloaded = makeStore(files)
        let reloadedKeywords = await reloaded.searchHistory()
        let reloadedFavorites = await reloaded.favorites()
        let reloadedRecent = await reloaded.recentPlays()
        let reloadedRecognized = await reloaded.recognizeHistory()
        XCTAssertEqual(reloadedKeywords, ["晴天", "稻香"])
        XCTAssertEqual(reloadedFavorites.map(\.track.id), [makeTrack(1).id])
        XCTAssertEqual(reloadedRecent.map(\.id), [makeTrack(2).id])
        XCTAssertEqual(reloadedRecognized.map(\.id), [makeTrack(3).id])
    }

    func testOneCorruptDomainDoesNotAffectOthers() async throws {
        let files = LibraryMemoryFiles()
        let json = JSONFileStore(files: files)
        try await json.save(["晴天"], to: searchHistoryFilePath)
        await files.put(favoritesFilePath, Data("{ 坏掉的 JSON".utf8))

        let diagnostics = LibraryDiagnostics()
        let store = makeStore(files, diagnostics: diagnostics)
        let keywords = await store.searchHistory()
        XCTAssertEqual(keywords, ["晴天"])

        let favorites = await store.favoriteState()
        XCTAssertEqual(favorites.ids, [])
        let events = diagnostics.events
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events.first?.message, "library-favorites-unreadable:decodeFailed")
    }
}
