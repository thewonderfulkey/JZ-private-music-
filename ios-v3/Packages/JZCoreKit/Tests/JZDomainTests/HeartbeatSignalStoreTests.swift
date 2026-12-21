import Foundation
import XCTest
import JZCore
@testable import JZDomain

private func waitUntil(timeoutMs: Int = 3_000,
                       _ condition: @escaping @Sendable () async -> Bool) async -> Bool {
    let deadline = ContinuousClock().now.advanced(by: .milliseconds(timeoutMs))
    while ContinuousClock().now < deadline {
        if await condition() { return true }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return await condition()
}

// MARK: - SignalStore（Data/HeartbeatState.json 唯一写者）

final class HeartbeatSignalStoreTests: XCTestCase {
    private func event(_ raw: String, at date: Date = HeartbeatFixtures.baseNow,
                       listened: TimeInterval = 30,
                       completed: Bool = false) -> HeartbeatPlayEvent {
        HeartbeatPlayEvent(track: HeartbeatFixtures.track(raw), startedAt: date,
                           listenedSeconds: listened, completed: completed)
    }

    func testStateFilePathAndPersistReloadDislikeRestore() async throws {
        XCTAssertEqual(HeartbeatPolicies.stateFilePath, "Data/HeartbeatState.json")
        let files = HeartbeatMemoryFiles()
        let diagnostics = HeartbeatDiagnostics()
        let store = HeartbeatSignalStore(files: files, diagnostics: diagnostics)
        let a = HeartbeatFixtures.track("a", artist: "歌手甲")
        let b = HeartbeatFixtures.track("b", artist: "歌手乙")
        let c = HeartbeatFixtures.track("c", artist: "歌手丙")
        let first = event("a", listened: 120, completed: true)
        let second = event("b", at: HeartbeatFixtures.baseNow.addingTimeInterval(60), listened: 20)

        await store.append(first)
        await store.append(second)
        await store.dislike(track: a.id, artist: "歌手甲")
        await store.dislike(track: b.id, artist: "歌手乙")
        await store.dislike(track: a.id, artist: "歌手甲") // 重复 → 去重
        await store.dislike(track: c.id, artist: nil)

        let events = await store.events()
        let count = await store.dislikedCount()
        let songs = await store.dislikedSongs()
        let artists = await store.dislikedArtists()
        XCTAssertEqual(events, [first, second])
        XCTAssertEqual(count, 3, "计数按歌曲数（重复 dislike 同一首只算一次）")
        XCTAssertEqual(songs, Set([a.id, b.id, c.id]))
        XCTAssertEqual(artists, Set(["歌手甲", "歌手乙"]), "artist=nil 不写歌手集合；空串忽略")

        // 落盘 = JSONFileStore Envelope，payload = {events, dislikedSongs, dislikedArtists}。
        let raw = await files.raw(HeartbeatPolicies.stateFilePath)
        let data = try XCTUnwrap(raw)
        let envelope = try JSONDecoder().decode(Envelope<HeartbeatSignalStore.State>.self, from: data)
        XCTAssertEqual(envelope.schema, Envelope<HeartbeatSignalStore.State>.currentSchema)
        XCTAssertEqual(envelope.payload.events, [first, second])
        XCTAssertEqual(Set(envelope.payload.dislikedSongs), Set([a.id, b.id, c.id]))
        XCTAssertEqual(Set(envelope.payload.dislikedArtists), Set(["歌手甲", "歌手乙"]))
        let eventsKey = try XCTUnwrap(String(data: data, encoding: .utf8))
        XCTAssertTrue(eventsKey.contains("\"events\""))
        XCTAssertTrue(eventsKey.contains("\"dislikedSongs\""))
        XCTAssertTrue(eventsKey.contains("\"dislikedArtists\""))

        // 新实例重载（杀进程/重启）。
        let reloaded = HeartbeatSignalStore(files: files, diagnostics: HeartbeatDiagnostics())
        let reloadedEvents = await reloaded.events()
        let reloadedCount = await reloaded.dislikedCount()
        let reloadedSongs = await reloaded.dislikedSongs()
        let reloadedArtists = await reloaded.dislikedArtists()
        XCTAssertEqual(reloadedEvents, [first, second])
        XCTAssertEqual(reloadedCount, 3)
        XCTAssertEqual(reloadedSongs, Set([a.id, b.id, c.id]))
        XCTAssertEqual(reloadedArtists, Set(["歌手甲", "歌手乙"]))

        // 一键恢复：清两集合 + 持久化；事件保留。
        await reloaded.restoreDislikes()
        let afterRestoreCount = await reloaded.dislikedCount()
        let afterRestoreSongs = await reloaded.dislikedSongs()
        let afterRestoreArtists = await reloaded.dislikedArtists()
        let afterRestoreEvents = await reloaded.events()
        XCTAssertEqual(afterRestoreCount, 0)
        XCTAssertTrue(afterRestoreSongs.isEmpty)
        XCTAssertTrue(afterRestoreArtists.isEmpty)
        XCTAssertEqual(afterRestoreEvents, [first, second])

        let third = HeartbeatSignalStore(files: files, diagnostics: HeartbeatDiagnostics())
        let thirdCount = await third.dislikedCount()
        let thirdSongs = await third.dislikedSongs()
        let thirdArtists = await third.dislikedArtists()
        let thirdEvents = await third.events()
        XCTAssertEqual(thirdCount, 0)
        XCTAssertTrue(thirdSongs.isEmpty)
        XCTAssertTrue(thirdArtists.isEmpty)
        XCTAssertEqual(thirdEvents, [first, second])
    }

    func testDislikeCountCountsSongsNotArtists() async {
        let files = HeartbeatMemoryFiles()
        let store = HeartbeatSignalStore(files: files)
        let a = HeartbeatFixtures.track("a", artist: "同一歌手")
        let b = HeartbeatFixtures.track("b", artist: "同一歌手")

        await store.dislike(track: a.id, artist: "同一歌手")
        await store.dislike(track: b.id, artist: "同一歌手")
        let twoSongs = await store.dislikedCount()
        let artists = await store.dislikedArtists()
        XCTAssertEqual(twoSongs, 2, "同歌手 2 首 → 2 首")
        XCTAssertEqual(artists.count, 1)

        await store.dislike(track: a.id, artist: "同一歌手")
        let again = await store.dislikedCount()
        XCTAssertEqual(again, 2, "重复同一首 → 仍 2 首")
    }

    func testEventsCapAtMaxPlayEventsKeepingMostRecent() async throws {
        let files = HeartbeatMemoryFiles()
        let store = HeartbeatSignalStore(files: files)
        let total = HeartbeatPolicies.maxPlayEvents + 7
        for index in 0..<total {
            await store.append(HeartbeatPlayEvent(track: HeartbeatFixtures.track("e\(index)"),
                                                  startedAt: HeartbeatFixtures.baseNow.addingTimeInterval(Double(index)),
                                                  listenedSeconds: Double(index), completed: false))
        }
        let events = await store.events()
        XCTAssertEqual(events.count, HeartbeatPolicies.maxPlayEvents)
        XCTAssertEqual(events.first?.listenedSeconds, 7)
        XCTAssertEqual(events.last?.listenedSeconds, Double(total - 1))
        XCTAssertEqual(events.first?.track.id, HeartbeatFixtures.track("e7").id)

        let reloaded = HeartbeatSignalStore(files: files)
        let reloadedEvents = await reloaded.events()
        XCTAssertEqual(reloadedEvents.count, HeartbeatPolicies.maxPlayEvents)
        XCTAssertEqual(reloadedEvents.first?.listenedSeconds, 7)
        XCTAssertEqual(reloadedEvents.last?.listenedSeconds, Double(total - 1))
    }

    func testCorruptStateRecoversToEmptyWithDiagnosticThenRecoversOnWrite() async {
        let files = HeartbeatMemoryFiles()
        let path = HeartbeatPolicies.stateFilePath
        await files.put(path, Data("{ 坏掉的状态".utf8))
        let diagnostics = HeartbeatDiagnostics()
        let store = HeartbeatSignalStore(files: files, diagnostics: diagnostics)

        let events = await store.events()
        let count = await store.dislikedCount()
        XCTAssertEqual(events, [])
        XCTAssertEqual(count, 0)
        let messages = diagnostics.messages
        XCTAssertEqual(messages, ["heartbeat-state-unreadable:decodeFailed"])
        XCTAssertEqual(diagnostics.events.first?.level, .warning)

        // 写回后恢复：新实例可读。
        let fresh = HeartbeatFixtures.track("fresh")
        await store.append(HeartbeatPlayEvent(track: fresh, startedAt: HeartbeatFixtures.baseNow,
                                              listenedSeconds: 10, completed: false))
        await store.dislike(track: fresh.id, artist: "新歌手")
        let reloaded = HeartbeatSignalStore(files: files, diagnostics: HeartbeatDiagnostics())
        let reloadedEvents = await reloaded.events()
        let reloadedCount = await reloaded.dislikedCount()
        XCTAssertEqual(reloadedEvents.count, 1)
        XCTAssertEqual(reloadedEvents.first?.track.id, fresh.id)
        XCTAssertEqual(reloadedCount, 1)
    }

    func testCorruptMainRecoversFromBackup() async {
        let files = HeartbeatMemoryFiles()
        let path = HeartbeatPolicies.stateFilePath
        let store = HeartbeatSignalStore(files: files)
        let first = event("backup-first")
        let second = event("backup-second")
        await store.append(first)
        await store.append(second) // 第二次写前把第一版存为 .bak

        await files.put(path, Data("not-json".utf8))
        let diagnostics = HeartbeatDiagnostics()
        let recovered = HeartbeatSignalStore(files: files, diagnostics: diagnostics)
        let events = await recovered.events()
        XCTAssertEqual(events, [first], "坏主文件 + 好备份 → 从 .bak 恢复")
        XCTAssertTrue(diagnostics.messages.isEmpty)
    }

    func testSaveFailureRecordsDiagnosticWithoutCrash() async {
        let diagnostics = HeartbeatDiagnostics()
        let store = HeartbeatSignalStore(files: HeartbeatWriteFailingFiles(), diagnostics: diagnostics)
        let track = HeartbeatFixtures.track("write-fail")
        await store.append(HeartbeatPlayEvent(track: track, startedAt: HeartbeatFixtures.baseNow,
                                              listenedSeconds: 12, completed: false))
        await store.dislike(track: track.id, artist: "歌手")
        let events = await store.events()
        let count = await store.dislikedCount()
        XCTAssertEqual(events.count, 1, "写失败不崩，内存状态仍保留")
        XCTAssertEqual(count, 1)
        let messages = diagnostics.messages
        XCTAssertEqual(messages.filter { $0.hasPrefix("heartbeat-state-save-failed:") }.count, 2)
        XCTAssertTrue(messages.allSatisfy { $0.contains("diskFull") || $0.hasPrefix("heartbeat-state-save-failed:") })
        XCTAssertTrue(diagnostics.events.allSatisfy { $0.level == .error })
    }
}

// MARK: - 采集器（五路真实映射 + 导入只读口）

final class HeartbeatSignalCollectorTests: XCTestCase {
    private let importsPath = "Data/ImportedPlaylists.json"

    private func makeLegacyPlaylists() -> [PlaylistSnapshot] {
        let p1 = PlaylistSnapshot(
            platform: "qq", sourceID: "p1", name: "歌单一", creator: "我", cover: nil,
            songs: [
                HeartbeatFixtures.legacySong("imp1", title: "导入一", singer: "歌手甲/歌手乙"),
                HeartbeatFixtures.legacySong("imp2", title: "导入二", singer: "歌手丙"),
            ],
            importedAt: 1_700_000_000)
        let p2 = PlaylistSnapshot(
            platform: "qq", sourceID: "p2", name: "歌单二", creator: "我", cover: nil,
            songs: [
                HeartbeatFixtures.legacySong("imp2", title: "导入二", singer: "歌手丙"),
                HeartbeatFixtures.legacySong("imp3", title: "导入三", singer: "歌手丁", platform: .netease),
            ],
            importedAt: 1_700_100_000)
        return [p1, p2]
    }

    func testCollectsFiveRoutesWithTimestamps() async throws {
        let files = HeartbeatMemoryFiles()
        let diagnostics = HeartbeatDiagnostics()
        let clock = HeartbeatClock(HeartbeatFixtures.baseNow)
        let library = LibraryStore(files: files, diagnostics: diagnostics, now: { clock.now() })
        let downloads = FakeHeartbeatDownloads()
        let store = HeartbeatSignalStore(files: files, diagnostics: diagnostics)
        let reader = ImportedPlaylistSnapshotReader(files: files, diagnostics: diagnostics)

        // 收藏：addedAt 来自 FavoriteEntry（预置 Favorites.json；收藏写入时间由既有 FavoriteStoring 负责）。
        let fav1 = HeartbeatFixtures.track("fav1", title: "收藏一", artist: "歌手甲")
        let fav2 = HeartbeatFixtures.track("fav2", title: "收藏二", artist: "歌手乙")
        let fav1At = HeartbeatFixtures.baseNow
        let fav2At = HeartbeatFixtures.baseNow.addingTimeInterval(100)
        try await JSONFileStore(files: files).save([
            FavoriteEntry(track: fav2, addedAt: fav2At),
            FavoriteEntry(track: fav1, addedAt: fav1At),
        ], to: "Data/Favorites.json")
        let favoriteEntries = await library.favorites()
        XCTAssertEqual(favoriteEntries.map(\.track.id), [fav2.id, fav1.id])
        XCTAssertEqual(favoriteEntries[0].addedAt, fav2At)
        XCTAssertEqual(favoriteEntries[1].addedAt, fav1At)

        // 下载：只取 completed，时间用 createdAt。
        let dlCompleted = HeartbeatFixtures.track("dl1", title: "下载一", artist: "歌手丙")
        let dlFailed = HeartbeatFixtures.track("dl2", title: "下载二", artist: "歌手丙")
        let dlActive = HeartbeatFixtures.track("dl3", title: "下载三", artist: "歌手丙")
        let dlMissing = HeartbeatFixtures.track("dl4", title: "下载四", artist: "歌手丁")
        let created = HeartbeatFixtures.baseNow.addingTimeInterval(-5_000)
        await downloads.set([
            HeartbeatFixtures.downloadItem(dlFailed, status: .failed, createdAt: created),
            HeartbeatFixtures.downloadItem(dlCompleted, status: .completed, createdAt: created),
            HeartbeatFixtures.downloadItem(dlActive, status: .downloading, createdAt: created),
            DownloadItem(track: dlMissing, requestedQuality: .high, status: .completed,
                         createdAt: created.addingTimeInterval(10), fileMissing: true),
        ])

        // 搜索：日期来自 LibraryStore.searchHistoryEntries()（写入用注入时钟）。
        clock.set(HeartbeatFixtures.baseNow.addingTimeInterval(200))
        await library.recordSearch("晴天")
        clock.advance(by: 50)
        await library.recordSearch("稻香")

        // 导入：Data/ImportedPlaylists.json（JSONFileStore Envelope，[PlaylistSnapshot]）。
        try await JSONFileStore(files: files).save(makeLegacyPlaylists(), to: importsPath)

        // 播放：来自 store.events()（已关闭事件）。
        let played = HeartbeatFixtures.track("play1", title: "播放一", artist: "歌手甲")
        let playEvent = HeartbeatPlayEvent(track: played,
                                           startedAt: HeartbeatFixtures.baseNow.addingTimeInterval(-120),
                                           listenedSeconds: 180, completed: true)
        await store.append(playEvent)

        let collector = HeartbeatSignalCollector(favorites: library, downloads: downloads,
                                                 search: library, playlists: reader,
                                                 plays: store, clock: { clock.now() })
        let fixedNow = HeartbeatFixtures.baseNow.addingTimeInterval(500)
        let signals = await collector.signals(now: fixedNow)

        XCTAssertEqual(signals.now, fixedNow, "now 由调用方固定")
        XCTAssertEqual(signals.favorites, [
            DatedTrack(track: fav2, at: HeartbeatFixtures.baseNow.addingTimeInterval(100)),
            DatedTrack(track: fav1, at: HeartbeatFixtures.baseNow),
        ])
        XCTAssertEqual(signals.downloads.map(\.track.id), [dlCompleted.id, dlMissing.id],
                       "只收 completed（含文件丢失=曾下载）；failed/downloading 不进信号")
        XCTAssertEqual(signals.downloads.map(\.at), [created, created.addingTimeInterval(10)])
        XCTAssertEqual(signals.searches, [
            DatedKeyword(keyword: "稻香", at: HeartbeatFixtures.baseNow.addingTimeInterval(250)),
            DatedKeyword(keyword: "晴天", at: HeartbeatFixtures.baseNow.addingTimeInterval(200)),
        ])
        XCTAssertEqual(signals.plays, [playEvent])

        // 导入：epoch 秒 → Date；Track → DisplayedTrack；跨歌单按 TrackID 去重、首见歌单名保留。
        XCTAssertEqual(signals.imports.count, 3)
        XCTAssertEqual(signals.imports.map(\.track.id),
                       [TrackID(platform: "qq", raw: "imp1"),
                        TrackID(platform: "qq", raw: "imp2"),
                        TrackID(platform: "netease", raw: "imp3")])
        XCTAssertEqual(signals.imports.map(\.playlistName), ["歌单一", "歌单一", "歌单二"])
        XCTAssertEqual(signals.imports.map(\.at), [
            Date(timeIntervalSince1970: 1_700_000_000),
            Date(timeIntervalSince1970: 1_700_000_000),
            Date(timeIntervalSince1970: 1_700_100_000),
        ])
        let firstImport = signals.imports[0]
        XCTAssertEqual(firstImport.track.title, "导入一")
        XCTAssertEqual(firstImport.track.artists, ["歌手甲", "歌手乙"])
        XCTAssertEqual(firstImport.track.album, "旧专辑")
        XCTAssertEqual(firstImport.track.duration, 210)
        XCTAssertEqual(firstImport.track.platform, .qq)

        // 无入参 `signals()` 时用注入 clock() 固定一次。
        let later = await collector.signals()
        XCTAssertEqual(later.now, HeartbeatFixtures.baseNow.addingTimeInterval(250))
    }

    func testImportedPlaylistReaderMissingFileGivesEmpty() async {
        let reader = ImportedPlaylistSnapshotReader(files: HeartbeatMemoryFiles())
        let signals = await reader.importedSignals()
        XCTAssertTrue(signals.isEmpty)
    }

    func testImportedPlaylistReaderCorruptFileGivesEmptyAndDiagnostic() async {
        let files = HeartbeatMemoryFiles()
        await files.put(importsPath, Data("{ 坏掉的歌单".utf8))
        let diagnostics = HeartbeatDiagnostics()
        let reader = ImportedPlaylistSnapshotReader(files: files, diagnostics: diagnostics)
        let signals = await reader.importedSignals()
        XCTAssertTrue(signals.isEmpty)
        XCTAssertEqual(diagnostics.messages, ["heartbeat-imports-unreadable:decodeFailed"])
        XCTAssertEqual(diagnostics.events.first?.level, .warning)
    }

    func testImportedPlaylistReaderKeepsFirstPlaylistNameOnDuplicateTrack() async throws {
        let files = HeartbeatMemoryFiles()
        try await JSONFileStore(files: files).save(makeLegacyPlaylists(), to: importsPath)
        let reader = ImportedPlaylistSnapshotReader(files: files)
        let signals = await reader.importedSignals()
        let duplicated = signals.filter { $0.track.id == TrackID(platform: "qq", raw: "imp2") }
        XCTAssertEqual(duplicated.count, 1, "跨歌单按 TrackID 去重")
        XCTAssertEqual(duplicated.first?.playlistName, "歌单一", "首个歌单名保留")
    }
}

// MARK: - 播放事件记录器（T7 近似；订阅 updates；open 不进 events）

final class HeartbeatPlayRecorderTests: XCTestCase {
    private func hasOpen(_ recorder: HeartbeatPlayRecorder) async -> Bool {
        await waitUntil { await recorder.hasOpenEvent }
    }

    private func waitEvents(_ store: HeartbeatSignalStore, _ count: Int) async -> Bool {
        await waitUntil { await store.events().count == count }
    }

    /// 打开 A → 播到 position → 切到 B，返回 A 的关闭事件。
    private func openThenClose(position: TimeInterval, duration: TimeInterval)
        async -> HeartbeatPlayEvent? {
        let a = HeartbeatFixtures.track("a", artist: "甲", duration: duration)
        let b = HeartbeatFixtures.track("b", artist: "乙")
        let playback = FakeHeartbeatPlayback(queue: [a, b], index: 0, mode: .repeatAll)
        let store = HeartbeatSignalStore(files: HeartbeatMemoryFiles())
        let recorder = HeartbeatPlayRecorder(playback: playback, store: store,
                                             clock: { HeartbeatFixtures.baseNow })
        await recorder.start()
        _ = await hasOpen(recorder)
        await playback.tick(position, duration: duration)
        await playback.update(phase: .playing, position: position, duration: duration)
        await playback.send(.command(.next))
        _ = await waitEvents(store, 1)
        let events = await store.events()
        await recorder.stop()
        return events.first
    }

    func testOpenEventStaysInMemoryUntilTrackChangeThenClosesCompleted() async {
        let a = HeartbeatFixtures.track("ra", title: "第一首", artist: "甲", duration: 200)
        let b = HeartbeatFixtures.track("rb", title: "第二首", artist: "乙", duration: 180)
        let clock = HeartbeatClock(HeartbeatFixtures.baseNow)
        let playback = FakeHeartbeatPlayback(queue: [a, b], index: 0, mode: .repeatAll)
        let store = HeartbeatSignalStore(files: HeartbeatMemoryFiles())
        let recorder = HeartbeatPlayRecorder(playback: playback, store: store, clock: { clock.now() })
        await recorder.start()
        let opened = await hasOpen(recorder)
        XCTAssertTrue(opened)

        let openEvents = await store.events()
        XCTAssertTrue(openEvents.isEmpty, "当前曲 open 不进 events（不进画像）")

        clock.advance(by: 120)
        await playback.tick(199.6, duration: 200)
        await playback.update(phase: .playing, position: 199.6, duration: 200)
        clock.advance(by: 5)
        await playback.send(.command(.next))
        let closed = await waitEvents(store, 1)
        XCTAssertTrue(closed)

        let events = await store.events()
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].track.id, a.id)
        XCTAssertEqual(events[0].startedAt, HeartbeatFixtures.baseNow, "startedAt = 起播观察时刻")
        XCTAssertEqual(events[0].listenedSeconds, 199.6)
        XCTAssertTrue(events[0].completed, "到尾（position >= duration - 0.5）→ completed")
        // 关闭 A 事件落盘与「新曲 B 开 open」是两段异步推进：`waitEvents(store, 1)` 只等到 A 的关闭事件，
        // 直接读 `hasOpenEvent` 会在慢 runner 上抢在 B 开 open 之前（r108 CI 实红：新曲已开 open）。
        // 与文件其它用例一致，用 `hasOpen` 等 open 落地后再断言。
        let stillOpen = await hasOpen(recorder)
        XCTAssertTrue(stillOpen, "新曲已开 open")

        await recorder.stop()
        let afterStop = await store.events()
        XCTAssertEqual(afterStop.count, 2)
        XCTAssertEqual(afterStop[1].track.id, b.id)
        XCTAssertEqual(afterStop[1].listenedSeconds, 0)
        XCTAssertFalse(afterStop[1].completed)
    }

    func testMidTrackTrackChangeClosesIncomplete() async {
        let a = HeartbeatFixtures.track("ma", duration: 200)
        let b = HeartbeatFixtures.track("mb", duration: 200)
        let playback = FakeHeartbeatPlayback(queue: [a, b], index: 0, mode: .repeatAll)
        let store = HeartbeatSignalStore(files: HeartbeatMemoryFiles())
        let recorder = HeartbeatPlayRecorder(playback: playback, store: store,
                                             clock: { HeartbeatFixtures.baseNow })
        await recorder.start()
        _ = await hasOpen(recorder)
        await playback.tick(60, duration: 200)
        await playback.update(phase: .playing, position: 60, duration: 200)
        await playback.send(.command(.next))
        let closed = await waitEvents(store, 1)
        XCTAssertTrue(closed)
        let events = await store.events()
        XCTAssertEqual(events[0].track.id, a.id)
        XCTAssertEqual(events[0].listenedSeconds, 60)
        XCTAssertFalse(events[0].completed)
        await recorder.stop()
    }

    func testEndedTailPausedClosesCompletedAndDoesNotReopen() async {
        let a = HeartbeatFixtures.track("ea", duration: 200)
        let b = HeartbeatFixtures.track("eb", duration: 200)
        let playback = FakeHeartbeatPlayback(queue: [a, b], index: 0, mode: .repeatAll)
        let store = HeartbeatSignalStore(files: HeartbeatMemoryFiles())
        let recorder = HeartbeatPlayRecorder(playback: playback, store: store,
                                             clock: { HeartbeatFixtures.baseNow })
        await recorder.start()
        _ = await hasOpen(recorder)
        await playback.tick(199.8, duration: 200)
        await playback.update(phase: .playing, position: 199.8, duration: 200)
        // itemEnded 的结尾态：paused + position = duration（心动末尾/回退停住/普通末尾）。
        await playback.update(phase: .paused, position: 200, duration: 200)
        let closed = await waitEvents(store, 1)
        XCTAssertTrue(closed)
        let events = await store.events()
        XCTAssertEqual(events[0].track.id, a.id)
        XCTAssertEqual(events[0].listenedSeconds, 200)
        XCTAssertTrue(events[0].completed)
        let openAfterClose = await recorder.hasOpenEvent
        XCTAssertFalse(openAfterClose, "结尾态关闭后不重开")

        // 再次收到同一 paused 态不重复写事件。
        await playback.update(phase: .paused, position: 200, duration: 200)
        try? await Task.sleep(for: .milliseconds(60))
        let again = await store.events()
        XCTAssertEqual(again.count, 1)
        let stillOpen = await recorder.hasOpenEvent
        XCTAssertFalse(stillOpen)
        await recorder.stop()
    }

    func testCompletedBoundaries() async {
        // 容差：position >= duration - 0.5
        let exactTolerance = await openThenClose(position: 99.5, duration: 100)
        XCTAssertEqual(exactTolerance?.completed, true, "position == duration - 0.5 边界 → completed")
        // 容差单独命中（duration 20：19.55 >= 19.5，但 19.55/20 = 0.9775 < 0.98）
        let toleranceOnly = await openThenClose(position: 19.55, duration: 20)
        XCTAssertEqual(toleranceOnly?.completed, true, "容差命中（比例未到 0.98）→ completed")
        // 比例单独命中（duration 60：59.0 < 59.5，但 59/60 = 0.9833 >= 0.98）
        let ratioOnly = await openThenClose(position: 59.0, duration: 60)
        XCTAssertEqual(ratioOnly?.completed, true, "比例命中（容差未到）→ completed")
        // 两者都不满足
        let belowBoth = await openThenClose(position: 97, duration: 100)
        XCTAssertEqual(belowBoth?.completed, false, "97/100 < 0.98 且 < 99.5 → 未播完")
        let belowShort = await openThenClose(position: 19.4, duration: 20)
        XCTAssertEqual(belowShort?.completed, false, "19.4/20 < 0.98 且 < 19.5 → 未播完")
        // 时长为 0：不按比例误判
        let zeroDuration = await openThenClose(position: 5, duration: 0)
        XCTAssertEqual(zeroDuration?.completed, false, "duration <= 0 不做比例/容差判定")
        XCTAssertEqual(zeroDuration?.listenedSeconds, 5)
    }

    func testPauseResumeSameTrackDoesNotReopenOrClose() async {
        let a = HeartbeatFixtures.track("pa", duration: 200)
        let b = HeartbeatFixtures.track("pb", duration: 200)
        let clock = HeartbeatClock(HeartbeatFixtures.baseNow)
        let playback = FakeHeartbeatPlayback(queue: [a, b], index: 0, mode: .repeatAll)
        let store = HeartbeatSignalStore(files: HeartbeatMemoryFiles())
        let recorder = HeartbeatPlayRecorder(playback: playback, store: store, clock: { clock.now() })
        await recorder.start()
        _ = await hasOpen(recorder)
        await playback.tick(40, duration: 200)
        await playback.update(phase: .playing, position: 40, duration: 200)
        clock.advance(by: 30)
        await playback.update(phase: .paused, position: 40, duration: 200)
        try? await Task.sleep(for: .milliseconds(60))
        let pausedEvents = await store.events()
        XCTAssertTrue(pausedEvents.isEmpty, "中途暂停不关闭事件")
        let openWhilePaused = await recorder.hasOpenEvent
        XCTAssertTrue(openWhilePaused)

        await playback.update(phase: .playing, position: 40, duration: 200)
        await playback.tick(120, duration: 200)
        await playback.update(phase: .playing, position: 120, duration: 200)
        await playback.send(.command(.next))
        let closed = await waitEvents(store, 1)
        XCTAssertTrue(closed)
        let events = await store.events()
        XCTAssertEqual(events[0].track.id, a.id)
        XCTAssertEqual(events[0].startedAt, HeartbeatFixtures.baseNow, "暂停恢复不重开（startedAt 不变）")
        XCTAssertEqual(events[0].listenedSeconds, 120)
        XCTAssertFalse(events[0].completed)
        await recorder.stop()
    }

    func testFailedAndStopCloseOpenEvent() async {
        let a = HeartbeatFixtures.track("fa", duration: 200)
        let b = HeartbeatFixtures.track("fb", duration: 200)
        let playback = FakeHeartbeatPlayback(queue: [a, b], index: 0, mode: .repeatAll)
        let store = HeartbeatSignalStore(files: HeartbeatMemoryFiles())
        let recorder = HeartbeatPlayRecorder(playback: playback, store: store,
                                             clock: { HeartbeatFixtures.baseNow })
        await recorder.start()
        _ = await hasOpen(recorder)
        await playback.tick(30, duration: 200)
        await playback.update(phase: .playing, position: 30, duration: 200)
        await playback.update(phase: .failed(.noSource), position: 30, duration: 200)
        let closedByFailure = await waitEvents(store, 1)
        XCTAssertTrue(closedByFailure)
        let first = await store.events()
        XCTAssertEqual(first[0].track.id, a.id)
        XCTAssertEqual(first[0].listenedSeconds, 30)
        XCTAssertFalse(first[0].completed, "failed 关闭记未播完")
        let openAfterFailure = await recorder.hasOpenEvent
        XCTAssertFalse(openAfterFailure)

        // 重复 failed 不重复关闭。
        await playback.update(phase: .failed(.noSource), position: 30, duration: 200)
        try? await Task.sleep(for: .milliseconds(40))
        let stillOne = await store.events()
        XCTAssertEqual(stillOne.count, 1)

        // 用户重试成功 → 开新事件；stop → idle 关闭。
        await playback.update(phase: .playing, position: 30, duration: 200)
        _ = await hasOpen(recorder)
        await playback.tick(45, duration: 200)
        await playback.update(phase: .playing, position: 45, duration: 200)
        await playback.send(.command(.stop))
        let closedByStop = await waitEvents(store, 2)
        XCTAssertTrue(closedByStop)
        let second = await store.events()
        XCTAssertEqual(second[1].track.id, a.id)
        XCTAssertEqual(second[1].listenedSeconds, 45)
        XCTAssertFalse(second[1].completed, "stop/idle 关闭记未播完")
        let openAfterStop = await recorder.hasOpenEvent
        XCTAssertFalse(openAfterStop)
        await recorder.stop()
    }

    func testStopClosesOpenAndStopsRecording() async {
        let a = HeartbeatFixtures.track("sa", duration: 200)
        let b = HeartbeatFixtures.track("sb", duration: 200)
        let clock = HeartbeatClock(HeartbeatFixtures.baseNow)
        let playback = FakeHeartbeatPlayback(queue: [a, b], index: 0, mode: .repeatAll)
        let store = HeartbeatSignalStore(files: HeartbeatMemoryFiles())
        let recorder = HeartbeatPlayRecorder(playback: playback, store: store, clock: { clock.now() })
        await recorder.start()
        _ = await hasOpen(recorder)
        await playback.tick(40, duration: 200)
        await playback.update(phase: .playing, position: 40, duration: 200)
        _ = await waitUntil { await recorder.openPosition == 40 }
        clock.advance(by: 10)
        await recorder.stop()
        let events = await store.events()
        XCTAssertEqual(events.count, 1)
        XCTAssertEqual(events[0].track.id, a.id)
        XCTAssertEqual(events[0].listenedSeconds, 40)
        XCTAssertFalse(events[0].completed)
        let openAfterStop = await recorder.hasOpenEvent
        XCTAssertFalse(openAfterStop)

        await playback.send(.command(.next))
        try? await Task.sleep(for: .milliseconds(60))
        let afterStop = await store.events()
        XCTAssertEqual(afterStop.count, 1, "stop 后不再记录")
        let stillClosed = await recorder.hasOpenEvent
        XCTAssertFalse(stillClosed)
    }

    func testRestartDoesNotRetainOpenEvent() async {
        let files = HeartbeatMemoryFiles()
        let a = HeartbeatFixtures.track("ra1", duration: 200)
        let b = HeartbeatFixtures.track("rb1", duration: 200)
        let playback1 = FakeHeartbeatPlayback(queue: [a], index: 0, mode: .repeatAll)
        let store1 = HeartbeatSignalStore(files: files)
        let recorder1 = HeartbeatPlayRecorder(playback: playback1, store: store1,
                                              clock: { HeartbeatFixtures.baseNow })
        await recorder1.start()
        _ = await hasOpen(recorder1)
        await playback1.tick(55, duration: 200)
        await playback1.update(phase: .playing, position: 55, duration: 200)
        try? await Task.sleep(for: .milliseconds(50))
        let beforeRestart = await store1.events()
        XCTAssertTrue(beforeRestart.isEmpty, "open 事件只在内存")

        // 模拟杀进程重启：新 store/recorder 读同一份文件；旧 open 不保留。
        let store2 = HeartbeatSignalStore(files: files)
        let playback2 = FakeHeartbeatPlayback(queue: [b], index: 0, mode: .repeatAll)
        let recorder2 = HeartbeatPlayRecorder(playback: playback2, store: store2,
                                              clock: { HeartbeatFixtures.baseNow })
        let restored = await store2.events()
        XCTAssertTrue(restored.isEmpty, "重启不保留 open event")
        await recorder2.start()
        _ = await hasOpen(recorder2)
        await recorder2.stop()
        let afterRestart = await store2.events()
        XCTAssertEqual(afterRestart.count, 1)
        XCTAssertEqual(afterRestart[0].track.id, b.id)
        await recorder1.stop()
    }

    func testSameTrackReplayClosesPreviousCompletedAndOpensNew() async {
        let a = HeartbeatFixtures.track("rpa", duration: 200)
        let b = HeartbeatFixtures.track("rpb", duration: 200)
        let clock = HeartbeatClock(HeartbeatFixtures.baseNow)
        let playback = FakeHeartbeatPlayback(queue: [a, b], index: 0, mode: .repeatOne)
        let store = HeartbeatSignalStore(files: HeartbeatMemoryFiles())
        let recorder = HeartbeatPlayRecorder(playback: playback, store: store, clock: { clock.now() })
        await recorder.start()
        _ = await hasOpen(recorder)
        await playback.tick(199.6, duration: 200)
        await playback.update(phase: .playing, position: 199.6, duration: 200)

        // 单曲循环/手动重播：同曲重新进入 resolving、position=0 → 上一事件按「到尾」结束，开新事件。
        clock.advance(by: 10)
        await playback.update(phase: .resolving, position: 0, duration: 200)
        let closed = await waitEvents(store, 1)
        XCTAssertTrue(closed)
        let first = await store.events()
        XCTAssertEqual(first[0].track.id, a.id)
        XCTAssertEqual(first[0].listenedSeconds, 199.6)
        XCTAssertTrue(first[0].completed)
        let reopened = await recorder.hasOpenEvent
        XCTAssertTrue(reopened, "重播开新事件")

        await playback.tick(20, duration: 200)
        await playback.update(phase: .playing, position: 20, duration: 200)
        await playback.send(.command(.next))
        let closedSecond = await waitEvents(store, 2)
        XCTAssertTrue(closedSecond)
        let events = await store.events()
        XCTAssertEqual(events[1].track.id, a.id)
        XCTAssertEqual(events[1].startedAt, HeartbeatFixtures.baseNow.addingTimeInterval(10))
        XCTAssertEqual(events[1].listenedSeconds, 20)
        XCTAssertFalse(events[1].completed)
        await recorder.stop()
    }

    func testStartIsIdempotent() async {
        let a = HeartbeatFixtures.track("ida", duration: 200)
        let b = HeartbeatFixtures.track("idb", duration: 200)
        let playback = FakeHeartbeatPlayback(queue: [a, b], index: 0, mode: .repeatAll)
        let store = HeartbeatSignalStore(files: HeartbeatMemoryFiles())
        let recorder = HeartbeatPlayRecorder(playback: playback, store: store,
                                             clock: { HeartbeatFixtures.baseNow })
        await recorder.start()
        await recorder.start()
        _ = await hasOpen(recorder)
        await playback.tick(100, duration: 200)
        await playback.update(phase: .playing, position: 100, duration: 200)
        await playback.send(.command(.next))
        let closed = await waitEvents(store, 1)
        XCTAssertTrue(closed)
        try? await Task.sleep(for: .milliseconds(60))
        let events = await store.events()
        XCTAssertEqual(events.count, 1, "重复 start 不重复订阅")
        XCTAssertEqual(events[0].listenedSeconds, 100)
        await recorder.stop()
    }

    /// 回归（2026-12-18 CI logic macOS 实测）：stop 与在途 handle 交错时，迟到更新不得重新开 open 事件
    /// （否则 stop 后 hasOpenEvent 恒真，后续更新还会多写一条事件）。用挂起 append 把竞态变成确定性窗口。
    func testStopDuringInFlightRecordDoesNotReopenOpenEvent() async {
        let a = HeartbeatFixtures.track("ga", duration: 200)
        let b = HeartbeatFixtures.track("gb", duration: 200)
        let playback = FakeHeartbeatPlayback(queue: [a, b], index: 0, mode: .repeatAll)
        let base = HeartbeatSignalStore(files: HeartbeatMemoryFiles())
        let gated = GatedHeartbeatStore(base: base)
        let recorder = HeartbeatPlayRecorder(playback: playback, store: gated,
                                             clock: { HeartbeatFixtures.baseNow })
        await recorder.start()
        _ = await hasOpen(recorder)
        await playback.tick(40, duration: 200)
        await playback.update(phase: .playing, position: 40, duration: 200)
        _ = await waitUntil { await recorder.openPosition == 40 }

        // 切曲：handle 先关旧事件 → append 被闸住；此时 stop 并放行。
        await playback.send(.command(.next))
        let entered = await waitUntil { await gated.appendEntered }
        XCTAssertTrue(entered, "换曲关闭事件未进入 append")
        await recorder.stop()
        await gated.releaseAppend()
        try? await Task.sleep(for: .milliseconds(80))

        let events = await base.events()
        XCTAssertEqual(events.count, 1, "只应有关闭的那一条")
        let open = await recorder.hasOpenEvent
        XCTAssertFalse(open, "stop 后迟到更新不得重新开事件")
        await recorder.stop()
    }
}

