import XCTest
import Foundation
import JZCore
@testable import JZDomain

/// M6-S2 网易数据层：解析（热歌/详情/列表）、端点、v3→v1 回退口径。
/// 夹具来源/合成标注见 `Fixtures/Discover/netease_banner_manifest.json`（本次未联网重采）。
final class NeteaseDiscoverParsingTests: XCTestCase {
    private func json(_ text: String) -> Data { Data(text.utf8) }

    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json",
                                                  subdirectory: "Fixtures/Discover"),
                                "缺少夹具 \(name).json")
        return try Data(contentsOf: url)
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

    private func makeDetail(id: String = "x", songs: Int = 1) -> PlaylistDetail {
        PlaylistDetail(
            id: id, name: "测试", coverURL: nil, creator: "", totalSongCount: songs, playCount: 0,
            songs: (0..<songs).map { index in
                DisplayedTrack(id: TrackID(platform: "netease", raw: "\(index + 1)"),
                               title: "T\(index + 1)", artists: ["A"], album: "",
                               duration: 100, coverURL: nil, platform: .netease)
            })
    }

    // MARK: - 夹具清单

    func testFixtureManifestMatchesFiles() throws {
        let data = try fixture("netease_banner_manifest")
        let root = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let entries = try XCTUnwrap(root["entries"] as? [[String: Any]])
        XCTAssertEqual(entries.count, 10)
        for entry in entries {
            let file = try XCTUnwrap(entry["file"] as? String)
            let expected = try XCTUnwrap(entry["bytes"] as? Int)
            let name = file.replacingOccurrences(of: ".json", with: "")
            let body = try fixture(name)
            XCTAssertEqual(body.count, expected, "夹具 \(file) 字节数变了（被改动过）")
            XCTAssertFalse((entry["source"] as? String ?? "").isEmpty, "\(file) 缺来源标注")
            XCTAssertNotNil(entry["synthetic"] as? Bool, "\(file) 缺 synthetic 标注")
        }
    }

    // MARK: - 网易热歌榜（v3）

    func testHotChartV3FieldsOrderUpdateTimeAndNoJunkFilter() throws {
        let page = try success(NeteaseDiscoverParser.parseHotChart(try fixture("netease_hot_v3")))
        let expectedIDs = ["3453304463", "18478568150", "2001", "2002", "2003",
                           "2004", "2005", "2006", "2008"]
        XCTAssertEqual(page.songs.map(\.id.raw), expectedIDs,
                       "有效行原序；id=0/空歌名/缺 id 被丢（数据有效性），DJ/变速行不删")
        XCTAssertEqual(page.songs.map(\.platform), Array(repeating: .netease, count: 9))
        XCTAssertEqual(page.updateTime, 1_700_000_000_000, "updateTime 取 playlist.updateTime 原值")

        let first = page.songs[0]
        XCTAssertEqual(first.title, "降温")
        XCTAssertEqual(first.artists, ["Zzh"])
        XCTAssertEqual(first.album, "降温")
        XCTAssertEqual(first.duration, 199.229, accuracy: 0.001, "199229ms → 199.229s（精确）")
        XCTAssertEqual(first.coverURL, "https://p/v3.jpg", "http→https")

        let big = page.songs[1]
        XCTAssertEqual(big.id, TrackID(platform: "netease", raw: "18478568150"))
        XCTAssertEqual(big.artists, [])
        XCTAssertEqual(big.album, "")
        XCTAssertNil(big.coverURL)
        XCTAssertEqual(big.duration, 100, accuracy: 0.001)

        // 不删行、不重排：DJ 第 3 位、变速第 4 位（官方名次按最终有效行下标 + 1）
        XCTAssertEqual(page.songs[2].title, "夜曲 (DJ版)")
        XCTAssertEqual(page.songs[2].artists, ["周杰伦"])
        XCTAssertEqual(page.songs[2].duration, 198, accuracy: 0.001)
        XCTAssertEqual(page.songs[3].title, "稻香 (0.8x 变速)")
        XCTAssertEqual(page.songs[3].album, "魔杰座")
        XCTAssertEqual(page.songs[3].duration, 181, accuracy: 0.001)

        // 歌手按数组逐项保留：A&B 不劈开；专辑 & 合辑；封面升 https
        XCTAssertEqual(page.songs[4].title, "A&B 合唱")
        XCTAssertEqual(page.songs[4].artists, ["A&B", "C"])
        XCTAssertEqual(page.songs[4].album, "专辑 & 合辑")
        XCTAssertEqual(page.songs[4].coverURL, "https://p1.music.126.net/amp.jpg")

        // dt 正数优先、duration 兜底、dt=0 回退 duration、都无 → 0
        XCTAssertEqual(page.songs[5].duration, 269, accuracy: 0.001)
        XCTAssertEqual(page.songs[6].duration, 200, accuracy: 0.001)
        XCTAssertEqual(page.songs[7].duration, 0, accuracy: 0.001)

        // HTML 实体清洗 + 毫秒精确换算
        XCTAssertEqual(page.songs[8].title, "HTML & 实体")
        XCTAssertEqual(page.songs[8].duration, 123.456, accuracy: 0.001)
    }

    func testHotChartV1ShapeAndNoCodeAccepted() throws {
        let page = try success(NeteaseDiscoverParser.parseHotChart(try fixture("netease_hot_v1")))
        XCTAssertEqual(page.songs.count, 3)
        XCTAssertNil(page.updateTime)

        let sunny = page.songs[0]
        XCTAssertEqual(sunny.id.raw, "186016")
        XCTAssertEqual(sunny.title, "晴天")
        XCTAssertEqual(sunny.artists, ["周杰伦"])
        XCTAssertEqual(sunny.album, "叶惠美")
        XCTAssertEqual(sunny.duration, 269, accuracy: 0.001)
        XCTAssertEqual(sunny.coverURL, "https://p/1.jpg")

        let old = page.songs[1]
        XCTAssertEqual(old.artists, ["A", "B"], "artists 数组逐项保留")
        XCTAssertEqual(old.album, "")
        XCTAssertEqual(old.duration, 200, accuracy: 0.001)
        XCTAssertEqual(old.coverURL, "https://p2.music.126.net/x.jpg")

        XCTAssertEqual(page.songs[2].artists, [], "缺 artists → 空数组")
    }

    // MARK: - 网易歌单详情

    func testResultWrapperAccepted() throws {
        let detail = try success(NeteaseDiscoverParser.parsePlaylistDetail(
            try fixture("netease_detail_result"), requestedID: "result-1"))
        XCTAssertEqual(detail.songs.count, 1)
        XCTAssertEqual(detail.songs[0].id.raw, "3001")
        XCTAssertEqual(detail.songs[0].title, "Result 歌")
        XCTAssertEqual(detail.songs[0].duration, 180, accuracy: 0.001)
        XCTAssertEqual(detail.name, "结果包装")
        XCTAssertEqual(detail.creator, "")
        XCTAssertEqual(detail.playCount, 0)
        XCTAssertEqual(detail.id, "result-1", "响应无 playlist.id → 回退 requestedID")
        XCTAssertEqual(detail.totalSongCount, 1)
    }

    func testPlaylistDetailMapsFieldsAndDropsInvalidRow() throws {
        let detail = try success(NeteaseDiscoverParser.parsePlaylistDetail(
            try fixture("netease_playlist_detail"), requestedID: "3778678"))
        XCTAssertEqual(detail.songs.map(\.id.raw), ["3460493895", "123"], "id=0 行被丢")
        XCTAssertEqual(detail.totalSongCount, 3, "trackCount=3 大于已载入 2，不缩成 2")
        XCTAssertEqual(detail.id, "3778678")
        XCTAssertEqual(detail.name, "热歌榜")
        XCTAssertEqual(detail.coverURL, "https://p1.music.126.net/x.jpg")
        XCTAssertEqual(detail.creator, "网易云音乐")
        XCTAssertEqual(detail.playCount, 0)

        let winter = detail.songs[0]
        XCTAssertEqual(winter.title, "冬天又来临")
        XCTAssertEqual(winter.artists, ["罗言"])
        XCTAssertEqual(winter.album, "冬天又来临")
        XCTAssertEqual(winter.duration, 169.384, accuracy: 0.001)
        XCTAssertEqual(winter.coverURL, "https://p3.music.126.net/x.jpg")

        let old = detail.songs[1]
        XCTAssertEqual(old.title, "老歌")
        XCTAssertEqual(old.artists, ["A", "B"])
        XCTAssertEqual(old.album, "")
        XCTAssertEqual(old.duration, 200, accuracy: 0.001)
        XCTAssertNil(old.coverURL)
    }

    func testDetailEdgesCreatorUserIDTotalPlayCountMixedFields() throws {
        let detail = try success(NeteaseDiscoverParser.parsePlaylistDetail(
            try fixture("netease_detail_edges"), requestedID: "req"))
        XCTAssertEqual(detail.id, "777", "响应 playlist.id 优先")
        XCTAssertEqual(detail.name, "")
        XCTAssertNil(detail.coverURL)
        XCTAssertEqual(detail.creator, "12345", "nickname 缺 → userId Int 转字符串")
        XCTAssertEqual(detail.totalSongCount, 2, "缺 trackCount → 回退已载入数")
        XCTAssertEqual(detail.playCount, 4321)
        XCTAssertEqual(detail.songs.count, 2)
        XCTAssertEqual(detail.songs[0].artists, ["旧字段歌手"])
        XCTAssertEqual(detail.songs[0].album, "旧专辑")
        XCTAssertEqual(detail.songs[0].duration, 200, accuracy: 0.001)
        XCTAssertEqual(detail.songs[0].coverURL, "https://p1.music.126.net/e.jpg")
        XCTAssertEqual(detail.songs[1].artists, ["新字段歌手"])
        XCTAssertEqual(detail.songs[1].album, "新专辑")
        XCTAssertEqual(detail.songs[1].duration, 300, accuracy: 0.001)
    }

    func testDetailCreatorFallbacksAndTotalNotBelowLoaded() throws {
        let tracks = """
        [{"id":"1","name":"A","ar":[{"name":"x"}],"dt":1000},{"id":"2","name":"B","ar":[{"name":"y"}],"dt":2000}]
        """
        func detail(_ creator: String, _ trackCount: String) throws -> PlaylistDetail {
            let text = """
            {"code":200,"playlist":{"id":"9","name":"N","coverImgUrl":"","creator":\(creator),
            "trackCount":\(trackCount),"tracks":\(tracks)}}
            """
            return try success(NeteaseDiscoverParser.parsePlaylistDetail(json(text)))
        }
        XCTAssertEqual(try detail(#"{"nickname":"","userId":"18428485896"}"#, "2").creator,
                       "18428485896", "nickname 空 → userId 字符串")
        XCTAssertEqual(try detail(#"{"nickname":"  ","userId":0}"#, "2").creator, "",
                       "userId=0 不冒充创建者")
        XCTAssertEqual(try detail(#""不是对象""#, "2").creator, "")
        XCTAssertEqual(try detail(#"{"userId":"0"}"#, "2").creator, "")
        XCTAssertEqual(try detail(#"{"nickname":"小明"}"#, "0").totalSongCount, 2,
                       "trackCount=0 且已载入 2 → 总曲数不低于已载入")
        XCTAssertEqual(try detail(#"{"nickname":"小明"}"#, "1").totalSongCount, 2,
                       "trackCount=1 且已载入 2 → 总曲数不低于已载入")
        XCTAssertEqual(try detail(#"{"nickname":"小明"}"#, "5").totalSongCount, 5)
    }

    func testDetailRejectsEmptyMissingNonArrayAndBadCode() throws {
        let empty = AppFailure.unknown("netease-detail-empty")
        assertFailure(NeteaseDiscoverParser.parsePlaylistDetail(json("{}")), empty)
        assertFailure(NeteaseDiscoverParser.parsePlaylistDetail(json(#"{"code":200,"playlist":{}}"#)), empty)
        assertFailure(NeteaseDiscoverParser.parsePlaylistDetail(
            json(#"{"playlist":{"tracks":[]}}"#)), empty)
        assertFailure(NeteaseDiscoverParser.parsePlaylistDetail(
            json(#"{"playlist":{"tracks":"x"}}"#)), empty)
        assertFailure(NeteaseDiscoverParser.parsePlaylistDetail(
            json(#"{"playlist":{"tracks":[123,null]}}"#)), empty)
        assertFailure(NeteaseDiscoverParser.parsePlaylistDetail(
            json(#"{"playlist":{"tracks":[{"id":0,"name":"x"},{"id":"1","name":""}]}}"#)), empty)
        assertFailure(NeteaseDiscoverParser.parsePlaylistDetail(
            json(#"{"playlist":[]}"#)), empty)
        assertFailure(NeteaseDiscoverParser.parsePlaylistDetail(
            try fixture("netease_hot_v3_empty")), empty)
        assertFailure(NeteaseDiscoverParser.parsePlaylistDetail(
            try fixture("netease_detail_code_404")), .unknown("netease-detail-code-404"))
        assertFailure(NeteaseDiscoverParser.parsePlaylistDetail(
            json(#"{"code":500,"playlist":{"tracks":[{"id":"1","name":"x"}]}}"#)),
                      .unknown("netease-detail-code-500"))
        assertFailure(NeteaseDiscoverParser.parsePlaylistDetail(Data([0x00, 0xFF, 0x7B, 0x01])),
                      .decodeFailed)
        assertFailure(NeteaseDiscoverParser.parsePlaylistDetail(json("[]")), .decodeFailed)
        assertFailure(NeteaseDiscoverParser.parsePlaylistDetail(json("{bad")), .decodeFailed)

        // code 字符串 "200" 可收；无 code 可收（旧 v1 形状）
        let stringCode = try success(NeteaseDiscoverParser.parsePlaylistDetail(json(
            #"{"code":"200","playlist":{"tracks":[{"id":"1","name":"x"}]}}"#)))
        XCTAssertEqual(stringCode.songs.count, 1)
        let noCode = try success(NeteaseDiscoverParser.parsePlaylistDetail(json(
            #"{"playlist":{"tracks":[{"id":"1","name":"x"}]}}"#)))
        XCTAssertEqual(noCode.songs.count, 1)
    }

    func testPlaylistLimitCapsAt100AndPreservesOrder() throws {
        let rows = (1...130).map { index in
            #"{"id":"\#(index)","name":"歌\#(index)","ar":[{"name":"歌手"}],"dt":100000}"#
        }.joined(separator: ",")
        let body = json(#"{"code":200,"playlist":{"name":"大歌单","tracks":[\#(rows)]}}"#)
        let full = try success(NeteaseDiscoverParser.parsePlaylistDetail(body, requestedID: "3778678"))
        XCTAssertEqual(full.songs.count, 100)
        XCTAssertEqual(full.songs.map(\.id.raw), (1...100).map(String.init), "前 100 首原序")
        XCTAssertEqual(full.totalSongCount, 100, "缺 trackCount → 回退已载入 100")
        XCTAssertEqual(try success(NeteaseDiscoverParser.parsePlaylistDetail(body, limit: 2)).songs.count, 2)
        XCTAssertEqual(try success(NeteaseDiscoverParser.parsePlaylistDetail(body, limit: 1)).songs.count, 1)
        XCTAssertEqual(try success(NeteaseDiscoverParser.parsePlaylistDetail(body, limit: 500)).songs.count, 100)
        XCTAssertEqual(try success(NeteaseDiscoverParser.parsePlaylistDetail(body, limit: 0)).songs.count, 1,
                       "limit 夹到 1…100")
    }

    // MARK: - 网易歌单列表

    func testPlaylistListParsesFieldsAndNoFabrication() throws {
        let page = try success(NeteaseDiscoverParser.parsePlaylistList(try fixture("netease_playlists")))
        XCTAssertEqual(page.items.map(\.id), ["18428485896", "3575766446", "9001", "9002", "9005"])
        XCTAssertEqual(page.total, 5, "无服务端 total → total = items.count")
        XCTAssertEqual(page.items[0].name, "日语歌单")
        XCTAssertEqual(page.items[0].coverURL, "https://c/2.jpg")
        XCTAssertEqual(page.items[0].songCount, 68)
        XCTAssertEqual(page.items[1].name, "欧美emo独享｜破碎感深夜伤感旋律")
        XCTAssertEqual(page.items[1].songCount, 41)
        XCTAssertNil(page.items[2].coverURL)
        XCTAssertEqual(page.items[2].songCount, 0, "trackCount 0 → 0 哨兵（UI 显示「网易歌单」）")
        XCTAssertNil(page.items[3].coverURL)
        XCTAssertEqual(page.items[3].songCount, 0)
        XCTAssertEqual(page.items[4].songCount, 120, "字符串首数可收")
        XCTAssertTrue(page.items.allSatisfy { $0.creator.isEmpty && $0.playCount == 0 },
                      "creator/playCount 字段不存在 → 不伪造（哨兵空/0）")
    }

    func testPlaylistListLimitCapsAt100AndRejectsBadPayloads() throws {
        let payload: [String: Any] = [
            "code": 200,
            "total": 150,
            "playlists": (1...120).map { index in
                ["id": index, "name": "歌单\(index)", "trackCount": 10] as [String: Any]
            },
        ]
        let body = try JSONSerialization.data(withJSONObject: payload)
        let full = try success(NeteaseDiscoverParser.parsePlaylistList(body))
        XCTAssertEqual(full.items.count, 100)
        XCTAssertEqual(full.total, 150)
        XCTAssertEqual(try success(NeteaseDiscoverParser.parsePlaylistList(body, limit: 99)).items.count, 99)
        XCTAssertEqual(try success(NeteaseDiscoverParser.parsePlaylistList(body, limit: 101)).items.count, 100)
        XCTAssertEqual(try success(NeteaseDiscoverParser.parsePlaylistList(body)).total, 150)
        XCTAssertEqual(try success(NeteaseDiscoverParser.parsePlaylistList(body, limit: 99)).total, 150)
        XCTAssertEqual(try success(NeteaseDiscoverParser.parsePlaylistList(body, limit: 2)).items.count, 2)
        XCTAssertEqual(try success(NeteaseDiscoverParser.parsePlaylistList(body, limit: 0)).items.count, 1)

        let empty = AppFailure.unknown("netease-playlists-empty")
        assertFailure(NeteaseDiscoverParser.parsePlaylistList(
            json(#"{"code":200,"playlists":[]}"#)), empty)
        assertFailure(NeteaseDiscoverParser.parsePlaylistList(
            json(#"{"code":200}"#)), empty)
        assertFailure(NeteaseDiscoverParser.parsePlaylistList(
            json(#"{"playlists":"x"}"#)), empty)
        assertFailure(NeteaseDiscoverParser.parsePlaylistList(
            json(#"{"playlists":[{"id":0,"name":"x"},{"id":1,"name":""}]}"#)), empty)
        assertFailure(NeteaseDiscoverParser.parsePlaylistList(
            json(#"{"code":500,"playlists":[{"id":1,"name":"x"}]}"#)),
                      .unknown("netease-playlists-code-500"))
        assertFailure(NeteaseDiscoverParser.parsePlaylistList(Data([0x00, 0xFF])), .decodeFailed)
        assertFailure(NeteaseDiscoverParser.parsePlaylistList(json("[]")), .decodeFailed)
        let noCode = try success(NeteaseDiscoverParser.parsePlaylistList(
            json(#"{"playlists":[{"id":1,"name":"x"}]}"#)))
        XCTAssertEqual(noCode.items.count, 1)
    }

    // MARK: - 端点 URL

    func testNeteaseEndpointURLs() throws {
        func components(_ url: URL?) -> URLComponents? {
            guard let url else { return nil }
            return URLComponents(url: url, resolvingAgainstBaseURL: false)
        }
        func query(_ url: URL?) -> [String: String] {
            var out: [String: String] = [:]
            for item in components(url)?.queryItems ?? [] { out[item.name] = item.value }
            return out
        }

        let v3 = try XCTUnwrap(DiscoverEndpoints.neteasePlaylistDetail(id: "3778678"))
        let c3 = try XCTUnwrap(components(v3))
        XCTAssertEqual(c3.scheme, "https")
        XCTAssertEqual(c3.host, "music.163.com")
        XCTAssertEqual(c3.path, "/api/v3/playlist/detail")
        XCTAssertEqual(query(v3)["id"], "3778678")
        XCTAssertEqual(query(v3)["n"], "100")
        XCTAssertEqual(query(DiscoverEndpoints.neteasePlaylistDetail(id: "1", limit: 500))["n"], "100")
        XCTAssertEqual(query(DiscoverEndpoints.neteasePlaylistDetail(id: "1", limit: 0))["n"], "1")

        let v1 = try XCTUnwrap(DiscoverEndpoints.neteasePlaylistDetailLegacy(id: "3778678"))
        let c1 = try XCTUnwrap(components(v1))
        XCTAssertEqual(c1.path, "/api/playlist/detail")
        XCTAssertEqual(query(v1)["id"], "3778678")
        XCTAssertNil(query(v1)["n"], "v1 不带 n")

        let list = try XCTUnwrap(DiscoverEndpoints.neteasePlaylistList())
        let cl = try XCTUnwrap(components(list))
        XCTAssertEqual(cl.path, "/api/playlist/list")
        XCTAssertEqual(query(list)["cat"], "全部")
        XCTAssertEqual(query(list)["limit"], "100")
        XCTAssertEqual(query(list)["offset"], "0")
        XCTAssertTrue(list.absoluteString.contains("cat=%E5%85%A8%E9%83%A8"),
                      "cat=全部 必须按 %E5%85%A8%E9%83%A8 编码")
        XCTAssertEqual(query(DiscoverEndpoints.neteasePlaylistList(limit: 150))["limit"], "100")
        XCTAssertEqual(query(DiscoverEndpoints.neteasePlaylistList(limit: 0))["limit"], "1")
        XCTAssertEqual(query(DiscoverEndpoints.neteasePlaylistList(offset: 3))["offset"], "3")

        let artistSearch = try XCTUnwrap(DiscoverEndpoints.kuwoArtistSearch(keyword: "周杰伦"))
        let ca = try XCTUnwrap(components(artistSearch))
        XCTAssertEqual(ca.host, "search.kuwo.cn")
        XCTAssertEqual(ca.path, "/r.s")
        XCTAssertEqual(query(artistSearch)["ft"], "artist")
        XCTAssertEqual(query(artistSearch)["all"], "周杰伦")
        XCTAssertEqual(query(artistSearch)["rn"], "24")

        let home = try XCTUnwrap(DiscoverEndpoints.neteaseHomepage())
        let ch = try XCTUnwrap(components(home))
        XCTAssertEqual(ch.path, "/api/homepage/block/page")
        XCTAssertEqual(query(home)["refresh"], "false")
        XCTAssertEqual(query(home)["cursor"], "")
        XCTAssertEqual(query(home)["pageType"], "0")
        XCTAssertEqual(home.absoluteString,
                       "https://music.163.com/api/homepage/block/page?refresh=false&cursor=&pageType=0")
    }

    // MARK: - v3→v1 回退（NeteaseDetailFallback）

    func testV3UsableSkipsV1AndPartialV3DoesNotFallback() async {
        let calls = NeteaseCallCounter()
        let primaryPage = makeDetail(id: "p", songs: 1)
        let fallbackPage = makeDetail(id: "f", songs: 2)
        let result = await NeteaseDetailFallback.load(
            primary: { await calls.inc("primary"); return .success(primaryPage) },
            fallback: { await calls.inc("fallback"); return .success(fallbackPage) },
            isUsable: { !$0.songs.isEmpty })
        XCTAssertEqual(try? result.get().id, "p")
        let fallbackCount = await calls.value("fallback")
        XCTAssertEqual(fallbackCount, 0, "v3 非空即返回，不回退")
        let primaryCount = await calls.value("primary")
        XCTAssertEqual(primaryCount, 1)

        let partial = makeDetail(id: "partial", songs: 50)
        let partialCalls = NeteaseCallCounter()
        let partialResult = await NeteaseDetailFallback.load(
            primary: { await partialCalls.inc("primary"); return .success(partial) },
            fallback: { await partialCalls.inc("fallback"); return .success(fallbackPage) },
            isUsable: { !$0.songs.isEmpty })
        XCTAssertEqual(try? partialResult.get().songs.count, 50, "<100 且非空也不回退")
        let partialFallback = await partialCalls.value("fallback")
        XCTAssertEqual(partialFallback, 0)
        let partialPrimary = await partialCalls.value("primary")
        XCTAssertEqual(partialPrimary, 1)
    }

    func testV3EmptyFallsBackToV1() async throws {
        let v3Empty = try fixture("netease_hot_v3_empty")
        let v1 = try fixture("netease_hot_v1")
        let calls = NeteaseCallCounter()
        let chart = await NeteaseDetailFallback.load(
            primary: {
                await calls.inc("primary")
                return NeteaseDiscoverParser.parseHotChart(v3Empty)
            },
            fallback: {
                await calls.inc("fallback")
                return NeteaseDiscoverParser.parseHotChart(v1)
            },
            isUsable: { !$0.songs.isEmpty })
        XCTAssertEqual(try? chart.get().songs.count, 3, "v3 空 tracks → 回退 v1")
        let v3EmptyCalls = await calls.value("primary")
        let v1Calls = await calls.value("fallback")
        XCTAssertEqual(v3EmptyCalls, 1)
        XCTAssertEqual(v1Calls, 1)

        let detailCalls = NeteaseCallCounter()
        let detail = await NeteaseDetailFallback.load(
            primary: {
                await detailCalls.inc("primary")
                return NeteaseDiscoverParser.parsePlaylistDetail(v3Empty, requestedID: "3778678")
            },
            fallback: {
                await detailCalls.inc("fallback")
                return NeteaseDiscoverParser.parsePlaylistDetail(v1, requestedID: "3778678")
            },
            isUsable: { !$0.songs.isEmpty })
        XCTAssertEqual(try? detail.get().songs.count, 3)
        let detailFallbackCalls = await detailCalls.value("fallback")
        XCTAssertEqual(detailFallbackCalls, 1)
    }

    func testV3CodeErrorAndBadJSONFallBackToV1() async throws {
        let v1 = try fixture("netease_hot_v1")
        let code404 = try fixture("netease_detail_code_404")
        let codeCalls = NeteaseCallCounter()
        let codeResult = await NeteaseDetailFallback.load(
            primary: {
                await codeCalls.inc("primary")
                return NeteaseDiscoverParser.parsePlaylistDetail(code404)
            },
            fallback: {
                await codeCalls.inc("fallback")
                return NeteaseDiscoverParser.parsePlaylistDetail(v1)
            },
            isUsable: { !$0.songs.isEmpty })
        XCTAssertEqual(try? codeResult.get().songs.count, 3, "v3 code=404 → 回退 v1")
        let codeFallback = await codeCalls.value("fallback")
        XCTAssertEqual(codeFallback, 1)

        let badCalls = NeteaseCallCounter()
        let badResult = await NeteaseDetailFallback.load(
            primary: {
                await badCalls.inc("primary")
                return NeteaseDiscoverParser.parseHotChart(Data([0x00, 0xFF, 0x7B]))
            },
            fallback: {
                await badCalls.inc("fallback")
                return NeteaseDiscoverParser.parseHotChart(v1)
            },
            isUsable: { !$0.songs.isEmpty })
        XCTAssertEqual(try? badResult.get().songs.count, 3, "v3 坏 JSON → 回退 v1")
        let badFallback = await badCalls.value("fallback")
        XCTAssertEqual(badFallback, 1)
    }

    func testV3HTTPFailureFallsBackToV1() async {
        let calls = NeteaseCallCounter()
        let fallbackPage = makeDetail(id: "v1", songs: 2)
        let result: Result<PlaylistDetail, AppFailure> = await NeteaseDetailFallback.load(
            primary: {
                await calls.inc("primary")
                return .failure(.httpStatus(500))
            },
            fallback: {
                await calls.inc("fallback")
                return .success(fallbackPage)
            },
            isUsable: { !$0.songs.isEmpty })
        XCTAssertEqual(try? result.get().id, "v1")
        let fallbackCalls = await calls.value("fallback")
        XCTAssertEqual(fallbackCalls, 1)
    }

    func testOfflineAndCancelledDoNotTryFallback() async {
        let fallbackPage = makeDetail(id: "v1", songs: 2)
        for failure in [AppFailure.offline, AppFailure.cancelled] {
            let calls = NeteaseCallCounter()
            let result: Result<PlaylistDetail, AppFailure> = await NeteaseDetailFallback.load(
                primary: {
                    await calls.inc("primary")
                    return .failure(failure)
                },
                fallback: {
                    await calls.inc("fallback")
                    return .success(fallbackPage)
                },
                isUsable: { !$0.songs.isEmpty })
            if case .failure(let actual) = result {
                XCTAssertEqual(actual, failure)
            } else {
                XCTFail("应返回 \(failure)")
            }
            let fallbackCalls = await calls.value("fallback")
            XCTAssertEqual(fallbackCalls, 0, "\(failure) 不回退 v1")
        }
    }

    func testBothEmptyOrBadReturnsFailure() async {
        let empty = AppFailure.unknown("netease-detail-empty")
        let emptyPage = makeDetail(id: "empty", songs: 0)
        let bothEmpty: Result<PlaylistDetail, AppFailure> = await NeteaseDetailFallback.load(
            primary: { .success(emptyPage) },
            fallback: { .success(emptyPage) },
            isUsable: { !$0.songs.isEmpty })
        if case .failure(let failure) = bothEmpty {
            XCTAssertEqual(failure, empty)
        } else {
            XCTFail("两版都空应失败")
        }

        let bad: Result<PlaylistDetail, AppFailure> = await NeteaseDetailFallback.load(
            primary: { .failure(.decodeFailed) },
            fallback: { .failure(.decodeFailed) },
            isUsable: { !$0.songs.isEmpty })
        if case .failure(let failure) = bad {
            XCTAssertEqual(failure, .decodeFailed)
        } else {
            XCTFail("两版坏 JSON 应失败")
        }

        let primaryEmpty: Result<PlaylistDetail, AppFailure> = await NeteaseDetailFallback.load(
            primary: { .failure(empty) },
            fallback: { .failure(.decodeFailed) },
            isUsable: { !$0.songs.isEmpty })
        if case .failure(let failure) = primaryEmpty {
            XCTAssertEqual(failure, empty, "v3 空 + v1 坏 → 保留主腿空失败")
        } else {
            XCTFail("应失败")
        }
    }

    func testBothFailPrefersInformativeFailure() async {
        func outcome(primary: AppFailure, fallback: AppFailure) async -> AppFailure? {
            let result: Result<PlaylistDetail, AppFailure> = await NeteaseDetailFallback.load(
                primary: { .failure(primary) },
                fallback: { .failure(fallback) },
                isUsable: { !$0.songs.isEmpty })
            if case .failure(let failure) = result { return failure }
            return nil
        }
        let empty = AppFailure.unknown("netease-detail-empty")
        let value1 = await outcome(primary: .decodeFailed, fallback: .httpStatus(503))
        XCTAssertEqual(value1, .httpStatus(503), "主腿软失败 + 兜底硬失败 → 取硬失败")
        let value2 = await outcome(primary: .httpStatus(500), fallback: .decodeFailed)
        XCTAssertEqual(value2, .httpStatus(500), "主腿硬失败优先")
        let value3 = await outcome(primary: empty, fallback: .httpStatus(500))
        XCTAssertEqual(value3, .httpStatus(500))
        let value4 = await outcome(primary: .unknown("netease-detail-code-404"), fallback: empty)
        XCTAssertEqual(value4, .unknown("netease-detail-code-404"), "code-404 属硬失败")
        let value5 = await outcome(primary: empty, fallback: empty)
        XCTAssertEqual(value5, empty)
        let value6 = await outcome(primary: .timeout, fallback: .timeout)
        XCTAssertEqual(value6, .timeout)
        let value7 = await outcome(primary: .httpStatus(500), fallback: .offline)
        XCTAssertEqual(value7, .httpStatus(500), "两者都硬 → 主腿")
        let value8 = await outcome(primary: .httpStatus(500), fallback: .cancelled)
        XCTAssertEqual(value8, .cancelled, "兜底被取消 → 取消")
    }

    func testSuccessEmptyPageTreatedAsUnusable() async {
        let calls = NeteaseCallCounter()
        let emptyPage = makeDetail(id: "v3", songs: 0)
        let fallbackPage = makeDetail(id: "v1", songs: 2)
        let result: Result<PlaylistDetail, AppFailure> = await NeteaseDetailFallback.load(
            primary: {
                await calls.inc("primary")
                return .success(emptyPage)
            },
            fallback: {
                await calls.inc("fallback")
                return .success(fallbackPage)
            },
            isUsable: { !$0.songs.isEmpty })
        XCTAssertEqual(try? result.get().id, "v1")
        let fallbackCalls = await calls.value("fallback")
        XCTAssertEqual(fallbackCalls, 1)
    }
}

/// 回退测试用调用计数（actor 保证 @Sendable 闭包并发安全；测试内顺序调用）。
private actor NeteaseCallCounter {
    private var counts: [String: Int] = [:]

    func inc(_ key: String) {
        counts[key, default: 0] += 1
    }

    func value(_ key: String) -> Int {
        counts[key, default: 0]
    }
}
