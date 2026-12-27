import XCTest
import Foundation
import JZCore
@testable import JZDomain

final class SearchParsingTests: XCTestCase {
    private func fixture(_ name: String) throws -> Data {
        let url = try XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json",
                                                  subdirectory: "Fixtures/Search"),
                                "缺少夹具 \(name).json")
        return try Data(contentsOf: url)
    }

    func testFixtureSizesMatchManifest() throws {
        let data = try fixture("manifest")
        let root = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let entries = try XCTUnwrap(root["entries"] as? [[String: Any]])
        XCTAssertEqual(entries.count, 4)
        for entry in entries {
            let file = try XCTUnwrap(entry["file"] as? String)
            let expected = try XCTUnwrap(entry["bytes"] as? Int)
            let name = file.replacingOccurrences(of: "_search.json", with: "")
            let body = try fixture(name + "_search")
            XCTAssertEqual(body.count, expected, "夹具 \(file) 字节数变了（被改动过）")
        }
    }

    func testQQParsesAndFields() throws {
        let result = QQSearchParser.parse(try fixture("qq_search"))
        let items = try XCTUnwrap(try? result.get())
        XCTAssertEqual(items.count, 20)
        let first = items[0]
        XCTAssertEqual(first.platform, .qq)
        XCTAssertEqual(first.title, "晴天")
        XCTAssertEqual(first.platformID, "0039MnYb0qxYhV")
        XCTAssertEqual(first.artists, ["周杰伦"])
        XCTAssertEqual(first.album, "叶惠美")
        XCTAssertEqual(first.duration, 269)
        XCTAssertEqual(first.coverURL, "https://y.gtimg.cn/music/photo_new/T002R300x300M000000MkMni19ClKG.jpg")
        XCTAssertEqual(first.platformRank, 0)
        XCTAssertEqual(items[19].platformRank, 19)
    }

    func testNeteaseParsesAndFields() throws {
        let result = NeteaseSearchParser.parse(try fixture("netease_search"))
        let items = try XCTUnwrap(try? result.get())
        XCTAssertEqual(items.count, 20)
        let first = items[0]
        XCTAssertEqual(first.platform, .netease)
        XCTAssertEqual(first.title, "晴天 (原唱 周杰伦)")
        XCTAssertEqual(first.platformID, "2668397359")
        XCTAssertEqual(first.artists, ["RyaVocal"])
        XCTAssertEqual(first.album, "晴天")
        XCTAssertEqual(first.duration, 270.738, accuracy: 0.001)
        XCTAssertNil(first.coverURL)
    }

    func testNeteaseRejectsWrongCode() throws {
        let body = Data("{\"code\":400,\"result\":{\"songs\":[]}}".utf8)
        if case .success = NeteaseSearchParser.parse(body) {
            XCTFail("code 不是 200 时必须失败")
        }
    }

    func testKuwoParsesSingleQuotedPayload() throws {
        let result = KuwoSearchParser.parse(try fixture("kuwo_search"))
        let items = try XCTUnwrap(try? result.get())
        XCTAssertEqual(items.count, 20)
        let first = items[0]
        XCTAssertEqual(first.platform, .kuwo)
        XCTAssertEqual(first.title, "晴天 (纯净版) (伴奏)")
        XCTAssertEqual(first.platformID, "201506960")
        XCTAssertEqual(first.artists, ["周杰伦"])
        XCTAssertEqual(first.album, "")
        XCTAssertEqual(first.duration, 314)
    }

    /// T42：酷我搜索响应里的专辑封面字段不得再被丢弃；只收 `web_albumpic_short`（专辑图），
    /// 绝不把 wmvpic（横图/影视截图）或歌手头像当封面。
    func testKuwoParsesAlbumCoverFromWebAlbumpicShort() throws {
        let items = try XCTUnwrap(try? KuwoSearchParser.parse(try fixture("kuwo_search")).get())
        let withCover = items.compactMap(\.coverURL)
        XCTAssertEqual(withCover.count, 9, "真实夹具 20 条里 9 条有 web_albumpic_short")
        XCTAssertTrue(withCover.allSatisfy {
            $0.hasPrefix("https://img2.kuwo.cn/star/albumcover/")
        }, "封面基址必须唯一且走 https：\(withCover)")
        XCTAssertTrue(withCover.allSatisfy { !$0.contains("wmvpic") && !$0.contains("starheads") },
                      "不得用 wmvpic 横图/歌手头像冒充专辑封面")
        XCTAssertEqual(items[8].coverURL,
                       "https://img2.kuwo.cn/star/albumcover/120/s4s57/5/3594322917.jpg",
                       "相对路径原样拼接在 star/albumcover/ 后（不额外加尺寸段）")
        XCTAssertNil(items[0].coverURL, "字段为空 → nil（交给同结果回填/兜底引擎）")
        XCTAssertNil(KuwoSearchParser.albumCoverURL("  /  "), "空/斜杠路径 → nil")
        XCTAssertNil(KuwoSearchParser.albumCoverURL(nil))
    }

    func testKuwoEmptyDataFails() {
        if case .success = KuwoSearchParser.parse(Data()) {
            XCTFail("空数据必须失败")
        }
    }

    func testKugouParsesAndUpgradesCoverScheme() throws {
        let result = KugouSearchParser.parse(try fixture("kugou_search"))
        let items = try XCTUnwrap(try? result.get())
        XCTAssertEqual(items.count, 20)
        let first = items[0]
        XCTAssertEqual(first.platform, .kugou)
        XCTAssertEqual(first.title, "晴天")
        XCTAssertEqual(first.platformID, "b3a52a7a958bf0aed0ebfba2e9a818b7")
        XCTAssertEqual(first.artists, ["周杰伦"])
        XCTAssertEqual(first.album, "叶惠美")
        XCTAssertEqual(first.duration, 269)
        let cover = try XCTUnwrap(first.coverURL)
        XCTAssertTrue(cover.hasPrefix("https:" + "//"), "封面必须升级成 https：\(cover)")
        XCTAssertFalse(cover.contains("{size}"), "占位符必须被替换")
    }

    func testKugouRejectsBadStatus() {
        if case .success = KugouSearchParser.parse(Data("{\"status\":0}".utf8)) {
            XCTFail("status 不是 1 时必须失败")
        }
    }

    func testAllParsersRejectGarbage() {
        let garbage = Data([0x00, 0xFF, 0x7B, 0x7B, 0x01])
        let parsers: [(Data) -> Result<[SearchCandidate], AppFailure>] = [
            QQSearchParser.parse, NeteaseSearchParser.parse,
            KuwoSearchParser.parse, KugouSearchParser.parse,
        ]
        for (index, parse) in parsers.enumerated() {
            if case .success = parse(garbage) {
                XCTFail("第 \(index) 个解析器必须拒绝随机字节")
            }
        }
    }

    func testParsersRejectEmptyObject() {
        let parsers: [(Data) -> Result<[SearchCandidate], AppFailure>] = [
            QQSearchParser.parse, NeteaseSearchParser.parse,
            KuwoSearchParser.parse, KugouSearchParser.parse,
        ]
        for (index, parse) in parsers.enumerated() {
            if case .success = parse(Data("{}".utf8)) {
                XCTFail("第 \(index) 个解析器必须拒绝空对象")
            }
        }
    }

    func testParsedTrackCarriesVersionClass() throws {
        let items = try XCTUnwrap(try? KuwoSearchParser.parse(try fixture("kuwo_search")).get())
        XCTAssertEqual(items[0].displayedTrack.versionClass, .instrumental)
        let qq = try XCTUnwrap(try? QQSearchParser.parse(try fixture("qq_search")).get())
        XCTAssertEqual(qq[0].displayedTrack.versionClass, .studio)
    }

    // MARK: - 源歌手字段统一清洗（T29）

    func testKuwoSearchCleansDoubleSlashArtistField() throws {
        let body = Data("""
        {'abslist':[{'SONGNAME':'歌','MUSICRID':'MUSIC_1','ARTIST':'A//B','ALBUM':'','DURATION':'100'}]}
        """.utf8)
        let items = try XCTUnwrap(try? KuwoSearchParser.parse(body).get())
        XCTAssertEqual(items[0].artists, ["A", "B"])
        XCTAssertEqual(items[0].displayedTrack.artistLine, "A/B")
        XCTAssertFalse(items[0].displayedTrack.artistLine.contains("//"))
    }

    func testKuwoSearchRealFixtureCleansNestedEscapedAmpersandToSlashLine() throws {
        // 真实夹具里的酷我 ARTIST 原串含 4 层反斜杠：`林俊杰\\\\u0026周杰伦`。
        // 旧解码残留 `\` 后显示成 `林俊杰\/周杰伦`（V 形）；必须和其他源一样显示 `/`。
        let items = try XCTUnwrap(try? KuwoSearchParser.parse(try fixture("kuwo_search")).get())
        let item = try XCTUnwrap(items.first { $0.artists.contains("林俊杰") && $0.artists.contains("周杰伦") },
                                 "夹具里应有酷我双歌手样本")
        XCTAssertEqual(item.artists, ["林俊杰", "周杰伦"])
        XCTAssertEqual(item.displayedTrack.artistLine, "林俊杰/周杰伦")
        XCTAssertFalse(item.displayedTrack.artistLine.contains("\\"))
        XCTAssertFalse(item.displayedTrack.artistLine.contains("∨"))
    }

    func testKugouSearchCleansDoubleSlashAndKeepsAmpersandSplittingForJoinedField() throws {
        let body = Data("""
        {"status":1,"data":{"info":[{"songname":"歌","hash":"h1","singername":"A//B & C","album_name":"","duration":100}]}}
        """.utf8)
        let items = try XCTUnwrap(try? KugouSearchParser.parse(body).get())
        XCTAssertEqual(items[0].artists, ["A", "B", "C"])
        XCTAssertFalse(items[0].displayedTrack.artistLine.contains("//"))
    }

    func testNeteaseSearchCleansArrayElementsWithoutSplittingAmpersandNames() throws {
        let body = Data("""
        {"code":200,"result":{"songs":[{"id":1,"name":"歌","artists":[{"name":"A//B"},{"name":"Simon & Garfunkel"},{"name":"//C//"}],"album":{"name":""},"duration":1000}]}}
        """.utf8)
        let items = try XCTUnwrap(try? NeteaseSearchParser.parse(body).get())
        XCTAssertEqual(items[0].artists, ["A", "B", "Simon & Garfunkel", "C"])
        XCTAssertEqual(items[0].displayedTrack.artistLine, "A/B/Simon & Garfunkel/C")
        XCTAssertFalse(items[0].displayedTrack.artistLine.contains("//"))
    }

    func testQQSearchCleansArrayElementsWithoutSplittingAmpersandNames() throws {
        let body = Data("""
        {"code":0,"data":{"song":{"list":[{"songname":"歌","songmid":"m1","singer":[{"name":"A//B"},{"name":"Simon & Garfunkel"}],"albumname":"","albummid":"","interval":100}]}}}
        """.utf8)
        let items = try XCTUnwrap(try? QQSearchParser.parse(body).get())
        XCTAssertEqual(items[0].artists, ["A", "B", "Simon & Garfunkel"])
        XCTAssertEqual(items[0].displayedTrack.artistLine, "A/B/Simon & Garfunkel")
        XCTAssertFalse(items[0].displayedTrack.artistLine.contains("//"))
    }
}
