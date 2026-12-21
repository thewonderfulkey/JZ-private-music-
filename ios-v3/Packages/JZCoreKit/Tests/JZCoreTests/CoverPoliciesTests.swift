import XCTest
import Foundation
@testable import JZCore

final class CoverPoliciesTests: XCTestCase {
    private func makeTrack(idPlatform: String = "kuwo", idRaw: String = "1",
                           platform: MusicPlatform = .kuwo,
                           title: String = "晴天",
                           artists: [String] = ["周杰伦"],
                           album: String = "叶惠美",
                           duration: TimeInterval = 269,
                           coverURL: String? = nil) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: idPlatform, raw: idRaw),
                       title: title, artists: artists, album: album,
                       duration: duration, coverURL: coverURL, platform: platform)
    }

    // MARK: - ImagePolicy：远程/本地来源（T7 本地封面兼容）

    func testImagePolicySourceSupportsRemoteAndLocalCovers() {
        XCTAssertEqual(ImagePolicy.source(for: "http://p1.music.126.net/a.jpg"),
                       .remote("https://p1.music.126.net/a.jpg"))
        XCTAssertEqual(ImagePolicy.source(for: "https://y.gtimg.cn/a.jpg"),
                       .remote("https://y.gtimg.cn/a.jpg"))
        // 本地旁车：相对 Documents 的 Download/Cover/...，允许中文/空格文件名。
        XCTAssertEqual(ImagePolicy.source(for: "Download/Cover/晴天 - 周杰伦.jpg"),
                       .local("Download/Cover/晴天 - 周杰伦.jpg"))
        XCTAssertEqual(ImagePolicy.source(for: "file:///var/mobile/A%20B.jpg"),
                       .local("/var/mobile/A B.jpg"))
        XCTAssertEqual(ImagePolicy.source(for: "/tmp/cover.jpg"), .local("/tmp/cover.jpg"))
        // 非受支持字符串不被当作本地路径。
        XCTAssertNil(ImagePolicy.source(for: "not a cover path"))
        XCTAssertNil(ImagePolicy.source(for: "ftp://example.com/a.jpg"))
        XCTAssertNil(ImagePolicy.source(for: "   "))
        // 既有语义不变：http(s) 归一化只收远程；本地路径不走它。
        XCTAssertNil(ImagePolicy.upgradedURLString("Download/Cover/x.jpg"))
        XCTAssertNil(ImagePolicy.upgradedURLString("file:///tmp/x.jpg"))
    }

    func testDownsampleMaxPixelParametersForTrackArtwork() {
        // 行 52 / 模块 46 → 160；卡 104 → 312；播放页 ~290 → 870；上限 1400。
        XCTAssertEqual(ImagePolicy.downsampleMaxPixel(forSide: 52), 160)
        XCTAssertEqual(ImagePolicy.downsampleMaxPixel(forSide: 46), 160)
        XCTAssertEqual(ImagePolicy.downsampleMaxPixel(forSide: 104), 312)
        XCTAssertEqual(ImagePolicy.downsampleMaxPixel(forSide: 290), 870)
        XCTAssertEqual(ImagePolicy.downsampleMaxPixel(forSide: 400), 1200)
        XCTAssertEqual(ImagePolicy.downsampleMaxPixel(forSide: 500), 1400)
        XCTAssertEqual(ImagePolicy.downsampleMaxPixel(forSide: 1), 160)
        XCTAssertEqual(ImagePolicy.downsampleMaxPixel(forSide: 42.7), 160) // 42.7*3=128.1 → 夹到 160
    }

    func testImagePolicyLocalPathAllowsSpacesAndRejectsNonCoverReferences() {
        XCTAssertEqual(ImagePolicy.localFilePath("Download/Cover/abc.jpg"), "Download/Cover/abc.jpg")
        XCTAssertEqual(ImagePolicy.localFilePath("Cover/abc.jpg"), "Cover/abc.jpg")
        XCTAssertEqual(ImagePolicy.localFilePath("file:///var/mobile/Containers/A%20B.jpg"),
                       "/var/mobile/Containers/A B.jpg")
        XCTAssertEqual(ImagePolicy.localFilePath("/var/mobile/cover.jpg"), "/var/mobile/cover.jpg")
        XCTAssertNil(ImagePolicy.localFilePath(""))
        XCTAssertNil(ImagePolicy.localFilePath("hello"))
        XCTAssertNil(ImagePolicy.localFilePath("https://example.com/a.jpg"))
    }

    // MARK: - 预算/平台例外/腿顺序

    func testBossApprovedBudgetConstants() {
        XCTAssertEqual(CoverPolicy.maxExternalLookups, 2)
        XCTAssertEqual(CoverPolicy.maxConcurrentResolutions, 2)
        XCTAssertEqual(CoverPolicy.legTimeout, .seconds(4))
        XCTAssertEqual(CoverPolicy.totalTimeout, .seconds(8))
        XCTAssertEqual(CoverPolicy.maxLookupsPerMinute, 20)
        XCTAssertEqual(CoverPolicy.maxLookupsPerLaunch, 60)
        XCTAssertEqual(CoverPolicy.searchLimit, 10)
        XCTAssertEqual(CoverPolicy.successTTL, 30 * 24 * 3600)
        XCTAssertEqual(CoverPolicy.hardFailureTTL, 24 * 3600)
        XCTAssertEqual(CoverPolicy.deadURLTTL, 24 * 3600)
        XCTAssertEqual(CoverPolicy.transientBackoff, [300.0, 1800.0])
    }

    func testBilibiliRowNeverAllowsFallback() {
        let bili = makeTrack(idPlatform: "bilibili", idRaw: "123", platform: .local,
                             title: "雨爱", artists: ["杨丞琳"], album: "", coverURL: nil)
        XCTAssertTrue(bili.isBilibiliChartRow)
        XCTAssertFalse(CoverPolicy.allowsFallback(bili))
        let normal = makeTrack(idPlatform: "netease", idRaw: "157588", platform: .netease,
                               title: "你比从前快乐", artists: ["吴宗宪"])
        XCTAssertTrue(CoverPolicy.allowsFallback(normal))
    }

    func testLegOrderStartsWithOwnPlatformThenBudgetedFallbacks() {
        XCTAssertEqual(CoverPolicy.legOrder(for: makeTrack(idPlatform: "qq", idRaw: "a", platform: .qq)),
                       [.qq, .itunes, .kugou])
        XCTAssertEqual(CoverPolicy.legOrder(for: makeTrack(idPlatform: "kugou", idRaw: "h", platform: .kugou)),
                       [.kugou, .qq, .itunes])
        XCTAssertEqual(CoverPolicy.legOrder(for: makeTrack(idPlatform: "kuwo", idRaw: "1", platform: .kuwo)),
                       [.qq, .itunes, .kugou])
        XCTAssertEqual(CoverPolicy.legOrder(for: makeTrack(idPlatform: "local", idRaw: "x", platform: .local)),
                       [.qq, .itunes, .kugou])
        // 网易：数字 ID 先走同平台精确补图；非数字 ID 退回 QQ 起步。
        XCTAssertEqual(CoverPolicy.legOrder(for: makeTrack(idPlatform: "netease", idRaw: "157588", platform: .netease)),
                       [.samePlatformDetail, .qq, .itunes, .kugou])
        XCTAssertEqual(CoverPolicy.legOrder(for: makeTrack(idPlatform: "netease", idRaw: "abc", platform: .netease)),
                       [.qq, .itunes, .kugou])
        // 预算把实际腿截到 2：QQ 曲 = QQ + iTunes；酷我 = QQ + iTunes；网易 = detail + QQ。
        XCTAssertEqual(Array(CoverPolicy.legOrder(for: makeTrack(idPlatform: "qq", idRaw: "a", platform: .qq))
            .prefix(CoverPolicy.maxExternalLookups)), [.qq, .itunes])
        XCTAssertEqual(Array(CoverPolicy.legOrder(for: makeTrack(idPlatform: "netease", idRaw: "157588", platform: .netease))
            .prefix(CoverPolicy.maxExternalLookups)), [.samePlatformDetail, .qq])
    }

    // MARK: - 缓存键 / 身份 / 坏图

    func testCacheKeyUsesTrackIDAndIdentityButNotDuration() {
        let base = makeTrack(idPlatform: "netease", idRaw: "157588", platform: .netease,
                             title: "你比从前快乐", artists: ["吴宗宪"], album: "吴尽的爱", duration: 236.2)
        let sameDurationChanged = makeTrack(idPlatform: "netease", idRaw: "157588", platform: .netease,
                                            title: "你比从前快乐", artists: ["吴宗宪"], album: "吴尽的爱", duration: 0)
        XCTAssertEqual(CoverPolicy.cacheKey(for: base), CoverPolicy.cacheKey(for: sameDurationChanged))

        let anotherTrack = makeTrack(idPlatform: "netease", idRaw: "999", platform: .netease,
                                     title: "你比从前快乐", artists: ["吴宗宪"], album: "吴尽的爱")
        XCTAssertNotEqual(CoverPolicy.cacheKey(for: base), CoverPolicy.cacheKey(for: anotherTrack))

        let titleChanged = makeTrack(idPlatform: "netease", idRaw: "157588", platform: .netease,
                                     title: "你比从前快乐 (Live)", artists: ["吴宗宪"], album: "吴尽的爱")
        XCTAssertNotEqual(CoverPolicy.cacheKey(for: base), CoverPolicy.cacheKey(for: titleChanged))

        let albumChanged = makeTrack(idPlatform: "netease", idRaw: "157588", platform: .netease,
                                     title: "你比从前快乐", artists: ["吴宗宪"], album: "另一张专辑")
        XCTAssertNotEqual(CoverPolicy.cacheKey(for: base), CoverPolicy.cacheKey(for: albumChanged))

        let query = CoverQuery(track: base)
        XCTAssertEqual(query.cacheKey, CoverPolicy.cacheKey(for: base))
    }

    func testRejectedCoverURLsAndAcceptedExistingSources() {
        XCTAssertTrue(CoverPolicy.isRejectedCoverURL("http://imge.kugou.com/singerimg/123.jpg"))
        XCTAssertTrue(CoverPolicy.isRejectedCoverURL("http://imge.kugou.com/softhead/123.jpg"))
        XCTAssertTrue(CoverPolicy.isRejectedCoverURL("http://imge.kugou.com/imgessl/123.jpg"))
        XCTAssertTrue(CoverPolicy.isRejectedCoverURL("http://img4.kuwo.cn/starheads/123.jpg"))
        XCTAssertFalse(CoverPolicy.isRejectedCoverURL("https://y.gtimg.cn/music/photo_new/T002R300x300M000abc.jpg"))

        XCTAssertEqual(CoverPolicy.acceptedExistingSource("http://p1.music.126.net/a.jpg"),
                       .remote("https://p1.music.126.net/a.jpg"))
        XCTAssertNil(CoverPolicy.acceptedExistingSource("http://imge.kugou.com/singerimg/1.jpg"))
        XCTAssertEqual(CoverPolicy.acceptedExistingSource("Download/Cover/abc.jpg"),
                       .local("Download/Cover/abc.jpg"))
        XCTAssertNil(CoverPolicy.acceptedExistingSource("not a url"))
        XCTAssertNil(CoverPolicy.acceptedExistingSource(nil))
    }

    func testResolvableIdentityRequiresTitle() {
        XCTAssertTrue(CoverPolicy.hasResolvableIdentity(makeTrack()))
        XCTAssertFalse(CoverPolicy.hasResolvableIdentity(makeTrack(title: "   ", artists: [])))
    }
}
