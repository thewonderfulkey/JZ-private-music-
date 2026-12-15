import XCTest
import Foundation
import JZCore
@testable import JZDomain

/// B 站数据层解析（S2，task-2）：
/// 夹具 `Fixtures/Discover/bili_*.json` 原样拷贝自 `work/bili-music-chart/`（2026-12-09 只读实测，未联网重取），
/// 来源/sha256 见 `Fixtures/Discover/bili_manifest.json`；最小边界用小段内联 JSON。
final class BiliChartParsingTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json",
                                                  subdirectory: "Fixtures/Discover"),
                                "缺少夹具 \(name)")
        return try Data(contentsOf: url)
    }

    private func json(_ text: String) -> Data { Data(text.utf8) }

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

    // MARK: - 端点（主 Agent 已落 DiscoverEndpoints；此处钉 URL 口径）

    func testEndpointsBuildBiliURLs() throws {
        let hot = try XCTUnwrap(DiscoverEndpoints.biliPeriods(kind: .hot))
        XCTAssertEqual(hot.scheme, "https")
        XCTAssertEqual(hot.host, "api.bilibili.com")
        XCTAssertEqual(hot.path, "/x/copyright-music-publicity/toplist/all_period")
        var hotItems = try XCTUnwrap(URLComponents(url: hot, resolvingAgainstBaseURL: false)?.queryItems)
        hotItems.sort { $0.name < $1.name }
        XCTAssertEqual(hotItems.map { "\($0.name)=\($0.value ?? "")" },
                       ["list_type=1", "web_location=333.934"])

        let creation = try XCTUnwrap(DiscoverEndpoints.biliPeriods(kind: .creation))
        let creationItems = try XCTUnwrap(URLComponents(url: creation, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(creationItems.first(where: { $0.name == "list_type" })?.value, "3")
        XCTAssertEqual(creationItems.first(where: { $0.name == "web_location" })?.value, "333.934")

        // list_id 由调用方给：不写死 455/456，传什么就是什么
        let chart = try XCTUnwrap(DiscoverEndpoints.biliChart(listID: 123456))
        XCTAssertEqual(chart.host, "api.bilibili.com")
        XCTAssertEqual(chart.path, "/x/copyright-music-publicity/toplist/music_list")
        let chartItems = try XCTUnwrap(URLComponents(url: chart, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(chartItems.first(where: { $0.name == "list_id" })?.value, "123456")
        XCTAssertEqual(chartItems.first(where: { $0.name == "web_location" })?.value, "333.934")
        // 无 cookie / csrf / w_rid（实测匿名直连 200）
        for item in hotItems + creationItems + chartItems {
            XCTAssertFalse(["csrf", "w_rid", "wts", "cookie"].contains(item.name), "不发签名/cookie 参数")
        }
    }

    // MARK: - all_period → [BiliPeriod]

    func testParsePeriodsHotFixture() throws {
        let periods = try success(BiliChartParser.parsePeriods(try fixture("bili_all_period_hot")))
        XCTAssertEqual(periods.count, 234)
        let first = try XCTUnwrap(periods.first)
        XCTAssertEqual(first.listID, 455)
        XCTAssertEqual(first.period, 234)
        XCTAssertEqual(first.year, 2026)
        XCTAssertEqual(first.publishedAt.timeIntervalSince1970, 1796378401, accuracy: 0.001)
        let last = try XCTUnwrap(periods.last)
        XCTAssertEqual(last.listID, 1)
        XCTAssertEqual(last.period, 1)
        XCTAssertEqual(last.year, 2022)

        // 输出严格按 priod 降序、listID 唯一
        for index in 1..<periods.count {
            XCTAssertGreaterThan(periods[index - 1].period, periods[index].period,
                                 "第 \(index) 项必须严格降序")
        }
        XCTAssertEqual(Set(periods.map(\.listID)).count, 234, "listID 不重复")
        // 年份 key 保留 + 计数（与实测一致）
        var byYear: [Int: Int] = [:]
        for period in periods { byYear[period.year, default: 0] += 1 }
        XCTAssertEqual(byYear, [2026: 49, 2025: 52, 2024: 52, 2023: 52, 2022: 29])
    }

    func testParsePeriodsCreationFixture() throws {
        let periods = try success(BiliChartParser.parsePeriods(try fixture("bili_all_period_creation")))
        XCTAssertEqual(periods.count, 56)
        XCTAssertEqual(periods.first?.listID, 456)
        XCTAssertEqual(periods.first?.period, 56)
        XCTAssertEqual(periods.first?.year, 2026)
        XCTAssertEqual(periods.first?.publishedAt.timeIntervalSince1970 ?? 0, 1796724000, accuracy: 0.001)
        XCTAssertEqual(periods.last?.listID, 344)
        XCTAssertEqual(periods.last?.period, 1)
        XCTAssertEqual(periods.last?.year, 2025)
        var byYear: [Int: Int] = [:]
        for period in periods { byYear[period.year, default: 0] += 1 }
        XCTAssertEqual(byYear, [2026: 49, 2025: 7])
        // 344→347 跳号：不能靠 ±1/奇偶推 listID；解析只信 all_period
        let ids = periods.map(\.listID)
        let oldIndex = try XCTUnwrap(ids.firstIndex(of: 344))
        XCTAssertEqual(ids[oldIndex - 1], 347, "344 的下一期（更早一期）是 347，不是 345/346")
    }

    func testParsePeriodsSortsDedupesSkipsInvalid() throws {
        let raw = #"""
        {
          "code": 0,
          "data": {
            "list": {
              "2025": [
                {"ID": 10, "priod": 3, "publish_time": 1000},
                {"ID": 11, "priod": 2, "publish_time": 900}
              ],
              "2026": [
                {"ID": 20, "priod": 5, "publish_time": 2000},
                {"ID": 21, "priod": 4, "publish_time": 1500},
                {"ID": 21, "priod": 3, "publish_time": 1400},
                {"ID": 22, "priod": 0, "publish_time": 1600},
                {"ID": 23, "publish_time": 1700},
                {"priod": 6, "publish_time": 1800},
                {"ID": 24, "priod": 1, "publish_time": 0}
              ],
              "2024": "not-an-array"
            }
          }
        }
        """#
        let periods = try success(BiliChartParser.parsePeriods(json(raw)))
        XCTAssertEqual(periods.map(\.listID), [20, 21, 10, 11], "降序 + 重复 ID 只留一条 + 坏行跳过")
        XCTAssertEqual(periods.map(\.period), [5, 4, 3, 2])
        XCTAssertEqual(periods.map(\.year), [2026, 2026, 2025, 2025])
        XCTAssertEqual(periods[2].publishedAt.timeIntervalSince1970, 1000, accuracy: 0.001)
    }

    func testParsePeriodsYearKeyFallbackAndNonNumericKey() throws {
        // publish_time = 2026-01-01 00:30 东八区 = 2025-12-31 16:30 UTC；年份 key 非数字 → 用东八区发布年
        let raw = #"""
        {"code": 0, "data": {"list": {"legacy": [
          {"ID": 7, "priod": 2, "publish_time": 1767198600}
        ]}}}
        """#
        let periods = try success(BiliChartParser.parsePeriods(json(raw)))
        XCTAssertEqual(periods.count, 1)
        XCTAssertEqual(periods[0].year, 2026, "年份 key 非数字时回退东八区发布年（UTC 仍是 2025）")
        XCTAssertEqual(periods[0].listID, 7)
    }

    func testParsePeriodsFailures() {
        assertFailure(BiliChartParser.parsePeriods(json("{bad json")), .decodeFailed)
        assertFailure(BiliChartParser.parsePeriods(json(#"{"data":{"list":{"2026":[]}}}"#)),
                      .unknown("bili-periods-code-missing"))
        assertFailure(BiliChartParser.parsePeriods(json(#"{"code":5,"data":{"list":{"2026":[]}}}"#)),
                      .unknown("bili-periods-code-5"))
        assertFailure(BiliChartParser.parsePeriods(json(#"{"code":0,"data":{"list":[]}}"#)),
                      .unknown("bili-periods-list"))
        assertFailure(BiliChartParser.parsePeriods(json(#"{"code":0,"data":{}}"#)),
                      .unknown("bili-periods-list"))
        assertFailure(BiliChartParser.parsePeriods(json(#"{"code":0,"data":{"list":{}}}"#)),
                      .unknown("bili-periods-empty"))
        assertFailure(BiliChartParser.parsePeriods(json(#"{"code":0,"data":{"list":{"2026":[]}}}"#)),
                      .unknown("bili-periods-empty"))
        assertFailure(BiliChartParser.parsePeriods(json("{}")),
                      .unknown("bili-periods-code-missing"))
    }

    // MARK: - music_list → [BiliChartItem]

    func testParseChartHotFixture() throws {
        let items = try success(BiliChartParser.parseChart(try fixture("bili_music_list_455"),
                                                           expectedListID: 455))
        XCTAssertEqual(items.count, 20, "全站榜 20 行全部保留（不做 Junk/can_listen 过滤、不补行）")
        XCTAssertEqual(items.map(\.rank), Array(1...20), "官方名次原样 1–20")

        let first = items[0]
        XCTAssertEqual(first.musicID, "MA413130567186441138")
        XCTAssertEqual(first.title, "Call your name")
        XCTAssertEqual(first.singer, "澤野弘之,mpi,CASG", "多人歌手保留原串（不拆、不改分隔符）")
        XCTAssertEqual(first.album, "TVアニメ「進撃の巨人」オリジナルサウンドトラック")
        XCTAssertEqual(first.heat, 2155817)
        XCTAssertEqual(first.rank, 1)
        XCTAssertEqual(first.coverURL,
                       "https://i0.hdslb.com/bfs/station_src/music_metadata/1b6ae11258273adc8a1e07af366963fc.jpg")

        // can_listen=false 的「小跳蛙」也必须保留（can_listen 不可靠，不作展示/可播判据）
        XCTAssertEqual(items[1].title, "小跳蛙")
        XCTAssertEqual(items[1].singer, "青蛙乐队")
        XCTAssertEqual(items[1].musicID, "MA409388593774078916")
        // 封面全部 https（实测 455 有 4 行 http://，统一升级）
        for item in items {
            let cover = try XCTUnwrap(item.coverURL, "455 每行都有 mv_cover")
            XCTAssertTrue(cover.hasPrefix("https://"), "封面必须升 https：\(cover)")
            XCTAssertFalse(cover.contains("http://"))
        }
        // 第 5 名实测原为 http://i0.hdslb.com/... → 保留 host 并升 https
        XCTAssertEqual(items[4].rank, 5)
        XCTAssertEqual(items[4].coverURL,
                       "https://i0.hdslb.com/bfs/station_src/music_metadata/22b28007f595ed67603bc9b7a993a56f.jpg")
    }

    func testParseChartCreationFixture() throws {
        let items = try success(BiliChartParser.parseChart(try fixture("bili_music_list_456"),
                                                           expectedListID: 456))
        XCTAssertEqual(items.count, 30)
        XCTAssertEqual(items.map(\.rank), Array(1...30))
        let first = items[0]
        XCTAssertEqual(first.musicID, "MA508417859718793626")
        XCTAssertEqual(first.title, "要抱抱")
        XCTAssertEqual(first.singer, "王蓉")
        XCTAssertEqual(first.album, "要抱抱")
        XCTAssertEqual(first.heat, 6453790)
        XCTAssertEqual(first.rank, 1)
        XCTAssertEqual(first.coverURL,
                       "https://i0.hdslb.com/bfs/station_src/music_metadata/91a2b42571cd4b23777ccd7c7420646c.jpg",
                       "二创榜第 1 名 mv_cover 实测为 http，必须升 https")
        for item in items {
            XCTAssertTrue(item.coverURL?.hasPrefix("https://") == true)
        }
        // 二创榜 creation_cover 全空，不影响 mv_cover 覆盖
        XCTAssertFalse(items.contains { $0.title.isEmpty })
    }

    func testParseChartKeepsOfficialOrderAndRank() throws {
        let raw = #"""
        {
          "code": 0,
          "data": {
            "list_id": 900,
            "list": [
              {"music_id": "B", "music_title": "第二", "singer": "歌手B", "album": "专辑", "heat": 10, "rank": 2, "mv_cover": "https://x/b.jpg"},
              {"music_id": "A", "music_title": "第一", "singer": "歌手A", "album": "专辑", "heat": 30, "rank": 1, "mv_cover": "https://x/a.jpg"},
              {"music_id": "C", "music_title": "缺名次", "singer": "歌手C", "album": "", "heat": 5, "mv_cover": "https://x/c.jpg"},
              {"music_id": "D", "music_title": "零名次", "singer": "歌手D", "album": "", "heat": 0, "rank": 0, "mv_cover": "https://x/d.jpg"}
            ]
          }
        }
        """#
        let items = try success(BiliChartParser.parseChart(json(raw), expectedListID: 900))
        XCTAssertEqual(items.map(\.musicID), ["B", "A", "C", "D"], "接口原序，不按 rank/标题重排")
        XCTAssertEqual(items.map(\.rank), [2, 1, 3, 4], "有 rank 用官方值；缺省/0 按保留行下标+1")
        XCTAssertEqual(items.map(\.heat), [10, 30, 5, 0])
    }

    func testParseChartCoverRules() throws {
        let raw = #"""
        {
          "code": 0,
          "data": {
            "list": [
              {"music_id": "1", "music_title": "http 升 https", "singer": "s", "album": "a", "heat": 1, "rank": 1,
               "mv_cover": "http://i0.hdslb.com/bfs/station_src/music_metadata/a.jpg"},
              {"music_id": "2", "music_title": "已 https", "singer": "s", "album": "a", "heat": 1, "rank": 2,
               "mv_cover": "https://i0.hdslb.com/bfs/station_src/music_metadata/b.jpg"},
              {"music_id": "3", "music_title": "空封面", "singer": "s", "album": "a", "heat": 1, "rank": 3,
               "mv_cover": "", "creation_cover": "http://i2.hdslb.com/bfs/archive/c.jpg"},
              {"music_id": "4", "music_title": "缺封面", "singer": "s", "album": "a", "heat": 1, "rank": 4},
              {"music_id": "5", "music_title": "坏封面", "singer": "s", "album": "a", "heat": 1, "rank": 5,
               "mv_cover": "not a url"}
            ]
          }
        }
        """#
        let items = try success(BiliChartParser.parseChart(json(raw)))
        XCTAssertEqual(items.count, 5)
        XCTAssertEqual(items[0].coverURL, "https://i0.hdslb.com/bfs/station_src/music_metadata/a.jpg")
        XCTAssertEqual(items[1].coverURL, "https://i0.hdslb.com/bfs/station_src/music_metadata/b.jpg")
        XCTAssertNil(items[2].coverURL, "mv_cover 空 → nil；不用 creation_cover（视频封面）兜底")
        XCTAssertNil(items[3].coverURL)
        XCTAssertNil(items[4].coverURL)
    }

    func testParseChartDropsInvalidRowsAndDedupes() throws {
        let raw = #"""
        {
          "code": 0,
          "data": {
            "list": [
              {"music_id": "A", "music_title": "保留一", "singer": " 歌手 甲 , 歌手乙 ", "album": " 专辑 ", "heat": 7, "rank": 1},
              {"music_id": "A", "music_title": "重复 music_id 丢弃", "singer": "x", "album": "", "heat": 99, "rank": 2},
              {"music_id": "", "music_title": "空 id 丢", "singer": "x", "album": "", "heat": 1, "rank": 3},
              {"music_title": "缺 id 丢", "singer": "x", "album": "", "heat": 1, "rank": 4},
              {"music_id": "B", "music_title": "   ", "singer": "x", "album": "", "heat": 1, "rank": 5},
              {"music_id": "C", "music_title": "缺歌手专辑", "heat": -5}
            ]
          }
        }
        """#
        let items = try success(BiliChartParser.parseChart(json(raw)))
        XCTAssertEqual(items.map(\.musicID), ["A", "C"])
        XCTAssertEqual(items[0].title, "保留一")
        XCTAssertEqual(items[0].singer, "歌手 甲 , 歌手乙", "singer 原串保留（仅 trim 首尾空白；内部逗号/空格不动）")
        XCTAssertEqual(items[0].album, "专辑")
        XCTAssertEqual(items[0].heat, 7)
        XCTAssertEqual(items[1].title, "缺歌手专辑")
        XCTAssertEqual(items[1].singer, "")
        XCTAssertEqual(items[1].album, "")
        XCTAssertEqual(items[1].heat, 0, "heat 缺失/负数 → 0（0 也如实保留行）")
        XCTAssertEqual(items[1].rank, 2, "缺省 rank = 保留行下标+1")
    }

    func testParseChartFailures() {
        assertFailure(BiliChartParser.parseChart(json("{bad")), .decodeFailed)
        assertFailure(BiliChartParser.parseChart(json(#"{"data":{"list":[]}}"#)),
                      .unknown("bili-chart-code-missing"))
        assertFailure(BiliChartParser.parseChart(json(#"{"code":-412,"data":{"list":[]}}"#)),
                      .unknown("bili-chart-code--412"))
        assertFailure(BiliChartParser.parseChart(json(#"{"code":0,"data":{}}"#)),
                      .unknown("bili-chart-list"))
        assertFailure(BiliChartParser.parseChart(json(#"{"code":0,"data":{"list":"no"}}"#)),
                      .unknown("bili-chart-list"))
        assertFailure(BiliChartParser.parseChart(json(#"{"code":0,"data":{"list":[]}}"#)),
                      .unknown("bili-chart-empty"))
        assertFailure(BiliChartParser.parseChart(json(#"{"code":0,"data":{"list":[{"music_title":""}]}}"#)),
                      .unknown("bili-chart-empty"))
        // 回显 list_id 与请求不一致 → 防串期
        assertFailure(BiliChartParser.parseChart(
            json(#"{"code":0,"data":{"list_id":456,"list":[{"music_id":"A","music_title":"t"}]}}"#),
            expectedListID: 455), .unknown("bili-chart-list-mismatch"))
        // 回显缺失 / expectedListID 为空 → 接受
        XCTAssertNoThrow(try success(BiliChartParser.parseChart(
            json(#"{"code":0,"data":{"list":[{"music_id":"A","music_title":"t"}]}}"#),
            expectedListID: 455)))
        XCTAssertNoThrow(try success(BiliChartParser.parseChart(
            json(#"{"code":0,"data":{"list_id":456,"list":[{"music_id":"A","music_title":"t"}]}}"#))))
    }

    func testParseChart344LegacyEdge() throws {
        let items = try success(BiliChartParser.parseChart(try fixture("bili_music_list_344"),
                                                           expectedListID: 344))
        XCTAssertEqual(items.count, 30)
        XCTAssertEqual(items.map(\.rank), Array(1...30))
        // 第 18 名「蒲公英的约定」实测 mv_cover 为空且 creation_cover 也为空 → nil（占位，不造假）
        let row18 = try XCTUnwrap(items.first { $0.rank == 18 })
        XCTAssertEqual(row18.title, "蒲公英的约定")
        XCTAssertEqual(row18.singer, "周杰伦")
        XCTAssertNil(row18.coverURL)
        // arc_list 29×5 + 1×4（不写死 5）不读；行数仍 30
        XCTAssertEqual(items.filter { $0.coverURL == nil }.count, 1)
        XCTAssertTrue(items.allSatisfy { !$0.title.isEmpty })
    }

    func testParserIgnoresCanListenAndCreationDuration() throws {
        // 455 第 1 行 creation_duration=250 / can_listen=true；第 2 行 can_listen=false；duration 一律不进模型
        let hot = try success(BiliChartParser.parseChart(try fixture("bili_music_list_455"),
                                                         expectedListID: 455))
        XCTAssertEqual(hot[0].title, "Call your name")
        XCTAssertEqual(hot[1].title, "小跳蛙")
        // 456 第 1 行 creation_duration=0，但原曲当然不为 0 秒：行模型根本没有 duration 字段；映射后必须为 0
        let creation = try success(BiliChartParser.parseChart(try fixture("bili_music_list_456"),
                                                              expectedListID: 456))
        let row = BiliRowRules.track(from: creation[0])
        XCTAssertEqual(row.duration, 0, "B 站无原曲时长：creation_duration（视频时长）绝不能当歌长")
        let hotRow = BiliRowRules.track(from: hot[0])
        XCTAssertEqual(hotRow.duration, 0)
    }
}
