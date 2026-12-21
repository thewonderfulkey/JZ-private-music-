import XCTest
import Foundation
import JZCore
import JZDomain
@testable import JZNetwork

private actor AdapterTestTransport: HTTPTransport {
    private var stubs: [String: HTTPResponse] = [:]
    private(set) var requests: [HTTPRequest] = []

    func stub(_ url: String, status: Int = 200, headers: [String: String] = [:],
              body: Data = Data(), finalURL: URL? = nil) {
        stubs[url] = HTTPResponse(status: status, headers: headers, body: body, finalURL: finalURL)
    }

    func stubJSON(_ url: String, status: Int = 200, _ object: Any) {
        let data: Data
        do { data = try JSONSerialization.data(withJSONObject: object) } catch {
            XCTFail("fixture 编码失败：\(error)")
            data = Data()
        }
        stubs[url] = HTTPResponse(status: status, headers: [:], body: data, finalURL: nil)
    }

    func send(_ request: HTTPRequest, before deadline: Deadline) async throws(AppFailure) -> HTTPResponse {
        requests.append(request)
        guard let response = stubs[request.url.absoluteString] else {
            throw AppFailure.unknown("no-stub:\(request.url.absoluteString)")
        }
        return response
    }
}

private func jsonData(_ object: Any) -> Data {
    do { return try JSONSerialization.data(withJSONObject: object) } catch {
        XCTFail("fixture 编码失败：\(error)")
        return Data()
    }
}

final class PlaylistImportAdaptersTests: XCTestCase {
    private func run(_ adapter: any PlaylistImportAdapting, link: PlaylistLink,
                     before: Duration = .seconds(5)) async
        -> (result: Result<PlaylistImportDraft, AppFailure>, progress: [PlaylistImportProgress]) {
        let deadline = Deadline.after(before)
        let log = ProgressLog()
        let result = await adapter.fetch(link, before: deadline) { progress in
            await log.append(progress)
        }
        return (result, await log.values)
    }

    private func failure<T>(_ result: Result<T, AppFailure>) -> AppFailure? {
        if case .failure(let failure) = result { return failure }
        return nil
    }

    private func code<T>(_ result: Result<T, AppFailure>) -> String? {
        if case .failure(.unknown(let code)) = result { return code }
        return nil
    }

    // MARK: - QQ

    private func qqJSON() -> [String: Any] {
        [
            "code": 0,
            "cdlist": [[
                "dissname": "2001-2010", "nickname": "Roma", "songnum": 2,
                "logo": "http://y.gtimg.cn/logo.jpg",
                "songlist": [
                    ["mid": "m1", "name": "第一首", "interval": 200,
                     "singer": [["name": "歌手"]], "album": ["name": "专辑", "mid": "alb1"]],
                    ["mid": "m2", "name": "第二首", "interval": 180,
                     "singer": [["name": "歌手2"]], "album": ["name": "专辑2", "mid": "alb2"]],
                ],
            ]],
        ]
    }

    func testQQAdapterUsesLegacyEndpointAndReferer() async {
        let transport = AdapterTestTransport()
        let url = PlaylistImportEndpoints.qq(disstid: "888")!
        await transport.stubJSON(url.absoluteString, qqJSON())
        let adapter = QQPlaylistImportAdapter(transport: transport)
        let outcome = await run(adapter, link: PlaylistLink(platform: .qq, sourceID: "888"))
        guard case .success(let draft) = outcome.result else { return XCTFail("QQ 失败：\(outcome.result)") }
        XCTAssertEqual(draft.songs.count, 2)
        XCTAssertEqual(draft.reportedTotal, 2)
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(requests[0].headers["Referer"], "https://y.qq.com/")
        XCTAssertEqual(requests[0].url, url)
        let stages = outcome.progress.map(\.stage)
        XCTAssertTrue(stages.contains(.fetchingTracks))
    }

    func testQQAdapter403And429StopNoRetry() async {
        for status in [403, 429] {
            let transport = AdapterTestTransport()
            let url = PlaylistImportEndpoints.qq(disstid: "888")!
            await transport.stubJSON(url.absoluteString, status: status, ["code": 0])
            let adapter = QQPlaylistImportAdapter(transport: transport)
            let outcome = await run(adapter, link: PlaylistLink(platform: .qq, sourceID: "888"))
            XCTAssertEqual(code(outcome.result), ImportFailureCode.rateLimited)
            let count = await transport.requests.count
            XCTAssertEqual(count, 1, "403/429 不重试")
        }
    }

