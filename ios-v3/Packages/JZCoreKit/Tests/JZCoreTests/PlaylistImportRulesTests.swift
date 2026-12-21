import XCTest
@testable import JZCore

final class PlaylistImportRulesTests: XCTestCase {
    // MARK: 链接识别（旧版 14 条口径 + 单曲/专辑/歌手页反例 + 分享文案）

    private let qqShare = "https://i2.y.qq.com/n3/other/pages/details/playlist.html"
        + "?hosteuin=***&id=8887675900&appversion=200908&ADTAG=wxfshare&appshare=iphone_wx"

    func testQQShareLinkAndShareText() {
        XCTAssertEqual(PlaylistLinkRules.detect(qqShare),
                       PlaylistLink(platform: .qq, sourceID: "8887675900"))
        XCTAssertEqual(PlaylistLinkRules.detect("【QQ音乐】2001-2010 \(qqShare) 复制打开")?.sourceID,
                       "8887675900")
        XCTAssertEqual(PlaylistLinkRules.detect("https://y.qq.com/n/ryqq/playlist/8887675900"),
                       PlaylistLink(platform: .qq, sourceID: "8887675900"))
        // QQ App 实际分享形态：`taoge.html?id=`（旧版认；v3 收紧路径白名单时不能把它一起拒掉）。
        let taoge = "https://i.y.qq.com/n2/m/share/details/taoge.html?platform=11&appshare=android_qq"
            + "&appversion=13000008&hosteuin=7e4z7e4z7e4z&id=8887675900&ADTAG=wxfshare"
        XCTAssertEqual(PlaylistLinkRules.detect(taoge),
                       PlaylistLink(platform: .qq, sourceID: "8887675900"))
        XCTAssertEqual(PlaylistLinkRules.detect("【QQ音乐】2001-2010 \(taoge) 复制打开")?.sourceID,
                       "8887675900")
        // taoge 页面若没有歌单 id（单曲/专辑等参数）必须拒绝。
        XCTAssertNil(PlaylistLinkRules.detect("https://i.y.qq.com/n2/m/share/details/taoge.html?songid=123"))
    }

    func testNeteaseLinkFormsIncludingHashRoute() {
        XCTAssertEqual(PlaylistLinkRules.detect("https://music.163.com/playlist?id=3778678")?.sourceID,
                       "3778678")
        XCTAssertEqual(PlaylistLinkRules.detect("https://music.163.com/#/playlist?id=3778678")?.sourceID,
                       "3778678")
        XCTAssertEqual(PlaylistLinkRules.detect("https://y.music.163.com/m/playlist?id=3778678&userid=123")?.sourceID,
                       "3778678")
        XCTAssertEqual(PlaylistLinkRules.detect("https://music.163.com/playlist/3778678")?.sourceID,
                       "3778678")
    }

    func testKuwoLinkForms() {
        XCTAssertEqual(PlaylistLinkRules.detect("https://www.kuwo.cn/playlist_detail/1082685104"),
                       PlaylistLink(platform: .kuwo, sourceID: "1082685104"))
        XCTAssertEqual(PlaylistLinkRules.detect("https://m.kuwo.cn/newh5app/playlist_detail/1082685104?f=wx"),
                       PlaylistLink(platform: .kuwo, sourceID: "1082685104"))
    }

    func testKugouGcidAndNumericForms() {
        XCTAssertEqual(
            PlaylistLinkRules.detect("https://m.kugou.com/songlist/gcid_3z9vj1svz2yz0c4/?src_cid=3z9vj1svz2yz0c4"),
            PlaylistLink(platform: .kugou, sourceID: "gcid_3z9vj1svz2yz0c4"))
        XCTAssertEqual(
            PlaylistLinkRules.detect("https://www.kugou.com/yy/special/single/5988470.html"),
            PlaylistLink(platform: .kugou, sourceID: "5988470"))
    }

