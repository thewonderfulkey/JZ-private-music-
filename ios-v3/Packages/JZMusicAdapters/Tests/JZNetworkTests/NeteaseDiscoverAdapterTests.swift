import XCTest
import Foundation
import JZCore
import JZDomain
@testable import JZNetwork

private actor NeteaseDiscoverTestTransport: HTTPTransport {
    private var stubs: [String: HTTPResponse] = [:]
    private(set) var requests: [HTTPRequest] = []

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

final class NeteaseDiscoverAdapterTests: XCTestCase {
    private func detailJSON(tracks: [[String: Any]], trackIDs: [Int], trackCount: Int,
                            playCount: Int? = 54321, name: String = "完整歌单",
                            creator: String = "创建者") -> [String: Any] {
        var playlist: [String: Any] = [
            "id": 7547299268,
            "name": name,
            "coverImgUrl": "http://p1.music.126.net/cover.jpg",
            "creator": ["nickname": creator],
            "trackCount": trackCount,
            "tracks": tracks,
            "trackIds": trackIDs.map { ["id": $0] },
        ]
        if let playCount { playlist["playCount"] = playCount }
        return ["code": 200, "playlist": playlist]
    }

    private func track(_ id: Int, _ title: String) -> [String: Any] {
        ["id": id, "name": title, "dt": 200000,
         "ar": [["name": "歌手\(id)"]],
         "al": ["name": "专辑", "picUrl": "http://p1.music.126.net/\(id).jpg"]]
    }

    // MARK: - T21 网易歌单详情全量

    func testNeteaseDiscoverAdapterFetchesFullDetailViaTrackIDsAndPlayCount() async {
        let transport = NeteaseDiscoverTestTransport()
        let id = "7547299268"
        let v6 = PlaylistImportEndpoints.neteaseDetailV6(id: id)!
        await transport.stubJSON(v6.absoluteString, detailJSON(
            tracks: (1...10).map { track($0, "第\($0)首") },
            trackIDs: Array(1...20),
            trackCount: 20,
            name: "二十首完整",
            creator: "用户甲"))
        let missing = Array(11...20)
        let songURL = PlaylistImportEndpoints.neteaseSongDetail(ids: missing.map(String.init))!
        await transport.stubJSON(songURL.absoluteString, [
            "code": 200,
            "songs": missing.map { track($0, "第\($0)首") },
        ])

        let adapter = NeteaseDiscoverAdapter(transport: transport)
        let result = await adapter.neteasePlaylistDetail(
            id: id, limit: DiscoverLimits.neteasePlaylistDetailSongs)
        guard case .success(let detail) = result else {
            return XCTFail("网易详情取数失败：\(result)")
        }
        XCTAssertEqual(detail.id, id)
        XCTAssertEqual(detail.name, "二十首完整")
        XCTAssertEqual(detail.creator, "用户甲")
        XCTAssertEqual(detail.coverURL, "https://p1.music.126.net/cover.jpg")
        XCTAssertEqual(detail.playCount, 54321)
        XCTAssertEqual(detail.songs.count, 20, "10 首 tracks + 10 首 trackIds 补歌 → 20 首完整")
        XCTAssertEqual(detail.songs.map(\.id.raw), (1...20).map(String.init))
        XCTAssertEqual(detail.songs.map(\.title), (1...20).map { "第\($0)首" })
        XCTAssertEqual(detail.totalSongCount, 20)

        let requests = await transport.requests
        XCTAssertEqual(requests.count, 2, "v6 主腿 + 1 批补歌")
        XCTAssertTrue(requests[0].url.absoluteString.contains("/api/v6/playlist/detail"))
        XCTAssertTrue(requests[0].url.absoluteString.contains("n=1000"))
        XCTAssertTrue(requests[1].url.absoluteString.contains("/api/song/detail"))
        XCTAssertTrue(requests[1].url.absoluteString.contains("ids="))
        XCTAssertEqual(requests[1].url, songURL)
        XCTAssertEqual(requests[0].headers["Referer"], "https://music.163.com/")
    }

    func testNeteaseDiscoverAdapterSupplementsMissingTrackIDsInBatchesOf200() async {
        let transport = NeteaseDiscoverTestTransport()
        let id = "3778678"
        let v6 = PlaylistImportEndpoints.neteaseDetailV6(id: id)!
        await transport.stubJSON(v6.absoluteString, detailJSON(
            tracks: [], trackIDs: Array(1...401), trackCount: 401, playCount: 7))
        let batches = [Array(1...200), Array(201...400), [401]]
        for batch in batches {
            let url = PlaylistImportEndpoints.neteaseSongDetail(ids: batch.map(String.init))!
            await transport.stubJSON(url.absoluteString, [
                "code": 200,
                "songs": batch.map { track($0, "第\($0)首") },
            ])
        }

        let adapter = NeteaseDiscoverAdapter(transport: transport)
        let result = await adapter.neteasePlaylistDetail(
            id: id, limit: DiscoverLimits.neteasePlaylistDetailSongs)
        guard case .success(let detail) = result else {
            return XCTFail("批量补歌失败：\(result)")
        }
        XCTAssertEqual(detail.songs.count, 401, "401 个 trackIds 全部补齐")
        XCTAssertEqual(detail.songs.first?.id.raw, "1")
        XCTAssertEqual(detail.songs.last?.id.raw, "401")
        XCTAssertEqual(detail.totalSongCount, 401)
        XCTAssertEqual(detail.playCount, 7)

        let requests = await transport.requests
        XCTAssertEqual(requests.count, 4, "v6 + 3 批（200 + 200 + 1）")
        let expectedURLs = batches.map {
            PlaylistImportEndpoints.neteaseSongDetail(ids: $0.map(String.init))!.absoluteString
        }
        XCTAssertEqual(Array(requests.dropFirst().map(\.url.absoluteString)), expectedURLs,
                       "补歌按 200 一批")
    }

    func testNeteaseDiscoverAdapterBatchFailureFailsWholeDetail() async {
        let transport = NeteaseDiscoverTestTransport()
        let id = "7547299268"
        let v6 = PlaylistImportEndpoints.neteaseDetailV6(id: id)!
        await transport.stubJSON(v6.absoluteString, detailJSON(
            tracks: [], trackIDs: Array(1...201), trackCount: 201))
        let batch1 = PlaylistImportEndpoints.neteaseSongDetail(
            ids: Array(1...200).map(String.init))!
        await transport.stubJSON(batch1.absoluteString, [
            "code": 200,
            "songs": (1...200).map { track($0, "第\($0)首") },
        ])
        let batch2 = PlaylistImportEndpoints.neteaseSongDetail(ids: ["201"])!
        await transport.stubJSON(batch2.absoluteString, status: 500, ["code": 500])

        let adapter = NeteaseDiscoverAdapter(transport: transport)
        let result = await adapter.neteasePlaylistDetail(
            id: id, limit: DiscoverLimits.neteasePlaylistDetailSongs)
        guard case .failure(let failure) = result else {
            return XCTFail("任一批失败应整次失败，实际：\(result)")
        }
        XCTAssertEqual(failure, .httpStatus(500))
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 3, "v6 + 批1 + 批2；失败即停")
    }

    func testNeteaseDiscoverAdapterFallsBackToV3OnSoftFailure() async {
        let transport = NeteaseDiscoverTestTransport()
        let id = "1001"
        let v6 = PlaylistImportEndpoints.neteaseDetailV6(id: id)!
        await transport.stubJSON(v6.absoluteString, ["code": 400])
        let v3 = PlaylistImportEndpoints.neteaseDetailV3(id: id)!
        await transport.stubJSON(v3.absoluteString, detailJSON(
            tracks: (1...2).map { track($0, "回退\($0)") },
            trackIDs: [1, 2], trackCount: 2, name: "v3 回退"))

        let adapter = NeteaseDiscoverAdapter(transport: transport)
        let result = await adapter.neteasePlaylistDetail(
            id: id, limit: DiscoverLimits.neteasePlaylistDetailSongs)
        guard case .success(let detail) = result else {
            return XCTFail("v6 软失败 → v3 回退失败：\(result)")
        }
        XCTAssertEqual(detail.name, "v3 回退")
        XCTAssertEqual(detail.songs.count, 2)
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 2, "v6 软失败 → 只回退一次 v3")
        XCTAssertTrue(requests[0].url.absoluteString.contains("/api/v6/playlist/detail"))
        XCTAssertTrue(requests[1].url.absoluteString.contains("/api/v3/playlist/detail"))
    }

    func testNeteaseDiscoverAdapterRateLimitDoesNotFallback() async {
        let transport = NeteaseDiscoverTestTransport()
        let id = "1002"
        let v6 = PlaylistImportEndpoints.neteaseDetailV6(id: id)!
        await transport.stubJSON(v6.absoluteString, status: 429, ["code": 429])

        let adapter = NeteaseDiscoverAdapter(transport: transport)
        let result = await adapter.neteasePlaylistDetail(
            id: id, limit: DiscoverLimits.neteasePlaylistDetailSongs)
        guard case .failure(.unknown(let code)) = result else {
            return XCTFail("429 应失败并映射限流码，实际：\(result)")
        }
        XCTAssertEqual(code, ImportFailureCode.rateLimited)
        let requests = await transport.requests
        XCTAssertEqual(requests.count, 1, "429 立即停，不换 v3 再打")
    }

    func testNeteaseDiscoverAdapterTotalSongCountUsesReportedTotalWhenLarger() async {
        let transport = NeteaseDiscoverTestTransport()
        let id = "1003"
        let v6 = PlaylistImportEndpoints.neteaseDetailV6(id: id)!
        await transport.stubJSON(v6.absoluteString, detailJSON(
            tracks: (1...10).map { track($0, "第\($0)首") },
            trackIDs: Array(1...20), trackCount: 25, playCount: 66))
        let missing = Array(11...20)
        let songURL = PlaylistImportEndpoints.neteaseSongDetail(ids: missing.map(String.init))!
        await transport.stubJSON(songURL.absoluteString, [
            "code": 200,
            "songs": missing.map { track($0, "第\($0)首") },
        ])

        let adapter = NeteaseDiscoverAdapter(transport: transport)
        let result = await adapter.neteasePlaylistDetail(
            id: id, limit: DiscoverLimits.neteasePlaylistDetailSongs)
        guard case .success(let detail) = result else {
            return XCTFail("详情失败：\(result)")
        }
        XCTAssertEqual(detail.songs.count, 20)
        XCTAssertEqual(detail.totalSongCount, 25,
                       "totalSongCount = max(trackCount, songs.count)（>1000 截断/自报更大时保留 loadedNote）")
        XCTAssertEqual(detail.playCount, 66)
    }
}
