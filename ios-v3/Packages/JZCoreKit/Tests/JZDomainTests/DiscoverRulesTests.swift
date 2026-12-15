import XCTest
import Foundation
import JZCore
@testable import JZDomain

// MARK: - 测试夹具

private func makeTrack(_ raw: String, platform: MusicPlatform = .kuwo, title: String? = nil) -> DisplayedTrack {
    DisplayedTrack(
        id: TrackID(platform: platform.rawValue, raw: raw),
        title: title ?? "歌 \(raw)",
        artists: ["歌手"],
        album: "专辑",
        duration: 200,
        coverURL: nil,
        platform: platform)
}

private func makeRelease(_ raw: String, _ date: String?, platform: MusicPlatform = .kuwo,
                         title: String? = nil) -> DiscoverRelease {
    DiscoverRelease(track: makeTrack(raw, platform: platform, title: title), releaseDate: date)
}

private func makePlaylist(_ id: String, name: String? = nil) -> PlaylistSummary {
    PlaylistSummary(id: id, name: name ?? "歌单 \(id)", coverURL: nil,
                    creator: "创建者", songCount: 10, playCount: 100)
}

private func makeArtist(_ id: String, name: String? = nil) -> ArtistSummary {
    ArtistSummary(id: id, name: name ?? "歌手 \(id)", alias: nil, avatarURL: nil,
                  fans: 0, songCount: 0, albumCount: 0)
}

// MARK: - 最新单曲稳定排序（S1-7 / FR-HOME-008）

final class DiscoverLatestRulesTests: XCTestCase {
    func testOrderedSortsByReleaseDateDescendingWithStableSameDay() {
        let input = [
            makeRelease("1", "2026-11-17"),
            makeRelease("2", "2026-11-18"),
            makeRelease("3", "2026-11-18"),
            makeRelease("4", nil),
            makeRelease("5", "2026-11-16"),
            makeRelease("6", ""),
            makeRelease("7", "   "),
        ]
        let ordered = DiscoverLatestRules.ordered(input)
        XCTAssertEqual(ordered.map(\.track.id.raw), ["2", "3", "1", "5", "4", "6", "7"])
        XCTAssertEqual(ordered.map(\.releaseDate),
                       ["2026-11-18", "2026-11-18", "2026-11-17", "2026-11-16", nil, "", "   "],
                       "排序不改写原始 releaseDate（缺/空保持原值）")
        XCTAssertEqual(ordered[0].track.id, TrackID(platform: "kuwo", raw: "2"))
    }

    func testOrderedKeepsSameDayInputOrder() {
        // 同一天 5 条，故意不按 rid 顺序：必须保持输入相对顺序
        let input = [
            makeRelease("5", "2026-11-18"),
            makeRelease("1", "2026-11-18"),
            makeRelease("3", "2026-11-18"),
            makeRelease("2", "2026-11-18"),
            makeRelease("4", "2026-11-18"),
        ]
        let ordered = DiscoverLatestRules.ordered(input)
        XCTAssertEqual(ordered.map(\.track.id.raw), ["5", "1", "3", "2", "4"])
    }

    func testOrderedPutsMissingDatesLastKeepingRelativeOrder() {
        let input = [
            makeRelease("a", nil),
            makeRelease("b", "2026-11-10"),
            makeRelease("c", ""),
            makeRelease("d", "2026-11-12"),
            makeRelease("e", "  "),
            makeRelease("f", "2026-11-11"),
        ]
        let ordered = DiscoverLatestRules.ordered(input)
        XCTAssertEqual(ordered.map(\.track.id.raw), ["d", "f", "b", "a", "c", "e"])
    }

    func testOrderedDedupesByTrackIDKeepingFirstOccurrence() {
        let input = [
            makeRelease("1", "2026-11-10", title: "首现"),
            makeRelease("1", "2026-11-20", title: "重复同 TrackID"),
            makeRelease("2", "2026-11-15", platform: .kuwo),
            makeRelease("2", "2026-11-16", platform: .netease),
            makeRelease("1", "2026-11-20", platform: .qq, title: "异平台同 raw"),
        ]
        let ordered = DiscoverLatestRules.ordered(input)
        // TrackID = (platform, raw)：kuwo_1 的重复行被丢（保留首次出现），qq_1 / netease_2 算不同曲目
        XCTAssertEqual(ordered.map(\.track.id), [
            TrackID(platform: "qq", raw: "1"),
            TrackID(platform: "netease", raw: "2"),
            TrackID(platform: "kuwo", raw: "2"),
            TrackID(platform: "kuwo", raw: "1"),
        ])
        let kuwoOne = ordered.first { $0.track.id == TrackID(platform: "kuwo", raw: "1") }
        XCTAssertEqual(kuwoOne?.track.title, "首现")
        XCTAssertEqual(kuwoOne?.releaseDate, "2026-11-10")
    }

