import XCTest
import JZCore
@testable import JZDomain

final class LyricsAdapterParsingTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json",
                                                  subdirectory: "Fixtures/Lyrics"),
                                "缺少夹具 \(name).json")
        return try Data(contentsOf: url)
    }

    private func song(_ title: String, artist: String = "周杰伦",
                      duration: TimeInterval = 269, platform: MusicPlatform = .qq,
                      raw: String = "id-1") -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: platform.rawValue, raw: raw), title: title,
                       artists: [artist], album: "叶惠美", duration: duration,
                       coverURL: nil, platform: platform)
    }

    private func firstDocument(_ result: LyricsFetchResult) -> LyricsDocument? {
        result.candidates.first?.document
    }

    // MARK: - 酷我

    func testKuwoOfficialLyricsParseIntoTimedLines() throws {
        let data = try fixture("kuwo-song")
        let result = KuwoLyricsParser.parse(data, song: song("晴天", platform: .kuwo))
        let document = try XCTUnwrap(firstDocument(result), "酷我应能解析出词")
        XCTAssertGreaterThanOrEqual(document.lines.count, 50,
                                    "实测 59 行，不能少到 \(document.lines.count)")
        XCTAssertTrue(document.lines.first?.text.contains("晴天") == true,
                      "首行应是晴天，实际 \(document.lines.first?.text ?? "nil")")
        XCTAssertEqual(document.source, .kuwo)
        XCTAssertFalse(document.hasWordLevel, "酷我官方只有行级时间")
    }

    func testKuwoEmptyPayloadYieldsNoCandidates() throws {
        let data = try fixture("kuwo")
        let result = KuwoLyricsParser.parse(data, song: song("晴天", platform: .kuwo))
        XCTAssertTrue(result.candidates.isEmpty, "空 data 必须给空候选，不能崩")
    }

    // MARK: - 网易

    func testNeteaseYrcProducesWordLevelLines() throws {
        let data = try fixture("netease")
        let result = NeteaseLyricsParser.parse(data, song: song("晴天", platform: .netease))
        let document = try XCTUnwrap(firstDocument(result), "网易应能解析出词")
        XCTAssertGreaterThanOrEqual(document.lines.count, 20,
                                    "实测 yrc 51 行，实际 \(document.lines.count)")
        XCTAssertTrue(document.hasWordLevel, "有 yrc 就必须是逐字")
        XCTAssertTrue(document.lines.contains { $0.text.contains("五月天") || $0.text.contains("作词") },
                      "样板歌是《温柔》，应含作词行")
    }

    // MARK: - QQ

    func testQQOfficialLyricsParseIntoSixtyLines() throws {
        let data = try fixture("qq")
        let result = QQLyricsParser.parse(data, song: song("晴天", platform: .qq))
        let document = try XCTUnwrap(firstDocument(result), "QQ 应能解析出词")
        XCTAssertGreaterThanOrEqual(document.lines.count, 40,
                                    "实测 63 行，实际 \(document.lines.count)")
        XCTAssertTrue(document.lines.first?.text.contains("晴天") == true)
        XCTAssertFalse(document.hasWordLevel, "QQ 官方只有行级时间")
    }

    // MARK: - LRCLIB

    func testLrclibGetCarriesIdentityAndDeclaredDuration() throws {
        let data = try fixture("lrclib")
        let result = LrclibLyricsParser.parseGet(data, song: song("晴天"))
        let candidate = try XCTUnwrap(result.candidates.first, "LRCLIB 应能解析出词")
        XCTAssertGreaterThanOrEqual(candidate.document.lines.count, 20,
                                    "实测 44 行，实际 \(candidate.document.lines.count)")
        XCTAssertEqual(candidate.claimedIdentity?.title, "晴天")
        XCTAssertEqual(candidate.claimedIdentity?.duration ?? 0, 270, accuracy: 0.5)
        XCTAssertEqual(candidate.document.declaredDuration ?? 0, 270, accuracy: 0.5,
                       "对齐只认 declaredDuration（FR-LYR-010）")
        XCTAssertEqual(candidate.role, .community)
    }

    // MARK: - 酷狗

    func testKugouSearchParsesCandidatesAndPicksTheRightSong() throws {
        let data = try fixture("kugou-search")
        let candidates = KugouLyricsSearchParser.candidates(data)
        XCTAssertGreaterThanOrEqual(candidates.count, 1, "应至少有一个候选")
        let best = KugouLyricsSearchParser.best(candidates, song: song("晴天", duration: 269,
                                                                        platform: .kugou,
                                                                        raw: "hash"))
        XCTAssertEqual(best?.song, "晴天")
        XCTAssertEqual(best?.duration ?? 0, 269.792, accuracy: 0.01, "候选时长是毫秒，要换成秒")
        XCTAssertFalse(best?.accessKey.isEmpty ?? true)
    }

    func testKugouSearchRejectsLiveCandidateForStudioSong() throws {
        let data = try fixture("kugou-search")
        let candidates = KugouLyricsSearchParser.candidates(data)
        let live = song("晴天 (Live)", duration: 249, platform: .kugou, raw: "hash")
        XCTAssertNil(KugouLyricsSearchParser.best(candidates, song: live),
                     "studio 的词不许贴给 Live 版（身份闸双向判）")
    }

    func testKugouKrcDownloadDecodesSixtyLinesWithWordLevel() throws {
        let data = try fixture("kugou-download")
        let candidate = KugouLyricsCandidate(id: "274944371", accessKey: "key",
                                             song: "晴天", singer: "周杰伦",
                                             duration: 269.792)
        let result = KugouLyricsDownloadParser.parse(data, candidate: candidate,
                                                      song: song("晴天", platform: .kugou,
                                                                 raw: "hash"))
        let document = try XCTUnwrap(firstDocument(result), "KRC 应能解出词")
        XCTAssertGreaterThanOrEqual(document.lines.count, 40,
                                    "真 KRC 实测 63 行，实际 \(document.lines.count)")
        XCTAssertTrue(document.hasWordLevel, "KRC 是逐字词")
        XCTAssertTrue(document.lines.contains { $0.text.contains("晴天") })
        XCTAssertEqual(document.declaredDuration ?? 0, 269.792, accuracy: 0.01)
    }

    func testKugouDownloadRejectsCorruptedContent() throws {
        let payload = Data("{\"status\":\"200\",\"content\":\"not-base64!!\"}".utf8)
        let candidate = KugouLyricsCandidate(id: "1", accessKey: "k", song: "晴天",
                                             singer: "周杰伦", duration: 269)
        let result = KugouLyricsDownloadParser.parse(payload, candidate: candidate,
                                                      song: song("晴天", platform: .kugou))
        XCTAssertTrue(result.candidates.isEmpty, "坏内容必须给空候选，不能崩")
    }
}
