import XCTest
import Foundation
import JZCore
@testable import JZDomain

/// 歌单导入四家纯解析夹具（QQ / 网易 / 酷狗；酷我复用 `KuwoPlaylistParser` 既有用例 + 引擎页循环）。
final class PlaylistImportParserTests: XCTestCase {
    private func data(_ object: Any) -> Data {
        do {
            return try JSONSerialization.data(withJSONObject: object)
        } catch {
            XCTFail("fixture JSON 编码失败：\(error)")
            return Data()
        }
    }

    private func failure<T>(_ result: Result<T, AppFailure>) -> AppFailure? {
        if case .failure(let failure) = result { return failure }
        return nil
    }

    private func failureCode<T>(_ result: Result<T, AppFailure>) -> String? {
        if case .failure(.unknown(let code)) = result { return code }
        return nil
    }

    // MARK: - QQ

    private func qqJSON(songCount: Int = 4, reported: Int? = nil, code: Int = 0) -> Data {
        var songs: [[String: Any]] = [
            [
                "mid": "003f8Gqc32Unpb", "name": "呼吸决定", "interval": 251,
                "singer": [["name": "姚晓棠"], ["name": "张星特"]],
                "album": ["name": "天赐的声音第七季 第10期", "mid": "003ivCBx1uljWi"],
            ],
            ["mid": "", "name": "没有 mid 的歌"],
            ["mid": "001qqq", "name": "", "singer": [], "album": [:]],
            [
                "mid": "003f8Gqc32Unpb", "name": "重复 mid 的歌", "interval": 10,
                "singer": [], "album": [:],
            ],
            [
                "mid": "mid-2", "name": "第二首 &amp; 测试", "interval": 200,
                "singer": [["name": "周杰伦"]],
                "album": ["name": "叶惠美", "mid": ""],
            ],
        ]
        if songCount > songs.count {
            for index in songs.count..<songCount {
                songs.append([
                    "mid": "mid-\(index)", "name": "歌\(index)", "interval": 180,
                    "singer": [["name": "歌手\(index)"]],
                    "album": ["name": "专辑", "mid": "alb-\(index)"],
                ])
            }
        }
        let json: [String: Any] = [
            "code": code,
            "cdlist": [[
                "dissname": "2001-2010",
                "nickname": "Roma",
                "logo": "http://y.gtimg.cn/music/photo_new/T002R300x300M000003ivCBx1uljWi.jpg?n=1",
                "songnum": reported ?? songCount,
                "songlist": songs,
            ]],
        ]
        return data(json)
    }

    func testQQParsesAndDropsInvalidRows() {
        let result = QQPlaylistParser.parse(qqJSON(), sourceID: "8887675900")
        guard case .success(let draft) = result else { return XCTFail("QQ 解析失败：\(result)") }
        XCTAssertEqual(draft.platform, .qq)
        XCTAssertEqual(draft.sourceID, "8887675900")
        XCTAssertEqual(draft.name, "2001-2010")
        XCTAssertEqual(draft.creator, "Roma")
        XCTAssertEqual(draft.coverURL, "https://y.gtimg.cn/music/photo_new/T002R300x300M000003ivCBx1uljWi.jpg?n=1")
        XCTAssertEqual(draft.reportedTotal, 4)
        XCTAssertEqual(draft.songs.count, 2, "缺 mid/空歌名/重复 mid 丢弃")
        XCTAssertEqual(draft.songs[0].platform, "qq")
        XCTAssertEqual(draft.songs[0].platformID, "003f8Gqc32Unpb")
        XCTAssertEqual(draft.songs[0].name, "呼吸决定")
        XCTAssertEqual(draft.songs[0].singer, "姚晓棠/张星特")
        XCTAssertEqual(draft.songs[0].album, "天赐的声音第七季 第10期")
        XCTAssertEqual(draft.songs[0].duration, 251)
        XCTAssertEqual(draft.songs[0].picURL,
                       "https://y.gtimg.cn/music/photo_new/T002R300x300M000003ivCBx1uljWi.jpg")
        XCTAssertEqual(draft.songs[1].name, "第二首 & 测试")
        XCTAssertNil(draft.songs[1].picURL, "无 album mid 不造假封面")
        XCTAssertFalse(draft.truncated)
    }

