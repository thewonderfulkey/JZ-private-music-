import Foundation
import XCTest
import JZCore
@testable import JZDomain

private actor ExportMemoryFiles: FileStore {
    private var storage: [String: Data] = [:]
    private var failingWrites: [String: AppFailure] = [:]
    private var failingReads: [String: AppFailure] = [:]
    private(set) var writtenPaths: [String] = []

    func read(at path: String) async throws(AppFailure) -> Data {
        if let failure = failingReads[path] { throw failure }
        guard let data = storage[path] else { throw AppFailure.fileMissing }
        return data
    }

    func writeAtomically(_ data: Data, to path: String) async throws(AppFailure) {
        if let failure = failingWrites[path] { throw failure }
        storage[path] = data
        writtenPaths.append(path)
    }

    func remove(at path: String) async throws(AppFailure) {
        guard storage.removeValue(forKey: path) != nil else { throw AppFailure.fileMissing }
    }

    func put(_ path: String, _ data: Data) { storage[path] = data }
    func raw(_ path: String) -> Data? { storage[path] }
    func failWrites(_ paths: Set<String>, with failure: AppFailure = .diskFull) {
        for path in paths { failingWrites[path] = failure }
    }
    func failRead(_ path: String, with failure: AppFailure) { failingReads[path] = failure }
    func successfulWrites() -> [String] { writtenPaths }
}

private let exportFixedDate = Date(timeIntervalSince1970: 1_797_000_000)
private let exportFixedFileName = "favorites-2026-12-11T14-40-00Z.json"

private func fixedClock() -> @Sendable () -> Date {
    { exportFixedDate }
}

private func exportTrack(_ index: Int) -> DisplayedTrack {
    DisplayedTrack(
        id: TrackID(platform: MusicPlatform.qq.rawValue, raw: "export-\(index)"),
        title: "导出歌\(index)",
        artists: ["歌手\(index)"],
        album: "专辑\(index)",
        duration: 210,
        coverURL: nil,
        platform: .qq
    )
}

final class FavoritesExporterTests: XCTestCase {
    func testExportCopiesSourceBytesExactlyAndUsesPolicyPath() async throws {
        let files = ExportMemoryFiles()
        guard let sourcePath = MigrationPaths.newFile(for: .favorites) else {
            return XCTFail("MigrationPaths 必须有收藏路径")
        }
        let sourceBytes = Data([0x7B, 0x22, 0xE5, 0x96, 0x9C, 0xFF, 0x00, 0x0A, 0x7D])
        await files.put(sourcePath, sourceBytes)
        let exporter = FavoritesExporter(files: files, clock: fixedClock())

        let result = try await exporter.exportFavorites()

        let expectedPath = ExportPolicies.directory + "/" + exportFixedFileName
        XCTAssertEqual(result.fileName, exportFixedFileName)
        XCTAssertEqual(result.path, expectedPath)
        XCTAssertEqual(result.path, "诊断/favorites-2026-12-11T14-40-00Z.json")
        XCTAssertEqual(result.bytes, sourceBytes.count)
        XCTAssertEqual(result.fileName, ExportPolicies.favoritesFileName(at: exportFixedDate))

        let exported = await files.raw(expectedPath)
        XCTAssertEqual(exported, sourceBytes)
        let sourceAfter = await files.raw(sourcePath)
        XCTAssertEqual(sourceAfter, sourceBytes)
        let writes = await files.successfulWrites()
        XCTAssertEqual(writes, [expectedPath])
    }

    func testExportMatchesWhatLibraryStorePersists() async throws {
        let files = ExportMemoryFiles()
        let library = LibraryStore(files: files)
        await library.addFavorite(exportTrack(1))

        guard let sourcePath = MigrationPaths.newFile(for: .favorites) else {
            return XCTFail("MigrationPaths 必须有收藏路径")
        }
        let stored = await files.raw(sourcePath)
        XCTAssertNotNil(stored)

        let exporter = FavoritesExporter(files: files, clock: fixedClock())
        let result = try await exporter.exportFavorites()

        let exported = await files.raw(result.path)
        XCTAssertEqual(exported, stored)
        XCTAssertEqual(result.bytes, stored?.count)
        XCTAssertEqual(result.fileName, exportFixedFileName)
    }

