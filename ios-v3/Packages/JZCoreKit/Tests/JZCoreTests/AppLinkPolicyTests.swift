import XCTest
@testable import JZCore

final class AppLinkPolicyTests: XCTestCase {
    private func parse(_ string: String, file: StaticString = #filePath,
                       line: UInt = #line) -> AppLinkRequest? {
        guard let url = URL(string: string) else {
            XCTFail("测试 URL 构造失败：\(string)", file: file, line: line)
            return nil
        }
        return AppLinkPolicy.parse(url)
    }

    private let knownRoutes: [AppLinkRoute] = [
        .discover, .favorites, .recognize, .downloads, .settings, .search(nil), .player,
    ]

    // MARK: - 常量与 Widget 落点

    func testSchemeNoticeAndWidgetURL() throws {
        XCTAssertEqual(AppLinkPolicy.scheme, "jzmusic")
        XCTAssertEqual(AppLinkPolicy.unknownNotice, "这个链接没有对应页面，已回到发现页")
        XCTAssertFalse(AppLinkPolicy.unknownNotice.isEmpty)

        let widget = try XCTUnwrap(AppLinkPolicy.widgetURL, "widgetURL 必须可构造")
        XCTAssertEqual(widget, AppLinkPolicy.url(for: .discover), "widgetURL 必须返回 url(for: .discover)")
        XCTAssertEqual(widget.absoluteString, "jzmusic://discover", "Widget 点击应落发现页根部（K2）")
        XCTAssertEqual(AppLinkPolicy.parse(widget), AppLinkRequest(route: .discover, isKnown: true))
    }

    // MARK: - 构造

    func testEveryKnownRouteBuildsExpectedURLAndParsesBack() throws {
        let expected: [(AppLinkRoute, String)] = [
            (.discover, "jzmusic://discover"),
            (.favorites, "jzmusic://favorites"),
            (.recognize, "jzmusic://recognize"),
            (.downloads, "jzmusic://downloads"),
            (.settings, "jzmusic://settings"),
            (.search(nil), "jzmusic://search"),
            (.search("晴天"), "jzmusic://search?q=%E6%99%B4%E5%A4%A9"),
            (.player, "jzmusic://player"),
        ]
        for (route, expectedURL) in expected {
            let url = try XCTUnwrap(AppLinkPolicy.url(for: route), "路由应可构造 URL：\(route)")
            XCTAssertEqual(url.absoluteString, expectedURL, "路由 URL 不符合契约：\(route)")
            XCTAssertEqual(url.scheme, AppLinkPolicy.scheme, "所有路由必须用本 scheme")
            XCTAssertEqual(AppLinkPolicy.parse(url), AppLinkRequest(route: route, isKnown: true),
                           "构造后再解析应还原路由：\(route)")
        }
        for route in knownRoutes {
            let url = try XCTUnwrap(AppLinkPolicy.url(for: route))
            XCTAssertEqual(AppLinkPolicy.parse(url)?.isKnown, true, "已知路由 isKnown 应为 true：\(route)")
        }
    }

    func testSearchURLPercentEncodesChineseAndSpaces() throws {
        let chinese = try XCTUnwrap(AppLinkPolicy.url(for: .search("晴天")))
        XCTAssertEqual(chinese.absoluteString, "jzmusic://search?q=%E6%99%B4%E5%A4%A9")
        XCTAssertTrue(chinese.absoluteString.contains("%E6%99%B4%E5%A4%A9"), "中文 q 必须 percent 编码")
        XCTAssertFalse(chinese.absoluteString.contains("晴天"), "URL 里不应出现未编码中文")
        XCTAssertEqual(AppLinkPolicy.parse(chinese), AppLinkRequest(route: .search("晴天"), isKnown: true))

        let withSpace = try XCTUnwrap(AppLinkPolicy.url(for: .search("周杰伦 晴天")))
        XCTAssertTrue(withSpace.absoluteString.contains("%20"), "空格必须编码为 %20")
        XCTAssertEqual(AppLinkPolicy.parse(withSpace),
                       AppLinkRequest(route: .search("周杰伦 晴天"), isKnown: true))
    }

