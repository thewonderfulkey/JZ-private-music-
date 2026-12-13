import XCTest
import JZCore

final class ShareTextTests: XCTestCase {
    private func track(title: String, artists: [String], album: String,
                       platform: MusicPlatform) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: platform.rawValue, raw: "1"), title: title,
                       artists: artists, album: album, duration: 269,
                       coverURL: "https://cdn.example.com/cover.jpg", platform: platform)
    }

    func testShareTextHasSongFieldsAndSourceButNoLink() {
        let text = ShareText.make(track(title: "晴天", artists: ["周杰伦"], album: "叶惠美",
                                        platform: .qq))
        XCTAssertTrue(text.contains("晴天"))
        XCTAssertTrue(text.contains("周杰伦"))
        XCTAssertTrue(text.contains("叶惠美"))
        XCTAssertTrue(text.contains("QQ音乐"))
        XCTAssertFalse(text.contains("http"), "分享文案不许带链接（FR-PLAY-016）：\(text)")
        XCTAssertFalse(text.contains("://"), "分享文案不许带直链：\(text)")
        XCTAssertFalse(text.contains("cdn.example.com"), "不许把封面地址带出去：\(text)")
    }

    func testEmptyAlbumIsOmittedInsteadOfShowingEmptySeparator() {
        let text = ShareText.make(track(title: "稻香", artists: ["周杰伦"], album: "",
                                        platform: .kugou))
        XCTAssertFalse(text.contains("·  ·"), "空专辑不许留空段：\(text)")
        XCTAssertTrue(text.contains("酷狗音乐"))
    }

    func testEveryPlatformHasAReadableName() {
        for platform in MusicPlatform.allCases {
            XCTAssertFalse(ShareText.displayName(platform).isEmpty)
        }
    }
}