    func testOrderedEmptyAndAllMissing() {
        XCTAssertEqual(DiscoverLatestRules.ordered([]).count, 0)
        let input = [makeRelease("3", nil), makeRelease("1", ""), makeRelease("2", " ")]
        XCTAssertEqual(DiscoverLatestRules.ordered(input).map(\.track.id.raw), ["3", "1", "2"])
    }
}

// MARK: - 歌单广场分页（S1-9 / FR-HOME-010）

final class DiscoverSquarePagingTests: XCTestCase {
    func testMergeDedupesByIDPreservingOrder() {
        let existing = [makePlaylist("1"), makePlaylist("2")]
        let incoming = [
            makePlaylist("2", name: "重复 2 不应覆盖"),
            makePlaylist("3"),
            makePlaylist("3"),
            makePlaylist("4"),
        ]
        let merged = DiscoverSquarePaging.merge(existing: existing, incoming: incoming)
        XCTAssertEqual(merged.map(\.id), ["1", "2", "3", "4"])
        XCTAssertEqual(merged[1].name, "歌单 2", "同 id 保留先出现的条目")
        // existing 自身也去重
        let withDup = DiscoverSquarePaging.merge(
            existing: [makePlaylist("1"), makePlaylist("1"), makePlaylist("2")],
            incoming: [makePlaylist("2"), makePlaylist("3")])
        XCTAssertEqual(withDup.map(\.id), ["1", "2", "3"])
        XCTAssertEqual(DiscoverSquarePaging.merge(existing: [], incoming: []).map(\.id), [])
    }

    func testHasMoreBoundaries() {
        XCTAssertFalse(DiscoverSquarePaging.hasMore(loadedCount: 0, total: 0), "total 未知 → 不假装还有更多")
        XCTAssertTrue(DiscoverSquarePaging.hasMore(loadedCount: 0, total: 1754))
        XCTAssertTrue(DiscoverSquarePaging.hasMore(loadedCount: 30, total: 1754))
        XCTAssertTrue(DiscoverSquarePaging.hasMore(loadedCount: 1740, total: 1754))
        XCTAssertFalse(DiscoverSquarePaging.hasMore(loadedCount: 30, total: 30), "已载入 = 总数 → 到底")
        XCTAssertFalse(DiscoverSquarePaging.hasMore(loadedCount: 60, total: 30))
        XCTAssertFalse(DiscoverSquarePaging.hasMore(loadedCount: -1, total: 10))
        XCTAssertFalse(DiscoverSquarePaging.hasMore(loadedCount: 0, total: -5))
    }

    func testShouldRequestInitialPageAllowsUnknownTotal() {
        XCTAssertTrue(DiscoverSquarePaging.shouldRequest(page: 1, requested: [], loadedCount: 0, total: 0),
                      "首屏 total 还未知时也要允许请求第 1 页")
        XCTAssertFalse(DiscoverSquarePaging.shouldRequest(page: 1, requested: [1], loadedCount: 0, total: 0),
                       "同页不重发")
        XCTAssertTrue(DiscoverSquarePaging.shouldRequest(page: 1, requested: [], loadedCount: 0, total: 1754))
    }