    func testQQ102SongsAndMissingFieldsAreNotTruncated() {
        let songs: [[String: Any]] = (0..<102).map { index in
            [
                "mid": "mid-\(index)", "name": "歌\(index)", "interval": 180,
                "singer": [["name": "歌手\(index)"]],
                "album": ["name": "专辑", "mid": "alb-\(index)"],
            ]
        }
        let json: [String: Any] = [
            "code": 0,
            "cdlist": [[
                "dissname": "2001-2010", "nickname": "Roma", "songnum": 102, "songlist": songs,
            ]],
        ]
        let result = QQPlaylistParser.parse(data(json), sourceID: "42")
        guard case .success(let draft) = result else { return XCTFail("QQ 102 解析失败") }
        XCTAssertEqual(draft.songs.count, 102)
        XCTAssertEqual(draft.reportedTotal, 102)
        XCTAssertFalse(draft.truncated)
    }

    func testQQCodeAndEmptyFailures() {
        XCTAssertEqual(failureCode(QQPlaylistParser.parse(qqJSON(code: 1), sourceID: "1")),
                       ImportFailureCode.unavailable)
        let empty = data(["code": 0, "cdlist": [["dissname": "空", "songlist": []]]])
        XCTAssertEqual(failureCode(QQPlaylistParser.parse(empty, sourceID: "1")),
                       ImportFailureCode.empty)
    }

    // MARK: - 网易

    private func neteaseTrack(_ id: Int, _ title: String) -> [String: Any] {
        ["id": id, "name": title, "dt": 200000,
         "ar": [["name": "歌手\(id)"]],
         "al": ["name": "专辑", "picUrl": "http://p1.music.126.net/\(id).jpg"]]
    }

    private func neteaseDetailJSON() -> Data {
        let json: [String: Any] = [
            "code": 200,
            "playlist": [
                "id": 7547299268,
                "name": "我喜欢的音乐",
                "coverImgUrl": "http://p1.music.126.net/cover.jpg",
                "trackCount": 4,
                "playCount": 4321,
                "creator": ["nickname": "顺斌"],
                "tracks": [
                    [
                        "id": 1, "name": "第一首", "dt": 269000,
                        "ar": [["name": "周杰伦"], ["name": "方文山"]],
                        "al": ["name": "叶惠美", "picUrl": "http://p1.music.126.net/a.jpg"],
                    ],
                    [
                        "id": 2, "name": "第二首", "duration": 200500,
                        "artists": [["name": "歌手乙"]],
                        "album": ["name": "专辑乙", "picUrl": "https://p1.music.126.net/b.jpg"],
                    ],
                    ["id": 0, "name": "id 0 丢弃"],
                    ["id": 9, "name": ""],
                ],
                "trackIds": [["id": 1], ["id": 2], ["id": 3], ["id": 4]],
            ],
        ]
        return data(json)
    }

    func testNeteaseDetailPreservesTrackIDsAndTruncatedTracks() {
        let result = NeteasePlaylistParser.parseDetail(neteaseDetailJSON(), requestedID: "7547299268")
        guard case .success(let page) = result else { return XCTFail("网易详情解析失败：\(result)") }
        XCTAssertEqual(page.sourceID, "7547299268")
        XCTAssertEqual(page.name, "我喜欢的音乐")
        XCTAssertEqual(page.creator, "顺斌")
        XCTAssertEqual(page.coverURL, "https://p1.music.126.net/cover.jpg")
        XCTAssertEqual(page.reportedTotal, 4)
        XCTAssertEqual(page.playCount, 4321)
        XCTAssertEqual(page.trackIDs, ["1", "2", "3", "4"])
        XCTAssertEqual(page.trackIDCount, 4)
        XCTAssertEqual(page.songs.map(\.platformID), ["1", "2"], "tracks 只有 2 首（模拟被截断）")
        XCTAssertEqual(page.songs[0].singer, "周杰伦/方文山")
        XCTAssertEqual(page.songs[0].duration, 269)
        XCTAssertEqual(page.songs[0].picURL, "https://p1.music.126.net/a.jpg")
        XCTAssertEqual(page.songs[1].singer, "歌手乙")
        XCTAssertEqual(page.songs[1].album, "专辑乙")
        XCTAssertEqual(page.songs[1].duration, 200.5)
        XCTAssertEqual(page.songs[1].picURL, "https://p1.music.126.net/b.jpg")
    }

