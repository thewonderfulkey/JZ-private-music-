import Foundation
import XCTest
@testable import JZCore
@testable import JZDomain

private actor CallRecorder {
    private var entries: [(platform: MusicPlatform, remaining: Duration)] = []

    func record(_ platform: MusicPlatform, remaining: Duration) {
        entries.append((platform, remaining))
    }

    func callCount() -> Int {
        entries.count
    }

    func snapshots() -> [(platform: MusicPlatform, remaining: Duration)] {
        entries
    }
}

private struct StubAdapter: SearchAdapting {
    let platform: MusicPlatform
    var capabilities: PlatformCapabilities { PlatformCapabilities() }
    let candidates: [SearchCandidate]
    let failure: AppFailure?
    let delay: Duration
    let recorder: CallRecorder?

    init(platform: MusicPlatform,
         candidates: [SearchCandidate] = [],
         failure: AppFailure? = nil,
         delay: Duration = .zero,
         recorder: CallRecorder? = nil) {
        self.platform = platform
        self.candidates = candidates
        self.failure = failure
        self.delay = delay
        self.recorder = recorder
    }

    func search(_ request: SearchRequest, before deadline: Deadline) async -> PlatformSearchResult {
        let started = ContinuousClock().now
        await recorder?.record(platform, remaining: deadline.remaining)
        if delay > .zero {
            try? await Task.sleep(for: delay)
        }
        return PlatformSearchResult(platform: platform,
                                    candidates: candidates,
                                    failure: failure,
                                    elapsed: started.duration(to: ContinuousClock().now))
    }
}

private func makeCandidate(_ platform: MusicPlatform,
                           id: String,
                           title: String,
                           artists: [String] = ["周杰伦"],
                           album: String = "叶惠美",
                           duration: TimeInterval = 200,
                           coverURL: String? = nil,
                           rank: Int = 0) -> SearchCandidate {
    SearchCandidate(platform: platform,
                    platformID: id,
                    title: title,
                    artists: artists,
                    album: album,
                    duration: duration,
                    coverURL: coverURL,
                    platformRank: rank)
}

private actor RecordingHistory: SearchHistoryRecording {
    private var recorded: [String] = []

    func recordSearch(_ keyword: String) async {
        recorded.append(keyword)
    }

    func searchHistory() async -> [String] {
        recorded
    }

    func clearSearchHistory() async {
        recorded = []
    }

    func keywords() -> [String] {
        recorded
    }
}

final class SearchEngineTests: XCTestCase {
    func testDefaultBudgetIsEightSecondsAndReachesAdapters() async {
        XCTAssertEqual(TimeBudget.searchAllPlatforms, .seconds(8))

        let recorder = CallRecorder()
        let adapters: [any SearchAdapting] = MusicPlatform.onlineCases.map { platform in
            StubAdapter(platform: platform,
                        candidates: [makeCandidate(platform, id: "one", title: "晴天")],
                        recorder: recorder) as any SearchAdapting
        }
        let engine = SearchEngine(adapters: adapters)
        let outcome = await engine.search(SearchRequest(text: "晴天"))

        XCTAssertEqual(outcome.platformStatus.count, 4)
        for status in outcome.platformStatus {
            XCTAssertEqual(status.resultCount, 1)
            XCTAssertNil(status.failure)
        }
        let snapshots = await recorder.snapshots()
        XCTAssertEqual(snapshots.count, 4)
        for snapshot in snapshots {
            XCTAssertGreaterThan(snapshot.remaining.timeInterval, 7.0)
            XCTAssertLessThan(snapshot.remaining.timeInterval, 8.05)
        }
    }

    func testInjectedBudgetTimesOutSlowPlatformWithoutBlockingSearch() async {
        let slow = StubAdapter(platform: .qq, delay: .seconds(10))
        let others: [any SearchAdapting] = [
            StubAdapter(platform: .netease, candidates: [makeCandidate(.netease, id: "n1", title: "晴天")]),
            StubAdapter(platform: .kuwo, candidates: [makeCandidate(.kuwo, id: "k1", title: "稻香")]),
            StubAdapter(platform: .kugou, candidates: [makeCandidate(.kugou, id: "g1", title: "夜曲")]),
        ]
        let engine = SearchEngine(adapters: [slow as any SearchAdapting] + others,
                                  budget: .milliseconds(300))

        let clock = ContinuousClock()
        let started = clock.now
        let outcome = await engine.search(SearchRequest(text: "晴天"))
        let elapsed = started.duration(to: clock.now)

        XCTAssertLessThan(elapsed, .milliseconds(1500))
        guard let qqStatus = outcome.platformStatus.first(where: { $0.platform == .qq }) else {
            return XCTFail("必须上报 qq 平台状态")
        }
        XCTAssertEqual(qqStatus.failure, AppFailure.timeout)
        XCTAssertNil(qqStatus.resultCount)
        XCTAssertEqual(outcome.songs.count, 3)
    }

