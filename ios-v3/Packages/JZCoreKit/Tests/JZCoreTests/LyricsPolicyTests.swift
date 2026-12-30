import XCTest
@testable import JZCore

final class LyricsPolicyTests: XCTestCase {
    private let song = RecordingRef(title: "晴天", artists: ["周杰伦"], album: "叶惠美",
                                    duration: 200, versionClass: .studio)

    private func makeDocument(lineCount: Int, wordLevel: Bool = false,
                              source: LyricsSourceID = .kugou,
                              declaredDuration: TimeInterval? = nil) -> LyricsDocument {
        let lines = (0..<lineCount).map { index -> LyricLine in
            let start = index * 1_000
            let words = wordLevel
                ? [LyricWord(text: "词", startMs: start, durationMs: 500)]
                : []
            return LyricLine(startMs: start, text: "第\(index)句", words: words)
        }
        return LyricsDocument(lines: lines, source: source,
                              declaredDuration: declaredDuration)
    }

    private func makeCandidate(_ document: LyricsDocument, role: LyricsSourceRole,
                               claimedIdentity: RecordingRef? = nil) -> LyricsCandidate {
        LyricsCandidate(document: document, role: role, claimedIdentity: claimedIdentity)
    }

    func testIdentityGateRejectsLiveLyricsPastedOntoStudioSong() {
        let live = RecordingRef(title: "晴天 (Live)", artists: ["周杰伦"], duration: 200)
        let candidate = makeCandidate(makeDocument(lineCount: 20), role: .nameSearch,
                                      claimedIdentity: live)
        XCTAssertFalse(LyricsPolicy.admit(candidate, song: song),
                       "live 词贴到 studio 歌上必须被双向身份闸拒绝")
    }

    func testIdentityGateAcceptsSameRecording() {
        let claimed = RecordingRef(title: "晴天", artists: ["周杰伦"], duration: 201)
        let candidate = makeCandidate(makeDocument(lineCount: 20), role: .nameSearch,
                                      claimedIdentity: claimed)
        XCTAssertTrue(LyricsPolicy.admit(candidate, song: song))
    }

    func testOfficialSourceMayOmitClaimedIdentity() {
        let candidate = makeCandidate(makeDocument(lineCount: 3, source: .kuwo),
                                      role: .official, claimedIdentity: nil)
        XCTAssertTrue(LyricsPolicy.admit(candidate, song: song),
                      "按平台 id 精确取的官方词允许不自报身份")
    }

    func testNameSearchSourceWithoutIdentityIsRejected() {
        let candidate = makeCandidate(makeDocument(lineCount: 20), role: .nameSearch,
                                      claimedIdentity: nil)
        XCTAssertFalse(LyricsPolicy.admit(candidate, song: song))
    }

    func testIdentityGateRejectsDifferentTitleOrArtist() {
        let otherTitle = RecordingRef(title: "稻香", artists: ["周杰伦"], duration: 200)
        let otherArtist = RecordingRef(title: "晴天", artists: ["林俊杰"], duration: 200)
        XCTAssertFalse(LyricsPolicy.admit(
            makeCandidate(makeDocument(lineCount: 20), role: .nameSearch,
                          claimedIdentity: otherTitle), song: song))
        XCTAssertFalse(LyricsPolicy.admit(
            makeCandidate(makeDocument(lineCount: 20), role: .nameSearch,
                          claimedIdentity: otherArtist), song: song))
    }

    func testDecideWithNoCandidatesReportsNoCandidate() {
        XCTAssertEqual(LyricsPolicy.decide([], song: song, audioDuration: 200),
                       .empty(.noCandidate))
    }

    // MARK: - T94 纯音乐声明

    func testInstrumentalDeclarationFromTitleAlbumAndGenre() {
        XCTAssertTrue(LyricsPolicy.isInstrumental(title: "晴天（纯音乐）"))
        XCTAssertTrue(LyricsPolicy.isInstrumental(title: "晴天 (伴奏)"))
        XCTAssertTrue(LyricsPolicy.isInstrumental(title: "Song (Instrumental)"))
        XCTAssertTrue(LyricsPolicy.isInstrumental(title: "Song (Inst.)"))
        XCTAssertTrue(LyricsPolicy.isInstrumental(title: "Song", album: "钢琴曲精选"))
        XCTAssertTrue(LyricsPolicy.isInstrumental(title: "晴天", genreTags: ["纯音乐"]))
        XCTAssertTrue(LyricsPolicy.isInstrumental(title: "晴天", genreTags: ["Instrumental"]))
        XCTAssertFalse(LyricsPolicy.isInstrumental(title: "吉他手", album: "吉他手"),
                       "裸『吉他/钢琴』是歌名用词，不代表纯音乐")
        XCTAssertFalse(LyricsPolicy.isInstrumental(title: "晴天", genreTags: ["流行", "华语"]))
    }