    func testSpecialCharactersRoundTripThroughQueryItems() throws {
        let keywords = ["晴天", "周杰伦 晴天", "a+b", "a&b", "a=b", "100%", "a/b?c", "x#y", "陈奕迅"]
        for keyword in keywords {
            let url = try XCTUnwrap(AppLinkPolicy.url(for: .search(keyword)), "关键词应可构造：\(keyword)")
            XCTAssertEqual(url.scheme, AppLinkPolicy.scheme)
            XCTAssertEqual(url.host, "search")
            let parsed = AppLinkPolicy.parse(url)
            XCTAssertEqual(parsed, AppLinkRequest(route: .search(keyword), isKnown: true),
                           "特殊字符 roundtrip 失败：\(keyword) → \(url.absoluteString)")
        }
    }

    func testEmptyOrWhitespaceSearchKeywordBuildsBareSearchURL() throws {
        for keyword: String? in [nil, "", "   ", "\n"] {
            let url = try XCTUnwrap(AppLinkPolicy.url(for: .search(keyword)))
            XCTAssertEqual(url.absoluteString, "jzmusic://search", "空关键词不应带 q 参数")
            XCTAssertEqual(AppLinkPolicy.parse(url), AppLinkRequest(route: .search(nil), isKnown: true))
        }
    }

    // MARK: - 解析：scheme 边界

    func testNonSchemeLinksReturnNil() {
        let foreign = [
            "https://example.com/discover",
            "http://example.com/jzmusic://discover",
            "jzmusic2://discover",
            "other://discover",
            "mailto:test@example.com",
            "file:///tmp/discover",
            "https://jzmusic/discover",
        ]
        for string in foreign {
            XCTAssertNil(parse(string), "非本 scheme 必须返回 nil：\(string)")
        }
    }

    func testSchemeComparisonIsCaseInsensitive() {
        XCTAssertEqual(parse("JZMUSIC://favorites"),
                       AppLinkRequest(route: .favorites, isKnown: true))
        XCTAssertEqual(parse("JzMusic://Search?q=%E6%99%B4%E5%A4%A9"),
                       AppLinkRequest(route: .search("晴天"), isKnown: true))
    }

    // MARK: - 解析：路由

    func testEveryKnownRouteParsesFromLiteralURLs() {
        let cases: [(String, AppLinkRequest)] = [
            ("jzmusic://discover", AppLinkRequest(route: .discover, isKnown: true)),
            ("jzmusic://favorites", AppLinkRequest(route: .favorites, isKnown: true)),
            ("jzmusic://recognize", AppLinkRequest(route: .recognize, isKnown: true)),
            ("jzmusic://downloads", AppLinkRequest(route: .downloads, isKnown: true)),
            ("jzmusic://settings", AppLinkRequest(route: .settings, isKnown: true)),
            ("jzmusic://player", AppLinkRequest(route: .player, isKnown: true)),
            ("jzmusic://search", AppLinkRequest(route: .search(nil), isKnown: true)),
            ("jzmusic://search?q=", AppLinkRequest(route: .search(nil), isKnown: true)),
            ("jzmusic://search?q=%E6%99%B4%E5%A4%A9",
             AppLinkRequest(route: .search("晴天"), isKnown: true)),
        ]
        for (string, expected) in cases {
            XCTAssertEqual(parse(string), expected, "解析结果不符合契约：\(string)")
        }
    }

    func testTripleSlashVariantIsCompatible() {
        let cases: [(String, AppLinkRequest)] = [
            ("jzmusic:///discover", AppLinkRequest(route: .discover, isKnown: true)),
            ("jzmusic:///favorites", AppLinkRequest(route: .favorites, isKnown: true)),
            ("jzmusic:///recognize", AppLinkRequest(route: .recognize, isKnown: true)),
            ("jzmusic:///downloads", AppLinkRequest(route: .downloads, isKnown: true)),
            ("jzmusic:///settings", AppLinkRequest(route: .settings, isKnown: true)),
            ("jzmusic:///player", AppLinkRequest(route: .player, isKnown: true)),
            ("jzmusic:///discover/", AppLinkRequest(route: .discover, isKnown: true)),
            ("jzmusic:///search?q=%E6%99%B4%E5%A4%A9",
             AppLinkRequest(route: .search("晴天"), isKnown: true)),
            ("jzmusic:///search?q=", AppLinkRequest(route: .search(nil), isKnown: true)),
        ]
        for (string, expected) in cases {
            XCTAssertEqual(parse(string), expected, "三斜杠兼容失败：\(string)")
        }
    }

