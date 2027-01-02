import Foundation
import XCTest
import JZCore
@testable import JZDomain

private actor RescueSearchFake: SearchServing {
    private let outcome: SearchOutcome
    private let delay: Duration?
    private(set) var requests: [SearchRequest] = []

    init(outcome: SearchOutcome, delay: Duration? = nil) {
        self.outcome = outcome
        self.delay = delay
    }

    func requestCount() -> Int { requests.count }
    func firstRequest() -> SearchRequest? { requests.first }

    func search(_ request: SearchRequest) async -> SearchOutcome {
        requests.append(request)
        if let delay {
            do {
                try await Task.sleep(for: delay)
            } catch {
                return SearchOutcome(request: request, songs: [], platformStatus: [],
                                     mergedCount: 0, dedupedCount: 0, hasMore: false,
                                     alternates: [:])
            }
        }
        return SearchOutcome(request: request, songs: outcome.songs,
                             platformStatus: outcome.platformStatus,
                             mergedCount: outcome.mergedCount,
                             dedupedCount: outcome.dedupedCount,
                             hasMore: outcome.hasMore, alternates: outcome.alternates)
    }

    func suggest(_ prefix: String) async -> [Suggestion] { [] }
}

private func rescueTrack(_ raw: String, platform: MusicPlatform,
                         title: String = "花海", artists: [String] = ["周杰伦"],
                         album: String = "魔杰座", duration: TimeInterval = 240) -> DisplayedTrack {
    DisplayedTrack(id: TrackID(platform: platform.rawValue, raw: raw),
                   title: title, artists: artists, album: album,
                   duration: duration, coverURL: nil, platform: platform)
}

private func rescueOutcome(request: SearchRequest, songs: [DisplayedTrack],
                           alternates: [TrackID: [DisplayedTrack]]) -> SearchOutcome {
    SearchOutcome(request: request, songs: songs, platformStatus: [],
                  mergedCount: songs.count, dedupedCount: 0, hasMore: false,
                  alternates: alternates)
}

final class SearchRescueTests: XCTestCase {
    private func makeSeed() -> TrackSeed {
        TrackSeed(platform: .kuwo, platformID: "kw-seed", title: "花海",
                  artists: ["周杰伦"], album: "魔杰座", duration: 240, coverURL: nil)
    }

    func testRescueMergesAlternatesDedupesAndKeepsIdentityGates() async {
        let seed = makeSeed()
        let kuwoKept = rescueTrack("kw-keep", platform: .kuwo)
        let qqFromSongs = rescueTrack("qq-1", platform: .qq, duration: 244)
        let qqDuplicate = rescueTrack("qq-1", platform: .qq, duration: 244)
        let kugouGood = rescueTrack("kg-1", platform: .kugou, duration: 241)
        let neteaseTooLong = rescueTrack("ne-far", platform: .netease, duration: 253)
        let neteaseWrongSinger = rescueTrack("ne-wrong", platform: .netease,
                                            artists: ["别人"], album: "别的专辑")
        let kuwoOther = rescueTrack("kw-2", platform: .kuwo)

        let request = SearchRequest(text: "花海 周杰伦", recordHistory: false)
        let outcome = rescueOutcome(
            request: request,
            songs: [kuwoKept, qqFromSongs],
            alternates: [
                kuwoKept.id: [qqDuplicate, kugouGood, neteaseTooLong,
                              neteaseWrongSinger, kuwoOther],
            ])
        let search = RescueSearchFake(outcome: outcome)
        let rescue = SearchRescue(search: search)

        let targets = await rescue.rescueTargets(for: seed, before: Deadline.after(.seconds(8)))

        XCTAssertEqual(targets.map(\.display.id.key), ["kugou_kg-1", "qq_qq-1"],
                       "songs+alternates 合并、按 TrackID 去重、只留非 seed 平台、过身份+12s 时长闸；时长更接近的排在前面（T47）")
        XCTAssertTrue(targets.allSatisfy { $0.display.platform != seed.platform })
        let first = await search.firstRequest()
        XCTAssertEqual(first?.text, "花海 周杰伦")
        XCTAssertEqual(first?.recordHistory, false, "自动补源不写搜索历史")
    }