    func testNeteaseSongDetailAndMergeByTrackIDs() {
        let songDetail: [String: Any] = [
            "code": 200,
            "songs": [
                [
                    "id": 3, "name": "第三首", "duration": 180000,
                    "artists": [["name": "歌手丙"]],
                    "album": ["name": "专辑丙", "picUrl": "http://p1.music.126.net/c.jpg"],
                ],
                [
                    "id": 4, "name": "第四首", "dt": 210000,
                    "ar": [["name": "歌手丁"]],
                    "al": ["name": "专辑丁", "picUrl": "https://p1.music.126.net/d.jpg"],
                ],
            ],
        ]
        guard case .success(let fetched) = NeteasePlaylistParser.parseSongDetail(data(songDetail)) else {
            return XCTFail("song/detail 解析失败")
        }
        XCTAssertEqual(fetched.map(\.platformID), ["3", "4"])
        guard case .success(let page) = NeteasePlaylistParser.parseDetail(neteaseDetailJSON(),
                                                                         requestedID: "1") else {
            return XCTFail("详情解析失败")
        }
        let merged = NeteasePlaylistParser.merge(page: page, fetched: fetched)
        XCTAssertEqual(merged.map(\.platformID), ["1", "2", "3", "4"], "按 trackIds 顺序合并")
        XCTAssertEqual(merged.map(\.name), ["第一首", "第二首", "第三首", "第四首"])
        XCTAssertEqual(merged[2].picURL, "https://p1.music.126.net/c.jpg")
    }

    func testNeteaseMissingIDIsSkippedAndEmptySongDetailFails() {
        guard case .success(let page) = NeteasePlaylistParser.parseDetail(neteaseDetailJSON(),
                                                                         requestedID: "1") else {
            return XCTFail("详情解析失败")
        }
        let merged = NeteasePlaylistParser.merge(page: page, fetched: [])
        XCTAssertEqual(merged.map(\.platformID), ["1", "2"], "trackIds 里取不到的跳过，不占位")
        XCTAssertEqual(failure(NeteasePlaylistParser.parseSongDetail(data(["code": 200, "songs": []]))),
                       .decodeFailed)
        let codeBad = data(["code": 400, "playlist": ["name": "x", "tracks": []]])
        XCTAssertEqual(failureCode(NeteasePlaylistParser.parseDetail(codeBad, requestedID: "1")),
                       ImportFailureCode.unavailable)
        let empty = data(["code": 200, "playlist": ["name": "空", "tracks": [], "trackIds": []]])
        XCTAssertEqual(failureCode(NeteasePlaylistParser.parseDetail(empty, requestedID: "1")),
                       ImportFailureCode.empty)
    }

    func testNeteaseResultWrapperAndTrackIDOverCap() {
        let json: [String: Any] = [
            "code": 200,
            "result": [
                "id": 5, "name": "result 包装", "coverImgUrl": "",
                "creator": ["nickName": "昵称"],
                "trackCount": 1005,
                "tracks": [],
                "trackIds": (0..<1005).map { ["id": $0 + 1] },
            ],
        ]
        guard case .success(let page) = NeteasePlaylistParser.parseDetail(data(json), requestedID: "5") else {
            return XCTFail("result 包装解析失败")
        }
        XCTAssertEqual(page.name, "result 包装")
        XCTAssertEqual(page.creator, "昵称")
        XCTAssertNil(page.coverURL)
        XCTAssertEqual(page.trackIDCount, 1005)
        XCTAssertEqual(page.trackIDs.count, ImportPolicies.maxSongs)
        XCTAssertEqual(page.trackIDs.last, "1000")
        XCTAssertEqual(page.playCount, 0, "缺 playCount → 0（不伪造）")
    }

    func testNeteaseDetailMissingPlayCountIsZeroAndNegativeClamps() {
        let missing = data(["code": 200, "playlist": [
            "name": "缺播放量", "trackCount": 1, "tracks": [neteaseTrack(1, "歌")],
            "trackIds": [["id": 1]],
        ]])
        guard case .success(let page) = NeteasePlaylistParser.parseDetail(missing, requestedID: "1") else {
            return XCTFail("缺 playCount 解析失败")
        }
        XCTAssertEqual(page.playCount, 0)

        let negative = data(["code": 200, "playlist": [
            "name": "负播放量", "trackCount": 1, "playCount": -5,
            "tracks": [neteaseTrack(1, "歌")], "trackIds": [["id": 1]],
        ]])
        guard case .success(let negativePage) = NeteasePlaylistParser.parseDetail(negative,
                                                                                 requestedID: "1") else {
            return XCTFail("负 playCount 解析失败")
        }
        XCTAssertEqual(negativePage.playCount, 0, "负数播放量钳为 0")
    }

