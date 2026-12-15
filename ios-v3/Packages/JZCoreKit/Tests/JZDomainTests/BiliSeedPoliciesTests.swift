import XCTest
import Foundation
import JZCore
@testable import JZDomain

/// B 站 seed 纯规则（查询变体 / 候选闸 / 择优 / 缓存 key）—— 一套身份引擎：闸与证据全部走 `IdentityEngine`。
final class BiliSeedPoliciesTests: XCTestCase {
    private func candidate(_ title: String,
                           artists: [String],
                           album: String = "",
                           duration: TimeInterval = 240,
                           platform: MusicPlatform = .kuwo,
                           raw: String = "kw-1",
                           cover: String? = nil) -> DisplayedTrack {
        DisplayedTrack(id: TrackID(platform: platform.rawValue, raw: raw),
                       title: title, artists: artists, album: album,
                       duration: duration, coverURL: cover, platform: platform)
    }

    private func row(_ title: String, artists: [String], album: String = "") -> RecordingRef {
        RecordingRef(title: title, artists: artists, album: album, duration: nil)
    }

    private func pick(_ songs: [DisplayedTrack], row: RecordingRef,
                      queryIndex: Int = 0) -> BiliSeedPolicies.PickResult? {
        BiliSeedPolicies.pickBest(from: songs, row: row, queryIndex: queryIndex)
    }

    // MARK: - 查询变体

    func testQueryVariants() {
        XCTAssertEqual(BiliSeedPolicies.queries(title: "雨爱", artists: ["杨丞琳"]),
                       ["雨爱 杨丞琳", "雨爱"])
        XCTAssertEqual(
            BiliSeedPolicies.queries(title: "雨爱（《海派甜心》片尾曲）", artists: ["杨丞琳"]),
            ["雨爱（《海派甜心》片尾曲） 杨丞琳", "雨爱 杨丞琳",
             "雨爱（《海派甜心》片尾曲）", "雨爱"],
            "顺序：题名+主歌手 → 去括号+主歌手 → 纯题名 → 去括号题名；最多 4 条")
        XCTAssertEqual(BiliSeedPolicies.queries(title: "Call your name", artists: ["澤野弘之", "mpi", "CASG"]),
                       ["Call your name 澤野弘之", "Call your name"],
                       "多人行只取第一主歌手进查询（候选闸再要求歌手 token 交集）")
        XCTAssertEqual(BiliSeedPolicies.queries(title: "要抱抱", artists: ["王蓉"]),
                       ["要抱抱 王蓉", "要抱抱"])
        XCTAssertEqual(BiliSeedPolicies.queries(title: "要抱抱", artists: []),
                       ["要抱抱"], "无歌手 → 纯题名")
        XCTAssertEqual(BiliSeedPolicies.queries(title: "  雨爱  ", artists: [" 杨丞琳 "]),
                       ["雨爱 杨丞琳", "雨爱"], "trim + 去重")
        XCTAssertEqual(BiliSeedPolicies.queries(title: "", artists: ["某"]), [])
        // 全括号题名：剥离后为空 → 不产生空变体
        XCTAssertEqual(BiliSeedPolicies.queries(title: "（纯音乐）", artists: []),
                       ["（纯音乐）"])
        // 最多 4 条
        let many = BiliSeedPolicies.queries(title: "A（B）(C)[D]【E】", artists: ["X"])
        XCTAssertEqual(many.count, 4)
        XCTAssertEqual(many, ["A（B）(C)[D]【E】 X", "A X",
                              "A（B）(C)[D]【E】", "A"])
    }

    func testStrippedTitle() {
        XCTAssertEqual(BiliSeedPolicies.strippedTitle("雨爱（《海派甜心》片尾曲）"), "雨爱")
        XCTAssertEqual(BiliSeedPolicies.strippedTitle("Call your name (Live)"), "Call your name")
        XCTAssertEqual(BiliSeedPolicies.strippedTitle("【翻唱】晴天 [伴奏]"), "晴天")
        XCTAssertEqual(BiliSeedPolicies.strippedTitle("A（B）C"), "A C")
        XCTAssertEqual(BiliSeedPolicies.strippedTitle("夜曲〔特别版〕"), "夜曲")
        XCTAssertEqual(BiliSeedPolicies.strippedTitle("雨爱（Live（现场））"), "雨爱", "嵌套括号")
        XCTAssertEqual(BiliSeedPolicies.strippedTitle("雨爱（未闭合"), "雨爱", "未闭合不崩")
        XCTAssertEqual(BiliSeedPolicies.strippedTitle("（纯音乐）"), "", "全括号题名剥离后为空")
        XCTAssertEqual(BiliSeedPolicies.strippedTitle("  Call   your name  "), "Call your name",
                       "折叠空白 + trim")
        XCTAssertEqual(BiliSeedPolicies.strippedTitle(""), "")
    }