    /// T124（M8-26）：同名、共享企划名（SawanoHiroyuki[nZk]）但演唱者不同的候选，不能被跨平台补源当同一录音。
    func testRescueRejectsSameTitleDifferentVocalistSharedProject() async {
        let seed = TrackSeed(platform: .qq, platformID: "qq-avid", title: "Avid",
                             artists: ["SawanoHiroyuki[nZk]", "瑞葵"],
                             album: "Avid / Hands Up to the Sky", duration: 250, coverURL: nil)
        let otherVocal = rescueTrack("ne-other", platform: .netease, title: "Avid",
                                     artists: ["SawanoHiroyuki[nZk]", "たかはしほのか"],
                                     album: "86 -Eighty Six- Original Soundtrack", duration: 251)
        let sameVocal = rescueTrack("ne-same", platform: .netease, title: "Avid",
                                    artists: ["SawanoHiroyuki[nZk]", "瑞葵"],
                                    album: "Avid / Hands Up to the Sky", duration: 250)
        let request = SearchRequest(text: "Avid SawanoHiroyuki[nZk]", recordHistory: false)
        let outcome = rescueOutcome(request: request, songs: [otherVocal, sameVocal], alternates: [:])
        let rescue = SearchRescue(search: RescueSearchFake(outcome: outcome))
        let targets = await rescue.rescueTargets(for: seed, before: Deadline.after(.seconds(8)))
        XCTAssertEqual(targets.map(\.display.id.key), ["netease_ne-same"],
                       "同名共享企划名但演唱者不同的候选必须被身份闸拒绝（T124）")
    }

    /// T124（第二轮）：同一个歌手的日语/英文写法、同一录音，跨平台补源必须接受。
    func testRescueAcceptsSameRecordingAcrossArtistAliases() async {
        let seed = TrackSeed(platform: .qq, platformID: "qq-lilas", title: "LilaS",
                             artists: ["SawanoHiroyuki[nZk]", "たかはしほのか"],
                             album: "LilaS", duration: 245, coverURL: nil)
        let neteaseAlias = rescueTrack("ne-lilas", platform: .netease, title: "LilaS",
                                       artists: ["SawanoHiroyuki[nZk]", "Honoka Takahashi"],
                                       album: "LilaS", duration: 246.3)
        let request = SearchRequest(text: "LilaS SawanoHiroyuki[nZk]", recordHistory: false)
        let outcome = rescueOutcome(request: request, songs: [neteaseAlias], alternates: [:])
        let rescue = SearchRescue(search: RescueSearchFake(outcome: outcome))
        let targets = await rescue.rescueTargets(for: seed, before: Deadline.after(.seconds(8)))
        XCTAssertEqual(targets.map(\.display.id.key), ["netease_ne-lilas"],
                       "同歌手别名 + 同录音要能补源（T124 第二轮）")
    }

    /// T124（第二轮）：同名但现场专辑（歌名没写 Live）不得被 studio 源补源；反向同理。
    func testRescueRejectsLiveAlbumVersionInBothDirections() async {
        let studio = TrackSeed(platform: .qq, platformID: "qq-lilas", title: "LilaS",
                               artists: ["SawanoHiroyuki[nZk]", "たかはしほのか"],
                               album: "LilaS", duration: 245, coverURL: nil)
        let live = rescueTrack("ne-live", platform: .netease, title: "LilaS",
                               artists: ["SawanoHiroyuki[nZk]"],
                               album: "SawanoHiroyuki Billboard Live 2023", duration: 246)
        let request = SearchRequest(text: "LilaS SawanoHiroyuki[nZk]", recordHistory: false)
        let outcome = rescueOutcome(request: request, songs: [live], alternates: [:])
        let rescue = SearchRescue(search: RescueSearchFake(outcome: outcome))
        let fromStudio = await rescue.rescueTargets(for: studio, before: Deadline.after(.seconds(8)))
        XCTAssertTrue(fromStudio.isEmpty, "studio 行不得拿现场专辑当同一条录音")

        let liveSeed = TrackSeed(platform: .netease, platformID: "ne-live", title: "LilaS",
                                 artists: ["SawanoHiroyuki[nZk]"],
                                 album: "SawanoHiroyuki Billboard Live 2023",
                                 duration: 246, coverURL: nil)
        let studioCandidate = rescueTrack("qq-studio", platform: .qq, title: "LilaS",
                                          artists: ["SawanoHiroyuki[nZk]", "たかはしほのか"],
                                          album: "LilaS", duration: 245)
        let reverseOutcome = rescueOutcome(request: request, songs: [studioCandidate],
                                           alternates: [:])
        let reverseRescue = SearchRescue(search: RescueSearchFake(outcome: reverseOutcome))
        let fromLive = await reverseRescue.rescueTargets(for: liveSeed,
                                                         before: Deadline.after(.seconds(8)))
        XCTAssertTrue(fromLive.isEmpty, "live 行不得拿 studio 原曲当同一条录音")
    }

