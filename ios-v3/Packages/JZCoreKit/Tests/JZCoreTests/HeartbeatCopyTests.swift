import XCTest
import Foundation
@testable import JZCore

/// 心动模式文案唯一表（FR-HB-003 理由 8 类 / 空 detail 回退 / 热榜官方名次；FR-HB-005/006/007 提示与菜单文案）。
final class HeartbeatCopyTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeTrack(_ raw: String, title: String, artists: [String]) -> DisplayedTrack {
        DisplayedTrack(
            id: TrackID(platform: MusicPlatform.kuwo.rawValue, raw: raw),
            title: title, artists: artists, album: "",
            duration: 200, coverURL: nil, platform: .kuwo
        )
    }

    // MARK: - 8 类理由文案（非空 detail）

    func testReasonCopyTable() {
        XCTAssertEqual(RecommendationReason.allCases.count, 8)
        XCTAssertEqual(RecommendationReason.allCases,
                       [.download, .favorite, .playlist, .search, .artist, .seed, .explore, .hot])
        XCTAssertEqual(RecommendationReason.allCases.map(\.rawValue),
                       ["download", "favorite", "playlist", "search", "artist", "seed", "explore", "hot"])

        // 旧版 HeartbeatRules.reasonText 逐字一致
        XCTAssertEqual(HeartbeatCopy.reasonText(.download, detail: "周杰伦"), "你下载过 周杰伦 的歌")
        XCTAssertEqual(HeartbeatCopy.reasonText(.favorite, detail: "周杰伦"), "你收藏过 周杰伦")
        XCTAssertEqual(HeartbeatCopy.reasonText(.playlist, detail: "我的歌单"), "来自你导入的《我的歌单》")
        XCTAssertEqual(HeartbeatCopy.reasonText(.search, detail: "晴天"), "搜过「晴天」")
        XCTAssertEqual(HeartbeatCopy.reasonText(.artist, detail: "周杰伦"), "因为你常听 周杰伦")
        XCTAssertEqual(HeartbeatCopy.reasonText(.seed, detail: "晴天"), "和《晴天》同风格")
        XCTAssertEqual(HeartbeatCopy.reasonText(.explore, detail: ""), "为你探索")
        XCTAssertEqual(HeartbeatCopy.reasonText(.hot, detail: "7"), "热歌榜第 7 名")

        // 每类理由在非空 detail 下都非空且互不相同
        let details = ["周杰伦", "晴天"]
        var texts = Set<String>()
        for detail in details {
            for reason in RecommendationReason.allCases {
                let text = HeartbeatCopy.reasonText(reason, detail: detail)
                XCTAssertFalse(text.isEmpty, "reason=\(reason) detail=\(detail)")
                texts.insert(text)
            }
        }
        // 8 类 × 2 detail = 16 条；explore 忽略 detail → 去重 1 条 = 15
        XCTAssertEqual(texts.count, 15, "8 类 × 2 detail，explore 去重 1 条")

        // explore 忽略 detail
        XCTAssertEqual(HeartbeatCopy.reasonText(.explore, detail: "周杰伦"), "为你探索")
        XCTAssertEqual(HeartbeatCopy.reasonText(.explore, detail: "任意"), "为你探索")
    }

    // MARK: - 空 detail 回退

    func testEmptyDetailFallbacks() {
        XCTAssertEqual(HeartbeatCopy.reasonText(.download, detail: ""), "你下载过的歌")
        XCTAssertEqual(HeartbeatCopy.reasonText(.favorite, detail: ""), "你收藏过的歌")
        XCTAssertEqual(HeartbeatCopy.reasonText(.playlist, detail: ""), "来自你导入的歌单")
        XCTAssertEqual(HeartbeatCopy.reasonText(.artist, detail: ""), "你常听的歌手")
        XCTAssertEqual(HeartbeatCopy.reasonText(.seed, detail: ""), "和刚才那首同风格")
        XCTAssertEqual(HeartbeatCopy.reasonText(.hot, detail: ""), "大家都在听")
        // 搜索/探索旧口径无单独空 detail 回退（保持字面一致）
        XCTAssertEqual(HeartbeatCopy.reasonText(.search, detail: ""), "搜过「」")
        XCTAssertEqual(HeartbeatCopy.reasonText(.explore, detail: ""), "为你探索")

        // 回退文案非空且与带 detail 的文案不同
        for reason in [RecommendationReason.download, .favorite, .playlist, .artist, .seed, .hot] {
            let fallback = HeartbeatCopy.reasonText(reason, detail: "")
            let filled = HeartbeatCopy.reasonText(reason, detail: "周杰伦")
            XCTAssertFalse(fallback.isEmpty)
            XCTAssertNotEqual(fallback, filled)
        }
    }

    // MARK: - 热榜官方原序名次（T9；过滤后不重编号）

    func testHotReasonUsesOfficialChartRank() {
        // 文案直接按 detail 数字
        XCTAssertEqual(HeartbeatCopy.reasonText(.hot, detail: "1"), "热歌榜第 1 名")
        XCTAssertEqual(HeartbeatCopy.reasonText(.hot, detail: "12"), "热歌榜第 12 名")
        XCTAssertEqual(HeartbeatCopy.reasonText(.hot, detail: "37"), "热歌榜第 37 名")

        // 过滤掉前面的非 studio/邻接行后，名次仍是官方原始名次
        let chart = [
            makeTrack("c0", title: "开场 (Live)", artists: ["甲"]),   // rank 1 被过滤
            makeTrack("c1", title: "十年", artists: ["陈奕迅"]),       // rank 2
            makeTrack("c2", title: "七里香", artists: ["周杰伦"]),     // rank 3
            makeTrack("c3", title: "稻香", artists: ["周杰伦"]),       // rank 4 邻接跳过
            makeTrack("c4", title: "浮夸", artists: ["陈奕迅"]),       // rank 5
        ]
        let entries = HeartbeatRanker.hotPool(chart)
        XCTAssertEqual(entries.map(\.rank), [2, 3, 5])
        for entry in entries {
            let (reason, detail) = HeartbeatRanker.reason(
                for: entry.track, profile: HeartbeatProfile(), seed: nil,
                downloaded: false, favorited: false, playlistName: nil, chartRank: entry.rank
            )
            XCTAssertEqual(reason, .hot)
            XCTAssertEqual(detail, String(entry.rank))
            XCTAssertEqual(HeartbeatCopy.reasonText(reason, detail: detail),
                           "热歌榜第 \(entry.rank) 名")
            let pick = HeartbeatPick(track: entry.track, reason: reason, detail: detail,
                                     score: 100, channel: .hot, chartRank: entry.rank)
            XCTAssertEqual(pick.chartRank, entry.rank)
            XCTAssertEqual(pick.reasonText, "热歌榜第 \(entry.rank) 名")
        }
        // 过滤后第 1 条（官方第 2 名）不会显示成「第 1 名」
        let first = entries[0]
        let firstPick = HeartbeatPick(track: first.track, reason: .hot, detail: String(first.rank),
                                      score: 100, channel: .hot, chartRank: first.rank)
        XCTAssertEqual(firstPick.reasonText, "热歌榜第 2 名")
        XCTAssertNotEqual(firstPick.reasonText, "热歌榜第 1 名")

        // 热榜空 detail 回退「大家都在听」
        XCTAssertEqual(HeartbeatCopy.reasonText(.hot, detail: ""), "大家都在听")
    }

    // MARK: - 提示 / 菜单 / 降级 / 队列 / 设置文案唯一表

    func testModeAndDislikeCopyConstants() {
        // 播放页理由条 / 更多菜单 / 不感兴趣提示
        XCTAssertEqual(HeartbeatCopy.planning, "正在按你的口味选歌…")
        XCTAssertEqual(HeartbeatCopy.stripDefault, "心动模式")
        XCTAssertEqual(HeartbeatCopy.dislike, "不感兴趣")
        XCTAssertEqual(HeartbeatCopy.moreMenuDislike, "不感兴趣")
        XCTAssertEqual(HeartbeatCopy.dislikeAccessibility("晴天"), "不感兴趣：晴天")
        XCTAssertEqual(HeartbeatCopy.dislikeNoticePrefix, "已减少《")
        XCTAssertEqual(HeartbeatCopy.dislikeNoticeSuffix, "》这类推荐")
        XCTAssertEqual(HeartbeatCopy.dislikeNotice("晴天"), "已减少《晴天》这类推荐")

        // 降级/失败提示（FR-HB-006 不静默停）
        XCTAssertEqual(HeartbeatCopy.fallbackListOrder, "暂无新歌，先按列表继续")
        XCTAssertEqual(HeartbeatCopy.fallbackReplayCurrent, "暂无新歌，先重播这首")
        XCTAssertEqual(HeartbeatCopy.fallbackAtEnd, "暂时没有新歌了，已停在最后一首")
        XCTAssertEqual(HeartbeatCopy.fallbackNoSource, "心动模式暂时选不出下一首，点播放再试一次。")
        for copy in [HeartbeatCopy.fallbackListOrder, HeartbeatCopy.fallbackReplayCurrent,
                     HeartbeatCopy.fallbackAtEnd, HeartbeatCopy.fallbackNoSource] {
            XCTAssertFalse(copy.isEmpty)
        }
        XCTAssertEqual(Set([HeartbeatCopy.fallbackListOrder, HeartbeatCopy.fallbackReplayCurrent,
                            HeartbeatCopy.fallbackAtEnd, HeartbeatCopy.fallbackNoSource]).count, 4)

        // 队列「即将播放 · 心动模式」
        XCTAssertEqual(HeartbeatCopy.queueUpcomingHeader, "即将播放 · 心动模式")
        XCTAssertEqual(HeartbeatCopy.queuePlayNow, "播放")
        XCTAssertEqual(HeartbeatCopy.queueUpcomingEmpty, "正在为你准备下一首…")

        // 设置组（FR-SET-008 / T10）
        XCTAssertEqual(HeartbeatCopy.settingsGroupTitle, "心动模式")
        XCTAssertEqual(HeartbeatCopy.settingsDislikedLabel, "不感兴趣")
        XCTAssertEqual(HeartbeatCopy.settingsRestoreButton, "恢复被减少推荐的歌")
        XCTAssertEqual(HeartbeatCopy.settingsDislikedCount(0), "0 首")
        XCTAssertEqual(HeartbeatCopy.settingsDislikedCount(1), "1 首")
        XCTAssertEqual(HeartbeatCopy.settingsDislikedCount(12), "12 首")
        XCTAssertEqual(HeartbeatCopy.settingsNote,
                       "向左更多没听过的新歌，向右更多收藏/下载过的歌；也会参考你导入的歌单、搜索与播放记录。播放页切到心动模式后生效。")
        XCTAssertTrue(HeartbeatCopy.settingsNote.contains("导入的歌单"))
        XCTAssertTrue(HeartbeatCopy.settingsNote.contains("搜索与播放记录"))
        XCTAssertTrue(HeartbeatCopy.settingsNote.contains("心动模式"))
    }

    // MARK: - Pick / Snapshot 只经文案表

    func testPickAndSnapshotReasonText() {
        let track = makeTrack("t1", title: "晴天", artists: ["周杰伦"])
        for reason in RecommendationReason.allCases {
            for detail in ["", "周杰伦", "7"] {
                let pick = HeartbeatPick(track: track, reason: reason, detail: detail,
                                         score: 50, channel: .recall, chartRank: nil)
                XCTAssertEqual(pick.reasonText, HeartbeatCopy.reasonText(reason, detail: detail))
                XCTAssertFalse(pick.reasonText.isEmpty)
                XCTAssertNil(pick.chartRank)
            }
        }

        // 架构对齐名 HeartbeatRecommendation = HeartbeatPick
        let recommendation: HeartbeatRecommendation = HeartbeatPick(
            track: track, reason: .hot, detail: "3", score: 12.3, channel: .hot, chartRank: 3)
        XCTAssertEqual(recommendation.reasonText, "热歌榜第 3 名")

        // 快照投影：currentReasonText 来自 currentPick.reasonText；idle 无理由
        XCTAssertNil(HeartbeatSnapshot.idle.currentReasonText)
        var snapshot = HeartbeatSnapshot(isActive: true)
        snapshot.currentPick = HeartbeatPick(track: track, reason: .favorite,
                                             detail: "周杰伦", score: 60, channel: .oldLove)
        XCTAssertEqual(snapshot.currentReasonText, "你收藏过 周杰伦")
        snapshot.currentPick = nil
        XCTAssertNil(snapshot.currentReasonText)
    }
}
