import XCTest
import Foundation
@testable import JZCore

/// 识曲规则（M7-S1）：官方顺序 + 身份/版本/歌手/时长闸、原唱兜底、其他版本、标签证据、识别依据、文案与策略。
final class RecognizeRulesTests: XCTestCase {
    // MARK: - 构造

    private func cand(_ title: String, artists: [String] = ["周杰伦"], album: String = "",
                      duration: TimeInterval = 269, channel: RecognizeChannel = .kugou,
                      rank: Int = 0,
                      mark: RecognizeOriginalMark = .unknown) -> RecognizeCandidate {
        RecognizeCandidate(title: title, artists: artists, album: album, duration: duration,
                           channel: channel, rank: rank, originalMark: mark)
    }

    private func song(_ raw: String, _ title: String, artists: [String] = ["周杰伦"],
                      album: String = "", duration: TimeInterval = 269,
                      platform: MusicPlatform = .qq) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: platform.rawValue, raw: raw), title: title,
                       artists: artists, album: album, duration: duration,
                       coverURL: nil, platform: platform)
    }

    // MARK: - orderedCandidates（官方顺序；不重排/不打分）

    func testOrderedCandidatesKeepsKugouOfficialOrderWhenNonEmpty() {
        let kugou = [
            cand("B歌", rank: 0),
            cand("A歌", rank: 1),
            cand("C歌", rank: 2),
        ]
        let netease = [cand("网易歌", channel: .netease, rank: 0)]
        let ordered = RecognizeRules.orderedCandidates(kugou: kugou, netease: netease)
        XCTAssertEqual(ordered.map(\.title), ["B歌", "A歌", "C歌"])
        XCTAssertEqual(ordered, kugou)
    }

    func testOrderedCandidatesFallsBackToNeteaseWhenKugouEmpty() {
        let netease = [
            cand("网易B", channel: .netease, rank: 0),
            cand("网易A", channel: .netease, rank: 1),
        ]
        let ordered = RecognizeRules.orderedCandidates(kugou: [], netease: netease)
        XCTAssertEqual(ordered, netease)
    }

    func testOrderedCandidatesBothEmpty() {
        XCTAssertTrue(RecognizeRules.orderedCandidates(kugou: [], netease: []).isEmpty)
    }

    func testOrderedCandidatesIgnoresBlankTitlesWithoutReordering() {
        let kugouBlank = [cand("   ", rank: 0), cand("晴天", rank: 1)]
        XCTAssertEqual(RecognizeRules.orderedCandidates(kugou: kugouBlank, netease: []).map(\.title),
                       ["晴天"])
        let netease = [cand("网易歌", channel: .netease, rank: 0)]
        XCTAssertEqual(RecognizeRules.orderedCandidates(kugou: [cand("", rank: 0)], netease: netease)
            .map(\.title), ["网易歌"])
        XCTAssertTrue(RecognizeRules.orderedCandidates(
            kugou: [], netease: [cand("  ", channel: .netease, rank: 0)]).isEmpty)
    }

    func testOrderedCandidatesDoesNotDeduplicateOrReorder() {
        let kugou = [
            cand("晴天", rank: 0),
            cand("晴天", rank: 1),
            cand("晴天 (Live)", rank: 2),
        ]
        let ordered = RecognizeRules.orderedCandidates(kugou: kugou, netease: [])
        XCTAssertEqual(ordered.count, 3)
        XCTAssertEqual(ordered.map(\.rank), [0, 1, 2])
    }

    // MARK: - resolve：身份/版本/歌手/时长闸

    func testResolveExactMatchPasses() {
        let candidate = cand("晴天", duration: 269)
        let target = song("t1", "晴天", duration: 269)
        XCTAssertEqual(RecognizeRules.resolve(candidate: candidate, songs: [target]), target)
    }

    func testResolveRejectsSameTitleDifferentSinger() {
        let candidate = cand("晴天", artists: ["周杰伦"], album: "叶惠美", duration: 269)
        let other = song("t1", "晴天", artists: ["林俊杰"], album: "叶惠美", duration: 269)
        XCTAssertNil(RecognizeRules.resolve(candidate: candidate, songs: [other]))
    }

    func testResolveRejectsWhenEitherSingerSideIsEmpty() {
        // 候选有歌手、结果无歌手 → 拒。
        let candidate = cand("晴天", artists: ["周杰伦"], duration: 269)
        let anonymousSong = song("t1", "晴天", artists: [], duration: 269)
        XCTAssertNil(RecognizeRules.resolve(candidate: candidate, songs: [anonymousSong]))

        // 候选无歌手、结果有歌手 → 也拒（任一侧空即不自动播；比旧更严，FR-REC-005）。
        let anonymousCandidate = cand("晴天", artists: [], duration: 200)
        let namedSong = song("t2", "晴天", artists: ["某人"], duration: 200)
        XCTAssertNil(RecognizeRules.resolve(candidate: anonymousCandidate, songs: [namedSong]))
        XCTAssertNil(RecognizeRules.resolve(candidate: anonymousCandidate, songs: [anonymousSong]))
    }

    func testResolveRejectsLiveCoverInstrumentalRemixAndClipResults() {
        let candidate = cand("晴天", duration: 269)
        let rejected = [
            song("t1", "晴天 (Live)", duration: 269),
            song("t2", "晴天 (Cover)", duration: 269),
            song("t3", "晴天 伴奏", duration: 269),
            song("t4", "晴天 (DJ版)", duration: 269),
            song("t5", "晴天 片段", duration: 269),
            song("t6", "晴天 (Remix)", duration: 269),
        ]
        XCTAssertNil(RecognizeRules.resolve(candidate: candidate, songs: rejected))
        let studio = song("t7", "晴天", duration: 269)
        XCTAssertEqual(RecognizeRules.resolve(candidate: candidate, songs: rejected + [studio]), studio)
    }

    func testResolveAllowsStudioResultWhenHeardCandidateIsLive() {
        let candidate = cand("晴天 (Live)", duration: 300)
        XCTAssertEqual(candidate.recordingRef.versionClass, .live)
        let studio = song("t1", "晴天", duration: 300)
        XCTAssertEqual(RecognizeRules.resolve(candidate: candidate, songs: [studio]), studio)
    }

    func testResolveDurationGateBoundaryAtFiveSeconds() {
        let candidate = cand("晴天", duration: 269)
        XCTAssertEqual(RecognizeRules.resolve(candidate: candidate,
                                              songs: [song("t1", "晴天", duration: 274)]),
                       song("t1", "晴天", duration: 274))
        XCTAssertNil(RecognizeRules.resolve(candidate: candidate,
                                           songs: [song("t1", "晴天", duration: 274.1)]))
        XCTAssertEqual(RecognizeRules.resolve(candidate: candidate,
                                              songs: [song("t1", "晴天", duration: 264)]),
                       song("t1", "晴天", duration: 264))
        XCTAssertNil(RecognizeRules.resolve(candidate: candidate,
                                           songs: [song("t1", "晴天", duration: 263.9)]))
    }

    func testResolveUnknownCandidateDurationIsAlwaysRejected() {
        // 宁缺毋滥：候选时长未知 → 直接 nil（不接 studio/exact 也不行）。
        let candidate = cand("晴天", duration: 0)
        let studio = song("t1", "晴天", duration: 200)
        XCTAssertNil(RecognizeRules.resolve(candidate: candidate, songs: [studio]))
        for title in ["晴天 (Live)", "晴天 现场版", "晴天 伴奏", "晴天 (Cover)", "晴天 片段"] {
            XCTAssertNil(RecognizeRules.resolve(candidate: candidate,
                                                songs: [song("t", title, duration: 200)]),
                         "未知时长候选不应接 \(title)")
        }
        let unknownLength = song("t2", "晴天", duration: 0)
        XCTAssertNil(RecognizeRules.resolve(candidate: candidate, songs: [unknownLength]))
    }

    func testResolveRejectsClipCandidateAndClipResult() {
        // 听到的是片段候选（标题带片段 / 不足 90s）→ 不当主结果。
        let clipCandidate = cand("晴天 (片段)", duration: 240)
        XCTAssertNil(RecognizeRules.resolve(candidate: clipCandidate,
                                            songs: [song("t1", "晴天", duration: 240)]))
        let shortCandidate = cand("晴天", duration: 80)
        XCTAssertNil(RecognizeRules.resolve(candidate: shortCandidate,
                                            songs: [song("t2", "晴天", duration: 80)]))

        // 结果是片段版本 / 不足 90s → 不接。
        let studioCandidate = cand("晴天", duration: 240)
        XCTAssertNil(RecognizeRules.resolve(candidate: studioCandidate,
                                            songs: [song("t3", "晴天 (片段)", duration: 240)]))
        XCTAssertNil(RecognizeRules.resolve(candidate: studioCandidate,
                                            songs: [song("t4", "晴天", duration: 80)]))
        let studio = song("t5", "晴天", duration: 240)
        XCTAssertEqual(RecognizeRules.resolve(candidate: studioCandidate,
                                              songs: [song("t6", "晴天 (片段)", duration: 240), studio]),
                       studio)
    }

    func testResolveAllowsCoverCandidateToResolveCoverResultAndBadgesCover() {
        let coverCandidate = cand("晴天 (Cover)", artists: ["翻唱者"], duration: 238, mark: .cover)
        let coverSong = song("t1", "晴天 (Cover)", artists: ["翻唱者"], duration: 238)
        let resolved = RecognizeRules.resolve(candidate: coverCandidate, songs: [coverSong])
        XCTAssertEqual(resolved, coverSong)
        XCTAssertEqual(RecognizeRules.mainBadge(heard: coverCandidate, main: resolved), "翻唱")
    }

    func testResolveKnownCandidateDurationAcceptsUnknownSongDuration() {
        let candidate = cand("晴天", duration: 269)
        let unknownLength = song("t1", "晴天", duration: 0)
        XCTAssertEqual(RecognizeRules.resolve(candidate: candidate, songs: [unknownLength]),
                       unknownLength)
    }

    func testResolvePicksClosestDuration() {
        let candidate = cand("晴天", duration: 269)
        let far = song("t1", "晴天", duration: 300)
        let closest = song("t2", "晴天", duration: 268)
        let mid = song("t3", "晴天", duration: 273)
        XCTAssertEqual(RecognizeRules.resolve(candidate: candidate, songs: [far, closest, mid]),
                       closest)
    }

    func testResolveTiePrefersStudioThenInputOrder() {
        // 听过 live → studio 与 live 都允许；并列时 studio 优先。
        let liveHeard = cand("晴天 (Live)", duration: 200)
        let liveSong = song("t1", "晴天 (Live)", duration: 197)
        let studioSong = song("t2", "晴天", duration: 203)
        XCTAssertEqual(RecognizeRules.resolve(candidate: liveHeard,
                                              songs: [liveSong, studioSong]),
                       studioSong)

        // 都是 studio 并列 → 输入顺序稳定（先到先得）。
        let studioHeard = cand("晴天", duration: 200)
        let firstStudio = song("t1", "晴天", duration: 203)
        let secondStudio = song("t2", "晴天", duration: 197)
        XCTAssertEqual(RecognizeRules.resolve(candidate: studioHeard,
                                              songs: [firstStudio, secondStudio]),
                       firstStudio)

        // 都不是 studio 并列 → 输入顺序稳定。
        let liveFirst = song("t3", "晴天 (Live)", duration: 203)
        let liveSecond = song("t4", "晴天 现场版", duration: 197)
        XCTAssertEqual(RecognizeRules.resolve(candidate: liveHeard,
                                              songs: [liveFirst, liveSecond]),
                       liveFirst)
    }

    func testResolveEmptySongsAndBlankTitlesReturnNil() {
        let candidate = cand("晴天", duration: 269)
        XCTAssertNil(RecognizeRules.resolve(candidate: candidate, songs: []))
        XCTAssertNil(RecognizeRules.resolve(candidate: candidate,
                                           songs: [song("t1", "", duration: 269)]))
    }

    // MARK: - fallbackOriginal（平台标原唱兜底）

    func testFallbackOriginalPicksPlatformMarkedOriginalSameSongNonClip() {
        let candidate = cand("晴天", duration: 269, mark: .original)
        let track = song("t1", "晴天", album: "叶惠美", duration: 232)
        let picked = RecognizeRules.fallbackOriginal(candidates: [candidate],
                                                     resolved: [track.id: track])
        XCTAssertEqual(picked?.candidate, candidate)
        XCTAssertEqual(picked?.track, track)
    }

    func testFallbackOriginalOnlyAcceptsPlatformMarkedOriginal() {
        let track = song("t1", "晴天", duration: 232)
        for mark in [RecognizeOriginalMark.unknown, .cover, .variant] {
            let candidate = cand("晴天", duration: 269, mark: mark)
            XCTAssertNil(RecognizeRules.fallbackOriginal(candidates: [candidate],
                                                         resolved: [track.id: track]),
                         "mark=\(mark) 不应被兜底")
        }
    }

    func testFallbackOriginalIgnoresClipByAbsoluteDurationAndAcceptsUnknownDuration() {
        let candidate = cand("晴天", duration: 269, mark: .original)
        let tooShort = song("t1", "晴天", duration: 60)
        XCTAssertNil(RecognizeRules.fallbackOriginal(candidates: [candidate],
                                                     resolved: [tooShort.id: tooShort]))
        let justUnder = song("t2", "晴天", duration: 89.9)
        XCTAssertNil(RecognizeRules.fallbackOriginal(candidates: [candidate],
                                                     resolved: [justUnder.id: justUnder]))
        let atBoundary = song("t3", "晴天", duration: 90)
        XCTAssertEqual(RecognizeRules.fallbackOriginal(candidates: [candidate],
                                                       resolved: [atBoundary.id: atBoundary])?.track,
                       atBoundary)
        let unknownLength = song("t4", "晴天", duration: 0)
        XCTAssertEqual(RecognizeRules.fallbackOriginal(candidates: [candidate],
                                                       resolved: [unknownLength.id: unknownLength])?.track,
                       unknownLength)
    }

    func testFallbackOriginalPrefersNonLiveTrack() {
        let candidate = cand("晴天", duration: 269, mark: .original)
        let live = song("t1", "晴天 (Live)", duration: 300)
        let studio = song("t2", "晴天", duration: 250)
        let picked = RecognizeRules.fallbackOriginal(candidates: [candidate],
                                                     resolved: [live.id: live, studio.id: studio])
        XCTAssertEqual(picked?.track, studio)
    }

    func testFallbackOriginalPrefersLongerCandidateThenOfficialOrder() {
        let liveTrack = song("t1", "晴天 (Live)", duration: 300)
        let studioTrack = song("t2", "晴天", duration: 250)
        let pool = [liveTrack.id: liveTrack, studioTrack.id: studioTrack]

        let shorter = cand("晴天", duration: 200, rank: 0, mark: .original)
        let longer = cand("晴天", duration: 240, rank: 1, mark: .original)
        let pickedLonger = RecognizeRules.fallbackOriginal(candidates: [shorter, longer],
                                                           resolved: pool)
        XCTAssertEqual(pickedLonger?.candidate, longer)
        XCTAssertEqual(pickedLonger?.track, studioTrack)

        // 时长相同 → 官方序（输入顺序）稳定。
        let first = cand("晴天", duration: 240, rank: 0, mark: .original)
        let second = cand("晴天", duration: 240, rank: 1, mark: .original)
        XCTAssertEqual(RecognizeRules.fallbackOriginal(candidates: [first, second],
                                                       resolved: pool)?.candidate, first)
    }

    func testFallbackOriginalEnforcesSingerGate() {
        // 同名不同歌手 → 不兜底（FR-REC-005：不自动播同名不同歌手）。
        let candidate = cand("晴天", artists: ["周杰伦"], duration: 269, mark: .original)
        let otherSinger = song("t1", "晴天", artists: ["林俊杰"], duration: 232)
        XCTAssertNil(RecognizeRules.fallbackOriginal(candidates: [candidate],
                                                     resolved: [otherSinger.id: otherSinger]))
        // 结果无歌手 → 不兜底。
        let noSinger = song("t2", "晴天", artists: [], duration: 232)
        XCTAssertNil(RecognizeRules.fallbackOriginal(candidates: [candidate],
                                                     resolved: [noSinger.id: noSinger]))
        // 候选无歌手 → 也不兜底（任一侧空即不自动播）。
        let anonymousCandidate = cand("晴天", artists: [], duration: 269, mark: .original)
        XCTAssertNil(RecognizeRules.fallbackOriginal(candidates: [anonymousCandidate],
                                                     resolved: [otherSinger.id: otherSinger]))
    }

    func testFallbackOriginalIgnoresClipTitleEvenWhenDurationIsAboveAbsoluteThreshold() {
        let candidate = cand("晴天", duration: 269, mark: .original)
        let clipTitled = song("t1", "晴天 (片段)", duration: 240)
        XCTAssertNil(RecognizeRules.fallbackOriginal(candidates: [candidate],
                                                     resolved: [clipTitled.id: clipTitled]))
    }

    func testFallbackOriginalNeverPicksCoverOrInstrumentalAsOriginal() {
        let candidate = cand("晴天", duration: 269, mark: .original)
        let cover = song("t1", "晴天 (Cover)", duration: 250)
        let inst = song("t2", "晴天 伴奏", duration: 250)
        let remix = song("t3", "晴天 (DJ版)", duration: 250)
        XCTAssertNil(RecognizeRules.fallbackOriginal(
            candidates: [candidate],
            resolved: [cover.id: cover, inst.id: inst, remix.id: remix]))
        // live（原唱现场）允许但降权：没有 studio 时只剩 live → 兜底 live，徽标 原唱(Live)。
        let live = song("t4", "晴天 (Live)", duration: 250)
        let pickedLive = RecognizeRules.fallbackOriginal(
            candidates: [candidate],
            resolved: [live.id: live, cover.id: cover])
        XCTAssertEqual(pickedLive?.track, live)
        XCTAssertEqual(RecognizeRules.mainBadge(heard: candidate, main: live), "原唱(Live)")
    }

    func testFallbackOriginalPicksStudioOverClipTitledTrack() {
        let candidate = cand("晴天 (片段)", duration: 108, mark: .original)
        let clipTitled = song("t1", "晴天 (片段)", duration: 108)
        let studio = song("t2", "晴天", duration: 240)
        let picked = RecognizeRules.fallbackOriginal(
            candidates: [candidate],
            resolved: [clipTitled.id: clipTitled, studio.id: studio])
        XCTAssertEqual(picked?.track, studio)
        XCTAssertEqual(RecognizeRules.mainBadge(heard: candidate, main: picked?.track), "原唱")
    }

    func testFallbackOriginalSameSongUsesBaseTitle() {
        let candidate = cand("晴天 (Live)", duration: 269, mark: .original)
        let studio = song("t1", "晴天", duration: 250)
        XCTAssertEqual(RecognizeRules.fallbackOriginal(candidates: [candidate],
                                                       resolved: [studio.id: studio])?.track,
                       studio)
        let different = song("t2", "稻香", duration: 250)
        XCTAssertNil(RecognizeRules.fallbackOriginal(candidates: [candidate],
                                                     resolved: [different.id: different]))
    }

    func testFallbackOriginalEmptyPoolOrNonOriginalCandidateIsNil() {
        XCTAssertNil(RecognizeRules.fallbackOriginal(candidates: [cand("晴天", mark: .original)],
                                                     resolved: [:]))
        let track = song("t1", "晴天", duration: 232)
        XCTAssertNil(RecognizeRules.fallbackOriginal(candidates: [],
                                                     resolved: [track.id: track]))
    }

    // MARK: - otherVersions（同歌不同版本；排除 main；去重；排序；上限 10）

    func testOtherVersionsKeepsSameSongExcludesMainAndDedupes() {
        let heard = cand("晴天", duration: 269)
        let main = song("main", "晴天", duration: 269)
        let sameAsMain = song("same", "晴天", duration: 271)
        let live = song("live", "晴天 (Live)", duration: 300)
        let liveDup = song("live2", "晴天 (Live)", duration: 301)
        let cover = song("cover", "晴天 (Cover)", artists: ["林俊杰"], duration: 250)
        let differentSong = song("other", "稻香", duration: 200)

        let rows = RecognizeRules.otherVersions(
            heard: heard,
            main: main,
            pool: [
                (track: main, mark: .original),
                (track: sameAsMain, mark: .unknown),
                (track: live, mark: .unknown),
                (track: liveDup, mark: .unknown),
                (track: cover, mark: .cover),
                (track: differentSong, mark: .unknown),
            ])
        XCTAssertEqual(rows.count, 2)
        // 同歌手（live 是周杰伦）优先于不同歌手（cover 是林俊杰）。
        XCTAssertEqual(rows.map(\.track.id), [live.id, cover.id])
        XCTAssertEqual(rows[0].track, live)
        XCTAssertEqual(rows[1].track, cover)
    }

    func testOtherVersionsExcludesMainRecordingInBothDirections() {
        let heard = cand("晴天", duration: 269)
        let main = song("main", "晴天", duration: 269)
        let within = song("within", "晴天", duration: 273)   // 差 4s = sameRecording
        let beyond = song("beyond", "晴天", duration: 274)   // 差 5s > 4s
        let rows = RecognizeRules.otherVersions(
            heard: heard, main: main,
            pool: [
                (track: main, mark: .original),
                (track: within, mark: .unknown),
                (track: beyond, mark: .unknown),
            ])
        XCTAssertEqual(rows.map(\.track.id), [beyond.id])
    }

    func testOtherVersionsDedupeUsesBidirectionalVerdict() {
        let heard = cand("晴天", duration: 269)
        let studio = song("studio", "晴天", duration: 260)
        let liveNear = song("live-near", "晴天 (Live)", duration: 263)
        let liveFar = song("live-far", "晴天 (Live)", duration: 300)
        let rows = RecognizeRules.otherVersions(
            heard: heard, main: nil,
            pool: [
                (track: studio, mark: .unknown),
                (track: liveNear, mark: .unknown),
                (track: liveFar, mark: .unknown),
            ])
        // liveNear 反向判重：live 为源时 studio 候选被允许且差 3s ≤ 4s → 同一录音，去掉。
        XCTAssertEqual(rows.map(\.track.id), [studio.id, liveFar.id])
    }

    func testOtherVersionsSortOrder() {
        let heard = cand("晴天", artists: ["周杰伦"], duration: 269)
        let liveOther = song("p1", "晴天 (Live)", artists: ["林俊杰"], duration: 300)
        let studioOther = song("p2", "晴天", artists: ["林俊杰"], duration: 250)
        let studioOtherSingerLate = song("p3", "晴天", artists: ["周杰伦"], duration: 280)
        let original = song("p4", "晴天", artists: ["周杰伦"], duration: 260)
        let liveSameSinger = song("p5", "晴天 (Live)", artists: ["周杰伦"], duration: 310)
        let studioSameSingerEarly = song("p6", "晴天", artists: ["周杰伦"], duration: 265)
        let rows = RecognizeRules.otherVersions(
            heard: heard, main: nil,
            pool: [
                (track: liveOther, mark: .unknown),
                (track: studioOther, mark: .unknown),
                (track: studioOtherSingerLate, mark: .unknown),
                (track: original, mark: .original),
                (track: liveSameSinger, mark: .unknown),
                (track: studioSameSingerEarly, mark: .unknown),
            ])
        // 平台原唱 → 同歌手 → studio → 时长升序 → 原序稳定。
        XCTAssertEqual(rows.map(\.track.id),
                       [original.id, studioSameSingerEarly.id, studioOtherSingerLate.id,
                        liveSameSinger.id, studioOther.id, liveOther.id])
    }

    func testOtherVersionsStableOrderOnFullTie() {
        let heard = cand("晴天", artists: ["周杰伦"], duration: 269)
        let cover = song("g1", "晴天 (Cover)", artists: ["周杰伦"], duration: 250)
        let inst = song("g2", "晴天 (伴奏)", artists: ["周杰伦"], duration: 250)
        let rows = RecognizeRules.otherVersions(
            heard: heard, main: nil,
            pool: [(track: cover, mark: .unknown), (track: inst, mark: .unknown)])
        XCTAssertEqual(rows.map(\.track.id), [cover.id, inst.id])
        let reversed = RecognizeRules.otherVersions(
            heard: heard, main: nil,
            pool: [(track: inst, mark: .unknown), (track: cover, mark: .unknown)])
        XCTAssertEqual(reversed.map(\.track.id), [inst.id, cover.id])
    }

    func testOtherVersionsCapsAtTen() {
        let heard = cand("晴天", duration: 269)
        let pool = (0..<12).map { index -> (track: DisplayedTrack, mark: RecognizeOriginalMark) in
            let track = song("cap\(index)", "晴天", artists: ["歌手\(index)"],
                             duration: 240 + Double(index))
            return (track: track, mark: .unknown)
        }
        let rows = RecognizeRules.otherVersions(heard: heard, main: nil, pool: pool)
        XCTAssertEqual(rows.count, RecognizePolicies.otherVersionsLimit)
        XCTAssertEqual(rows.map(\.track.duration), (0..<10).map { 240 + Double($0) })
    }

    func testOtherVersionsEmptyWhenHeardHasNoUsableTitle() {
        let heard = cand("（Live）")
        let track = song("t1", "晴天", duration: 250)
        XCTAssertTrue(RecognizeRules.otherVersions(heard: heard, main: nil,
                                                   pool: [(track: track, mark: .unknown)]).isEmpty)
    }

    func testOtherVersionsRowBadgesFromPlatformEvidenceOnly() {
        let heard = cand("晴天", artists: ["周杰伦"], duration: 269)
        let r1 = song("r1", "晴天", artists: ["周杰伦"], duration: 260)
        let r2 = song("r2", "晴天 (Live)", artists: ["周杰伦"], duration: 270)
        let r3 = song("r3", "晴天 (Cover)", artists: ["林俊杰"], duration: 265)
        let r4 = song("r4", "晴天", artists: ["林俊杰"], duration: 250)
        let r5 = song("r5", "晴天 片段", artists: ["周杰伦"], duration: 60)
        let r6 = song("r6", "晴天", artists: ["周杰伦"], duration: 240)
        let r7 = song("r7", "晴天 (Live)", artists: ["林俊杰"], duration: 240)
        let r8 = song("r8", "晴天 (伴奏)", artists: ["周杰伦"], duration: 235)
        let rows = RecognizeRules.otherVersions(
            heard: heard, main: nil,
            pool: [
                (track: r1, mark: .original),
                (track: r2, mark: .original),
                (track: r3, mark: .cover),
                (track: r4, mark: .variant),
                (track: r5, mark: .unknown),
                (track: r6, mark: .unknown),
                (track: r7, mark: .unknown),
                (track: r8, mark: .unknown),
            ])
        let badges = Dictionary(uniqueKeysWithValues: rows.map { ($0.track.id, $0.badge) })
        XCTAssertEqual(badges[r1.id] ?? nil, "原唱")
        XCTAssertEqual(badges[r2.id] ?? nil, "原唱(Live)")
        XCTAssertEqual(badges[r3.id] ?? nil, "翻唱")
        XCTAssertEqual(badges[r4.id] ?? nil, "版本")
        XCTAssertEqual(badges[r5.id] ?? nil, "片段")
        XCTAssertNil(badges[r6.id] ?? nil, "unknown mark + studio 元数据无证据不标")
        XCTAssertEqual(badges[r7.id] ?? nil, "版本")
        XCTAssertEqual(badges[r8.id] ?? nil, "版本")
    }

    func testOtherVersionsClipRelativeToSameSongReference() {
        // 参照：heard 269 与 180 → 无众数桶 → 中位数 224.5；180 < 224.5 - 40 = 184.5 → 片段。
        let heard = cand("晴天", duration: 269)
        let shortOriginal = song("s1", "晴天", duration: 180)
        let rows = RecognizeRules.otherVersions(
            heard: heard, main: nil,
            pool: [(track: shortOriginal, mark: .original)])
        XCTAssertEqual(rows.first?.badge, "片段")
    }

    func testOtherVersionsUnknownMarkWithLongStudioHasNoBadge() {
        let heard = cand("晴天", duration: 269)
        let long = song("s1", "晴天", duration: 269)
        let rows = RecognizeRules.otherVersions(
            heard: heard, main: nil,
            pool: [(track: long, mark: .unknown)])
        XCTAssertEqual(rows.count, 1)
        XCTAssertNil(rows.first?.badge)
    }

    func testOtherVersionsUnknownMarkLiveAlbumIsVariantNotOriginal() {
        let heard = cand("晴天", duration: 269)
        let liveAlbum = song("s1", "晴天", album: "演唱会", duration: 269)
        let rows = RecognizeRules.otherVersions(
            heard: heard, main: nil,
            pool: [(track: liveAlbum, mark: .unknown)])
        XCTAssertEqual(rows.first?.badge, "版本")
    }

    // MARK: - referenceDuration（同歌参照：众数桶优先，否则中位数）

    func testReferenceDurationUsesUniqueModeBucket() {
        XCTAssertEqual(RecognizeRules.referenceDuration([269, 268, 300]), 268.5)
        XCTAssertEqual(RecognizeRules.referenceDuration([269, 269, 300]), 269)
    }

    func testReferenceDurationFallsBackToMedianOfLongDurations() {
        XCTAssertEqual(RecognizeRules.referenceDuration([60, 250, 100]), 175)
        XCTAssertNil(RecognizeRules.referenceDuration([]))
        XCTAssertNil(RecognizeRules.referenceDuration([0, -1]))
    }

    // MARK: - mainBadge 与 badge（只认平台证据；unknown 不出原唱）

    func testMainBadgeMatrix() {
        let heardOriginal = cand("晴天", duration: 269, mark: .original)
        let heardUnknown = cand("晴天", duration: 269, mark: .unknown)
        let heardCover = cand("晴天", duration: 269, mark: .cover)
        let heardVariant = cand("晴天", duration: 269, mark: .variant)

        XCTAssertNil(RecognizeRules.mainBadge(heard: heardOriginal, main: nil))
        XCTAssertEqual(RecognizeRules.mainBadge(heard: heardOriginal,
                                                main: song("t1", "晴天", duration: 269)),
                       "原唱")
        XCTAssertEqual(RecognizeRules.mainBadge(heard: heardOriginal,
                                                main: song("t2", "晴天 (Live)", duration: 300)),
                       "原唱(Live)")
        XCTAssertEqual(RecognizeRules.mainBadge(heard: heardOriginal,
                                                main: song("t3", "晴天", duration: 60)),
                       "片段")
        // heard 269s，main 180s：比同歌参照短 49s > 40s → 片段。
        XCTAssertEqual(RecognizeRules.mainBadge(heard: heardOriginal,
                                                main: song("t4", "晴天", duration: 180)),
                       "片段")
        // 240s ≥ 269 - 40 = 229 → 不是片段。
        XCTAssertEqual(RecognizeRules.mainBadge(heard: heardOriginal,
                                                main: song("t5", "晴天", duration: 240)),
                       "原唱")
        XCTAssertNil(RecognizeRules.mainBadge(heard: heardUnknown,
                                              main: song("t6", "晴天", duration: 269)))
        XCTAssertEqual(RecognizeRules.mainBadge(heard: heardUnknown,
                                                main: song("t7", "晴天 (Live)", duration: 269)),
                       "版本")
        XCTAssertEqual(RecognizeRules.mainBadge(heard: heardUnknown,
                                                main: song("t8", "晴天", duration: 60)),
                       "片段")
        XCTAssertEqual(RecognizeRules.mainBadge(heard: heardCover,
                                                main: song("t9", "晴天 (Cover)", duration: 269)),
                       "翻唱")
        XCTAssertEqual(RecognizeRules.mainBadge(heard: heardVariant,
                                                main: song("t10", "晴天", duration: 269)),
                       "版本")
    }

    func testMainBadgeNeverSaysOriginalForUnknownMark() {
        let heard = cand("晴天", duration: 269, mark: .unknown)
        let mains = [
            song("t1", "晴天", duration: 269),
            song("t2", "晴天 (Live)", duration: 300),
            song("t3", "晴天", duration: 60),
            song("t4", "晴天 (Cover)", duration: 260),
        ]
        for main in mains {
            let badge = RecognizeRules.mainBadge(heard: heard, main: main)
            XCTAssertNotEqual(badge, "原唱")
            XCTAssertNotEqual(badge, "原唱(Live)")
        }
    }

    func testBadgeMarksOrderingCoverFragmentLiveThenMark() {
        let studio = song("t1", "晴天", duration: 269)
        XCTAssertEqual(RecognizeRules.badge(mark: .cover, track: song("c", "晴天 片段", duration: 30)),
                       "翻唱")
        XCTAssertEqual(RecognizeRules.badge(mark: .cover, track: studio, originalArtist: "周杰伦"),
                       "翻唱 · 原唱：周杰伦")
        XCTAssertEqual(RecognizeRules.badge(mark: .cover, track: studio, originalArtist: "  "),
                       "翻唱")
        XCTAssertEqual(RecognizeRules.badge(mark: .original, track: song("l", "晴天 (Live)", duration: 269)),
                       "原唱(Live)")
        XCTAssertEqual(RecognizeRules.badge(mark: .variant, track: song("v", "晴天 (Live)", duration: 269)),
                       "原唱(Live)")
        XCTAssertEqual(RecognizeRules.badge(mark: .variant, track: studio), "版本")
        XCTAssertEqual(RecognizeRules.badge(mark: .original, track: studio), "原唱")
        XCTAssertNil(RecognizeRules.badge(mark: .unknown, track: studio))
        XCTAssertEqual(RecognizeRules.badge(mark: .unknown, track: song("c", "晴天 (Cover)", duration: 269)),
                       "版本")
        XCTAssertEqual(RecognizeRules.badge(mark: .unknown, track: song("i", "晴天 伴奏", duration: 269)),
                       "版本")
        XCTAssertEqual(RecognizeRules.badge(mark: .unknown, track: song("d", "晴天", duration: 30)),
                       "片段")
        XCTAssertEqual(RecognizeRules.badge(mark: .original, track: song("z", "晴天", duration: 0)),
                       "原唱")
    }

    func testBadgeLiveFormsFromTitleAlbumMetadata() {
        // Live版 / 专辑 Live 词 / 现场伴奏：live 形态优先于伴奏归类（不用 classifyVersion）。
        let liveVersion = song("t1", "晴天 (Live版)", duration: 269)
        let liveAlbum = song("t2", "晴天", album: "Live", duration: 269)
        let liveWithInst = song("t3", "晴天 现场伴奏", duration: 269)
        XCTAssertEqual(RecognizeRules.form(track: liveVersion), .live)
        XCTAssertEqual(RecognizeRules.form(track: liveAlbum), .live)
        XCTAssertEqual(RecognizeRules.form(track: liveWithInst), .live)
        XCTAssertEqual(RecognizeRules.badge(mark: .original, track: liveVersion), "原唱(Live)")
        XCTAssertEqual(RecognizeRules.badge(mark: .original, track: liveAlbum), "原唱(Live)")
        XCTAssertEqual(RecognizeRules.badge(mark: .original, track: liveWithInst), "原唱(Live)")
        XCTAssertEqual(RecognizeRules.badge(mark: .unknown, track: liveWithInst), "版本")

        // 专辑变体词（合辑/翻唱/cover/伴奏/纯音乐）→ unknown mark 不标原唱，标版本。
        for album in ["情歌合辑", "翻唱合集", "Cover Collection", "伴奏大全", "纯音乐精选"] {
            let track = song("a-\(album)", "晴天", album: album, duration: 269)
            XCTAssertEqual(RecognizeRules.badge(mark: .unknown, track: track), "版本", "album=\(album)")
        }
        let plainAlbum = song("t4", "晴天", album: "叶惠美", duration: 269)
        XCTAssertNil(RecognizeRules.badge(mark: .unknown, track: plainAlbum))
    }

    func testLooksLiveVocabularyAndWordBoundaries() {
        XCTAssertTrue(RecognizeRules.looksLive(title: "晴天 (Live)", album: ""))
        XCTAssertTrue(RecognizeRules.looksLive(title: "晴天 (Live版)", album: ""))
        XCTAssertTrue(RecognizeRules.looksLive(title: "晴天", album: "Live"))
        XCTAssertTrue(RecognizeRules.looksLive(title: "晴天 现场", album: ""))
        XCTAssertTrue(RecognizeRules.looksLive(title: "晴天 现场伴奏", album: ""))
        XCTAssertTrue(RecognizeRules.looksLive(title: "晴天", album: "演唱会"))
        XCTAssertTrue(RecognizeRules.looksLive(title: "晴天", album: "音乐节"))
        XCTAssertTrue(RecognizeRules.looksLive(title: "晴天 第3期", album: ""))
        XCTAssertTrue(RecognizeRules.looksLive(title: "晴天 第十二期", album: ""))
        XCTAssertTrue(RecognizeRules.looksLive(title: "晴天", album: "Unplugged"))
        XCTAssertTrue(RecognizeRules.looksLive(title: "晴天", album: "Concert"))
        XCTAssertFalse(RecognizeRules.looksLive(title: "Alive", album: ""))
        XCTAssertFalse(RecognizeRules.looksLive(title: "Delivery", album: ""))
        XCTAssertFalse(RecognizeRules.looksLive(title: "Discover", album: ""))
        XCTAssertFalse(RecognizeRules.looksLive(title: "Livehouse", album: ""))
        XCTAssertFalse(RecognizeRules.looksLive(title: "晴天", album: "叶惠美"))
        XCTAssertFalse(RecognizeRules.looksLive(title: "", album: ""))
        XCTAssertFalse(RecognizeRules.looksLive(title: "晴天 第期", album: ""))
    }

    func testFormClipLiveStudio() {
        let studio = song("t1", "晴天", duration: 269)
        XCTAssertEqual(RecognizeRules.form(track: studio), .studio)
        XCTAssertEqual(RecognizeRules.form(track: song("t2", "晴天", duration: 89.9)), .clip)
        XCTAssertEqual(RecognizeRules.form(track: song("t3", "晴天", duration: 90)), .studio)
        // 参照 269s：180s < 229s → 片段；240s ≥ 229s → studio。
        XCTAssertEqual(RecognizeRules.form(track: song("t4", "晴天", duration: 180), reference: 269), .clip)
        XCTAssertEqual(RecognizeRules.form(track: song("t5", "晴天", duration: 240), reference: 269), .studio)
        XCTAssertEqual(RecognizeRules.form(track: song("t6", "晴天", duration: 0)), .studio)
        // 片段优先于 live：live 的短片段仍是片段。
        XCTAssertEqual(RecognizeRules.form(track: song("t7", "晴天 (Live)", duration: 60)), .clip)
    }

    // MARK: - evidence（识别依据整行）

    func testEvidenceMinimalSameMain() {
        let heard = cand("晴天", artists: ["周杰伦"], duration: 269)
        let main = song("t1", "晴天", artists: ["周杰伦"], duration: 269)
        let line = RecognizeRules.evidence(heard: heard, main: main, channel: .kugou, earlyHit: false)
        XCTAssertEqual(line, "识别依据：酷狗 · 听到《晴天》周杰伦 · 时长 269s")
    }

    func testEvidenceChannelNames() {
        let heard = cand("晴天", artists: ["周杰伦"], duration: 269, channel: .netease)
        let line = RecognizeRules.evidence(heard: heard, main: nil, channel: .netease, earlyHit: false)
        XCTAssertEqual(line, "识别依据：网易 · 听到《晴天》周杰伦 · 时长 269s")
    }

    func testEvidenceAddsPlaySegmentWhenMainDiffersFromHeard() {
        let heard = cand("晴天", artists: ["周杰伦"], duration: 269)
        let liveMain = song("t1", "晴天 (Live)", artists: ["周杰伦"], duration: 300)
        let liveLine = RecognizeRules.evidence(heard: heard, main: liveMain,
                                               channel: .kugou, earlyHit: false)
        XCTAssertTrue(liveLine.contains(" · 播放《晴天 (Live)》周杰伦"))
        XCTAssertEqual(liveLine, "识别依据：酷狗 · 听到《晴天》周杰伦 · 时长 269s · 播放《晴天 (Live)》周杰伦")

        // 同名同歌手但时长差超过 5s（兜底到更短版本）→ 标出播放条目。
        let shortMain = song("t2", "晴天", artists: ["周杰伦"], duration: 240)
        let shortLine = RecognizeRules.evidence(heard: heard, main: shortMain,
                                                channel: .kugou, earlyHit: false)
        XCTAssertTrue(shortLine.contains(" · 播放《晴天》周杰伦"))
        XCTAssertEqual(shortLine, "识别依据：酷狗 · 听到《晴天》周杰伦 · 时长 269s · 播放《晴天》周杰伦")

        // 同名同歌手且时长差 ≤ 5s → 不重复标播放。
        let nearMain = song("t3", "晴天", artists: ["周杰伦"], duration: 271)
        let nearLine = RecognizeRules.evidence(heard: heard, main: nearMain,
                                               channel: .kugou, earlyHit: false)
        XCTAssertEqual(nearLine, "识别依据：酷狗 · 听到《晴天》周杰伦 · 时长 269s")

        // 不同歌手 → 标出播放。
        let otherSinger = song("t4", "晴天", artists: ["林俊杰"], duration: 269)
        let otherLine = RecognizeRules.evidence(heard: heard, main: otherSinger,
                                                channel: .kugou, earlyHit: false)
        XCTAssertTrue(otherLine.contains(" · 播放《晴天》林俊杰"))
    }

    func testEvidenceMarksEarlyHitAndOmitsMissingParts() {
        let heard = cand("晴天", artists: ["周杰伦"], duration: 269)
        let main = song("t1", "晴天", artists: ["周杰伦"], duration: 269)
        let earlyLine = RecognizeRules.evidence(heard: heard, main: main,
                                                channel: .kugou, earlyHit: true)
        XCTAssertEqual(earlyLine, "识别依据：酷狗 · 听到《晴天》周杰伦 · 269s".replacingOccurrences(of: " · 269s", with: " · 时长 269s") + " · 早命中")

        let anonymous = cand("晴天", artists: [], duration: 0)
        let bare = RecognizeRules.evidence(heard: anonymous, main: nil,
                                           channel: .netease, earlyHit: true)
        XCTAssertEqual(bare, "识别依据：网易 · 听到《晴天》 · 早命中")

        let noArtist = cand("晴天", artists: [], duration: 100)
        let noArtistLine = RecognizeRules.evidence(heard: noArtist, main: nil,
                                                   channel: .kugou, earlyHit: false)
        XCTAssertEqual(noArtistLine, "识别依据：酷狗 · 听到《晴天》 · 时长 100s")

        let fractional = cand("晴天", artists: ["周杰伦"], duration: 269.5)
        let fractionalLine = RecognizeRules.evidence(heard: fractional, main: nil,
                                                     channel: .kugou, earlyHit: false)
        XCTAssertEqual(fractionalLine, "识别依据：酷狗 · 听到《晴天》周杰伦 · 时长 269.5s")
    }

    // MARK: - variantTitle

    func testVariantTitleUsesIdentityVersionClass() {
        XCTAssertFalse(RecognizeRules.variantTitle("晴天"))
        XCTAssertFalse(RecognizeRules.variantTitle(""))
        XCTAssertFalse(RecognizeRules.variantTitle("   "))
        XCTAssertTrue(RecognizeRules.variantTitle("晴天 (Live)"))
        XCTAssertTrue(RecognizeRules.variantTitle("晴天 (Cover)"))
        XCTAssertTrue(RecognizeRules.variantTitle("晴天 片段"))
        XCTAssertTrue(RecognizeRules.variantTitle("晴天 (DJ版)"))
        XCTAssertTrue(RecognizeRules.variantTitle("晴天 伴奏"))
    }

    // MARK: - 策略与文案（RecognizePolicies / RecognizeCopy / FailureCopy）

    func testRecognizePoliciesNormalizeAndConstants() {
        XCTAssertEqual(RecognizePolicies.secondsChoices, [12, 15, 20])
        XCTAssertEqual(RecognizePolicies.defaultSeconds, 12)
        XCTAssertEqual(RecognizePolicies.normalizedSeconds(12), 12)
        XCTAssertEqual(RecognizePolicies.normalizedSeconds(15), 15)
        XCTAssertEqual(RecognizePolicies.normalizedSeconds(20), 20)
        XCTAssertEqual(RecognizePolicies.normalizedSeconds(0), 12)
        XCTAssertEqual(RecognizePolicies.normalizedSeconds(13), 12)
        XCTAssertEqual(RecognizePolicies.normalizedSeconds(-1), 12)
        XCTAssertEqual(RecognizePolicies.normalizedSeconds(99), 12)

        XCTAssertEqual(RecognizePolicies.earlyAskSeconds, 6)
        XCTAssertEqual(RecognizePolicies.durationTolerance, 5)
        XCTAssertEqual(RecognizePolicies.durationTolerance, DurationTolerance.recognizePrimary)
        XCTAssertEqual(RecognizePolicies.candidateLimit, 5)
        XCTAssertEqual(RecognizePolicies.otherVersionsLimit, 10)
        XCTAssertEqual(RecognizePolicies.candidateSearchLimit, 20)
        XCTAssertEqual(RecognizePolicies.titleSearchLimit, 30)
        XCTAssertEqual(RecognizePolicies.sampleRate, 8_000)
        XCTAssertEqual(RecognizePolicies.fingerprintWindowSeconds, 12)
        XCTAssertEqual(RecognizePolicies.minimumCaptureSeconds, 1)
        XCTAssertEqual(RecognizePolicies.minimumCaptureBytes, 16_000)
        XCTAssertEqual(RecognizePolicies.minimumNeteaseCaptureSeconds, 11)
        XCTAssertEqual(RecognizePolicies.minimumNeteaseCaptureBytes, 176_000)
        XCTAssertEqual(RecognizePolicies.silenceWindowSeconds, 0.2, accuracy: 1e-9)
        XCTAssertEqual(RecognizePolicies.silenceEdgeTrimSeconds, 0.5, accuracy: 1e-9)
        XCTAssertEqual(RecognizePolicies.silenceWindowRMSThreshold, 0.010, accuracy: 1e-9)
        XCTAssertEqual(RecognizePolicies.silenceMinimumActiveSeconds, 1, accuracy: 1e-9)
        XCTAssertEqual(RecognizePolicies.silenceCalibrationThresholds, [0.004, 0.010, 0.020])
        XCTAssertEqual(RecognizePolicies.levelGain, 5.5, accuracy: 1e-9)
        XCTAssertEqual(RecognizePolicies.levelSmoothing, 0.45, accuracy: 1e-9)
        XCTAssertEqual(RecognizePolicies.tickSeconds, 1)
        XCTAssertEqual(RecognizePolicies.tickInterval, .seconds(1))
        XCTAssertEqual(RecognizePolicies.fingerprintReadyTimeout, .seconds(6))
        XCTAssertEqual(RecognizePolicies.fingerprintEncodeTimeout, .seconds(15))
        XCTAssertEqual(RecognizePolicies.clipAbsoluteSeconds, 90)
        XCTAssertEqual(RecognizePolicies.clipVsReferenceSeconds, 40)
        XCTAssertEqual(RecognizePolicies.recordingBucketSeconds, 5)
    }

    func testRecognizeCopyLiteralsAndTemplates() {
        XCTAssertEqual(RecognizeCopy.badgeOriginal, "原唱")
        XCTAssertEqual(RecognizeCopy.badgeOriginalLive, "原唱(Live)")
        XCTAssertEqual(RecognizeCopy.badgeCover, "翻唱")
        XCTAssertEqual(RecognizeCopy.badgeClip, "片段")
        XCTAssertEqual(RecognizeCopy.badgeVariant, "版本")
        XCTAssertEqual(RecognizeCopy.badgeCoverWithOriginal("周杰伦"), "翻唱 · 原唱：周杰伦")
        XCTAssertEqual(RecognizeCopy.channelName(.kugou), "酷狗")
        XCTAssertEqual(RecognizeCopy.channelName(.netease), "网易")
        XCTAssertEqual(RecognizeCopy.evidencePrefix, "识别依据：")
        XCTAssertEqual(RecognizeCopy.idleTitle, "点一下麦克风，开始听")
        XCTAssertTrue(RecognizeCopy.idleDetail.contains("手机外放"))
        XCTAssertEqual(RecognizeCopy.listeningTitle, "正在聆听…")
        XCTAssertTrue(RecognizeCopy.listeningDetail(remaining: 5).contains("还能听 5 秒"))
        XCTAssertTrue(RecognizeCopy.listeningDetail(remaining: 5).contains("取消"))
        XCTAssertEqual(RecognizeCopy.resolvingTitle, "正在辨认…")
        XCTAssertEqual(RecognizeCopy.resolvingDetail, "比对曲库中")
        XCTAssertEqual(RecognizeCopy.resultTitle, "听出来了")
        XCTAssertEqual(RecognizeCopy.noPlayableHint, "找不到同一版本，试试其他版本")
        XCTAssertEqual(RecognizeCopy.otherVersionsTitle, "其他版本")
        XCTAssertEqual(RecognizeCopy.otherVersionsCount(3), "3 个")
        XCTAssertEqual(RecognizeCopy.historyTitle, "最近识过")
        XCTAssertEqual(RecognizeCopy.historyEmptyTitle, "第一次用？")
        XCTAssertEqual(RecognizeCopy.historyTips.count, 3)
        XCTAssertEqual(RecognizeCopy.durationMenu(20), "听 20 秒")
        XCTAssertEqual(RecognizeCopy.durationMenu(12), "听 12 秒")
        XCTAssertEqual(RecognizeCopy.playAccessibility, "播放这首歌")
        XCTAssertFalse(RecognizeCopy.startAccessibility.isEmpty)
        XCTAssertFalse(RecognizeCopy.cancelAccessibility.isEmpty)
        XCTAssertEqual(RecognizeCopy.durationText(269), "269s")
        XCTAssertEqual(RecognizeCopy.durationText(269.5), "269.5s")
        XCTAssertEqual(RecognizeCopy.durationText(0), "")
    }

    func testFailureCopyRecognizeEntries() {
        XCTAssertEqual(FailureCopy.recognizeOpenSettings, "去设置")
        XCTAssertEqual(FailureCopy.recognizeNoPermissionTitle, "需要麦克风权限")
        XCTAssertTrue(FailureCopy.recognizeNoPermissionDetail.contains("设置 → JZ 音乐 → 麦克风"))
        XCTAssertEqual(FailureCopy.recognizeNoCaptureTitle, "没采到声音")
        XCTAssertFalse(FailureCopy.recognizeNoCaptureDetail.isEmpty)
        XCTAssertEqual(FailureCopy.recognizeTooQuietTitle, "几乎没听到声音")
        XCTAssertFalse(FailureCopy.recognizeTooQuietDetail.isEmpty)
        XCTAssertEqual(FailureCopy.recognizeNoMatchTitle, "这次没听出来")
        XCTAssertFalse(FailureCopy.recognizeNoMatchDetail.isEmpty)
        XCTAssertEqual(FailureCopy.recognizeChannelFailedTitle, "识别没成功")
        XCTAssertEqual(FailureCopy.recognizeRetryListen, "再听一次")
        XCTAssertEqual(FailureCopy.recognizeRetryAgain, "再试一次")

        let detail = FailureCopy.recognizeChannelFailedDetail("酷狗通道：请求超时，稍后重试")
        XCTAssertTrue(detail.contains("酷狗通道：请求超时，稍后重试"))
        XCTAssertTrue(detail.contains("再试一次"))
        XCTAssertFalse(FailureCopy.recognizeChannelFailedDetail("  ").isEmpty)

        XCTAssertEqual(FailureCopy.recognizeFailureReason(.timeout), "请求超时，稍后重试")
        // K12：识曲通道原因去术语（旧断言「指纹组件缺失/指纹生成失败/指纹超时」已同步）。
        XCTAssertEqual(FailureCopy.recognizeFailureReason(.unknown("recognize-fingerprint-missing")),
                       "识别功能缺失")
        XCTAssertEqual(FailureCopy.recognizeFailureReason(.unknown("recognize-fingerprint-failed")),
                       "识别功能异常")
        XCTAssertEqual(FailureCopy.recognizeFailureReason(.unknown("recognize-fingerprint-timeout")),
                       "识别功能反应太慢")
        XCTAssertEqual(FailureCopy.recognizeChannelFailure("酷狗", .timeout),
                       "酷狗通道：请求超时，稍后重试")
        XCTAssertEqual(FailureCopy.recognizeChannelFailure("网易", .unknown("recognize-fingerprint-missing")),
                       "网易通道：识别功能缺失")
    }
}