    func testShouldRequestPreventsDuplicatePagesAndStopsAtEnd() {
        // 正常翻页：已载入 30 / 共 75，第 2 页未请求 → 允许
        XCTAssertTrue(DiscoverSquarePaging.shouldRequest(page: 2, requested: [1], loadedCount: 30, total: 75))
        // 第 2 页已请求过 → 不重发
        XCTAssertFalse(DiscoverSquarePaging.shouldRequest(page: 2, requested: [1, 2], loadedCount: 30, total: 75))
        // 已到底 → 不再请求
        XCTAssertFalse(DiscoverSquarePaging.shouldRequest(page: 2, requested: [1], loadedCount: 45, total: 45))
        XCTAssertFalse(DiscoverSquarePaging.shouldRequest(page: 3, requested: [1, 2], loadedCount: 75, total: 75))
        // 非法页号
        XCTAssertFalse(DiscoverSquarePaging.shouldRequest(page: 0, requested: [], loadedCount: 0, total: 75))
        XCTAssertFalse(DiscoverSquarePaging.shouldRequest(page: -1, requested: [], loadedCount: 0, total: 75))
    }

    func testFailedPageCanBeRetried() {
        // 模拟：第 2 页请求中（已记 requested）→ 不重发；失败后移除 → 允许重试
        var requested: Set<Int> = [1, 2]
        XCTAssertFalse(DiscoverSquarePaging.shouldRequest(page: 2, requested: requested, loadedCount: 30, total: 75))
        requested.remove(2)
        XCTAssertTrue(DiscoverSquarePaging.shouldRequest(page: 2, requested: requested, loadedCount: 30, total: 75))
    }

    func testPagingLoopMergesToTotal() {
        let page1 = (1...30).map { makePlaylist("p\($0)") }
        let page2 = (31...60).map { makePlaylist("p\($0)") }
        let page3 = (61...75).map { makePlaylist("p\($0)") }
        var items: [PlaylistSummary] = []
        var requested: Set<Int> = []
        var total = 0
        for (page, incoming) in [(1, page1), (2, page2), (3, page3)] {
            XCTAssertTrue(DiscoverSquarePaging.shouldRequest(page: page, requested: requested,
                                                             loadedCount: items.count, total: total),
                          "第 \(page) 页应可请求")
            requested.insert(page)
            total = 75
            items = DiscoverSquarePaging.merge(existing: items, incoming: incoming)
        }
        XCTAssertEqual(items.count, 75)
        XCTAssertEqual(Set(items.map(\.id)).count, 75)
        XCTAssertFalse(DiscoverSquarePaging.hasMore(loadedCount: items.count, total: total), "到底")
        XCTAssertFalse(DiscoverSquarePaging.shouldRequest(page: 4, requested: requested,
                                                          loadedCount: items.count, total: total))
        // 到底后即便 requested 不含下一页，也不再请求
        XCTAssertFalse(DiscoverSquarePaging.shouldRequest(page: 4, requested: requested,
                                                          loadedCount: items.count, total: 75))
    }
}

// MARK: - 歌手目录 / 歌手页分页（S1-11 / S1-12）

final class DiscoverArtistPagingTests: XCTestCase {
    func testAppendArtistsDedupesByIDAndCountsAdded() {
        let existing = [makeArtist("1"), makeArtist("1", name: "重复 1 不应出现"), makeArtist("2")]
        let incoming = [
            makeArtist("2", name: "重复 2 不应覆盖"),
            makeArtist("3"),
            makeArtist("3"),
            makeArtist("4"),
        ]
        let result = DiscoverArtistPaging.appendArtists(existing: existing, incoming: incoming)
        XCTAssertEqual(result.items.map(\.id), ["1", "2", "3", "4"])
        XCTAssertEqual(result.added, 2, "只计实际追加的 incoming 条数")
        XCTAssertEqual(result.items[0].name, "歌手 1")
        XCTAssertEqual(result.items[1].name, "歌手 2", "同 id 保留先出现的条目")
    }

    func testAppendArtistsAllDuplicatesAddsNothing() {
        let existing = [makeArtist("1"), makeArtist("2")]
        let result = DiscoverArtistPaging.appendArtists(
            existing: existing, incoming: [makeArtist("1"), makeArtist("2")])
        XCTAssertEqual(result.items.map(\.id), ["1", "2"])
        XCTAssertEqual(result.added, 0, "added == 0 时调用方收敛 total 结束翻页")
    }

