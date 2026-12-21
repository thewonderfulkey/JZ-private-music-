import XCTest
import JZCore
@testable import JZDomain

/// M8-6 IMP（T6 投影/模块）：
/// - `DiscoverSectionContent.myPlaylists` 载荷（`ImportedPlaylistSummary` 轻量投影，不落日缓存）；
/// - `.myPlaylists` loader 顺序 = D-09（最近播放后 / 最新单曲前）；
/// - 空/失败/加载中由策略表隐藏（不占位、不造标题/失败行）；
/// - 本地 section 每次自动加载/重试/刷新都重读（不因当日缓存跳过）。
/// 固定时钟（文件级常量：避免 `@Sendable` 闭包捕获非 Sendable 的 XCTestCase 实例）。
private let discoverMyPlaylistsFixedNow = Date(timeIntervalSince1970: 1_800_000_000)

final class DiscoverMyPlaylistsTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        return calendar
    }()

    // MARK: - 夹具

    private func summary(_ index: Int, platform: MusicPlatform = .qq) -> ImportedPlaylistSummary {
        ImportedPlaylistSummary(
            id: "\(platform.rawValue)_demo-\(index)",
            platform: platform.rawValue,
            name: "Demo 我的歌单 \(String(format: "%03d", index))",
            creator: "Demo 用户",
            coverURL: nil,
            songCount: index + 1
        )
    }

    private func track(_ raw: String, title: String, artist: String = "Demo 歌手",
                       platform: MusicPlatform = .qq) -> Track {
        Track(platform: platform.rawValue, platformID: raw, name: title, singer: artist,
              album: "Demo 专辑", duration: 200, picURL: nil)
    }

    private func displayed(_ raw: String, title: String) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: MusicPlatform.qq.rawValue, raw: raw),
                       title: title, artists: ["Demo 歌手"], album: "Demo 专辑",
                       duration: 200, coverURL: nil, platform: .qq)
    }

    private func loader(_ id: DiscoverSectionID,
                        _ handler: @escaping @Sendable (Bool) async -> Result<DiscoverSectionContent, AppFailure>)
        -> DiscoverSectionLoader {
        DiscoverSectionLoader(id: id) { force in await handler(force) }
    }

    // MARK: - 1. 载荷 / Codable / 投影

    func testMyPlaylistsContentRoundTripAndEmptySemantics() throws {
        let summaries = [summary(1), summary(2, platform: .netease)]
        let content = DiscoverSectionContent.myPlaylists(summaries)
        XCTAssertEqual(content.sectionID, .myPlaylists)
        XCTAssertEqual(content.kind, "myPlaylists")
        XCTAssertFalse(content.isEmpty, "非空歌单投影不应判空")
        XCTAssertTrue(DiscoverSectionContent.myPlaylists([]).isEmpty, "空数组应判空（策略表据此隐藏）")
        XCTAssertEqual(DiscoverSectionContent.myPlaylists([]).sectionID, .myPlaylists)

        // 与发现缓存同形的 Codable：`{"kind":"myPlaylists","payload":{"myPlaylists":[...]}}`
        let data = try JSONEncoder().encode(content)
        let json = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(json.contains("\"kind\":\"myPlaylists\""), "编码 kind 应为 myPlaylists：\(json)")
        XCTAssertTrue(json.contains("Demo 我的歌单 001"), "编码 payload 应含歌单投影：\(json)")
        let decoded = try JSONDecoder().decode(DiscoverSectionContent.self, from: data)
        XCTAssertEqual(decoded, content, "myPlaylists 载荷应可无损往返（避免运行期 encode 崩溃）")

        // 唯一来源：ImportedPlaylist.summary 投影（不是第二份真值）。
        let playlist = ImportedPlaylist(
            platform: MusicPlatform.qq.rawValue, sourceID: "100",
            name: "Demo 我的歌单 001", creator: "Demo 用户",
            cover: nil,
            songs: [track("100-1", title: "Demo 曲 001"), track("100-2", title: "Demo 曲 002")],
            importedAt: 1_800_000_000
        )
        let projected = playlist.summary
        XCTAssertEqual(projected.id, "qq_100")
        XCTAssertEqual(projected.name, "Demo 我的歌单 001")
        XCTAssertEqual(projected.platform, "qq")
        XCTAssertEqual(projected.songCount, 2)
        XCTAssertNil(projected.coverURL, "无歌单封面且曲目无封面 → nil（不造假）")
        XCTAssertEqual(projected.metaLine, "2 首 · QQ音乐 · Demo 用户")
        XCTAssertEqual(playlist.displayTracks.map(\.title), ["Demo 曲 001", "Demo 曲 002"])
    }

    // MARK: - 2. D-09 顺序：最近播放后 / 最新单曲前

    func testMyPlaylistsAppearsBetweenRecentPlaysAndNewReleases() async {
        let mine = [summary(1), summary(2, platform: .netease)]
        let recentTracks = [displayed("r-1", title: "Demo 最近 001")]
        let releases = [DiscoverRelease(track: displayed("n-1", title: "Demo 新歌 001"),
                                        releaseDate: "2026-12-15")]
        let chart = KuwoChartPage(publishedDate: "2026-12-15",
                                  songs: [displayed("k-1", title: "Demo 热歌 001")])
        // 乱序注册：输出顺序只由 D-09 策略表决定。
        let loaders = [
            loader(.newReleases) { _ in .success(.newReleases(releases)) },
            loader(.kuwoHot) { _ in .success(.kuwoHot(chart)) },
            loader(.myPlaylists) { _ in .success(.myPlaylists(mine)) },
            loader(.recentPlays) { _ in .success(.recentPlays(recentTracks)) },
        ]
        let engine = DiscoverFeedEngine(loaders: loaders, now: { discoverMyPlaylistsFixedNow },
                                        calendar: calendar)
        let loaderIDs = engine.loaderIDs
        XCTAssertEqual(loaderIDs, [.recentPlays, .myPlaylists, .newReleases, .kuwoHot],
                       "我的歌单位于最近播放后、最新单曲前（D-09）")

        await engine.loadIfNeeded()
        let snapshot = await engine.snapshot()
        XCTAssertEqual(snapshot.sections.map(\.sectionID),
                       [.recentPlays, .myPlaylists, .newReleases, .kuwoHot])
        XCTAssertEqual(snapshot.visibleSections.map(\.sectionID),
                       [.recentPlays, .myPlaylists, .newReleases, .kuwoHot])
        let section = snapshot.visibleSections.first { $0.sectionID == .myPlaylists }
        XCTAssertEqual(section?.display, .content(notice: nil), "非空 → 内容态（无旧内容提示）")
        XCTAssertEqual(section?.state, .loaded(.myPlaylists(mine)), "载荷 = 引擎 summaries 投影")
    }

    // MARK: - 3. 空 / 失败 / 加载中 → 隐藏（不占位、不造失败行）

    func testMyPlaylistsEmptyFailureAndLoadingAreHidden() async {
        let rule = DiscoverPolicies.rule(for: .myPlaylists)
        XCTAssertFalse(rule.cachesDaily, "我的歌单是本地 section：不写日缓存")
        XCTAssertEqual(rule.loading, .hidden)
        XCTAssertEqual(rule.empty, .hidden)
        XCTAssertEqual(rule.failure, .hidden)

        // 加载中（无缓存首帧）：策略表直接隐藏，不闪骨架/占位。
        let initial = DiscoverFeedEngine.initialSnapshot(
            loaderIDs: [.recentPlays, .myPlaylists, .newReleases], primed: [:])
        let initialSection = initial.sections.first { $0.sectionID == .myPlaylists }
        XCTAssertEqual(initialSection?.display, .hidden, "加载中隐藏（不闪骨架/占位）")
        XCTAssertFalse(initial.visibleSections.contains { $0.sectionID == .myPlaylists })

        // 空列表：隐藏。
        let emptyEngine = DiscoverFeedEngine(
            loaders: [loader(.myPlaylists) { _ in .success(.myPlaylists([])) }],
            now: { discoverMyPlaylistsFixedNow }, calendar: calendar)
        await emptyEngine.loadIfNeeded()
        let emptySnap = await emptyEngine.snapshot()
        XCTAssertEqual(emptySnap.sections.first?.display, .hidden, "空→隐藏（不占位、无标题）")
        XCTAssertTrue(emptySnap.visibleSections.isEmpty)

        // 读取失败：隐藏（不露失败行/不造假）。
        let failEngine = DiscoverFeedEngine(
            loaders: [loader(.myPlaylists) { _ in .failure(.offline) }],
            now: { discoverMyPlaylistsFixedNow }, calendar: calendar)
        await failEngine.loadIfNeeded()
        let failSnap = await failEngine.snapshot()
        XCTAssertEqual(failSnap.sections.first?.display, .hidden, "失败→隐藏（不造标题/占位/失败行）")
        XCTAssertTrue(failSnap.visibleSections.isEmpty)
        XCTAssertNotEqual(failSnap.sections.first?.display, .failure(reason: FailureCopy.message(for: .offline)))
    }

    // MARK: - 4. 本地 section：每次自动加载/重试/刷新都重读（不因当日缓存跳过）

    func testMyPlaylistsReloadsOnEveryAutomaticLoadRetryAndRefresh() async {
        let counter = MyPlaylistsLoadCounter()
        let mine = [summary(1)]
        let engine = DiscoverFeedEngine(
            loaders: [loader(.myPlaylists) { _ in
                await counter.increment()
                return .success(.myPlaylists(mine))
            }],
            now: { discoverMyPlaylistsFixedNow }, calendar: calendar)

        await engine.loadIfNeeded()
        await engine.loadIfNeeded() // 同一天第二次自动加载：本地 section 仍重读
        await engine.retry(.myPlaylists)
        await engine.refreshAll()
        let count = await counter.value
        XCTAssertEqual(count, 4, "本地 section（cachesDaily=false）每次自动加载/重试/刷新都应重读（不跳过）")

        // 失败 → 重试成功：失败隐藏态 → 内容出现（不保留旧失败）。
        let failOnce = MyPlaylistsFailOnceBox()
        let recoverEngine = DiscoverFeedEngine(
            loaders: [loader(.myPlaylists) { _ in
                if await failOnce.consumeFirstFailure() { return .failure(.offline) }
                return .success(.myPlaylists(mine))
            }],
            now: { discoverMyPlaylistsFixedNow }, calendar: calendar)
        await recoverEngine.loadIfNeeded()
        let failed = await recoverEngine.snapshot()
        XCTAssertEqual(failed.sections.first?.display, .hidden)
        await recoverEngine.retry(.myPlaylists)
        let recovered = await recoverEngine.snapshot()
        XCTAssertEqual(recovered.sections.first?.display, .content(notice: nil),
                       "重试成功后我的歌单应出现（内容态）")
        XCTAssertEqual(recovered.visibleSections.map(\.sectionID), [.myPlaylists])
    }
}

// MARK: - 测试假件

private actor MyPlaylistsLoadCounter {
    private var count = 0
    func increment() { count += 1 }
    var value: Int { count }
}

private actor MyPlaylistsFailOnceBox {
    private var failed = false
    func consumeFirstFailure() -> Bool {
        if failed { return false }
        failed = true
        return true
    }
}
