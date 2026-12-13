import XCTest
@testable import JZCore

final class IdentityEngineTests: XCTestCase {
    func testNormTitleStripsBracketContentAcrossBracketStyles() {
        XCTAssertEqual(IdentityEngine.normTitle("晴天（Live）"), "晴天")
        XCTAssertEqual(IdentityEngine.normTitle("晴天 (Live)"), "晴天")
        XCTAssertEqual(IdentityEngine.normTitle("【华语】晴天"), "晴天")
        XCTAssertEqual(IdentityEngine.normTitle("〔Live〕晴天"), "晴天")
        XCTAssertEqual(IdentityEngine.normTitle("A（B【C】D）E"), "ae")
    }

    func testNormTitleAppliesCompatibilityMappingAndLowercasing() {
        XCTAssertEqual(IdentityEngine.normTitle("ＬＯＶＥ１２３"), "love123")
        XCTAssertEqual(IdentityEngine.normTitle("Hello，World！"), "helloworld")
        XCTAssertEqual(IdentityEngine.normTitle("x²"), "x2")
        XCTAssertEqual(IdentityEngine.normTitle("①②③"), "123")
    }

    func testNormTitleDropsWhitespaceAndPunctuation() {
        XCTAssertEqual(IdentityEngine.normTitle("  Hello, World!  "), "helloworld")
        XCTAssertEqual(IdentityEngine.normTitle("晴天-晴天"), "晴天晴天")
        XCTAssertEqual(IdentityEngine.normTitle("\n 晴天 \t"), "晴天")
    }

    func testNormTitleIsEmptyForBlankOrBracketOnlyTitles() {
        XCTAssertEqual(IdentityEngine.normTitle(""), "")
        XCTAssertEqual(IdentityEngine.normTitle("   "), "")
        XCTAssertEqual(IdentityEngine.normTitle("（Live）"), "")
        XCTAssertEqual(IdentityEngine.normTitle("【】"), "")
    }

    func testIdentityKeyFoldsTraditionalToSimplified() {
        XCTAssertEqual(IdentityEngine.identityKey(title: "周杰倫"), "周杰伦")
        XCTAssertEqual(IdentityEngine.identityKey(title: "周杰倫"),
                       IdentityEngine.identityKey(title: "周杰伦"))
        XCTAssertEqual(IdentityEngine.identityKey(title: "愛"), "爱")
    }

    func testIdentityKeyKeepsOnlyLettersAndNumbers() {
        XCTAssertEqual(IdentityEngine.identityKey(title: "Hello, World! 2024"), "helloworld2024")
        XCTAssertEqual(IdentityEngine.identityKey(title: "晴天 (Live)"), "晴天")
        XCTAssertEqual(IdentityEngine.identityKey(title: "周杰倫 2024"), "周杰伦2024")
    }

    func testIdentityKeyIsEmptyForTitlesWithoutContent() {
        XCTAssertEqual(IdentityEngine.identityKey(title: ""), "")
        XCTAssertEqual(IdentityEngine.identityKey(title: "   "), "")
        XCTAssertEqual(IdentityEngine.identityKey(title: "（Live）"), "")
    }

    func testIdentityKeyFromRecordingRefUsesTitleCore() {
        let ref = RecordingRef(title: "晴天 (Live)", artists: ["周杰伦"])
        XCTAssertEqual(IdentityEngine.identityKey(ref), "晴天")
        XCTAssertEqual(IdentityEngine.identityKey(ref), IdentityEngine.identityKey(title: "晴天"))
    }

    func testSingerTokensSplitsSlashEnumerationAndAmpersand() {
        XCTAssertEqual(IdentityEngine.singerTokens(["A/B"]), ["a", "b"])
        XCTAssertEqual(IdentityEngine.singerTokens(["A、B"]), ["a", "b"])
        XCTAssertEqual(IdentityEngine.singerTokens(["A&B"]), ["a", "b"])
        let spaced = IdentityEngine.singerTokens(["A & B"])
        XCTAssertEqual(spaced.count, 2)
        XCTAssertEqual(Set(spaced.map { $0.trimmingCharacters(in: .whitespaces) }), ["a", "b"])
    }

