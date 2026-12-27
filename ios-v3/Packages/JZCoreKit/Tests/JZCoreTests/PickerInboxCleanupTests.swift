import Foundation
import XCTest
@testable import JZCore

/// T43：系统文件选择器 `asCopy:true` 的临时副本目录清理（同名残留会让系统不再回调）。
final class PickerInboxCleanupTests: XCTestCase {
    private func makeTree() throws -> (root: URL, tmp: URL, docs: URL) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("picker-inbox-tests-\(UUID().uuidString)", isDirectory: true)
        let tmp = root.appendingPathComponent("tmp", isDirectory: true)
        let docs = root.appendingPathComponent("Documents", isDirectory: true)
        let bundleInbox = tmp.appendingPathComponent("com.jz.musichelper-Inbox", isDirectory: true)
        let otherInbox = tmp.appendingPathComponent("other.app-Inbox", isDirectory: true)
        let docsInbox = docs.appendingPathComponent("Inbox", isDirectory: true)
        for dir in [bundleInbox, otherInbox, docsInbox] {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        try Data("stale".utf8).write(to: bundleInbox.appendingPathComponent("a.flac"))
        try Data("stale".utf8).write(to: otherInbox.appendingPathComponent("b.mp3"))
        try Data("stale".utf8).write(to: docsInbox.appendingPathComponent("c.m4a"))
        try Data("keep".utf8).write(to: tmp.appendingPathComponent("CFNetworkDownload_x.tmp"))
        return (root, tmp, docs)
    }

    func testClearPickerInboxesRemovesOnlyPickerCopies() throws {
        let tree = try makeTree()
        defer { try? FileManager.default.removeItem(at: tree.root) }

        let removed = LocalLibraryPolicies.Import.clearPickerInboxes(
            temporaryURL: tree.tmp, documentsURL: tree.docs)

        XCTAssertEqual(removed, 3, "只删 *-Inbox 与 Documents/Inbox 里的临时副本")
        let bundleInbox = tree.tmp.appendingPathComponent("com.jz.musichelper-Inbox")
        let otherInbox = tree.tmp.appendingPathComponent("other.app-Inbox")
        let docsInbox = tree.docs.appendingPathComponent("Inbox")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: bundleInbox.path), [],
                       "同名残留清空（下一次选择同名文件才能回调）")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: otherInbox.path), [])
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: docsInbox.path), [])
        XCTAssertTrue(FileManager.default.fileExists(
            atPath: tree.tmp.appendingPathComponent("CFNetworkDownload_x.tmp").path),
                      "tmp 里其它文件（网络下载临时文件）不得被清")
    }

    func testClearPickerInboxesOnMissingDirectoriesIsNoop() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("picker-inbox-empty-\(UUID().uuidString)", isDirectory: true)
        let tmp = root.appendingPathComponent("tmp", isDirectory: true)
        let docs = root.appendingPathComponent("Documents", isDirectory: true)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let removed = LocalLibraryPolicies.Import.clearPickerInboxes(
            temporaryURL: tmp, documentsURL: docs)
        XCTAssertEqual(removed, 0, "目录不存在不崩、返回 0")
    }
}