    func testInstrumentalEmptyCopy() {
        XCTAssertEqual(FailureCopy.lyricsEmpty(.instrumental), "该歌曲为纯音乐，没有歌词")
    }

    func testInstrumentalNoticeDocumentIsNotTreatedAsLyrics() {
        let notice = LyricsDocument(lines: [
            LyricLine(startMs: 0, text: "溺火"),
            LyricLine(startMs: 10_000, text: "编曲：特污兔-Dirtyrabbit 2"),
            LyricLine(startMs: 20_000, text: "钢琴：特污兔-Dirtyrabbit 2"),
            LyricLine(startMs: 30_000, text: "混音/母带：特污兔-Dirtyrabbit 2"),
            LyricLine(startMs: 40_000, text: "封面设计：无敌小蜗"),
            LyricLine(startMs: 50_000, text: "纯音乐，请欣赏"),
        ], source: .qq)
        XCTAssertTrue(LyricsPolicy.isInstrumentalNotice(notice))
        let normal = LyricsDocument(lines: (0..<8).map {
            LyricLine(startMs: $0 * 1_000, text: "第\($0)句歌词")
        }, source: .qq)
        XCTAssertFalse(LyricsPolicy.isInstrumentalNotice(normal))
        let longWithWord = LyricsDocument(lines: (0..<20).map {
            LyricLine(startMs: $0 * 1_000, text: $0 == 3 ? "这句歌词提到纯音乐" : "第\($0)句歌词")
        }, source: .qq)
        XCTAssertFalse(LyricsPolicy.isInstrumentalNotice(longWithWord), "长歌词里偶然出现关键词不误判")
        XCTAssertFalse(LyricsPolicy.isInstrumentalNotice(LyricsDocument(lines: [], source: .qq)))
        let shortNormal = LyricsDocument(lines: (0..<6).map {
            LyricLine(startMs: $0 * 1_000, text: $0 == 2 ? "像纯音乐一样安静" : "第\($0)句歌词")
        }, source: .qq)
        XCTAssertFalse(LyricsPolicy.isInstrumentalNotice(shortNormal), "短歌词里出现『纯音乐』字句不误判")
        XCTAssertTrue(LyricsPolicy.isInstrumentalNotice(LyricsDocument(
            lines: [LyricLine(startMs: 0, text: "纯音乐")], source: .netease)))
    }

    func testDecideRejectedByIdentityWhenEveryCandidateFailsGate() {
        let live = RecordingRef(title: "晴天 (Live)", artists: ["周杰伦"], duration: 200)
        let candidate = makeCandidate(makeDocument(lineCount: 20), role: .nameSearch,
                                      claimedIdentity: live)
        XCTAssertEqual(LyricsPolicy.decide([candidate], song: song, audioDuration: 200),
                       .empty(.rejectedByIdentity))
    }

    func testWordLevelCandidateBeatsLongerLineLevelCandidate() throws {
        let wordLevel = makeCandidate(makeDocument(lineCount: 6, wordLevel: true),
                                      role: .nameSearch, claimedIdentity: song)
        let lineLevel = makeCandidate(makeDocument(lineCount: 40), role: .official,
                                      claimedIdentity: nil)
        let outcome = LyricsPolicy.decide([lineLevel, wordLevel], song: song,
                                          audioDuration: 200)
        let loaded = try XCTUnwrap(outcome.document)
        XCTAssertTrue(loaded.hasWordLevel, "逐字候选应压过行数更多的行级候选")
        XCTAssertEqual(loaded.lines.count, 6, "实际选中 \(loaded.lines.count) 行")
    }

    func testOfficialCandidateBeatsNameSearchAtSameWordLevel() throws {
        let official = makeCandidate(makeDocument(lineCount: 5, source: .kuwo),
                                     role: .official, claimedIdentity: nil)
        let nameSearch = makeCandidate(makeDocument(lineCount: 20), role: .nameSearch,
                                       claimedIdentity: song)
        let outcome = LyricsPolicy.decide([nameSearch, official], song: song,
                                          audioDuration: 200)
        let loaded = try XCTUnwrap(outcome.document)
        XCTAssertEqual(loaded.source, .kuwo, "同档下官方词优先，实际 \(loaded.source)")
    }

