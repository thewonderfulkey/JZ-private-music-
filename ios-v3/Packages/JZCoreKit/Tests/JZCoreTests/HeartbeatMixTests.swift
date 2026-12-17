import XCTest
import Foundation
@testable import JZCore

/// 心动模式新旧混合与冷启动（FR-HB-002 滑杆 / FR-HB-008；T3/T5）。
final class HeartbeatMixTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let day: TimeInterval = 86_400

    private func makeTrack(_ raw: String, title: String, artists: [String]) -> DisplayedTrack {
        DisplayedTrack(
            id: TrackID(platform: MusicPlatform.kuwo.rawValue, raw: raw),
            title: title, artists: artists, album: "",
            duration: 200, coverURL: nil, platform: .kuwo
        )
    }

    private func schedule(_ count: Int, _ share: Double) -> [Bool] {
        HeartbeatMix.oldShareSchedule(count: count, oldShare: share)
    }

    private func oldPositions(_ count: Int, _ share: Double) -> [Int] {
        schedule(count, share).enumerated().compactMap { $0.element ? $0.offset + 1 : nil }
    }

    // MARK: - wantsOld / oldShareSchedule（Bresenham；第 1 首永远新）

    func testWantsOldPattern() {
        // 0：全是新歌
        XCTAssertEqual(schedule(12, 0), Array(repeating: false, count: 12))
        XCTAssertFalse(HeartbeatMix.wantsOld(position: 1, oldShare: 0))
        XCTAssertFalse(HeartbeatMix.wantsOld(position: 2, oldShare: 0))
        XCTAssertFalse(HeartbeatMix.wantsOld(position: 3, oldShare: 0))

        // 默认 1/3：每 3 首 1 首旧 → 第 3/6/9/12 首旧（前 6 首 2 旧）
        XCTAssertEqual(schedule(12, 1.0 / 3.0),
                       [false, false, true, false, false, true, false, false, true, false, false, true])
        XCTAssertEqual(oldPositions(6, 1.0 / 3.0), [3, 6])
        XCTAssertEqual(oldPositions(12, 1.0 / 3.0), [3, 6, 9, 12])

        // 0.6：前 6 首 3 旧；理想 Bresenham 落点（IEEE double）
        XCTAssertEqual(schedule(6, 0.6), [false, true, false, true, true, false])
        XCTAssertEqual(schedule(12, 0.6),
                       [false, true, false, true, true, false, true, false, true, true, false, true])
        XCTAssertEqual(oldPositions(6, 0.6), [2, 4, 5])
        XCTAssertEqual(oldPositions(12, 0.6), [2, 4, 5, 7, 9, 10, 12])

        // 第 1 首永远新（全量程；含越界值钳到 0.6）
        for share in stride(from: 0.0, through: 0.6, by: 0.05) {
            XCTAssertFalse(HeartbeatMix.wantsOld(position: 1, oldShare: share), "share=\(share)")
            XCTAssertEqual(schedule(12, share).first, false, "share=\(share)")
        }
        XCTAssertFalse(HeartbeatMix.wantsOld(position: 1, oldShare: 1.0))
        XCTAssertFalse(HeartbeatMix.wantsOld(position: 1, oldShare: 0.6))
        XCTAssertFalse(HeartbeatMix.wantsOld(position: 1, oldShare: -1.0))

        // 非法 position：<= 0 一律 false
        XCTAssertFalse(HeartbeatMix.wantsOld(position: 0, oldShare: 1.0 / 3.0))
        XCTAssertFalse(HeartbeatMix.wantsOld(position: -3, oldShare: 0.6))
        XCTAssertFalse(HeartbeatMix.wantsOld(position: 0, oldShare: 0))

        // clampOldShare：负值 → 0；超过 0.6 → 0.6
        XCTAssertEqual(HeartbeatMix.clampOldShare(-0.3), 0.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatMix.clampOldShare(0.0), 0.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatMix.clampOldShare(1.0 / 3.0), 1.0 / 3.0, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatMix.clampOldShare(0.6), 0.6, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatMix.clampOldShare(0.61), 0.6, accuracy: 1e-12)
        XCTAssertEqual(HeartbeatMix.clampOldShare(5.0), 0.6, accuracy: 1e-12)
        // 越界值与钳后值行为一致
        XCTAssertEqual(schedule(12, 1.0), schedule(12, 0.6))
        XCTAssertEqual(schedule(12, -0.5), schedule(12, 0))

        // schedule 与 wantsOld 逐位一致
        for share in [0.0, 0.05, 0.1, 0.2, 1.0 / 3.0, 0.5, 0.6, 0.9] {
            let entries = schedule(18, share)
            for position in 1...18 {
                XCTAssertEqual(entries[position - 1],
                               HeartbeatMix.wantsOld(position: position, oldShare: share),
                               "share=\(share) position=\(position)")
            }
        }

        // count 边界
        XCTAssertTrue(schedule(0, 1.0 / 3.0).isEmpty)
        XCTAssertTrue(schedule(-5, 1.0 / 3.0).isEmpty)
        XCTAssertEqual(schedule(1, 0.6), [false])
    }

    // MARK: - 滑杆两端各听 6 首：新旧比例符合设置文案（T5：1:3 = oldShare 1/3）

    func testOldShareScheduleMatchesFamiliarityText() {
        // 默认值来自已交付的 SettingsPolicies（1/3），文案「约 3 首里 1 首旧」
        XCTAssertEqual(SettingsPolicies.heartbeatOldShareDefault, 1.0 / 3.0, accuracy: 1e-12)
        XCTAssertEqual(SettingsPolicies.heartbeatOldShareRange, 0.0...0.6)
        XCTAssertEqual(SettingsPolicies.familiarityText(oldShare: 0), "全是新歌")
        XCTAssertEqual(SettingsPolicies.familiarityText(oldShare: 1.0 / 3.0), "约 3 首里 1 首旧")
        XCTAssertEqual(SettingsPolicies.familiarityText(oldShare: 0.6), "约 2 首里 1 首旧")

        // 滑杆最左（0）：6 首里 0 旧 = 全是新歌
        let left = oldPositions(6, 0)
        XCTAssertTrue(left.isEmpty)
        XCTAssertEqual(left.count, 0)

        // 默认（1/3）：前 6 首 2 旧 → 2/6 = 1/3 = 约 3 首里 1 首旧
        let middle = oldPositions(6, SettingsPolicies.heartbeatOldShareDefault)
        XCTAssertEqual(middle, [3, 6])
        XCTAssertEqual(middle.count, 2)
        XCTAssertEqual(Double(middle.count) / 6.0, 1.0 / 3.0, accuracy: 1e-12)

        // 滑杆最右（0.6）：前 6 首 3 旧 → 3/6 = 1/2 = 约 2 首里 1 首旧
        let right = oldPositions(6, SettingsPolicies.heartbeatOldShareRange.upperBound)
        XCTAssertEqual(right, [2, 4, 5])
        XCTAssertEqual(right.count, 3)
        XCTAssertEqual(Double(right.count) / 6.0, 0.5, accuracy: 1e-12)

        // 更多首数：比例向 oldShare 收拢
        XCTAssertEqual(oldPositions(12, 1.0 / 3.0).count, 4)
        XCTAssertEqual(oldPositions(12, 0.6).count, 7)
        // 0 < 1/3 < 0.6 的前 6 首旧曲数严格递增
        XCTAssertLessThan(left.count, middle.count)
        XCTAssertLessThan(middle.count, right.count)

        // 两端第 1 首都是新
        XCTAssertEqual(schedule(6, 0).first, false)
        XCTAssertEqual(schedule(6, 1.0 / 3.0).first, false)
        XCTAssertEqual(schedule(6, 0.6).first, false)
    }

    // MARK: - 冷启动（T3）

    func testColdStartThresholdAndSignals() {
        XCTAssertEqual(HeartbeatPolicies.coldStartPlayThreshold, 3)

        func signals(downloads: [DatedTrack] = [], favorites: [DatedTrack] = [],
                     imports: [HeartbeatImportSignal] = [],
                     searches: [DatedKeyword] = [],
                     plays: [HeartbeatPlayEvent] = []) -> HeartbeatSignals {
            HeartbeatSignals(downloads: downloads, favorites: favorites, imports: imports,
                             searches: searches, plays: plays, now: now)
        }
        func play(_ raw: String, at date: Date = Date(timeIntervalSince1970: 1_800_000_000)) -> HeartbeatPlayEvent {
            HeartbeatPlayEvent(track: makeTrack(raw, title: "歌\(raw)", artists: ["甲"]),
                               startedAt: date, listenedSeconds: 200, completed: true)
        }

        // 全空 → 冷启动
        XCTAssertTrue(HeartbeatColdStart.isColdStart(signals()))
        // 已关闭播放事件 < 3 → 仍冷启动；达到 3 → 画像接管
        XCTAssertTrue(HeartbeatColdStart.isColdStart(signals(plays: [play("p1")])))
        XCTAssertTrue(HeartbeatColdStart.isColdStart(signals(plays: [play("p1"), play("p2")])))
        XCTAssertFalse(HeartbeatColdStart.isColdStart(signals(plays: [play("p1"), play("p2"), play("p3")])))
        XCTAssertFalse(HeartbeatColdStart.isColdStart(
            signals(plays: (1...5).map { play("p\($0)") })))
        // 播放事件很久以前也算数（阈值只看条数，不看时间）
        XCTAssertTrue(HeartbeatColdStart.isColdStart(signals(plays: [
            play("old1", at: now.addingTimeInterval(-100 * day)),
            play("old2", at: now.addingTimeInterval(-80 * day)),
        ])))
        XCTAssertFalse(HeartbeatColdStart.isColdStart(signals(plays: [
            play("old1", at: now.addingTimeInterval(-100 * day)),
            play("old2", at: now.addingTimeInterval(-80 * day)),
            play("old3", at: now.addingTimeInterval(-60 * day)),
        ])))

        // 任一路强信号（收藏/下载/导入/搜索任意 1 条）→ 不冷启动
        XCTAssertFalse(HeartbeatColdStart.isColdStart(signals(
            downloads: [DatedTrack(track: makeTrack("d1", title: "歌", artists: ["甲"]), at: now)])))
        XCTAssertFalse(HeartbeatColdStart.isColdStart(signals(
            favorites: [DatedTrack(track: makeTrack("f1", title: "歌", artists: ["甲"]), at: now)])))
        XCTAssertFalse(HeartbeatColdStart.isColdStart(signals(
            imports: [HeartbeatImportSignal(track: makeTrack("i1", title: "歌", artists: ["甲"]),
                                            playlistName: "歌单", at: now)])))
        XCTAssertFalse(HeartbeatColdStart.isColdStart(signals(
            searches: [DatedKeyword(keyword: "晴天", at: now)])))

        // 2 条播放 + 任一强信号 → 不冷启动
        let twoPlays = [play("p1"), play("p2")]
        XCTAssertFalse(HeartbeatColdStart.isColdStart(signals(
            downloads: [DatedTrack(track: makeTrack("d1", title: "歌", artists: ["甲"]), at: now)],
            plays: twoPlays)))
        XCTAssertFalse(HeartbeatColdStart.isColdStart(signals(
            favorites: [DatedTrack(track: makeTrack("f1", title: "歌", artists: ["甲"]), at: now)],
            plays: twoPlays)))
        XCTAssertFalse(HeartbeatColdStart.isColdStart(signals(
            imports: [HeartbeatImportSignal(track: makeTrack("i1", title: "歌", artists: ["甲"]),
                                            playlistName: "歌单", at: now)],
            plays: twoPlays)))
        XCTAssertFalse(HeartbeatColdStart.isColdStart(signals(
            searches: [DatedKeyword(keyword: "晴天", at: now)], plays: twoPlays)))

        // 空词/纯空白搜索不算有效搜索信号（与搜索通道「空词不计」一致）
        XCTAssertTrue(HeartbeatColdStart.isColdStart(signals(
            searches: [DatedKeyword(keyword: "", at: now), DatedKeyword(keyword: "   ", at: now)])))
        XCTAssertTrue(HeartbeatColdStart.isColdStart(signals(
            searches: [DatedKeyword(keyword: "  ", at: now)], plays: twoPlays)))
    }
}
