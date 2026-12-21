import XCTest
@testable import JZCore

/// S-1：联想触发门槛（旧版 `SearchSuggestRules.shouldSuggest`：CJK≥1 / 拉丁≥2）与副行口径；
/// 防抖/上限只从 `SearchPagingPolicy` 一处取。
final class SearchSuggestionPolicyTests: XCTestCase {
    func testSingleLatinCharacterDoesNotSuggest() {
        XCTAssertFalse(SearchSuggestionPolicy.shouldSuggest(""))
        XCTAssertFalse(SearchSuggestionPolicy.shouldSuggest("   "))
        XCTAssertFalse(SearchSuggestionPolicy.shouldSuggest("x"))
        XCTAssertFalse(SearchSuggestionPolicy.shouldSuggest("q"))
        XCTAssertFalse(SearchSuggestionPolicy.shouldSuggest("1"))
        XCTAssertFalse(SearchSuggestionPolicy.shouldSuggest("  x  "))
    }

    func testTwoLatinCharactersSuggest() {
        XCTAssertTrue(SearchSuggestionPolicy.shouldSuggest("xy"))
        XCTAssertTrue(SearchSuggestionPolicy.shouldSuggest("q1"))
        XCTAssertTrue(SearchSuggestionPolicy.shouldSuggest("12"))
        XCTAssertTrue(SearchSuggestionPolicy.shouldSuggest("qing"))
        XCTAssertTrue(SearchSuggestionPolicy.shouldSuggest(" qing "))
    }

    func testOneCJKCharacterSuggests() {
        XCTAssertTrue(SearchSuggestionPolicy.shouldSuggest("晴"))
        XCTAssertTrue(SearchSuggestionPolicy.shouldSuggest("周杰伦"))
        XCTAssertTrue(SearchSuggestionPolicy.shouldSuggest("あ"))
        XCTAssertTrue(SearchSuggestionPolicy.shouldSuggest("한"))
        XCTAssertTrue(SearchSuggestionPolicy.shouldSuggest("a晴"))
    }

    func testSubtitleShowsArtistAndSuppressesDuplicateOfTitle() {
        XCTAssertEqual(SearchSuggestionPolicy.subtitle(title: "晴天", artistLine: "周杰伦"), "周杰伦")
        XCTAssertEqual(SearchSuggestionPolicy.subtitle(title: "晴天", artistLine: " 周杰伦 "), "周杰伦")
        XCTAssertEqual(SearchSuggestionPolicy.subtitle(title: "晴天", artistLine: "周杰伦/费玉清"),
                       "周杰伦/费玉清")
        XCTAssertEqual(SearchSuggestionPolicy.subtitle(title: "周杰伦", artistLine: "周杰伦"), "")
        XCTAssertEqual(SearchSuggestionPolicy.subtitle(title: "周杰伦 晴天", artistLine: "周杰伦"), "")
        XCTAssertEqual(SearchSuggestionPolicy.subtitle(title: "晴天", artistLine: ""), "")
        XCTAssertEqual(SearchSuggestionPolicy.subtitle(title: "晴天", artistLine: "   "), "")
    }

    func testDebounceAndLimitHaveSingleSource() {
        XCTAssertEqual(SearchPagingPolicy.suggestionDebounce, .milliseconds(280))
        XCTAssertEqual(SearchPagingPolicy.suggestionLimit, 8)
    }
}