    func testOfficialThreeLinesAreEnoughButNameSearchNeedsSix() throws {
        let official = makeCandidate(makeDocument(lineCount: 3, source: .kuwo),
                                     role: .official, claimedIdentity: nil)
        let officialOutcome = LyricsPolicy.decide([official], song: song,
                                                  audioDuration: 200)
        XCTAssertEqual(try XCTUnwrap(officialOutcome.document).lines.count, 3,
                       "官方词 3 行应可用")

        let fiveLines = makeCandidate(makeDocument(lineCount: 5), role: .nameSearch,
                                      claimedIdentity: song)
        XCTAssertEqual(LyricsPolicy.decide([fiveLines], song: song, audioDuration: 200),
                       .empty(.tooFewLines), "名字搜源 5 行应因低于 6 行被拒")

        let sixLines = makeCandidate(makeDocument(lineCount: 6), role: .nameSearch,
                                     claimedIdentity: song)
        XCTAssertEqual(try XCTUnwrap(
            LyricsPolicy.decide([sixLines], song: song, audioDuration: 200).document
        ).lines.count, 6, "名字搜源 6 行应可用")
    }

    func testTooFewLinesWhenOnlyCandidateIsBelowThreshold() {
        let candidate = makeCandidate(makeDocument(lineCount: 2, source: .kuwo),
                                      role: .official, claimedIdentity: nil)
        XCTAssertEqual(LyricsPolicy.decide([candidate], song: song, audioDuration: 200),
                       .empty(.tooFewLines))
    }

    // MARK: - 宁缺勿错：时长不同版本不拉伸；坏词内容质量闸

    private func makeBadCharExpandedDocument(lineCount: Int, text: String = "人去眉南边",
                                             gapMs: Int = 100) -> LyricsDocument {
        let lines = (0..<lineCount).map { index in
            LyricLine(startMs: 1_500 + index * gapMs, text: text)
        }
        return LyricsDocument(lines: lines, source: .local)
    }

    func testBadCharExpandedLocalLyricsAreRejectedByQualityGate() {
        let bad = makeBadCharExpandedDocument(lineCount: 70)
        XCTAssertEqual(LyricsPolicy.qualityIssue(bad), .longRepeatedRun)
        let candidate = makeCandidate(bad, role: .official, claimedIdentity: nil)
        XCTAssertEqual(LyricsPolicy.decide([candidate], song: song, audioDuration: 200),
                       .empty(.rejectedByQuality), "本地坏词不能因 official 身份直接放行")
    }

    func testLongRepeatedTwoTextLyricsAreRejected() {
        let lines = [LyricLine(startMs: 0, text: "空壳 - 周深")]
            + (1..<64).map { index in LyricLine(startMs: index * 700, text: "也是你") }
        let bad = LyricsDocument(lines: lines, source: .local)
        XCTAssertEqual(LyricsPolicy.qualityIssue(bad), .longRepeatedRun)
    }

    func testNormalChorusRepeatsPassQualityGate() throws {
        var lines: [LyricLine] = []
        for loop in 0..<4 {
            for (offset, text) in ["风花雪月有无边", "眉南是眼看人间", "去 同去 忙忙人间"].enumerated() {
                lines.append(LyricLine(startMs: loop * 20_000 + offset * 4_000, text: text))
            }
        }
        let good = LyricsDocument(lines: lines, source: .kugou)
        XCTAssertNil(LyricsPolicy.qualityIssue(good))
        let candidate = makeCandidate(good, role: .official, claimedIdentity: nil)
        XCTAssertNotNil(LyricsPolicy.decide([candidate], song: song, audioDuration: 80).document)
    }

    func testWordLevelLyricsPassQualityGate() {
        let lines = (0..<8).map { index in
            LyricLine(startMs: index * 3_000, text: "第\(index)句", words: [
                LyricWord(text: "第", startMs: index * 3_000, durationMs: 300),
                LyricWord(text: "\(index)", startMs: index * 3_000 + 300, durationMs: 300),
            ])
        }
        let good = LyricsDocument(lines: lines, source: .kugou)
        XCTAssertNil(LyricsPolicy.qualityIssue(good))
    }

    func testGoodNetworkLyricsBeatBadLocalLyrics() throws {
        let badLocal = makeCandidate(makeBadCharExpandedDocument(lineCount: 70),
                                     role: .official, claimedIdentity: nil)
        let goodNetwork = makeCandidate(makeDocument(lineCount: 20, source: .qq),
                                        role: .nameSearch, claimedIdentity: song)
        let outcome = LyricsPolicy.decide([badLocal, goodNetwork], song: song, audioDuration: 200)
        let loaded = try XCTUnwrap(outcome.document)
        XCTAssertEqual(loaded.source, .qq, "本地坏词被质量闸拒后应回退网络好词")
    }

