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

    func testAlignmentScalesLineAndWordTimesByDeclaredRatio() throws {
        let document = LyricsDocument(lines: [
            LyricLine(startMs: 10_000, text: "句", words: [
                LyricWord(text: "句", startMs: 10_000, durationMs: 500),
            ]),
        ], source: .kugou, declaredDuration: 200)
        let aligned = LyricsPolicy.aligned(document, audioDuration: 300)
        XCTAssertEqual(aligned.lines.first?.startMs, 15_000,
                       "10s × 1.5 应为 15s，实际 \(aligned.lines.first?.startMs ?? -1)")
        XCTAssertEqual(aligned.lines.first?.words.first?.startMs, 15_000)
        XCTAssertEqual(aligned.lines.first?.words.first?.durationMs, 750,
                       "500ms × 1.5 应为 750ms，实际 \(aligned.lines.first?.words.first?.durationMs ?? -1)")
        let info = try XCTUnwrap(aligned.alignment)
        XCTAssertEqual(info.ratio, 1.5, accuracy: 1e-9)
        XCTAssertEqual(info.sourceDuration, 200)
        XCTAssertEqual(info.audioDuration, 300)
        XCTAssertTrue(info.isApplied)
        XCTAssertEqual(aligned.declaredDuration, 200)
    }

    func testAlignmentIsSkippedWithinFourSecondTolerance() {
        let document = makeDocument(lineCount: 3, declaredDuration: 200)
        let aligned = LyricsPolicy.aligned(document, audioDuration: 202)
        XCTAssertNil(aligned.alignment, "差 2s 在容差内不应换算")
        XCTAssertEqual(aligned.lines.map(\.startMs), document.lines.map(\.startMs))
    }

    func testAlignmentIsSkippedWhenRatioIsOutsideHalfToDouble() {
        let document = makeDocument(lineCount: 3, declaredDuration: 200)
        let tooLong = LyricsPolicy.aligned(document, audioDuration: 500)
        XCTAssertNil(tooLong.alignment, "500/200 = 2.5 超出上限，不应换算")
        XCTAssertEqual(tooLong.lines.map(\.startMs), document.lines.map(\.startMs))
        let tooShort = LyricsPolicy.aligned(document, audioDuration: 50)
        XCTAssertNil(tooShort.alignment, "50/200 = 0.25 低于下限，不应换算")
    }

    func testAlignmentAppliesAtBothRatioBoundaries() throws {
        let document = makeDocument(lineCount: 2, declaredDuration: 200)
        let doubled = LyricsPolicy.aligned(document, audioDuration: 400)
        XCTAssertEqual(try XCTUnwrap(doubled.alignment).ratio, 2.0, accuracy: 1e-9)
        XCTAssertEqual(doubled.lines.map(\.startMs), [0, 2_000])
        let halved = LyricsPolicy.aligned(document, audioDuration: 100)
        XCTAssertEqual(try XCTUnwrap(halved.alignment).ratio, 0.5, accuracy: 1e-9)
        XCTAssertEqual(halved.lines.map(\.startMs), [0, 500])
    }

    func testAlignmentIsSkippedWithoutDeclaredDuration() {
        let document = makeDocument(lineCount: 3, declaredDuration: nil)
        let aligned = LyricsPolicy.aligned(document, audioDuration: 999)
        XCTAssertNil(aligned.alignment, "没有来源声明时长时没有换算依据")
        XCTAssertEqual(aligned.lines.map(\.startMs), document.lines.map(\.startMs))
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