    func testMissingSourceThrowsFileMissingWithoutWriting() async {
        let files = ExportMemoryFiles()
        let exporter = FavoritesExporter(files: files, clock: fixedClock())

        do {
            _ = try await exporter.exportFavorites()
            XCTFail("缺源必须抛 .fileMissing")
        } catch let failure {
            XCTAssertEqual(failure, .fileMissing)
        }
        let writes = await files.successfulWrites()
        XCTAssertEqual(writes, [])
        let exported = await files.raw(ExportPolicies.directory + "/" + exportFixedFileName)
        XCTAssertNil(exported)
    }

    func testWriteFailurePropagatesUnchanged() async {
        let files = ExportMemoryFiles()
        guard let sourcePath = MigrationPaths.newFile(for: .favorites) else {
            return XCTFail("MigrationPaths 必须有收藏路径")
        }
        await files.put(sourcePath, Data("favorites".utf8))
        let targetPath = ExportPolicies.directory + "/" + exportFixedFileName
        await files.failWrites([targetPath], with: .diskFull)
        let exporter = FavoritesExporter(files: files, clock: fixedClock())

        do {
            _ = try await exporter.exportFavorites()
            XCTFail("写失败必须向上抛，不能静默")
        } catch let failure {
            XCTAssertEqual(failure, .diskFull)
        }
        let exported = await files.raw(targetPath)
        XCTAssertNil(exported)
    }

    func testWritePermissionFailurePropagatesUnchanged() async {
        let files = ExportMemoryFiles()
        guard let sourcePath = MigrationPaths.newFile(for: .favorites) else {
            return XCTFail("MigrationPaths 必须有收藏路径")
        }
        await files.put(sourcePath, Data("favorites".utf8))
        let targetPath = ExportPolicies.directory + "/" + exportFixedFileName
        await files.failWrites([targetPath], with: .permissionDenied(.files))
        let exporter = FavoritesExporter(files: files, clock: fixedClock())

        do {
            _ = try await exporter.exportFavorites()
            XCTFail("写失败必须向上抛，不能静默")
        } catch let failure {
            XCTAssertEqual(failure, .permissionDenied(.files))
        }
    }

    func testReadFailureOtherThanMissingPropagates() async {
        let files = ExportMemoryFiles()
        guard let sourcePath = MigrationPaths.newFile(for: .favorites) else {
            return XCTFail("MigrationPaths 必须有收藏路径")
        }
        await files.put(sourcePath, Data("favorites".utf8))
        await files.failRead(sourcePath, with: .permissionDenied(.files))
        let exporter = FavoritesExporter(files: files, clock: fixedClock())

        do {
            _ = try await exporter.exportFavorites()
            XCTFail("非缺源读失败必须原样上抛")
        } catch let failure {
            XCTAssertEqual(failure, .permissionDenied(.files))
        }
        let writes = await files.successfulWrites()
        XCTAssertEqual(writes, [])
    }

    func testOverriddenSourcePathIsUsed() async throws {
        let files = ExportMemoryFiles()
        let customSource = "Data/CustomFavorites.json"
        let bytes = Data("custom".utf8)
        await files.put(customSource, bytes)
        let exporter = FavoritesExporter(files: files, sourcePath: customSource, clock: fixedClock())

        let result = try await exporter.exportFavorites()

        XCTAssertEqual(result.path, ExportPolicies.directory + "/" + exportFixedFileName)
        let exported = await files.raw(result.path)
        XCTAssertEqual(exported, bytes)
    }

    func testOverriddenSourcePathMissingThrowsEvenWhenDefaultExists() async {
        let files = ExportMemoryFiles()
        guard let defaultSource = MigrationPaths.newFile(for: .favorites) else {
            return XCTFail("MigrationPaths 必须有收藏路径")
        }
        await files.put(defaultSource, Data("default".utf8))
        let exporter = FavoritesExporter(files: files, sourcePath: "Data/NotThere.json",
                                         clock: fixedClock())

        do {
            _ = try await exporter.exportFavorites()
            XCTFail("覆盖的源路径缺失时必须抛 .fileMissing")
        } catch let failure {
            XCTAssertEqual(failure, .fileMissing)
        }
        let writes = await files.successfulWrites()
        XCTAssertEqual(writes, [])
    }
}
