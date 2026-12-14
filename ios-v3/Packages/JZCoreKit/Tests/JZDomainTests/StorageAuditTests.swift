import Foundation
import XCTest
@testable import JZCore
@testable import JZDomain

/// FR-DATA-004 存储自检规则：旧版未迁移下载保护、四类垃圾优先级、孤儿阈值。
final class StorageAuditTests: XCTestCase {
    private let megabyte: Int64 = 1_048_576 // gate-g19-ok 测试夹具体积

    // MARK: - 旧版记录保护（真机发现：旧 downloads.json 688 条会被当孤儿清掉）

    func testLegacyReferencedAudioIsNotOrphan() throws {
        let legacy = """
        [{"fileName":"周杰伦 - 晴天.flac","localPath":"/var/mobile/Containers/Data/Application/OLD/Documents/Download/Music/周杰伦 - 晴天.flac"}]
        """.data(using: .utf8)!
        let known = StorageAuditRules.legacyKnownPaths(try StorageAuditRules.legacyReferences(from: legacy))
        let category = StorageAuditRules.category(relativePath: "Download/Music/周杰伦 - 晴天.flac",
                                                  bytes: 50 * megabyte, knownPaths: known)
        XCTAssertNil(category, "旧版未迁移的真实歌曲被当成孤儿，清理会误删用户文件")
    }

    func testLegacyReferencedSidecarsAreKnown() throws {
        let legacy = """
        [{"fileName":"周杰伦 - 晴天.flac","localPath":null}]
        """.data(using: .utf8)!
        let known = StorageAuditRules.legacyKnownPaths(try StorageAuditRules.legacyReferences(from: legacy))
        XCTAssertTrue(known.contains("Download/Cover/周杰伦 - 晴天.jpg"))
        XCTAssertTrue(known.contains("Download/Lyrics/周杰伦 - 晴天.lrc"))
        XCTAssertNil(StorageAuditRules.category(relativePath: "Download/Cover/周杰伦 - 晴天.jpg",
                                                bytes: 2 * megabyte, knownPaths: known))
    }

    func testLegacyMalformedJSONFailsLoudAndDisablesOrphanScan() {
        XCTAssertThrowsError(try StorageAuditRules.legacyReferences(from: Data("not json".utf8))) { error in
            XCTAssertEqual(error as? AppFailure, .decodeFailed)
        }
        // 旧版记录读不了时不能判孤儿（证明不了没人认领），但暂存/临时/废纸篓仍可清。
        XCTAssertNil(StorageAuditRules.category(relativePath: "Download/Music/ghost.flac",
                                                bytes: 2 * megabyte, knownPaths: [],
                                                includeOrphans: false))
        XCTAssertEqual(StorageAuditRules.category(relativePath: "Cache/ImportStaging/a.flac",
                                                  bytes: 9_000, knownPaths: [],
                                                  includeOrphans: false), .staging)
    }

    // MARK: - 新版记录保护

    func testCurrentRecordAudioAndSidecarsAreKnown() {
        let track = DisplayedTrack(id: TrackID(platform: "qq", raw: "1"), title: "晴天",
                                   artists: ["周杰伦"], album: "叶惠美", duration: 269,
                                   coverURL: nil, platform: .qq)
        let item = DownloadItem(track: track, requestedQuality: .standard,
                                fileName: "周杰伦 - 晴天.flac",
                                localPath: "Download/Music/周杰伦 - 晴天.flac")
        let known = StorageAuditRules.recordKnownPaths([item])
        XCTAssertNil(StorageAuditRules.category(relativePath: "Download/Music/周杰伦 - 晴天.flac",
                                                bytes: 50 * megabyte, knownPaths: known))
        XCTAssertNil(StorageAuditRules.category(relativePath: "Download/Cover/周杰伦 - 晴天.jpg",
                                                bytes: 2 * megabyte, knownPaths: known))
        XCTAssertNil(StorageAuditRules.category(relativePath: "Download/Lyrics/周杰伦 - 晴天.lrc",
                                                bytes: 100, knownPaths: known))
    }

    // MARK: - 孤儿阈值与隐藏文件

    func testUnreferencedLargeAudioIsOrphan() {
        XCTAssertEqual(StorageAuditRules.category(relativePath: "Download/Music/没人认领.flac",
                                                  bytes: 2 * megabyte, knownPaths: []), .orphans)
    }

    func testSmallUnreferencedAudioIsNotOrphan() {
        XCTAssertNil(StorageAuditRules.category(relativePath: "Download/Music/小文件.mp3",
                                                bytes: 100_000, knownPaths: []))
    }

    func testHiddenAudioIsNotOrphan() {
        XCTAssertNil(StorageAuditRules.category(relativePath: "Download/Music/.hidden.mp3",
                                                bytes: 5 * megabyte, knownPaths: []))
    }

    // MARK: - 四类垃圾优先级

    func testStagingTmpAndTrashAreClassifiedRegardlessOfKnownPaths() {
        let known: Set<String> = [
            "Cache/ImportStaging/staged.flac",
            "Download/Music/known.flac",
        ]
        XCTAssertEqual(StorageAuditRules.category(relativePath: "Cache/ImportStaging/staged.flac",
                                                  bytes: 9_000, knownPaths: known), .staging)
        XCTAssertEqual(StorageAuditRules.category(relativePath: "ImportStaging/old.flac",
                                                  bytes: 9_000, knownPaths: known), .staging)
        XCTAssertEqual(StorageAuditRules.category(relativePath: "Download/Music/.jz-tag-ABC.tmp",
                                                  bytes: 4_000, knownPaths: known), .tmp)
        XCTAssertEqual(StorageAuditRules.category(relativePath: "Cache/Audio/leftover.tmp",
                                                  bytes: 4_000, knownPaths: known), .tmp)
        XCTAssertEqual(StorageAuditRules.category(relativePath: ".Trash/旧诊断.zip",
                                                  bytes: 200_000, knownPaths: known), .trash)
        XCTAssertEqual(StorageAuditRules.category(relativePath: "Data/Backup/trash/old.json",
                                                  bytes: 200_000, knownPaths: known), .trash)
        XCTAssertNil(StorageAuditRules.category(relativePath: "Download/Music/known.flac",
                                                bytes: 5 * megabyte, knownPaths: known))
    }
}