    // MARK: - 缓存 key / 常量

    func testCacheKeyAndLimits() {
        let key = BiliSeedPolicies.cacheKey(musicID: "MA1", title: "雨爱",
                                            singer: "杨丞琳", album: "Rainie & Love")
        XCTAssertEqual(key, "MA1|雨爱|杨丞琳|Rainie & Love")
        XCTAssertNotEqual(key, BiliSeedPolicies.cacheKey(musicID: "MA2", title: "雨爱",
                                                         singer: "杨丞琳", album: "Rainie & Love"))
        XCTAssertNotEqual(key, BiliSeedPolicies.cacheKey(musicID: "MA1", title: "雨爱（新版）",
                                                         singer: "杨丞琳", album: "Rainie & Love"))
        XCTAssertNotEqual(key, BiliSeedPolicies.cacheKey(musicID: "MA1", title: "雨爱",
                                                         singer: "别人", album: "Rainie & Love"))
        XCTAssertNotEqual(key, BiliSeedPolicies.cacheKey(musicID: "MA1", title: "雨爱",
                                                         singer: "杨丞琳", album: "别的专辑"))
        // 只换封面 → key 不变（cover 不参与查询/闸/取流；展示封面永远取行）
        XCTAssertEqual(key, BiliSeedPolicies.cacheKey(musicID: "MA1", title: "雨爱",
                                                      singer: "杨丞琳", album: "Rainie & Love"))
        XCTAssertEqual(DiscoverLimits.biliSeedCacheLimit, 400)
        XCTAssertEqual(BiliSeedPolicies.candidateLimit, 12)
        XCTAssertEqual(BiliSeedPolicies.maxQueries, 4)
    }

    func testScheduleConstants() {
        XCTAssertEqual(BiliChartSchedule.weeklyIntervalDays, 7)
        XCTAssertEqual(BiliChartSchedule.timeZoneIdentifier, "Asia/Shanghai")
        XCTAssertEqual(BiliChartSchedule.weekdayNames.count, 7)
        XCTAssertEqual(BiliChartSchedule.weekdayNames.first, "周日")
        XCTAssertEqual(BiliChartSchedule.weekdayNames.last, "周六")
        XCTAssertEqual(BiliChartSchedule.fallbackGMTOffsetSeconds, 28_800)
    }

    // MARK: - 候选闸：版本 / 歌手 / 歌名 / 专辑

    func testVersionGateRejectsVariants() {
        let rowRef = row("雨爱", artists: ["杨丞琳"], album: "Rainie & Love")
        let original = candidate("雨爱", artists: ["杨丞琳"], album: "Rainie & Love", raw: "kw-orig")
        let variants = [
            candidate("雨爱 (DJ版)", artists: ["杨丞琳"], album: "Rainie & Love", raw: "kw-dj"),
            candidate("雨爱 (Remix)", artists: ["杨丞琳"], album: "Rainie & Love", raw: "kw-rmx"),
            candidate("雨爱 (翻唱)", artists: ["杨丞琳"], album: "Rainie & Love", raw: "kw-cover"),
            candidate("雨爱 (Live)", artists: ["杨丞琳"], album: "Rainie & Love", raw: "kw-live"),
            candidate("雨爱 (伴奏)", artists: ["杨丞琳"], album: "Rainie & Love", raw: "kw-inst"),
            candidate("雨爱 (片段)", artists: ["杨丞琳"], album: "Rainie & Love", raw: "kw-clip"),
        ]
        // 原曲与全部变体同池：只选原曲
        let picked = pick([variants[5], variants[0], original, variants[2], variants[1], variants[3], variants[4]],
                          row: rowRef)
        XCTAssertEqual(picked?.candidate.id.raw, "kw-orig")
        XCTAssertEqual(picked?.isPerfect, true)
        // 只有变体 → 全部被版本闸拒绝
        for variant in variants {
            XCTAssertNil(pick([variant], row: rowRef),
                         "版本闸必须拒绝 \(variant.title)（候选版本类须为行版本类的子集）")
        }
    }

