import XCTest
import Foundation
import JZCore
@testable import JZDomain

/// 规则在引擎接线层的用例（JZCore 纯规则在 JZCoreTests/RecognizeRulesTests；这里测搜索词/官方序/池 mark/证据/不写搜索历史）。
final class RecognizeRulesTests: XCTestCase {
    private typealias Fixture = RecognizeFixture

    private func candidate(_ title: String, artists: [String] = ["周杰伦"], duration: TimeInterval,
                           rank: Int = 0, mark: RecognizeOriginalMark = .unknown) -> RecognizeCandidate {
        Fixture.candidate(title, artists: artists, duration: duration, rank: rank, mark: mark)
    }

    private func track(_ raw: String, _ title: String, artists: [String] = ["周杰伦"],
                       album: String = "叶惠美", duration: TimeInterval) -> DisplayedTrack {
        Fixture.track(raw, title, artists: artists, album: album, duration: duration)
    }

    private func result(_ state: RecognizeState, file: StaticString = #filePath,
                        line: UInt = #line) -> RecognizeResult? {
        guard case .result(let result) = state else {
            XCTFail("应出 result，实际 \(state)", file: file, line: line)
            return nil
        }
        return result
    }

    // MARK: - 官方顺序（第一条有解析结果的候选 = 主结果；不跨候选重排）

