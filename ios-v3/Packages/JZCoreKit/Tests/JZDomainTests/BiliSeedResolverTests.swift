import XCTest
import Foundation
import JZCore
@testable import JZDomain

// MARK: - 共享测试假件（BiliSeedResolverTests / BiliPlaybackWiringTests 共用）

/// B 站 seed 解析用的假搜索：按 query 文本返回候选项；可配默认值 / statuses / handler / 延迟（全局或按 query）。
actor BiliFakeSearch: SearchServing {
    private var responses: [String: [DisplayedTrack]] = [:]
    private var defaultSongs: [DisplayedTrack] = []
    private var defaultStatuses: [PlatformStatus] = []
    private var handler: (@Sendable (String) -> [DisplayedTrack])?
    private var delays: [String: Duration] = [:]
    private(set) var requests: [SearchRequest] = []

    func set(query: String, songs: [DisplayedTrack]) { responses[query] = songs }
    func setDefault(songs: [DisplayedTrack], statuses: [PlatformStatus] = []) {
        defaultSongs = songs
        defaultStatuses = statuses
    }
    func setHandler(_ handler: @escaping @Sendable (String) -> [DisplayedTrack]) {
        self.handler = handler
    }
    func setDelay(_ delay: Duration?, for query: String? = nil) {
        delays[query ?? "*"] = delay
    }
    func callCount() -> Int { requests.count }
    func requestTexts() -> [String] { requests.map(\.text) }

    func search(_ request: SearchRequest) async -> SearchOutcome {
        requests.append(request)
        let delay = delays[request.text] ?? delays["*"]
        if let delay {
            do {
                try await Task.sleep(for: delay)
            } catch {
                return Self.outcome(request: request, songs: [],
                                    statuses: [PlatformStatus(platform: .qq, resultCount: nil,
                                                              failure: .cancelled, elapsed: .zero)])
            }
        }
        let songs = handler?(request.text) ?? responses[request.text] ?? defaultSongs
        let statuses: [PlatformStatus]
        if !songs.isEmpty {
            statuses = [PlatformStatus(platform: .qq, resultCount: songs.count,
                                       failure: nil, elapsed: .zero)]
        } else {
            statuses = defaultStatuses
        }
        return Self.outcome(request: request, songs: songs, statuses: statuses)
    }

    func suggest(_ prefix: String) async -> [Suggestion] { [] }

    static func outcome(request: SearchRequest, songs: [DisplayedTrack],
                        statuses: [PlatformStatus]) -> SearchOutcome {
        SearchOutcome(request: request, songs: songs, platformStatus: statuses,
                      mergedCount: songs.count, dedupedCount: 0, hasMore: false,
                      alternates: [:])
    }
}

actor BiliHistory: SearchHistoryRecording {
    private var recorded: [String] = []
    func recordSearch(_ keyword: String) async { recorded.append(keyword) }
    func searchHistory() async -> [String] { recorded }
    func clearSearchHistory() async { recorded = [] }
    func keywords() -> [String] { recorded }
}

/// 真实 SearchEngine 用的一腿 stub（固定候选；忽略关键词）。
struct BiliStubAdapter: SearchAdapting {
    let platform: MusicPlatform
    let candidates: [SearchCandidate]
    var capabilities: PlatformCapabilities { PlatformCapabilities() }

    init(platform: MusicPlatform = .qq, candidates: [SearchCandidate]) {
        self.platform = platform
        self.candidates = candidates
    }

    func search(_ request: SearchRequest, before deadline: Deadline) async -> PlatformSearchResult {
        PlatformSearchResult(platform: platform, candidates: candidates,
                             failure: nil, elapsed: .zero)
    }
}

/// B 站 seed 解析（S2，task-2）：候选闸/择优/缓存/单飞/预算/不写历史/本地缓存早退。
final class BiliSeedResolverTests: XCTestCase {
    private func makeRow(_ musicID: String = "MA1001",
                         title: String = "Call your name",
                         singer: String = "澤野弘之,mpi,CASG",
                         album: String = "TVアニメ「進撃の巨人」オリジナルサウンドトラック",
                         cover: String? = "https://i0.hdslb.com/cover.jpg") -> DisplayedTrack {
        BiliRowRules.track(from: BiliChartItem(musicID: musicID, title: title, singer: singer,
                                               album: album, heat: 1_000, rank: 1,
                                               coverURL: cover))
    }

