import XCTest
import JZCore
@testable import JZDomain

/// M8-10 T4/T6：歌手搜索（酷我老档案接口 ABS 解析 + 模糊排序 + 播放页最佳匹配）。
final class ArtistSearchTests: XCTestCase {
    private func artist(_ id: String, _ name: String, alias: String? = nil,
                        songs: Int = 0) -> ArtistSummary {
        ArtistSummary(id: id, name: name, alias: alias, avatarURL: nil,
                      fans: 0, songCount: songs, albumCount: 0)
    }

    func testRankOrdersExactPrefixContainThenSubsequence() {
        let items = [
            artist("1", "周杰伦", alias: "Jay Chou", songs: 1705),
            artist("2", "周杰伦乐队", songs: 10),
            artist("3", "小周杰伦", songs: 3),
            artist("4", "周伦", songs: 2),
            artist("5", "林俊杰", alias: "JJ Lin", songs: 900),
        ]
        XCTAssertEqual(DiscoverArtistSearchRank.rank(items, query: "周杰伦").map(\.id),
                       ["1", "2", "3"])
        XCTAssertEqual(DiscoverArtistSearchRank.rank(items, query: "周伦").map(\.id),
                       ["4", "1", "2", "3"], "精确「周伦」优先，随后是子序列命中的「周杰伦」系列")
        XCTAssertEqual(DiscoverArtistSearchRank.rank(items, query: "jay chou").map(\.id), ["1"])
        XCTAssertEqual(DiscoverArtistSearchRank.rank(items, query: "jj lin").map(\.id), ["5"])
        XCTAssertEqual(DiscoverArtistSearchRank.rank(items, query: "zhoujielun").map(\.id),
                       ["1", "2", "3"], "整段拼音也参与模糊排序")
        XCTAssertEqual(DiscoverArtistSearchRank.rank(items, query: "zjl").map(\.id),
                       ["1", "2", "3"], "拼音首字母（zjlyd/xzjl 包含 zjl）同样命中")
        // 服务端候选里本地规则全不命中时，保留服务端返回（旧 rankProfiles 兜底），不制造空态。
        XCTAssertEqual(DiscoverArtistSearchRank.rank(items, query: "不存在").map(\.id),
                       ["1", "2", "3", "4", "5"])
        XCTAssertTrue(DiscoverArtistSearchRank.rank(items, query: " ").isEmpty)
    }

    func testRankDedupesByNameAndRespectsLimit() {
        let items = [
            artist("1", "周杰伦", songs: 10),
            artist("1", "周杰伦", songs: 10),
            artist("2", "周杰伦", songs: 5),
        ]
        XCTAssertEqual(DiscoverArtistSearchRank.rank(items, query: "周杰伦").map(\.id), ["1"])
        let limited = DiscoverArtistSearchRank.rank([
            artist("1", "A1"), artist("2", "A2"), artist("3", "A3"),
        ], query: "A", limit: 2)
        XCTAssertEqual(limited.map(\.id), ["1", "2"])
    }

    func testBestMatchUsesAliasAndFallsBackToNil() {
        let items = [
            artist("1", "周杰伦", alias: "Jay Chou", songs: 1705),
            artist("2", "周杰倫樂隊", songs: 4),
        ]
        XCTAssertEqual(DiscoverArtistSearchRank.bestMatch(items, for: "周杰伦")?.id, "1")
        XCTAssertEqual(DiscoverArtistSearchRank.bestMatch(items, for: "jay chou")?.id, "1")
        XCTAssertNil(DiscoverArtistSearchRank.bestMatch(items, for: "林俊杰"))
        XCTAssertNil(DiscoverArtistSearchRank.bestMatch(items, for: "  "))
    }

    func testKuwoArtistProfileABSParser() throws {
        let raw = """
        {'ARTISTPIC':'','abslist':[{'AARTIST':'Jay Chou','ALBUMNUM':'45','ARTIST':'周杰伦','ARTISTID':'336','PICPATH':'240/s4s56/58/291211030.jpg','SONGNUM':'1705','ARTISTFANS':'100'},{'AARTIST':'','ALBUMNUM':'0','ARTIST':' 周杰  伦乐队 ','ARTISTID':'999','PICPATH':'','SONGNUM':'10'}]}
        """
        let result = KuwoArtistParser.parseSearchProfiles(Data(raw.utf8))
        guard case .success(let items) = result else {
            XCTFail("ABS 歌手档案应解析成功：\(result)")
            return
        }
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items[0].id, "336")
        XCTAssertEqual(items[0].name, "周杰伦")
        XCTAssertEqual(items[0].alias, "Jay Chou")
        XCTAssertEqual(items[0].fans, 100)
        XCTAssertEqual(items[0].songCount, 1705)
        XCTAssertEqual(items[0].albumCount, 45)
        XCTAssertTrue(items[0].avatarURL?.hasPrefix("https://img1.kuwo.cn/star/starheads/240/") == true)
        XCTAssertEqual(items[1].id, "999")
        XCTAssertNil(items[1].alias)
        XCTAssertNil(items[1].avatarURL)
    }

    func testKuwoArtistProfileParserEmptyAndGarbageDoNotFakeFailure() {
        guard case .success(let empty) = KuwoArtistParser.parseSearchProfiles(
            Data("{'abslist':[]}".utf8)) else {
            XCTFail("服务端 200 空列表应为空结果（交给 UI 空态），不是失败")
            return
        }
        XCTAssertTrue(empty.isEmpty)
        XCTAssertEqual(KuwoArtistParser.parseSearchProfiles(Data([0x00, 0xFF])),
                       .failure(.decodeFailed))
    }
}
