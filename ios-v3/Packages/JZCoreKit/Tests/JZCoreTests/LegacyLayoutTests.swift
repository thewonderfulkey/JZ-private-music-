import XCTest
@testable import JZCore

final class LegacyLayoutTests: XCTestCase {
    func testAbsoluteDownloadPathBecomesRelativeToDocuments() {
        let absolute = "/var/mobile/Containers/Data/Application/ABC/Documents/Download/Music/周杰伦 - 晴天.mp3"
        XCTAssertEqual(LegacyLayout.containerRelativePath(absolute),
                       "Download/Music/周杰伦 - 晴天.mp3")
    }

    func testAlreadyRelativePathIsUnchanged() {
        XCTAssertEqual(LegacyLayout.containerRelativePath("Download/Music/a.mp3"),
                       "Download/Music/a.mp3")
        XCTAssertEqual(LegacyLayout.containerRelativePath(""), "")
    }

    func testDownloadDirectoriesMatchRequirement() {
        XCTAssertEqual(DownloadPolicies.musicDirectory, "Download/Music")
        XCTAssertEqual(DownloadPolicies.coverDirectory, "Download/Cover")
        XCTAssertEqual(DownloadPolicies.lyricsDirectory, "Download/Lyrics")
        XCTAssertTrue(LegacyLayout.downloadMusicDir.hasSuffix(DownloadPolicies.musicDirectory))
    }
}