    func testAppendTracksDedupesByTrackID() {
        let existing = [makeTrack("1"), makeTrack("2")]
        let incoming = [
            makeTrack("2", title: "重复 2 不应覆盖"),
            makeTrack("3"),
            makeTrack("3"),
            makeTrack("1", platform: .netease),
            makeTrack("1"),
        ]
        let result = DiscoverArtistPaging.appendTracks(existing: existing, incoming: incoming)
        XCTAssertEqual(result.items.map(\.id), [
            TrackID(platform: "kuwo", raw: "1"),
            TrackID(platform: "kuwo", raw: "2"),
            TrackID(platform: "kuwo", raw: "3"),
            TrackID(platform: "netease", raw: "1"),
        ])
        XCTAssertEqual(result.added, 2, "TrackID 含平台：netease_1 算新曲，kuwo_1 已存在不算")
        XCTAssertEqual(result.items[1].title, "歌 2", "同 TrackID 保留先出现的条目")
        XCTAssertEqual(result.items[0].title, "歌 1")
    }

    func testAppendTracksAllDuplicatesAddsNothing() {
        let existing = [makeTrack("1", platform: .kuwo)]
        let result = DiscoverArtistPaging.appendTracks(
            existing: existing, incoming: [makeTrack("1", platform: .kuwo), makeTrack("1", platform: .kuwo)])
        XCTAssertEqual(result.items.count, 1)
        XCTAssertEqual(result.added, 0)
    }

    func testHasMoreBoundaries() {
        XCTAssertFalse(DiscoverArtistPaging.hasMore(loadedCount: 0, total: 0))
        XCTAssertTrue(DiscoverArtistPaging.hasMore(loadedCount: 0, total: 8849))
        XCTAssertTrue(DiscoverArtistPaging.hasMore(loadedCount: 30, total: 8849))
        XCTAssertTrue(DiscoverArtistPaging.hasMore(loadedCount: 50, total: 1707))
        XCTAssertFalse(DiscoverArtistPaging.hasMore(loadedCount: 45, total: 45))
        XCTAssertFalse(DiscoverArtistPaging.hasMore(loadedCount: 50, total: 45))
        XCTAssertFalse(DiscoverArtistPaging.hasMore(loadedCount: -1, total: 45))
    }

    func testArtistSongsPagingProgressAndEnd() {
        let page1 = (1...50).map { makeTrack("s\($0)") }
        let page2 = (51...70).map { makeTrack("s\($0)") }
        let total = 70
        var result = DiscoverArtistPaging.appendTracks(existing: [], incoming: page1)
        var items = result.items
        XCTAssertEqual(result.added, 50)
        XCTAssertEqual(items.count, 50)
        XCTAssertTrue(DiscoverArtistPaging.hasMore(loadedCount: items.count, total: total),
                      "已显示 50 / 70 → 还有更多（显示更多按钮）")
        result = DiscoverArtistPaging.appendTracks(existing: items, incoming: page2)
        items = result.items
        XCTAssertEqual(result.added, 20)
        XCTAssertEqual(items.count, 70)
        XCTAssertFalse(DiscoverArtistPaging.hasMore(loadedCount: items.count, total: total),
                       "已全部加载 · 70 首")
    }

    func testDuplicateOnlyPageConvergesTotal() {
        let existing = (1...30).map { makeTrack("s\($0)") }
        let incoming = (1...30).map { makeTrack("s\($0)") }
        let result = DiscoverArtistPaging.appendTracks(existing: existing, incoming: incoming)
        XCTAssertEqual(result.added, 0)
        XCTAssertEqual(result.items.count, 30)
        // 调用方语义：added == 0 → total 收敛为已显示条数 → 不再 hasMore（不复制旧版“page++ 无新增”死循环）
        let convergedTotal = result.items.count
        XCTAssertFalse(DiscoverArtistPaging.hasMore(loadedCount: result.items.count, total: convergedTotal))
    }

    func testArtistDirectoryPagingAndEnd() {
        let page1 = (1...30).map { makeArtist("a\($0)") }
        let page2 = (31...45).map { makeArtist("a\($0)") }
        let total = 45
        let first = DiscoverArtistPaging.appendArtists(existing: [], incoming: page1)
        XCTAssertEqual(first.added, 30)
        XCTAssertEqual(first.items.count, 30)
        XCTAssertTrue(DiscoverArtistPaging.hasMore(loadedCount: first.items.count, total: total))
        let second = DiscoverArtistPaging.appendArtists(existing: first.items, incoming: page2)
        XCTAssertEqual(second.added, 15)
        XCTAssertEqual(second.items.count, 45)
        XCTAssertFalse(DiscoverArtistPaging.hasMore(loadedCount: second.items.count, total: total))
        // 若服务端某页全是重复项：added == 0，收敛 total 后结束
        let duplicatePage = DiscoverArtistPaging.appendArtists(existing: second.items, incoming: page2)
        XCTAssertEqual(duplicatePage.added, 0)
        XCTAssertEqual(duplicatePage.items.count, 45)
    }
}