    func testOnePlatformOfflineFailureDoesNotDropOtherPlatforms() async {
        let adapters: [any SearchAdapting] = [
            StubAdapter(platform: .qq, candidates: [makeCandidate(.qq, id: "q1", title: "晴天")]),
            StubAdapter(platform: .netease, failure: .offline),
            StubAdapter(platform: .kuwo, candidates: [makeCandidate(.kuwo, id: "k1", title: "稻香")]),
            StubAdapter(platform: .kugou, candidates: [makeCandidate(.kugou, id: "g1", title: "夜曲")]),
        ]
        let engine = SearchEngine(adapters: adapters)
        let outcome = await engine.search(SearchRequest(text: "晴天"))

        XCTAssertEqual(outcome.platformStatus.count, 4)
        XCTAssertEqual(outcome.failedPlatforms.count, 1)
        guard let failed = outcome.failedPlatforms.first else {
            return XCTFail("必须有一个失败平台")
        }
        XCTAssertEqual(failed.platform, .netease)
        XCTAssertEqual(failed.failure, AppFailure.offline)
        XCTAssertNil(failed.resultCount)
        XCTAssertEqual(outcome.songs.count, 3)
        XCTAssertEqual(outcome.songs.filter { $0.platform == .netease }.count, 0)
        for platform in [MusicPlatform.qq, .kuwo, .kugou] {
            XCTAssertEqual(outcome.songs.filter { $0.platform == platform }.count, 1)
            let status = outcome.platformStatus.first { $0.platform == platform }
            XCTAssertEqual(status?.resultCount, 1)
            XCTAssertNil(status?.failure)
        }
    }

    func testOnePlatformTimeoutKeepsOtherPlatformCounts() async {
        let adapters: [any SearchAdapting] = [
            StubAdapter(platform: .qq, failure: .timeout),
            StubAdapter(platform: .netease, candidates: [
                makeCandidate(.netease, id: "n1", title: "晴天"),
                makeCandidate(.netease, id: "n2", title: "稻香"),
            ]),
            StubAdapter(platform: .kuwo, candidates: [
                makeCandidate(.kuwo, id: "k1", title: "夜曲"),
                makeCandidate(.kuwo, id: "k2", title: "七里香"),
            ]),
            StubAdapter(platform: .kugou, candidates: [
                makeCandidate(.kugou, id: "g1", title: "告白气球"),
                makeCandidate(.kugou, id: "g2", title: "简单爱"),
            ]),
        ]
        let engine = SearchEngine(adapters: adapters)
        let outcome = await engine.search(SearchRequest(text: "歌"))

        guard let qqStatus = outcome.platformStatus.first(where: { $0.platform == .qq }) else {
            return XCTFail("必须上报 qq 平台状态")
        }
        XCTAssertEqual(qqStatus.failure, AppFailure.timeout)
        XCTAssertNil(qqStatus.resultCount)
        for platform in [MusicPlatform.netease, .kuwo, .kugou] {
            let status = outcome.platformStatus.first { $0.platform == platform }
            XCTAssertEqual(status?.resultCount, 2)
            XCTAssertNil(status?.failure)
        }
        XCTAssertEqual(outcome.songs.count, 6)
    }

    func testMergeDeduplicatesSameSongAcrossPlatforms() async {
        let adapters: [any SearchAdapting] = [
            StubAdapter(platform: .qq, candidates: [makeCandidate(.qq, id: "q1", title: "晴天")]),
            StubAdapter(platform: .netease, candidates: [makeCandidate(.netease, id: "n1", title: "晴天")]),
        ]
        let engine = SearchEngine(adapters: adapters)
        let outcome = await engine.search(SearchRequest(text: "晴天"))

        XCTAssertEqual(outcome.songs.count, 1)
        XCTAssertEqual(outcome.mergedCount, 2)
        XCTAssertEqual(outcome.dedupedCount, 1)
        guard let kept = outcome.songs.first else {
            return XCTFail("必须保留一条")
        }
        let alternates = outcome.alternates[kept.id] ?? []
        XCTAssertEqual(alternates.count, 1)
        XCTAssertNotEqual(alternates.first?.platform, kept.platform)
    }

