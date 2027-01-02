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

    /// T124（M8-26）：同名不同演唱者的两首歌不能因为共享作曲/企划名（SawanoHiroyuki[nZk]）被判成同一录音。
    func testDifferentVocalistsUnderSharedProjectAreDifferentRecordings() {
        let mizuki = RecordingRef(title: "Avid",
                                  artists: ["SawanoHiroyuki[nZk]", "瑞葵"],
                                  album: "Avid / Hands Up to the Sky", duration: 250)
        let honoka = RecordingRef(title: "Avid",
                                  artists: ["SawanoHiroyuki[nZk]", "たかはしほのか"],
                                  album: "86 -Eighty Six- Original Soundtrack", duration: 251)
        XCTAssertEqual(IdentityEngine.verdict(mizuki, honoka), .different,
                       "共享企划名不等于同一演唱者：不同演唱者的同名歌必须判不同录音")
        XCTAssertEqual(IdentityEngine.verdict(honoka, mizuki), .different)
    }

    /// T124（第二轮，老板 2027-01-02 13:25）：同一个歌手只是换了语言写法（日语假名 ↔ 英文罗马音），
    /// 同一首歌必须判同一条录音（たかはしほのか ↔ Honoka Takahashi）。
    func testLilaSAliasRecordsAcrossLanguagesAreSameRecording() {
        let qq = RecordingRef(title: "LilaS",
                              artists: ["SawanoHiroyuki[nZk]", "たかはしほのか"],
                              album: "LilaS", duration: 245)
        let netease = RecordingRef(title: "LilaS",
                                   artists: ["SawanoHiroyuki[nZk]", "Honoka Takahashi"],
                                   album: "LilaS", duration: 246.3)
        XCTAssertTrue(IdentityEngine.sameRecording(qq, netease),
                      "たかはしほのか 与 Honoka Takahashi 是同一歌手的两种写法")
        XCTAssertTrue(IdentityEngine.sameRecording(netease, qq))
    }

    /// T124（第二轮）：同名但不同版本（现场专辑里歌名只写 LilaS）必须判两条录音；
    /// 特别是源是 live、候选是 studio 时，单向 verdict 允许，但缓存/补源/去重用的 sameRecording 必须拒绝。
    func testLilaSLiveAlbumIsDifferentRecordingFromStudio() {
        let studio = RecordingRef(title: "LilaS",
                                  artists: ["SawanoHiroyuki[nZk]", "たかはしほのか"],
                                  album: "LilaS", duration: 245)
        let live = RecordingRef(title: "LilaS",
                                artists: ["SawanoHiroyuki[nZk]"],
                                album: "SawanoHiroyuki Billboard Live 2023", duration: 246)
        XCTAssertEqual(live.versionClass, .live, "现场专辑里的同名曲必须按 live 识别")
        XCTAssertFalse(IdentityEngine.sameRecording(studio, live))
        XCTAssertFalse(IdentityEngine.sameRecording(live, studio),
                       "live 源也不能把 studio 原曲当同一条录音")
        XCTAssertTrue(IdentityEngine.verdict(live, studio).isSame,
                      "识曲单向 verdict 保留 live→studio 候选口径；对称同录音用 sameRecording")
    }

    /// T124（第二轮）：括号里的别名也是本人（真实平台名如 瑞葵(mizuki)）；feat/现场/伴奏不能当别名。
    func testSingerAliasesInParenthesesMatchButRoleTextDoesNot() {
        XCTAssertTrue(IdentityEngine.singerMatches(["瑞葵(mizuki)"], ["mizuki"]))
        XCTAssertTrue(IdentityEngine.singerMatches(["SawanoHiroyuki[nZk]", "瑞葵(mizuki)"],
                                                   ["SawanoHiroyuki[nZk]", "mizuki"]))
        XCTAssertFalse(IdentityEngine.singerMatches(["周杰伦(feat. 费玉清)"], ["费玉清"]))
        XCTAssertFalse(IdentityEngine.singerMatches(["晴天(现场)"], ["现场"]))
    }

    /// 合法的多歌手署名仍要匹配：一方是另一方的子集（合唱署名 vs 单人署名）算同一演唱者。
    func testSingerMatchesSubsetStillMatches() {
        XCTAssertTrue(IdentityEngine.singerMatches(["周杰伦", "费玉清"], ["费玉清"]))
        XCTAssertTrue(IdentityEngine.singerMatches(["SawanoHiroyuki[nZk]"], ["SawanoHiroyuki[nZk]", "瑞葵"]))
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

    func testClassifyVersionUsesAlbumWhenTitleHasNoVersionMarker() {
        XCTAssertEqual(IdentityEngine.classifyVersion("LilaS",
                                                     album: "SawanoHiroyuki Billboard Live 2023"), .live)
        XCTAssertEqual(IdentityEngine.classifyVersion("LilaS", album: "LilaS"), .studio)
        XCTAssertEqual(IdentityEngine.classifyVersion("晴天 (Live)", album: "叶惠美"), .live,
                       "标题版本词优先于专辑")
        XCTAssertEqual(RecordingRef(title: "LilaS", artists: [],
                                    album: "SawanoHiroyuki Billboard Live 2023").versionClass, .live)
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

    /// T124（M8-26）：同标题 + 同专辑但演唱者不同 = 不同录音（旧版按专辑桥接会让不同歌手的同名歌串音）。
    func testVerdictRejectsDifferentSingersEvenWhenTitleKeyAndAlbumMatch() {
        let a = RecordingRef(title: "晴天", artists: ["周杰伦"], album: "叶惠美")
        let b = RecordingRef(title: "晴天", artists: ["翻唱歌手"], album: "叶惠美")
        XCTAssertEqual(IdentityEngine.verdict(a, b), .different)
        // 两边都有歌手且匹配时，同标题同专辑照常判同一录音
        let c = RecordingRef(title: "晴天", artists: ["周杰伦"], album: "叶惠美")
        XCTAssertEqual(IdentityEngine.verdict(a, c), .same(.exactTitle))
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

    // MARK: - baseTitle（识曲同歌分组用：剥括号 + 版本后缀；保留正常标点空格）

    func testBaseTitleStripsBracketContent() {
        XCTAssertEqual(IdentityEngine.baseTitle("晴天 (Live)"), "晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("晴天（Live）"), "晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("5:20AM(活凤版)"), "5:20AM")
        XCTAssertEqual(IdentityEngine.baseTitle("潮汐 (Natural)"), "潮汐")
        XCTAssertEqual(IdentityEngine.baseTitle("【华语】晴天"), "晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("A（B【C】D）E"), "AE")
        XCTAssertEqual(IdentityEngine.baseTitle("Hello (Live) World"), "Hello World")
        XCTAssertEqual(IdentityEngine.baseTitle("「晴天 (Live)」"), "晴天")
    }

    func testBaseTitleKeepsNormalPunctuationAndSpaces() {
        XCTAssertEqual(IdentityEngine.baseTitle("夜曲 - A35"), "夜曲 - A35")
        XCTAssertEqual(IdentityEngine.baseTitle("5:20AM"), "5:20AM")
        XCTAssertEqual(IdentityEngine.baseTitle("Hello - World"), "Hello - World")
        XCTAssertEqual(IdentityEngine.baseTitle(" 晴天 "), "晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("晴天  晴天"), "晴天 晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("《晴天》"), "《晴天》")
        XCTAssertEqual(IdentityEngine.baseTitle("!!!"), "!!!")
        XCTAssertEqual(IdentityEngine.baseTitle("「晴天」"), "晴天")
    }

    func testBaseTitleIsSafeForEmptyAndBracketOnlyTitles() {
        XCTAssertEqual(IdentityEngine.baseTitle(""), "")
        XCTAssertEqual(IdentityEngine.baseTitle("   "), "")
        XCTAssertEqual(IdentityEngine.baseTitle("（Live）"), "")
        XCTAssertEqual(IdentityEngine.baseTitle("【】"), "")
        XCTAssertEqual(IdentityEngine.baseTitle("（晴天"), "")
        XCTAssertEqual(IdentityEngine.baseTitle("晴天）"), "晴天）")
        XCTAssertEqual(IdentityEngine.baseTitle("-"), "-")
    }

    func testBaseTitleStripsVersionSuffixes() {
        XCTAssertEqual(IdentityEngine.baseTitle("晴天 - Live"), "晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("晴天 - Live 2024"), "晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("晴天 Live"), "晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("晴天Live"), "晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("晴天 Live版"), "晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("晴天 现场版"), "晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("晴天 现场伴奏"), "晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("晴天 翻唱"), "晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("晴天 伴奏"), "晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("晴天 钢琴版"), "晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("晴天 片段"), "晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("晴天 剪辑"), "晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("晴天 加速版"), "晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("晴天 降速"), "晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("晴天 Remix"), "晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("晴天 DJ版"), "晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("晴天 - A35 (Live)"), "晴天 - A35")
        XCTAssertEqual(IdentityEngine.baseTitle("晴天 官方版"), "晴天 官方版")
        // 版本词只在尾部截断：正常词中的 live/cover 不误伤。
        XCTAssertEqual(IdentityEngine.baseTitle("Alive"), "Alive")
        XCTAssertEqual(IdentityEngine.baseTitle("Delivery"), "Delivery")
        XCTAssertEqual(IdentityEngine.baseTitle("Discover"), "Discover")
        XCTAssertEqual(IdentityEngine.baseTitle("Live"), "Live")
        XCTAssertEqual(IdentityEngine.baseTitle("Live 晴天"), "Live 晴天")
        XCTAssertEqual(IdentityEngine.baseTitle("晴天 - "), "晴天")
    }

    func testBaseTitleFeedsIdentityKeyForSameSongGrouping() {
        XCTAssertEqual(IdentityEngine.identityKey(title: IdentityEngine.baseTitle("晴天 (Live)")), "晴天")
        XCTAssertEqual(IdentityEngine.identityKey(title: IdentityEngine.baseTitle("晴天 (Live)")),
                       IdentityEngine.identityKey(title: IdentityEngine.baseTitle("晴天 现场版")))
        XCTAssertEqual(IdentityEngine.identityKey(title: IdentityEngine.baseTitle("5:20AM(活凤版)")), "520am")
        XCTAssertEqual(IdentityEngine.identityKey(title: IdentityEngine.baseTitle("夜曲 - A35")), "夜曲a35")
        XCTAssertEqual(IdentityEngine.identityKey(title: IdentityEngine.baseTitle("夜曲")), "夜曲")
    }
}