    func testSingerGate() {
        let rowRef = row("要抱抱", artists: ["王蓉"], album: "要抱抱")
        let sameSinger = candidate("要抱抱", artists: ["王蓉"], album: "要抱抱", raw: "kw-same")
        let otherA = candidate("要抱抱", artists: ["别人"], album: "别的专辑", raw: "kw-other")
        let otherBridge = candidate("要抱抱", artists: ["别人"], album: "要抱抱", raw: "kw-bridge")
        XCTAssertEqual(pick([sameSinger], row: rowRef)?.candidate.id.raw, "kw-same")
        XCTAssertNil(pick([otherA], row: rowRef), "不同歌手 + 不同专辑 → 不同曲")
        XCTAssertEqual(pick([otherBridge], row: rowRef)?.candidate.id.raw, "kw-bridge",
                       "标题 key 全等 + 专辑匹配可桥接（IdentityEngine 既有语义，不新增闸）")
        XCTAssertEqual(pick([otherBridge], row: rowRef)?.score.singerExact, false)
        XCTAssertEqual(pick([otherBridge], row: rowRef)?.score.albumMatch, true)

        // 行 singer 原串 "A,B,C" 与候选数组 ["A","B","C"] 的 token 等价（B 站行 artists=[原串]）
        let rawRow = row("Call your name", artists: ["澤野弘之,mpi,CASG"],
                         album: "TVアニメ「進撃の巨人」オリジナルサウンドトラック")
        let partial = candidate("Call your name", artists: ["澤野弘之"],
                                album: "TVアニメ「進撃の巨人」オリジナルサウンドトラック",
                                raw: "kw-partial")
        let full = candidate("Call your name", artists: ["澤野弘之", "mpi", "CASG"],
                             album: "TVアニメ「進撃の巨人」オリジナルサウンドトラック",
                             raw: "kw-full")
        XCTAssertNotNil(pick([partial], row: rawRow), "原串经 singerTokens 拆开后与候选有交集")
        let both = pick([partial, full], row: rawRow)
        XCTAssertEqual(both?.candidate.id.raw, "kw-full", "多候选择优：歌手 token 全等优先")
        XCTAssertEqual(both?.score.singerExact, true)

        let other = candidate("Call your name", artists: ["完全不同的人"],
                              album: "别的专辑", raw: "kw-none")
        XCTAssertNil(pick([other], row: rawRow))

        // 行歌手为空 → 不设歌手闸（同题名即可通过）
        let noSingerRow = row("无歌手", artists: [], album: "")
        let any = candidate("无歌手", artists: ["任意"], album: "", raw: "kw-any")
        XCTAssertNotNil(pick([any], row: noSingerRow))
    }

    func testTitleEvidence() {
        // containedTitle（短≥4、差≥3、包含且非版本词）
        let containedRow = row("Call your name", artists: ["A"], album: "")
        let contained = candidate("Call your name Extended", artists: ["A"], album: "", raw: "kw-c")
        XCTAssertEqual(pick([contained], row: containedRow)?.score.titleRank, 1)

        // exactTitle 优先于 containedTitle
        let exact = candidate("Call your name", artists: ["A"], album: "", raw: "kw-e")
        XCTAssertEqual(pick([contained, exact], row: containedRow)?.candidate.id.raw, "kw-e")

        // 短题名包含门槛：短 < 4 不算包含；相似度 0.5 < 0.75 → 拒绝
        let shortRow = row("晴天", artists: ["周杰伦"], album: "")
        XCTAssertNil(pick([candidate("晴天娃娃", artists: ["周杰伦"], album: "", raw: "kw-w")],
                          row: shortRow),
                     "短题名 2 字不满足包含门槛，0.5 相似度也不够")
        // similarTitle（无时长时阈值 0.9）
        let similarRow = row("Call your name", artists: ["A"], album: "")
        let similar = candidate("Call your namex", artists: ["A"], album: "", raw: "kw-sim")
        XCTAssertEqual(pick([similar], row: similarRow)?.score.titleRank, 2,
                       "12/13=0.923 → similarTitle（无时长 0.9 闸）")
    }

