import Foundation
import XCTest
@testable import JZCore
@testable import JZDomain

private actor RecordingStore: FileStore {
    private var storage: [String: Data]
    private(set) var writtenPaths: [String] = []
    private var failingWrites: Set<String> = []

    init(storage: [String: Data] = [:]) { self.storage = storage }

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

private actor FakeLegacySource: LegacySource {
    private var files: [String: Data]
    private var dirs: [String: [LegacyFileEntry]]
    private(set) var readCounts: [String: Int] = [:]

    init(files: [String: Data], dirs: [String: [LegacyFileEntry]]) {
        self.files = files
        self.dirs = dirs
    }

    func exists(_ path: String) async -> Bool {
        files[path] != nil || dirs[path] != nil
    }

    func read(_ path: String) async throws(AppFailure) -> Data {
        readCounts[path, default: 0] += 1
        guard let data = files[path] else { throw AppFailure.fileMissing }
        return data
    }

    func list(_ path: String) async -> [LegacyFileEntry] {
        dirs[path] ?? []
    }

    func size(of path: String) async -> Int64? {
        guard let data = files[path] else { return nil }
        return Int64(data.count)
    }

    func readCount(_ path: String) -> Int { readCounts[path] ?? 0 }
    func put(_ path: String, _ data: Data) { files[path] = data }
}

private struct FakePrefs: LegacyPreferences {
    var values: [String: SettingValue]
    func value(forKey key: String) async -> SettingValue? { values[key] }
}

private let songJSON = #"{"platform":"qq","platformID":"A1","name":"晴天","singer":"周杰伦","album":"叶惠美","duration":269,"picURL":"https://x/1.jpg"}"#

private func makeLegacy() -> (FakeLegacySource, FakePrefs) {
    let files: [String: Data] = [
        LegacyLayout.favorites: Data("[\(songJSON)]".utf8),
        LegacyLayout.recentPlays: Data("[\(songJSON)]".utf8),
        LegacyLayout.searchHistory: Data(#"["晴天","七里香"]"#.utf8),
        LegacyLayout.recognizeHistory: Data("[\(songJSON)]".utf8),
        LegacyLayout.importedPlaylists: Data(
            #"[{"platform":"netease","sourceID":"P1","name":"歌单","creator":"我","cover":"https://x/c.jpg","songs":[\#(songJSON)],"importedAt":780000000}]"#.utf8
        ),
        LegacyLayout.downloadRecords: Data(
            #"[{"id":"11111111-1111-1111-1111-111111111111","song":\#(songJSON),"streamURL":"https://s","backendName":"QQ","quality":"320k","fileName":"周杰伦 - 晴天.mp3","localPath":"/var/mobile/Containers/Data/Application/ABC/Documents/Download/Music/周杰伦 - 晴天.mp3","status":"completed","progress":1,"receivedBytes":100,"totalBytes":100,"createdAt":0,"finishedAt":0}]"#.utf8
        ),
    ]
    let dirs: [String: [LegacyFileEntry]] = [
        LegacyLayout.companionCoverDir: [
            LegacyFileEntry(name: "周杰伦 - 晴天.jpg", size: 10),
            LegacyFileEntry(name: "周杰伦 - 七里香.jpg", size: 20),
        ],
        LegacyLayout.companionLyricsDir: [
            LegacyFileEntry(name: "周杰伦 - 晴天.lrc", size: 5),
        ],
        LegacyLayout.playbackCacheDir: [
            LegacyFileEntry(name: "index.json", size: 100),
            LegacyFileEntry(name: "p_1.mp3", size: 1000),
        ],
    ]
    let prefs = FakePrefs(values: [
        "appearance": .string("dark"),
        "wifi_only": .bool(false),
        "lyrics_cache_limit": .int(300),
        "play_mode": .string("shuffle"),
        "lyric_offset_by_song": .intMap(["qq_1": 50]),
        "rec_seconds": .int(15),
    ])
    return (FakeLegacySource(files: files, dirs: dirs), prefs)
}

private func payloadTracks(_ data: Data?) throws -> [Track] {
    let data = try XCTUnwrap(data)
    return try JSONDecoder().decode(Envelope<[Track]>.self, from: data).payload
}

final class MigrationEngineTests: XCTestCase {
    func testDryRunCountsAllNineCategories() async {
        let (legacy, prefs) = makeLegacy()
        let engine = MigrationEngine(files: RecordingStore(), legacy: legacy, preferences: prefs)
        let report = await engine.dryRun()

        XCTAssertEqual(report.mode, .dryRun)
        XCTAssertEqual(report.categories.count, 9)
        XCTAssertEqual(report.category(.favorites)?.read, 1)
        XCTAssertEqual(report.category(.recentPlays)?.read, 1)
        XCTAssertEqual(report.category(.searchHistory)?.read, 2)
        XCTAssertEqual(report.category(.recognizeHistory)?.read, 1)
        XCTAssertEqual(report.category(.importedPlaylists)?.read, 1)
        XCTAssertEqual(report.category(.downloadRecords)?.read, 1)
        XCTAssertEqual(report.category(.downloadRecords)?.filesExpected, 1)
        XCTAssertEqual(report.category(.downloadRecords)?.filesPresent, 0)
        XCTAssertEqual(report.category(.settings)?.read, 6)
        XCTAssertEqual(report.category(.companions)?.filesExpected, 3)
        XCTAssertEqual(report.category(.playbackCache)?.filesExpected, 2)
        XCTAssertTrue(report.categories.allSatisfy { $0.status == "ok" })
    }

    func testRunWritesNewFormatFilesAndMarker() async throws {
        let (legacy, prefs) = makeLegacy()
        let files = RecordingStore()
        let engine = MigrationEngine(files: files, legacy: legacy, preferences: prefs)
        let report = await engine.run()

        XCTAssertEqual(report.mode, .run)
        XCTAssertEqual(report.categories.filter { $0.status != "ok" }.count, 0)
        for category in DataCategory.allCases {
            guard let path = MigrationPaths.newFile(for: category) else { continue }
            let data = await files.raw(path)
            XCTAssertNotNil(data, "\(category) 应写出 \(path)")
            let outcome = await JSONFileStore(files: files).load([String: SettingValue].self, from: path)
            if category == .settings {
                guard case .loaded(let settings) = outcome else {
                    return XCTFail("设置文件应能读回")
                }
                XCTAssertEqual(settings["appearance"], .string("dark"))
                XCTAssertEqual(settings["wifiOnlyDownload"], .bool(false))
                XCTAssertEqual(settings["lyricsCacheLimit"], .int(300))
            }
        }
        let markerRaw = await files.raw(MigrationPaths.marker)
        XCTAssertNotNil(markerRaw)
        let marker = await engine.marker()
        XCTAssertNotNil(marker)
    }

    func testSecondRunIsIdempotentAndSkipsDoneWork() async throws {
        let (legacy, prefs) = makeLegacy()
        let files = RecordingStore()
        let engine = MigrationEngine(files: files, legacy: legacy, preferences: prefs)
        _ = await engine.run()
        let firstFavorites = await files.raw(MigrationPaths.newFile(for: .favorites)!)

        let second = MigrationEngine(files: files, legacy: legacy, preferences: prefs)
        let report = await second.run()
        XCTAssertEqual(report.categories.filter { $0.status == "skipped" }.count, 9)
        let favoritesReads = await legacy.readCount(LegacyLayout.favorites)
        XCTAssertEqual(favoritesReads, 1)
        let secondFavorites = await files.raw(MigrationPaths.newFile(for: .favorites)!)
        XCTAssertEqual(try payloadTracks(firstFavorites), try payloadTracks(secondFavorites),
                       "重跑必须产出完全相同的 payload（信封里的 savedAt 允许变）")
    }

    func testResumeAfterInterruptionContinuesRemainingCategories() async throws {
        let (legacy, prefs) = makeLegacy()
        let files = RecordingStore()
        await files.failWrites([MigrationPaths.newFile(for: .downloadRecords)!])

        let first = MigrationEngine(files: files, legacy: legacy, preferences: prefs)
        let firstReport = await first.run()
        XCTAssertEqual(firstReport.category(.favorites)?.status, "ok")
        XCTAssertEqual(firstReport.category(.downloadRecords)?.status, "degraded")
        XCTAssertEqual(firstReport.category(.settings)?.status, "ok", "一类失败不能拖垮后面的类")

        await files.failWrites([])
        let second = MigrationEngine(files: files, legacy: legacy, preferences: prefs)
        let secondReport = await second.run()
        XCTAssertEqual(secondReport.category(.downloadRecords)?.status, "ok")
        XCTAssertEqual(secondReport.category(.favorites)?.status, "skipped")
        let favoritesReads = await legacy.readCount(LegacyLayout.favorites)
        XCTAssertEqual(favoritesReads, 1, "已完成的类不得重读旧数据")
        let downloadsReads = await legacy.readCount(LegacyLayout.downloadRecords)
        XCTAssertEqual(downloadsReads, 2, "失败的那类要重读一次")
    }

    func testLegacyChangeInvalidatesMarker() async throws {
        let (legacy, prefs) = makeLegacy()
        let files = RecordingStore()
        _ = await MigrationEngine(files: files, legacy: legacy, preferences: prefs).run()

        await legacy.put(LegacyLayout.favorites, Data("[\(songJSON),\(songJSON)]".utf8))
        let report = await MigrationEngine(files: files, legacy: legacy, preferences: prefs).run()
        XCTAssertEqual(report.category(.favorites)?.status, "ok", "旧数据变了必须重迁")
        let favoritesReads = await legacy.readCount(LegacyLayout.favorites)
        XCTAssertEqual(favoritesReads, 2)
        XCTAssertEqual(report.category(.favorites)?.read, 2)
    }

    func testWritesOnlyUnderDataDirectory() async {
        let (legacy, prefs) = makeLegacy()
        let files = RecordingStore()
        _ = await MigrationEngine(files: files, legacy: legacy, preferences: prefs).run()
        let written = await files.writtenPaths
        XCTAssertFalse(written.isEmpty)
        XCTAssertTrue(written.allSatisfy { $0.hasPrefix("Data/") }, "只许写新格式目录：\(written)")
    }
}