    func testUnknownTargetsFallBackToDiscoverWithUnknownFlag() {
        let unknown = [
            "jzmusic://about",
            "jzmusic://unknown",
            "jzmusic://downloads2",
            "jzmusic:///unknown",
            "jzmusic://",
            "jzmusic:///",
        ]
        for string in unknown {
            XCTAssertEqual(parse(string), AppLinkRequest(route: .discover, isKnown: false),
                           "本 scheme 未知目标应落发现页且 isKnown=false：\(string)")
        }
    }

    // MARK: - 解析：search 参数

    func testSearchEmptyQueryFormsYieldSearchNil() {
        let cases = [
            "jzmusic://search",
            "jzmusic://search?q=",
            "jzmusic://search?q",
            "jzmusic://search?q=%20%20",
            "jzmusic://search?x=1",
            "jzmusic://search?q=&x=1",
            "jzmusic://search?x=1&q=",
        ]
        for string in cases {
            XCTAssertEqual(parse(string), AppLinkRequest(route: .search(nil), isKnown: true),
                           "空 q 应得到 .search(nil) 且 isKnown=true：\(string)")
        }
    }

    func testSearchQueryIsTrimmedAndDecoded() {
        XCTAssertEqual(parse("jzmusic://search?q=%20%E6%99%B4%E5%A4%A9%20"),
                       AppLinkRequest(route: .search("晴天"), isKnown: true))
        XCTAssertEqual(parse("jzmusic://search?x=1&q=%E6%99%B4%E5%A4%A9"),
                       AppLinkRequest(route: .search("晴天"), isKnown: true))
        XCTAssertEqual(parse("jzmusic://search?q=%E6%99%B4%E5%A4%A9&x=1"),
                       AppLinkRequest(route: .search("晴天"), isKnown: true))
        XCTAssertEqual(parse("jzmusic://search?q=a%20b"),
                       AppLinkRequest(route: .search("a b"), isKnown: true))
    }

    func testPlusSignIsLiteralNotSpace() {
        // 与 URLQueryItem 的编码一致：`+` 保持原样，不被当成空格。
        XCTAssertEqual(parse("jzmusic://search?q=a+b"),
                       AppLinkRequest(route: .search("a+b"), isKnown: true))
        XCTAssertEqual(parse("jzmusic://search?q=a%2Bb"),
                       AppLinkRequest(route: .search("a+b"), isKnown: true))
    }

    func testMalformedPercentEncodingFallsBackToDiscover() {
        let malformed = [
            "jzmusic://search?q=%E6%99",       // 截断的 UTF-8
            "jzmusic://search?q=%FF",           // 非法 UTF-8 字节
            "jzmusic://search?q=%C3%28",        // 非法 UTF-8 序列
            "jzmusic://search?q=%E6%99%B4%E5%A4",
            "jzmusic://search?x=%FF&q=ok",      // 其它参数坏编码也整体落发现页
            "jzmusic://search?q=ok&x=%FF",
        ]
        for string in malformed {
            XCTAssertEqual(parse(string), AppLinkRequest(route: .discover, isKnown: false),
                           "坏百分号/非法 UTF-8 应落发现页且 isKnown=false：\(string)")
        }
    }

    // MARK: - 稳定性

    func testParsingIsStableAndDoesNotMutateURL() {
        let url = URL(string: "jzmusic://search?q=%E6%99%B4%E5%A4%A9")!
        let first = AppLinkPolicy.parse(url)
        let second = AppLinkPolicy.parse(url)
        XCTAssertEqual(first, second)
        XCTAssertEqual(url.absoluteString, "jzmusic://search?q=%E6%99%B4%E5%A4%A9")
        XCTAssertEqual(AppLinkPolicy.url(for: .search("晴天"))?.absoluteString, url.absoluteString)
    }
}
