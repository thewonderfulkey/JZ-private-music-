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

/// 可控的「恢复窗口等待器」：模型进入等待时挂起，测试确认状态后再放行。
private actor ArtistMoreSleeperGate {
    private var started: CheckedContinuation<Void, Never>?
    private var waiting: CheckedContinuation<Void, Error>?
    private var durations: [Duration] = []
    private var isSleeping = false

    func sleep(_ duration: Duration) async throws {
        durations.append(duration)
        isSleeping = true
        started?.resume()
        started = nil
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            waiting = continuation
        }
        isSleeping = false
    }

    func waitUntilSleeping() async {
        if isSleeping { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            started = continuation
        }
    }

    func release() {
        waiting?.resume()
        waiting = nil
    }

    func recordedDurations() -> [Duration] { durations }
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

    /// T34：模型拿到失败后必须保持 isLoadingMore、不提前置 moreFailure，
    /// 等满恢复窗口（10s）才把失败暴露给视图；否则页面会提前出现「刚才没取到，点重试」。
    func testLoadMoreKeepsLoadingAndHidesFailureUntilWindowEnds() async {
        let repository = ArtistMoreStubRepository(
            firstPage: [track("1"), track("2")],
            total: 70,
            secondPage: .failure(.httpStatus(429))
        )
        let gate = ArtistMoreSleeperGate()
        let model = ArtistDetailModel(
            artist: artist(),
            repository: repository,
            failureVisibilityWindow: .seconds(10),
            sleepForWindow: { duration in try await gate.sleep(duration) }
        )

        await model.start()
        XCTAssertEqual(model.tracks.count, 2)
        XCTAssertTrue(model.hasMore, "第 1 页应有下一页")

        let loading = Task { await model.loadMore() }
        await gate.waitUntilSleeping()

        XCTAssertTrue(model.isLoadingMore, "恢复窗口内保持页尾加载态")
        XCTAssertNil(model.moreFailure, "恢复窗口内不得把手动重试摆给用户")
        XCTAssertFalse(model.canShowMore, "窗口内不可重复点显示更多")
        let durations = await gate.recordedDurations()
        XCTAssertEqual(durations.count, 1, "只进入一次恢复窗口")
        let wait = durations.first ?? .zero
        XCTAssertGreaterThan(wait, .seconds(9), "等待剩余窗口（不重开一个 10s）")
        XCTAssertLessThanOrEqual(wait, .seconds(10), "从点击起封顶 10s 恢复窗口")

        await gate.release()
        await loading.value

        XCTAssertFalse(model.isLoadingMore, "窗口结束后收尾加载态")
        XCTAssertEqual(model.moreFailure, .httpStatus(429), "窗口结束后才暴露失败（429 只显示、不重试）")
        let pages = await repository.requestedPages
        XCTAssertEqual(pages, [1, 2], "只请求了第 1 页与第 2 页（无第二套重试循环）")
    }

    /// 成功路径不进入恢复窗口；追加下一页后清掉失败态。
    func testLoadMoreSuccessAppendsPageImmediately() async {
        let repository = ArtistMoreStubRepository(
            firstPage: [track("1"), track("2")],
            total: 70,
            secondPage: .success(ArtistSongPage(total: 70, items: [track("3")]))
        )
        let gate = ArtistMoreSleeperGate()
        let model = ArtistDetailModel(
            artist: artist(),
            repository: repository,
            failureVisibilityWindow: .seconds(10),
            sleepForWindow: { duration in try await gate.sleep(duration) }
        )
        await model.start()
        await model.loadMore()

        XCTAssertEqual(model.tracks.count, 3)
        XCTAssertFalse(model.isLoadingMore)
        XCTAssertNil(model.moreFailure)
        let durations = await gate.recordedDurations()
        XCTAssertTrue(durations.isEmpty, "成功不得等待恢复窗口")
    }
}
