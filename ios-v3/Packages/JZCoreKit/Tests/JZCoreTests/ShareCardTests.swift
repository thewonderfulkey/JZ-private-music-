import XCTest
import JZCore

/// T106 分享卡片内容/规则 + 文案口径（来源复用 ShareText、空专辑占位、音质短标签、提示文案）。
final class ShareCardTests: XCTestCase {
    private func track(title: String = "晴天", artists: [String] = ["周杰伦"],
                       album: String = "叶惠美", platform: MusicPlatform = .qq) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: platform.rawValue, raw: "t-1"), title: title,
                       artists: artists, album: album, duration: 269,
                       coverURL: "https://cdn.example.com/cover.jpg", platform: platform)
    }

    func testCardContentCarriesSongFieldsAndSourceWithoutLinks() {
        let content = ShareCardContent(track: track())
        XCTAssertEqual(content.title, "晴天")
        XCTAssertEqual(content.artist, "周杰伦")
        XCTAssertEqual(content.albumLine, "叶惠美")
        XCTAssertEqual(content.source, ShareText.sourceName(for: track()))
        XCTAssertEqual(content.source, "QQ音乐")
        XCTAssertEqual(content.sourceLine, "来自QQ音乐")
        XCTAssertEqual(content.mark, ShareCopy.jzMark)
        XCTAssertFalse(content.sourceLine.contains("http"))
        XCTAssertFalse(content.sourceLine.contains("://"))
    }

    func testEmptyAlbumUsesDesignedFallbackInsteadOfBlank() {
        let content = ShareCardContent(track: track(title: "稻香", album: ""))
        XCTAssertEqual(content.album, "")
        XCTAssertEqual(content.albumLine, ShareCopy.unknownAlbum)
        XCTAssertFalse(content.albumLine.isEmpty)
    }

    func testBlankTitleFallsBackAndArtistsUseExistingArtistLine() {
        let content = ShareCardContent(track: track(title: "  ", artists: []))
        XCTAssertEqual(content.title, ShareCopy.unknownTitle)
        XCTAssertEqual(content.artist, "未知歌手")
    }

    func testSourceNameReusesShareTextForEveryPlatform() {
        for platform in MusicPlatform.allCases {
            let value = ShareText.sourceName(for: track(platform: platform))
            XCTAssertEqual(value, ShareText.displayName(platform),
                           "普通平台来源名必须与 ShareText.displayName 同口径")
            XCTAssertFalse(value.isEmpty)
        }
    }

    func testQualityBadgesAndAutoShareCopy() {
        XCTAssertEqual(ShareCopy.qualityBadge(.standard), "128K")
        XCTAssertEqual(ShareCopy.qualityBadge(.high), "320K")
        XCTAssertEqual(ShareCopy.qualityBadge(.lossless), "FLAC")
        XCTAssertEqual(QualityTier.high.displayName, "高品")
        // T108：分享与播放同一取流口径（默认档为播放档），不再有档位选择/低档确认文案。
        XCTAssertEqual(StreamPolicies.playbackQuality, .high)
        XCTAssertEqual(ShareCopy.songSend, "分享歌曲")
        XCTAssertTrue(ShareCopy.songHint.contains("播放同一口径"))
        XCTAssertEqual(ShareCopy.songDownloading(.high), "正在下载 高品 320K…")
        XCTAssertEqual(ShareCopy.songDownloading(nil), FailureCopy.downloadInProgress)
        XCTAssertEqual(ShareCopy.downloadedBanner(.high),
                       "高品 320K · 已下载，直接分享")
        XCTAssertFalse(ShareCopy.missingCoverForShare.isEmpty)
        XCTAssertFalse(ShareCopy.embeddingUnsupported.isEmpty)
    }

    func testCardPoliciesAreThreeByFourAndRenderAt1080By1440() {
        XCTAssertEqual(SharePolicies.cardPointWidth * 4,
                       SharePolicies.cardPointHeight * 3,
                       "卡片必须是 3:4 竖版")
        XCTAssertEqual(Int(SharePolicies.cardPointWidth * SharePolicies.cardRenderScale), 1080)
        XCTAssertEqual(Int(SharePolicies.cardPointHeight * SharePolicies.cardRenderScale), 1440)
        XCTAssertFalse(SharePolicies.cardFileName.isEmpty)
        XCTAssertFalse(SharePolicies.temporaryDirectoryName.isEmpty)
    }
}
