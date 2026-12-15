import XCTest
import Foundation
import JZCore
@testable import JZDomain

/// B 站期数规则 / 行映射 / 模块截断（S2，task-2）。东八区固定，不随 CI/本机时区漂移。
final class BiliPeriodRulesTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json",
                                                  subdirectory: "Fixtures/Discover"))
        return try Data(contentsOf: url)
    }

    private func periods(_ name: String) throws -> [BiliPeriod] {
        switch BiliChartParser.parsePeriods(try fixture(name)) {
        case .success(let list): return list
        case .failure(let failure):
            XCTFail("夹具 \(name) 解析失败：\(failure)")
            throw failure
        }
    }

    private func items(_ name: String, listID: Int) throws -> [BiliChartItem] {
        switch BiliChartParser.parseChart(try fixture(name), expectedListID: listID) {
        case .success(let list): return list
        case .failure(let failure):
            XCTFail("夹具 \(name) 解析失败：\(failure)")
            throw failure
        }
    }

    // MARK: - 东八区日期/星期

    func testEast8DateAndWeekday() {
        let hot = Date(timeIntervalSince1970: 1796378401)       // 2026-12-04 18:00:01 +08（周五）
        XCTAssertEqual(BiliPeriodRules.dateText(hot), "12月4日")
        XCTAssertEqual(BiliPeriodRules.weekdayText(for: hot), "每周五")
        let creation = Date(timeIntervalSince1970: 1796724000) // 2026-12-08 18:00:00 +08（周二）
        XCTAssertEqual(BiliPeriodRules.dateText(creation), "12月8日")
        XCTAssertEqual(BiliPeriodRules.weekdayText(for: creation), "每周二")
        // UTC 2026-12-04 23:30 = 东八区 2026-12-05 07:30（周六）：若用 UTC/本机时区会错成周五/12月4日
        let boundary = Date(timeIntervalSince1970: 1796427000)
        XCTAssertEqual(BiliPeriodRules.dateText(boundary), "12月5日")
        XCTAssertEqual(BiliPeriodRules.weekdayText(for: boundary), "每周六")
        XCTAssertEqual(BiliPeriodRules.year(of: boundary), 2026)
        // 跨年边界：UTC 2025-12-31 16:30 = 东八区 2026-01-01 00:30（周四）
        let newYear = Date(timeIntervalSince1970: 1767198600)
        XCTAssertEqual(BiliPeriodRules.dateText(newYear), "1月1日")
        XCTAssertEqual(BiliPeriodRules.weekdayText(for: newYear), "每周四")
        XCTAssertEqual(BiliPeriodRules.year(of: newYear), 2026)
    }

    func testDayDistanceAndWeeklyText() throws {
        let hot = try periods("bili_all_period_hot")
        let latest = hot[0]        // 455 / 2026-12-04
        let previous = hot[1]      // 453 / 2026-11-27
        XCTAssertEqual(BiliPeriodRules.dayDistance(from: previous.publishedAt, to: latest.publishedAt), 7)
        XCTAssertEqual(BiliPeriodRules.weeklyText(current: latest, previous: previous), "每周五")
        XCTAssertNil(BiliPeriodRules.weeklyText(current: latest, previous: nil), "单期不宣称每周")
        let odd = BiliPeriod(listID: 900, period: 233,
                             publishedAt: Date(timeIntervalSince1970: 1796378401 - 2 * 86_400),
                             year: 2026)
        XCTAssertEqual(BiliPeriodRules.dayDistance(from: odd.publishedAt, to: latest.publishedAt), 2)
        XCTAssertNil(BiliPeriodRules.weeklyText(current: latest, previous: odd),
                     "两期间隔非 7 天 → 不宣称每周")

        let creation = try periods("bili_all_period_creation")
        XCTAssertEqual(BiliPeriodRules.weeklyText(current: creation[0], previous: creation[1]), "每周二")
    }

    // MARK: - 模块副标题 / 整页 pill / 往期行

    func testModuleMetaFromPeriods() throws {
        XCTAssertEqual(BiliPeriodRules.moduleMeta(periods: try periods("bili_all_period_hot")),
                       "第234期 · 每周五更新")
        XCTAssertEqual(BiliPeriodRules.moduleMeta(periods: try periods("bili_all_period_creation")),
                       "第56期 · 每周二更新")
    }

    func testModuleMetaFallsBackWhenIntervalNotSevenDaysOrSingle() {
        let published = Date(timeIntervalSince1970: 1796378401) // 2026-12-04 周五
        // 上一期 2 天前（周三）→ 不宣称每周
        XCTAssertEqual(
            BiliPeriodRules.moduleMeta(period: 234, publishedAt: published,
                                       previousPublishedAt: published.addingTimeInterval(-2 * 86_400)),
            "第234期 · 12月4日更新")
        // 上一期 14 天前 → 同样退化
        XCTAssertEqual(
            BiliPeriodRules.moduleMeta(period: 234, publishedAt: published,
                                       previousPublishedAt: published.addingTimeInterval(-14 * 86_400)),
            "第234期 · 12月4日更新")
        // 单期（无上一期）→ 日期 fallback，不编造星期
        XCTAssertEqual(
            BiliPeriodRules.moduleMeta(period: 234, publishedAt: published, previousPublishedAt: nil),
            "第234期 · 12月4日更新")
        // 恰好 7 天 → 每周五
        XCTAssertEqual(
            BiliPeriodRules.moduleMeta(period: 234, publishedAt: published,
                                       previousPublishedAt: published.addingTimeInterval(-7 * 86_400)),
            "第234期 · 每周五更新")
    }

    func testModuleMetaFromPage() {
        let published = Date(timeIntervalSince1970: 1796378401)
        let page = BiliChartPage(
            kind: .hot,
            period: BiliPeriod(listID: 455, period: 234, publishedAt: published, year: 2026),
            items: [],
            previousPublishedAt: Date(timeIntervalSince1970: 1795773601)) // 实测上一期 453（2026-11-27 18:00:01 +08）
        XCTAssertEqual(BiliPeriodRules.moduleMeta(page: page), "第234期 · 每周五更新",
                       "仓库从 periods 下一期填 previousPublishedAt → 模块副标题可判 7 天间隔")
        let noPrevious = BiliChartPage(
            kind: .hot,
            period: BiliPeriod(listID: 455, period: 234, publishedAt: published, year: 2026),
            items: [])
        XCTAssertEqual(BiliPeriodRules.moduleMeta(page: noPrevious), "第234期 · 12月4日更新")
    }

    func testPillAndSheetRow() throws {
        let hot = try periods("bili_all_period_hot")
        XCTAssertEqual(BiliPeriodRules.periodPill(hot[0]), "第234期 · 12月4日更新")
        XCTAssertEqual(BiliPeriodRules.periodRow(hot[0]), "第234期 · 12月4日")
        XCTAssertEqual(BiliPeriodRules.pill(for: hot[0]), "第234期 · 12月4日更新")
        XCTAssertEqual(BiliPeriodRules.sheetRow(for: hot[0]), "第234期 · 12月4日")
        let creation = try periods("bili_all_period_creation")
        XCTAssertEqual(BiliPeriodRules.periodPill(creation[0]), "第56期 · 12月8日更新")
        XCTAssertEqual(BiliPeriodRules.periodRow(creation[0]), "第56期 · 12月8日")
        XCTAssertEqual(DiscoverCopy.biliPeriodPlaceholder, "选择期数")
    }

    // MARK: - 往期按年分组

    func testSectionsGroupByYearDescending() throws {
        let hot = BiliPeriodRules.sections(try periods("bili_all_period_hot"))
        XCTAssertEqual(hot.map(\.year), [2026, 2025, 2024, 2023, 2022])
        XCTAssertEqual(hot.map(\.periods.count), [49, 52, 52, 52, 29])
        XCTAssertEqual(hot[0].periods.first?.period, 234)
        XCTAssertEqual(hot[0].periods.last?.period, 186)
        XCTAssertEqual(hot[1].periods.first?.period, 185)
        XCTAssertEqual(hot[1].periods.last?.period, 134)
        XCTAssertEqual(hot[4].periods.first?.period, 29)
        XCTAssertEqual(hot[4].periods.last?.period, 1)
        for section in hot {
            XCTAssertEqual(section.id, section.year)
            for index in 1..<section.periods.count {
                XCTAssertGreaterThan(section.periods[index - 1].period, section.periods[index].period)
            }
        }
        let creation = BiliPeriodRules.groupedByYear(try periods("bili_all_period_creation"))
        XCTAssertEqual(creation.map(\.year), [2026, 2025])
        XCTAssertEqual(creation.map(\.periods.count), [49, 7])
        XCTAssertEqual(creation[1].periods.first?.period, 7)
        XCTAssertEqual(creation[1].periods.last?.period, 1)
    }

    // MARK: - 行映射（唯一入口 BiliRowRules.track）

    func testRowMappingFromHotFirstRow() throws {
        let hot = try items("bili_music_list_455", listID: 455)
        let track = BiliRowRules.track(from: hot[0])
        XCTAssertEqual(track.id, TrackID(platform: "bilibili", raw: "MA413130567186441138"))
        XCTAssertEqual(track.id.platform, DiscoverSourceIDs.bilibiliTrackPlatform)
        XCTAssertEqual(track.platform, .local, "合成行身份只用 .local 占位（不新增 MusicPlatform）")
        XCTAssertTrue(track.isBilibiliChartRow)
        XCTAssertEqual(track.title, "Call your name")
        XCTAssertEqual(track.album, "TVアニメ「進撃の巨人」オリジナルサウンドトラック")
        XCTAssertEqual(track.artists, ["澤野弘之,mpi,CASG"], "artists=[singer 原串]，不拆")
        XCTAssertEqual(track.artistLine, "澤野弘之,mpi,CASG", "artistLine 与榜单行逐字一致")
        XCTAssertEqual(track.duration, 0, "B 站无原曲时长；creation_duration=250 不能当歌长")
        XCTAssertEqual(track.coverURL,
                       "https://i0.hdslb.com/bfs/station_src/music_metadata/1b6ae11258273adc8a1e07af366963fc.jpg")
        // 身份匹配仍走 IdentityEngine.singerTokens 拆分（原串一次拆成 3 个 token；繁→简折叠）
        XCTAssertEqual(IdentityEngine.singerTokens(track.artists),
                       Set(["泽野弘之", "mpi", "casg"]))
        XCTAssertEqual(BiliSeedRules.queryArtists(singerRaw: track.artists.first ?? ""),
                       ["澤野弘之", "mpi", "CASG"], "查询变体才拆原串（保序），不改变展示 artists")
    }

    func testRowMappingEmptySingerAndCoverNil() throws {
        let creation = try items("bili_music_list_344", listID: 344)
        let row18 = try XCTUnwrap(creation.first { $0.rank == 18 })
        let track = BiliRowRules.track(from: row18)
        XCTAssertEqual(track.title, "蒲公英的约定")
        XCTAssertEqual(track.artists, ["周杰伦"])
        XCTAssertEqual(track.artistLine, "周杰伦")
        XCTAssertNil(track.coverURL, "mv_cover 空 → nil（不造假封面/不拿视频封面）")
        XCTAssertEqual(track.duration, 0)

        let noSinger = BiliChartItem(musicID: "MA-NS", title: "无歌手", singer: "", album: "",
                                     heat: 0, rank: 9, coverURL: nil)
        let mapped = BiliRowRules.track(from: noSinger)
        XCTAssertEqual(mapped.artists, [])
        XCTAssertEqual(mapped.artistLine, "未知歌手")
        XCTAssertEqual(mapped.id, TrackID(platform: "bilibili", raw: "MA-NS"))
        XCTAssertEqual(BiliSeedRules.queryArtists(singerRaw: ""), [])
    }

    func testSameMusicIDStableAcrossPeriods() throws {
        let hot = try items("bili_music_list_455", listID: 455)
        let creation = try items("bili_music_list_456", listID: 456)
        // 小跳蛙（MA409388593774078916）同时在 455 第 2 名与 456 第 2 名 → 同一行身份
        XCTAssertEqual(hot[1].musicID, "MA409388593774078916")
        XCTAssertEqual(creation[1].musicID, "MA409388593774078916")
        XCTAssertEqual(BiliRowRules.track(from: hot[1]).id, BiliRowRules.track(from: creation[1]).id,
                       "跨期/跨榜同一首歌身份稳定（收藏/最近/队列/下载复用）")
        XCTAssertNotEqual(BiliRowRules.track(from: hot[0]).id, BiliRowRules.track(from: creation[0]).id)
    }

    func testRanksAndHeatMapUseOfficialValues() throws {
        let hot = try items("bili_music_list_455", listID: 455)
        let tracks = BiliRowRules.tracks(from: hot)
        XCTAssertEqual(tracks.count, 20)
        let ranks = BiliRowRules.ranks(from: hot)
        let heat = BiliRowRules.heatMap(from: hot)
        XCTAssertEqual(ranks.count, 20)
        XCTAssertEqual(heat.count, 20)
        for (index, item) in hot.enumerated() {
            let track = tracks[index]
            XCTAssertEqual(ranks[track.id], item.rank, "官方名次直接取 item.rank（不按下标重算）")
            XCTAssertEqual(heat[track.id], item.heat)
        }
        XCTAssertEqual(ranks[tracks[4].id], 5)
        XCTAssertEqual(heat[tracks[0].id], 2_155_817)
    }

    // MARK: - 模块 21 / 整页全量（E4）

    func testModuleRowsCapAndFullPage() throws {
        let hotItems = try items("bili_music_list_455", listID: 455)
        let creationItems = try items("bili_music_list_456", listID: 456)
        let hotPage = BiliChartPage(kind: .hot,
                                    period: BiliPeriod(listID: 455, period: 234,
                                                       publishedAt: Date(timeIntervalSince1970: 1796378401),
                                                       year: 2026),
                                    items: hotItems)
        let creationPage = BiliChartPage(kind: .creation,
                                         period: BiliPeriod(listID: 456, period: 56,
                                                            publishedAt: Date(timeIntervalSince1970: 1796724000),
                                                            year: 2026),
                                         items: creationItems)

        XCTAssertEqual(DiscoverLimits.bilibiliModule, 21)
        XCTAssertEqual(DiscoverLimits.bilibiliDefaultPageSize, 30)
        // 全站榜实测 20 行 < 21：就是 20 行，不补第 21 行
        XCTAssertEqual(hotPage.moduleItems.count, 20)
        XCTAssertEqual(hotPage.moduleDisplayTracks.count, 20)
        XCTAssertEqual(hotPage.moduleItems.map(\.rank), Array(1...20))
        XCTAssertEqual(hotPage.items.count, 20)
        // 二创榜 30 行：模块取前 21，整页 30 全量不截断
        XCTAssertEqual(creationPage.moduleItems.count, 21)
        XCTAssertEqual(creationPage.moduleDisplayTracks.count, 21)
        XCTAssertEqual(creationPage.moduleItems.map(\.rank), Array(1...21))
        XCTAssertEqual(creationPage.items.count, 30)
        XCTAssertEqual(creationPage.displayTracks.count, 30)
        XCTAssertEqual(creationPage.displayTracks.last?.id.raw, creationItems[29].musicID)
    }

    // MARK: - 文案格式（DiscoverCopy，唯一出处）

    func testBiliCopyFormats() {
        XCTAssertEqual(DiscoverCopy.biliHeatText(64_000), "6.4万热")
        XCTAssertEqual(DiscoverCopy.biliHeatText(2_155_817), "215.6万热")
        XCTAssertEqual(DiscoverCopy.biliHeatText(6_453_790), "645.4万热")
        XCTAssertEqual(DiscoverCopy.biliHeatText(1_234), "1234热")
        XCTAssertEqual(DiscoverCopy.biliHeatText(0), "0热")
        XCTAssertEqual(DiscoverCopy.biliRowLabel(rank: 1, title: "要抱抱", artist: "王蓉", heat: 6_453_790),
                       "第 1 名 要抱抱 王蓉 645.4万热")
        XCTAssertEqual(DiscoverCopy.biliChartMeta(20), "共 20 首 · Bilibili全站音乐榜")
        XCTAssertEqual(DiscoverCopy.biliModuleMeta(period: 234, weekdayText: "每周五"),
                       "第234期 · 每周五更新")
        XCTAssertEqual(DiscoverCopy.biliPeriodPill(period: 234, dateText: "12月4日"),
                       "第234期 · 12月4日更新")
        XCTAssertEqual(DiscoverCopy.biliPeriodRow(period: 234, dateText: "12月4日"),
                       "第234期 · 12月4日")
    }

    // MARK: - MusicPlatform 封闭 / 夹具完整性

    func testNoMusicPlatformBilibili() {
        XCTAssertEqual(MusicPlatform.allCases.count, 5)
        XCTAssertEqual(MusicPlatform.onlineCases.count, 4)
        XCTAssertFalse(MusicPlatform.allCases.contains { $0.rawValue.lowercased().contains("bili") })
        XCTAssertEqual(DiscoverSourceIDs.bilibiliTrackPlatform, "bilibili")
    }

    func testFixturesMatchManifestBytes() throws {
        let manifestData = try fixture("bili_manifest")
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: manifestData) as? [String: Any])
        let entries = try XCTUnwrap(root["entries"] as? [[String: Any]])
        XCTAssertGreaterThanOrEqual(entries.count, 6)
        for entry in entries {
            let file = try XCTUnwrap(entry["file"] as? String)
            let bytes = try XCTUnwrap(entry["bytes"] as? Int)
            let data = try fixture(String(file.dropLast(".json".count)))
            XCTAssertEqual(data.count, bytes, "\(file) 字节数与 manifest 一致（夹具未被改动）")
            let derived = entry["derived"] as? Bool ?? false
            let note = entry["note"] as? String ?? ""
            XCTAssertFalse(note.isEmpty)
            if derived {
                XCTAssertTrue(note.contains("派生") || note.contains("derived"))
            }
        }
    }
}