    /// T95：同一首歌四平台都有时，保留信息最完整的一条（封面/专辑/时长/歌手），
    /// 其它平台仍进 alternates 供补源与封面回填；组的位置不因替换代表而改变。
    func testMergeKeepsMostCompleteRepresentativeAcrossPlatforms() async {
        let adapters: [any SearchAdapting] = [
            StubAdapter(platform: .qq, candidates: [
                makeCandidate(.qq, id: "q1", title: "晴天", album: "", duration: 0,
                              coverURL: nil, rank: 0),
            ]),
            StubAdapter(platform: .netease, candidates: [
                makeCandidate(.netease, id: "n1", title: "晴天", album: "叶惠美", duration: 269,
                              coverURL: "https://img.example/cover.jpg", rank: 0),
            ]),
        ]
        let engine = SearchEngine(adapters: adapters)
        let outcome = await engine.search(SearchRequest(text: "晴天"))

        XCTAssertEqual(outcome.songs.count, 1, "同一首只保留一条")
        guard let kept = outcome.songs.first else { return XCTFail("必须保留一条") }
        XCTAssertEqual(kept.platform, .netease, "信息更完整的平台行成为代表")
        XCTAssertEqual(kept.album, "叶惠美")
        XCTAssertEqual(kept.duration, 269)
        XCTAssertEqual(kept.coverURL, "https://img.example/cover.jpg")
        let alternates = outcome.alternates[kept.id] ?? []
        XCTAssertEqual(alternates.map(\.platform), [.qq], "原 QQ 行进 alternates 供补源/封面回填")
    }

    func testMergeKeepsBracketedLiveVersionSeparate() async {
        let adapters: [any SearchAdapting] = [
            StubAdapter(platform: .qq, candidates: [makeCandidate(.qq, id: "q1", title: "晴天")]),
            StubAdapter(platform: .netease, candidates: [makeCandidate(.netease, id: "n1", title: "晴天 (Live)")]),
        ]
        let engine = SearchEngine(adapters: adapters)
        let outcome = await engine.search(SearchRequest(text: "晴天"))

        XCTAssertEqual(outcome.songs.count, 2)
        XCTAssertEqual(outcome.mergedCount, 2)
        XCTAssertEqual(outcome.dedupedCount, 0)
        XCTAssertEqual(Set(outcome.songs.map(\.title)), Set(["晴天", "晴天 (Live)"]))
    }

    /// T124（第二轮）：同一个歌手的日语/英文两种写法、同一录音，搜索只保留一条（另一条进 alternates）。
    func testMergeCollapsesSameRecordingAcrossArtistAliases() async {
        let adapters: [any SearchAdapting] = [
            StubAdapter(platform: .qq, candidates: [
                makeCandidate(.qq, id: "q-lilas", title: "LilaS",
                              artists: ["SawanoHiroyuki[nZk]", "たかはしほのか"],
                              album: "LilaS", duration: 245),
            ]),
            StubAdapter(platform: .netease, candidates: [
                makeCandidate(.netease, id: "n-lilas", title: "LilaS",
                              artists: ["SawanoHiroyuki[nZk]", "Honoka Takahashi"],
                              album: "LilaS", duration: 246.3),
            ]),
        ]
        let engine = SearchEngine(adapters: adapters)
        let outcome = await engine.search(SearchRequest(text: "LilaS"))
        XCTAssertEqual(outcome.songs.count, 1, "同歌手别名 + 同录音只保留一条")
        XCTAssertEqual(outcome.dedupedCount, 1)
        XCTAssertEqual(outcome.alternates[outcome.songs[0].id]?.count, 1)
    }

