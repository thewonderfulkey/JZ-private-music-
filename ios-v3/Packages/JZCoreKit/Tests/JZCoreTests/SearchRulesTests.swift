import XCTest
@testable import JZCore

final class SearchRulesTests: XCTestCase {
    private func rankInput(title: String, artist: String = "", album: String = "",
                           platform: MusicPlatform = .qq,
                           at platformIndex: Int) -> SearchRankInput {
        SearchRankInput(title: title, artists: artist.isEmpty ? [] : [artist],
                        album: album, platform: platform, platformIndex: platformIndex)
    }

    func testScopeAllMatchesAnyKeyword() {
        XCTAssertTrue(SearchScopeFilter.matches(
            title: "晴天", artists: ["周杰伦"], album: "叶惠美", scope: .all, keyword: ""
        ))
        XCTAssertTrue(SearchScopeFilter.matches(
            title: "晴天", artists: ["周杰伦"], album: "叶惠美", scope: .all, keyword: "任意词"
        ))
    }

    func testScopeTitleMatchesByContainment() {
        let artists = ["周杰伦"]
        XCTAssertTrue(SearchScopeFilter.matches(
            title: "晴天", artists: artists, album: "", scope: .title, keyword: "晴"
        ))
        XCTAssertTrue(SearchScopeFilter.matches(
            title: "晴天", artists: artists, album: "", scope: .title, keyword: "晴天"
        ))
        XCTAssertFalse(SearchScopeFilter.matches(
            title: "晴天", artists: artists, album: "", scope: .title, keyword: "天晴"
        ))
    }

    func testScopeTitleFoldsTraditionalAndCase() {
        let artists: [String] = []
        XCTAssertTrue(SearchScopeFilter.matches(
            title: "周杰倫", artists: artists, album: "", scope: .title, keyword: "周杰伦"
        ))
        XCTAssertTrue(SearchScopeFilter.matches(
            title: "Hello World", artists: artists, album: "", scope: .title, keyword: "WORLD"
        ))
        XCTAssertEqual(SearchScopeFilter.fold("周杰倫 晴天!"), "周杰伦晴天")
    }

    func testScopeTitleWithBlankKeywordMatchesNothing() {
        XCTAssertFalse(SearchScopeFilter.matches(
            title: "晴天", artists: [], album: "", scope: .title, keyword: ""
        ))
        XCTAssertFalse(SearchScopeFilter.matches(
            title: "晴天", artists: [], album: "", scope: .title, keyword: "   "
        ))
    }

    func testScopeAlbumMatchesByContainment() {
        XCTAssertTrue(SearchScopeFilter.matches(
            title: "晴天", artists: [], album: "叶惠美", scope: .album, keyword: "叶惠"
        ))
        XCTAssertFalse(SearchScopeFilter.matches(
            title: "晴天", artists: [], album: "叶惠美", scope: .album, keyword: "范特西"
        ))
        XCTAssertFalse(SearchScopeFilter.matches(
            title: "晴天", artists: [], album: "", scope: .album, keyword: "叶"
        ))
    }

    func testScopeAlbumFoldsTraditional() {
        XCTAssertTrue(SearchScopeFilter.matches(
            title: "晴天", artists: [], album: "葉惠美", scope: .album, keyword: "叶惠美"
        ))
        XCTAssertEqual(SearchScopeFilter.simplified(" 周杰倫 "), "周杰伦")
    }

    func testScopeArtistRequiresStrictEquality() {
        let artists = ["周杰伦"]
        XCTAssertTrue(SearchScopeFilter.matches(
            title: "", artists: artists, album: "", scope: .artist, keyword: "周杰伦"
        ))
        XCTAssertFalse(SearchScopeFilter.matches(
            title: "", artists: artists, album: "", scope: .artist, keyword: "周杰"
        ))
        XCTAssertFalse(SearchScopeFilter.matches(
            title: "", artists: artists, album: "", scope: .artist, keyword: "周杰伦啊"
        ))
    }

    func testScopeArtistFoldsTraditionalVariants() {
        XCTAssertTrue(SearchScopeFilter.matches(
            title: "", artists: ["周杰倫"], album: "", scope: .artist, keyword: "周杰伦"
        ))
        XCTAssertTrue(SearchScopeFilter.matches(
            title: "", artists: ["周杰伦"], album: "", scope: .artist, keyword: "周杰倫"
        ))
    }