    /// T21：详情只回 10 首、trackIds 有 20 个 → 补歌后按 trackIds 顺序合并 20 首（不丢前 10 也不重复）。
    func testNeteaseDetailTenTracksTwentyTrackIDsMergeIsComplete() {
        let tracks = (1...10).map { neteaseTrack($0, "第\($0)首") }
        let json = data(["code": 200, "playlist": [
            "id": 1001, "name": "截断歌单", "trackCount": 20, "playCount": 66,
            "creator": ["nickname": "用户"], "tracks": tracks,
            "trackIds": (1...20).map { ["id": $0] },
        ]])
        guard case .success(let page) = NeteasePlaylistParser.parseDetail(json, requestedID: "1001") else {
            return XCTFail("详情解析失败")
        }
        XCTAssertEqual(page.songs.count, 10)
        XCTAssertEqual(page.trackIDs.count, 20)
        XCTAssertEqual(page.playCount, 66)
        let fetched = (11...20).map { NeteasePlaylistParser.track(from: neteaseTrack($0, "第\($0)首"))! }
        let merged = NeteasePlaylistParser.merge(page: page, fetched: fetched)
        XCTAssertEqual(merged.count, 20, "10 首详情 + 10 首补歌 → 20 首完整")
        XCTAssertEqual(merged.map(\.platformID), (1...20).map(String.init))
        XCTAssertEqual(merged.map(\.name), (1...20).map { "第\($0)首" })
    }

    // MARK: - 酷狗

    private func kugouSongsJSON() -> Data {
        let json: [String: Any] = [
            "status": 1, "errcode": 0, "error": "",
            "data": [
                "total": 3,
                "info": [
                    [
                        "hash": "HASH1", "filename": "队长 - NUNA", "duration": 222,
                        "trans_param": ["union_cover": "http://x.example/cover.jpg{size}"],
                    ],
                    [
                        "hash": "HASH1", "filename": "重复 hash - 丢弃", "duration": 10,
                    ],
                    [
                        "hash": "HASH2", "filename": "A - B - C", "duration": 200,
                        "trans_param": ["union_cover": "https://x.example/2.jpg{size}"],
                    ],
                    ["hash": "HASH3", "filename": " - 无名", "duration": 10],
                ],
            ],
        ]
        return data(json)
    }

    func testKugouSongsParsingAndFilenameSplit() {
        let result = KugouPlaylistParser.parseSongs(kugouSongsJSON(), specialID: "5988470")
        guard case .success(let page) = result else { return XCTFail("酷狗曲目解析失败：\(result)") }
        XCTAssertEqual(page.total, 3)
        XCTAssertEqual(page.receivedCount, 4)
        XCTAssertEqual(page.songs.map(\.platformID), ["HASH1", "HASH2", "HASH3"])
        XCTAssertEqual(page.songs[0].name, "NUNA")
        XCTAssertEqual(page.songs[0].singer, "队长")
        XCTAssertEqual(page.songs[0].album, "")
        XCTAssertEqual(page.songs[0].duration, 222)
        XCTAssertEqual(page.songs[0].picURL, "https://x.example/cover.jpg400")
        XCTAssertEqual(page.songs[1].name, "B - C")
        XCTAssertEqual(page.songs[1].singer, "A")
        XCTAssertEqual(page.songs[2].name, "无名")
        XCTAssertEqual(page.songs[2].singer, "")
    }

    func testKugouInfoAndStatusFailure() {
        let info = data(["status": 1, "data": [
            "specialname": "2026 伤感", "nickname": "某用户",
            "imgurl": "http://x.example/info.jpg{size}",
        ]])
        guard case .success(let parsed) = KugouPlaylistParser.parseInfo(info) else {
            return XCTFail("info 解析失败")
        }
        XCTAssertEqual(parsed.name, "2026 伤感")
        XCTAssertEqual(parsed.creator, "某用户")
        XCTAssertEqual(parsed.coverURL, "https://x.example/info.jpg400")
        let bad = data(["status": 0, "data": ["info": []]])
        XCTAssertEqual(failureCode(KugouPlaylistParser.parseSongs(bad, specialID: "1")),
                       ImportFailureCode.unavailable)
        XCTAssertEqual(failure(KugouPlaylistParser.parseInfo(data(["data": [:]]))),
                       .decodeFailed)
    }