    func testRescuePrefersDurationClosestCandidateOverAccompanimentVariant() async {
        // T47：星晴 259.4s 的补源候选里同时出现 255.36s（伴奏/错版）与 259.4s（原曲）；
        // 两者都能过 12s 补源闸，必须优先时长最接近的 0s 差候选，而不是搜索顺序第一个。
        let seed = TrackSeed(platform: .netease, platformID: "186149", title: "星晴",
                             artists: ["周杰伦"], album: "Jay", duration: 259.4, coverURL: nil)
        let badFirst = rescueTrack("bad", platform: .kuwo, title: "星晴", album: "Jay",
                                   duration: 255.36)
        let exactLater = rescueTrack("exact", platform: .qq, title: "星晴", album: "Jay",
                                     duration: 259.4)
        let request = SearchRequest(text: "星晴 周杰伦", recordHistory: false)
        let outcome = rescueOutcome(request: request, songs: [badFirst, exactLater],
                                    alternates: [:])
        let rescue = SearchRescue(search: RescueSearchFake(outcome: outcome))
        let targets = await rescue.rescueTargets(for: seed, before: Deadline.after(.seconds(8)))
        XCTAssertEqual(targets.map(\.display.id.key), ["qq_exact", "kuwo_bad"],
                       "时长差 0s 的候选必须排在 4.04s 差的伴奏候选前（两者都过 12s 身份闸）")
    }

    func testRescueFindsAlternatesWhenSongsOnlyContainSeedPlatform() async {
        let seed = makeSeed()
        let kuwoKept = rescueTrack("kw-keep", platform: .kuwo)
        let qqHidden = rescueTrack("qq-hidden", platform: .qq, duration: 242)
        let request = SearchRequest(text: "花海 周杰伦", recordHistory: false)
        let outcome = rescueOutcome(request: request, songs: [kuwoKept],
                                    alternates: [kuwoKept.id: [qqHidden]])
        let search = RescueSearchFake(outcome: outcome)
        let rescue = SearchRescue(search: search)

        let targets = await rescue.rescueTargets(for: seed, before: Deadline.after(.seconds(8)))

        XCTAssertEqual(targets.map(\.display.id.key), ["qq_qq-hidden"],
                       "保留行是 seed 平台时，被 SearchMerge 折叠进 alternates 的平台版本仍能补源")
    }

    func testRescueStopsAtDeadlineAndSkipsExpiredSearch() async {
        let seed = makeSeed()
        let request = SearchRequest(text: "花海 周杰伦", recordHistory: false)
        let empty = rescueOutcome(request: request, songs: [], alternates: [:])
        let slow = RescueSearchFake(outcome: empty, delay: .seconds(5))
        let rescue = SearchRescue(search: slow)

        let clock = ContinuousClock()
        let started = clock.now
        let targets = await rescue.rescueTargets(for: seed,
                                                 before: Deadline.after(.milliseconds(200)))
        let elapsed = started.duration(to: clock.now)
        XCTAssertTrue(targets.isEmpty)
        XCTAssertLessThan(elapsed, .seconds(1), "补源搜索受传入 deadline 约束，不等到 5s")
        let calls = await slow.requestCount()
        XCTAssertEqual(calls, 1)

        let expired = Deadline(instant: clock.now.advanced(by: .seconds(-1)))
        let expiredTargets = await rescue.rescueTargets(for: seed, before: expired)
        XCTAssertTrue(expiredTargets.isEmpty)
        let callsAfter = await slow.requestCount()
        XCTAssertEqual(callsAfter, 1, "deadline 已过期时不再发起搜索")
    }
}
