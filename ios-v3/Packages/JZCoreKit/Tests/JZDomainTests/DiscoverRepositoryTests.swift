import XCTest
import JZCore
@testable import JZDomain

// MARK: - 远程源假件

struct SquareCall: Equatable, Sendable { let sort: PlaylistSquareSort; let page: Int }
struct DetailCall: Equatable, Sendable { let id: String; let limit: Int }
struct ArtistCall: Equatable, Sendable { let category: Int; let prefix: String; let page: Int }
struct ArtistSongCall: Equatable, Sendable { let artistID: String; let page: Int }
struct ArtistSearchCall: Equatable, Sendable { let keyword: String; let limit: Int }
struct NeteasePlaylistCall: Equatable, Sendable { let limit: Int; let offset: Int }
struct BiliCall: Equatable, Sendable { let kind: BiliChartKind; let listID: Int }

actor DiscoverFakeRemoteSource: DiscoverRemoteSourcing {
    private(set) var kuwoHotLimits: [Int] = []
    private(set) var latestLimits: [Int] = []
    private(set) var squareCalls: [SquareCall] = []
    private(set) var detailCalls: [DetailCall] = []
    private(set) var artistCalls: [ArtistCall] = []
    private(set) var artistSongCalls: [ArtistSongCall] = []
    private(set) var artistSearchCalls: [ArtistSearchCall] = []
    // S2
    private(set) var bannerCalls: Int = 0
    private(set) var neteaseHotLimits: [Int] = []
    private(set) var neteasePlaylistCalls: [NeteasePlaylistCall] = []
    private(set) var neteaseDetailCalls: [DetailCall] = []
    private(set) var biliPeriodCalls: [BiliChartKind] = []
    private(set) var biliChartCalls: [Int] = []

    private var kuwoHot: Result<KuwoChartPage, AppFailure>
    private var latest: Result<[DiscoverRelease], AppFailure>
    private var square: Result<PlaylistSquarePage, AppFailure>
    private var detail: Result<KuwoPlaylistDetail, AppFailure>
    private var artists: Result<ArtistPage, AppFailure>
    private var artistSongs: Result<ArtistSongPage, AppFailure>
    private var artistSearch: Result<[ArtistSummary], AppFailure>
    // S2
    private var banner: Result<[BannerItem], AppFailure>
    private var neteaseHot: Result<NeteaseChartPage, AppFailure>
    private var neteasePlaylists: Result<PlaylistSquarePage, AppFailure>
    private var neteaseDetail: Result<PlaylistDetail, AppFailure>
    /// nil = 按请求的 kind 返回内置夹具（hot 455 / creation 456）。
    private var biliPeriods: Result<[BiliPeriod], AppFailure>?
    private var biliChart: Result<[BiliChartItem], AppFailure>

    init(kuwoHot: Result<KuwoChartPage, AppFailure> = .success(discoverTestKuwoChartPage()),
         latest: Result<[DiscoverRelease], AppFailure> = .success(discoverTestLatestReleases()),
         square: Result<PlaylistSquarePage, AppFailure> = .success(discoverTestSquarePage()),
         detail: Result<KuwoPlaylistDetail, AppFailure> = .success(discoverTestPlaylistDetail()),
         artists: Result<ArtistPage, AppFailure> = .success(discoverTestArtistsPage()),
         artistSongs: Result<ArtistSongPage, AppFailure> = .success(discoverTestArtistSongs()),
         artistSearch: Result<[ArtistSummary], AppFailure> = .success(discoverTestArtistsPage().items),
         banner: Result<[BannerItem], AppFailure> = .success(discoverTestBannerItems()),
         neteaseHot: Result<NeteaseChartPage, AppFailure> = .success(discoverTestNeteaseHotPage()),
         neteasePlaylists: Result<PlaylistSquarePage, AppFailure> = .success(discoverTestNeteaseSquarePage()),
         neteaseDetail: Result<PlaylistDetail, AppFailure> = .success(discoverTestNeteasePlaylistDetail()),
         biliPeriods: Result<[BiliPeriod], AppFailure>? = nil,
         biliChart: Result<[BiliChartItem], AppFailure> = .success(discoverTestBiliItems())) {
        self.kuwoHot = kuwoHot
        self.latest = latest
        self.square = square
        self.detail = detail
        self.artists = artists
        self.artistSongs = artistSongs
        self.artistSearch = artistSearch
        self.banner = banner
        self.neteaseHot = neteaseHot
        self.neteasePlaylists = neteasePlaylists
        self.neteaseDetail = neteaseDetail
        self.biliPeriods = biliPeriods
        self.biliChart = biliChart
    }

    func setKuwoHot(_ result: Result<KuwoChartPage, AppFailure>) { kuwoHot = result }
    func setLatest(_ result: Result<[DiscoverRelease], AppFailure>) { latest = result }
    func setSquare(_ result: Result<PlaylistSquarePage, AppFailure>) { square = result }
    func setDetail(_ result: Result<KuwoPlaylistDetail, AppFailure>) { detail = result }
    func setArtists(_ result: Result<ArtistPage, AppFailure>) { artists = result }
    func setArtistSongs(_ result: Result<ArtistSongPage, AppFailure>) { artistSongs = result }
    func setArtistSearch(_ result: Result<[ArtistSummary], AppFailure>) { artistSearch = result }
    func setBanner(_ result: Result<[BannerItem], AppFailure>) { banner = result }
    func setNeteaseHot(_ result: Result<NeteaseChartPage, AppFailure>) { neteaseHot = result }
    func setNeteasePlaylists(_ result: Result<PlaylistSquarePage, AppFailure>) { neteasePlaylists = result }
    func setNeteaseDetail(_ result: Result<PlaylistDetail, AppFailure>) { neteaseDetail = result }
    func setBiliPeriods(_ result: Result<[BiliPeriod], AppFailure>) { biliPeriods = result }
    func setBiliChart(_ result: Result<[BiliChartItem], AppFailure>) { biliChart = result }

    var totalCalls: Int {
        kuwoHotLimits.count + latestLimits.count + squareCalls.count
            + detailCalls.count + artistCalls.count + artistSongCalls.count + artistSearchCalls.count
            + bannerCalls + neteaseHotLimits.count + neteasePlaylistCalls.count
            + neteaseDetailCalls.count + biliPeriodCalls.count + biliChartCalls.count
    }

    // S2 数据源方法

    func banners() async -> Result<[BannerItem], AppFailure> {
        bannerCalls += 1
        return banner
    }

    func neteaseHotChart(limit: Int) async -> Result<NeteaseChartPage, AppFailure> {
        neteaseHotLimits.append(limit)
        return neteaseHot
    }

    func neteasePlaylists(limit: Int, offset: Int) async -> Result<PlaylistSquarePage, AppFailure> {
        neteasePlaylistCalls.append(NeteasePlaylistCall(limit: limit, offset: offset))
        return neteasePlaylists
    }

    func artistSearch(keyword: String, limit: Int) async -> Result<[ArtistSummary], AppFailure> {
        artistSearchCalls.append(ArtistSearchCall(keyword: keyword, limit: limit))
        return artistSearch
    }

    func neteasePlaylistDetail(id: String, limit: Int) async -> Result<PlaylistDetail, AppFailure> {
        neteaseDetailCalls.append(DetailCall(id: id, limit: limit))
        return neteaseDetail
    }

    func biliPeriods(kind: BiliChartKind) async -> Result<[BiliPeriod], AppFailure> {
        biliPeriodCalls.append(kind)
        if let override = biliPeriods { return override }
        return .success(discoverTestBiliPeriods(kind: kind))
    }

    func biliChart(listID: Int) async -> Result<[BiliChartItem], AppFailure> {
        biliChartCalls.append(listID)
        return biliChart
    }

    func kuwoHotChart(limit: Int) async -> Result<KuwoChartPage, AppFailure> {
        kuwoHotLimits.append(limit)
        return kuwoHot
    }

    func latestReleases(limit: Int) async -> Result<[DiscoverRelease], AppFailure> {
        latestLimits.append(limit)
        return latest
    }

    func playlistSquare(sort: PlaylistSquareSort, page: Int) async -> Result<PlaylistSquarePage, AppFailure> {
        squareCalls.append(SquareCall(sort: sort, page: page))
        return square
    }

    func playlistDetail(id: String, limit: Int) async -> Result<KuwoPlaylistDetail, AppFailure> {
        detailCalls.append(DetailCall(id: id, limit: limit))
        return detail
    }

    func artists(category: Int, prefix: String, page: Int) async -> Result<ArtistPage, AppFailure> {
        artistCalls.append(ArtistCall(category: category, prefix: prefix, page: page))
        return artists
    }

    func artistSongs(artistID: String, page: Int) async -> Result<ArtistSongPage, AppFailure> {
        artistSongCalls.append(ArtistSongCall(artistID: artistID, page: page))
        return artistSongs
    }
}