// MARK: - 纯 URL 构造（DiscoverEndpoints；S1-6/S1-9/S1-10/S1-11/S1-12 的端点参数口径）

final class DiscoverEndpointsTests: XCTestCase {
    private func components(_ url: URL?) -> URLComponents? {
        guard let url else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)
    }

    private func query(_ url: URL?) -> [String: String] {
        var out: [String: String] = [:]
        for item in components(url)?.queryItems ?? [] {
            out[item.name] = item.value
        }
        return out
    }

    private func assertHTTPS(_ url: URL?, host expectedHost: String, path expectedPath: String,
                             file: StaticString = #filePath, line: UInt = #line) {
        guard let components = components(url) else {
            XCTFail("URL 构造失败", file: file, line: line)
            return
        }
        XCTAssertEqual(components.scheme, "https", file: file, line: line)
        XCTAssertEqual(components.host, expectedHost, file: file, line: line)
        XCTAssertEqual(components.path, expectedPath, file: file, line: line)
    }

    func testKuwoHotUsesMobileID16AndZeroBasedPN() throws {
        let url = try XCTUnwrap(DiscoverEndpoints.kuwoHot())
        assertHTTPS(url, host: "kbangserver.kuwo.cn", path: "/ksong.s")
        let q = query(url)
        XCTAssertEqual(q["from"], "pc")
        XCTAssertEqual(q["type"], "bang")
        XCTAssertEqual(q["id"], "16")
        XCTAssertEqual(q["id"], DiscoverSourceIDs.kuwoHotMobileID)
        XCTAssertNotEqual(q["id"], DiscoverSourceIDs.kuwoHotWebID,
                          "ksong.s 必须用手机榜 id 16；web id 489927 会回 {}")
        XCTAssertEqual(q["pn"], "0", "ksong.s pn 0-based")
        XCTAssertEqual(q["rn"], "100")
        XCTAssertEqual(q["rn"], String(DiscoverLimits.kuwoHotPage))
        // pn 原样（0-based）；rn 夹到 1...100
        XCTAssertEqual(query(DiscoverEndpoints.kuwoHot(pn: 3, rn: 500))["pn"], "3")
        XCTAssertEqual(query(DiscoverEndpoints.kuwoHot(pn: 3, rn: 500))["rn"], "100")
        XCTAssertEqual(query(DiscoverEndpoints.kuwoHot(rn: 0))["rn"], "1")
        XCTAssertEqual(query(DiscoverEndpoints.kuwoHot(pn: -2))["pn"], "0")
    }

    func testKuwoLatestUsesOfficialPlaylistAndZeroBasedPN() throws {
        let url = try XCTUnwrap(DiscoverEndpoints.kuwoLatest())
        assertHTTPS(url, host: "wapi.kuwo.cn", path: "/api/www/playlist/playListInfo")
        let q = query(url)
        XCTAssertEqual(q["pid"], "1082685104")
        XCTAssertEqual(q["pid"], DiscoverSourceIDs.kuwoLatestPlaylistID)
        XCTAssertEqual(q["pn"], "0", "playListInfo pn 0-based")
        XCTAssertEqual(q["rn"], "100")
        XCTAssertEqual(q["httpsStatus"], "1")
    }

    func testKuwoPlaylistDetailCarriesPIDAndPageParams() throws {
        let url = try XCTUnwrap(DiscoverEndpoints.kuwoPlaylist(pid: "3678617986", pn: 2, rn: 120))
        assertHTTPS(url, host: "wapi.kuwo.cn", path: "/api/www/playlist/playListInfo")
        let q = query(url)
        XCTAssertEqual(q["pid"], "3678617986")
        XCTAssertEqual(q["pn"], "2")
        XCTAssertEqual(q["rn"], "100", "playListInfo rn 上限 100（给 300 也只回 100）")
        let defaultURL = try XCTUnwrap(DiscoverEndpoints.kuwoPlaylist(pid: "3678617986"))
        XCTAssertEqual(query(defaultURL)["pn"], "0")
        XCTAssertEqual(query(defaultURL)["rn"], "100")
        XCTAssertEqual(query(defaultURL)["httpsStatus"], "1")
    }

    func testKuwoSquareIsOneBasedWithOrderAndPageSize() throws {
        let hot = try XCTUnwrap(DiscoverEndpoints.kuwoSquare(sort: .hot))
        assertHTTPS(hot, host: "wapi.kuwo.cn",
                    path: "/api/pc/classify/playlist/getRcmPlayList")
        var q = query(hot)
        XCTAssertEqual(q["pn"], "1", "getRcmPlayList pn 从 1")
        XCTAssertEqual(q["rn"], "30")
        XCTAssertEqual(q["order"], "hot")
        XCTAssertEqual(q["pay"], "0")
        XCTAssertEqual(q["pow"], "0")
        XCTAssertEqual(q["kbps"], "0")
        let newest = try XCTUnwrap(DiscoverEndpoints.kuwoSquare(sort: .new, pn: 2))
        q = query(newest)
        XCTAssertEqual(q["pn"], "2")
        XCTAssertEqual(q["order"], "new")
        XCTAssertEqual(query(DiscoverEndpoints.kuwoSquare(sort: .hot, pn: 0))["pn"], "1", "pn<1 夹到 1")
        XCTAssertEqual(query(DiscoverEndpoints.kuwoSquare(sort: .hot, pn: -3))["pn"], "1")
        XCTAssertEqual(query(DiscoverEndpoints.kuwoSquare(sort: .hot, rn: 99))["rn"], "30")
    }

    func testKuwoArtistDirectoryCarriesCategoryAndOptionalPrefix() throws {
        let hot = try XCTUnwrap(DiscoverEndpoints.kuwoArtistDirectory(category: 11, prefix: "", pn: 2))
        assertHTTPS(hot, host: "wapi.kuwo.cn", path: "/api/www/artist/artistInfo")
        var q = query(hot)
        XCTAssertEqual(q["pn"], "2")
        XCTAssertEqual(q["rn"], "30")
        XCTAssertEqual(q["category"], "11")
        XCTAssertNil(q["prefix"], "prefix 为空 = 热门，不带 prefix 参数")
        let letter = try XCTUnwrap(DiscoverEndpoints.kuwoArtistDirectory(category: 0, prefix: "Z"))
        q = query(letter)
        XCTAssertEqual(q["category"], "0")
        XCTAssertEqual(q["prefix"], "Z")
        XCTAssertEqual(q["pn"], "1", "artistInfo pn 从 1")
        XCTAssertEqual(q["rn"], "30")
        let blank = try XCTUnwrap(DiscoverEndpoints.kuwoArtistDirectory(category: 13, prefix: "  ", pn: 1))
        XCTAssertNil(query(blank)["prefix"])
        let chinesePrefix = try XCTUnwrap(DiscoverEndpoints.kuwoArtistDirectory(category: 11, prefix: "周"))
        XCTAssertEqual(query(chinesePrefix)["prefix"], "周")
    }

    func testKuwoArtistSongsCarriesArtistIDAndPageSize() throws {
        let url = try XCTUnwrap(DiscoverEndpoints.kuwoArtistSongs(artistID: "336", pn: 3))
        assertHTTPS(url, host: "wapi.kuwo.cn", path: "/api/www/artist/artistMusic")
        let q = query(url)
        XCTAssertEqual(q["artistid"], "336")
        XCTAssertEqual(q["pn"], "3")
        XCTAssertEqual(q["rn"], "50")
        let first = try XCTUnwrap(DiscoverEndpoints.kuwoArtistSongs(artistID: "336"))
        XCTAssertEqual(query(first)["pn"], "1", "artistMusic pn 从 1")
        XCTAssertEqual(query(first)["rn"], "50")
        XCTAssertEqual(query(DiscoverEndpoints.kuwoArtistSongs(artistID: "336", pn: 0))["pn"], "1")
        XCTAssertEqual(query(DiscoverEndpoints.kuwoArtistSongs(artistID: "336", rn: 999))["rn"], "50")
    }
}