    func testScopeArtistDoesNotTreatAliasOrCaseVariantAsMatch() {
        XCTAssertFalse(SearchScopeFilter.matches(
            title: "", artists: ["周杰伦"], album: "", scope: .artist, keyword: "jay"
        ))
        XCTAssertTrue(SearchScopeFilter.matches(
            title: "", artists: ["Jay Chou"], album: "", scope: .artist, keyword: "Jay Chou"
        ))
        XCTAssertFalse(SearchScopeFilter.matches(
            title: "", artists: ["Jay Chou"], album: "", scope: .artist, keyword: "jay chou"
        ))
    }

    func testScopeArtistMatchesAnyArtistEntry() {
        let artists = ["周杰伦", "费玉清"]
        XCTAssertTrue(SearchScopeFilter.matches(
            title: "", artists: artists, album: "", scope: .artist, keyword: "费玉清"
        ))
        XCTAssertFalse(SearchScopeFilter.matches(
            title: "", artists: artists, album: "", scope: .artist, keyword: "张学友"
        ))
    }

    func testScopeArtistBlankKeywordMatchesAndEmptyListDoesNot() {
        XCTAssertTrue(SearchScopeFilter.matches(
            title: "", artists: [], album: "", scope: .artist, keyword: "   "
        ))
        XCTAssertFalse(SearchScopeFilter.matches(
            title: "", artists: [], album: "", scope: .artist, keyword: "周杰伦"
        ))
    }

    func testRankerKeepsOriginalOrderForBlankKeyword() {
        let inputs = [
            rankInput(title: "B", at: 0),
            rankInput(title: "A", at: 1),
            rankInput(title: "C", at: 2),
        ]
        XCTAssertEqual(SearchRanker.sortedIndices(inputs, keyword: ""), [0, 1, 2])
        XCTAssertEqual(SearchRanker.sortedIndices(inputs, keyword: "   "), [0, 1, 2])
    }

    func testRankerPutsExactTitleMatchBeforePrefixMatch() {
        let prefix = rankInput(title: "晴天阴天", at: 0)
        let exact = rankInput(title: "晴天", at: 0)
        XCTAssertEqual(SearchRanker.sortedIndices([prefix, exact], keyword: "晴天"), [1, 0])
    }

    func testRankerWeighsTitleMatchAboveArtistOnlyMatch() {
        let artistOnly = rankInput(title: "别的歌", artist: "晴天", at: 0)
        let titleOnly = rankInput(title: "晴天", artist: "别的歌手", at: 0)
        XCTAssertEqual(SearchRanker.sortedIndices([artistOnly, titleOnly], keyword: "晴天"), [1, 0])
    }

    func testRankerBreaksScoreTiesByPlatformOrder() {
        let kugou = rankInput(title: "晴天", platform: .kugou, at: 0)
        let kuwo = rankInput(title: "晴天", platform: .kuwo, at: 0)
        let netease = rankInput(title: "晴天", platform: .netease, at: 0)
        let qq = rankInput(title: "晴天", platform: .qq, at: 0)
        XCTAssertEqual(
            SearchRanker.sortedIndices([kugou, kuwo, netease, qq], keyword: "晴天"),
            [3, 2, 1, 0]
        )
    }

    func testRankerPrefersEarlierPlatformPositionsInsideSamePlatform() {
        let fourth = rankInput(title: "晴天", platform: .qq, at: 3)
        let second = rankInput(title: "晴天", platform: .qq, at: 1)
        let first = rankInput(title: "晴天", platform: .qq, at: 0)
        let later = rankInput(title: "晴天", platform: .qq, at: 9)
        XCTAssertEqual(
            SearchRanker.sortedIndices([fourth, second, first, later], keyword: "晴天"),
            [2, 1, 0, 3]
        )
    }

    func testRankerUsesBestMatchingWordAcrossKeywords() {
        let firstWordMatches = rankInput(title: "阴天", at: 0)
        let secondWordMatches = rankInput(title: "晴天晴天", at: 0)
        XCTAssertEqual(
            SearchRanker.sortedIndices([firstWordMatches, secondWordMatches], keyword: "阴天 晴天"),
            [1, 0]
        )
    }
}