    func testMainComesFromFirstCandidateThatResolvesInOfficialOrder() async {
        // c0 时长 200 与搜索结果（265/270）都差 >5s → 不过闸；c1、c2 都能解析 → 取 c1（官方序在前）。
        let c0 = candidate("晴天", duration: 200, rank: 0)
        let c1 = candidate("晴天", duration: 265, rank: 1)
        let c2 = candidate("晴天", duration: 270, rank: 2)
        let trackC1 = track("t1", "晴天", duration: 265)
        let trackC2 = track("t2", "晴天", duration: 270)
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([c0, c1, c2])],
            searchResponses: [
                "晴天 周杰伦": [trackC1, trackC2],
            ])
        await harness.engine.start(seconds: 12)
        let state = await harness.engine.state()
        guard let result = result(state) else { return }
        XCTAssertEqual(result.main, trackC1, "第一条过闸候选为主结果（候选内取 closest）")
        XCTAssertEqual(result.heard, c1, "heard = 产出 main 的候选")
        let recorded = await harness.history.recorded
        XCTAssertEqual(recorded, [trackC1])
    }

    func testMainUsesFirstCandidateEvenWhenLaterCandidateIsCloser() async {
        // c0 269 → 搜索返回 268（差 1）；c1 265 → 搜索返回 265（差 0）；仍取 c0 的结果。
        let c0 = candidate("晴天", duration: 269, rank: 0, mark: .original)
        let c1 = candidate("晴天", duration: 265, rank: 1, mark: .original)
        let trackC0 = track("t268", "晴天", duration: 268)
        let trackC1 = track("t265", "晴天", duration: 265)
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([c0, c1])],
            searchResponses: [
                "晴天 周杰伦": [trackC1, trackC0],
            ])
        await harness.engine.start(seconds: 12)
        let state = await harness.engine.state()
        guard let result = result(state) else { return }
        // 两条候选共用同一个搜索响应：c0 先解析，取自己的 closest（268，差 1）。
        XCTAssertEqual(result.main, trackC0)
        XCTAssertEqual(result.heard, c0)
    }

    // MARK: - 搜索词 / limit / 不写搜索历史（E7）

    func testSearchKeywordsLimitsAndRecordHistoryFalseForCandidateAndBroad() async {
        let heard = candidate("晴天 (Live)", duration: 300, mark: .original)
        let main = track("m1", "晴天", duration: 300)
        let liveFar = track("l330", "晴天 (Live)", artists: ["周杰伦"], duration: 330)
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([heard])],
            searchResponses: [
                "晴天 (Live) 周杰伦": [main],
                "晴天": [main, liveFar],
            ])
        await harness.engine.start(seconds: 12)

        let requests = await harness.search.requests
        let texts = requests.map(\.text)
        XCTAssertEqual(Set(texts), ["晴天 (Live) 周杰伦", "晴天"],
                       "候选解析用 title+artistLine；宽搜用 baseTitle(heard.title)")
        XCTAssertTrue(requests.allSatisfy { !$0.recordHistory }, "E7：识曲所有搜索 recordHistory=false")
        XCTAssertTrue(requests.allSatisfy { $0.scope == .all && $0.page == 1 })
        let limits = Dictionary(uniqueKeysWithValues: requests.map { ($0.text, $0.limit) })
        XCTAssertEqual(limits["晴天 (Live) 周杰伦"] ?? 0, 20)
        XCTAssertEqual(limits["晴天"] ?? 0, 30)

        let state = await harness.engine.state()
        guard let result = result(state) else { return }
        XCTAssertEqual(result.main, main)
        XCTAssertEqual(result.mainBadge, "原唱")
        XCTAssertEqual(result.others.map(\.track), [liveFar])
        XCTAssertEqual(result.others.first?.badge, "版本")
        XCTAssertEqual(result.evidence,
                       "识别依据：酷狗 · 听到《晴天 (Live)》周杰伦 · 时长 300s · 播放《晴天》周杰伦 · 早命中")
    }

    // MARK: - 池：候选解析结果带 mark + 宽搜 unknown

    func testPoolCarriesCandidateMarksIntoOtherVersions() async {
        let heard = candidate("晴天", duration: 269, mark: .original)
        let coverCandidate = candidate("晴天 (Cover)", artists: ["林俊杰"], duration: 238,
                                       rank: 1, mark: .cover)
        let main = track("m269", "晴天", duration: 269)
        let cover = track("c238", "晴天 (Cover)", artists: ["林俊杰"], duration: 238)
        let live = track("l250", "晴天 (Live)", artists: ["周杰伦"], duration: 250)
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([heard, coverCandidate])],
            searchResponses: [
                "晴天 周杰伦": [main],
                "晴天 (Cover) 林俊杰": [cover],
                "晴天": [main, cover, live],
            ])
        await harness.engine.start(seconds: 12)

        let state = await harness.engine.state()
        guard let result = result(state) else { return }
        XCTAssertEqual(result.main, main)
        XCTAssertEqual(result.heard, heard)
        XCTAssertEqual(result.mainBadge, "原唱")
        // 候选 1 的 cover 带 mark=.cover 进池 → 行徽标「翻唱」；宽搜补进来的 live 无 mark → 「版本」。
        XCTAssertEqual(result.others.count, 2)
        let badgeByID = Dictionary(uniqueKeysWithValues: result.others.map { ($0.track.id, $0.badge) })
        XCTAssertEqual(badgeByID[cover.id] ?? nil, "翻唱")
        XCTAssertEqual(badgeByID[live.id] ?? nil, "版本")
        XCTAssertEqual(result.others.map(\.track), [live, cover], "同歌手优先于不同歌手")
        XCTAssertEqual(result.evidence, "识别依据：酷狗 · 听到《晴天》周杰伦 · 时长 269s · 早命中")
    }

    func testBroadResultsWithoutPlatformMarkNeverShowOriginalBadge() async {
        let heard = candidate("晴天", duration: 269, mark: .unknown)
        let main = track("m269", "晴天", duration: 269)
        let live = track("l250", "晴天 (Live)", artists: ["周杰伦"], duration: 250)
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([heard])],
            searchResponses: ["晴天 周杰伦": [main], "晴天": [main, live]])
        await harness.engine.start(seconds: 12)
        let state = await harness.engine.state()
        guard let result = result(state) else { return }
        XCTAssertEqual(result.main, main)
        XCTAssertNil(result.mainBadge, "unknown mark 不得出「原唱」")
        XCTAssertEqual(result.others.map(\.badge), ["版本"])
        XCTAssertFalse(result.others.compactMap(\.badge).contains { $0.contains("原唱") })
    }

    // MARK: - 同歌分组（baseTitle）+ 其他版本

    func testOtherVersionsGroupByBaseTitleAcrossLiveAlbumAndCover() async {
        let heard = candidate("晴天", duration: 269, mark: .original)
        let main = track("m269", "晴天", duration: 269)
        let live = track("l300", "晴天 (Live)", duration: 300)
        let liveAlbum = track("a320", "晴天", album: "演唱会", duration: 320)
        let cover = track("c260", "晴天 (Cover)", artists: ["林俊杰"], duration: 260)
        let clip = track("p60", "晴天 片段", duration: 60)
        let different = track("d200", "稻香", duration: 200)
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([heard])],
            searchResponses: [
                "晴天 周杰伦": [main],
                "晴天": [main, live, liveAlbum, cover, clip, different],
            ])
        await harness.engine.start(seconds: 12)

        let state = await harness.engine.state()
        guard let result = result(state) else { return }
        XCTAssertEqual(result.main, main)
        XCTAssertFalse(result.others.map { $0.track.id }.contains(different.id), "不同歌不进其他版本")
        XCTAssertFalse(result.others.map { $0.track.id }.contains(main.id), "main 不进其他版本")
        let badges = Dictionary(uniqueKeysWithValues: result.others.map { ($0.track.id, $0.badge) })
        XCTAssertEqual(badges[live.id] ?? nil, "版本")
        XCTAssertEqual(badges[liveAlbum.id] ?? nil, "版本")
        XCTAssertEqual(badges[cover.id] ?? nil, "版本")
        XCTAssertEqual(badges[clip.id] ?? nil, "片段")
        XCTAssertEqual(result.others.count, 4)
    }

    // MARK: - 兜底：heard 是平台原唱候选；evidence 标出实际播放条目

    func testFallbackEvidenceNamesHeardCandidateAndPlayedTrack() async {
        let heard = candidate("晴天", duration: 240, mark: .original)
        let fallback = track("f232", "晴天", duration: 232)
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([heard])],
            searchResponses: [
                "晴天 周杰伦": [fallback],
                "晴天": [fallback],
            ])
        await harness.engine.start(seconds: 12)
        let state = await harness.engine.state()
        guard let result = result(state) else { return }
        XCTAssertEqual(result.main, fallback)
        XCTAssertEqual(result.heard, heard)
        XCTAssertEqual(result.evidence,
                       "识别依据：酷狗 · 听到《晴天》周杰伦 · 时长 240s · 播放《晴天》周杰伦 · 早命中")
        let texts = await harness.search.requestTexts()
        XCTAssertEqual(Set(texts), ["晴天 周杰伦", "晴天"])
    }

    // MARK: - 主结果与 heard 不同时（平台原唱候选 vs 搜索结果）的证据

    func testEvidenceShowsPlayedTrackWhenPlatformHeardDiffersFromPlayed() async {
        // 听到的是平台标原唱的 "晴天 (Live)" 300s；解析到 studio "晴天" 300s → 标播放。
        let heard = candidate("晴天 (Live)", duration: 300, mark: .original)
        let studio = track("s300", "晴天", duration: 300)
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([heard])],
            searchResponses: ["晴天 (Live) 周杰伦": [studio], "晴天": [studio]])
        await harness.engine.start(seconds: 12)
        let state = await harness.engine.state()
        guard let result = result(state) else { return }
        XCTAssertEqual(result.main, studio)
        XCTAssertEqual(result.mainBadge, "原唱")
        XCTAssertEqual(result.evidence,
                       "识别依据：酷狗 · 听到《晴天 (Live)》周杰伦 · 时长 300s · 播放《晴天》周杰伦 · 早命中")
    }
}
