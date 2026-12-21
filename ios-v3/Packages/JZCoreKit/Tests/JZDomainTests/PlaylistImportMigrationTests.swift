import XCTest
import Foundation
import JZCore
@testable import JZDomain

/// 旧歌单时间归一：`MigrationEngine`（旧→新）与 `ImportedPlaylistSnapshotReader`（心动只读）两处口径。
final class PlaylistImportMigrationTests: XCTestCase {
    private let legacyRefSeconds: Double = 780_000_000
    private let expectedUnix: Double = 1_758_307_200

    private func lyricsTrack(_ raw: String) -> Track {
        Track(platform: "qq", platformID: raw, name: "歌\(raw)", singer: "歌手",
              album: "专辑", duration: 200, picURL: nil)
    }

    private func oldPlaylistsData() -> Data {
        let old = ImportedPlaylist(
            platform: "qq", sourceID: "8887675900", name: "2001-2010", creator: "Roma",
            cover: "https://x.example/c.jpg", songs: [lyricsTrack("a"), lyricsTrack("b")],
            importedAt: legacyRefSeconds)
        do { return try JSONEncoder().encode([old]) } catch {
            XCTFail("旧快照编码失败：\(error)")
            return Data()
        }
    }

    // MARK: - MigrationEngine

    private actor PIMigrateLegacy: LegacySource {
        private let files: [String: Data]
        private(set) var reads = 0
        init(files: [String: Data]) { self.files = files }
        func exists(_ path: String) async -> Bool { files[path] != nil }
        func read(_ path: String) async throws(AppFailure) -> Data {
            reads += 1
            guard let data = files[path] else { throw AppFailure.fileMissing }
            return data
        }
        func list(_ path: String) async -> [LegacyFileEntry] { [] }
        func size(of path: String) async -> Int64? { files[path].map { Int64($0.count) } }
    }

    private struct PIMigratePrefs: LegacyPreferences {
        func value(forKey key: String) async -> SettingValue? { nil }
    }

    private actor PIMigrateFiles: FileStore {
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
        func raw(_ path: String) -> Data? { storage[path] }
    }

    func testMigrationEngineNormalizesLegacyImportedAt() async throws {
        let legacy = PIMigrateLegacy(files: [LegacyLayout.importedPlaylists: oldPlaylistsData()])
        let files = PIMigrateFiles()
        let engine = MigrationEngine(files: files, legacy: legacy, preferences: PIMigratePrefs())
        let report = await engine.run()
        let category = report.category(.importedPlaylists)
        XCTAssertEqual(category?.status, "ok")
        XCTAssertEqual(category?.read, 1)

        let rawData = await files.raw("Data/ImportedPlaylists.json")
        let raw = try XCTUnwrap(rawData)
        let payload = try JSONDecoder().decode(Envelope<[PlaylistSnapshot]>.self, from: raw).payload
        XCTAssertEqual(payload.count, 1)
        XCTAssertEqual(payload[0].name, "2001-2010")
        XCTAssertEqual(payload[0].importedAt, expectedUnix, accuracy: 0.001,
                       "迁移写入前必须把 2001 纪元秒归一为 Unix 秒")
        XCTAssertEqual(payload[0].songs.map(\.platformID), ["a", "b"])
    }

    func testMigrationEngineDoesNotOverwriteExistingNewPlaylists() async throws {
        let files = PIMigrateFiles()
        let existingNew = PlaylistSnapshot(
            platform: "qq", sourceID: "new", name: "新导入", creator: "", cover: nil,
            songs: [lyricsTrack("new")], importedAt: 1_700_000_000)
        do {
            try await JSONFileStore(files: files).save([existingNew],
                                                       to: "Data/ImportedPlaylists.json")
        } catch {
            return XCTFail("seed 新文件失败：\(error)")
        }
        let legacy = PIMigrateLegacy(files: [LegacyLayout.importedPlaylists: oldPlaylistsData()])
        let engine = MigrationEngine(files: files, legacy: legacy, preferences: PIMigratePrefs())
        let report = await engine.run()

        let rawData = await files.raw("Data/ImportedPlaylists.json")
        let raw = try XCTUnwrap(rawData)
        let payload = try JSONDecoder().decode(Envelope<[PlaylistSnapshot]>.self, from: raw).payload
        XCTAssertEqual(payload.map(\.name), ["新导入"], "Data 已存在：不重导、不被旧文件覆盖")
        XCTAssertEqual(payload[0].importedAt, 1_700_000_000, accuracy: 0.001)
        let legacyReads = await legacy.reads
        XCTAssertEqual(legacyReads, 0, "新文件存在时 MigrationEngine 不读旧歌单")
        XCTAssertEqual(report.category(.importedPlaylists)?.read, 0)
    }

    // MARK: - 心动只读口

    private actor PIReaderFiles: FileStore {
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
        func raw(_ path: String) async -> Data? { storage[path] }
    }

    func testHeartbeatReaderNormalizesLegacyImportedAt() async throws {
        let files = PIReaderFiles()
        let legacySnapshot = PlaylistSnapshot(
            platform: "qq", sourceID: "1", name: "旧歌单", creator: "", cover: nil,
            songs: [lyricsTrack("old")], importedAt: legacyRefSeconds)
        let newSnapshot = PlaylistSnapshot(
            platform: "qq", sourceID: "2", name: "新歌单", creator: "", cover: nil,
            songs: [lyricsTrack("new")], importedAt: 1_700_000_000)
        do {
            try await JSONFileStore(files: files).save([legacySnapshot, newSnapshot],
                                                       to: "Data/ImportedPlaylists.json")
        } catch {
            return XCTFail("seed 新文件失败：\(error)")
        }

        let reader = ImportedPlaylistSnapshotReader(files: files)
        let signals = await reader.importedSignals()
        XCTAssertEqual(signals.count, 2)
        let old = try XCTUnwrap(signals.first { $0.playlistName == "旧歌单" })
        let new = try XCTUnwrap(signals.first { $0.playlistName == "新歌单" })
        XCTAssertEqual(old.at, Date(timeIntervalSince1970: expectedUnix),
                       "旧 2001 纪元秒读入心动前必须归一")
        XCTAssertEqual(new.at, Date(timeIntervalSince1970: 1_700_000_000),
                       "Unix 秒新值不变")
    }
}
