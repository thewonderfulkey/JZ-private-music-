import XCTest
@testable import JZCore
@testable import JZDomain

/// G-8：搜索状态行只回旧版四家短名 + 条数；失败/空显式；不再出现「合并/去重」内部口径。
final class SearchStatusTextTests: XCTestCase {
    private func statuses() -> [PlatformStatus] {
        [
            PlatformStatus(platform: .qq, resultCount: 20, failure: nil, elapsed: .zero),
            PlatformStatus(platform: .netease, resultCount: 0, failure: nil, elapsed: .zero),
            PlatformStatus(platform: .kuwo, resultCount: nil, failure: .timeout, elapsed: .zero),
            PlatformStatus(platform: .kugou, resultCount: nil, failure: .offline, elapsed: .zero),
        ]
    }

    func testLineUsesPlatformShortNamesAndExplicitFailureEmpty() {
        let line = SearchStatusText.line(statuses())
        XCTAssertEqual(line, "QQ 20 · 网易 0 · 酷我 超时 · 酷狗 失败")
        XCTAssertFalse(line.contains("合并"), "状态行不得暴露合并口径")
        XCTAssertFalse(line.contains("去重"), "状态行不得暴露去重口径")
    }

    func testValueForCountZeroAndFailures() {
        let items = statuses()
        XCTAssertEqual(SearchStatusText.value(for: items[0]), "20")
        XCTAssertEqual(SearchStatusText.value(for: items[1]), "0")
        XCTAssertEqual(SearchStatusText.value(for: items[2]), "超时")
        XCTAssertEqual(SearchStatusText.value(for: items[3]), "失败")
    }

    func testFallbackTotalForPlatformlessOutcome() {
        XCTAssertEqual(SearchStatusText.fallbackTotal(3), "共 3 首")
        XCTAssertEqual(SearchStatusText.line([]), "")
    }

    func testAccessibilityLabelReadsPlatformsAndValues() {
        XCTAssertEqual(SearchStatusText.accessibilityLabel(statuses()),
                       "QQ 20，网易 0，酷我 超时，酷狗 失败")
    }
}