    func testDurationMismatchRejectsCandidateInsteadOfStretching() {
        let document = makeDocument(lineCount: 20, declaredDuration: 200)
        XCTAssertFalse(LyricsPolicy.isDurationCompatible(document, audioDuration: 300),
                       "相差超过同录音容差 = 版本不同，宁缺勿错")
        let candidate = makeCandidate(document, role: .nameSearch, claimedIdentity: song)
        XCTAssertEqual(LyricsPolicy.decide([candidate], song: song, audioDuration: 300),
                       .empty(.rejectedByDuration), "不再按比例拉伸行时间")
        let within = LyricsPolicy.isDurationCompatible(document, audioDuration: 202.5)
        XCTAssertTrue(within, "4s 容差内视为同一录音")
        let outcome = LyricsPolicy.decide([candidate], song: song, audioDuration: 202.5)
        let loaded = outcome.document
        XCTAssertEqual(loaded?.lines.map(\.startMs), document.lines.map(\.startMs),
                       "同版本不拉伸，原样使用词源时间")
        XCTAssertNil(loaded?.alignment)
    }

    func testDurationCompatibilityWithoutDeclaredDuration() {
        let document = makeDocument(lineCount: 20, declaredDuration: nil)
        XCTAssertTrue(LyricsPolicy.isDurationCompatible(document, audioDuration: 999))
        XCTAssertTrue(LyricsPolicy.isTrustworthy(document, audioDuration: 999))
    }

    func testCurrentLineIsNilBeforeTheFirstLine() {
        let lines = [LyricLine(startMs: 0, text: "a"),
                     LyricLine(startMs: 5_000, text: "b")]
        XCTAssertNil(LyricsPolicy.lineIndex(at: -0.001, in: lines))
        XCTAssertEqual(LyricsPolicy.lineIndex(at: 0, in: lines), 0)
    }

    func testCurrentLinePicksTheLastLineStartedAtExactBoundaries() {
        let lines = [LyricLine(startMs: 0, text: "a"),
                     LyricLine(startMs: 5_000, text: "b"),
                     LyricLine(startMs: 10_000, text: "c")]
        XCTAssertEqual(LyricsPolicy.lineIndex(at: 4.999, in: lines), 0)
        XCTAssertEqual(LyricsPolicy.lineIndex(at: 5.0, in: lines), 1)
        XCTAssertEqual(LyricsPolicy.lineIndex(at: 9.999, in: lines), 1)
        XCTAssertEqual(LyricsPolicy.lineIndex(at: 10.0, in: lines), 2)
        XCTAssertEqual(LyricsPolicy.lineIndex(at: 999.0, in: lines), 2)
    }

    func testPositiveOffsetMakesLyricsEarlier() {
        let lines = [LyricLine(startMs: 0, text: "a"),
                     LyricLine(startMs: 5_000, text: "b")]
        XCTAssertEqual(LyricsPolicy.lineIndex(at: 4.5, in: lines), 0)
        XCTAssertEqual(
            LyricsPolicy.lineIndex(at: 4.5, in: lines,
                                   offset: LyricsOffset(milliseconds: 1_000)),
            1, "正偏移应显示更靠后的行")
    }

    func testNegativeOffsetMakesLyricsLater() {
        let lines = [LyricLine(startMs: 0, text: "a"),
                     LyricLine(startMs: 5_000, text: "b")]
        XCTAssertEqual(LyricsPolicy.lineIndex(at: 5.1, in: lines), 1)
        XCTAssertEqual(
            LyricsPolicy.lineIndex(at: 5.1, in: lines,
                                   offset: LyricsOffset(milliseconds: -1_000)),
            0, "负偏移应显示更靠前的行")
    }

    func testCurrentLineReturnsNilForEmptyLines() {
        XCTAssertNil(LyricsPolicy.lineIndex(at: 10, in: []))
    }

    func testLineProgressStaysInsideZeroToOne() {
        let line = LyricLine(startMs: 5_000, text: "ab", words: [
            LyricWord(text: "a", startMs: 5_000, durationMs: 500),
            LyricWord(text: "b", startMs: 6_000, durationMs: 500),
        ])
        XCTAssertEqual(LyricsPolicy.lineProgress(at: 4.0, line: line), 0)
        XCTAssertEqual(LyricsPolicy.lineProgress(at: 5.75, line: line), 0.5, accuracy: 1e-9)
        XCTAssertEqual(LyricsPolicy.lineProgress(at: 7.0, line: line), 1)
        XCTAssertEqual(
            LyricsPolicy.lineProgress(at: 5.75, line: line,
                                      offset: LyricsOffset(milliseconds: 250)),
            2.0 / 3.0, accuracy: 1e-9)
    }

    func testLineProgressIsZeroWithoutWordLevelData() {
        let line = LyricLine(startMs: 5_000, text: "整行")
        XCTAssertEqual(LyricsPolicy.lineProgress(at: 7.0, line: line), 0)
    }
}