    func testShareTextPunctuationAndMultipleURLs() {
        XCTAssertEqual(PlaylistLinkRules.detect("看这个 https://music.163.com/playlist?id=3778678.")?.sourceID,
                       "3778678")
        // 第一个 URL 是单曲页，第二个才是歌单：取第一个可识别的歌单链接。
        XCTAssertEqual(
            PlaylistLinkRules.detect(
                "单曲 https://y.qq.com/n/ryqq/songDetail/003UkWuI0E8U0l 歌单 https://y.qq.com/n/ryqq/playlist/8887675900"),
            PlaylistLink(platform: .qq, sourceID: "8887675900"))
        XCTAssertNil(PlaylistLinkRules.detect("   "))
        XCTAssertNil(PlaylistLinkRules.detect("今天天气不错"))
    }

    func testRejectsSingleSongAlbumArtistPages() {
        XCTAssertNil(PlaylistLinkRules.detect("https://y.qq.com/n/ryqq/songDetail/003UkWuI0E8U0l"))
        // 旧版会误认：song?id= / songDetail?id=；v3 必须拒绝。
        XCTAssertNil(PlaylistLinkRules.detect("https://music.163.com/song?id=123"))
        XCTAssertNil(PlaylistLinkRules.detect("https://y.qq.com/n/ryqq/songDetail?id=123"))
        XCTAssertNil(PlaylistLinkRules.detect("https://music.163.com/album?id=123"))
        XCTAssertNil(PlaylistLinkRules.detect("https://www.kuwo.cn/play_detail/123?id=123"))
        XCTAssertNil(PlaylistLinkRules.detect("https://m.kugou.com/song/123"))
    }

    func testShortLinkWhitelistAndDetectReturnsNil() {
        for text in [
            "https://c6.y.qq.com/base/fcgi-bin/u?__=abcdEF",
            "https://163cn.tv/blnw8qCg",
            "https://t1.kugou.com/abc123",
        ] {
            XCTAssertNil(PlaylistLinkRules.detect(text), "短链应由 shortLinkURL 处理：\(text)")
            let url = PlaylistLinkRules.shortLinkURL(from: text)
            XCTAssertEqual(url?.scheme, "https", "短链应升 https：\(text)")
            XCTAssertEqual(url?.host, URL(string: text)?.host)
        }
        // 不在白名单的“已知家族”不得被当短链跟跳（旧版会跟）。
        XCTAssertNil(PlaylistLinkRules.shortLinkURL(from: "https://music.163.com/song?id=123"))
        XCTAssertNil(PlaylistLinkRules.shortLinkURL(from: "https://y.qq.com/n/ryqq/songDetail/003"))
        XCTAssertNil(PlaylistLinkRules.shortLinkURL(from: "https://c6.y.qq.com/other?__=x"))
        XCTAssertNil(PlaylistLinkRules.shortLinkURL(from: "https://t1.kugou.com/"))
    }

    func testFinalURLValidation() {
        XCTAssertTrue(PlaylistLinkRules.isAllowedFinalURL(
            URL(string: "https://y.music.163.com/m/playlist?id=1")!))
        XCTAssertTrue(PlaylistLinkRules.isAllowedFinalURL(
            URL(string: "https://m.kugou.com/songlist/gcid_x/")!))
        XCTAssertFalse(PlaylistLinkRules.isAllowedFinalURL(
            URL(string: "http://y.music.163.com/m/playlist?id=1")!))
        XCTAssertFalse(PlaylistLinkRules.isAllowedFinalURL(
            URL(string: "https://evil.example/m/playlist?id=1")!))
        XCTAssertFalse(PlaylistLinkRules.isAllowedFinalURL(
            URL(string: "https://163cn.tv/abc")!))
        XCTAssertFalse(PlaylistLinkRules.isAllowedFinalURL(
            URL(string: "https://y.music.163.com:8443/m/playlist?id=1")!))
    }

    // MARK: 时间归一化 / 上限 / 去重 / 投影