    func testSingerTokensDropsBracketInfoAndLowercases() {
        XCTAssertEqual(IdentityEngine.singerTokens(["周杰伦（合唱）"]), ["周杰伦"])
        XCTAssertEqual(IdentityEngine.singerTokens(["周杰伦(feat. 费玉清)"]), ["周杰伦"])
        XCTAssertEqual(IdentityEngine.singerTokens(["JAY"]), ["jay"])
        XCTAssertEqual(IdentityEngine.singerTokens(["Jay Chou"]), ["jaychou"])
    }

    func testSingerTokensKeepsEachArtistEntryAsSeparateToken() {
        XCTAssertEqual(IdentityEngine.singerTokens(["周杰伦", "费玉清"]), ["周杰伦", "费玉清"])
        XCTAssertEqual(IdentityEngine.singerTokens(["周杰伦", "费玉清"]).count, 2)
    }

    func testSingerTokensFoldsTraditionalToSimplified() {
        XCTAssertEqual(IdentityEngine.singerTokens(["周杰倫"]), ["周杰伦"])
        XCTAssertEqual(IdentityEngine.singerTokens(["周杰倫", "費玉清"]), ["周杰伦", "费玉清"])
        XCTAssertTrue(IdentityEngine.singerMatches(["周杰倫"], ["周杰伦"]))
    }

    func testSingerMatchesWhenTokenSetsIntersect() {
        XCTAssertTrue(IdentityEngine.singerMatches(["周杰伦", "费玉清"], ["费玉清"]))
        XCTAssertTrue(IdentityEngine.singerMatches(["费玉清"], ["周杰伦", "费玉清"]))
    }

    func testSingerMatchesWhenOneJoinedLineContainsTheOther() {
        XCTAssertTrue(IdentityEngine.singerMatches(["jaychou"], ["jay"]))
        XCTAssertTrue(IdentityEngine.singerMatches(["jay"], ["jaychou"]))
    }

    func testSingerMatchesTreatsEmptySideAsNoEvidence() {
        XCTAssertTrue(IdentityEngine.singerMatches([], []))
        XCTAssertTrue(IdentityEngine.singerMatches([], ["周杰伦"]))
        XCTAssertTrue(IdentityEngine.singerMatches(["（Live）"], []))
    }

    func testSingerMatchesRejectsUnrelatedArtists() {
        XCTAssertFalse(IdentityEngine.singerMatches(["周杰伦"], ["张学友"]))
    }

    func testClassifyVersionDefaultsToStudio() {
        XCTAssertEqual(IdentityEngine.classifyVersion("晴天"), .studio)
        XCTAssertEqual(IdentityEngine.classifyVersion("Hello"), .studio)
        XCTAssertEqual(IdentityEngine.classifyVersion("晴天 官方版"), .studio)
    }

    func testClassifyVersionDetectsLive() {
        XCTAssertEqual(IdentityEngine.classifyVersion("晴天 (Live)"), .live)
        XCTAssertEqual(IdentityEngine.classifyVersion("晴天 现场版"), .live)
        XCTAssertEqual(IdentityEngine.classifyVersion("演唱会"), .live)
    }

    func testClassifyVersionDetectsCover() {
        XCTAssertEqual(IdentityEngine.classifyVersion("晴天 (Cover)"), .cover)
        XCTAssertEqual(IdentityEngine.classifyVersion("翻唱版"), .cover)
    }

    func testClassifyVersionDetectsInstrumental() {
        XCTAssertEqual(IdentityEngine.classifyVersion("晴天 伴奏"), .instrumental)
        XCTAssertEqual(IdentityEngine.classifyVersion("晴天 (Inst)"), .instrumental)
        XCTAssertEqual(IdentityEngine.classifyVersion("纯音乐"), .instrumental)
    }

    func testClassifyVersionDetectsClip() {
        XCTAssertEqual(IdentityEngine.classifyVersion("晴天 片段"), .clip)
        XCTAssertEqual(IdentityEngine.classifyVersion("加速版"), .clip)
        XCTAssertEqual(IdentityEngine.classifyVersion("慢速"), .clip)
    }

    func testClassifyVersionDetectsRemix() {
        XCTAssertEqual(IdentityEngine.classifyVersion("晴天 (DJ版)"), .remix)
        XCTAssertEqual(IdentityEngine.classifyVersion("晴天 Remix"), .remix)
        XCTAssertEqual(IdentityEngine.classifyVersion("电音"), .remix)
    }

