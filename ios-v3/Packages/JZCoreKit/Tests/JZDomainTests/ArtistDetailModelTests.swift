import XCTest
import JZCore
@testable import JZDomain

/// 发现仓库的测试替身：只实现本测试关心的歌手歌曲第 1 / 第 2 页，其余方法返回失败占位。
private actor ArtistMoreStubRepository: DiscoverRepositoryProtocol {
    private let firstPage: [DisplayedTrack]
    private let total: Int
    private let secondPage: Result<ArtistSongPage, AppFailure>
    private(set) var requestedPages: [Int] = []

    init(firstPage: [DisplayedTrack], total: Int,
         secondPage: Result<ArtistSongPage, AppFailure>) {
        self.firstPage = firstPage
        self.total = total
        self.secondPage = secondPage
    }

    func loadArtistSongs(artistID: String, page: Int, force: Bool) async -> Result<ArtistSongPage, AppFailure> {
        requestedPages.append(page)
        if page <= 1 {
            return .success(ArtistSongPage(total: total, items: firstPage))
        }
        return secondPage
    }

    func loadSection(_ id: DiscoverSectionID, force: Bool) async -> Result<DiscoverSectionContent, AppFailure> {
        .failure(.unknown("stub-section"))
    }

    func loadSquarePage(sort: PlaylistSquareSort, page: Int, force: Bool) async -> Result<PlaylistSquarePage, AppFailure> {
        .failure(.unknown("stub-square"))
    }

    func loadPlaylistDetail(id: String, force: Bool) async -> Result<KuwoPlaylistDetail, AppFailure> {
        .failure(.unknown("stub-detail"))
    }

    func loadArtistDirectory(category: Int, prefix: String, page: Int, force: Bool) async -> Result<ArtistPage, AppFailure> {
        .failure(.unknown("stub-artists"))
    }

    func loadArtistSearch(keyword: String) async -> Result<[ArtistSummary], AppFailure> {
        .failure(.unknown("stub-search"))
    }

    func loadChartSongs(force: Bool) async -> Result<[DisplayedTrack], AppFailure> {
        .failure(.unknown("stub-chart"))
    }

    func loadLatestSongs(force: Bool) async -> Result<[DiscoverRelease], AppFailure> {
        .failure(.unknown("stub-latest"))
    }

    func loadNeteaseChartSongs(force: Bool) async -> Result<[DisplayedTrack], AppFailure> {
        .failure(.unknown("stub-netease-chart"))
    }

    func loadNeteasePlaylistSquare(page: Int, force: Bool) async -> Result<PlaylistSquarePage, AppFailure> {
        .failure(.unknown("stub-netease-square"))
    }

    func loadNeteasePlaylistDetail(id: String, force: Bool) async -> Result<PlaylistDetail, AppFailure> {
        .failure(.unknown("stub-netease-detail"))
    }

    func loadBiliPeriods(kind: BiliChartKind, force: Bool) async -> Result<[BiliPeriod], AppFailure> {
        .failure(.unknown("stub-bili-periods"))
    }

    func loadBiliChartPage(kind: BiliChartKind, listID: Int?, force: Bool) async -> Result<BiliChartPage, AppFailure> {
        .failure(.unknown("stub-bili-chart"))
    }
}

@MainActor
final class ArtistDetailModelTests: XCTestCase {
    private func track(_ raw: String) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: MusicPlatform.kuwo.rawValue, raw: raw),
                       title: "歌 \(raw)", artists: ["测试歌手"], album: "",
                       duration: 200, coverURL: nil, platform: .kuwo)
    }

    private func artist() -> ArtistSummary {
        ArtistSummary(id: "42", name: "测试歌手", alias: nil, avatarURL: nil,
                      fans: 0, songCount: 70, albumCount: 0)
    }

    /// T40：加载更多失败必须**立即**把失败暴露给视图（不再人为等 10 秒假窗口）；
    /// 已载入内容保留；429 是硬失败（适配器不重试），模型层只请求一次第 2 页。
    func testLoadMoreFailureIsImmediateWithoutArtificialWait() async {
        let repository = ArtistMoreStubRepository(
            firstPage: [track("1"), track("2")],
            total: 70,
            secondPage: .failure(.httpStatus(429))
        )
        let model = ArtistDetailModel(artist: artist(), repository: repository)

        await model.start()
        XCTAssertEqual(model.tracks.count, 2)
        XCTAssertTrue(model.hasMore, "第 1 页应有下一页")

        let clock = ContinuousClock()
        let started = clock.now
        await model.loadMore()
        let elapsed = started.duration(to: clock.now)

        XCTAssertLessThan(elapsed, .seconds(1), "失败立即收尾，不等 10s 假窗口")
        XCTAssertFalse(model.isLoadingMore)
        XCTAssertEqual(model.moreFailure, .httpStatus(429), "失败立即暴露（429 只显示、不重试）")
        XCTAssertEqual(model.tracks.count, 2, "已载入内容保留")
        XCTAssertFalse(model.canShowMore, "失败态改由重试按钮承接，不重复发请求")
        let pages = await repository.requestedPages
        XCTAssertEqual(pages, [1, 2], "只请求了第 1 页与第 2 页（无第二套重试循环）")
    }

    /// 成功路径：追加下一页并清掉失败态（不等待、不多请求）。
    func testLoadMoreSuccessAppendsPageImmediately() async {
        let repository = ArtistMoreStubRepository(
            firstPage: [track("1"), track("2")],
            total: 70,
            secondPage: .success(ArtistSongPage(total: 70, items: [track("3")]))
        )
        let model = ArtistDetailModel(artist: artist(), repository: repository)
        await model.start()
        await model.loadMore()

        XCTAssertEqual(model.tracks.count, 3)
        XCTAssertFalse(model.isLoadingMore)
        XCTAssertNil(model.moreFailure)
        XCTAssertTrue(model.hasMore)
        let pages = await repository.requestedPages
        XCTAssertEqual(pages, [1, 2])
    }

    /// 失败后手动重试（retryMore）清掉失败态并重取同一页；成功才追加。
    func testRetryMoreReusesSamePageAndAppendsOnSuccess() async {
        let repository = ArtistMoreStubRepository(
            firstPage: [track("1"), track("2")],
            total: 70,
            secondPage: .success(ArtistSongPage(total: 70, items: [track("3")]))
        )
        let model = ArtistDetailModel(artist: artist(), repository: repository)
        await model.start()
        await model.loadMore()

        XCTAssertEqual(model.tracks.count, 3)
        XCTAssertFalse(model.isLoadingMore)
        XCTAssertNil(model.moreFailure)

        await model.loadMore()
        let pages = await repository.requestedPages
        XCTAssertEqual(pages, [1, 2, 3], "下一次显示更多取第 3 页")
    }
}
