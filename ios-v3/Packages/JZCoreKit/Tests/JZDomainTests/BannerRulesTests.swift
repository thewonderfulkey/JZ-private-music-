import XCTest
import Foundation
import JZCore
@testable import JZDomain

/// M6-S2 Banner：解析器（只产出可用项；无可用 → netease-banner-empty）+ `BannerRules` 轮播/可用性/标题口径。
/// 夹具来源：仓库无原始 Banner 响应，`banner_blocks.json` 为合成（字段依据旧 `NeteaseDiscover.parseBanners` 与调研）。
final class BannerRulesTests: XCTestCase {
    private func json(_ text: String) -> Data { Data(text.utf8) }

    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json",
                                                  subdirectory: "Fixtures/Discover"),
                                "缺少夹具 \(name).json")
        return try Data(contentsOf: url)
    }

    private func success<T>(_ result: Result<T, AppFailure>,
                            file: StaticString = #filePath, line: UInt = #line) throws -> T {
        switch result {
        case .success(let value): return value
        case .failure(let failure):
            XCTFail("期望成功，实际失败：\(failure)", file: file, line: line)
            throw failure
        }
    }

    private func assertFailure<T>(_ result: Result<T, AppFailure>, _ expected: AppFailure,
                                  file: StaticString = #filePath, line: UInt = #line) {
        switch result {
        case .success:
            XCTFail("期望失败 \(expected)，实际成功", file: file, line: line)
        case .failure(let failure):
            XCTAssertEqual(failure, expected, file: file, line: line)
        }
    }

    private func banner(_ title: String, playlistID: String? = "pl-1",
                        image: String = "https://img.example/b.jpg") -> BannerItem {
        BannerItem(imageURL: image, title: title, playlistID: playlistID)
    }

    // MARK: - 解析器：只产出可用项

    func testBannerParserFiltersAndNormalizes() throws {
        let items = try success(BannerParser.parse(try fixture("banner_blocks")))
        XCTAssertEqual(items.count, 4, "只产出可用项（OTHER 块/非 1000/空图/坏图/0/空/缺目标均排除）")
        XCTAssertEqual(items.map(\.title), ["一周欧美上新", "歌单", "夜间模式", "短标题"])
        XCTAssertEqual(items.map(\.playlistID),
                       ["18428485896", "3778678", "3778678", "3778679"],
                       "targetId Int/String 都收；大 Int 保留；targetType 字符串 1000 可收")
        XCTAssertEqual(items.map(\.imageURL), [
            "https://p1.music.126.net/b1.jpg",
            "https://p1.music.126.net/b2.jpg",
            "https://p1.music.126.net/b3.jpg",
            "https://p1.music.126.net/b8.jpg",
        ], "http→https；OTHER 块的合法 banner 不收")
        XCTAssertEqual(BannerRules.usable(items), items, "仓库再过一次 usable 幂等")
    }

    func testBannerParserEmptyAndMalformed() throws {
        let empty = AppFailure.unknown("netease-banner-empty")
        assertFailure(BannerParser.parse(try fixture("banner_empty")), empty)

        // 全不可用（空图/非 1000/0 目标/空目标）→ 空失败
        assertFailure(BannerParser.parse(json("""
        {"code":200,"data":{"blocks":[{"blockCode":"HOMEPAGE_BANNER","extInfo":{"banners":[
          {"pic":"","targetType":1000,"targetId":1},
          {"pic":"https://img.example/x.jpg","targetType":1001,"targetId":1},
          {"pic":"https://img.example/x.jpg","targetType":1000,"targetId":"0"},
          {"pic":"https://img.example/x.jpg","targetType":1000,"targetId":""},
          {"pic":"https://img.example/x.jpg","targetType":1000}
        ]}}]}}
        """)), empty)

        // 无 HOMEPAGE_BANNER 块 → 空失败
        assertFailure(BannerParser.parse(json("""
        {"code":200,"data":{"blocks":[{"blockCode":"OTHER","extInfo":{"banners":[
          {"pic":"https://img.example/x.jpg","targetType":1000,"targetId":1}
        ]}}]}}
        """)), empty)
        // data / blocks 缺失或非数组 → 空失败
        assertFailure(BannerParser.parse(json(#"{"code":200}"#)), empty)
        assertFailure(BannerParser.parse(json(#"{"code":200,"data":{"blocks":"x"}}"#)), empty)
        assertFailure(BannerParser.parse(json("""
        {"code":200,"data":{"blocks":[{"blockCode":"HOMEPAGE_BANNER","extInfo":{"banners":"x"}}]}}
        """)), empty)

        // code 非 200 → 业务码失败；无 code 接受
        assertFailure(BannerParser.parse(json("""
        {"code":500,"data":{"blocks":[{"blockCode":"HOMEPAGE_BANNER","extInfo":{"banners":[
          {"pic":"https://img.example/x.jpg","targetType":1000,"targetId":1}
        ]}}]}}
        """)), .unknown("netease-banner-code-500"))
        let noCode = try success(BannerParser.parse(json("""
        {"data":{"blocks":[{"blockCode":"HOMEPAGE_BANNER","extInfo":{"banners":[
          {"pic":"https://img.example/x.jpg","targetType":1000,"targetId":1,"typeTitle":"真标题"}
        ]}}]}}
        """)))
        XCTAssertEqual(noCode.count, 1)
        XCTAssertEqual(noCode[0].title, "真标题")

        // 坏 JSON / 顶层数组 → decodeFailed
        assertFailure(BannerParser.parse(Data([0x00, 0xFF, 0x7B])), .decodeFailed)
        assertFailure(BannerParser.parse(json("[]")), .decodeFailed)
    }

    func testBannerTitleFallback() throws {
        let items = try success(BannerParser.parse(json("""
        {"data":{"blocks":[{"blockCode":"HOMEPAGE_BANNER","extInfo":{"banners":[
          {"pic":"https://img.example/1.jpg","targetType":1000,"targetId":1,"typeTitle":"","mainTitle":"夜间模式"},
          {"pic":"https://img.example/2.jpg","targetType":1000,"targetId":2,"typeTitle":"短标题","mainTitle":"别用我"},
          {"pic":"https://img.example/3.jpg","targetType":1000,"targetId":3,"mainTitle":"只有主标题"},
          {"pic":"https://img.example/4.jpg","targetType":1000,"targetId":4}
        ]}}]}}
        """)))
        XCTAssertEqual(items.map(\.title), ["夜间模式", "短标题", "只有主标题", ""],
                       "typeTitle 清洗后非空优先，否则 mainTitle；都缺 → 空串（caption 回退，不丢项）")
        XCTAssertEqual(items.count, 4)
    }

    // MARK: - BannerRules：轮播/可用性

    func testBannerRulesShowAutoAdvanceWrap() {
        XCTAssertFalse(BannerRules.shouldShow(count: 0))
        XCTAssertTrue(BannerRules.shouldShow(count: 1))
        XCTAssertTrue(BannerRules.shouldShow(count: 2))
        XCTAssertFalse(BannerRules.shouldAutoAdvance(count: 1), "单张不轮播")
        XCTAssertTrue(BannerRules.shouldAutoAdvance(count: 2), "多张才自动轮播")
        XCTAssertFalse(BannerRules.shouldAutoAdvance(count: 0))

        XCTAssertEqual(BannerRules.advanced(from: 2, count: 3), 0, "最后一张之后回到 0")
        XCTAssertEqual(BannerRules.advanced(from: 0, count: 3), 1)
        XCTAssertEqual(BannerRules.advanced(from: 0, count: 1), 0, "单张恒 0")
        XCTAssertEqual(BannerRules.advanced(from: 5, count: 0), 0)
        XCTAssertEqual(BannerRules.nextIndex(current: -1, count: 3), 2, "负数回绕")
        XCTAssertEqual(BannerRules.nextIndex(current: 5, count: 0), 0)
        XCTAssertEqual(BannerRules.nextIndex(current: 4, count: 3), 1)
        XCTAssertEqual(BannerRules.nextIndex(current: 3, count: 3), 0)

        XCTAssertEqual(BannerRules.autoAdvanceSec, 4, "4s 自动轮播节奏（唯一常量）")
        XCTAssertEqual(BannerRules.maxPixel, 1400)
    }

    func testBannerRulesUsableFiltersImageAndPlaylistTarget() {
        let noTarget = BannerItem(imageURL: "https://img.example/1.jpg", title: "无目标", playlistID: nil)
        let blankTarget = BannerItem(imageURL: "https://img.example/2.jpg", title: "空目标", playlistID: "   ")
        let blankImage = BannerItem(imageURL: "  ", title: "无图", playlistID: "pl-1")
        let good = BannerItem(imageURL: "https://img.example/3.jpg", title: "好", playlistID: "pl-2")
        XCTAssertEqual(BannerRules.usable([noTarget, blankTarget, blankImage, good]), [good],
                       "可用 = 图非空 + 歌单目标非空")
    }

    // MARK: - 标题清洗 / 无障碍回退（复用 DiscoverCopy）

    func testBannerCaptionAndAccessibilityFallback() {
        let generic = ["歌单", "演出", "独家策划", "新歌", "数字专辑", "专题", "活动"]
        for title in generic {
            XCTAssertNil(BannerRules.caption(banner(title)), "类别词不压图：\(title)")
        }
        XCTAssertNil(BannerRules.caption(banner("   ")), "空标题不出文案")
        XCTAssertNil(BannerRules.caption(banner("AB")), "≤2 字不显示")
        XCTAssertNil(BannerRules.caption(banner("A")))
        XCTAssertEqual(BannerRules.caption(banner(" 一周欧美上新 ")), "一周欧美上新")
        XCTAssertEqual(BannerRules.caption(banner("夜间模式")), "夜间模式")

        XCTAssertEqual(DiscoverCopy.bannerAccessibilityLabel, "推荐歌单")
        XCTAssertEqual(BannerRules.caption(banner("歌单")) ?? DiscoverCopy.bannerAccessibilityLabel,
                       "推荐歌单", "无标题/类别词 → 默认 accessibility「推荐歌单」")
        XCTAssertEqual(BannerRules.caption(banner("AB")) ?? DiscoverCopy.bannerAccessibilityLabel,
                       "推荐歌单")
        XCTAssertEqual(BannerRules.caption(banner("一周欧美上新")) ?? DiscoverCopy.bannerAccessibilityLabel,
                       "一周欧美上新")
        XCTAssertEqual(DiscoverCopy.bannerCardLabel(caption: nil, index: 0, count: 2),
                       "推荐歌单，第 1 张，共 2 张")
        XCTAssertEqual(DiscoverCopy.bannerCardLabel(caption: "夜跑慢歌清单", index: 1, count: 3),
                       "夜跑慢歌清单，第 2 张，共 3 张")
        XCTAssertEqual(DiscoverCopy.bannerPageLabel(current: 2, count: 3), "第 3 张，共 3 张")
    }
}