    /// T124（第二轮）：同名、同歌手但现场专辑（歌名没写 Live）与录音室版必须各保留一条。
    func testMergeKeepsLiveAlbumVersionSeparateFromStudio() async {
        let adapters: [any SearchAdapting] = [
            StubAdapter(platform: .qq, candidates: [
                makeCandidate(.qq, id: "q-studio", title: "LilaS",
                              artists: ["SawanoHiroyuki[nZk]", "たかはしほのか"],
                              album: "LilaS", duration: 245),
            ]),
            StubAdapter(platform: .netease, candidates: [
                makeCandidate(.netease, id: "n-live", title: "LilaS",
                              artists: ["SawanoHiroyuki[nZk]"],
                              album: "SawanoHiroyuki Billboard Live 2023", duration: 246),
            ]),
        ]
        let engine = SearchEngine(adapters: adapters)
        let outcome = await engine.search(SearchRequest(text: "LilaS"))
        XCTAssertEqual(outcome.songs.count, 2, "现场专辑版不能与 studio 合并")
        XCTAssertEqual(Set(outcome.songs.map(\.album)),
                       Set(["LilaS", "SawanoHiroyuki Billboard Live 2023"]))
    }

    func testRankingPutsExactTitleBeforeContainedTitle() async {
        let adapters: [any SearchAdapting] = [
            StubAdapter(platform: .qq, candidates: [makeCandidate(.qq, id: "q1", title: "晴天娃娃")]),
            StubAdapter(platform: .netease, candidates: [makeCandidate(.netease, id: "n1", title: "晴天")]),
        ]
        let engine = SearchEngine(adapters: adapters)
        let outcome = await engine.search(SearchRequest(text: "晴天"))

        XCTAssertEqual(outcome.songs.map(\.title), ["晴天", "晴天娃娃"])
        XCTAssertEqual(outcome.songs.map(\.platform), [.netease, .qq])
    }

    func testRankingTieBreaksQQBeforeNetease() async {
        let adapters: [any SearchAdapting] = [
            StubAdapter(platform: .qq, candidates: [makeCandidate(.qq, id: "q1", title: "晴天", artists: ["周杰伦"])]),
            StubAdapter(platform: .netease, candidates: [makeCandidate(.netease, id: "n1", title: "晴天", artists: ["陶喆"])]),
        ]
        let engine = SearchEngine(adapters: adapters)
        let outcome = await engine.search(SearchRequest(text: "晴天"))

        XCTAssertEqual(outcome.songs.count, 2)
        XCTAssertEqual(outcome.songs.map(\.platform), [.qq, .netease])
        XCTAssertEqual(outcome.songs.map(\.title), ["晴天", "晴天"])
    }

    func testArtistScopeRequiresStrictArtistEquality() async {
        let adapters: [any SearchAdapting] = [
            StubAdapter(platform: .qq, candidates: [
                makeCandidate(.qq, id: "q1", title: "稻香", artists: ["周杰伦"]),
                makeCandidate(.qq, id: "q2", title: "七里香", artists: ["周杰倫"]),
                makeCandidate(.qq, id: "q3", title: "夜曲", artists: ["jay"]),
            ]),
        ]
        let engine = SearchEngine(adapters: adapters)
        let outcome = await engine.search(SearchRequest(text: "周杰伦", scope: .artist))

        XCTAssertEqual(outcome.songs.count, 2)
        XCTAssertEqual(Set(outcome.songs.map(\.title)), Set(["稻香", "七里香"]))
        XCTAssertEqual(outcome.songs.filter { $0.artists.contains("jay") }.count, 0)
    }

    func testTitleScopeKeepsContainedTitles() async {
        let adapters: [any SearchAdapting] = [
            StubAdapter(platform: .qq, candidates: [
                makeCandidate(.qq, id: "q1", title: "晴天"),
                makeCandidate(.qq, id: "q2", title: "晴天娃娃"),
                makeCandidate(.qq, id: "q3", title: "夜曲"),
            ]),
        ]
        let engine = SearchEngine(adapters: adapters)
        let outcome = await engine.search(SearchRequest(text: "晴天", scope: .title))

        XCTAssertEqual(outcome.songs.count, 2)
        XCTAssertEqual(Set(outcome.songs.map(\.title)), Set(["晴天", "晴天娃娃"]))
        XCTAssertEqual(outcome.songs.filter { $0.title == "夜曲" }.count, 0)
    }

    func testHasMoreFalseWhenResultsBelowLimit() async {
        let candidates = (0..<3).map { makeCandidate(.qq, id: "q\($0)", title: "歌\($0)") }
        let engine = SearchEngine(adapters: [StubAdapter(platform: .qq, candidates: candidates) as any SearchAdapting])
        let outcome = await engine.search(SearchRequest(text: "歌", page: 1, limit: 20))

        XCTAssertEqual(outcome.songs.count, 3)
        XCTAssertFalse(outcome.hasMore)
    }