    func testClassifyVersionReturnsUnknownForBlankTitle() {
        XCTAssertEqual(IdentityEngine.classifyVersion(""), .unknown)
        XCTAssertEqual(IdentityEngine.classifyVersion("   "), .unknown)
    }

    func testClassifyVersionRespectsASCIIWordBoundaries() {
        XCTAssertEqual(IdentityEngine.classifyVersion("Alive"), .studio)
        XCTAssertEqual(IdentityEngine.classifyVersion("Delivery"), .studio)
        XCTAssertEqual(IdentityEngine.classifyVersion("Discover"), .studio)
        XCTAssertEqual(IdentityEngine.classifyVersion("Live"), .live)
    }

    func testClassifyVersionPrefersEarlierBucketWhenTitleHasTwoMarkers() {
        XCTAssertEqual(IdentityEngine.classifyVersion("现场 伴奏"), .instrumental)
        XCTAssertEqual(IdentityEngine.classifyVersion("翻唱 片段"), .clip)
        XCTAssertEqual(IdentityEngine.classifyVersion("现场 翻唱"), .live)
    }

    func testRecordingRefInfersVersionClassFromTitle() {
        XCTAssertEqual(RecordingRef(title: "晴天 (Live)", artists: []).versionClass, .live)
        XCTAssertEqual(RecordingRef(title: "晴天", artists: []).versionClass, .studio)
        XCTAssertEqual(RecordingRef(title: "晴天", artists: [], versionClass: .live).versionClass, .live)
    }

    func testTitleSimilarityIsOneForSameTitleCore() {
        XCTAssertEqual(IdentityEngine.titleSimilarity("晴天", "晴天"), 1.0, accuracy: 1e-9)
        XCTAssertEqual(IdentityEngine.titleSimilarity("晴天 (Live)", "晴天"), 1.0, accuracy: 1e-9)
    }

    func testTitleSimilarityIsZeroForUnrelatedOrEmptyTitles() {
        XCTAssertEqual(IdentityEngine.titleSimilarity("晴天", "abcdef"), 0.0, accuracy: 1e-9)
        XCTAssertEqual(IdentityEngine.titleSimilarity("", "晴天"), 0.0, accuracy: 1e-9)
        XCTAssertEqual(IdentityEngine.titleSimilarity("", ""), 0.0, accuracy: 1e-9)
    }

    func testTitleSimilarityReportsPartialOverlap() {
        XCTAssertEqual(IdentityEngine.titleSimilarity("晴天", "晴天阴天"), 0.5, accuracy: 1e-9)
        XCTAssertEqual(IdentityEngine.titleSimilarity("周杰伦", "周杰"), 2.0 / 3.0, accuracy: 1e-9)
    }

    func testVerdictVersionSubsetAllowsStudioCandidateUnderLiveSource() {
        let source = RecordingRef(title: "晴天 (Live)", artists: ["周杰伦"])
        let candidate = RecordingRef(title: "晴天", artists: ["周杰伦"])
        XCTAssertEqual(source.versionClass, .live)
        XCTAssertEqual(candidate.versionClass, .studio)
        XCTAssertEqual(IdentityEngine.verdict(source, candidate), .same(.exactTitle))
    }

    func testVerdictRejectsLiveCandidateUnderStudioSource() {
        let source = RecordingRef(title: "晴天", artists: ["周杰伦"])
        let candidate = RecordingRef(title: "晴天 (Live)", artists: ["周杰伦"])
        XCTAssertEqual(IdentityEngine.verdict(source, candidate), .different)
    }

    func testVerdictRejectsCompletelyDifferentSongsWithDifferentSingers() {
        let a = RecordingRef(title: "晴天", artists: ["周杰伦"])
        let b = RecordingRef(title: "稻香", artists: ["林俊杰"])
        XCTAssertEqual(IdentityEngine.verdict(a, b), .different)
    }

    func testVerdictRejectsSameTitleButDifferentSingerWithoutMatchingAlbum() {
        let a = RecordingRef(title: "晴天", artists: ["周杰伦"])
        let b = RecordingRef(title: "晴天", artists: ["林俊杰"])
        XCTAssertEqual(IdentityEngine.verdict(a, b), .different)
    }