// MARK: - DiscoverRepositoryTests（本地日缓存 / force / 详情 p1 缓存 / 写失败 / 损坏降级）

final class DiscoverRepositoryTests: XCTestCase {
    private let calendar = discoverTestCalendar()
    private let day1 = discoverTestDate(2026, 12, 15)
    private let day2 = discoverTestDate(2026, 12, 16)
    private let day3 = discoverTestDate(2026, 12, 17)
    private let day1Key = LocalDay(raw: "2026-12-15")
    private let day2Key = LocalDay(raw: "2026-12-16")

    private func makeRepo(_ source: DiscoverFakeRemoteSource, _ backing: DiscoverMemoryBacking,
                          _ diagnostics: DiscoverTestDiagnostics,
                          _ clock: DiscoverTestClock) -> DiscoverRepository {
        DiscoverRepository(source: source, backing: backing, diagnostics: diagnostics,
                           now: { clock.now }, calendar: calendar)
    }

    private func cache(_ backing: DiscoverMemoryBacking,
                       _ diagnostics: DiscoverTestDiagnostics) -> DiscoverCacheCodec {
        DiscoverCacheCodec(backing: backing, diagnostics: diagnostics)
    }

    private func successValue<T>(_ result: Result<T, AppFailure>,
                                 file: StaticString = #filePath, line: UInt = #line) -> T? {
        switch result {
        case .success(let value): return value
        case .failure(let failure):
            XCTFail("应成功，实际失败 \(failure)", file: file, line: line)
            return nil
        }
    }

    private func successContent(_ result: Result<DiscoverSectionContent, AppFailure>,
                                file: StaticString = #filePath, line: UInt = #line)
        -> DiscoverSectionContent? {
        successValue(result, file: file, line: line)
    }

    private func assertFailure<T>(_ result: Result<T, AppFailure>, _ expected: AppFailure,
                                  file: StaticString = #filePath, line: UInt = #line) {
        switch result {
        case .success: XCTFail("应失败 \(expected)，实际成功", file: file, line: line)
        case .failure(let failure): XCTAssertEqual(failure, expected, file: file, line: line)
        }
    }

    private func expectSection(_ repo: DiscoverRepository, _ id: DiscoverSectionID,
                               _ expected: DiscoverSectionContent, force: Bool = false,
                               file: StaticString = #filePath, line: UInt = #line) async {
        let result = await repo.loadSection(id, force: force)
        XCTAssertEqual(successContent(result, file: file, line: line), expected, file: file, line: line)
    }

    private func expectSquare(_ repo: DiscoverRepository, sort: PlaylistSquareSort, page: Int,
                              _ expected: PlaylistSquarePage, force: Bool = false,
                              file: StaticString = #filePath, line: UInt = #line) async {
        let result = await repo.loadSquarePage(sort: sort, page: page, force: force)
        XCTAssertEqual(successValue(result, file: file, line: line), expected, file: file, line: line)
    }

    private func expectPlaylistDetail(_ repo: DiscoverRepository, id: String,
                                      _ expected: KuwoPlaylistDetail, force: Bool = false,
                                      file: StaticString = #filePath, line: UInt = #line) async {
        let result = await repo.loadPlaylistDetail(id: id, force: force)
        XCTAssertEqual(successValue(result, file: file, line: line), expected, file: file, line: line)
    }

    private func expectArtists(_ repo: DiscoverRepository, category: Int, prefix: String, page: Int,
                               _ expected: ArtistPage, force: Bool = false,
                               file: StaticString = #filePath, line: UInt = #line) async {
        let result = await repo.loadArtistDirectory(category: category, prefix: prefix, page: page,
                                                    force: force)
        XCTAssertEqual(successValue(result, file: file, line: line), expected, file: file, line: line)
    }

    private func expectArtistSongs(_ repo: DiscoverRepository, artistID: String, page: Int,
                                   _ expected: ArtistSongPage, force: Bool = false,
                                   file: StaticString = #filePath, line: UInt = #line) async {
        let result = await repo.loadArtistSongs(artistID: artistID, page: page, force: force)
        XCTAssertEqual(successValue(result, file: file, line: line), expected, file: file, line: line)
    }

    private func expectChartSongs(_ repo: DiscoverRepository, _ expected: [DisplayedTrack],
                                  force: Bool = false,
                                  file: StaticString = #filePath, line: UInt = #line) async {
        let result = await repo.loadChartSongs(force: force)
        XCTAssertEqual(successValue(result, file: file, line: line), expected, file: file, line: line)
    }

    private func expectLatestSongs(_ repo: DiscoverRepository, _ expected: [DiscoverRelease],
                                   force: Bool = false,
                                   file: StaticString = #filePath, line: UInt = #line) async {
        let result = await repo.loadLatestSongs(force: force)
        XCTAssertEqual(successValue(result, file: file, line: line), expected, file: file, line: line)
    }

    private func expectSquareNetease(_ repo: DiscoverRepository, _ expected: PlaylistSquarePage,
                                     force: Bool = false,
                                     file: StaticString = #filePath, line: UInt = #line) async {
        let result = await repo.loadNeteasePlaylistSquare(page: 1, force: force)
        XCTAssertEqual(successValue(result, file: file, line: line), expected, file: file, line: line)
    }

    private func expectNeteaseDetail(_ repo: DiscoverRepository, id: String,
                                     _ expected: PlaylistDetail, force: Bool = false,
                                     file: StaticString = #filePath, line: UInt = #line) async {
        let result = await repo.loadNeteasePlaylistDetail(id: id, force: force)
        XCTAssertEqual(successValue(result, file: file, line: line), expected, file: file, line: line)
    }

    /// 取 B 站某一期并断言元信息与条数；`requireChartCall` 仅用于语义说明（请求计数由调用方断言）。
    private func expectBiliPage(_ repo: DiscoverRepository, kind: BiliChartKind, listID: Int?,
                                expectedPeriod: Int, expectedListID: Int,
                                force: Bool = false, requireChartCall: Bool = true,
                                file: StaticString = #filePath, line: UInt = #line) async {
        _ = requireChartCall
        let result = await repo.loadBiliChartPage(kind: kind, listID: listID, force: force)
        guard let page = successValue(result, file: file, line: line) else { return }
        XCTAssertEqual(page.kind, kind, file: file, line: line)
        XCTAssertEqual(page.period, expectedPeriod, file: file, line: line)
        XCTAssertEqual(page.listID, expectedListID, file: file, line: line)
        XCTAssertEqual(page.items, discoverTestBiliItems(), file: file, line: line)
    }

    // MARK: 首页 section

    func testSameDaySectionCacheSkipsSourceOnSecondColdStart() async {
        let backing = DiscoverMemoryBacking(); let diagnostics = DiscoverTestDiagnostics()
        let source = DiscoverFakeRemoteSource()
        let repo = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))

        await expectSection(repo, .artists, .artists(discoverTestArtistsPage()))
        await expectSection(repo, .newReleases, .newReleases(discoverTestLatestReleases()))
        await expectSection(repo, .kuwoHot, .kuwoHot(discoverTestKuwoChartPage()))
        await expectSection(repo, .playlistSquare, .playlistSquare(discoverTestSquarePage()))