    func testHasMoreTrueOnFirstPageAndFalseOnLastPage() async {
        let maxPage = SearchPagingPolicy.maxResults / SearchPagingPolicy.pageSize
        let candidates = (0..<SearchPagingPolicy.pageSize).map {
            makeCandidate(.qq, id: "q\($0)", title: "歌\($0)")
        }
        let engine = SearchEngine(adapters: [StubAdapter(platform: .qq, candidates: candidates) as any SearchAdapting])

        let firstPage = await engine.search(SearchRequest(text: "歌", page: 1,
                                                          limit: SearchPagingPolicy.pageSize))
        XCTAssertEqual(firstPage.songs.count, SearchPagingPolicy.pageSize)
        XCTAssertTrue(firstPage.hasMore)

        let lastPage = await engine.search(SearchRequest(text: "歌", page: maxPage,
                                                         limit: SearchPagingPolicy.pageSize))
        XCTAssertEqual(lastPage.request.page, maxPage)
        XCTAssertFalse(lastPage.hasMore)
    }

    func testBlankQueryReturnsEmptyWithoutCallingAdapters() async {
        let recorder = CallRecorder()
        let adapter = StubAdapter(platform: .qq,
                                  candidates: [makeCandidate(.qq, id: "q1", title: "晴天")],
                                  recorder: recorder)
        let engine = SearchEngine(adapters: [adapter as any SearchAdapting])

        let clock = ContinuousClock()
        let started = clock.now
        let outcome = await engine.search(SearchRequest(text: "   "))
        let elapsed = started.duration(to: clock.now)

        XCTAssertTrue(outcome.songs.isEmpty)
        XCTAssertTrue(outcome.platformStatus.isEmpty)
        XCTAssertEqual(outcome.mergedCount, 0)
        XCTAssertEqual(outcome.dedupedCount, 0)
        XCTAssertFalse(outcome.hasMore)
        let calls = await recorder.callCount()
        XCTAssertEqual(calls, 0)
        XCTAssertLessThan(elapsed, .milliseconds(500))
    }

    func testHistoryRecordedOnlyOnFirstPage() async {
        let history = RecordingHistory()
        let adapter = StubAdapter(platform: .qq, candidates: [makeCandidate(.qq, id: "q1", title: "晴天")])
        let engine = SearchEngine(adapters: [adapter as any SearchAdapting], history: history)

        _ = await engine.search(SearchRequest(text: "  晴天  ", page: 1))
        var keywords = await history.keywords()
        XCTAssertEqual(keywords, ["晴天"])

        _ = await engine.search(SearchRequest(text: "晴天", page: 2))
        keywords = await history.keywords()
        XCTAssertEqual(keywords, ["晴天"])
    }

    /// S2 E7：自动补搜/榜单种子解析不写用户搜索历史；用户主动搜索（默认）仍写。
    func testRecordHistoryFalseDoesNotPolluteUserHistory() async {
        let history = RecordingHistory()
        let adapter = StubAdapter(platform: .qq, candidates: [makeCandidate(.qq, id: "q1", title: "晴天")])
        let engine = SearchEngine(adapters: [adapter as any SearchAdapting], history: history)

        // 默认 = 用户主动搜索 → 写历史
        _ = await engine.search(SearchRequest(text: "晴天"))
        let initialHistory = await history.keywords()
        XCTAssertEqual(initialHistory, ["晴天"])

        // 自动补搜 / B 站种子解析：recordHistory=false → 结果照常返回、历史不增
        let outcome = await engine.search(SearchRequest(text: "晴天 周杰伦", recordHistory: false))
        XCTAssertEqual(outcome.songs.map(\.title), ["晴天"])
        let afterAuto = await history.keywords()
        XCTAssertEqual(afterAuto, ["晴天"], "自动补搜不写搜索历史")

        // 非首页请求本来就不写
        _ = await engine.search(SearchRequest(text: "稻香", page: 2, recordHistory: true))
        let afterPage2 = await history.keywords()
        XCTAssertEqual(afterPage2, ["晴天"])
    }