    func testKugouGcidHTMLExtractsSpecialIDAndDecodesInlineEscapes() {
        // 与 2026-12-21 只读探针事实同形：name 为 \uXXXX，cover 为 \/ 与 {size}。
        let html = #"<!doctype html><html><script>window.__STATE__ = {"specialid":8268942,"name":"2026\u4f24\u611f\u60c5\u6b4c\u5927\u5168","cover":"http:\/\/x.example\/c.jpg{size}"};</script></html>"#
        guard let info = KugouPlaylistParser.parseGcid(html) else { return XCTFail("gcid 解析失败") }
        XCTAssertEqual(info.specialID, "8268942")
        XCTAssertEqual(info.name, "2026伤感情歌大全")
        XCTAssertEqual(info.coverURL, "https://x.example/c.jpg400")
        XCTAssertNil(KugouPlaylistParser.parseGcid("<html>no state</html>"))
        XCTAssertNil(KugouPlaylistParser.parseGcid(#"{"specialid":0}"#))
    }

    // MARK: - 源歌手字段统一清洗（T29）

    func testQQPlaylistCleansArtistArrayElementsWithoutSplittingAmpersand() {
        let json: [String: Any] = [
            "code": 0,
            "cdlist": [[
                "dissname": "测试", "nickname": "u", "songnum": 1,
                "songlist": [[
                    "mid": "m1", "name": "歌", "interval": 100,
                    "singer": [["name": "A//B"], ["name": "Simon & Garfunkel"]],
                    "album": ["name": "", "mid": ""],
                ]],
            ]],
        ]
        guard case .success(let draft) = QQPlaylistParser.parse(data(json), sourceID: "1") else {
            return XCTFail("QQ 解析失败")
        }
        XCTAssertEqual(draft.songs[0].singer, "A/B/Simon & Garfunkel")
        XCTAssertFalse(draft.songs[0].singer.contains("//"))
    }

    func testNeteasePlaylistCleansArtistArrayElementsWithoutSplittingAmpersand() {
        let detail = data([
            "code": 200,
            "playlist": [
                "name": "测试", "trackCount": 1,
                "tracks": [[
                    "id": 1, "name": "歌", "dt": 100000,
                    "ar": [["name": "A//B"], ["name": "Simon & Garfunkel"]],
                    "al": ["name": ""],
                ]],
                "trackIds": [["id": 1]],
            ],
        ])
        guard case .success(let page) = NeteasePlaylistParser.parseDetail(detail, requestedID: "1") else {
            return XCTFail("网易详情解析失败")
        }
        XCTAssertEqual(page.songs[0].singer, "A/B/Simon & Garfunkel")
        XCTAssertFalse(page.songs[0].singer.contains("//"))

        let songDetail = data([
            "code": 200,
            "songs": [[
                "id": 2, "name": "补歌", "duration": 100000,
                "artists": [["name": "//C//"]],
                "album": ["name": ""],
            ]],
        ])
        guard case .success(let fetched) = NeteasePlaylistParser.parseSongDetail(songDetail) else {
            return XCTFail("网易补歌解析失败")
        }
        XCTAssertEqual(fetched[0].singer, "C")
    }

    func testKugouPlaylistCleansJoinedArtistField() {
        let json = data([
            "status": 1,
            "data": [
                "total": 2,
                "info": [
                    ["hash": "H1", "filename": "A//B - 歌一", "duration": 100],
                    ["hash": "H2", "filename": "Simon & Garfunkel - 歌二", "duration": 100],
                ],
            ],
        ])
        guard case .success(let page) = KugouPlaylistParser.parseSongs(json, specialID: "1") else {
            return XCTFail("酷狗解析失败")
        }
        XCTAssertEqual(page.songs[0].singer, "A/B")
        XCTAssertEqual(page.songs[1].singer, "Simon/Garfunkel",
                       "joined 串保留既有 & 分词")
        XCTAssertTrue(page.songs.allSatisfy { !$0.singer.contains("//") })
    }
}