    func testImportedAtNormalizationLegacyReferenceDateToUnix() {
        // 旧版 JSONEncoder 默认 2001 纪元秒：780000000 → 2025-09-19 UTC。
        XCTAssertEqual(ImportRules.normalizedImportedAt(780_000_000), 1_758_307_200, accuracy: 0.001)
        // 已是 Unix 秒的新值不变；幂等。
        XCTAssertEqual(ImportRules.normalizedImportedAt(1_758_307_200), 1_758_307_200)
        XCTAssertEqual(ImportRules.normalizedImportedAt(ImportRules.normalizedImportedAt(780_000_000)),
                       1_758_307_200)
        XCTAssertEqual(ImportRules.normalizedImportedAt(0), 0)
    }

    func testTrackProjectionAndDedupeByTrackIDOnly() {
        let a = ImportRules.makeTrack(platform: .qq, platformID: "mid1", title: "晴天",
                                      artists: ["周杰伦", "  ", "方文山"], album: "叶惠美",
                                      duration: -3, coverURL: "https://x/1.jpg")
        XCTAssertEqual(a.id, TrackID(platform: "qq", raw: "mid1"))
        XCTAssertEqual(a.singer, "周杰伦/方文山")
        XCTAssertEqual(a.duration, 0)
        // 同歌名但不同平台/不同 ID 不去重；同 ID 只留第一次（不跑身份/相似度）。
        let b = ImportRules.makeTrack(platform: .qq, platformID: "mid2", title: "晴天",
                                      artists: ["周杰伦"], album: "叶惠美", duration: 269,
                                      coverURL: nil)
        let c = ImportRules.makeTrack(platform: .netease, platformID: "mid1", title: "晴天",
                                      artists: ["周杰伦"], album: "叶惠美", duration: 269,
                                      coverURL: nil)
        let dup = ImportRules.makeTrack(platform: .qq, platformID: "mid1", title: "晴天 (Live)",
                                        artists: ["周杰伦"], album: "演唱会", duration: 300,
                                        coverURL: nil)
        let deduped = ImportRules.dedupeTracks([a, b, c, dup])
        XCTAssertEqual(deduped.map(\.platformID), ["mid1", "mid2", "mid1"])
        XCTAssertEqual(deduped.map(\.platform), ["qq", "qq", "netease"])
        XCTAssertEqual(deduped[0].name, "晴天", "同 TrackID 留第一次，不因歌名不同合并")
    }

    func testNormalizedTracksDropsLocalAndCapsAt1000() {
        let local = Track(platform: "local", platformID: "l1", name: "本地", singer: "",
                          album: "", duration: 1, picURL: nil)
        let unknown = Track(platform: "bilibili", platformID: "b1", name: "B", singer: "",
                            album: "", duration: 1, picURL: nil)
        let tracks = (0..<(ImportPolicies.maxSongs + 5)).map {
            Track(platform: "kuwo", platformID: "\($0)", name: "歌\($0)", singer: "歌手",
                  album: "", duration: 100, picURL: nil)
        }
        let out = ImportRules.normalizedTracks([local, unknown] + tracks)
        XCTAssertEqual(out.count, ImportPolicies.maxSongs)
        XCTAssertEqual(out.first?.platformID, "0")
        XCTAssertFalse(out.contains { $0.platform == "local" })
    }

    func testReplacingMovesFreshToFrontAndDropsSameID() {
        struct Item: Equatable { let id: String; let value: Int }
        let existing = [Item(id: "a", value: 1), Item(id: "b", value: 2), Item(id: "c", value: 3)]
        let fresh = Item(id: "b", value: 20)
        let next = ImportRules.replacing(existing, with: fresh, id: \.id)
        XCTAssertEqual(next.map(\.id), ["b", "a", "c"])
        XCTAssertEqual(next.map(\.value), [20, 1, 3])
    }