/// 测试用：让第一次 `append` 在挂起处等待，制造「stop 与在途记录交错」的确定性窗口。
private actor GatedHeartbeatStore: HeartbeatSignalStoring {
    private let base: HeartbeatSignalStore
    private var gateArmed = true
    private var released = false
    private var releaseWaiter: CheckedContinuation<Void, Never>?
    private(set) var appendEntered = false

    init(base: HeartbeatSignalStore) { self.base = base }

    func append(_ event: HeartbeatPlayEvent) async {
        if gateArmed {
            gateArmed = false
            appendEntered = true
            if !released {
                await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                    if released {
                        continuation.resume()
                    } else {
                        releaseWaiter = continuation
                    }
                }
            }
        }
        await base.append(event)
    }

    func releaseAppend() {
        released = true
        releaseWaiter?.resume()
        releaseWaiter = nil
    }

    func events() async -> [HeartbeatPlayEvent] { await base.events() }
    func dislikedSongs() async -> Set<TrackID> { await base.dislikedSongs() }
    func dislikedArtists() async -> Set<String> { await base.dislikedArtists() }
    func dislike(track: TrackID, artist: String?) async {
        await base.dislike(track: track, artist: artist)
    }
    func restoreDislikes() async { await base.restoreDislikes() }
    func dislikedCount() async -> Int { await base.dislikedCount() }
}