    private func cand(_ title: String,
                      artists: [String],
                      album: String = "",
                      duration: TimeInterval = 250,
                      platform: MusicPlatform = .qq,
                      raw: String = "qq-1",
                      cover: String? = "https://cand.example/cover.jpg") -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: platform.rawValue, raw: raw),
                       title: title, artists: artists, album: album, duration: duration,
                       coverURL: cover, platform: platform)
    }

    private func overallDeadline() -> Deadline { Deadline.after(.seconds(8)) }

    private func makeResolver(_ search: BiliFakeSearch,
                              diagnostics: FakeDiagnostics = FakeDiagnostics(),
                              local: FakeLocal? = nil,
                              cache: FakeCache? = nil,
                              capacity: Int = DiscoverLimits.biliSeedCacheLimit) -> BilibiliSeedResolver {
        BilibiliSeedResolver(search: search, diagnostics: diagnostics,
                             local: local, cache: cache, capacity: capacity)
    }

    private func success<T>(_ result: Result<T, AppFailure>,
                            file: StaticString = #filePath, line: UInt = #line) throws -> T {
        switch result {
        case .success(let value): return value
        case .failure(let failure):
            XCTFail("期望成功，实际失败：\(failure)", file: file, line: line)
            throw failure
        }
    }

    private func assertFailure<T>(_ result: Result<T, AppFailure>, _ expected: AppFailure,
                                  file: StaticString = #filePath, line: UInt = #line) {
        switch result {
        case .success:
            XCTFail("期望失败 \(expected)，实际成功", file: file, line: line)
        case .failure(let failure):
            XCTAssertEqual(failure, expected, file: file, line: line)
        }
    }

    // MARK: - 非 B 站行透传

    func testNonBilibiliRowPassthrough() async throws {
        let search = BiliFakeSearch()
        let diagnostics = FakeDiagnostics()
        let resolver = makeResolver(search, diagnostics: diagnostics)
        let normal = DisplayedTrack(id: TrackID(platform: "qq", raw: "qq-1"),
                                    title: "晴天", artists: ["周杰伦"], album: "叶惠美",
                                    duration: 269, coverURL: "https://x/cover.jpg", platform: .qq)
        let seed = try success(await resolver.seed(for: normal, before: overallDeadline()))
        XCTAssertEqual(seed, TrackSeed(display: normal), "普通四平台/本地行：展示身份即种子")
        let calls = await search.callCount()
        XCTAssertEqual(calls, 0, "普通行零网络/零缓存")
        let cached = await resolver.cachedSeedCount()
        XCTAssertEqual(cached, 0)
    }

    // MARK: - 首查完美 → 1 次搜索；seed 取候选身份；请求参数

    func testFirstQueryPerfectResolvesInOneSearch() async throws {
        let search = BiliFakeSearch()
        let diagnostics = FakeDiagnostics()
        let row = makeRow()
        let candidate = cand("Call your name", artists: ["澤野弘之", "mpi", "CASG"],
                             album: "TVアニメ「進撃の巨人」オリジナルサウンドトラック",
                             duration: 250, platform: .kuwo, raw: "kw-9",
                             cover: "https://cand.example/kw9.jpg")
        await search.set(query: "Call your name 澤野弘之", songs: [candidate])
        let resolver = makeResolver(search, diagnostics: diagnostics)

        let seed = try success(await resolver.seed(for: row, before: overallDeadline()))
        let requests = await search.requests
        XCTAssertEqual(requests.count, 1, "q1 即完美候选 → 只查 1 次（完美早停）")
        let request = try XCTUnwrap(requests.first)
        XCTAssertEqual(request.text, "Call your name 澤野弘之")
        XCTAssertEqual(request.scope, .all)
        XCTAssertEqual(request.page, 1)
        XCTAssertEqual(request.limit, BiliSeedPolicies.candidateLimit)
        XCTAssertFalse(request.recordHistory, "解析搜索绝不写用户搜索历史")

        // seed = 候选身份（不是行身份；展示仍取行）
        XCTAssertEqual(seed.platform, .kuwo)
        XCTAssertEqual(seed.platformID, "kw-9")
        XCTAssertEqual(seed.title, "Call your name")
        XCTAssertEqual(seed.artists, ["澤野弘之", "mpi", "CASG"])
        XCTAssertEqual(seed.album, "TVアニメ「進撃の巨人」オリジナルサウンドトラック")
        XCTAssertEqual(seed.duration, 250)
        XCTAssertEqual(seed.coverURL, "https://cand.example/kw9.jpg")
        XCTAssertNotEqual(seed.platform, row.platform, "行 platform=.local 只用于展示身份，不进 seed")
        XCTAssertEqual(seed.trackID, TrackID(platform: "kuwo", raw: "kw-9"))

        let cached = await resolver.cachedSeedCount()
        XCTAssertEqual(cached, 1)
        XCTAssertTrue(diagnostics.recorded.contains { $0.hasPrefix("bili.seed.resolved") })
    }

    // MARK: - 去括号 / 纯歌名变体

    func testTriesStrippedTitleVariant() async throws {
        let search = BiliFakeSearch()
        let row = makeRow("MA2001", title: "雨爱（《海派甜心》片尾曲）", singer: "杨丞琳",
                          album: "Rainie & Love")
        let candidate = cand("雨爱", artists: ["杨丞琳"], album: "Rainie & Love",
                             duration: 240, platform: .netease, raw: "ne-7")
        // q1 = 原题名 + 主歌手 → 无结果；q2 = 去括号题名 + 主歌手 → 命中
        await search.set(query: "雨爱 杨丞琳", songs: [candidate])
        let resolver = makeResolver(search)

        let seed = try success(await resolver.seed(for: row, before: overallDeadline()))
        let texts = await search.requestTexts()
        XCTAssertEqual(texts, ["雨爱（《海派甜心》片尾曲） 杨丞琳", "雨爱 杨丞琳"],
                       "q1 无候选 → q2 去括号题名+主歌手命中；命中完美即停")
        let requests = await search.requests
        XCTAssertTrue(requests.allSatisfy { !$0.recordHistory }, "每条查询都不写历史")
        XCTAssertEqual(seed.platform, .netease)
        XCTAssertEqual(seed.platformID, "ne-7")
        XCTAssertEqual(seed.title, "雨爱")
    }

    // MARK: - 版本闸：DJ/翻唱/Live/伴奏/片段全部拒绝，只选原曲

    func testRejectsVariantsAndPicksOriginal() async throws {
        let search = BiliFakeSearch()
        let row = makeRow("MA3001", title: "雨爱", singer: "杨丞琳", album: "Rainie & Love")
        let original = cand("雨爱", artists: ["杨丞琳"], album: "Rainie & Love",
                            duration: 240, platform: .kuwo, raw: "kw-orig")
        let variants = [
            cand("雨爱 (DJ版)", artists: ["杨丞琳"], album: "Rainie & Love", raw: "kw-dj"),
            cand("雨爱 (翻唱)", artists: ["杨丞琳"], album: "Rainie & Love", raw: "kw-cover"),
            cand("雨爱 (Live)", artists: ["杨丞琳"], album: "Rainie & Love", raw: "kw-live"),
            cand("雨爱 (伴奏)", artists: ["杨丞琳"], album: "Rainie & Love", raw: "kw-inst"),
            cand("雨爱 (片段)", artists: ["杨丞琳"], album: "Rainie & Love", raw: "kw-clip"),
        ]
        await search.set(query: "雨爱 杨丞琳", songs: [variants[0], variants[2], original,
                                                       variants[4], variants[1], variants[3]])
        let resolver = makeResolver(search)

        let seed = try success(await resolver.seed(for: row, before: overallDeadline()))
        XCTAssertEqual(seed.platformID, "kw-orig", "只取原曲：DJ/翻唱/Live/伴奏/片段被版本闸拒绝")
        let requests = await search.requests
        XCTAssertEqual(requests.count, 1, "q1 内已有完美原曲 → 不再发后续查询")

        // 只有变体 → 失败且不缓存
        let search2 = BiliFakeSearch()
        await search2.setDefault(songs: [variants[0], variants[1], variants[2], variants[3]])
        let resolver2 = makeResolver(search2)
        assertFailure(await resolver2.seed(for: row, before: overallDeadline()),
                      .unknown(BiliSeedFailure.unresolved))
        let cached2 = await resolver2.cachedSeedCount()
        XCTAssertEqual(cached2, 0, "失败不缓存")
        let texts2 = await search2.requestTexts()
        XCTAssertEqual(texts2, ["雨爱 杨丞琳", "雨爱"], "变体都不通过 → 继续纯题名查询（最多 4 条）")
    }

    // MARK: - 多候选择优 / 跨查询累积 + 完美早停

    func testPicksBestAcrossQueries() async throws {
        let search = BiliFakeSearch()
        let row = makeRow("MA4001", title: "Call your name", singer: "澤野弘之,mpi,CASG",
                          album: "TVアニメ「進撃の巨人」オリジナルサウンドトラック")
        let album = "TVアニメ「進撃の巨人」オリジナルサウンドトラック"
        let partial = cand("Call your name", artists: ["澤野弘之"], album: album,
                           duration: 250, platform: .kuwo, raw: "kw-partial")
        let perfect = cand("Call your name", artists: ["澤野弘之", "mpi", "CASG"], album: album,
                           duration: 250, platform: .kuwo, raw: "kw-perfect")
        await search.set(query: "Call your name 澤野弘之", songs: [partial])
        await search.set(query: "Call your name", songs: [perfect])
        let resolver = makeResolver(search)

        let seed = try success(await resolver.seed(for: row, before: overallDeadline()))
        XCTAssertEqual(seed.platformID, "kw-perfect",
                       "q1 只给部分歌手（不完美）→ 继续 q2；跨查询累积选完美候选")
        let texts = await search.requestTexts()
        XCTAssertEqual(texts, ["Call your name 澤野弘之", "Call your name"])
    }

    // MARK: - 缓存：key 含行身份；只换封面命中；改题名/歌手/专辑失效

    func testDisplayChangeInvalidatesCache() async throws {
        let search = BiliFakeSearch()
        let resolver = makeResolver(search)
        let rowA = makeRow("MA5001", title: "雨爱", singer: "杨丞琳", album: "Rainie & Love",
                           cover: "https://i0.hdslb.com/cover-a.jpg")
        let candA = cand("雨爱", artists: ["杨丞琳"], album: "Rainie & Love",
                         duration: 240, platform: .kuwo, raw: "kw-a")
        await search.set(query: "雨爱 杨丞琳", songs: [candA])
        let seedA = try success(await resolver.seed(for: rowA, before: overallDeadline()))

        // 只换封面：key 不变 → 命中缓存、0 新搜索、seed 同（展示封面仍取新行，与 seed 无关）
        let rowCover = makeRow("MA5001", title: "雨爱", singer: "杨丞琳", album: "Rainie & Love",
                               cover: "https://i0.hdslb.com/cover-b.jpg")
        let seedCover = try success(await resolver.seed(for: rowCover, before: overallDeadline()))
        XCTAssertEqual(seedCover, seedA)
        let callsAfterCover = await search.callCount()
        XCTAssertEqual(callsAfterCover, 1, "只换封面不重解析")

        // 同一 musicID 换题名（旧版「雨爱」病根形态）：key 变 → 重新解析
        let rowB = makeRow("MA5001", title: "雨爱（新版）", singer: "杨丞琳", album: "Rainie & Love")
        let candB = cand("雨爱（新版）", artists: ["杨丞琳"], album: "Rainie & Love",
                         duration: 240, platform: .kuwo, raw: "kw-b")
        await search.set(query: "雨爱（新版） 杨丞琳", songs: [candB])
        let seedB = try success(await resolver.seed(for: rowB, before: overallDeadline()))
        XCTAssertEqual(seedB.platformID, "kw-b")
        XCTAssertNotEqual(seedB, seedA)
        let callsAfterTitle = await search.callCount()
        XCTAssertEqual(callsAfterTitle, 2)
        let cached = await resolver.cachedSeedCount()
        XCTAssertEqual(cached, 2, "同 musicID 不同行身份 → 两条 seed 缓存")

        // 换歌手 → 新 key
        let rowC = makeRow("MA5001", title: "雨爱", singer: "别人", album: "Rainie & Love")
        let candC = cand("雨爱", artists: ["别人"], album: "Rainie & Love",
                         duration: 240, platform: .kuwo, raw: "kw-c")
        await search.set(query: "雨爱 别人", songs: [candC])
        let seedC = try success(await resolver.seed(for: rowC, before: overallDeadline()))
        XCTAssertEqual(seedC.platformID, "kw-c")
        let callsAfterSinger = await search.callCount()
        XCTAssertEqual(callsAfterSinger, 3)

        // 换专辑 → 新 key
        let rowD = makeRow("MA5001", title: "雨爱", singer: "杨丞琳", album: "别的专辑")
        let candD = cand("雨爱", artists: ["杨丞琳"], album: "别的专辑",
                         duration: 240, platform: .kuwo, raw: "kw-d")
        await search.set(query: "雨爱 杨丞琳", songs: [candD])
        let seedD = try success(await resolver.seed(for: rowD, before: overallDeadline()))
        XCTAssertEqual(seedD.platformID, "kw-d")
        let callsAfterAlbum = await search.callCount()
        XCTAssertEqual(callsAfterAlbum, 4)
    }

    // MARK: - 失败不缓存；重试成功

    func testFailureNotCachedThenRetrySucceeds() async throws {
        let search = BiliFakeSearch()
        let diagnostics = FakeDiagnostics()
        let row = makeRow("MA6001", title: "雨爱", singer: "杨丞琳", album: "Rainie & Love")
        await search.setDefault(songs: [], statuses: [PlatformStatus(platform: .qq, resultCount: 0,
                                                                    failure: nil, elapsed: .zero)])
        let resolver = makeResolver(search, diagnostics: diagnostics)

        assertFailure(await resolver.seed(for: row, before: overallDeadline()),
                      .unknown(BiliSeedFailure.unresolved))
        let calls1 = await search.callCount()
        XCTAssertEqual(calls1, 2, "q1/q2 各一次；无候选 → unresolved")
        let cached1 = await resolver.cachedSeedCount()
        XCTAssertEqual(cached1, 0, "失败不缓存")

        // 再试：仍失败 → 仍会重新搜索（未缓存）
        assertFailure(await resolver.seed(for: row, before: overallDeadline()),
                      .unknown(BiliSeedFailure.unresolved))
        let calls2 = await search.callCount()
        XCTAssertEqual(calls2, 4)

        // 搜索恢复 → 成功并缓存
        let original = cand("雨爱", artists: ["杨丞琳"], album: "Rainie & Love",
                            duration: 240, platform: .kuwo, raw: "kw-ok")
        await search.setDefault(songs: [original])
        let seed = try success(await resolver.seed(for: row, before: overallDeadline()))
        XCTAssertEqual(seed.platformID, "kw-ok")
        let calls3 = await search.callCount()
        XCTAssertEqual(calls3, 5, "q1 即完美 → 只多 1 次")
        let cached2 = await resolver.cachedSeedCount()
        XCTAssertEqual(cached2, 1)
        XCTAssertTrue(diagnostics.recorded.contains { $0.hasPrefix("bili.seed.failed") })
    }

    // MARK: - 单飞：并发同 key 只发一轮搜索

    func testSingleFlight() async throws {
        let search = BiliFakeSearch()
        let row = makeRow("MA7001", title: "雨爱", singer: "杨丞琳", album: "Rainie & Love")
        let original = cand("雨爱", artists: ["杨丞琳"], album: "Rainie & Love",
                            duration: 240, platform: .kuwo, raw: "kw-sf")
        await search.set(query: "雨爱 杨丞琳", songs: [original])
        await search.setDelay(.milliseconds(150))
        let resolver = makeResolver(search)
        let deadline = Deadline.after(.seconds(8))

        async let first = resolver.seed(for: row, before: deadline)
        async let second = resolver.seed(for: row, before: deadline)
        let firstResult = await first
        let secondResult = await second
        for result in [firstResult, secondResult] {
            let seed = try success(result)
            XCTAssertEqual(seed.platformID, "kw-sf")
        }
        let calls = await search.callCount()
        XCTAssertEqual(calls, 1, "同 key 并发 → 单飞只搜 1 次")
        let cached = await resolver.cachedSeedCount()
        XCTAssertEqual(cached, 1)
    }

    // MARK: - 缓存上限：LRU 400；可注入小容量

    func testCacheLimitEvictsOldest() async throws {
        let search = BiliFakeSearch()
        await search.setHandler { query in
            let title = String(query.split(separator: " ").first ?? "")
            return [DisplayedTrack(id: TrackID(platform: "kuwo", raw: "kw-\(title)"),
                                   title: title, artists: ["歌手"], album: "专辑",
                                   duration: 200, coverURL: nil, platform: .kuwo)]
        }
        let resolver = makeResolver(search, capacity: 2)
        func row(_ musicID: String, title: String) -> DisplayedTrack {
            makeRow(musicID, title: title, singer: "歌手", album: "专辑")
        }
        _ = try success(await resolver.seed(for: row("MA1", title: "歌A"), before: overallDeadline()))
        _ = try success(await resolver.seed(for: row("MA2", title: "歌B"), before: overallDeadline()))
        _ = try success(await resolver.seed(for: row("MA3", title: "歌C"), before: overallDeadline()))
        let count1 = await resolver.cachedSeedCount()
        XCTAssertEqual(count1, 2, "容量 2：A/B/C 后只留 2 条（最旧 A 被淘汰）")
        let calls1 = await search.callCount()
        XCTAssertEqual(calls1, 3)

        // A 已被淘汰 → 重新搜索；C 仍是最近 → 命中
        _ = try success(await resolver.seed(for: row("MA1", title: "歌A"), before: overallDeadline()))
        let calls2 = await search.callCount()
        XCTAssertEqual(calls2, 4, "A 被淘汰后需重解析")
        _ = try success(await resolver.seed(for: row("MA3", title: "歌C"), before: overallDeadline()))
        let calls3 = await search.callCount()
        XCTAssertEqual(calls3, 4, "C 命中缓存（且命中后刷新 LRU 位置）")
    }

    func testDefaultCacheLimitIs400() async throws {
        let search = BiliFakeSearch()
        await search.setHandler { query in
            let title = String(query.split(separator: " ").first ?? "")
            return [DisplayedTrack(id: TrackID(platform: "kuwo", raw: "kw-\(title)"),
                                   title: title, artists: ["歌手"], album: "专辑",
                                   duration: 200, coverURL: nil, platform: .kuwo)]
        }
        let diagnostics = FakeDiagnostics()
        let resolver = BilibiliSeedResolver(search: search, diagnostics: diagnostics) // 默认容量 400
        for index in 0..<405 {
            let row = makeRow("MA-\(index)", title: "歌曲\(index)", singer: "歌手", album: "专辑")
            _ = try success(await resolver.seed(for: row, before: overallDeadline()))
        }
        let cached = await resolver.cachedSeedCount()
        XCTAssertEqual(cached, 400, "默认上限 = DiscoverLimits.biliSeedCacheLimit(400)")
        let callsAll = await search.callCount()
        XCTAssertEqual(callsAll, 405)
        // 最旧（0）已被淘汰 → 重解析；最新（404）命中
        let oldest = makeRow("MA-0", title: "歌曲0", singer: "歌手", album: "专辑")
        _ = try success(await resolver.seed(for: oldest, before: overallDeadline()))
        let callsAfterOldest = await search.callCount()
        XCTAssertEqual(callsAfterOldest, 406)
        let newest = makeRow("MA-404", title: "歌曲404", singer: "歌手", album: "专辑")
        _ = try success(await resolver.seed(for: newest, before: overallDeadline()))
        let callsAfterNewest = await search.callCount()
        XCTAssertEqual(callsAfterNewest, 406)
    }

    // MARK: - 失败分类与文案

    func testFailureClassification() async {
        func statuses(_ failure: AppFailure) -> [PlatformStatus] {
            [PlatformStatus(platform: .qq, resultCount: nil, failure: failure, elapsed: .zero),
             PlatformStatus(platform: .netease, resultCount: nil, failure: failure, elapsed: .zero),
             PlatformStatus(platform: .kuwo, resultCount: nil, failure: failure, elapsed: .zero),
             PlatformStatus(platform: .kugou, resultCount: nil, failure: failure, elapsed: .zero)]
        }
        let row = makeRow("MA8001", title: "雨爱", singer: "杨丞琳", album: "Rainie & Love")

        let offline = BiliFakeSearch()
        await offline.setDefault(songs: [], statuses: statuses(.offline))
        assertFailure(await makeResolver(offline).seed(for: row, before: overallDeadline()),
                      .offline)

        let timeout = BiliFakeSearch()
        await timeout.setDefault(songs: [], statuses: statuses(.timeout))
        assertFailure(await makeResolver(timeout).seed(for: row, before: overallDeadline()),
                      .timeout)

        let empty = BiliFakeSearch()
        await empty.setDefault(songs: [], statuses: [PlatformStatus(platform: .qq, resultCount: 0,
                                                                    failure: nil, elapsed: .zero)])
        assertFailure(await makeResolver(empty).seed(for: row, before: overallDeadline()),
                      .unknown(BiliSeedFailure.unresolved))

        // 空题名 / 空 musicID：不搜索，直接 unresolved
        let search = BiliFakeSearch()
        let resolver = makeResolver(search)
        let noTitle = BiliRowRules.track(from: BiliChartItem(musicID: "MA-EMPTY", title: "",
                                                             singer: "某", album: "", heat: 0,
                                                             rank: 1, coverURL: nil))
        assertFailure(await resolver.seed(for: noTitle, before: overallDeadline()),
                      .unknown(BiliSeedFailure.unresolved))
        let noID = BiliRowRules.track(from: BiliChartItem(musicID: "  ", title: "有题名",
                                                          singer: "某", album: "", heat: 0,
                                                          rank: 1, coverURL: nil))
        assertFailure(await resolver.seed(for: noID, before: overallDeadline()),
                      .unknown(BiliSeedFailure.unresolved))
        let calls = await search.callCount()
        XCTAssertEqual(calls, 0)
        XCTAssertEqual(FailureCopy.message(for: .unknown(BiliSeedFailure.unresolved)),
                       "没搜到这首歌的原曲，稍后再试")
    }

    // MARK: - 预算：每个 query 与剩余 seed 子预算竞速；超时即停；已有 best 仍返回

    func testDeadlineCut() async throws {
        let row = makeRow("MA9001", title: "雨爱", singer: "杨丞琳", album: "Rainie & Love")
        let slow = BiliFakeSearch()
        await slow.setDelay(.seconds(2))
        let resolver = makeResolver(slow)
        let started = ContinuousClock().now
        let result = await resolver.seed(for: row, before: Deadline.after(.milliseconds(120)))
        let elapsed = started.duration(to: ContinuousClock().now)
        assertFailure(result, .timeout)
        XCTAssertLessThan(elapsed.timeInterval, 1.5, "必须被 seed 子预算截断，不能等 2s 搜索")
        let cached = await resolver.cachedSeedCount()
        XCTAssertEqual(cached, 0, "超时不缓存")

        // q1 有部分候选、q2 超时 → 仍返回 q1 的 best（不因后续查询超时丢弃已得结果）
        let mixed = BiliFakeSearch()
        let album = "TVアニメ「進撃の巨人」オリジナルサウンドトラック"
        let partial = cand("Call your name", artists: ["澤野弘之"], album: album,
                           duration: 250, platform: .kuwo, raw: "kw-partial")
        let longRow = makeRow("MA9002", title: "Call your name", singer: "澤野弘之,mpi,CASG",
                              album: album)
        await mixed.set(query: "Call your name 澤野弘之", songs: [partial])
        await mixed.setDelay(.seconds(2), for: "Call your name")
        let resolver2 = makeResolver(mixed)
        let seed = try success(await resolver2.seed(for: longRow, before: Deadline.after(.milliseconds(300))))
        XCTAssertEqual(seed.platformID, "kw-partial", "q2 超时但 q1 best 仍在 → 返回 best")
        let texts = await mixed.requestTexts()
        XCTAssertEqual(texts, ["Call your name 澤野弘之", "Call your name"])
    }

    func testCancelledCaller() async {
        let search = BiliFakeSearch()
        await search.setDelay(.milliseconds(150))
        let resolver = makeResolver(search)
        let row = makeRow("MA9101", title: "雨爱", singer: "杨丞琳", album: "Rainie & Love")
        let task = Task { await resolver.seed(for: row, before: Deadline.after(.seconds(8))) }
        try? await Task.sleep(for: .milliseconds(40))
        task.cancel()
        let result = await task.value
        assertFailure(result, .cancelled)
        let cached = await resolver.cachedSeedCount()
        XCTAssertEqual(cached, 0, "取消不缓存")
        // 让单飞里的共享解析任务自然收尾（单飞 task 不被调用方取消；失败不缓存）
        try? await Task.sleep(for: .milliseconds(400))
    }

    // MARK: - 本地/缓存早退（离线可播）：不搜索、不污染 seed 缓存

    func testLocalOrCachedEarlyExit() async throws {
        let row = makeRow("MA9201", title: "雨爱", singer: "杨丞琳", album: "Rainie & Love",
                          cover: "https://i0.hdslb.com/row-cover.jpg")

        // ① 本地文件命中 → 返回行身份 seed（StreamEngine 本地分支只看 trackID）；零搜索
        let localSearch = BiliFakeSearch()
        let localDiagnostics = FakeDiagnostics()
        let local = FakeLocal()
        await local.set(URL(fileURLWithPath: "/tmp/bili-local.mp3"), for: row.id)
        let localResolver = makeResolver(localSearch, diagnostics: localDiagnostics, local: local)
        let localSeed = try success(await localResolver.seed(for: row, before: overallDeadline()))
        XCTAssertEqual(localSeed, TrackSeed(display: row), "本地早退返回行身份 seed（platform .local/id 行 raw）")
        XCTAssertEqual(localSeed.platform, .local)
        XCTAssertEqual(localSeed.platformID, row.id.raw)
        let localCalls = await localSearch.callCount()
        XCTAssertEqual(localCalls, 0, "本地已有音频 → 不搜索")
        let localCached = await localResolver.cachedSeedCount()
        XCTAssertEqual(localCached, 0, "早退 seed 不进搜索缓存")
        XCTAssertTrue(localDiagnostics.recorded.contains { $0.hasPrefix("bili.seed.local") })

        // ② 播放缓存命中且 cached identity 与行同曲 → 用 cached identity 构 seed（含时长）→ 离线可播
        let cacheSearch = BiliFakeSearch()
        let cacheDiagnostics = FakeDiagnostics()
        let cache = FakeCache()
        // 缓存 sidecar 身份（候选口径）与行同曲：标题/歌手/专辑一致、带候选时长
        let identity = RecordingRef(title: row.title, artists: row.artists,
                                    album: row.album, duration: 240)
        await cache.set(url: URL(fileURLWithPath: "/tmp/bili-cache.mp3"), identity: identity,
                        for: row.id)
        let cacheResolver = makeResolver(cacheSearch, diagnostics: cacheDiagnostics, cache: cache)
        let cacheSeed = try success(await cacheResolver.seed(for: row, before: overallDeadline()))
        XCTAssertEqual(cacheSeed.platform, .local)
        XCTAssertEqual(cacheSeed.platformID, row.id.raw, "缓存分支只看 trackID+identity；id 取行 raw")
        XCTAssertEqual(cacheSeed.title, identity.title)
        XCTAssertEqual(cacheSeed.artists, identity.artists)
        XCTAssertEqual(cacheSeed.album, identity.album)
        XCTAssertEqual(cacheSeed.duration, 240, "cached identity 带时长 → 验真/进度有期望值")
        XCTAssertEqual(cacheSeed.coverURL, row.coverURL, "封面仍取行")
        let cacheCalls = await cacheSearch.callCount()
        XCTAssertEqual(cacheCalls, 0, "缓存已同曲 → 不搜索（离线可播）")
        let cacheCached = await cacheResolver.cachedSeedCount()
        XCTAssertEqual(cacheCached, 0)
        XCTAssertTrue(cacheDiagnostics.recorded.contains { $0.hasPrefix("bili.seed.cached") })

        // ③ 缓存文件在但 identity 不同曲 → 不早退，走网络解析
        let mismatchSearch = BiliFakeSearch()
        let original = cand("雨爱", artists: ["杨丞琳"], album: "Rainie & Love",
                            duration: 240, platform: .kuwo, raw: "kw-net")
        await mismatchSearch.set(query: "雨爱 杨丞琳", songs: [original])
        let mismatchCache = FakeCache()
        await mismatchCache.set(url: URL(fileURLWithPath: "/tmp/bili-bad.mp3"),
                                identity: RecordingRef(title: "完全不同的歌", artists: ["别人"],
                                                       duration: 200),
                                for: row.id)
        let mismatchResolver = makeResolver(mismatchSearch, cache: mismatchCache)
        let networkSeed = try success(await mismatchResolver.seed(for: row, before: overallDeadline()))
        XCTAssertEqual(networkSeed.platform, .kuwo)
        XCTAssertEqual(networkSeed.platformID, "kw-net")
        let mismatchCalls = await mismatchSearch.callCount()
        XCTAssertEqual(mismatchCalls, 1, "缓存 identity 不同曲 → 不采用；正常网络解析")

        // ④ 无本地/无缓存 → 正常搜索（之前已覆盖；这里确认不误早退）
        let plainSearch = BiliFakeSearch()
        await plainSearch.set(query: "雨爱 杨丞琳", songs: [original])
        let plain = makeResolver(plainSearch, local: FakeLocal(), cache: FakeCache())
        _ = try success(await plain.seed(for: row, before: overallDeadline()))
        let plainCalls = await plainSearch.callCount()
        XCTAssertEqual(plainCalls, 1)
    }

    // MARK: - 不写搜索历史（真实 SearchEngine + SearchRescue）

    func testNoSearchHistoryWritten() async throws {
        let album = "TVアニメ「進撃の巨人」オリジナルサウンドトラック"
        let candidate = SearchCandidate(platform: .qq, platformID: "qq-1",
                                        title: "Call your name",
                                        artists: ["澤野弘之", "mpi", "CASG"],
                                        album: album, duration: 250, coverURL: nil,
                                        platformRank: 0)
        let adapter: any SearchAdapting = BiliStubAdapter(candidates: [candidate])
        let history = BiliHistory()
        let searchEngine = SearchEngine(adapters: [adapter], history: history)
        let row = makeRow("MA9301", title: "Call your name", singer: "澤野弘之,mpi,CASG",
                          album: album)
        let resolver = BilibiliSeedResolver(search: searchEngine, diagnostics: FakeDiagnostics())
        let seed = try success(await resolver.seed(for: row, before: overallDeadline()))
        XCTAssertEqual(seed.platform, .qq)
        XCTAssertEqual(seed.platformID, "qq-1")
        let afterResolve = await history.keywords()
        XCTAssertTrue(afterResolve.isEmpty, "B 站解析搜索不写用户搜索历史")

        // UI 主动搜索（默认 recordHistory=true）仍写历史
        let userOutcome = await searchEngine.search(SearchRequest(text: "用户搜索"))
        XCTAssertEqual(userOutcome.request.recordHistory, true)
        let afterUser = await history.keywords()
        XCTAssertEqual(afterUser, ["用户搜索"])

        // 显式 recordHistory:false 不写
        _ = await searchEngine.search(SearchRequest(text: "自动补搜", recordHistory: false))
        let afterAuto = await history.keywords()
        XCTAssertEqual(afterAuto, ["用户搜索"])

        // SearchRescue 自动补源（跨平台）也不写历史
        let rescueSeed = TrackSeed(platform: .kuwo, platformID: "kw-1",
                                   title: "Call your name",
                                   artists: ["澤野弘之", "mpi", "CASG"], album: album,
                                   duration: 250, coverURL: nil)
        let rescue = SearchRescue(search: searchEngine)
        let targets = await rescue.rescueTargets(for: rescueSeed,
                                                 before: Deadline.after(.seconds(8)))
        XCTAssertEqual(targets.count, 1, "跨平台补源仍按身份闸+≤12s 选出同录音")
        XCTAssertEqual(targets.first?.display.platform, .qq)
        let afterRescue = await history.keywords()
        XCTAssertEqual(afterRescue, ["用户搜索"], "SearchRescue 不写搜索历史（S1 遗留修复）")
    }

    // MARK: - 诊断

    func testDiagnosticsRecorded() async throws {
        let search = BiliFakeSearch()
        let diagnostics = FakeDiagnostics()
        let row = makeRow("MA9401", title: "雨爱", singer: "杨丞琳", album: "Rainie & Love")
        let original = cand("雨爱", artists: ["杨丞琳"], album: "Rainie & Love",
                            duration: 240, platform: .kuwo, raw: "kw-diag")
        await search.set(query: "雨爱 杨丞琳", songs: [original])
        let resolver = makeResolver(search, diagnostics: diagnostics)
        _ = try success(await resolver.seed(for: row, before: overallDeadline()))
        _ = try success(await resolver.seed(for: row, before: overallDeadline()))
        let events = diagnostics.recorded
        XCTAssertTrue(events.contains { $0.hasPrefix("bili.seed.resolved") })
        XCTAssertTrue(events.contains { $0.hasPrefix("bili.seed.hit") })
    }
}