        let artistCalls = await source.artistCalls; let latestLimits = await source.latestLimits
        let hotLimits = await source.kuwoHotLimits; let squareCalls = await source.squareCalls
        let calls = await source.totalCalls
        XCTAssertEqual(artistCalls, [ArtistCall(category: 0, prefix: "", page: 1)])
        XCTAssertEqual(latestLimits, [DiscoverLimits.latestPage], "最新单曲整取 latestPage=100")
        XCTAssertEqual(hotLimits, [DiscoverLimits.kuwoHotPage], "热歌榜整取 kuwoHotPage=100")
        XCTAssertEqual(squareCalls, [SquareCall(sort: .hot, page: 1)])
        XCTAssertEqual(calls, 4)
        XCTAssertEqual(backing.fileNames, ["section-artists.json", "section-newReleases.json",
                                           "section-kuwoHot.json", "section-playlistSquare.json"])
        let envelope = cache(backing, diagnostics).read(DiscoverSectionContent.self,
                                                         key: .section(.kuwoHot))
        XCTAssertEqual(envelope?.day, day1Key, "信封里写本地日")
        XCTAssertEqual(envelope?.payload, .kuwoHot(discoverTestKuwoChartPage()))

        // 同日第二次冷启动（新 repo 共用磁盘 backing）：零请求、内容一致
        let repo2 = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))
        await expectSection(repo2, .kuwoHot, .kuwoHot(discoverTestKuwoChartPage()))
        await expectSection(repo2, .artists, .artists(discoverTestArtistsPage()))
        await expectSection(repo2, .newReleases, .newReleases(discoverTestLatestReleases()))
        await expectSection(repo2, .playlistSquare, .playlistSquare(discoverTestSquarePage()))
        let callsAfter = await source.totalCalls
        XCTAssertEqual(callsAfter, 4, "同日缓存命中必须零请求")
    }

    func testForceBypassesCacheAndRewritesToday() async {
        let backing = DiscoverMemoryBacking(); let diagnostics = DiscoverTestDiagnostics()
        let source = DiscoverFakeRemoteSource()
        let repo = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))

        _ = await repo.loadSection(.kuwoHot, force: false)
        let updated = DiscoverSectionContent.kuwoHot(discoverTestKuwoChartPage(count: 5))
        await source.setKuwoHot(.success(discoverTestKuwoChartPage(count: 5)))
        await expectSection(repo, .kuwoHot, updated, force: true)
        let limits = await source.kuwoHotLimits
        XCTAssertEqual(limits.count, 2, "force 必须绕过当日缓存重新请求")
        let envelope = cache(backing, diagnostics).read(DiscoverSectionContent.self,
                                                         key: .section(.kuwoHot))
        XCTAssertEqual(envelope?.day, day1Key)
        XCTAssertEqual(envelope?.payload, updated, "force 成功仍写新缓存")

        let repo2 = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))
        await expectSection(repo2, .kuwoHot, updated)
        let limitsAfter = await source.kuwoHotLimits
        XCTAssertEqual(limitsAfter.count, 2, "force 写回后同日非 force 命中新缓存")
    }

    func testFailureAndEmptyAreNotCachedAndOldDayPreserved() async {
        let backing = DiscoverMemoryBacking(); let diagnostics = DiscoverTestDiagnostics()
        let source = DiscoverFakeRemoteSource()
        let repo = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))
        _ = await repo.loadSection(.kuwoHot, force: false)
        let cacheCodec = cache(backing, diagnostics)

        // 跨日：源失败 → 返回 failure；旧日缓存保留不动（不写失败、不删旧文件）
        await source.setKuwoHot(.failure(.offline))
        let repo2 = makeRepo(source, backing, diagnostics, DiscoverTestClock(day2))
        assertFailure(await repo2.loadSection(.kuwoHot, force: false), .offline)
        XCTAssertEqual(cacheCodec.read(DiscoverSectionContent.self, key: .section(.kuwoHot))?.day,
                       day1Key, "失败不覆盖旧日缓存")
        let callsAfterFail = await source.kuwoHotLimits
        XCTAssertEqual(callsAfterFail.count, 2)

        // force 失败同样不覆盖旧日缓存
        assertFailure(await repo2.loadSection(.kuwoHot, force: true), .offline)
        XCTAssertEqual(cacheCodec.read(DiscoverSectionContent.self, key: .section(.kuwoHot))?.day,
                       day1Key)
        let callsAfterForce = await source.kuwoHotLimits
        XCTAssertEqual(callsAfterForce.count, 3)

        // 空成功 → 返回 .success(空)、不写缓存（旧日文件仍保留）
        await source.setKuwoHot(.success(KuwoChartPage(publishedDate: nil, songs: [])))
        await expectSection(repo2, .kuwoHot, .kuwoHot(KuwoChartPage(publishedDate: nil, songs: [])))
        XCTAssertEqual(cacheCodec.read(DiscoverSectionContent.self, key: .section(.kuwoHot))?.day,
                       day1Key, "空结果不写缓存")

        // 无旧缓存 + 空成功 → 不建文件、下次仍打 source
        await source.setArtists(.success(ArtistPage(total: 0, items: [])))
        await expectSection(repo2, .artists, .artists(ArtistPage(total: 0, items: [])))
        XCTAssertNil(backing.storedData("section-artists.json"))
        _ = await repo2.loadSection(.artists, force: false)
        let artistCalls = await source.artistCalls
        XCTAssertEqual(artistCalls.count, 2, "空结果不缓存 → 下次仍取")
    }

    func testLoadSectionMappingAndNonRemoteSectionsReturnNotRemote() async {
        let backing = DiscoverMemoryBacking(); let diagnostics = DiscoverTestDiagnostics()
        let source = DiscoverFakeRemoteSource()
        let repo = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))

        _ = await repo.loadSection(.artists, force: false)
        _ = await repo.loadSection(.newReleases, force: false)
        _ = await repo.loadSection(.kuwoHot, force: false)
        _ = await repo.loadSection(.playlistSquare, force: false)
        let calls = await source.totalCalls
        XCTAssertEqual(calls, 4)

        // S2：banner / neteaseHot / bilibiliChart 成为远程 section（日缓存落盘；B 站 = periods + chart 两次请求）。
        await expectSection(repo, .banner, .banner(discoverTestBannerItems()))
        await expectSection(repo, .neteaseHot, .neteaseHot(discoverTestNeteaseHotPage()))
        await expectSection(repo, .bilibiliChart, .bilibiliChart(discoverTestBiliPage()))
        let callsAfterS2 = await source.totalCalls
        XCTAssertEqual(callsAfterS2, 8, "banner 1 + neteaseHot 1 + bili periods/chart 2")
        XCTAssertNotNil(backing.storedData("section-banner.json"))
        XCTAssertNotNil(backing.storedData("section-neteaseHot.json"))
        XCTAssertNotNil(backing.storedData("section-bilibiliChart.json"))
        XCTAssertNotNil(backing.storedData("bili-periods-hot.json"))
        XCTAssertNotNil(backing.storedData("bili-chart-455.json"))

        // 仅「最近播放 / 我的歌单」非远程（我的歌单依赖 IMP，未就绪不注册 loader）。
        let nonRemote: [DiscoverSectionID] = [.recentPlays, .myPlaylists]
        for id in nonRemote {
            assertFailure(await repo.loadSection(id, force: false),
                          .unknown("discover-not-remote"))
            assertFailure(await repo.loadSection(id, force: true),
                          .unknown("discover-not-remote"))
        }
        let callsAfter = await source.totalCalls
        XCTAssertEqual(callsAfter, 8, "非远程 section 不许打 source")
        XCTAssertNotNil(backing.storedData("section-artists.json"))
    }

    // MARK: - S2 Banner / 网易 / B 站 / 子行

    func testBannerSectionFiltersUnusableAndDoesNotCacheEmpty() async {
        let backing = DiscoverMemoryBacking(); let diagnostics = DiscoverTestDiagnostics()
        let source = DiscoverFakeRemoteSource()
        let repo = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))

        let unusableNoTarget = BannerItem(imageURL: "https://img.example/b1.jpg",
                                          title: "无目标", playlistID: nil)
        let unusableNoImage = BannerItem(imageURL: "  ", title: "无图", playlistID: "pl-2")
        let usable = BannerItem(imageURL: "https://img.example/b2.jpg",
                                title: "真实横幅", playlistID: "pl-3")
        await source.setBanner(.success([unusableNoTarget, usable, unusableNoImage]))

        await expectSection(repo, .banner, .banner([usable]))
        let firstCalls = await source.bannerCalls
        XCTAssertEqual(firstCalls, 1)
        XCTAssertNotNil(backing.storedData("section-banner.json"))
        // 同日再取走缓存，零请求
        await expectSection(repo, .banner, .banner([usable]))
        let cacheCalls = await source.bannerCalls
        XCTAssertEqual(cacheCalls, 1)

        // 全是不可用项 → 空内容、不写缓存（策略表 → 隐藏、不造假）
        let backing2 = DiscoverMemoryBacking(); let diagnostics2 = DiscoverTestDiagnostics()
        let source2 = DiscoverFakeRemoteSource()
        let repo2 = makeRepo(source2, backing2, diagnostics2, DiscoverTestClock(day1))
        await source2.setBanner(.success([unusableNoTarget, unusableNoImage]))
        await expectSection(repo2, .banner, .banner([]))
        XCTAssertNil(backing2.storedData("section-banner.json"))
        _ = await repo2.loadSection(.banner, force: false)
        let emptyCalls = await source2.bannerCalls
        XCTAssertEqual(emptyCalls, 2, "空结果不缓存 → 下次仍取")

        // 失败 → 原样 failure；不写缓存
        await source2.setBanner(.failure(.offline))
        assertFailure(await repo2.loadSection(.banner, force: true), .offline)
        XCTAssertNil(backing2.storedData("section-banner.json"))
    }

    func testNeteaseHotSectionSharedCacheBetweenModuleAndPage() async {
        let backing = DiscoverMemoryBacking(); let diagnostics = DiscoverTestDiagnostics()
        let source = DiscoverFakeRemoteSource()
        let repo = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))

        let page = discoverTestNeteaseHotPage(count: 100)
        await source.setNeteaseHot(.success(page))
        await expectSection(repo, .neteaseHot, .neteaseHot(page))
        let calls = await source.neteaseHotLimits
        XCTAssertEqual(calls, [DiscoverLimits.neteaseHotPage], "请求 100 首（模块取前 21）")

        // 整页与首页共用同一份 100 首缓存 → 零追加请求
        let songs = successValue(await repo.loadNeteaseChartSongs(force: false)) ?? []
        XCTAssertEqual(songs.count, 100)
        XCTAssertEqual(Array(songs.prefix(DiscoverLimits.neteaseHotModule)), Array(page.songs.prefix(21)))
        let callsAfterPage = await source.neteaseHotLimits
        XCTAssertEqual(callsAfterPage.count, 1, "模块与整页共用缓存")
        XCTAssertNotNil(backing.storedData("section-neteaseHot.json"))
    }

    func testNeteaseSquareAndDetailCacheDaily() async {
        let backing = DiscoverMemoryBacking(); let diagnostics = DiscoverTestDiagnostics()
        let source = DiscoverFakeRemoteSource()
        let repo = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))

        // 网易歌单广场：p1 日缓存（v2 文件名；旧 30 张缓存不复用）
        await expectSquareNetease(repo, discoverTestNeteaseSquarePage())
        let squareCalls = await source.neteasePlaylistCalls
        XCTAssertEqual(squareCalls, [NeteasePlaylistCall(limit: DiscoverLimits.neteasePlaylistLimit,
                                                         offset: 0)])
        XCTAssertNotNil(backing.storedData("square-netease-v2-p1.json"))
        XCTAssertNil(backing.storedData("square-netease-p1.json"), "旧 30 张缓存不再复用")
        await expectSquareNetease(repo, discoverTestNeteaseSquarePage())
        let squareCallsAfter = await source.neteasePlaylistCalls
        XCTAssertEqual(squareCallsAfter.count, 1, "同日命中缓存")

        // 网易歌单详情：日缓存
        await expectNeteaseDetail(repo, id: "ne-1", discoverTestNeteasePlaylistDetail(id: "ne-1"))
        let detailCalls = await source.neteaseDetailCalls
        XCTAssertEqual(detailCalls, [DetailCall(id: "ne-1",
                                                limit: DiscoverLimits.neteasePlaylistDetailSongs)])
        XCTAssertEqual(DiscoverLimits.neteasePlaylistDetailSongs, ImportPolicies.maxSongs,
                       "网易歌单详情取满导入上限（1000），不沿用酷我详情 100 上限")
        XCTAssertNotNil(backing.storedData("netease-playlist-v2-ne-1.json"))
        XCTAssertNil(backing.storedData("netease-playlist-ne-1.json"),
                     "旧 v1 详情缓存（可能只有截断的前 10 首）不复用")
        await expectNeteaseDetail(repo, id: "ne-1", discoverTestNeteasePlaylistDetail(id: "ne-1"))
        let detailCallsAfter = await source.neteaseDetailCalls
        XCTAssertEqual(detailCallsAfter.count, 1, "同日命中缓存")

        // 跨日：广场/详情重取（新的一天新缓存）
        let repo2 = makeRepo(source, backing, diagnostics, DiscoverTestClock(day2))
        await expectSquareNetease(repo2, discoverTestNeteaseSquarePage())
        await expectNeteaseDetail(repo2, id: "ne-1", discoverTestNeteasePlaylistDetail(id: "ne-1"))
        let squareCallsDay2 = await source.neteasePlaylistCalls
        let detailCallsDay2 = await source.neteaseDetailCalls
        XCTAssertEqual(squareCallsDay2.count, 2)
        XCTAssertEqual(detailCallsDay2.count, 2)

        // 空 id → failure（不打 source）
        assertFailure(await repo2.loadNeteasePlaylistDetail(id: "  ", force: false),
                      .unknown("netease-detail-id-empty"))
        let detailCallsEmptyID = await source.neteaseDetailCalls
        XCTAssertEqual(detailCallsEmptyID.count, 2)
    }

    func testBiliChartNewPeriodAutoSwitchesAndCachesByListID() async {
        let backing = DiscoverMemoryBacking(); let diagnostics = DiscoverTestDiagnostics()
        let source = DiscoverFakeRemoteSource()
        let repo = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))

        // 首日：全站榜最新期 455 / 第 234 期；期数索引 + 榜单各一次请求，按 listID 落盘
        await expectSection(repo, .bilibiliChart, .bilibiliChart(discoverTestBiliPage()))
        let periodCalls1 = await source.biliPeriodCalls
        let chartCalls1 = await source.biliChartCalls
        XCTAssertEqual(periodCalls1, [.hot])
        XCTAssertEqual(chartCalls1, [455])
        XCTAssertEqual(backing.storedData("bili-periods-hot.json") != nil, true)
        XCTAssertEqual(backing.storedData("bili-chart-455.json") != nil, true)

        // 同日再取：section 日缓存命中 → 零请求
        await expectSection(repo, .bilibiliChart, .bilibiliChart(discoverTestBiliPage()))
        let periodCalls2 = await source.biliPeriodCalls
        let chartCalls2 = await source.biliChartCalls
        XCTAssertEqual(periodCalls2.count, 1)
        XCTAssertEqual(chartCalls2.count, 1)

        // 二创榜：独立期数索引 + 按 listID 缓存（456）
        await expectBiliPage(repo, kind: .creation, listID: nil, expectedPeriod: 56,
                             expectedListID: 456)
        let periodCalls3 = await source.biliPeriodCalls
        let chartCalls3 = await source.biliChartCalls
        XCTAssertEqual(periodCalls3, [.hot, .creation])
        XCTAssertEqual(chartCalls3, [455, 456])
        XCTAssertEqual(backing.storedData("bili-chart-456.json") != nil, true)

        // 跨日 + 新期上线（全站 457 / 第 235 期）：自动换新期；旧期 455 仍按 listID 命中缓存
        let newPeriod = BiliPeriod(listID: 457, period: 235,
                                   publishedAt: discoverTestDate(2026, 12, 11, hour: 18),
                                   year: 2026)
        let oldPeriod = discoverTestBiliPeriods(kind: .hot)[0]
        await source.setBiliPeriods(.success([newPeriod, oldPeriod]))
        let repo2 = makeRepo(source, backing, diagnostics, DiscoverTestClock(day2))
        await expectSection(repo2, .bilibiliChart,
                            .bilibiliChart(BiliChartPage(kind: .hot, period: newPeriod,
                                                         items: discoverTestBiliItems(),
                                                         previousPublishedAt: oldPeriod.publishedAt)))
        let periodCalls4 = await source.biliPeriodCalls
        let chartCalls4 = await source.biliChartCalls
        XCTAssertEqual(periodCalls4.count, 3, "跨日重查 all_period 发现新期")
        XCTAssertEqual(chartCalls4, [455, 456, 457], "新期才取 music_list")
        XCTAssertEqual(backing.storedData("bili-chart-457.json") != nil, true)

        // 旧期 455：期数索引覆盖全部期 → 按 listID 命中缓存，不重取榜单
        await expectBiliPage(repo2, kind: .hot, listID: 455, expectedPeriod: 234,
                             expectedListID: 455, requireChartCall: false)
        let chartCalls5 = await source.biliChartCalls
        XCTAssertEqual(chartCalls5, [455, 456, 457], "旧期按 listID 命中缓存")

        // 未知 listID → failure（不打 source）
        assertFailure(await repo2.loadBiliChartPage(kind: .hot, listID: 999, force: false),
                      .unknown("bili-period-missing"))
        let chartCalls6 = await source.biliChartCalls
        XCTAssertEqual(chartCalls6.count, 3)

        // 下拉刷新（force）：期数索引与榜单都绕过缓存强制重取
        _ = await repo2.loadBiliChartPage(kind: .hot, listID: nil, force: true)
        let periodCalls7 = await source.biliPeriodCalls
        let chartCalls7 = await source.biliChartCalls
        XCTAssertEqual(periodCalls7.count, 4)
        XCTAssertEqual(chartCalls7, [455, 456, 457, 457])
    }

    func testBiliChartFailureNotCachedAndOldDayKept() async {
        let backing = DiscoverMemoryBacking(); let diagnostics = DiscoverTestDiagnostics()
        let source = DiscoverFakeRemoteSource()
        let repo = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))
        await expectSection(repo, .bilibiliChart, .bilibiliChart(discoverTestBiliPage()))

        // 跨日 + 期数索引失败：返回 failure；旧日缓存（section/bili-periods/bili-chart）保留不动
        await source.setBiliPeriods(.failure(.offline))
        let repo2 = makeRepo(source, backing, diagnostics, DiscoverTestClock(day2))
        assertFailure(await repo2.loadSection(.bilibiliChart, force: false), .offline)
        let codec = cache(backing, diagnostics)
        XCTAssertEqual(codec.read(DiscoverSectionContent.self, key: .section(.bilibiliChart))?.day,
                       day1Key, "失败不覆盖旧日 section 缓存")
        XCTAssertEqual(backing.storedData("bili-chart-455.json") != nil, true)

        // 期数索引成功但榜单失败：不写榜单缓存（旧 listID 缓存仍在）
        await source.setBiliPeriods(.success(discoverTestBiliPeriods(kind: .hot)))
        await source.setBiliChart(.failure(.timeout))
        // force 绕过 section 缓存，进入 periods(成功)→chart(失败)
        assertFailure(await repo2.loadSection(.bilibiliChart, force: true), .timeout)
        XCTAssertEqual(backing.storedData("bili-chart-455.json") != nil, true)
    }

    func testPrimeSubRowsReadsSharedNeteaseSquareCache() async {
        let backing = DiscoverMemoryBacking(); let diagnostics = DiscoverTestDiagnostics()
        let source = DiscoverFakeRemoteSource()
        let repo = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))
        await expectSquareNetease(repo, discoverTestNeteaseSquarePage())

        let codec = cache(backing, diagnostics)
        let primed = codec.primeSubRows()
        XCTAssertEqual(primed[.neteasePlaylists]?.day, day1Key)
        XCTAssertEqual(primed[.neteasePlaylists]?.items.count, 2,
                       "首页子行与广场网易来源共用 square-netease-v2-p1")
    }

    func testNeteaseSquarePageTwoUsesOffsetAndCachesPerPage() async {
        let backing = DiscoverMemoryBacking(); let diagnostics = DiscoverTestDiagnostics()
        let source = DiscoverFakeRemoteSource()
        let repo = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))
        let page2 = discoverTestNeteaseSquarePage()
        let result = await repo.loadNeteasePlaylistSquare(page: 2, force: false)
        guard case .success(let value) = result else {
            XCTFail("第 2 页应成功")
            return
        }
        XCTAssertEqual(value, page2)
        let calls = await source.neteasePlaylistCalls
        XCTAssertEqual(calls, [NeteasePlaylistCall(limit: DiscoverLimits.neteasePlaylistLimit,
                                                   offset: DiscoverLimits.neteasePlaylistLimit)],
                       "page 2 必须传 offset=100，不能再走 p1")
        XCTAssertNotNil(backing.storedData("square-netease-v2-p2.json"))
        // 同日第二页缓存命中
        _ = await repo.loadNeteasePlaylistSquare(page: 2, force: false)
        let cachedCalls = await source.neteasePlaylistCalls
        XCTAssertEqual(cachedCalls.count, 1, "同日第二页命中缓存")
    }

    // MARK: 歌单广场

    func testSquarePageHotP1ReusesSectionAndNewP1Caches() async {
        let backing = DiscoverMemoryBacking(); let diagnostics = DiscoverTestDiagnostics()
        let source = DiscoverFakeRemoteSource()
        let repo = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))

        await expectSquare(repo, sort: .hot, page: 1, discoverTestSquarePage())
        let calls1 = await source.squareCalls
        XCTAssertEqual(calls1, [SquareCall(sort: .hot, page: 1)])
        XCTAssertNotNil(backing.storedData("section-playlistSquare.json"), "hot p1 复用 section 键")
        XCTAssertNil(backing.storedData("square-hot-p1.json"))

        // 再取 hot p1 / 首页 section 均零请求
        await expectSquare(repo, sort: .hot, page: 1, discoverTestSquarePage())
        await expectSection(repo, .playlistSquare, .playlistSquare(discoverTestSquarePage()))
        let calls2 = await source.squareCalls
        XCTAssertEqual(calls2.count, 1)

        // new p1 独立按日缓存
        let newPage = discoverTestSquarePage(count: 2, total: 99, offset: 30)
        await source.setSquare(.success(newPage))
        await expectSquare(repo, sort: .new, page: 1, newPage)
        XCTAssertNotNil(backing.storedData("square-new-p1.json"))
        let calls3 = await source.squareCalls
        XCTAssertEqual(calls3, [SquareCall(sort: .hot, page: 1), SquareCall(sort: .new, page: 1)])

        // 同日第二次冷启动：hot p1 / new p1 均零请求
        let repo2 = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))
        await expectSquare(repo2, sort: .hot, page: 1, discoverTestSquarePage())
        await expectSquare(repo2, sort: .new, page: 1, newPage)
        let calls4 = await source.squareCalls
        XCTAssertEqual(calls4.count, 2)

        // 跨日：两个 p1 都重取并覆盖（各自写回自己键）
        let nextPage = discoverTestSquarePage(count: 2, total: 120, offset: 60)
        await source.setSquare(.success(nextPage))
        let repo3 = makeRepo(source, backing, diagnostics, DiscoverTestClock(day2))
        await expectSquare(repo3, sort: .new, page: 1, nextPage)
        await expectSquare(repo3, sort: .hot, page: 1, nextPage)
        let calls5 = await source.squareCalls
        XCTAssertEqual(Array(calls5.suffix(2)), [
            SquareCall(sort: .new, page: 1), SquareCall(sort: .hot, page: 1),
        ])
        let cacheCodec = cache(backing, diagnostics)
        XCTAssertEqual(cacheCodec.read(PlaylistSquarePage.self, key: .squarePage(.new, page: 1))?.day,
                       day2Key)
        XCTAssertEqual(cacheCodec.read(DiscoverSectionContent.self,
                                       key: .section(.playlistSquare))?.day, day2Key)

        // force 绕过当日缓存并写回
        let forcedPage = discoverTestSquarePage(count: 2, total: 200, offset: 90)
        await source.setSquare(.success(forcedPage))
        await expectSquare(repo3, sort: .new, page: 1, forcedPage, force: true)
        await expectSquare(repo3, sort: .hot, page: 1, forcedPage, force: true)
        let calls6 = await source.squareCalls
        XCTAssertEqual(calls6.count, 6)
        XCTAssertEqual(cacheCodec.read(PlaylistSquarePage.self, key: .squarePage(.new, page: 1))?.payload,
                       forcedPage)
        XCTAssertEqual(cacheCodec.read(DiscoverSectionContent.self,
                                       key: .section(.playlistSquare))?.payload,
                       .playlistSquare(forcedPage))
    }

    func testSquarePageBeyondFirstPageIsNeverCachedOrBlockedByForce() async {
        let backing = DiscoverMemoryBacking(); let diagnostics = DiscoverTestDiagnostics()
        let source = DiscoverFakeRemoteSource()
        let repo = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))
        let page2 = discoverTestSquarePage(count: 2, total: 100, offset: 30)
        await source.setSquare(.success(page2))

        await expectSquare(repo, sort: .hot, page: 2, page2)
        await expectSquare(repo, sort: .hot, page: 2, page2)
        await expectSquare(repo, sort: .hot, page: 2, page2, force: true)
        await expectSquare(repo, sort: .new, page: 2, page2)
        let calls = await source.squareCalls
        XCTAssertEqual(calls, [
            SquareCall(sort: .hot, page: 2), SquareCall(sort: .hot, page: 2),
            SquareCall(sort: .hot, page: 2), SquareCall(sort: .new, page: 2),
        ])
        XCTAssertTrue(backing.fileNames.isEmpty, "p≥2 一律不落盘")

        // page < 1 clamp 成 1：hot p1 仍复用 section 键
        await source.setSquare(.success(discoverTestSquarePage()))
        await expectSquare(repo, sort: .hot, page: 0, discoverTestSquarePage())
        let callsAfter = await source.squareCalls
        XCTAssertEqual(callsAfter.last, SquareCall(sort: .hot, page: 1))
        XCTAssertNotNil(backing.storedData("section-playlistSquare.json"))
    }

    // MARK: 歌单详情

    func testPlaylistDetailCachedByDayForceAndFailure() async {
        let backing = DiscoverMemoryBacking(); let diagnostics = DiscoverTestDiagnostics()
        let source = DiscoverFakeRemoteSource()
        let cacheCodec = cache(backing, diagnostics)
        let repo = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))

        await expectPlaylistDetail(repo, id: "9988", discoverTestPlaylistDetail())
        let calls1 = await source.detailCalls
        XCTAssertEqual(calls1, [DetailCall(id: "9988", limit: DiscoverLimits.playlistDetailPage)])
        XCTAssertNotNil(backing.storedData("playlist-9988.json"))

        // 同日冷启动零请求
        let repo2 = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))
        await expectPlaylistDetail(repo2, id: "9988", discoverTestPlaylistDetail())
        let calls2 = await source.detailCalls
        XCTAssertEqual(calls2.count, 1)

        // force 绕过并写回
        let updated = discoverTestPlaylistDetail(id: "9988", songCount: 5)
        await source.setDetail(.success(updated))
        await expectPlaylistDetail(repo2, id: "9988", updated, force: true)
        let calls3 = await source.detailCalls
        XCTAssertEqual(calls3.count, 2)
        XCTAssertEqual(cacheCodec.read(KuwoPlaylistDetail.self, key: .playlistDetail("9988"))?.payload,
                       updated)

        // 跨日重取并覆盖 day
        let day2Detail = discoverTestPlaylistDetail(id: "9988", songCount: 6)
        await source.setDetail(.success(day2Detail))
        let repo3 = makeRepo(source, backing, diagnostics, DiscoverTestClock(day2))
        await expectPlaylistDetail(repo3, id: "9988", day2Detail)
        XCTAssertEqual(cacheCodec.read(KuwoPlaylistDetail.self, key: .playlistDetail("9988"))?.day,
                       day2Key)

        // 失败不写、旧日缓存保留
        await source.setDetail(.failure(.timeout))
        let repo4 = makeRepo(source, backing, diagnostics, DiscoverTestClock(day3))
        assertFailure(await repo4.loadPlaylistDetail(id: "9988", force: false), .timeout)
        let still = cacheCodec.read(KuwoPlaylistDetail.self, key: .playlistDetail("9988"))
        XCTAssertEqual(still?.day, day2Key, "失败不覆盖旧日详情缓存")
        XCTAssertEqual(still?.payload, day2Detail)

        // force 失败同样不覆盖旧缓存
        let repoDay2 = makeRepo(source, backing, diagnostics, DiscoverTestClock(day2))
        assertFailure(await repoDay2.loadPlaylistDetail(id: "9988", force: true), .timeout)
        XCTAssertEqual(cacheCodec.read(KuwoPlaylistDetail.self, key: .playlistDetail("9988"))?.day,
                       day2Key)

        // 空详情（songs 空）→ .success、不写缓存
        let emptyDetail = KuwoPlaylistDetail(id: "empty", name: "空歌单", coverURL: nil,
                                             creator: "测试用户", totalSongCount: 0, playCount: 0,
                                             songs: [])
        await source.setDetail(.success(emptyDetail))
        await expectPlaylistDetail(repoDay2, id: "empty", emptyDetail)
        XCTAssertNil(backing.storedData("playlist-empty.json"))
        _ = await repoDay2.loadPlaylistDetail(id: "empty", force: false)
        let callsFinal = await source.detailCalls
        XCTAssertEqual(callsFinal.suffix(2), [
            DetailCall(id: "empty", limit: DiscoverLimits.playlistDetailPage),
            DetailCall(id: "empty", limit: DiscoverLimits.playlistDetailPage),
        ])
    }

    // MARK: 歌手大全 / 歌手页（仅 p1 缓存）

    func testArtistDirectoryCachesOnlyFirstPage() async {
        let backing = DiscoverMemoryBacking(); let diagnostics = DiscoverTestDiagnostics()
        let source = DiscoverFakeRemoteSource()
        let repo = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))

        await expectArtists(repo, category: 0, prefix: "", page: 1, discoverTestArtistsPage())
        let calls1 = await source.artistCalls
        XCTAssertEqual(calls1, [ArtistCall(category: 0, prefix: "", page: 1)])
        XCTAssertNotNil(backing.storedData("artists-all-hot-p1.json"))

        // 空 prefix 与「热门」同一个键：同日再取零请求
        await expectArtists(repo, category: 0, prefix: "热门", page: 1, discoverTestArtistsPage())
        let calls2 = await source.artistCalls
        XCTAssertEqual(calls2.count, 1, "artists-all-hot-p1 是唯一键")

        // 分类 + 字母
        let categoryPage = discoverTestArtistsPage(count: 5)
        await source.setArtists(.success(categoryPage))
        await expectArtists(repo, category: 11, prefix: "A", page: 1, categoryPage)
        XCTAssertNotNil(backing.storedData("artists-11-A-p1.json"))

        // 同日冷启动零请求
        let repo2 = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))
        await expectArtists(repo2, category: 0, prefix: "", page: 1, discoverTestArtistsPage())
        await expectArtists(repo2, category: 11, prefix: "A", page: 1, categoryPage)
        let calls3 = await source.artistCalls
        XCTAssertEqual(calls3.count, 2)

        // p≥2 不缓存（force 也不改变：始终直连 source）
        let p2 = discoverTestArtistsPage(count: 2)
        await source.setArtists(.success(p2))
        await expectArtists(repo2, category: 0, prefix: "", page: 2, p2)
        await expectArtists(repo2, category: 0, prefix: "", page: 2, p2, force: true)
        XCTAssertNil(backing.storedData("artists-all-hot-p2.json"), "p≥2 不落盘")
        let calls4 = await source.artistCalls
        XCTAssertEqual(Array(calls4.suffix(2)), [
            ArtistCall(category: 0, prefix: "", page: 2), ArtistCall(category: 0, prefix: "", page: 2),
        ])

        // force p1 绕过并写回
        let forcedPage = discoverTestArtistsPage(count: 7)
        await source.setArtists(.success(forcedPage))
        await expectArtists(repo2, category: 0, prefix: "", page: 1, forcedPage, force: true)

        // 跨日重取
        let day2Page = discoverTestArtistsPage(count: 9)
        await source.setArtists(.success(day2Page))
        let repo3 = makeRepo(source, backing, diagnostics, DiscoverTestClock(day2))
        await expectArtists(repo3, category: 11, prefix: "A", page: 1, day2Page)

        // 失败 / 空成功都不写缓存
        await source.setArtists(.failure(.offline))
        assertFailure(await repo3.loadArtistDirectory(category: 13, prefix: "B", page: 1,
                                                      force: false), .offline)
        XCTAssertNil(backing.storedData("artists-13-B-p1.json"))
        await source.setArtists(.success(ArtistPage(total: 0, items: [])))
        await expectArtists(repo3, category: 13, prefix: "B", page: 1,
                            ArtistPage(total: 0, items: []))
        XCTAssertNil(backing.storedData("artists-13-B-p1.json"))
        _ = await repo3.loadArtistDirectory(category: 13, prefix: "B", page: 1, force: false)
        let calls5 = await source.artistCalls
        XCTAssertEqual(Array(calls5.suffix(2)), [
            ArtistCall(category: 13, prefix: "B", page: 1),
            ArtistCall(category: 13, prefix: "B", page: 1),
        ], "空成功不缓存 → 下次仍取")
    }

    func testArtistSongsCachesEveryPageWithinDay() async {
        let backing = DiscoverMemoryBacking(); let diagnostics = DiscoverTestDiagnostics()
        let source = DiscoverFakeRemoteSource()
        let repo = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))

        await expectArtistSongs(repo, artistID: "42", page: 1, discoverTestArtistSongs())
        let calls1 = await source.artistSongCalls
        XCTAssertEqual(calls1, [ArtistSongCall(artistID: "42", page: 1)])
        XCTAssertNotNil(backing.storedData("artist-42-p1.json"))

        // T40：第 2 页也按日落盘；同一天再取第 2 页零请求（不再每点一次都打酷我）
        let page2 = discoverTestArtistSongs(artistID: "42", count: 3)
        await source.setArtistSongs(.success(page2))
        await expectArtistSongs(repo, artistID: "42", page: 2, page2)
        XCTAssertNotNil(backing.storedData("artist-42-p2.json"))
        let calls2 = await source.artistSongCalls
        XCTAssertEqual(calls2, [ArtistSongCall(artistID: "42", page: 1),
                                ArtistSongCall(artistID: "42", page: 2)])
        await expectArtistSongs(repo, artistID: "42", page: 2, page2)
        await expectArtistSongs(repo, artistID: "42", page: 1, discoverTestArtistSongs())
        let calls3 = await source.artistSongCalls
        XCTAssertEqual(calls3.count, 2, "同日两页都命中缓存，零新请求")

        // 同日冷启动零请求
        let repo2 = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))
        await expectArtistSongs(repo2, artistID: "42", page: 1, discoverTestArtistSongs())
        await expectArtistSongs(repo2, artistID: "42", page: 2, page2)
        let calls4 = await source.artistSongCalls
        XCTAssertEqual(calls4.count, 2)

        // force 绕过并写回
        let forcedSongs = discoverTestArtistSongs(artistID: "42", count: 4)
        await source.setArtistSongs(.success(forcedSongs))
        await expectArtistSongs(repo2, artistID: "42", page: 1, forcedSongs, force: true)
        let calls5 = await source.artistSongCalls
        XCTAssertEqual(calls5.last, ArtistSongCall(artistID: "42", page: 1))

        // 跨日重取
        let day2Songs = discoverTestArtistSongs(artistID: "42", count: 5)
        await source.setArtistSongs(.success(day2Songs))
        let repo3 = makeRepo(source, backing, diagnostics, DiscoverTestClock(day2))
        await expectArtistSongs(repo3, artistID: "42", page: 1, day2Songs)
        await expectArtistSongs(repo3, artistID: "42", page: 2, day2Songs)
        let calls6 = await source.artistSongCalls
        XCTAssertEqual(Array(calls6.suffix(3)), [
            ArtistSongCall(artistID: "42", page: 1),
            ArtistSongCall(artistID: "42", page: 1), ArtistSongCall(artistID: "42", page: 2),
        ])

        // 失败不缓存：重试仍打 source
        await source.setArtistSongs(.failure(.httpStatus(500)))
        assertFailure(await repo3.loadArtistSongs(artistID: "77", page: 1, force: false),
                      .httpStatus(500))
        XCTAssertNil(backing.storedData("artist-77-p1.json"))
        assertFailure(await repo3.loadArtistSongs(artistID: "77", page: 1, force: false),
                      .httpStatus(500))
        let calls7 = await source.artistSongCalls
        XCTAssertEqual(Array(calls7.suffix(2)), [
            ArtistSongCall(artistID: "77", page: 1), ArtistSongCall(artistID: "77", page: 1),
        ])
    }

    // MARK: 整页复用 section 缓存（热歌 / 最新单曲）

    func testChartAndLatestSongsReuseSectionCache() async {
        let backing = DiscoverMemoryBacking(); let diagnostics = DiscoverTestDiagnostics()
        let source = DiscoverFakeRemoteSource()
        let cacheCodec = cache(backing, diagnostics)
        let repo = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))

        await expectChartSongs(repo, discoverTestKuwoChartPage().songs)
        let hotLimits1 = await source.kuwoHotLimits
        XCTAssertEqual(hotLimits1, [DiscoverLimits.kuwoHotPage])
        await expectSection(repo, .kuwoHot, .kuwoHot(discoverTestKuwoChartPage()))
        let hotLimits2 = await source.kuwoHotLimits
        XCTAssertEqual(hotLimits2.count, 1, "整页与首页模块共用 section-kuwoHot 缓存")

        await expectLatestSongs(repo, discoverTestLatestReleases())
        let latestLimits1 = await source.latestLimits
        XCTAssertEqual(latestLimits1, [DiscoverLimits.latestPage])
        await expectSection(repo, .newReleases, .newReleases(discoverTestLatestReleases()))
        let latestLimits2 = await source.latestLimits
        XCTAssertEqual(latestLimits2.count, 1, "整页与首页模块共用 section-newReleases 缓存")

        // 同日冷启动零请求
        let repo2 = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))
        await expectChartSongs(repo2, discoverTestKuwoChartPage().songs)
        await expectLatestSongs(repo2, discoverTestLatestReleases())
        let hotLimits3 = await source.kuwoHotLimits; let latestLimits3 = await source.latestLimits
        XCTAssertEqual(hotLimits3.count, 1)
        XCTAssertEqual(latestLimits3.count, 1)

        // force 重取并写回
        await source.setKuwoHot(.success(discoverTestKuwoChartPage(count: 4)))
        await source.setLatest(.success(discoverTestLatestReleases(count: 4)))
        await expectChartSongs(repo2, discoverTestKuwoChartPage(count: 4).songs, force: true)
        await expectLatestSongs(repo2, discoverTestLatestReleases(count: 4), force: true)
        let hotLimits4 = await source.kuwoHotLimits; let latestLimits4 = await source.latestLimits
        XCTAssertEqual(hotLimits4.count, 2)
        XCTAssertEqual(latestLimits4.count, 2)
        let repo3 = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))
        await expectChartSongs(repo3, discoverTestKuwoChartPage(count: 4).songs)
        await expectLatestSongs(repo3, discoverTestLatestReleases(count: 4))
        XCTAssertEqual(hotLimits4.count, 2, "force 写回后同日命中新缓存")

        // 空 success：返回 .success([])，不写缓存、旧内容保留
        await source.setKuwoHot(.success(KuwoChartPage(publishedDate: nil, songs: [])))
        await source.setLatest(.success([]))
        await expectChartSongs(repo3, [], force: true)
        await expectLatestSongs(repo3, [], force: true)
        XCTAssertEqual(cacheCodec.read(DiscoverSectionContent.self, key: .section(.kuwoHot))?.payload,
                       .kuwoHot(discoverTestKuwoChartPage(count: 4)), "空成功不覆盖旧缓存")
        XCTAssertEqual(cacheCodec.read(DiscoverSectionContent.self,
                                       key: .section(.newReleases))?.payload,
                       .newReleases(discoverTestLatestReleases(count: 4)))
    }

    // MARK: 写失败 / 损坏降级 / 空内容

    func testWriteFailureDoesNotFailResultAndRecordsDiagnostics() async {
        let backing = DiscoverMemoryBacking(); let diagnostics = DiscoverTestDiagnostics()
        let source = DiscoverFakeRemoteSource()
        let repo = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))
        backing.setWriteFailure(.diskFull)

        await expectSection(repo, .kuwoHot, .kuwoHot(discoverTestKuwoChartPage()))
        XCTAssertNil(backing.storedData("section-kuwoHot.json"))
        XCTAssertTrue(diagnostics.contains("write-failed section-kuwoHot.json"))
        XCTAssertTrue(diagnostics.contains("diskFull"))

        // 没写进缓存 → 同日再取仍打 source，返回值仍成功
        await expectSection(repo, .kuwoHot, .kuwoHot(discoverTestKuwoChartPage()))
        let hotLimits = await source.kuwoHotLimits
        XCTAssertEqual(hotLimits.count, 2)

        // 详情同样：写失败不影响返回
        await source.setDetail(.success(discoverTestPlaylistDetail(id: "555")))
        await expectPlaylistDetail(repo, id: "555", discoverTestPlaylistDetail(id: "555"))
        XCTAssertTrue(diagnostics.contains("write-failed playlist-555.json"))
        XCTAssertNil(backing.storedData("playlist-555.json"))

        // 写恢复后正常命中
        backing.setWriteFailure(nil)
        await expectSection(repo, .kuwoHot, .kuwoHot(discoverTestKuwoChartPage()))
        XCTAssertNotNil(backing.storedData("section-kuwoHot.json"))
        let repo2 = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))
        _ = await repo2.loadSection(.kuwoHot, force: false)
        let hotLimitsFinal = await source.kuwoHotLimits
        XCTAssertEqual(hotLimitsFinal.count, 3, "写恢复后同日冷启动命中缓存")
    }

    func testCorruptAndOversizeCacheFallsBackToSource() async {
        let backing = DiscoverMemoryBacking(); let diagnostics = DiscoverTestDiagnostics()
        backing.seed(Data("not-json".utf8), fileName: "section-kuwoHot.json")
        backing.seed(Data(repeating: 0x20, count: DiscoverCacheLocation.maxSectionFileBytes + 1),
                     fileName: "section-artists.json")
        backing.seed(Data(repeating: 0x20, count: DiscoverCacheLocation.maxDetailFileBytes + 1),
                     fileName: "playlist-123.json")
        let source = DiscoverFakeRemoteSource()
        let repo = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))

        await expectSection(repo, .kuwoHot, .kuwoHot(discoverTestKuwoChartPage()))
        await expectSection(repo, .artists, .artists(discoverTestArtistsPage()))
        await expectPlaylistDetail(repo, id: "123", discoverTestPlaylistDetail())
        XCTAssertTrue(diagnostics.contains("decode-failed section-kuwoHot.json"))
        XCTAssertTrue(diagnostics.contains("oversize section-artists.json"))
        XCTAssertTrue(diagnostics.contains("oversize playlist-123.json"))
        let calls = await source.totalCalls
        XCTAssertEqual(calls, 3, "损坏/超大按 miss 重新取数，不崩")

        // 新数据覆盖损坏文件
        let cacheCodec = cache(backing, diagnostics)
        XCTAssertEqual(cacheCodec.read(DiscoverSectionContent.self, key: .section(.kuwoHot))?.payload,
                       .kuwoHot(discoverTestKuwoChartPage()))
        XCTAssertEqual(cacheCodec.read(DiscoverSectionContent.self, key: .section(.artists))?.payload,
                       .artists(discoverTestArtistsPage()))
        XCTAssertEqual(cacheCodec.read(KuwoPlaylistDetail.self, key: .playlistDetail("123"))?.payload,
                       discoverTestPlaylistDetail())
    }

    func testEmptyContentReturnsSuccessAndIsNotCached() async {
        let backing = DiscoverMemoryBacking(); let diagnostics = DiscoverTestDiagnostics()
        let source = DiscoverFakeRemoteSource(
            kuwoHot: .success(KuwoChartPage(publishedDate: nil, songs: [])),
            latest: .success([]),
            square: .success(PlaylistSquarePage(total: 0, items: [])),
            detail: .success(KuwoPlaylistDetail(id: "42", name: "空歌单", coverURL: nil,
                                                creator: "测试用户", totalSongCount: 0,
                                                playCount: 0, songs: [])),
            artists: .success(ArtistPage(total: 0, items: [])),
            artistSongs: .success(ArtistSongPage(total: 0, items: [])))
        let repo = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))

        await expectSection(repo, .kuwoHot, .kuwoHot(KuwoChartPage(publishedDate: nil, songs: [])))
        await expectChartSongs(repo, [])
        await expectSection(repo, .newReleases, .newReleases([]))
        await expectLatestSongs(repo, [])
        await expectSquare(repo, sort: .hot, page: 1, PlaylistSquarePage(total: 0, items: []))
        await expectSquare(repo, sort: .new, page: 1, PlaylistSquarePage(total: 0, items: []))
        await expectPlaylistDetail(repo, id: "42",
                                   KuwoPlaylistDetail(id: "42", name: "空歌单", coverURL: nil,
                                                      creator: "测试用户", totalSongCount: 0,
                                                      playCount: 0, songs: []))
        await expectArtists(repo, category: 0, prefix: "", page: 1, ArtistPage(total: 0, items: []))
        await expectArtistSongs(repo, artistID: "7", page: 1, ArtistSongPage(total: 0, items: []))

        XCTAssertTrue(backing.fileNames.isEmpty, "空内容一律不写缓存")
        let hotLimits = await source.kuwoHotLimits; let latestLimits = await source.latestLimits
        let squareCalls = await source.squareCalls; let detailCalls = await source.detailCalls
        let artistCalls = await source.artistCalls; let artistSongCalls = await source.artistSongCalls
        XCTAssertEqual(hotLimits.count, 2, "loadSection(.kuwoHot) + loadChartSongs 均无缓存 → 每次都取")
        XCTAssertEqual(latestLimits.count, 2)
        XCTAssertEqual(squareCalls.count, 2)
        XCTAssertEqual(detailCalls.count, 1)
        XCTAssertEqual(artistCalls.count, 1)
        XCTAssertEqual(artistSongCalls.count, 1)
    }

    func testArtistSearchRanksFuzzyResultsAndDoesNotCache() async {
        let backing = DiscoverMemoryBacking(); let diagnostics = DiscoverTestDiagnostics()
        let source = DiscoverFakeRemoteSource()
        let items = [
            ArtistSummary(id: "2", name: "周杰伦乐队", alias: nil, avatarURL: nil,
                          fans: 0, songCount: 10, albumCount: 0),
            ArtistSummary(id: "1", name: "周杰伦", alias: "Jay Chou", avatarURL: nil,
                          fans: 0, songCount: 1705, albumCount: 0),
            ArtistSummary(id: "3", name: "小周杰伦", alias: nil, avatarURL: nil,
                          fans: 0, songCount: 3, albumCount: 0),
        ]
        await source.setArtistSearch(.success(items))
        let repo = makeRepo(source, backing, diagnostics, DiscoverTestClock(day1))

        guard case .success(let ranked) = await repo.loadArtistSearch(keyword: "周杰伦") else {
            XCTFail("歌手搜索应成功")
            return
        }
        XCTAssertEqual(ranked.map(\.id), ["1"], "只保留最佳匹配分（旧版 rankProfiles 口径），不混入乐队/前缀噪声")
        let calls = await source.artistSearchCalls
        XCTAssertEqual(calls, [ArtistSearchCall(keyword: "周杰伦",
                                                limit: DiscoverLimits.artistSearchLimit)])
        XCTAssertTrue(backing.fileNames.isEmpty, "歌手搜索不写日缓存")

        guard case .failure(let failure) = await repo.loadArtistSearch(keyword: "  ") else {
            XCTFail("空词应失败（不发请求）")
            return
        }
        XCTAssertEqual(failure, .unknown("artist-search-empty"))
        let callsAfter = await source.artistSearchCalls
        XCTAssertEqual(callsAfter.count, 1, "空词不调用数据源")

        await source.setArtistSearch(.success([]))
        guard case .success(let empty) = await repo.loadArtistSearch(keyword: "不存在") else {
            XCTFail("服务端无匹配应为空结果")
            return
        }
        XCTAssertTrue(empty.isEmpty)
    }
}
