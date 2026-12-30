import XCTest
@testable import JZCore

/// T80/T86 纯规则：精选源过滤（时长/负关键词/正关键词/去重）与顺序/随机队列（列表循环）。
final class SleepPianoRulesTests: XCTestCase {
    private func track(_ id: String, title: String, artist: String = "Artist",
                       album: String = "", duration: Double = 180,
                       platform: String = "netease") -> Track {
        Track(platform: platform, platformID: id, name: title, singer: artist,
              album: album, duration: duration)
    }

    func testCuratedSourceTrustsThemeButFiltersDurationAndNegatives() {
        let tracks = [
            track("1", title: "toki"),
            track("2", title: "Song (Live)"),
            track("3", title: "Alive"),
            track("4", title: "夜曲 现场版"),
            track("5", title: "Mix Remix"),
            track("6", title: "短曲", duration: 30),
            track("7", title: "超长混音", duration: 800),
            track("8", title: "钢琴曲"),
            track("1", title: "重复 id"),
        ]
        let filtered = SleepPianoRules.filter(tracks, curated: true)
        XCTAssertEqual(filtered.map(\.platformID), ["1", "3", "8"])
        XCTAssertEqual(filtered.first?.name, "toki", "精选源信任歌单主题：标题无 piano 也保留")
    }

    func testNonCuratedSourceRequiresPositiveKeyword() {
        let tracks = [
            track("1", title: "toki"),
            track("2", title: "钢琴曲"),
            track("3", title: "Piano Sleep"),
            track("4", title: "晚安"),
            track("5", title: "Piano Live", album: "现场"),
        ]
        let filtered = SleepPianoRules.filter(tracks, curated: false)
        XCTAssertEqual(filtered.map(\.platformID), ["2", "3"])
    }

    func testEligibilityRejectsEmptyIDsAndMissingDuration() {
        XCTAssertFalse(SleepPianoRules.isEligible(track("", title: "钢琴曲"), curated: true))
        XCTAssertFalse(SleepPianoRules.isEligible(track("1", title: ""), curated: true))
        XCTAssertFalse(SleepPianoRules.isEligible(track("2", title: "钢琴曲", duration: 0), curated: true))
    }

    func testSequentialQueueAdvancesAndLoopsAtEnd() {
        let queueTracks = [track("1", title: "A"), track("2", title: "B"), track("3", title: "C")]
        var queue = SleepPianoQueue(tracks: queueTracks, mode: .sequential)
        XCTAssertEqual(queue.current?.platformID, "1")
        XCTAssertEqual(queue.next?.platformID, "2")
        XCTAssertTrue(queue.advance())
        XCTAssertEqual(queue.current?.platformID, "2")
        XCTAssertEqual(queue.next?.platformID, "3")
        XCTAssertTrue(queue.advance())
        XCTAssertEqual(queue.current?.platformID, "3")
        XCTAssertEqual(queue.next?.platformID, "1", "列表循环：末尾的下一首回到开头")
        XCTAssertTrue(queue.advance())
        XCTAssertEqual(queue.current?.platformID, "1", "末尾播完继续回绕，不停止")
        XCTAssertTrue(queue.advance())
        XCTAssertEqual(queue.current?.platformID, "2")
    }

    func testShuffleQueueIsDeterministicPermutationAndModeSwitchKeepsCurrent() {
        let queueTracks = (1...5).map { track("\($0)", title: "T\($0)") }
        var queue = SleepPianoQueue(tracks: queueTracks, mode: .shuffle, seed: 42)
        XCTAssertEqual(Set(queue.order), Set(0..<5), "随机只是排列，不丢歌")
        XCTAssertEqual(queue.order.count, 5)
        let same = SleepPianoQueue(tracks: queueTracks, mode: .shuffle, seed: 42)
        XCTAssertEqual(queue.order, same.order, "同 seed 确定性可复现")

        var sequential = SleepPianoQueue(tracks: queueTracks, mode: .sequential)
        XCTAssertTrue(sequential.advance())
        let currentID = sequential.current?.platformID
        sequential.setMode(.shuffle, seed: 7)
        XCTAssertEqual(sequential.current?.platformID, currentID, "切模式当前曲保持在队首")
        XCTAssertEqual(sequential.order.count, 5)
        XCTAssertEqual(Set(sequential.order), Set(0..<5))
        XCTAssertNotEqual(sequential.next?.platformID, currentID, "随机不立即重复当前曲")
        sequential.setMode(.sequential, seed: 7)
        XCTAssertEqual(sequential.current?.platformID, currentID)
        XCTAssertEqual(sequential.next?.platformID, "1", "切回顺序：当前曲之后按歌单顺序排")
    }

