import Foundation
import XCTest
import JZCore
@testable import JZDomain

final class AppVersionTests: XCTestCase {
    func testDisplayCombinesVersionAndBuild() {
        XCTAssertEqual(AppVersion(version: "2.5.0", build: "1").display, "2.5.0 (1)")
        XCTAssertEqual(AppVersion(version: "2.5.0", build: "1234").display, "2.5.0 (1234)")
    }

    func testDisplayKeepsMissingMarker() {
        XCTAssertEqual(AppVersion(version: "—", build: "—").display, "— (—)")
    }

    func testEqualityAndFields() {
        let version = AppVersion(version: "2.5.0", build: "7")
        XCTAssertEqual(version.version, "2.5.0")
        XCTAssertEqual(version.build, "7")
        XCTAssertEqual(version, AppVersion(version: "2.5.0", build: "7"))
        XCTAssertNotEqual(version, AppVersion(version: "2.5.0", build: "8"))
        XCTAssertNotEqual(version, AppVersion(version: "2.5.1", build: "7"))
    }
}

final class SettingsAdminValueTests: XCTestCase {
    func testMediaCacheUsageValueType() {
        let usage = MediaCacheUsage(count: 3, bytes: 12_345)
        XCTAssertEqual(usage.count, 3)
        XCTAssertEqual(usage.bytes, 12_345)
        XCTAssertEqual(usage, MediaCacheUsage(count: 3, bytes: 12_345))
        XCTAssertNotEqual(usage, MediaCacheUsage(count: 2, bytes: 12_345))
    }

    func testBackupExclusionStatusValueType() {
        let status = BackupExclusionStatus(excluded: true, applied: 4, failed: 1)
        XCTAssertEqual(status.excluded, true)
        XCTAssertEqual(status.applied, 4)
        XCTAssertEqual(status.failed, 1)
        XCTAssertEqual(status, BackupExclusionStatus(excluded: true, applied: 4, failed: 1))
        XCTAssertNotEqual(status, BackupExclusionStatus(excluded: false, applied: 4, failed: 1))
    }

    func testFavoritesExportResultValueType() {
        let result = FavoritesExportResult(
            fileName: "favorites-2026-12-11T14-40-00Z.json",
            path: "诊断/favorites-2026-12-11T14-40-00Z.json",
            bytes: 42
        )
        XCTAssertEqual(result.fileName, "favorites-2026-12-11T14-40-00Z.json")
        XCTAssertEqual(result.path, "诊断/favorites-2026-12-11T14-40-00Z.json")
        XCTAssertEqual(result.bytes, 42)
        XCTAssertEqual(result, FavoritesExportResult(
            fileName: "favorites-2026-12-11T14-40-00Z.json",
            path: "诊断/favorites-2026-12-11T14-40-00Z.json",
            bytes: 42
        ))
    }

    func testDiagnosticEntryValueType() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let entry = DiagnosticEntry(level: .warning, event: "media-cache.size-failed", at: date)
        XCTAssertEqual(entry.level, .warning)
        XCTAssertEqual(entry.event, "media-cache.size-failed")
        XCTAssertEqual(entry.at, date)
        XCTAssertEqual(entry, DiagnosticEntry(level: .warning, event: "media-cache.size-failed", at: date))
        XCTAssertNotEqual(entry, DiagnosticEntry(level: .info, event: "media-cache.size-failed", at: date))
    }
}