    func testSuggestDeduplicatesCapsAndSkipsFailedPlatforms() async {
        let qqTitles = ["歌1", "歌2", "歌3", "歌4", "歌5"]
        let neteaseTitles = ["歌1", "歌6", "歌7", "歌8", "歌9"]
        let adapters: [any SearchAdapting] = [
            StubAdapter(platform: .qq, candidates: qqTitles.map {
                makeCandidate(.qq, id: "q_\($0)", title: $0)
            }),
            StubAdapter(platform: .netease, candidates: neteaseTitles.map {
                makeCandidate(.netease, id: "n_\($0)", title: $0)
            }),
            StubAdapter(platform: .kuwo,
                        candidates: [makeCandidate(.kuwo, id: "k_bad", title: "失败平台的歌")],
                        failure: .offline),
        ]
        let engine = SearchEngine(adapters: adapters)
        let suggestions = await engine.suggest("歌")

        XCTAssertEqual(SearchPagingPolicy.suggestionLimit, 8)
        XCTAssertEqual(suggestions.count, SearchPagingPolicy.suggestionLimit)
        XCTAssertEqual(Set(suggestions.map(\.text)).count, suggestions.count)
        XCTAssertFalse(suggestions.map(\.text).contains("失败平台的歌"))
        XCTAssertEqual(suggestions.filter { $0.platform == .kuwo }.count, 0)

        let blank = await engine.suggest("   ")
        XCTAssertTrue(blank.isEmpty)
    }

    /// S-1：单拉丁字符不请求联想；两拉丁/CJK 才请求（旧版 `SearchSuggestRules.shouldSuggest`）。
    func testSuggestRespectsMinimumInputAndSkipsRequests() async {
        let recorder = CallRecorder()
        let adapter = StubAdapter(platform: .qq,
                                  candidates: [makeCandidate(.qq, id: "q_1", title: "晴天")],
                                  recorder: recorder)
        let engine = SearchEngine(adapters: [adapter])

        let single = await engine.suggest("x")
        XCTAssertTrue(single.isEmpty, "单拉丁字符不应联想")
        let callsAfterSingle = await recorder.callCount()
        XCTAssertEqual(callsAfterSingle, 0, "单拉丁字符不应发起联想请求")

        let blank = await engine.suggest("   ")
        XCTAssertTrue(blank.isEmpty)
        let callsAfterBlank = await recorder.callCount()
        XCTAssertEqual(callsAfterBlank, 0, "空白不应发起联想请求")

        let latin = await engine.suggest("xy")
        XCTAssertEqual(latin.map(\.text), ["晴天"], "两拉丁字符应发起联想")
        let callsAfterLatin = await recorder.callCount()
        XCTAssertEqual(callsAfterLatin, 1)

        let cjk = await engine.suggest("晴")
        XCTAssertEqual(cjk.map(\.text), ["晴天"], "单 CJK 字符应发起联想")
        let callsAfterCJK = await recorder.callCount()
        XCTAssertEqual(callsAfterCJK, 2)
    }

    /// 建议项带歌手副行（旧调用 `Suggestion(text:platform:)` 仍兼容，默认空副行）。
    func testSuggestionCarriesArtistLineAndKeepsLegacyInit() async {
        let adapters: [any SearchAdapting] = [
            StubAdapter(platform: .qq, candidates: [
                makeCandidate(.qq, id: "q_1", title: "晴天", artists: ["周杰伦"]),
                makeCandidate(.qq, id: "q_2", title: "合唱", artists: ["A", "B"]),
                makeCandidate(.qq, id: "q_3", title: "无歌手", artists: []),
            ]),
        ]
        let engine = SearchEngine(adapters: adapters)
        let suggestions = await engine.suggest("晴")
        let byTitle = Dictionary(uniqueKeysWithValues: suggestions.map { ($0.text, $0) })
        XCTAssertEqual(byTitle["晴天"]?.artistLine, "周杰伦")
        XCTAssertEqual(byTitle["晴天"]?.subtitle, "周杰伦")
        XCTAssertEqual(byTitle["合唱"]?.artistLine, "A/B")
        XCTAssertEqual(byTitle["无歌手"]?.artistLine, "")
        XCTAssertEqual(byTitle["无歌手"]?.subtitle, "")

        let legacy = Suggestion(text: "旧调用", platform: .netease)
        XCTAssertEqual(legacy.artistLine, "")
        XCTAssertEqual(legacy.subtitle, "")
        XCTAssertEqual(legacy.id, "netease_旧调用")
    }
}