    func testKugouFilenameSplitAndCover() {
        XCTAssertEqual(ImportRules.splitKugouFilename("队长 - NUNA").artist, "队长")
        XCTAssertEqual(ImportRules.splitKugouFilename("队长 - NUNA").title, "NUNA")
        let multi = ImportRules.splitKugouFilename("A - B - C")
        XCTAssertEqual(multi.artist, "A")
        XCTAssertEqual(multi.title, "B - C")
        XCTAssertEqual(ImportRules.splitKugouFilename("无分隔符").artist, "")
        XCTAssertEqual(ImportRules.splitKugouFilename("无分隔符").title, "无分隔符")
        XCTAssertEqual(ImportRules.splitKugouFilename(#"AC\/DC - 歌"#).artist, "AC/DC")
        XCTAssertEqual(ImportRules.kugouCoverURL("http://x/a.jpg{size}"),
                       "https://x/a.jpg400")
        XCTAssertNil(ImportRules.kugouCoverURL("   "))
        XCTAssertNil(ImportRules.kugouCoverURL(nil))
    }

    // MARK: 文案 / 失败路由

    func testSuccessCopyTruncationAndMismatch() {
        XCTAssertEqual(PlaylistImportCopy.success(name: "X", count: 3, reportedTotal: 3, truncated: false),
                       "已导入《X》3 首")
        XCTAssertEqual(PlaylistImportCopy.success(name: "X", count: 1000, reportedTotal: 1200, truncated: true),
                       "已导入《X》1000 首（歌单共 1200 首，只导入前 1000 首）")
        XCTAssertEqual(PlaylistImportCopy.success(name: "X", count: 6, reportedTotal: 729, truncated: false),
                       "已导入《X》6 首（歌单显示 729 首）")
        XCTAssertEqual(PlaylistImportCopy.success(name: "X", count: 1000, reportedTotal: nil, truncated: true),
                       "已导入《X》1000 首（只导入前 1000 首）")
    }

    func testFailureCopyRoutesImportCodes() {
        let cases: [(String, String)] = [
            (ImportFailureCode.linkUnrecognized, "没认出这是哪家的歌单链接（支持 QQ / 网易云 / 酷我 / 酷狗）"),
            (ImportFailureCode.shortLinkUnresolved, "这个短链没跳到可识别的歌单页，复制浏览器打开后的长链接再试"),
            (ImportFailureCode.unavailable, "这个歌单打不开（可能是私密歌单，或链接已失效）"),
            (ImportFailureCode.empty, "歌单里没读到歌曲（可能是私密歌单，或链接已失效）"),
            (ImportFailureCode.gcidUnresolved, "这个酷狗歌单链接解析不出歌单 id（可能已失效）"),
            (ImportFailureCode.busy, "正在导入另一个歌单，稍等一下"),
            (ImportFailureCode.storeUnreadable, "本地歌单数据没读出来，请稍后再试或重新导入"),
            (ImportFailureCode.rateLimited, "平台暂时限制了请求，过一会儿再试"),
        ]
        for (code, expected) in cases {
            XCTAssertEqual(FailureCopy.message(for: .unknown(code)), expected, code)
        }
        // 其它未知码与既有 httpStatus 文案不变。
        XCTAssertEqual(FailureCopy.message(for: .unknown("whatever")), "出了点问题，重试一次")
        XCTAssertEqual(FailureCopy.message(for: .httpStatus(503)), "服务器暂时没响应，稍后重试")
    }

    func testCopyHelpers() {
        XCTAssertEqual(PlaylistImportCopy.title, "我的歌单")
        XCTAssertEqual(PlaylistImportCopy.settingsSubtitle(count: 0), "QQ / 网易 / 酷我 / 酷狗")
        XCTAssertEqual(PlaylistImportCopy.settingsSubtitle(count: 2), "已导入 2 个")
        XCTAssertEqual(PlaylistImportCopy.progressLoaded(30, expected: 102), "正在读取歌单…已读取 30 / 102 首")
        XCTAssertEqual(PlaylistImportCopy.progressLoaded(30, expected: nil), "正在读取歌单…已读取 30 首")
        XCTAssertEqual(PlaylistImportCopy.metaLine(songCount: 3, platform: .qq, creator: "Roma"),
                       "3 首 · QQ音乐 · Roma")
        XCTAssertEqual(PlaylistImportCopy.metaLine(songCount: 3, platform: .netease, creator: " "),
                       "3 首 · 网易云音乐")
        XCTAssertEqual(PlaylistImportCopy.defaultPlaylistName(.kugou), "酷狗歌单")
    }
}