    // MARK: - 酷我分页

    private func kuwoPage(total: Int, offset: Int, count: Int, name: String = "酷我歌单") -> [String: Any] {
        let songs: [[String: Any]] = (offset..<(offset + count)).map { index in
            ["rid": "\(index + 1)", "name": "歌\(index + 1)", "artist": "歌手",
             "album": "专辑", "duration": 200, "pic": "http://x.example/\(index).jpg"]
        }
        return ["code": 200, "data": [
            "id": "1082685104", "name": name, "userName": "酷我用户",
            "img": "http://x.example/cover.jpg", "total": total, "listencnt": 10,
            "musicList": songs,
        ]]
    }

    func testKuwoAdapterPaginatesUntilTotal() async {
        let transport = AdapterTestTransport()
        let headers = PlaylistImportHTTP.jsonHeaders(referer: "https://www.kuwo.cn/")
        _ = headers
        for page in 0..<3 {
            let offset = page * 100
            let count = page < 2 ? 100 : 50
            let url = DiscoverEndpoints.kuwoPlaylist(pid: "1082685104", pn: page, rn: 100)!
            await transport.stubJSON(url.absoluteString,
                                     kuwoPage(total: 250, offset: offset, count: count))
        }
        let adapter = KuwoPlaylistImportAdapter(transport: transport)
        let outcome = await run(adapter, link: PlaylistLink(platform: .kuwo, sourceID: "1082685104"))
        guard case .success(let draft) = outcome.result else { return XCTFail("酷我失败：\(outcome.result)") }
        XCTAssertEqual(draft.songs.count, 250)
        XCTAssertEqual(draft.songs.first?.platformID, "1")
        XCTAssertEqual(draft.songs.last?.platformID, "250")
        XCTAssertEqual(draft.songs.first?.platform, "kuwo")
        XCTAssertEqual(draft.reportedTotal, 250)
        XCTAssertFalse(draft.truncated)
        XCTAssertEqual(draft.name, "酷我歌单")
        XCTAssertEqual(draft.creator, "酷我用户")
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 3)
        XCTAssertEqual(requests.map { $0.url.query?.contains("pn=") ?? false }, [true, true, true])
        XCTAssertTrue(requests[0].url.absoluteString.contains("pn=0"))
        XCTAssertTrue(requests[0].url.absoluteString.contains("rn=100"))
        XCTAssertEqual(requests[0].headers["Referer"], "https://www.kuwo.cn/")
        let progress = outcome.progress
        XCTAssertEqual(progress.last?.loaded, 250)
        XCTAssertEqual(progress.last?.expected, 250)
    }

    func testKuwoAdapterCapsAt1000AcrossMaxTenPages() async {
        let transport = AdapterTestTransport()
        for page in 0..<10 {
            let url = DiscoverEndpoints.kuwoPlaylist(pid: "big", pn: page, rn: 100)!
            await transport.stubJSON(url.absoluteString,
                                     kuwoPage(total: 1200, offset: page * 100, count: 100))
        }
        let adapter = KuwoPlaylistImportAdapter(transport: transport)
        let outcome = await run(adapter, link: PlaylistLink(platform: .kuwo, sourceID: "big"))
        guard case .success(let draft) = outcome.result else { return XCTFail("酷我截断失败：\(outcome.result)") }
        XCTAssertEqual(draft.songs.count, ImportPolicies.maxSongs)
        XCTAssertTrue(draft.truncated)
        XCTAssertEqual(draft.reportedTotal, 1200)
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 10, "第 10 页后到 1000 上限即停")
    }

    func testKuwoExactly1000IsNotTruncatedAnd1001Is() async {
        for (total, expectTruncated) in [(1000, false), (1001, true)] {
            let transport = AdapterTestTransport()
            for page in 0..<10 {
                let url = DiscoverEndpoints.kuwoPlaylist(pid: "edge\(total)", pn: page, rn: 100)!
                await transport.stubJSON(url.absoluteString,
                                         kuwoPage(total: total, offset: page * 100, count: 100))
            }
            let adapter = KuwoPlaylistImportAdapter(transport: transport)
            let outcome = await run(adapter, link: PlaylistLink(platform: .kuwo, sourceID: "edge\(total)"))
            guard case .success(let draft) = outcome.result else { return XCTFail("酷我 \(total) 失败：\(outcome.result)") }
            XCTAssertEqual(draft.songs.count, ImportPolicies.maxSongs)
            XCTAssertEqual(draft.truncated, expectTruncated,
                           "恰好 1000 首不算截断；>1000 才提示（total=\(total)）")
            let requests = await transport.requests
            XCTAssertEqual(requests.count, 10)
        }
    }

    func testKuwoAdapterPageZeroEmptyAndMidPageFailure() async {
        let emptyTransport = AdapterTestTransport()
        let zeroURL = DiscoverEndpoints.kuwoPlaylist(pid: "empty", pn: 0, rn: 100)!
        await emptyTransport.stubJSON(zeroURL.absoluteString,
                                      ["code": 200, "data": ["name": "空", "total": 0]])
        let emptyAdapter = KuwoPlaylistImportAdapter(transport: emptyTransport)
        let emptyOutcome = await run(emptyAdapter, link: PlaylistLink(platform: .kuwo, sourceID: "empty"))
        XCTAssertEqual(code(emptyOutcome.result), ImportFailureCode.empty)

        let failTransport = AdapterTestTransport()
        let p0 = DiscoverEndpoints.kuwoPlaylist(pid: "fail", pn: 0, rn: 100)!
        await failTransport.stubJSON(p0.absoluteString, kuwoPage(total: 250, offset: 0, count: 100))
        let p1 = DiscoverEndpoints.kuwoPlaylist(pid: "fail", pn: 1, rn: 100)!
        await failTransport.stubJSON(p1.absoluteString, status: 500, ["code": 500])
        let failAdapter = KuwoPlaylistImportAdapter(transport: failTransport)
        let failOutcome = await run(failAdapter, link: PlaylistLink(platform: .kuwo, sourceID: "fail"))
        XCTAssertEqual(failure(failOutcome.result), .httpStatus(500), "中途页失败整次失败，不返回部分")
        let failRequests = await failTransport.requests
        XCTAssertEqual(failRequests.count, 2, "失败即停，不继续后续页")
    }

    // MARK: - 网易 v6/v3 回退 + 补歌

    private func neteaseDetail(tracks: [[String: Any]], trackIDs: [Int], trackCount: Int,
                               name: String = "我喜欢的音乐") -> [String: Any] {
        ["code": 200, "playlist": [
            "id": 7547299268, "name": name, "coverImgUrl": "http://x.example/cover.jpg",
            "creator": ["nickname": "顺斌"], "trackCount": trackCount,
            "tracks": tracks, "trackIds": trackIDs.map { ["id": $0] },
        ]]
    }

    private func neteaseTrack(_ id: Int, _ title: String) -> [String: Any] {
        ["id": id, "name": title, "dt": 200000,
         "ar": [["name": "歌手\(id)"]], "al": ["name": "专辑", "picUrl": "http://x.example/\(id).jpg"]]
    }

    func testNeteaseAdapterSupplementsMissingTrackIDsInBatches() async {
        let transport = AdapterTestTransport()
        let v6 = PlaylistImportEndpoints.neteaseDetailV6(id: "7547299268")!
        await transport.stubJSON(v6.absoluteString, neteaseDetail(
            tracks: [neteaseTrack(1, "第一首"), neteaseTrack(2, "第二首")],
            trackIDs: [1, 2, 3, 4], trackCount: 4))
        let detailURL = PlaylistImportEndpoints.neteaseSongDetail(ids: ["3", "4"])!
        await transport.stubJSON(detailURL.absoluteString, [
            "code": 200,
            "songs": [neteaseTrack(3, "第三首"), neteaseTrack(4, "第四首")],
        ])
        let adapter = NeteasePlaylistImportAdapter(transport: transport)
        let outcome = await run(adapter, link: PlaylistLink(platform: .netease, sourceID: "7547299268"))
        guard case .success(let draft) = outcome.result else { return XCTFail("网易失败：\(outcome.result)") }
        XCTAssertEqual(draft.songs.map(\.platformID), ["1", "2", "3", "4"])
        XCTAssertEqual(draft.songs.map(\.name), ["第一首", "第二首", "第三首", "第四首"])
        XCTAssertEqual(draft.name, "我喜欢的音乐")
        XCTAssertEqual(draft.creator, "顺斌")
        XCTAssertEqual(draft.reportedTotal, 4)
        XCTAssertFalse(draft.truncated)
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 2, "v6 + 1 批补歌")
        XCTAssertEqual(requests[0].headers["Referer"], "https://music.163.com/")
        XCTAssertTrue(requests[1].url.absoluteString.contains("%5B3%2C4%5D"),
                      "ids=[3,4] 需编码")
    }

    func testNeteaseAdapterFallsBackToV3OnSoftFailure() async {
        let transport = AdapterTestTransport()
        let v6 = PlaylistImportEndpoints.neteaseDetailV6(id: "7547299268")!
        await transport.stubJSON(v6.absoluteString, ["code": 400])
        let v3 = PlaylistImportEndpoints.neteaseDetailV3(id: "7547299268")!
        await transport.stubJSON(v3.absoluteString, neteaseDetail(
            tracks: [neteaseTrack(1, "第一首"), neteaseTrack(2, "第二首")],
            trackIDs: [1, 2], trackCount: 2, name: "v3 回退"))
        let adapter = NeteasePlaylistImportAdapter(transport: transport)
        let outcome = await run(adapter, link: PlaylistLink(platform: .netease, sourceID: "7547299268"))
        guard case .success(let draft) = outcome.result else { return XCTFail("v3 回退失败：\(outcome.result)") }
        XCTAssertEqual(draft.name, "v3 回退")
        XCTAssertEqual(draft.songs.map(\.platformID), ["1", "2"])
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 2, "v6 软失败 → 只回退一次 v3")
        XCTAssertTrue(requests[0].url.absoluteString.contains("/api/v6/playlist/detail"))
        XCTAssertTrue(requests[1].url.absoluteString.contains("/api/v3/playlist/detail"))
    }

    func testNeteaseAdapterRateLimitDoesNotFallback() async {
        let transport = AdapterTestTransport()
        let v6 = PlaylistImportEndpoints.neteaseDetailV6(id: "7547299268")!
        await transport.stubJSON(v6.absoluteString, status: 429, ["code": 429])
        let adapter = NeteasePlaylistImportAdapter(transport: transport)
        let outcome = await run(adapter, link: PlaylistLink(platform: .netease, sourceID: "7547299268"))
        XCTAssertEqual(code(outcome.result), ImportFailureCode.rateLimited)
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 1, "429 不换 v3 再打")
    }

    func testNeteaseAdapterBatchFailureFailsWholeImport() async {
        let transport = AdapterTestTransport()
        let v6 = PlaylistImportEndpoints.neteaseDetailV6(id: "7547299268")!
        let ids = Array(1...201)
        await transport.stubJSON(v6.absoluteString, neteaseDetail(
            tracks: [], trackIDs: ids, trackCount: 201))
        let batch1 = Array(1...200).map(String.init)
        let batch2 = ["201"]
        let url1 = PlaylistImportEndpoints.neteaseSongDetail(ids: batch1)!
        await transport.stubJSON(url1.absoluteString, [
            "code": 200, "songs": batch1.map { neteaseTrack(Int($0)!, "歌\($0)") },
        ])
        let url2 = PlaylistImportEndpoints.neteaseSongDetail(ids: batch2)!
        await transport.stubJSON(url2.absoluteString, status: 500, ["code": 500])
        let adapter = NeteasePlaylistImportAdapter(transport: transport)
        let outcome = await run(adapter, link: PlaylistLink(platform: .netease, sourceID: "7547299268"))
        XCTAssertEqual(failure(outcome.result), .httpStatus(500), "任一批失败整次失败")
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 3, "详情 + 批1 + 批2；失败即停")
    }

    // MARK: - 酷狗 gcid 归一 / info 可选 / 分页

    private func kugouSongs(total: Int, offset: Int, count: Int) -> [String: Any] {
        let info: [[String: Any]] = (offset..<(offset + count)).map { index in
            ["hash": "H\(index + 1)", "filename": "歌手 - 歌\(index + 1)", "duration": 200,
             "trans_param": ["union_cover": "http://x.example/\(index).jpg{size}"]]
        }
        return ["status": 1, "errcode": 0, "data": ["total": total, "info": info]]
    }

    func testKugouAdapterResolvesGcidToNumericIDAndInfo() async {
        let transport = AdapterTestTransport()
        let gcid = "gcid_3z9vj1svz2yz0c4"
        let pageURL = PlaylistImportEndpoints.kugouGcidPage(sourceID: gcid)!
        await transport.stub(pageURL.absoluteString, body: Data(
            #"<html>{"specialid":8268942,"name":"2026\u4f24\u611f\u60c5\u6b4c","cover":"http:\/\/x.example\/c.jpg{size}"}</html>"#.utf8))
        let infoURL = PlaylistImportEndpoints.kugouInfo(specialID: "8268942")!
        await transport.stubJSON(infoURL.absoluteString, ["status": 1, "data": [
            "specialname": "info 名字", "nickname": "酷狗用户", "imgurl": "http://x.example/i.jpg",
        ]])
        let songsURL = PlaylistImportEndpoints.kugouSongs(specialID: "8268942", page: 1)!
        await transport.stubJSON(songsURL.absoluteString, kugouSongs(total: 3, offset: 0, count: 3))
        let adapter = KugouPlaylistImportAdapter(transport: transport)
        let outcome = await run(adapter, link: PlaylistLink(platform: .kugou, sourceID: gcid))
        guard case .success(let draft) = outcome.result else { return XCTFail("酷狗失败：\(outcome.result)") }
        XCTAssertEqual(draft.sourceID, "8268942", "gcid 归一数字 specialid")
        XCTAssertEqual(draft.name, "info 名字")
        XCTAssertEqual(draft.creator, "酷狗用户")
        XCTAssertEqual(draft.coverURL, "https://x.example/i.jpg")
        XCTAssertEqual(draft.songs.map(\.platformID), ["H1", "H2", "H3"])
        XCTAssertEqual(draft.reportedTotal, 3)
        XCTAssertFalse(draft.truncated)
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 3, "H5 + info + 第 1 页")
        XCTAssertEqual(requests[0].headers["Referer"], "https://m.kugou.com/")
        XCTAssertTrue(requests[0].headers["Accept"]?.contains("text/html") ?? false)
        XCTAssertTrue(requests[2].url.absoluteString.contains("page=1"))
    }

    func testKugouAdapterInfoFailureIsNonFatalBut429Stops() async {
        // info 500 → 保留 gcid 内联名继续。
        let transport = AdapterTestTransport()
        let gcid = "gcid_x"
        let pageURL = PlaylistImportEndpoints.kugouGcidPage(sourceID: gcid)!
        await transport.stub(pageURL.absoluteString, body: Data(
            #"{"specialid":777,"name":"H5 名字"}"#.utf8))
        let infoURL = PlaylistImportEndpoints.kugouInfo(specialID: "777")!
        await transport.stubJSON(infoURL.absoluteString, status: 500, ["status": 0])
        let songsURL = PlaylistImportEndpoints.kugouSongs(specialID: "777", page: 1)!
        await transport.stubJSON(songsURL.absoluteString, kugouSongs(total: 2, offset: 0, count: 2))
        let adapter = KugouPlaylistImportAdapter(transport: transport)
        let outcome = await run(adapter, link: PlaylistLink(platform: .kugou, sourceID: gcid))
        guard case .success(let draft) = outcome.result else { return XCTFail("info 可选失败：\(outcome.result)") }
        XCTAssertEqual(draft.name, "H5 名字")
        XCTAssertEqual(draft.sourceID, "777")
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 3)

        // info 429 → 立即停，不取曲目。
        let rateTransport = AdapterTestTransport()
        await rateTransport.stub(pageURL.absoluteString, body: Data(#"{"specialid":777}"#.utf8))
        await rateTransport.stubJSON(infoURL.absoluteString, status: 429, ["status": 0])
        let rateAdapter = KugouPlaylistImportAdapter(transport: rateTransport)
        let rateOutcome = await run(rateAdapter, link: PlaylistLink(platform: .kugou, sourceID: gcid))
        XCTAssertEqual(code(rateOutcome.result), ImportFailureCode.rateLimited)
        let rateRequests = await rateTransport.requests
        XCTAssertEqual(rateRequests.count, 2, "H5 + info；429 后不再取歌")
    }

    func testKugouAdapterGcidUnresolvedAndPagination() async {
        let badTransport = AdapterTestTransport()
        let gcid = "gcid_bad"
        let pageURL = PlaylistImportEndpoints.kugouGcidPage(sourceID: gcid)!
        await badTransport.stub(pageURL.absoluteString, body: Data("<html>no state</html>".utf8))
        let badAdapter = KugouPlaylistImportAdapter(transport: badTransport)
        let badOutcome = await run(badAdapter, link: PlaylistLink(platform: .kugou, sourceID: gcid))
        XCTAssertEqual(code(badOutcome.result), ImportFailureCode.gcidUnresolved)
        let badRequests = await badTransport.requests
        XCTAssertEqual(badRequests.count, 1, "gcid 解析失败即停")

        // 数字 ID：110 首（第 1 页 100 + 第 2 页 10）→ 2 页停。
        let transport = AdapterTestTransport()
        let infoURL = PlaylistImportEndpoints.kugouInfo(specialID: "5988470")!
        await transport.stubJSON(infoURL.absoluteString, ["status": 1, "data": [
            "specialname": "酷狗歌单", "nickname": "用户", "imgurl": "http://x.example/c.jpg{size}",
        ]])
        let p1 = PlaylistImportEndpoints.kugouSongs(specialID: "5988470", page: 1)!
        await transport.stubJSON(p1.absoluteString, kugouSongs(total: 110, offset: 0, count: 100))
        let p2 = PlaylistImportEndpoints.kugouSongs(specialID: "5988470", page: 2)!
        await transport.stubJSON(p2.absoluteString, kugouSongs(total: 110, offset: 100, count: 10))
        let adapter = KugouPlaylistImportAdapter(transport: transport)
        let outcome = await run(adapter, link: PlaylistLink(platform: .kugou, sourceID: "5988470"))
        guard case .success(let draft) = outcome.result else { return XCTFail("酷狗分页失败：\(outcome.result)") }
        XCTAssertEqual(draft.songs.count, 110)
        XCTAssertEqual(draft.reportedTotal, 110)
        XCTAssertFalse(draft.truncated)
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 3, "info + 2 页")
        XCTAssertEqual(draft.songs.last?.platformID, "H110")
    }

    func testKugouExactly1000IsNotTruncatedAnd1001Is() async {
        for (total, expectTruncated) in [(1000, false), (1001, true)] {
            let transport = AdapterTestTransport()
            let sid = "edge\(total)"
            let infoURL = PlaylistImportEndpoints.kugouInfo(specialID: sid)!
            await transport.stubJSON(infoURL.absoluteString, ["status": 1, "data": [
                "specialname": "边界歌单", "nickname": "用户", "imgurl": "http://x.example/c.jpg{size}",
            ]])
            for page in 1...10 {
                let url = PlaylistImportEndpoints.kugouSongs(specialID: sid, page: page)!
                await transport.stubJSON(url.absoluteString,
                                         kugouSongs(total: total, offset: (page - 1) * 100, count: 100))
            }
            let adapter = KugouPlaylistImportAdapter(transport: transport)
            let outcome = await run(adapter, link: PlaylistLink(platform: .kugou, sourceID: sid))
            guard case .success(let draft) = outcome.result else { return XCTFail("酷狗 \(total) 失败：\(outcome.result)") }
            XCTAssertEqual(draft.songs.count, ImportPolicies.maxSongs)
            XCTAssertEqual(draft.truncated, expectTruncated,
                           "恰好 1000 首不算截断；>1000 才提示（total=\(total)）")
            let requests = await transport.requests
            XCTAssertEqual(requests.count, 11, "info + 10 页")
        }
    }
}

private actor ProgressLog {
    private(set) var values: [PlaylistImportProgress] = []
    func append(_ progress: PlaylistImportProgress) { values.append(progress) }
}