    func testVerdictBridgesDifferentSingersWhenTitleKeyAndAlbumMatch() {
        let a = RecordingRef(title: "晴天", artists: ["周杰伦"], album: "叶惠美")
        let b = RecordingRef(title: "晴天", artists: ["翻唱歌手"], album: "叶惠美")
        XCTAssertEqual(IdentityEngine.verdict(a, b), .same(.exactTitle))
    }

    func testVerdictReportsExactTitleEvidence() {
        let a = RecordingRef(title: "晴天", artists: ["周杰伦"])
        let b = RecordingRef(title: "晴天", artists: ["周杰伦"])
        XCTAssertEqual(IdentityEngine.verdict(a, b), .same(.exactTitle))
        XCTAssertEqual(IdentityEngine.verdict(a, b).evidence, .exactTitle)
    }

    func testVerdictReportsContainedTitleEvidence() {
        let a = RecordingRef(title: "hello", artists: ["Jay"])
        let b = RecordingRef(title: "hello world", artists: ["Jay"])
        XCTAssertEqual(IdentityEngine.verdict(a, b), .same(.containedTitle))
    }

    func testVerdictReportsSimilarTitleEvidenceAtNinetyPercent() {
        let a = RecordingRef(title: "abcdefghij", artists: ["Jay"])
        let b = RecordingRef(title: "abcdefghix", artists: ["Jay"])
        XCTAssertEqual(IdentityEngine.verdict(a, b), .same(.similarTitle))
    }

    func testVerdictRejectsSimilarTitleBelowNinetyPercentWithoutDuration() {
        let a = RecordingRef(title: "abcdefghi", artists: ["Jay"])
        let b = RecordingRef(title: "abcdefghx", artists: ["Jay"])
        XCTAssertEqual(IdentityEngine.verdict(a, b), .different)
    }

    func testVerdictReportsAlbumDurationEvidenceWhenGapIsHalfSecond() {
        let a = RecordingRef(title: "abc", artists: [], album: "Album X", duration: 100)
        let b = RecordingRef(title: "xyz", artists: [], album: "Album X", duration: 100.5)
        XCTAssertEqual(IdentityEngine.verdict(a, b), .same(.albumDuration))
    }

    func testVerdictRejectsAlbumEvidenceWhenGapIsTwoSeconds() {
        let a = RecordingRef(title: "abc", artists: [], album: "Album X", duration: 100)
        let b = RecordingRef(title: "xyz", artists: [], album: "Album X", duration: 102)
        XCTAssertEqual(IdentityEngine.verdict(a, b), .different)
    }

    func testVerdictAcceptsDurationGapOfThreePointNineSeconds() {
        let a = RecordingRef(title: "晴天", artists: ["周杰伦"], duration: 200)
        let b = RecordingRef(title: "晴天", artists: ["周杰伦"], duration: 203.9)
        XCTAssertEqual(IdentityEngine.verdict(a, b), .same(.exactTitle))
    }

    func testVerdictRejectsDurationGapOfFourPointOneSeconds() {
        let a = RecordingRef(title: "晴天", artists: ["周杰伦"], duration: 200)
        let b = RecordingRef(title: "晴天", artists: ["周杰伦"], duration: 204.1)
        XCTAssertEqual(IdentityEngine.verdict(a, b), .different)
    }

    func testVerdictWithoutTitleEvidenceIsDifferent() {
        let a = RecordingRef(title: "", artists: [])
        let b = RecordingRef(title: "晴天", artists: [])
        XCTAssertEqual(IdentityEngine.verdict(a, b), .different)
    }

    func testVerdictExposesSameFlagAndEvidence() {
        let sameVerdict = IdentityEngine.verdict(
            RecordingRef(title: "晴天", artists: []),
            RecordingRef(title: "晴天", artists: [])
        )
        XCTAssertTrue(sameVerdict.isSame)
        XCTAssertEqual(sameVerdict.evidence, .exactTitle)
        XCTAssertFalse(IdentityVerdict.different.isSame)
        XCTAssertNil(IdentityVerdict.different.evidence)
    }
}
