import XCTest
@testable import JZCore

final class ExportPoliciesDiagnosticsTests: XCTestCase {
    private func isoDate(_ string: String) throws -> Date {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return try XCTUnwrap(formatter.date(from: string), "ISO8601 解析失败：\(string)")
    }

    // MARK: - 前缀与目录（K10：两套导出不混）

    func testDiagnosticsPrefixIsDistinctFromFavoritesPrefix() {
        XCTAssertEqual(ExportPolicies.favoritesPrefix, "favorites-")
        XCTAssertEqual(ExportPolicies.diagnosticsPrefix, "diagnostics-")
        XCTAssertNotEqual(ExportPolicies.favoritesPrefix, ExportPolicies.diagnosticsPrefix,
                          "诊断与收藏导出前缀必须不同（K10）")
        XCTAssertFalse(ExportPolicies.favoritesPrefix.hasPrefix(ExportPolicies.diagnosticsPrefix))
        XCTAssertFalse(ExportPolicies.diagnosticsPrefix.hasPrefix(ExportPolicies.favoritesPrefix))
        XCTAssertTrue(ExportPolicies.favoritesPrefix.hasSuffix("-"))
        XCTAssertTrue(ExportPolicies.diagnosticsPrefix.hasSuffix("-"))
        XCTAssertEqual(ExportPolicies.directory, "诊断")
        XCTAssertEqual(ExportPolicies.fileExtension, "json")
    }

    // MARK: - 上限常量（K9）

    func testDiagnosticsLimitConstantsMatchContract() {
        XCTAssertEqual(ExportPolicies.maxDiagnosticsBytes, 5_000_000,
                       "单份诊断文件上限必须严格小于 5,000,000 字节")
        XCTAssertEqual(ExportPolicies.maxDiagnosticsLogEntries, DiagnosticsPolicy.bufferEntries,
                       "诊断日志条数必须与 DiagnosticsPolicy 缓冲同源")
        XCTAssertEqual(ExportPolicies.maxDiagnosticsLogEntries, 200)
        XCTAssertEqual(DiagnosticsPolicy.bufferEntries, 200)
        XCTAssertEqual(ExportPolicies.maxDiagnosticsFailures, 200)
        XCTAssertEqual(ExportPolicies.maxDiagnosticsEventCharacters, 2_000)
        XCTAssertEqual(ExportPolicies.diagnosticsSchemaVersion, 1)
        XCTAssertEqual(ExportPolicies.diagnosticsFormat, "jz-diagnostics")
        // 上限之间不矛盾：单条日志上限远小于整份文件上限。
        XCTAssertLessThan(ExportPolicies.maxDiagnosticsEventCharacters, ExportPolicies.maxDiagnosticsBytes)
    }

    // MARK: - 文件名

    func testFavoritesFileNameOutputIsUnchanged() {
        let date = Date(timeIntervalSince1970: 1_797_000_000)
        XCTAssertEqual(ExportPolicies.favoritesFileName(at: date),
                       "favorites-2026-12-11T14-40-00Z.json",
                       "收藏导出文件名必须逐字不变（M5 已验）")
    }

    func testDiagnosticsFileNameFormat() {
        let date = Date(timeIntervalSince1970: 1_797_000_000)
        let fileName = ExportPolicies.diagnosticsFileName(at: date)
        XCTAssertEqual(fileName, "diagnostics-2026-12-11T14-40-00Z.json")
        XCTAssertTrue(fileName.hasPrefix(ExportPolicies.diagnosticsPrefix))
        XCTAssertTrue(fileName.hasSuffix("." + ExportPolicies.fileExtension))
        XCTAssertFalse(fileName.hasPrefix(ExportPolicies.favoritesPrefix))
        XCTAssertFalse(fileName.contains(":"), "文件名里冒号必须换成连字符")
        XCTAssertFalse(fileName.contains("/"), "文件名不能带路径分隔符")
        XCTAssertFalse(fileName.contains(" "), "文件名不能带空格")
    }

    func testDiagnosticsFileNameUsesUTCRatherThanLocalDay() throws {
        // 同一瞬间：北京时间 2026-12-20 07:30 == UTC 2026-12-19 23:30。
        let shanghai = try isoDate("2026-12-20T07:30:00+08:00")
        let utc = try isoDate("2026-12-19T23:30:00Z")
        XCTAssertEqual(shanghai.timeIntervalSince1970, utc.timeIntervalSince1970, accuracy: 0.001)
        XCTAssertEqual(ExportPolicies.diagnosticsFileName(at: shanghai),
                       "diagnostics-2026-12-19T23-30-00Z.json",
                       "诊断文件名用 UTC 时间戳（K9），不随本地日漂移")
        XCTAssertEqual(ExportPolicies.diagnosticsFileName(at: shanghai),
                       ExportPolicies.diagnosticsFileName(at: utc))
        // 跨 UTC 零点：上海 2026-12-20 08:30 == UTC 2026-12-20 00:30。
        let afterUTC = try isoDate("2026-12-20T08:30:00+08:00")
        XCTAssertEqual(ExportPolicies.diagnosticsFileName(at: afterUTC),
                       "diagnostics-2026-12-20T00-30-00Z.json")
    }

    func testDiagnosticsAndFavoritesNamesShareStampButNotPrefix() {
        let date = Date(timeIntervalSince1970: 1_797_000_000)
        let favorites = ExportPolicies.favoritesFileName(at: date)
        let diagnostics = ExportPolicies.diagnosticsFileName(at: date)
        XCTAssertNotEqual(favorites, diagnostics)
        XCTAssertEqual(favorites.replacingOccurrences(of: ExportPolicies.favoritesPrefix,
                                                      with: ExportPolicies.diagnosticsPrefix),
                       diagnostics,
                       "两者应只差前缀、时间戳格式一致")
        XCTAssertEqual(favorites.suffix(ExportPolicies.fileExtension.count + 1),
                       diagnostics.suffix(ExportPolicies.fileExtension.count + 1))
    }

    func testDiagnosticsFileNameChangesPerSecond() {
        let first = ExportPolicies.diagnosticsFileName(at: Date(timeIntervalSince1970: 1_797_000_000))
        let second = ExportPolicies.diagnosticsFileName(at: Date(timeIntervalSince1970: 1_797_000_001))
        let later = ExportPolicies.diagnosticsFileName(at: Date(timeIntervalSince1970: 1_797_000_060))
        XCTAssertNotEqual(first, second, "不同秒应生成不同文件名，避免覆盖")
        XCTAssertNotEqual(first, later)
        XCTAssertNotEqual(second, later)
        // 同输入稳定。
        XCTAssertEqual(ExportPolicies.diagnosticsFileName(at: Date(timeIntervalSince1970: 1_797_000_000)),
                       first)
    }
}
