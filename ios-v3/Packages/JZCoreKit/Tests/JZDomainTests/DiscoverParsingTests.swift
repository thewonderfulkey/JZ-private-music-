import XCTest
import Foundation
import JZCore
@testable import JZDomain

final class DiscoverParsingTests: XCTestCase {
    private func json(_ text: String) -> Data { Data(text.utf8) }

    private func success<T>(_ result: Result<T, AppFailure>,
                            file: StaticString = #filePath, line: UInt = #line) throws -> T {
        switch result {
        case .success(let value):
            return value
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

    // MARK: - 酷我热歌榜（S1-6）

    func testChartKeepsOfficialOrderAndDoesNotDropRows() throws {
        let raw = #"""
        {
          "name": "酷我热歌榜",
          "pub": "2026-11-17",
          "num": "100",
          "musiclist": [
            {"id": "668801544", "name": "慌啥子嘛 (赵本山版)", "artist": "赵本山", "album": "慌啥子嘛（赵本山版）", "duration": "4", "song_duration": "189"},
            {"id": 669608403, "name": "阴天也会有烦恼吗", "artist": "", "album": "", "duration": 272},
            {"id": "1003", "name": "夜曲 (DJ版)", "artist": "周杰伦", "album": "合集", "duration": "4", "song_duration": "198"},
            {"id": "1004", "name": "稻香 (0.8x 变速)", "artist": "周杰伦", "album": "魔杰座", "duration": "4", "song_duration": "181"},
            {"id": "1005", "name": "普通的一首", "artist": "歌手", "album": "专辑", "duration": "215"},
            {"name": "没有 rid 的歌", "artist": "某人"}
          ]
        }
        """#
        let page = try success(KuwoChartParser.parse(json(raw)))
        XCTAssertEqual(page.publishedDate, "2026-11-17")
        // 官方名次 = 原始下标 + 1：6 行里 1 行缺 id 被丢；DJ/变速行不筛、不重排、不删行（FR-HOME-006）
        XCTAssertEqual(page.songs.map(\.id.raw), ["668801544", "669608403", "1003", "1004", "1005"])
        XCTAssertEqual(page.songs.map(\.title),
                       ["慌啥子嘛 (赵本山版)", "阴天也会有烦恼吗", "夜曲 (DJ版)", "稻香 (0.8x 变速)", "普通的一首"])
        XCTAssertEqual(page.songs[2].title, "夜曲 (DJ版)", "DJ 行保留在第 3 位（官方第 3 名）")
        XCTAssertEqual(page.songs[3].title, "稻香 (0.8x 变速)", "变速行保留在第 4 位（官方第 4 名）")
        XCTAssertEqual(page.songs.map(\.platform), [.kuwo, .kuwo, .kuwo, .kuwo, .kuwo])
        XCTAssertEqual(page.songs.first?.id, TrackID(platform: "kuwo", raw: "668801544"))
        XCTAssertEqual(page.songs[1].artists, [])
        XCTAssertEqual(page.songs[1].album, "")
        XCTAssertTrue(page.songs.allSatisfy { $0.coverURL == nil }, "榜单接口无封面字段 → 不造假封面")
        XCTAssertEqual(page.songs[3].artists, ["周杰伦"])
        XCTAssertEqual(page.songs[3].album, "魔杰座")
    }

    func testChartDurationPrefersSongDurationOverDuration() throws {
        let raw = #"""
        {
          "musiclist": [
            {"id": "1", "name": "A", "duration": "4", "song_duration": "189"},
            {"id": "2", "name": "B", "duration": 272},
            {"id": "3", "name": "C", "duration": "107", "song_duration": "0"},
            {"id": "4", "name": "D", "duration": "0"},
            {"id": "5", "name": "E"}
          ]
        }
        """#
        let page = try success(KuwoChartParser.parse(json(raw)))
        XCTAssertEqual(page.songs.map(\.duration), [189, 272, 107, 0, 0])
    }

    func testChartPublishedDateNormalizesMissingOrEmpty() throws {
        let missing = try success(KuwoChartParser.parse(json(#"{"musiclist":[{"id":"1","name":"A"}]}"#)))
        XCTAssertNil(missing.publishedDate)
        let empty = try success(KuwoChartParser.parse(json(#"{"pub":"","musiclist":[{"id":"1","name":"A"}]}"#)))
        XCTAssertNil(empty.publishedDate)
    }

    func testChartEmptyOrBadCodeFails() {
        assertFailure(KuwoChartParser.parse(json(#"{"name":"空榜","musiclist":[]}"#)),
                      .unknown("kuwo-hot-empty"))
        assertFailure(KuwoChartParser.parse(json(#"{"name":"空榜"}"#)),
                      .unknown("kuwo-hot-empty"))
        // web id 489927 会回 {}（HTTP 200，2 字节）：必须判失败而不是空榜
        assertFailure(KuwoChartParser.parse(json("{}")), .unknown("kuwo-hot-empty"))
        assertFailure(KuwoChartParser.parse(json(#"{"musiclist":"not-an-array"}"#)),
                      .unknown("kuwo-hot-empty"))
        assertFailure(KuwoChartParser.parse(json(#"{"code":500,"musiclist":[{"id":"1","name":"x"}]}"#)),
                      .unknown("kuwo-hot-code-500"))
        // code=200 正常通过
        let ok = KuwoChartParser.parse(json(#"{"code":200,"musiclist":[{"id":"1","name":"x"}]}"#))
        if case .failure(let failure) = ok {
            XCTFail("code=200 应成功，实际失败：\(failure)")
        }
    }

    func testKuwoTextDecodesUnicodeEscapesAndEntities() throws {
        let raw = #"""
        {"musiclist":[
          {"id":"1","name":"A\u0026B 歌","artist":"C\\u0026D","album":"E&amp;F&nbsp;G"},
          {"id":"2","name":"笑\\uD83D\\uDE00脸","artist":"歌手"}
        ]}
        """#
        let page = try success(KuwoChartParser.parse(json(raw)))
        XCTAssertEqual(page.songs.count, 2)
        XCTAssertEqual(page.songs[0].title, "A&B 歌", "JSON \\uXXXX 直接解出 &")
        XCTAssertEqual(page.songs[0].artists, ["C", "D"], "双层转义 \\\\u0026 → & 后按全局歌手分隔符拆开")
        XCTAssertEqual(page.songs[0].album, "E&F G")
        XCTAssertEqual(page.songs[1].title, "笑😀脸", "\\uD83D\\uDE00 代理对解成 emoji")
    }

    // MARK: - 最新单曲（S1-7）

    func testLatestOrderStableByReleaseDate() throws {
        let raw = #"""
        {
          "code": 200,
          "data": {
            "name": "每日最新单曲推荐",
            "total": "653",
            "musicList": [
              {"rid": 1, "name": "A", "artist": "歌手A", "album": "专辑A", "duration": 200, "releaseDate": "2026-11-17"},
              {"rid": 2, "name": "B", "artist": "歌手B", "album": "", "duration": 200, "releaseDate": "2026-11-18"},
              {"rid": 3, "name": "C", "artist": "歌手C", "album": "", "duration": 200, "releaseDate": "2026-11-18"},
              {"rid": 4, "name": "D", "artist": "歌手D", "album": "", "duration": 200, "releaseDate": ""},
              {"rid": 1, "name": "A 重复条目", "artist": "歌手A", "album": "", "duration": 200, "releaseDate": "2026-11-19"},
              {"rid": 5, "name": "E", "artist": "歌手E", "album": "", "duration": 200},
              {"rid": 6, "name": "F", "artist": "歌手F", "album": "", "duration": 200, "releaseDate": "2026-11-16"},
              {"rid": 7, "name": "G", "artist": "歌手G", "album": "", "duration": 200, "releaseDate": "   "}
            ]
          }
        }
        """#
        let releases = try success(KuwoPlaylistParser.parseLatest(json(raw)))
        // 倒序 + 同日保原序 + 缺日期最后 + 同 rid 去重（保留首次出现）
        XCTAssertEqual(releases.map(\.track.id.raw), ["2", "3", "1", "6", "4", "5", "7"])
        XCTAssertEqual(releases.map(\.releaseDate),
                       ["2026-11-18", "2026-11-18", "2026-11-17", "2026-11-16", nil, nil, nil])
        XCTAssertEqual(releases[0].track.title, "B")
        XCTAssertEqual(releases[1].track.title, "C", "同日保原序：B 在 C 前")
        XCTAssertEqual(releases[2].track.title, "A", "同 rid 去重保留首次出现（不采用 11-19 的重复行）")
        XCTAssertEqual(releases[2].releaseDate, "2026-11-17")
        XCTAssertEqual(releases.suffix(3).map(\.track.title), ["D", "E", "G"], "缺日期条目保持输入相对顺序")
        XCTAssertEqual(releases[0].track.id, TrackID(platform: "kuwo", raw: "2"))
        XCTAssertEqual(releases[0].track.artists, ["歌手B"])
    }

    func testLatestDurationUsesMMSSWhenSecondsDiffer() throws {
        let raw = #"""
        {
          "code": 200,
          "data": {
            "musicList": [
              {"rid": 1, "name": "秒数正常", "duration": 267, "songTimeMinutes": "04:27", "releaseDate": "2026-11-18"},
              {"rid": 2, "name": "秒数脏值", "duration": 4, "songTimeMinutes": "03:09", "releaseDate": "2026-11-18"},
              {"rid": 3, "name": "秒数为 0", "duration": 0, "songTimeMinutes": "03:00", "releaseDate": "2026-11-18"},
              {"rid": 4, "name": "差 11 秒", "duration": 200, "songTimeMinutes": "03:09", "releaseDate": "2026-11-18"},
              {"rid": 5, "name": "差 2 秒", "duration": 200, "songTimeMinutes": "03:18", "releaseDate": "2026-11-18"},
              {"rid": 6, "name": "无秒数", "songTimeMinutes": "02:05", "releaseDate": "2026-11-18"},
              {"rid": 7, "name": "mm:ss 不合法", "duration": 100, "songTimeMinutes": "00:60", "releaseDate": "2026-11-18"},
              {"rid": 8, "name": "无任何时长", "releaseDate": "2026-11-18"}
            ]
          }
        }
        """#
        let releases = try success(KuwoPlaylistParser.parseLatest(json(raw)))
        let byID = Dictionary(uniqueKeysWithValues: releases.map { ($0.track.id.raw, $0.track.duration) })
        XCTAssertEqual(byID["1"], 267)
        XCTAssertEqual(byID["2"], 189, "duration=4 被 songTimeMinutes=03:09 纠正")
        XCTAssertEqual(byID["3"], 180)
        XCTAssertEqual(byID["4"], 189, "差 11 秒 > 5 → 取 mm:ss")
        XCTAssertEqual(byID["5"], 200, "差 2 秒 ≤ 5 → 保留秒数")
        XCTAssertEqual(byID["6"], 125)
        XCTAssertEqual(byID["7"], 100, "mm:ss 非法（秒=60）→ 保留秒数")
        XCTAssertEqual(byID["8"], 0)
    }

    func testLatestCoverUpgradesToHTTPS() throws {
        let raw = #"""
        {
          "code": 200,
          "data": {
            "musicList": [
              {"rid": 1, "name": "http 封面", "duration": 200, "releaseDate": "2026-11-18", "pic": "http://img4.kuwo.cn/star/albumcover/500/a.jpg"},
              {"rid": 2, "name": "kwcdn 封面", "duration": 200, "releaseDate": "2026-11-18", "pic": "http://img1.kwcdn.kuwo.cn/star/albumcover/500/b.jpg"},
              {"rid": 3, "name": "无封面", "duration": 200, "releaseDate": "2026-11-18"},
              {"rid": 4, "name": "空封面", "duration": 200, "releaseDate": "2026-11-18", "pic": ""}
            ]
          }
        }
        """#
        let releases = try success(KuwoPlaylistParser.parseLatest(json(raw)))
        let byID = Dictionary(uniqueKeysWithValues: releases.map { ($0.track.id.raw, $0.track) })
        XCTAssertEqual(byID["1"]?.coverURL, "https://img4.kuwo.cn/star/albumcover/500/a.jpg")
        XCTAssertEqual(byID["2"]?.coverURL, "https://img1.kuwo.cn/star/albumcover/500/b.jpg")
        XCTAssertNil(byID["3"]?.coverURL)
        XCTAssertNil(byID["4"]?.coverURL)
        // 与图片管线同一口径：直接走 ImagePolicy.upgradedURLString
        XCTAssertEqual(byID["1"]?.coverURL,
                       ImagePolicy.upgradedURLString("http://img4.kuwo.cn/star/albumcover/500/a.jpg"))
    }

    func testLatestModulePrefixTwelve() throws {
        XCTAssertEqual(DiscoverLimits.latestModule, 12)
        let rows: [[String: Any]] = (1...15).map { index in
            [
                "rid": 1000 + index,
                "name": "新歌 \(index)",
                "artist": "歌手 \(index)",
                "duration": 200,
                "releaseDate": String(format: "2026-11-%02d", 30 - index),
            ]
        }
        // 故意倒序输入：1→15 的日期由新到旧，输入顺序由旧到新
        let object: [String: Any] = ["code": 200, "data": ["musicList": Array(rows.reversed())]]
        let payload = try JSONSerialization.data(withJSONObject: object)
        let releases = try success(KuwoPlaylistParser.parseLatest(payload))
        XCTAssertEqual(releases.count, 15, "解析按整页上限保留全部行，不在解析层截断")
        let module = Array(releases.prefix(DiscoverLimits.latestModule))
        XCTAssertEqual(module.count, 12)
        XCTAssertEqual(module.map(\.track.title), (1...12).map { "新歌 \($0)" })
        XCTAssertEqual(module.map(\.releaseDate),
                       (1...12).map { String(format: "2026-11-%02d", 30 - $0) })
        // 模块 12 与整页 15 同源同序：模块 = ordered.prefix(12)
        XCTAssertEqual(module.map(\.track.id), releases.prefix(12).map(\.track.id))
    }

    func testLatestRejectsEmptyOrBadPayloads() {
        assertFailure(KuwoPlaylistParser.parseLatest(json(#"{"code":200,"data":{"musicList":[]}}"#)),
                      .unknown("kuwo-latest-empty"))
        assertFailure(KuwoPlaylistParser.parseLatest(json(#"{"code":200,"data":{}}"#)),
                      .unknown("kuwo-latest-empty"))
        assertFailure(KuwoPlaylistParser.parseLatest(json(#"{"code":200}"#)),
                      .unknown("kuwo-latest-empty"))
        assertFailure(KuwoPlaylistParser.parseLatest(json(#"{"code":500,"data":{"musicList":[{"rid":1,"name":"x"}]}}"#)),
                      .unknown("kuwo-latest-code-500"))
        assertFailure(KuwoPlaylistParser.parseLatest(json(#"{"data":{"musicList":[{"rid":1,"name":"x"}]}}"#)),
                      .unknown("kuwo-latest-code-missing"))
        // 全是无效行（rid=0 / 空歌名 / 缺 rid）→ 空判失败
        let invalid = #"{"code":200,"data":{"musicList":[{"rid":0,"name":"a"},{"rid":1,"name":""},{"name":"b"}]}}"#
        assertFailure(KuwoPlaylistParser.parseLatest(json(invalid)), .unknown("kuwo-latest-empty"))
    }

    // MARK: - 歌单广场（S1-9）

    func testSquareParsesFieldsTotalAndHTTPS() throws {
        let raw = #"""
        {
          "code": 200,
          "data": {
            "total": "1754",
            "data": [
              {"id": 3678617986, "name": "古风戏腔丨一曲舞霓裳清影醉红颜", "img": "http://img1.kuwo.cn/star/userpl2015/40/22/a.jpg", "uname": "给票认真画", "total": "104", "listencnt": "912116"},
              {"id": "3575766446", "name": "短视频DJ热门歌曲｜网红BGM", "img": "https://img1.kuwo.cn/star/userpl2015/25/94/b.jpg", "uname": "诗情画意", "total": "41", "listencnt": 4743590},
              {"id": "9001", "name": "只有 img1 的歌单", "img": "", "img1": "http://img1.kwcdn.kuwo.cn/star/c.jpg", "uname": "某人", "total": 7, "listencnt": 0},
              {"name": "没有 id 的那条"}
            ]
          }
        }
        """#
        let page = try success(KuwoPlaylistParser.parseSquare(json(raw)))
        XCTAssertEqual(page.total, 1754)
        XCTAssertEqual(page.items.map(\.id), ["3678617986", "3575766446", "9001"])
        let first = page.items[0]
        XCTAssertEqual(first.name, "古风戏腔丨一曲舞霓裳清影醉红颜")
        XCTAssertEqual(first.coverURL, "https://img1.kuwo.cn/star/userpl2015/40/22/a.jpg")
        XCTAssertEqual(first.creator, "给票认真画")
        XCTAssertEqual(first.songCount, 104)
        XCTAssertEqual(first.playCount, 912116)
        let second = page.items[1]
        XCTAssertEqual(second.coverURL, "https://img1.kuwo.cn/star/userpl2015/25/94/b.jpg")
        XCTAssertEqual(second.songCount, 41)
        XCTAssertEqual(second.playCount, 4743590)
        let third = page.items[2]
        XCTAssertEqual(third.coverURL, "https://img1.kuwo.cn/star/c.jpg", "img 为空退回 img1；http→https 且 kwcdn→kuwo.cn")
        XCTAssertEqual(third.songCount, 7)
        XCTAssertEqual(third.playCount, 0)
    }

    func testSquareTotalFallsBackToCountAndRejectsBadPayloads() throws {
        let raw = #"{"code":200,"data":{"data":[{"id":"1","name":"歌单A","img":"http://img1.kuwo.cn/a.jpg","uname":"u","total":"3","listencnt":"5"}]}}"#
        let page = try success(KuwoPlaylistParser.parseSquare(json(raw)))
        XCTAssertEqual(page.total, 1, "data.total 缺失时退回本页条数")
        assertFailure(KuwoPlaylistParser.parseSquare(json(#"{"code":200,"data":{"data":[]}}"#)),
                      .unknown("kuwo-square-empty"))
        assertFailure(KuwoPlaylistParser.parseSquare(json(#"{"code":200,"data":{"data":[{"name":"没有 id"}]}}"#)),
                      .unknown("kuwo-square-empty"))
        assertFailure(KuwoPlaylistParser.parseSquare(json(#"{"code":500,"data":{"data":[{"id":"1","name":"x"}]}}"#)),
                      .unknown("kuwo-square-code-500"))
        assertFailure(KuwoPlaylistParser.parseSquare(json(#"{"code":200}"#)),
                      .unknown("kuwo-square-empty"))
        assertFailure(KuwoPlaylistParser.parseSquare(json(#"{"data":{"data":[{"id":"1","name":"x"}]}}"#)),
                      .unknown("kuwo-square-code-missing"))
    }

    // MARK: - 歌单详情（S1-10）

    func testDetailPreservesInterfaceOrderAndSummaryFields() throws {
        let raw = #"""
        {
          "code": 200,
          "data": {
            "id": "3678617986",
            "name": "古风戏腔丨一曲舞霓裳清影醉红颜",
            "img": "http://img1.kwcdn.kuwo.cn/star/userpl2015/40/22/a.jpg",
            "uname": "kw2427722717",
            "userName": "给票认真画",
            "total": "104",
            "listencnt": "912116",
            "musicList": [
              {"rid": 228908, "name": "牵丝戏", "artist": "银临&Aki阿杰", "album": "牵丝戏", "duration": 239, "pic": "https://img4.kuwo.cn/a.jpg", "releaseDate": "2015-01-01"},
              {"rid": 670146452, "name": "唐人恋曲", "artist": "小唐人", "album": "唐人恋曲", "duration": 212, "pic": "http://img4.kuwo.cn/b.jpg", "releaseDate": "2020-08-18"}
            ]
          }
        }
        """#
        let detail = try success(KuwoPlaylistParser.parseDetail(json(raw), requestedID: "ignored"))
        XCTAssertEqual(detail.id, "3678617986")
        XCTAssertEqual(detail.name, "古风戏腔丨一曲舞霓裳清影醉红颜")
        XCTAssertEqual(detail.coverURL, "https://img1.kuwo.cn/star/userpl2015/40/22/a.jpg")
        XCTAssertEqual(detail.creator, "给票认真画", "creator 取 userName 而非登录名 uname")
        XCTAssertEqual(detail.totalSongCount, 104, "totalSongCount = data.total（总曲数，不是已载入条数）")
        XCTAssertEqual(detail.playCount, 912116)
        // 保持接口顺序：发行日若升序排列，二次排序会让唐人恋曲跑到前面；这里必须仍是接口顺序
        XCTAssertEqual(detail.songs.map(\.title), ["牵丝戏", "唐人恋曲"])
        XCTAssertEqual(detail.songs[0].artists, ["银临", "Aki阿杰"])
        XCTAssertEqual(detail.songs[0].album, "牵丝戏")
        XCTAssertEqual(detail.songs[0].duration, 239)
        XCTAssertEqual(detail.songs[0].coverURL, "https://img4.kuwo.cn/a.jpg")
        XCTAssertEqual(detail.songs[1].coverURL, "https://img4.kuwo.cn/b.jpg")
    }

    func testDetailFallsBackToRequestedIDUnameAndMMSSDuration() throws {
        let raw = #"""
        {
          "code": 200,
          "data": {
            "name": "没有 id 的详情",
            "uname": "备用创建者",
            "musicList": [
              {"rid": 1, "name": "只有 mm:ss", "artist": "歌手", "album": "", "duration": 4, "songTimeMinutes": "03:09"},
              {"rid": 2, "name": "无时长", "artist": "歌手"},
              {"rid": 3, "name": "无 pic", "artist": "歌手", "duration": 200}
            ]
          }
        }
        """#
        let detail = try success(KuwoPlaylistParser.parseDetail(json(raw), requestedID: "1082685104"))
        XCTAssertEqual(detail.id, "1082685104", "data.id 缺失时退回请求 pid")
        XCTAssertNil(detail.coverURL)
        XCTAssertEqual(detail.creator, "备用创建者", "userName 缺失时退回 uname")
        XCTAssertEqual(detail.totalSongCount, 3, "data.total 缺失时退回已载入条数")
        XCTAssertEqual(detail.playCount, 0)
        XCTAssertEqual(detail.songs.map(\.duration), [189, 0, 200])
        XCTAssertNil(detail.songs[2].coverURL)
        XCTAssertEqual(detail.songs[2].artists, ["歌手"])
    }

    func testDetailRejectsEmptyOrBadCode() {
        assertFailure(KuwoPlaylistParser.parseDetail(json(#"{"code":200,"data":{"musicList":[]}}"#), requestedID: "1"),
                      .unknown("kuwo-detail-empty"))
        assertFailure(KuwoPlaylistParser.parseDetail(json(#"{"code":200,"data":{"musicList":[{"rid":0,"name":"x"}]}}"#), requestedID: "1"),
                      .unknown("kuwo-detail-empty"))
        assertFailure(KuwoPlaylistParser.parseDetail(json(#"{"code":200}"#), requestedID: "1"),
                      .unknown("kuwo-detail-empty"))
        assertFailure(KuwoPlaylistParser.parseDetail(json(#"{"code":401,"data":{"musicList":[{"rid":1,"name":"x"}]}}"#), requestedID: "1"),
                      .unknown("kuwo-detail-code-401"))
        assertFailure(KuwoPlaylistParser.parseDetail(json(#"{"data":{"musicList":[{"rid":1,"name":"x"}]}}"#), requestedID: "1"),
                      .unknown("kuwo-detail-code-missing"))
    }

    // MARK: - 歌手目录（S1-11）

    func testArtistDirectoryParsesFieldsAndAvatarPrecedence() throws {
        let raw = #"""
        {
          "code": 200,
          "data": {
            "total": "8849",
            "artistList": [
              {"id": 336, "name": "周杰伦", "aartist": "Jay Chou", "pic300": "http://img1.kuwo.cn/star/starheads/300/a.jpg", "pic": "https://img1.kuwo.cn/pic.jpg", "pic120": "https://img1.kuwo.cn/pic120.jpg", "artistFans": 1664361, "musicNum": 1707, "albumNum": 45},
              {"id": "5371", "name": "G.E.M.邓紫棋", "pic": "http://img1.kwcdn.kuwo.cn/star/starheads/200/b.jpg", "pic120": "https://img4.kuwo.cn/star/starheads/120/b.jpg", "artistFans": "957941", "musicNum": 958, "albumNum": 20},
              {"id": "5372", "name": "只有 pic120", "aartist": "", "pic120": "https://img4.kuwo.cn/star/starheads/120/c.jpg"},
              {"id": "5373", "name": "没有头像的歌手"},
              {"name": "没有 id 的歌手"}
            ]
          }
        }
        """#
        let page = try success(KuwoArtistParser.parseDirectory(json(raw)))
        XCTAssertEqual(page.total, 8849)
        XCTAssertEqual(page.items.map(\.id), ["336", "5371", "5372", "5373"])
        let first = page.items[0]
        XCTAssertEqual(first.name, "周杰伦")
        XCTAssertEqual(first.alias, "Jay Chou")
        XCTAssertEqual(first.avatarURL, "https://img1.kuwo.cn/star/starheads/300/a.jpg", "pic300 优先")
        XCTAssertEqual(first.fans, 1664361)
        XCTAssertEqual(first.songCount, 1707)
        XCTAssertEqual(first.albumCount, 45)
        let second = page.items[1]
        XCTAssertEqual(second.avatarURL, "https://img1.kuwo.cn/star/starheads/200/b.jpg",
                       "无 pic300 时 pic 优先于 pic120；http→https 且 kwcdn→kuwo.cn")
        XCTAssertNil(second.alias, "aartist 缺失 → nil")
        XCTAssertEqual(second.fans, 957941, "字符串数字也收")
        let third = page.items[2]
        XCTAssertEqual(third.avatarURL, "https://img4.kuwo.cn/star/starheads/120/c.jpg", "退回 pic120")
        XCTAssertNil(third.alias, "空 aartist → nil")
        XCTAssertEqual(third.fans, 0)
        XCTAssertEqual(third.songCount, 0)
        XCTAssertEqual(third.albumCount, 0)
        XCTAssertNil(page.items[3].avatarURL)
    }

    func testArtistDirectoryRejectsEmptyOrBadCode() {
        assertFailure(KuwoArtistParser.parseDirectory(json(#"{"code":200,"data":{"artistList":[]}}"#)),
                      .unknown("kuwo-artists-empty"))
        assertFailure(KuwoArtistParser.parseDirectory(json(#"{"code":200,"data":{"artistList":[{"name":"没有 id"}]}}"#)),
                      .unknown("kuwo-artists-empty"))
        assertFailure(KuwoArtistParser.parseDirectory(json(#"{"code":200}"#)),
                      .unknown("kuwo-artists-empty"))
        assertFailure(KuwoArtistParser.parseDirectory(json(#"{"code":500,"data":{"artistList":[{"id":"1","name":"x"}]}}"#)),
                      .unknown("kuwo-artists-code-500"))
        assertFailure(KuwoArtistParser.parseDirectory(json(#"{"data":{"artistList":[{"id":"1","name":"x"}]}}"#)),
                      .unknown("kuwo-artists-code-missing"))
    }

    // MARK: - 歌手歌曲（S1-12）

    func testArtistSongsParsesFieldsAndKeepsOrder() throws {
        let raw = #"""
        {
          "code": 200,
          "data": {
            "total": "1707",
            "list": [
              {"rid": 228908, "name": "晴天", "artist": "周杰伦", "album": "叶惠美", "duration": 269, "songTimeMinutes": "04:29", "pic": "http://img4.kuwo.cn/a.jpg", "releasedate": "2003-07-31"},
              {"rid": 440613, "name": "稻香", "artist": "周杰伦", "album": "魔杰座", "duration": 4, "songTimeMinutes": "03:43", "pic": "", "albumpic": "http://img1.kwcdn.kuwo.cn/b.jpg"},
              {"rid": 440614, "name": "夜曲 (DJ版)", "artist": "周杰伦", "album": "十一月的萧邦", "duration": 230},
              {"rid": 2, "name": "无 pic 行", "artist": "某人", "duration": 200},
              {"rid": "0", "name": "rid=0 丢掉"},
              {"rid": 3, "name": "", "artist": "空歌名丢掉"}
            ]
          }
        }
        """#
        let page = try success(KuwoArtistParser.parseSongs(json(raw)))
        XCTAssertEqual(page.total, 1707)
        XCTAssertEqual(page.items.map(\.id.raw), ["228908", "440613", "440614", "2"])
        XCTAssertEqual(page.items.map(\.title), ["晴天", "稻香", "夜曲 (DJ版)", "无 pic 行"],
                       "接口原序；DJ 行不删、不重排")
        XCTAssertEqual(page.items[0].platform, .kuwo)
        XCTAssertEqual(page.items[0].artists, ["周杰伦"])
        XCTAssertEqual(page.items[0].album, "叶惠美")
        XCTAssertEqual(page.items[0].duration, 269)
        XCTAssertEqual(page.items[0].coverURL, "https://img4.kuwo.cn/a.jpg")
        XCTAssertEqual(page.items[1].duration, 223, "duration=4 被 songTimeMinutes=03:43 纠正")
        XCTAssertEqual(page.items[1].coverURL, "https://img1.kuwo.cn/b.jpg",
                       "pic 为空时退回 albumpic，并升 https / 映射 kwcdn")
        XCTAssertEqual(page.items[2].duration, 230)
        XCTAssertNil(page.items[2].coverURL)
        XCTAssertNil(page.items[3].coverURL)
        XCTAssertEqual(page.items[3].duration, 200)
    }

    func testArtistSongsRejectsEmptyOrBadCode() {
        assertFailure(KuwoArtistParser.parseSongs(json(#"{"code":200,"data":{"list":[]}}"#)),
                      .unknown("kuwo-artist-songs-empty"))
        assertFailure(KuwoArtistParser.parseSongs(json(#"{"code":200,"data":{"list":[{"rid":"0","name":"x"}]}}"#)),
                      .unknown("kuwo-artist-songs-empty"))
        assertFailure(KuwoArtistParser.parseSongs(json(#"{"code":200}"#)),
                      .unknown("kuwo-artist-songs-empty"))
        assertFailure(KuwoArtistParser.parseSongs(json(#"{"code":500,"data":{"list":[{"rid":1,"name":"x"}]}}"#)),
                      .unknown("kuwo-artist-songs-code-500"))
        assertFailure(KuwoArtistParser.parseSongs(json(#"{"data":{"list":[{"rid":1,"name":"x"}]}}"#)),
                      .unknown("kuwo-artist-songs-code-missing"))
    }

    func testDiscoverParsersRejectGarbageBytes() {
        let garbage = Data([0x00, 0xFF, 0x7B, 0x01])
        assertFailure(KuwoChartParser.parse(garbage), .decodeFailed)
        assertFailure(KuwoPlaylistParser.parseLatest(garbage), .decodeFailed)
        assertFailure(KuwoPlaylistParser.parseSquare(garbage), .decodeFailed)
        assertFailure(KuwoPlaylistParser.parseDetail(garbage), .decodeFailed)
        assertFailure(KuwoArtistParser.parseDirectory(garbage), .decodeFailed)
        assertFailure(KuwoArtistParser.parseSongs(garbage), .decodeFailed)
        // 顶层不是对象（数组）→ decodeFailed
        assertFailure(KuwoChartParser.parse(json("[]")), .decodeFailed)
        assertFailure(KuwoArtistParser.parseDirectory(json("[]")), .decodeFailed)
    }

    // MARK: - 源歌手字段统一清洗（T29）

    func testKuwoChartAndPlaylistCleanDoubleSlashArtists() throws {
        let chart = try success(KuwoChartParser.parse(
            json(#"{"musiclist":[{"id":"1","name":"A","artist":"A//B","album":""}]}"#)))
        XCTAssertEqual(chart.songs[0].artists, ["A", "B"])
        XCTAssertEqual(chart.songs[0].artistLine, "A/B")

        let detail = try success(KuwoPlaylistParser.parseDetail(
            json(#"{"code":200,"data":{"musicList":[{"rid":1,"name":"B","artist":"A / / B","duration":100}]}}"#),
            requestedID: "1"))
        XCTAssertEqual(detail.songs[0].artists, ["A", "B"])

        let latest = try success(KuwoPlaylistParser.parseLatest(
            json(#"{"code":200,"data":{"musicList":[{"rid":1,"name":"C","artist":"A／／B","duration":100}]}}"#)))
        XCTAssertEqual(latest[0].track.artists, ["A", "B"])
        XCTAssertFalse(latest[0].track.artistLine.contains("//"))
    }

    func testKuwoArtistSongsCleanDoubleSlashArtists() throws {
        let raw = #"{"code":200,"data":{"total":"1","list":[{"rid":1,"name":"歌","artist":"A//B","duration":100}]}}"#
        let page = try success(KuwoArtistParser.parseSongs(json(raw)))
        XCTAssertEqual(page.items[0].artists, ["A", "B"])
        XCTAssertEqual(page.items[0].artistLine, "A/B")
        XCTAssertFalse(page.items[0].artistLine.contains("//"))
    }

    func testKuwoArtistDirectoryAndSearchFoldDoubleSlashInNamesAndAliases() throws {
        let raw = #"""
        {"code":200,"data":{"total":"2","artistList":[
          {"id":"1","name":"A//B","aartist":"X//Y"},
          {"id":"2","name":"//C//","aartist":"//"}
        ]}}
        """#
        let directory = try success(KuwoArtistParser.parseDirectory(json(raw)))
        XCTAssertEqual(directory.items.map(\.name), ["A/B", "C"])
        XCTAssertEqual(directory.items[0].alias, "X/Y")
        XCTAssertNil(directory.items[1].alias)

        let search = Data("""
        {'abslist':[{'ARTISTID':'1','ARTIST':'A//B','AARTIST':'X//Y','PICPATH':'','SONGNUM':'1','ALBUMNUM':'1','ARTISTFANS':'1'}]}
        """.utf8)
        let profiles = try success(KuwoArtistParser.parseSearchProfiles(search))
        XCTAssertEqual(profiles[0].name, "A/B")
        XCTAssertEqual(profiles[0].alias, "X/Y")
    }

    func testNeteaseDiscoverCleansArrayArtistsWithoutSplittingAmpersandNames() throws {
        let raw = #"""
        {"code":200,"playlist":{"id":1,"name":"歌单","tracks":[
          {"id":1,"name":"歌","ar":[{"name":"A//B"},{"name":"Simon & Garfunkel"}],"al":{"name":"专辑"},"dt":1000}
        ]}}
        """#
        let detail = try success(NeteaseDiscoverParser.parsePlaylistDetail(json(raw), requestedID: "1"))
        XCTAssertEqual(detail.songs[0].artists, ["A", "B", "Simon & Garfunkel"])
        XCTAssertEqual(detail.songs[0].artistLine, "A/B/Simon & Garfunkel")
        XCTAssertFalse(detail.songs[0].artistLine.contains("//"))
    }

    func testBiliDisplaySanitizesDoubleSlashWhileQueryStillSplits() throws {
        let raw = #"{"code":0,"data":{"list":[{"music_id":"MA-1","music_title":"歌","singer":"A//B","album":"","heat":0,"rank":1}]}}"#
        let chart = try success(BiliChartParser.parseChart(json(raw)))
        XCTAssertEqual(chart[0].singer, "A/B", "解析边界折叠连续斜杠，逗号/& 保留")
        let item = BiliChartItem(musicID: "MA-1", title: "歌", singer: "A//B", album: "",
                                 heat: 0, rank: 1, coverURL: nil)
        let track = BiliRowRules.track(from: item)
        XCTAssertEqual(track.artists, ["A/B"])
        XCTAssertFalse(track.artistLine.contains("//"))
        XCTAssertEqual(BiliSeedRules.queryArtists(singerRaw: "A//B"), ["A", "B"])
    }
}