    func testSingleAndEmptyQueuesAreSafe() {
        var single = SleepPianoQueue(tracks: [track("1", title: "Only")], mode: .shuffle, seed: 3)
        XCTAssertEqual(single.current?.platformID, "1")
        XCTAssertEqual(single.next?.platformID, "1", "单曲列表循环仍是这一首")
        XCTAssertTrue(single.advance())
        XCTAssertEqual(single.current?.platformID, "1")
        single.setMode(.sequential)
        XCTAssertEqual(single.current?.platformID, "1")

        var empty = SleepPianoQueue(tracks: [], mode: .shuffle)
        XCTAssertNil(empty.current)
        XCTAssertNil(empty.next)
        XCTAssertFalse(empty.advance())
        empty.setMode(.sequential)
        XCTAssertNil(empty.current)
    }

    // MARK: - T80 多源 + 换一批

    func testMergeInterleavesSourcesAndDedupesSameRecordingAcrossPlatforms() {
        let a = [
            track("a1", title: "toki", artist: "hideyuki hashimoto"),
            track("a2", title: "opus", artist: "坂本龍一", duration: 266),
        ]
        let b = [
            track("b1", title: "toki", artist: "hideyuki hashimoto", platform: "qq"),
            track("b2", title: "Endless Love", artist: "David Osborne", platform: "qq"),
            track("b3", title: "钢琴曲", artist: "X", platform: "qq"),
        ]
        let merged = SleepPianoRules.merge([a, b])
        XCTAssertEqual(merged.map { "\($0.platform):\($0.platformID)" },
                       ["netease:a1", "netease:a2", "qq:b2", "qq:b3"],
                       "多源按第 N 首轮询合并 + 同录音跨平台去重（不另写相似度）")
    }

    func testMergeCapsAtMaxTracks() {
        let groups = (0..<3).map { group in
            (0..<100).map { index in
                track("\(group)-\(index)", title: "曲 \(group)-\(index)", platform: group == 0 ? "netease" : "qq")
            }
        }
        let merged = SleepPianoRules.merge(groups)
        XCTAssertEqual(merged.count, SleepPianoPolicies.maxTracks)
        XCTAssertEqual(merged.first?.platformID, "0-0")
        XCTAssertEqual(merged[1].platformID, "1-0", "各源都有机会进入快照")
    }

    func testNextBatchJumpsAcrossPoolWrapsAndFallsBackWhenSingleBatch() {
        let tracks = (1...7).map { track("\($0)", title: "T\($0)") }
        var queue = SleepPianoQueue(tracks: tracks, mode: .sequential)
        XCTAssertTrue(queue.nextBatch(size: 3))
        XCTAssertEqual(queue.current?.platformID, "4", "换一批跳到下一批开头")
        XCTAssertEqual(queue.position, 3)
        XCTAssertTrue(queue.nextBatch(size: 3))
        XCTAssertEqual(queue.current?.platformID, "7")
        XCTAssertTrue(queue.nextBatch(size: 3))
        XCTAssertEqual(queue.current?.platformID, "1", "批末回到开头")
        XCTAssertEqual(queue.position, 0)

        var singleBatch = SleepPianoQueue(tracks: Array(tracks.prefix(3)), mode: .sequential)
        XCTAssertTrue(singleBatch.nextBatch(size: 3), "池不足两批时退化为下一首，不无反应")
        XCTAssertEqual(singleBatch.current?.platformID, "2")

        var one = SleepPianoQueue(tracks: [track("only", title: "Only")], mode: .sequential)
        XCTAssertFalse(one.nextBatch(size: 60))
        XCTAssertEqual(one.current?.platformID, "only")

        var empty = SleepPianoQueue(tracks: [], mode: .sequential)
        XCTAssertFalse(empty.nextBatch(size: 60))
    }
}