    func testAlbumTieBreak() {
        let rowRef = row("要抱抱", artists: ["王蓉"], album: "要抱抱")
        let wrongAlbum = candidate("要抱抱", artists: ["王蓉"], album: "别的专辑", raw: "kw-a")
        let rightAlbum = candidate("要抱抱", artists: ["王蓉"], album: "要抱抱", raw: "kw-b")
        let picked = pick([wrongAlbum, rightAlbum], row: rowRef)
        XCTAssertEqual(picked?.candidate.id.raw, "kw-b", "同行同歌手同题名：专辑匹配者优先")
        XCTAssertTrue(picked?.score.albumMatch ?? false)
        XCTAssertTrue(picked?.isPerfect ?? false)
        XCTAssertFalse(pick([wrongAlbum], row: rowRef)?.isPerfect ?? true,
                       "行有专辑而候选不匹配 → 不完美（会继续尝试后续查询）")
        // 专辑包含匹配（≥3 字）→ 算匹配
        let deluxe = candidate("要抱抱", artists: ["王蓉"], album: "要抱抱 (Deluxe)", raw: "kw-d")
        XCTAssertTrue(pick([deluxe], row: rowRef)?.score.albumMatch ?? false)
        // 行专辑为空 → 不要求专辑；标题+歌手精确即完美
        let noAlbumRow = row("要抱抱", artists: ["王蓉"], album: "")
        let anyAlbum = candidate("要抱抱", artists: ["王蓉"], album: "任意专辑", raw: "kw-any")
        XCTAssertTrue(pick([anyAlbum], row: noAlbumRow)?.isPerfect ?? false)
        XCTAssertFalse(pick([anyAlbum], row: noAlbumRow)?.score.albumMatch ?? true)
    }

    // MARK: - 多候选择优 / 完美判定 / 稳定 tie-break

    func testPickBestOrderAndTieBreak() {
        let rowRef = row("歌", artists: ["歌手"], album: "专辑")
        let first = candidate("歌", artists: ["歌手"], album: "专辑", raw: "kw-1")
        let second = candidate("歌", artists: ["歌手"], album: "专辑", raw: "kw-2")
        let picked = pick([first, second], row: rowRef)
        XCTAssertEqual(picked?.candidate.id.raw, "kw-1", "同分取先出现（SearchEngine 排序顺序）")

        // 跨查询 tie：queryIndex 小者胜
        let early = BiliSeedPolicies.score(candidate: first, row: rowRef, queryIndex: 0, order: 5)
        let late = BiliSeedPolicies.score(candidate: first, row: rowRef, queryIndex: 1, order: 0)
        XCTAssertNotNil(early)
        XCTAssertNotNil(late)
        XCTAssertLessThan(early!, late!, "同分时早查询优先")
        // 全被拒 → nil
        XCTAssertNil(pick([candidate("完全不同的歌", artists: ["别人"], album: "别的", raw: "kw-x")],
                          row: rowRef))
    }

    func testIsPerfectRules() {
        // 用「题名 key 真包含」的样例（括号后缀会被 identityKey 去掉 → 仍算 exactTitle，不能用来测 contained）
        let rowRef = row("Call your name", artists: ["A"], album: "OST")
        let perfect = candidate("Call your name", artists: ["A"], album: "OST", raw: "kw-1")
        let contained = candidate("Call your name Extended", artists: ["A"], album: "OST", raw: "kw-2")
        let partialSinger = candidate("Call your name", artists: ["A", "B"], album: "OST", raw: "kw-3")
        let wrongAlbum = candidate("Call your name", artists: ["A"], album: "别的", raw: "kw-4")
        XCTAssertTrue(pick([perfect], row: rowRef)?.isPerfect ?? false)
        XCTAssertFalse(pick([contained], row: rowRef)?.isPerfect ?? true, "containedTitle 不完美")
        XCTAssertFalse(pick([partialSinger], row: rowRef)?.isPerfect ?? true, "歌手非全等不完美")
        XCTAssertFalse(pick([wrongAlbum], row: rowRef)?.isPerfect ?? true, "专辑不匹配不完美")

        let noAlbumRow = row("Call your name", artists: ["A"], album: "")
        let noAlbumCand = candidate("Call your name", artists: ["A"], album: "任意", raw: "kw-5")
        XCTAssertTrue(pick([noAlbumCand], row: noAlbumRow)?.isPerfect ?? false,
                      "行无专辑 → 标题精确+歌手全等即完美（不因专辑空多跑查询）")
    }

    func testPickResultPrefersSingerExactOverPartialAcrossTitleRank() {
        // 歌手全等 + contained 应优于 歌手部分 + exact？（按设计字典序：singerExact 先于 titleRank）
        let rowRef = row("Call your name", artists: ["澤野弘之,mpi,CASG"], album: "OST")
        let partialExact = candidate("Call your name", artists: ["澤野弘之"], album: "OST", raw: "kw-p")
        let fullContained = candidate("Call your name Extended", artists: ["澤野弘之", "mpi", "CASG"],
                                      album: "OST", raw: "kw-f")
        let picked = pick([partialExact, fullContained], row: rowRef)
        XCTAssertEqual(picked?.candidate.id.raw, "kw-f",
                       "字典序：歌手 token 全等优先于题名证据（题名包含仍过闸）")
        XCTAssertEqual(picked?.score.singerExact, true)
        XCTAssertEqual(picked?.score.titleRank, 1)
    }
}
