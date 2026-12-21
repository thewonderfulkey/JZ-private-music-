import Foundation
import XCTest
import JZCore
@testable import JZDomain

// MARK: - 夹具

private let hbSeed = HeartbeatFixtures.track("seed", title: "种子歌", artist: "种子歌手")
private let hbListA = HeartbeatFixtures.track("listA", title: "列表甲", artist: "列表歌手")
private let hbListB = HeartbeatFixtures.track("listB", title: "列表乙", artist: "列表歌手")

/// 12 首新候选：标题相同（特征对称）、歌手 新歌手1..6 轮转（A,B,C,D,E,F,A,...），顺序确定。
private func hbNewCandidates(count: Int = 12) -> [DisplayedTrack] {
    (0..<count).map { index in
        HeartbeatFixtures.track("new\(index)", title: "新歌", artist: "新歌手\((index % 6) + 1)")
    }
}

private func hbOldTracks(count: Int = 6) -> [DisplayedTrack] {
    (0..<count).map { HeartbeatFixtures.track("old\($0)", title: "老歌", artist: "旧歌手") }
}

/// 非冷启动 fixture：旧歌手的老歌（下载 6 首 + 收藏 2 首）+ 搜索词「关键词」；新候选由搜索返回、旧候选走旧爱池。
private func hbShareSignals(oldCount: Int = 6) -> HeartbeatSignals {
    let old = hbOldTracks(count: oldCount)
    return HeartbeatSignals(
        downloads: old.map {
            DatedTrack(track: $0, at: HeartbeatFixtures.baseNow.addingTimeInterval(-20 * 86_400))
        },
        favorites: old.prefix(2).map {
            DatedTrack(track: $0, at: HeartbeatFixtures.baseNow.addingTimeInterval(-10 * 86_400))
        },
        imports: [],
        searches: [DatedKeyword(keyword: "关键词", at: HeartbeatFixtures.baseNow.addingTimeInterval(-86_400))],
        plays: [],
        now: HeartbeatFixtures.baseNow)
}

private func hbMakeShareRig(share: Double) async -> HeartbeatTestRig {
    await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat, signals: hbShareSignals(),
                           searchDefault: hbNewCandidates(), oldShare: share)
}

private func hbChannels(_ rig: HeartbeatTestRig, count: Int) async -> [(DisplayedTrack, HeartbeatPick?)] {
    var out: [(DisplayedTrack, HeartbeatPick?)] = []
    for _ in 0..<count {
        guard let consumed = await rig.consumeNext() else { break }
        out.append((consumed.track, consumed.pick))
    }
    return out
}

private actor SnapshotBox {
    private var storage: [HeartbeatSnapshot] = []

    func add(_ snapshot: HeartbeatSnapshot) { storage.append(snapshot) }
    var items: [HeartbeatSnapshot] { storage }
    var count: Int { storage.count }
    var latest: HeartbeatSnapshot? { storage.last }
}

// MARK: - HeartbeatEngine 行为

final class HeartbeatEngineTests: XCTestCase {
    // MARK: S2-2 滑杆比例 / 第 1 首永远新

    func testSixPicksAtSliderEndsMatchShare() async {
        let scenarios: [(share: Double, expectedOld: Int)] = [(0.0, 0), (1.0 / 3.0, 2), (0.6, 3)]
        for scenario in scenarios {
            let rig = await hbMakeShareRig(share: scenario.share)
            await rig.start()
            let ready = await rig.waitForUpcoming(1)
            XCTAssertTrue(ready, "share=\(scenario.share) 起播后应规划出 upcoming")

            var picks: [(track: DisplayedTrack, pick: HeartbeatPick?)] = []
            for _ in 0..<6 {
                guard let consumed = await rig.consumeNext() else {
                    XCTFail("share=\(scenario.share) 第 \(picks.count + 1) 首未取到")
                    break
                }
                picks.append((consumed.track, consumed.pick))
            }
            XCTAssertEqual(picks.count, 6, "share=\(scenario.share) 应连听 6 首")
            let oldCount = picks.filter { $0.pick?.channel.isOld == true }.count
            XCTAssertEqual(oldCount, scenario.expectedOld, "share=\(scenario.share) 前 6 首旧爱数量")
            XCTAssertEqual(picks.first?.pick?.channel.isOld, false, "第 1 首永远新（T5）")

            let ids = Set(picks.map { $0.0.id })
            XCTAssertEqual(ids.count, 6, "6 首 TrackID 不重复")
            for (index, item) in picks.enumerated() {
                let reason = item.pick?.reasonText ?? ""
                XCTAssertFalse(reason.isEmpty, "第 \(index + 1) 首理由非空")
                if let pick = item.pick {
                    XCTAssertEqual(reason, HeartbeatCopy.reasonText(pick.reason, detail: pick.detail))
                    XCTAssertEqual(pick.reasonText, reason)
                    XCTAssertEqual(pick.track.id, item.track.id)
                    // 按 channel 判新旧：新=recall，旧=oldLove。
                    if pick.channel.isOld {
                        XCTAssertEqual(pick.channel, .oldLove, "旧位应来自旧爱池")
                    } else {
                        XCTAssertEqual(pick.channel, .recall, "新位应来自画像召回")
                    }
                }
            }
            await rig.engine.stop()
        }
    }

    // MARK: S2-4 6 首不重复 / 不连 3 同歌手

    func testSixPicksNeverRepeatAndNeverThreeConsecutiveSameArtist() async {
        let rig = await hbMakeShareRig(share: SettingsPolicies.heartbeatOldShareDefault)
        await rig.start()
        let ready = await rig.waitForUpcoming(1)
        XCTAssertTrue(ready)

        let consumed = await hbChannels(rig, count: 6)
        XCTAssertEqual(consumed.count, 6)
        let tracks = consumed.map(\.0)
        XCTAssertEqual(Set(tracks.map(\.id)).count, 6, "本会话已播不重复")
        let artists = tracks.map { HeartbeatProfileRules.primarySinger($0) }
        for start in 0...(artists.count - 3) {
            let window = Array(artists[start..<(start + 3)])
            XCTAssertGreaterThan(Set(window).count, 1, "连续 3 首不能同一主歌手：\(window)")
        }
        let oldCount = consumed.filter { $0.1?.channel.isOld == true }.count
        XCTAssertEqual(oldCount, 2, "默认 1/3 前 6 首 2 旧")
        await rig.engine.stop()
    }

    // MARK: S2-1/S2-3 理由与信号命中

    func testEveryPickCarriesReasonAndReasonReflectsSignals() async {
        let d = HeartbeatFixtures.track("candD", title: "同曲", artist: "熟人歌手")
        let f = HeartbeatFixtures.track("candF", title: "同曲", artist: "熟人歌手")
        let x = HeartbeatFixtures.track("candX", title: "同曲", artist: "陌生歌手")
        let p = HeartbeatFixtures.track("candP", title: "导入曲", artist: "导入歌手")
        let signals = HeartbeatSignals(
            downloads: [DatedTrack(track: d, at: HeartbeatFixtures.baseNow.addingTimeInterval(-86_400))],
            favorites: [DatedTrack(track: f, at: HeartbeatFixtures.baseNow.addingTimeInterval(-86_400))],
            imports: [HeartbeatImportSignal(track: p, playlistName: "导入歌单", at: HeartbeatFixtures.baseNow)],
            searches: [],
            plays: [],
            now: HeartbeatFixtures.baseNow)
        // 召回池顺序：D（下载）、X（陌生）、F（收藏）——X 隔开 D/F，poolFilter 不因相邻同歌手丢弃 F。
        let rig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat, signals: signals,
                                         searchResponses: ["熟人歌手": [d, x, f], "导入歌手": []],
                                         oldShare: 0.0)
        await rig.start()
        let ready = await rig.waitForUpcoming(1)
        XCTAssertTrue(ready)

        let picks = await hbChannels(rig, count: 4)
        XCTAssertEqual(picks.count, 4)
        XCTAssertEqual(picks[0].0.id, d.id)
        XCTAssertEqual(picks[0].1?.reason, .download)
        XCTAssertEqual(picks[0].1?.detail, "熟人歌手")
        XCTAssertEqual(picks[0].1?.reasonText, "你下载过 熟人歌手 的歌")
        XCTAssertEqual(picks[0].1?.channel, .recall)

        XCTAssertEqual(picks[1].0.id, f.id)
        XCTAssertEqual(picks[1].1?.reason, .favorite)
        XCTAssertEqual(picks[1].1?.reasonText, "你收藏过 熟人歌手")

        XCTAssertEqual(picks[2].0.id, x.id)
        XCTAssertNotNil(picks[2].1)
        let exploreText = picks[2].1?.reasonText ?? ""
        XCTAssertFalse(exploreText.isEmpty)
        XCTAssertEqual(exploreText, HeartbeatCopy.reasonText(picks[2].1!.reason, detail: picks[2].1!.detail))

        XCTAssertEqual(picks[3].0.id, p.id)
        XCTAssertEqual(picks[3].1?.reason, .playlist)
        XCTAssertEqual(picks[3].1?.detail, "导入歌单")
        XCTAssertEqual(picks[3].1?.channel, .playlist)
        XCTAssertEqual(picks[3].1?.reasonText, "来自你导入的《导入歌单》")

        for (_, pick) in picks {
            let reasonText = pick?.reasonText ?? ""
            XCTAssertFalse(reasonText.isEmpty)
        }
        await rig.engine.stop()
    }

    // MARK: S2-2 规划：起播后延迟规划 → 逐候选试流 → upcoming；只读热榜/不写搜索历史

    func testPlanRunsAfterTrackStartAndResolvesShortlistCandidates() async {
        let rig = await hbMakeShareRig(share: 0.0)
        await rig.start()
        let ready = await rig.waitForUpcoming(2)
        XCTAssertTrue(ready, "起播后按 planDelay 规划填满 upcoming(2)")
        // `upcoming` 达到 2 只表示候选已 append；`plan:done`/诊断在循环收尾才写，慢 runner 上需等规划真正 idle
        // 再读诊断（r110 CI 实红：testDiagnostics... 读到 plan:done 尚未落盘）。
        _ = await rig.waitForPlanningIdle()
        let upcoming = await rig.engine.upcoming
        XCTAssertEqual(upcoming.map(\.track.id), [hbNewCandidates()[0].id, hbNewCandidates()[1].id])
        let calls = await rig.streams.calls
        XCTAssertEqual(calls, [hbNewCandidates()[0].id, hbNewCandidates()[1].id],
                       "shortlist 逐个 streams.resolve（成功即进 upcoming）")
        let hotCalls = await rig.hot.calls
        XCTAssertEqual(hotCalls, 0, "recall 已有候选时不必读热榜")
        let messages = rig.diagnostics.messages
        XCTAssertTrue(messages.contains("heartbeat.plan:start"))
        XCTAssertTrue(messages.contains("heartbeat.plan:done"))
        XCTAssertEqual(messages.filter { $0 == "heartbeat.prefetch:ok" }.count, 2)
        XCTAssertTrue(messages.contains { $0.hasPrefix("heartbeat.pick:channel=recall,reason=") })
        XCTAssertTrue(messages.contains { $0.hasPrefix("heartbeat.coldstart:off") })
        await rig.engine.stop()
    }

    // MARK: 短名单换候选 / 池子降级

    func testShortlistFallsThroughToNextCandidate() async {
        let candidates = hbNewCandidates(count: 8)
        let signals = HeartbeatSignals(
            downloads: [DatedTrack(track: HeartbeatFixtures.track("old", title: "老歌", artist: "旧歌手"),
                                   at: HeartbeatFixtures.baseNow.addingTimeInterval(-86_400))],
            now: HeartbeatFixtures.baseNow)
        let rig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat, signals: signals,
                                         searchDefault: candidates, oldShare: 0.0)
        await rig.streams.fail([candidates[0]])
        await rig.start()
        let ready = await rig.waitForUpcoming(2)
        XCTAssertTrue(ready)

        // 第 1 个候选试流失败 → 换 shortlist 下一个；第 2 首仍跳过失败的 new0，取 new2。
        let picks = await hbChannels(rig, count: 2)
        XCTAssertEqual(picks.count, 2)
        XCTAssertEqual(picks[0].0.id, candidates[1].id, "shortlist 第 1 个试流失败 → 换下一个候选")
        XCTAssertEqual(picks[0].1?.channel, .recall)
        XCTAssertEqual(picks[1].0.id, candidates[2].id, "失败候选仍被跳过后取再下一个")
        let calls = await rig.streams.calls
        XCTAssertEqual(Array(calls.prefix(2)), [candidates[0].id, candidates[1].id],
                       "先试失败的 new0，再试 new1（成功）")
        let messages = rig.diagnostics.messages
        XCTAssertEqual(messages.filter { $0 == "heartbeat.prefetch:failed" }.count, 2)
        XCTAssertEqual(messages.filter { $0 == "heartbeat.prefetch:ok" }.count, 2)
        await rig.engine.stop()
    }

    func testPoolFallsThroughToNextPoolWhenAllCandidatesFail() async {
        let c1 = HeartbeatFixtures.track("c1", title: "新歌", artist: "候选歌手一")
        let c2 = HeartbeatFixtures.track("c2", title: "新歌", artist: "候选歌手二")
        let c3 = HeartbeatFixtures.track("c3", title: "新歌", artist: "候选歌手三")
        let hot1 = HeartbeatFixtures.track("hot1", title: "热一", artist: "热歌手甲")
        let hot2 = HeartbeatFixtures.track("hot2", title: "热二", artist: "热歌手乙")
        // 下载一首不可播的歌（时长 30 < 45）用于非冷启动 + topArtists=[旧歌手]；旧爱/资料库池因此为空。
        let signals = HeartbeatSignals(
            downloads: [DatedTrack(track: HeartbeatFixtures.track("old", title: "老歌", artist: "旧歌手",
                                                                 duration: 30),
                                   at: HeartbeatFixtures.baseNow.addingTimeInterval(-86_400))],
            now: HeartbeatFixtures.baseNow)
        let rig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat, signals: signals,
                                         hotChart: [hot1, hot2],
                                         searchDefault: [c1, c2, c3], oldShare: 0.0)
        await rig.streams.fail([c1, c2, c3])
        await rig.start()
        let ready = await rig.waitForUpcoming(2)
        XCTAssertTrue(ready)

        let picks = await hbChannels(rig, count: 2)
        XCTAssertEqual(picks.map(\.0.id), [hot1.id, hot2.id],
                       "recall 池候选全部试流失败 → 降级到热榜池")
        XCTAssertEqual(picks.map { $0.1?.channel }, [.hot, .hot])
        XCTAssertEqual(picks[0].1?.reasonText, "热歌榜第 1 名")
        let calls = await rig.streams.calls
        XCTAssertTrue(Array(calls.prefix(3)) == [c1.id, c2.id, c3.id],
                      "先试完 recall shortlist（3 个全失败）再进下一池")
        XCTAssertTrue(calls.contains(hot1.id))
        let messages = rig.diagnostics.messages
        XCTAssertEqual(messages.filter { $0 == "heartbeat.prefetch:failed" }.count, 6,
                       "两轮 lookahead 各试 3 个失败候选")
        XCTAssertTrue(messages.contains("heartbeat.prefetch:ok"))
        await rig.engine.stop()
    }

    // MARK: 每次规划读取滑杆设置（不缓存，T5）

    func testOldShareIsReadOnEveryPlanWithoutCaching() async {
        let candidates = hbNewCandidates()
        let rig = await hbMakeShareRig(share: 0.0)
        await rig.start()
        _ = await rig.waitForUpcoming(2)
        let first = await rig.consumeNext()
        XCTAssertEqual(first?.pick?.channel, .recall)

        // 等第 3 首（position 3）以 0 滑杆规划好（仍新），再把滑杆切到 0.6：
        // 之后第 4 首（position 4）的规划应立刻读到 0.6 → 旧爱通道。
        let plannedThird = await rig.waitUntil {
            await rig.engine.upcoming.contains { $0.track.id == candidates[2].id }
        }
        XCTAssertTrue(plannedThird, "position 3 已按 0.0 规划为新")
        await rig.settings.set(0.6)

        let second = await rig.consumeNext()
        XCTAssertEqual(second?.pick?.channel, .recall, "position 2 仍新")
        let third = await rig.consumeNext()
        XCTAssertEqual(third?.pick?.channel, .recall, "position 3 在 0.6 下仍为新")
        let fourth = await rig.consumeNext()
        XCTAssertEqual(fourth?.pick?.channel, .oldLove, "改滑杆后下一次规划即生效（position 4 → 旧）")
        XCTAssertEqual(fourth?.track.id, hbOldTracks()[0].id)
        let reads = await rig.settings.reads
        XCTAssertGreaterThanOrEqual(reads, 4, "每次 makePick 都读 settings.heartbeatOldShare()（不缓存）")
        await rig.engine.stop()
    }

    // MARK: 慢路径 in-flight 复用（并发 next 只做一次现场算）

    func testConcurrentNextCallsReuseInFlightSlowPath() async {
        let c1 = HeartbeatFixtures.track("c1", title: "新歌", artist: "候选歌手一")
        let c2 = HeartbeatFixtures.track("c2", title: "新歌", artist: "候选歌手二")
        let timing = HeartbeatTiming(planDelay: .milliseconds(5),
                                     fallbackWait: .milliseconds(150),
                                     livePlanBudget: .seconds(1),
                                     lookaheadBudget: .seconds(4),
                                     candidateResolve: .seconds(3),
                                     planAttempts: 4, lookahead: 2)
        let rig = await HeartbeatTestRig(queue: [hbSeed, hbListA], index: 0, mode: .heartbeat,
                                         hotFailure: .offline, searchDefault: [c1, c2],
                                         timing: timing)
        await rig.streams.setSlowFirstCalls(1, delay: .seconds(10))
        await rig.start()

        // 两次 next 并发（如曲终与用户下一首重叠）：慢路径 in-flight 复用 → 同一结果、只现场算一次。
        async let firstCall = rig.engine.nextTrackForPlayback(reason: .trackEnded)
        async let secondCall = rig.engine.nextTrackForPlayback(reason: .userNext)
        let firstTrack = await firstCall
        let secondTrack = await secondCall
        XCTAssertEqual(firstTrack?.id, c1.id)
        XCTAssertEqual(secondTrack?.id, c1.id, "慢路径 in-flight 复用：后到调用共用同一结果")
        let calls = await rig.streams.calls
        XCTAssertEqual(calls.count, 2, "旧规划试流 1 次（被取消）+ 一次现场算；不重复现场算")
        let snapshot = await rig.snapshot()
        XCTAssertEqual(snapshot.currentPick?.track.id, c1.id)
        XCTAssertNil(snapshot.notice)
        await rig.engine.stop()
    }

    // MARK: 用户意图保护：现场算期间手点 → 不返回迟到 pick、不置 currentPick

    func testManualTapDuringLivePlanDiscardsStalePick() async {
        let c1 = HeartbeatFixtures.track("c1", title: "新歌", artist: "候选歌手一")
        let c2 = HeartbeatFixtures.track("c2", title: "新歌", artist: "候选歌手二")
        let timing = HeartbeatTiming(planDelay: .milliseconds(5),
                                     fallbackWait: .milliseconds(80),
                                     livePlanBudget: .seconds(1),
                                     lookaheadBudget: .seconds(4),
                                     candidateResolve: .seconds(3),
                                     planAttempts: 4, lookahead: 2)
        let rig = await HeartbeatTestRig(queue: [hbSeed, hbListA], index: 0, mode: .heartbeat,
                                         hotFailure: .offline, searchDefault: [c1, c2],
                                         timing: timing)
        // 初始规划第 1 次试流慢到被取消；现场算（第 2 次试流）卡在闸上，供测试插入「用户手点」。
        await rig.streams.setSlowFirstCalls(1, delay: .seconds(10))
        await rig.streams.gate(call: 2)
        await rig.start()

        let nextTask = Task { await rig.engine.nextTrackForPlayback(reason: .userNext) }
        let atGate = await rig.waitUntil { await rig.streams.gatedCallReached }
        XCTAssertTrue(atGate, "进入现场算并卡在候选试流")

        // 现场算期间用户手点 listB（整列队列）→ 新曲起播 + adoptSeed。
        await rig.playback.playQueue([hbSeed, hbListA, hbListB], tapped: hbListB)
        let adopted = await rig.waitUntil { await rig.engine.seed?.id == hbListB.id }
        XCTAssertTrue(adopted, "手点后 adoptSeed 自愈")
        await rig.streams.openGate()

        let stale = await nextTask.value
        XCTAssertNil(stale, "现场算期间用户手点 → 不把迟到 pick 返回给 PlaybackEngine")
        let snapshot = await rig.snapshot()
        XCTAssertNil(snapshot.currentPick, "迟到 pick 不置 currentPick（新曲不挂旧理由）")
        let seed = await rig.engine.seed
        XCTAssertEqual(seed?.id, hbListB.id, "seed 仍为用户手点的曲")
        let current = await rig.engine.currentTrack
        XCTAssertEqual(current?.id, hbListB.id, "当前曲仍为用户手点的曲（未被迟到 pick 顶掉）")
        XCTAssertTrue(rig.diagnostics.contains("heartbeat.mode:on"))
        await rig.engine.stop()
    }

    // MARK: 会话跟踪上限（sessionPlayed ≤200 / recentTracks ≤20 / recentArtists ≤20）

    func testSessionTrackingCaps() async {
        let rig = await HeartbeatTestRig(queue: [hbSeed], mode: .repeatAll)
        await rig.start()
        for index in 0..<210 {
            let track = HeartbeatFixtures.track("cap\(index)", title: "歌\(index)",
                                                artist: "歌手\(index % 30)")
            await rig.playback.playQueue([track], tapped: track)
            let observed = await rig.waitUntil(timeoutMs: 1_000) {
                await rig.engine.currentTrack?.id == track.id
            }
            XCTAssertTrue(observed, "第 \(index) 首起播被观察到")
        }
        let sessionPlayed = await rig.engine.sessionPlayed
        let recentTracks = await rig.engine.recentTracks
        let recentArtists = await rig.engine.recentArtists
        XCTAssertEqual(sessionPlayed.count, HeartbeatPolicies.sessionPlayedLimit, "sessionPlayed ≤ 200")
        XCTAssertEqual(recentTracks.count, HeartbeatPolicies.artistWindowSize, "recentTracks ≤ 20")
        XCTAssertEqual(recentArtists.count, HeartbeatPolicies.artistWindowSize, "recentArtists ≤ 20")
        XCTAssertTrue(sessionPlayed.contains(TrackID(platform: "qq", raw: "cap209")))
        XCTAssertFalse(sessionPlayed.contains(TrackID(platform: "qq", raw: "seed")), "超限后最旧被裁掉")
        XCTAssertEqual(recentTracks.last?.id, TrackID(platform: "qq", raw: "cap209"))
        XCTAssertEqual(recentArtists.last, HeartbeatProfileRules.primarySinger(recentTracks.last!))
        await rig.engine.stop()
    }

    // MARK: 快速连点「下一首」：各 pop 一条 upcoming（不复用同一条）

    func testRapidNextCallsConsumeTwoDistinctUpcomingPicks() async {
        let rig = await hbMakeShareRig(share: 0.0)
        await rig.start()
        let ready = await rig.waitForUpcoming(2)
        XCTAssertTrue(ready)
        let candidates = hbNewCandidates()
        let before = await rig.engine.upcoming
        XCTAssertEqual(before.map(\.track.id), [candidates[0].id, candidates[1].id])

        // 两次 next 紧挨着（模拟快速连点/曲终与点下一首重叠）：各拿一首不同曲，upcoming 各少一条。
        async let firstCall = rig.engine.nextTrackForPlayback(reason: .userNext)
        async let secondCall = rig.engine.nextTrackForPlayback(reason: .userNext)
        let firstTrack = await firstCall
        let secondTrack = await secondCall
        let tracks: [DisplayedTrack] = [firstTrack, secondTrack].compactMap { $0 }
        XCTAssertEqual(tracks.count, 2)
        let trackIDs = Set(tracks.map { $0.id })
        XCTAssertEqual(trackIDs, Set([candidates[0].id, candidates[1].id]),
                       "两次 next 返回两首不同曲（各消费一条 upcoming）")
        let after = await rig.engine.upcoming
        XCTAssertTrue(after.isEmpty, "upcoming 两条都被消费")
        let events = await rig.playback.sentEvents
        XCTAssertTrue(events.isEmpty, "provider 本身不直接发送播放事件（由 PlaybackEngine 派发）")
        await rig.engine.stop()
    }

    // MARK: S2-4 惩罚全通道（旧爱/歌单/热榜/资料库）

    func testPenaltyAppliesToOldLovePlaylistHotLibraryChannels() async {
        let bad = HeartbeatFixtures.track("bad", title: "同曲", artist: "坏歌手")
        let bad2 = HeartbeatFixtures.track("bad2", title: "同曲", artist: "坏歌手")
        let bad3 = HeartbeatFixtures.track("bad3", title: "同曲", artist: "坏歌手")
        let good = HeartbeatFixtures.track("good", title: "同曲", artist: "好歌手")
        let dummy = HeartbeatFixtures.track("dummy", title: "占位", artist: "坏歌手")
        let dislikeBadArtist: [(DisplayedTrack, String?)] = [(dummy, "坏歌手")]

        // 1) 旧爱池：坏歌手原始分更高（3 首 vs 1 首），×0.15 后应让位给好歌手。
        let oldSignals = HeartbeatSignals(
            downloads: [bad, bad2, bad3].map {
                DatedTrack(track: $0, at: HeartbeatFixtures.baseNow.addingTimeInterval(-86_400))
            },
            favorites: [DatedTrack(track: good, at: HeartbeatFixtures.baseNow.addingTimeInterval(-86_400))],
            now: HeartbeatFixtures.baseNow)
        let oldControl = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat,
                                                signals: oldSignals, oldShare: 0.0)
        await oldControl.start()
        _ = await oldControl.waitForUpcoming(1)
        let oldControlPick = await oldControl.consumeNext()
        XCTAssertEqual(oldControlPick?.track.id, bad.id, "无 dislike 时旧爱池坏歌手分数最高")
        XCTAssertEqual(oldControlPick?.pick?.channel, .oldLove)
        await oldControl.engine.stop()

        let oldRig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat,
                                            signals: oldSignals, oldShare: 0.0,
                                            preDislikes: dislikeBadArtist)
        await oldRig.start()
        _ = await oldRig.waitForUpcoming(1)
        let oldPick = await oldRig.consumeNext()
        XCTAssertEqual(oldPick?.track.id, good.id, "旧爱池也过 penalty：不感兴趣歌手 ×0.15")
        XCTAssertEqual(oldPick?.pick?.channel, .oldLove)
        await oldRig.engine.stop()

        // 2) 导入歌单池：两首同意象同标题，只有歌手不同；dislike 坏歌手后好歌手胜出。
        let playlistSignals = HeartbeatSignals(
            imports: [HeartbeatImportSignal(track: bad, playlistName: "歌单A", at: HeartbeatFixtures.baseNow),
                      HeartbeatImportSignal(track: good, playlistName: "歌单A", at: HeartbeatFixtures.baseNow)],
            now: HeartbeatFixtures.baseNow)
        let playlistControl = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat,
                                                     signals: playlistSignals, oldShare: 0.0)
        await playlistControl.start()
        _ = await playlistControl.waitForUpcoming(1)
        let playlistControlPick = await playlistControl.consumeNext()
        XCTAssertEqual(playlistControlPick?.track.id, bad.id, "无 dislike 时歌单池按原序取 bad")
        XCTAssertEqual(playlistControlPick?.pick?.channel, .playlist)
        await playlistControl.engine.stop()

        let playlistRig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat,
                                                 signals: playlistSignals, oldShare: 0.0,
                                                 preDislikes: dislikeBadArtist)
        await playlistRig.start()
        _ = await playlistRig.waitForUpcoming(1)
        let playlistPick = await playlistRig.consumeNext()
        XCTAssertEqual(playlistPick?.track.id, good.id, "歌单池也过 penalty：不感兴趣歌手 ×0.15")
        XCTAssertEqual(playlistPick?.pick?.channel, .playlist)
        XCTAssertEqual(playlistPick?.pick?.reason, .playlist)
        XCTAssertEqual(playlistPick?.pick?.detail, "歌单A")
        await playlistRig.engine.stop()

        // 3) 热榜池：空信号冷启动；坏歌手排第 1、好歌手排第 2；dislike 坏歌手后好歌手胜出且保留官方名次 2。
        let hotChart = [bad, good]
        let hotControl = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat, hotChart: hotChart)
        await hotControl.start()
        _ = await hotControl.waitForUpcoming(1)
        let hotControlPick = await hotControl.consumeNext()
        XCTAssertEqual(hotControlPick?.track.id, bad.id)
        XCTAssertEqual(hotControlPick?.pick?.chartRank, 1)
        await hotControl.engine.stop()

        let hotRig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat, hotChart: hotChart,
                                            preDislikes: dislikeBadArtist)
        await hotRig.start()
        _ = await hotRig.waitForUpcoming(1)
        let hotPick = await hotRig.consumeNext()
        XCTAssertEqual(hotPick?.track.id, good.id, "热榜池也过 penalty：不感兴趣歌手 ×0.15")
        XCTAssertEqual(hotPick?.pick?.channel, .hot)
        XCTAssertEqual(hotPick?.pick?.reason, .hot)
        XCTAssertEqual(hotPick?.pick?.chartRank, 2, "T9：过滤后仍用官方原序名次")
        XCTAssertEqual(hotPick?.pick?.detail, "2")
        XCTAssertEqual(hotPick?.pick?.reasonText, "热歌榜第 2 名")
        let hotCalls = await hotRig.hot.calls
        let hotForces = await hotRig.hot.forces
        XCTAssertGreaterThanOrEqual(hotCalls, 1)
        XCTAssertEqual(hotForces, Array(repeating: false, count: hotForces.count),
                       "热榜只经 loadChartSongs(force: false)")
        await hotRig.engine.stop()

        // 4) 资料库兜底：全部候选 1 小时前听过（旧爱池 48h 内跳过），热榜失败；库兜底允许重播听过的并过 penalty。
        let playedAt = HeartbeatFixtures.baseNow.addingTimeInterval(-3_600)
        let librarySignals = HeartbeatSignals(
            downloads: [bad, bad2].map { DatedTrack(track: $0, at: HeartbeatFixtures.baseNow) },
            favorites: [DatedTrack(track: good, at: HeartbeatFixtures.baseNow)],
            plays: [bad, bad2, good].map {
                HeartbeatPlayEvent(track: $0, startedAt: playedAt, listenedSeconds: 200, completed: true)
            },
            now: HeartbeatFixtures.baseNow)
        let libraryControl = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat,
                                                    signals: librarySignals, hotFailure: .offline,
                                                    oldShare: 0.0)
        await libraryControl.start()
        _ = await libraryControl.waitForUpcoming(1)
        let libraryControlPick = await libraryControl.consumeNext()
        XCTAssertEqual(libraryControlPick?.track.id, bad.id, "无 dislike 时库兜底按原始分取 bad")
        XCTAssertEqual(libraryControlPick?.pick?.channel, .library)
        await libraryControl.engine.stop()

        let libraryRig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat,
                                                signals: librarySignals, hotFailure: .offline,
                                                oldShare: 0.0, preDislikes: dislikeBadArtist)
        await libraryRig.start()
        _ = await libraryRig.waitForUpcoming(1)
        let libraryPick = await libraryRig.consumeNext()
        XCTAssertEqual(libraryPick?.track.id, good.id, "资料库兜底也过 penalty（含不感兴趣歌手与 seen7d）")
        XCTAssertEqual(libraryPick?.pick?.channel, .library)
        XCTAssertEqual(libraryPick?.pick?.reason, .favorite)
        await libraryRig.engine.stop()
    }

    // MARK: S2-8 冷启动：热榜 + 官方名次 + 阈值接管 + 唯一来源

    func testColdStartPicksFromHotChartWithOfficialRankAfterFiltering() async {
        let disliked = HeartbeatFixtures.track("hotX", title: "热榜一", artist: "热歌手一")
        let first = HeartbeatFixtures.track("hotA", title: "热榜二", artist: "热歌手二")
        let second = HeartbeatFixtures.track("hotB", title: "热榜三", artist: "热歌手三")
        let third = HeartbeatFixtures.track("hotC", title: "热榜四", artist: "热歌手四")
        let hotChart = [disliked, first, second, third]
        let rig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat, hotChart: hotChart,
                                         preDislikes: [(disliked, "热歌手一")])
        await rig.start()
        let ready = await rig.waitForUpcoming(1)
        XCTAssertTrue(ready)

        let picks = await hbChannels(rig, count: 2)
        XCTAssertEqual(picks.count, 2)
        XCTAssertEqual(picks[0].0.id, first.id, "冷启动先热榜；被过滤掉的第 1 名不占位")
        XCTAssertEqual(picks[0].1?.channel, .hot)
        XCTAssertEqual(picks[0].1?.reason, .hot)
        XCTAssertEqual(picks[0].1?.chartRank, 2, "T9：官方原序名次（过滤前 index+1）")
        XCTAssertEqual(picks[0].1?.reasonText, "热歌榜第 2 名")
        XCTAssertEqual(picks[1].0.id, second.id)
        XCTAssertEqual(picks[1].1?.chartRank, 3)
        XCTAssertEqual(picks[1].1?.reasonText, "热歌榜第 3 名")

        let forces = await rig.hot.forces
        XCTAssertTrue(forces.allSatisfy { $0 == false }, "只用发现页当日缓存（force:false）")
        let messages = rig.diagnostics.messages
        XCTAssertTrue(messages.contains("heartbeat.coldstart:on"))
        XCTAssertTrue(messages.contains { $0.hasPrefix("heartbeat.pick:channel=hot,reason=hot,score=") })
        await rig.engine.stop()
    }

    func testColdStartDoesNotUseSeedSingerBeforeHot() async {
        let hot1 = HeartbeatFixtures.track("cs1", title: "热一", artist: "热歌手甲")
        let hot2 = HeartbeatFixtures.track("cs2", title: "热二", artist: "热歌手乙")
        let seedSongs = [
            HeartbeatFixtures.track("seedA", title: "种子候选甲", artist: "种子歌手"),
            HeartbeatFixtures.track("seedB", title: "种子候选乙", artist: "种子歌手"),
        ]
        let rig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat, hotChart: [hot1, hot2],
                                         searchDefault: seedSongs)
        await rig.start()
        _ = await rig.waitForUpcoming(2)
        let requestsWhileHot = await rig.search.requests
        XCTAssertTrue(requestsWhileHot.isEmpty, "热榜能填满 lookahead 时不触发召回搜索（seed 歌手不抢先）")
        let picks = await hbChannels(rig, count: 2)
        XCTAssertEqual(picks.map(\.0.id), [hot1.id, hot2.id], "画像空先热榜，不用种子歌手先搜")
        XCTAssertEqual(picks.map { $0.1?.channel }, [.hot, .hot])
        await rig.engine.stop()

        // 热榜空 → 才退到 seed 歌手召回。
        let fallbackRig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat,
                                                 hotChart: [], searchDefault: seedSongs)
        await fallbackRig.start()
        _ = await fallbackRig.waitForUpcoming(1)
        let fallbackPick = await fallbackRig.consumeNext()
        XCTAssertEqual(fallbackPick?.track.id, seedSongs[0].id)
        XCTAssertEqual(fallbackPick?.pick?.channel, .recall)
        let fallbackRequests = await fallbackRig.search.requests
        XCTAssertFalse(fallbackRequests.isEmpty)
        XCTAssertTrue(fallbackRequests.allSatisfy { $0.text == "种子歌手" },
                      "画像空且有 seed：召回词先加 seed 主歌手")
        await fallbackRig.engine.stop()
    }

    func testColdStartThresholdTakesOverAfterThreeClosedPlays() async {
        let hotTracks = [
            HeartbeatFixtures.track("th1", title: "热一", artist: "热歌手甲"),
            HeartbeatFixtures.track("th2", title: "热二", artist: "热歌手乙"),
        ]
        let listeners = HeartbeatFixtures.track("listen", title: "听众曲", artist: "听众")
        let recalled = [
            HeartbeatFixtures.track("rec1", title: "召回一", artist: "听众"),
            HeartbeatFixtures.track("rec2", title: "召回二", artist: "听众歌手乙"),
        ]
        let twoPlays = HeartbeatSignals(
            plays: [
                HeartbeatPlayEvent(track: listeners, startedAt: HeartbeatFixtures.baseNow.addingTimeInterval(-7_200),
                                   listenedSeconds: 200, completed: true),
                HeartbeatPlayEvent(track: listeners, startedAt: HeartbeatFixtures.baseNow.addingTimeInterval(-3_600),
                                   listenedSeconds: 200, completed: true),
            ],
            now: HeartbeatFixtures.baseNow)
        let threePlays = HeartbeatSignals(
            plays: twoPlays.plays + [
                HeartbeatPlayEvent(track: listeners, startedAt: HeartbeatFixtures.baseNow.addingTimeInterval(-100),
                                   listenedSeconds: 200, completed: true),
            ],
            now: HeartbeatFixtures.baseNow)

        let rig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat,
                                         signals: twoPlays, hotChart: hotTracks,
                                         searchResponses: ["听众": recalled])
        await rig.start()
        _ = await rig.waitForUpcoming(2)
        // 初始两首热榜已按 2 条播放事件（冷启动）预取；在消费第 1 首前写入第 3 条关闭事件 →
        // 之后的重规划读到的 signals 已是 3 条 → 非冷启动（coldstart:off），由画像召回接管。
        await rig.signals.set(threePlays)
        let firstPick = await rig.consumeNext()
        XCTAssertEqual(firstPick?.track.id, hotTracks[0].id, "2 条关闭播放事件仍冷启动（初始预取为热榜）")
        XCTAssertEqual(firstPick?.pick?.channel, .hot)

        let refilled = await rig.waitUntil {
            await rig.engine.upcoming.contains { $0.track.id == recalled[0].id }
        }
        XCTAssertTrue(refilled, "阈值后重规划走画像召回")
        let secondPick = await rig.consumeNext()
        XCTAssertEqual(secondPick?.track.id, hotTracks[1].id, "第二首是阈值前已预取的热榜")
        let thirdPick = await rig.consumeNext()
        XCTAssertEqual(thirdPick?.track.id, recalled[0].id, "阈值后由画像召回接管")
        XCTAssertEqual(thirdPick?.pick?.channel, .recall)
        XCTAssertNotEqual(thirdPick?.pick?.reason, .hot)
        let messages = rig.diagnostics.messages
        XCTAssertTrue(messages.contains("heartbeat.coldstart:on"))
        XCTAssertTrue(messages.contains("heartbeat.coldstart:off"))
        await rig.engine.stop()
    }

    // MARK: 召回查询词 / 搜索不写历史 / 收集顺序确定（priorIndex）

    func testRecallQueriesFollowContract() async {
        let rig = await hbMakeShareRig(share: 0.0)
        let invalidSearches = [
            DatedKeyword(keyword: "带 空格", at: HeartbeatFixtures.baseNow),
            DatedKeyword(keyword: "短", at: HeartbeatFixtures.baseNow),
            DatedKeyword(keyword: "这是一个超过十二个字的关键词", at: HeartbeatFixtures.baseNow),
        ]
        // 1) topArtists(4) + 有效搜索词 → 去重后取前 3（搜索历史只取第一条 2..12 无空白）。
        let profile4 = HeartbeatProfile(topArtists: ["歌手甲", "歌手乙", "歌手丙", "歌手丁"])
        let signals4 = HeartbeatSignals(
            searches: invalidSearches + [DatedKeyword(keyword: "有效词", at: HeartbeatFixtures.baseNow)],
            now: HeartbeatFixtures.baseNow)
        let queries4 = await rig.engine.recallQueries(profile: profile4, signals: signals4)
        XCTAssertEqual(queries4, ["歌手甲", "歌手乙", "歌手丙"], "topArtists ≤4 + 搜索词 → 去重后取前 3")

        // 2) topArtists 只有 1 个 → 带上第一条有效搜索词；非法词（空格/太短/太长）跳过。
        let profile1 = HeartbeatProfile(topArtists: ["歌手甲"])
        let queries1 = await rig.engine.recallQueries(profile: profile1, signals: signals4)
        XCTAssertEqual(queries1, ["歌手甲", "有效词"])

        let plainSignals = HeartbeatSignals(searches: invalidSearches, now: HeartbeatFixtures.baseNow)
        let plainQueries = await rig.engine.recallQueries(profile: profile1, signals: plainSignals)
        XCTAssertEqual(plainQueries, ["歌手甲"], "非法搜索词（空格/太短/太长）不进查询")

        let duplicateSignals = HeartbeatSignals(
            searches: [DatedKeyword(keyword: "歌手甲", at: HeartbeatFixtures.baseNow)],
            now: HeartbeatFixtures.baseNow)
        let deduped = await rig.engine.recallQueries(profile: profile1, signals: duplicateSignals)
        XCTAssertEqual(deduped, ["歌手甲"], "查询词去重")
        await rig.engine.stop()

        // 3) topArtists 为空且有 seed：先加 seed 主歌手（seed 由 activate 取当前曲）；再拼有效搜索词。
        let empty = HeartbeatSignals(now: HeartbeatFixtures.baseNow)
        let emptyRig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat, signals: empty)
        await emptyRig.start()
        let emptyProfile = HeartbeatProfile()
        let seedQueries = await emptyRig.engine.recallQueries(profile: emptyProfile, signals: empty)
        XCTAssertEqual(seedQueries, ["种子歌手"], "无 topArtists 且有 seed → seed 主歌手先入查询")

        let withHint = HeartbeatSignals(
            searches: [DatedKeyword(keyword: "有效词", at: HeartbeatFixtures.baseNow)],
            now: HeartbeatFixtures.baseNow)
        let seedAndHint = await emptyRig.engine.recallQueries(profile: emptyProfile, signals: withHint)
        XCTAssertEqual(seedAndHint, ["种子歌手", "有效词"])
        await emptyRig.engine.stop()
    }

    func testRecallSearchDoesNotWriteHistoryAndKeepsQueryOrder() async {
        // 两个查询：q1（歌手甲，慢 80ms）→ X；q2（关键词，快）→ Y。X/Y 特征对称，只有 priorIndex 不同。
        // 固定按查询顺序收池 → X 在池首（priorIndex 0）胜出；若按完成顺序收池 → Y 会赢。
        let x = HeartbeatFixtures.track("qx", title: "同曲名", artist: "歌手乙")
        let y = HeartbeatFixtures.track("qy", title: "同曲名", artist: "歌手丙")
        let signals = HeartbeatSignals(
            downloads: [DatedTrack(track: HeartbeatFixtures.track("d1", title: "老歌", artist: "歌手甲"),
                                   at: HeartbeatFixtures.baseNow.addingTimeInterval(-86_400))],
            searches: [DatedKeyword(keyword: "关键词", at: HeartbeatFixtures.baseNow.addingTimeInterval(-60))],
            now: HeartbeatFixtures.baseNow)
        let rig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat, signals: signals,
                                         searchResponses: ["歌手甲": [x], "关键词": [y]], oldShare: 0.0)
        await rig.search.setDelay(.milliseconds(80), for: "歌手甲")
        await rig.start()
        let ready = await rig.waitForUpcoming(1)
        XCTAssertTrue(ready)

        let requests = await rig.search.requests
        XCTAssertEqual(Set(requests.map(\.text)), Set(["歌手甲", "关键词"]))
        for request in requests {
            XCTAssertFalse(request.recordHistory, "心动召回不写搜索历史（E7）")
            XCTAssertEqual(request.scope, .all)
            XCTAssertEqual(request.page, 1)
            XCTAssertEqual(request.limit, HeartbeatPolicies.recallSearchLimit)
        }

        let first = await rig.consumeNext()
        XCTAssertEqual(first?.track.id, x.id, "收集顺序按查询顺序固定（X 是 q1，priorIndex 0）")
        XCTAssertEqual(first?.pick?.channel, .recall)
        let second = await rig.consumeNext()
        XCTAssertEqual(second?.track.id, y.id)
        let score1 = first?.pick?.score ?? 0
        let score2 = second?.pick?.score ?? 0
        XCTAssertEqual(score1 - score2, HeartbeatPolicies.priorStep * HeartbeatPolicies.weightPrior,
                       accuracy: 1e-9, "priorIndex 确定：0 vs 1 的 prior 分差")
        await rig.engine.stop()
    }

    // MARK: 候选排除：已在队列（含未播尾巴）

    func testQueuedTracksAreExcluded() async {
        let queued = HeartbeatFixtures.track("queued", title: "新歌", artist: "排队歌手")
        let old = hbOldTracks(count: 2)
        let signals = HeartbeatSignals(
            downloads: [queued, old[0], old[1]].map {
                DatedTrack(track: $0, at: HeartbeatFixtures.baseNow.addingTimeInterval(-86_400))
            },
            favorites: [DatedTrack(track: queued, at: HeartbeatFixtures.baseNow.addingTimeInterval(-86_400))],
            now: HeartbeatFixtures.baseNow)
        let candidates = [queued] + hbNewCandidates(count: 6)
        let rig = await HeartbeatTestRig(queue: [hbSeed, queued], index: 0, mode: .heartbeat,
                                         signals: signals, searchDefault: candidates, oldShare: 0.0)
        await rig.start()
        let ready = await rig.waitForUpcoming(2)
        XCTAssertTrue(ready)
        let upcoming = await rig.engine.upcoming
        XCTAssertFalse(upcoming.contains { $0.track.id == queued.id }, "队列里的歌不进 upcoming")
        let picks = await hbChannels(rig, count: 4)
        XCTAssertEqual(picks.count, 4)
        XCTAssertFalse(picks.contains { $0.0.id == queued.id }, "队列未播尾巴不进推荐")
        XCTAssertEqual(Set(picks.map(\.0.id)).count, 4)
        XCTAssertTrue(picks.allSatisfy { $0.1?.channel == .recall })
        await rig.engine.stop()
    }

    // MARK: S2-5 不感兴趣：dislikeCurrent / dislikeUpcoming / playNowUpcoming

    func testDislikeCurrentRecordsAndAdvancesToNextRecommendation() async {
        let signals = HeartbeatSignals(
            downloads: [DatedTrack(track: HeartbeatFixtures.track("old", title: "老歌", artist: "旧歌手"),
                                   at: HeartbeatFixtures.baseNow.addingTimeInterval(-86_400))],
            now: HeartbeatFixtures.baseNow)
        let candidates = hbNewCandidates(count: 8)
        let rig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat, signals: signals,
                                         searchDefault: candidates, oldShare: 0.0)
        await rig.start()
        _ = await rig.waitForUpcoming(2)
        let first = await rig.consumeNext()
        XCTAssertEqual(first?.track.id, candidates[0].id)
        _ = await rig.waitForUpcoming(1)

        await rig.engine.dislikeCurrent()
        let reachedNext = await rig.waitUntil {
            await rig.engine.currentTrack?.id == candidates[1].id
        }
        XCTAssertTrue(reachedNext, "不感兴趣当前曲 → 立即换下一推荐")
        let snapshot = await rig.snapshot()
        XCTAssertEqual(snapshot.currentPick?.track.id, candidates[1].id)
        XCTAssertEqual(snapshot.dislikedCount, 1)
        XCTAssertNil(snapshot.notice)
        let disliked = await rig.store.dislikedSongs()
        let dislikedArtists = await rig.store.dislikedArtists()
        XCTAssertEqual(disliked, Set([candidates[0].id]))
        XCTAssertEqual(dislikedArtists, Set(["新歌手1"]))
        let events = await rig.playback.sentEvents
        XCTAssertTrue(events.contains(.command(.next)), "dislikeCurrent 记录后经播放引擎「下一首」接续")
        XCTAssertTrue(rig.diagnostics.contains("heartbeat.dislike:track=\(candidates[0].id.key)"))
        await rig.engine.stop()
    }

    func testDislikeCurrentOnSeedWithEmptyUpcomingStillRecordsAndAdvances() async {
        let signals = HeartbeatSignals(
            downloads: [DatedTrack(track: HeartbeatFixtures.track("old", title: "老歌", artist: "旧歌手"),
                                   at: HeartbeatFixtures.baseNow.addingTimeInterval(-86_400))],
            now: HeartbeatFixtures.baseNow)
        let candidates = hbNewCandidates(count: 8)
        let slowPlan = HeartbeatTiming(planDelay: .milliseconds(120),
                                       fallbackWait: .milliseconds(600),
                                       livePlanBudget: .milliseconds(800),
                                       lookaheadBudget: .seconds(2),
                                       candidateResolve: .milliseconds(600),
                                       planAttempts: 4, lookahead: 2)
        let rig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat, signals: signals,
                                         searchDefault: candidates, oldShare: 0.0,
                                         timing: slowPlan)
        await rig.start()
        // 尚未规划出 upcoming 时对种子曲点不感兴趣。
        let pending = await rig.engine.upcoming
        XCTAssertTrue(pending.isEmpty, "planDelay 内 upcoming 仍空")
        await rig.engine.dislikeCurrent()
        let reached = await rig.waitUntil {
            await rig.engine.currentTrack?.id == candidates[0].id
        }
        XCTAssertTrue(reached, "种子曲不感兴趣也记录并换到下一推荐（慢路径/现场算）")
        let snapshot = await rig.snapshot()
        XCTAssertEqual(snapshot.dislikedCount, 1)
        XCTAssertEqual(snapshot.currentPick?.track.id, candidates[0].id)
        XCTAssertNil(snapshot.notice)
        let dislikedSongs = await rig.store.dislikedSongs()
        let dislikedArtists = await rig.store.dislikedArtists()
        XCTAssertEqual(dislikedSongs, Set([hbSeed.id]))
        XCTAssertEqual(dislikedArtists, Set(["种子歌手"]))
        await rig.engine.stop()
    }

    func testDislikeUpcomingRemovesBackfillsAndPlayNowUpcoming() async {
        let signals = HeartbeatSignals(
            downloads: [DatedTrack(track: HeartbeatFixtures.track("old", title: "老歌", artist: "旧歌手"),
                                   at: HeartbeatFixtures.baseNow.addingTimeInterval(-86_400))],
            now: HeartbeatFixtures.baseNow)
        let candidates = hbNewCandidates(count: 8)
        let rig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat, signals: signals,
                                         searchDefault: candidates, oldShare: 0.0)
        await rig.start()
        let ready = await rig.waitForUpcoming(2)
        XCTAssertTrue(ready)
        let before = await rig.engine.upcoming
        XCTAssertEqual(before.map(\.track.id), [candidates[0].id, candidates[1].id])

        // 即将播放行 ✕：移出 upcoming + 记录 + 补位；当前曲不被打断。
        let removed = before[1]
        await rig.engine.dislikeUpcoming(removed.track.id)
        let snapshotAfterRemove = await rig.snapshot()
        XCTAssertNil(snapshotAfterRemove.currentPick)
        XCTAssertEqual(snapshotAfterRemove.dislikedCount, 1)
        let currentAfterDislike = await rig.engine.currentTrack
        XCTAssertEqual(currentAfterDislike?.id, hbSeed.id, "upcoming 行不感兴趣不打断当前曲")
        let afterRemove = await rig.engine.upcoming
        XCTAssertFalse(afterRemove.contains { $0.track.id == removed.track.id })
        let refilled = await rig.waitForUpcoming(2)
        XCTAssertTrue(refilled, "补位规划填回 lookahead")
        let afterRefill = await rig.engine.upcoming
        XCTAssertFalse(afterRefill.contains { $0.track.id == removed.track.id })
        XCTAssertTrue(afterRefill.contains { $0.track.id == candidates[2].id },
                      "被移出曲与同歌手候选降权后由下一候选补位")
        let dislikedSongs = await rig.store.dislikedSongs()
        let dislikedArtists = await rig.store.dislikedArtists()
        XCTAssertEqual(dislikedSongs, Set([removed.track.id]))
        XCTAssertEqual(dislikedArtists, Set(["新歌手2"]))

        // 即将播放行「播放」：移出 upcoming → currentPick=该 pick → heartbeatAdvance。
        let target = afterRefill[1]
        await rig.engine.playNowUpcoming(target.track.id)
        let reached = await rig.waitUntil { await rig.engine.currentTrack?.id == target.track.id }
        XCTAssertTrue(reached)
        let snapshot = await rig.snapshot()
        XCTAssertEqual(snapshot.currentPick?.track.id, target.track.id)
        XCTAssertEqual(snapshot.currentPick?.reasonText, target.reasonText)
        let remaining = await rig.engine.upcoming
        XCTAssertFalse(remaining.contains { $0.track.id == target.track.id }, "点播的 pick 不再留在 upcoming")
        let playbackState = await rig.playback.snapshot()
        let queue = playbackState.queue?.items ?? []
        XCTAssertEqual(queue.filter { $0.id == target.track.id }.count, 1, "队尾只追加一次")
        let events = await rig.playback.sentEvents
        XCTAssertTrue(events.contains(.heartbeatAdvance(target.track)), "点播走 heartbeatAdvance")
        await rig.engine.stop()
    }

    func testDislikedArtistDemotedAndTwoDislikesReduceArtistInNextPicks() async {
        let hotArtist = "热门歌手"
        let otherArtist = "其他歌手"
        let oldHot = [
            HeartbeatFixtures.track("oldHot1", title: "老歌", artist: hotArtist),
            HeartbeatFixtures.track("oldHot2", title: "老歌", artist: hotArtist),
            HeartbeatFixtures.track("oldHot3", title: "老歌", artist: hotArtist),
        ]
        let h1 = HeartbeatFixtures.track("h1", title: "新歌", artist: hotArtist)
        let h2 = HeartbeatFixtures.track("h2", title: "新歌", artist: hotArtist)
        let o1 = HeartbeatFixtures.track("o1", title: "新歌", artist: otherArtist)
        let o2 = HeartbeatFixtures.track("o2", title: "新歌", artist: otherArtist)
        let signals = HeartbeatSignals(
            downloads: oldHot.map {
                DatedTrack(track: $0, at: HeartbeatFixtures.baseNow.addingTimeInterval(-86_400))
            },
            now: HeartbeatFixtures.baseNow)
        let candidates = [h1, o1, h2, o2]
        let rig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat, signals: signals,
                                         searchDefault: candidates, oldShare: 0.0)
        await rig.start()
        _ = await rig.waitForUpcoming(2)

        // 原始分：热门歌手（画像亲和）> 其他歌手；第 1 首应为热门歌手，第 2 首是已预取的热门歌手。
        let first = await rig.consumeNext()
        XCTAssertEqual(first?.track.id, h1.id)
        XCTAssertEqual(first?.pick?.track.artists, [hotArtist])
        _ = await rig.waitForUpcoming(2)
        let prefetched = await rig.engine.upcoming
        XCTAssertEqual(prefetched.map(\.track.id), [h2.id, o1.id],
                       "第 2 首已预取为 热门歌手；再下一首已被惩罚让位给其他歌手")

        // 第 1 次不感兴趣（h1）→ 热门歌手 ×0.15；消费已预取的 h2；随后重规划让位给其他歌手。
        await rig.engine.dislikeCurrent()
        let reachedH2 = await rig.waitUntil { await rig.engine.currentTrack?.id == h2.id }
        XCTAssertTrue(reachedH2, "第 1 次不感兴趣 → 消费第 2 首（热门歌手）")
        _ = await rig.waitForUpcoming(1)
        await rig.engine.dislikeCurrent()
        let reachedOther = await rig.waitUntil {
            let current = await rig.engine.currentTrack
            return current?.artists == [otherArtist]
        }
        XCTAssertTrue(reachedOther, "点 2 次同类后，下一次推荐让位给其它歌手")
        let third = await rig.engine.currentPick
        XCTAssertEqual(third?.track.id, o1.id)
        XCTAssertEqual(third?.channel, .recall)
        let count = await rig.engine.dislikedCount()
        let songs = await rig.store.dislikedSongs()
        let artists = await rig.store.dislikedArtists()
        XCTAssertEqual(count, 2)
        XCTAssertEqual(songs, Set([h1.id, h2.id]))
        XCTAssertEqual(artists, Set([hotArtist]))
        await rig.engine.stop()
    }

    func testRestoreNotInterestedClearsAndAllowsArtistAgain() async {
        let hotArtist = "热门歌手"
        let otherArtist = "其他歌手"
        let oldHot = [
            HeartbeatFixtures.track("oldHot1", title: "老歌", artist: hotArtist),
            HeartbeatFixtures.track("oldHot2", title: "老歌", artist: hotArtist),
        ]
        let h1 = HeartbeatFixtures.track("h1", title: "新歌", artist: hotArtist)
        let h2 = HeartbeatFixtures.track("h2", title: "新歌", artist: hotArtist)
        let o1 = HeartbeatFixtures.track("o1", title: "新歌", artist: otherArtist)
        let o2 = HeartbeatFixtures.track("o2", title: "新歌", artist: otherArtist)
        let signals = HeartbeatSignals(
            downloads: oldHot.map {
                DatedTrack(track: $0, at: HeartbeatFixtures.baseNow.addingTimeInterval(-86_400))
            },
            now: HeartbeatFixtures.baseNow)
        let candidates = [h1, o1, h2, o2]
        let rig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat, signals: signals,
                                         searchDefault: candidates, oldShare: 0.0,
                                         preDislikes: [(h1, hotArtist)])
        await rig.start()
        // 必须等**首轮 lookahead 排满**（upcoming = [o1, o2]）再消费第一首：
        // 若在 o1 刚入 upcoming 时就消费，补位规划会按「当前曲 o1 的歌手」避开 o2，重排成 [h2, o2]，
        // 后面 second/third 的顺序断言偶发失败（run100 logic；WSL 可复现）。排满后 o1 弹出时 o2 已在队，
        // 补位只会把 h2 接在后面 → [o2, h2] 稳定。
        let ready = await rig.waitForUpcoming(2)
        XCTAssertTrue(ready, "首轮 lookahead 应排满 2 首（[o1, o2]）")

        // 预置不感兴趣歌曲 h1 + 歌手 热门歌手：h2 被 ×0.15，第一首让位给其他歌手。
        let first = await rig.consumeNext()
        XCTAssertEqual(first?.track.id, o1.id)
        XCTAssertEqual(first?.pick?.track.artists, [otherArtist])
        // 等补位规划把 [o2, h2] 排好再恢复：否则恢复时 upcoming 只有 [o2]，恢复/补位重排会按
        // 「不感兴趣已清空」重排成 [h1, h2]（或 [h2, o2]），顺序断言偶发失败（run100 logic）。
        _ = await rig.waitForUpcoming(2)
        let countBefore = await rig.engine.dislikedCount()
        XCTAssertEqual(countBefore, 1)

        await rig.engine.restoreNotInterested()
        let countAfter = await rig.engine.dislikedCount()
        let storeSongs = await rig.store.dislikedSongs()
        let storeArtists = await rig.store.dislikedArtists()
        let snapshotAfter = await rig.snapshot()
        XCTAssertEqual(countAfter, 0)
        XCTAssertTrue(storeSongs.isEmpty, "恢复清空 dislikedSongs")
        XCTAssertTrue(storeArtists.isEmpty, "恢复清空 dislikedArtists")
        XCTAssertEqual(snapshotAfter.dislikedCount, 0)
        XCTAssertTrue(rig.diagnostics.contains("heartbeat.restore:count=1"))

        // 恢复后：已计划的 upcoming 消费完（o2 → h2），热门歌手回到推荐（不再被 ×0.15 / 不再硬排除）。
        let second = await rig.consumeNext()
        XCTAssertEqual(second?.track.id, o2.id)
        let third = await rig.consumeNext()
        XCTAssertEqual(third?.track.artists, [hotArtist], "恢复后热门歌手回到推荐")
        XCTAssertEqual(third?.track.id, h2.id)
        let fourth = await rig.consumeNext()
        XCTAssertEqual(fourth?.track.id, h1.id, "恢复后 h1 不再被硬排除（原始分最高）")
        XCTAssertEqual(fourth?.pick?.reason, .artist)
        XCTAssertEqual(fourth?.pick?.detail, hotArtist)
        await rig.engine.stop()
    }

    // MARK: T1 手动点歌 adoptSeed / 退出重进

    func testManualTapAdoptsSeedAndNextIsStillRecommendation() async {
        let rig = await hbMakeShareRig(share: 0.0)
        await rig.start()
        _ = await rig.waitForUpcoming(2)
        let queue = [hbSeed, hbListA, hbListB]
        let initialSeed = await rig.engine.seed
        XCTAssertEqual(initialSeed?.id, hbSeed.id)

        // 用户点行 = 整列队列，当前项 = 所点行（listB）；旧队列保留、未播尾巴（listA）跳过。
        await rig.playback.playQueue(queue, tapped: hbListB)
        let adopted = await rig.waitUntil { await rig.engine.seed?.id == hbListB.id }
        XCTAssertTrue(adopted, "手动点歌 adoptSeed：seed=该曲")
        let snapshot = await rig.snapshot()
        XCTAssertNil(snapshot.currentPick, "手点曲不造假理由")
        let queueAfterTap = await rig.playback.snapshot().queue?.items ?? []
        XCTAssertEqual(queueAfterTap.map(\.id), [hbSeed.id, hbListA.id, hbListB.id], "整列队列保留")
        let currentAfterTap = await rig.engine.currentTrack
        XCTAssertEqual(currentAfterTap?.id, hbListB.id)

        // 重规划：旧 upcoming 清掉，新候选排除队列/已播；下一首仍是推荐。
        let refilled = await rig.waitForUpcoming(1)
        XCTAssertTrue(refilled)
        let upcoming = await rig.engine.upcoming
        let queueIDs = Set(queue.map(\.id))
        XCTAssertFalse(upcoming.contains { queueIDs.contains($0.track.id) }, "推荐排除队列（含未播尾巴）")
        let next = await rig.consumeNext()
        XCTAssertNotNil(next)
        XCTAssertFalse(queueIDs.contains(next!.track.id))
        XCTAssertEqual(next?.pick?.track.id, next?.track.id)
        let seedAfterNext = await rig.engine.seed
        XCTAssertEqual(seedAfterNext?.id, hbListB.id, "推荐消费不改 seed")
        let finalQueue = await rig.playback.snapshot().queue?.items ?? []
        XCTAssertEqual(Array(finalQueue.prefix(3)).map(\.id), [hbSeed.id, hbListA.id, hbListB.id],
                       "旧前缀逐项不变（只追加）")
        XCTAssertEqual(finalQueue.last?.id, next?.track.id)
        await rig.engine.stop()
    }

    func testLeaveAndReenterHeartbeatKeepsQueueAndReseedsCurrent() async {
        let rig = await hbMakeShareRig(share: 0.0)
        await rig.start()
        _ = await rig.waitForUpcoming(2)

        await rig.playback.send(.command(.setMode(.repeatAll)))
        let left = await rig.waitUntil { await rig.engine.snapshot().isActive == false }
        XCTAssertTrue(left, "退出心动（mode 非 heartbeat）→ deactivate")
        let afterLeave = await rig.snapshot()
        XCTAssertFalse(afterLeave.isActive)
        XCTAssertNil(afterLeave.currentPick)
        XCTAssertTrue(afterLeave.upcoming.isEmpty)
        XCTAssertNil(afterLeave.notice)
        XCTAssertFalse(afterLeave.isPlanning)
        let seedAfterLeave = await rig.engine.seed
        XCTAssertNil(seedAfterLeave)
        let queueAfterLeave = await rig.playback.snapshot().queue?.items ?? []
        XCTAssertEqual(queueAfterLeave.map(\.id), [hbSeed.id], "退出不动队列/不结束当前曲")
        let currentAfterLeave = await rig.engine.currentTrack
        XCTAssertEqual(currentAfterLeave?.id, hbSeed.id)

        await rig.playback.send(.command(.setMode(.heartbeat)))
        let reentered = await rig.waitUntil { await rig.engine.snapshot().isActive }
        XCTAssertTrue(reentered, "重新进入心动 → activate")
        let seedAfterReenter = await rig.engine.seed
        XCTAssertEqual(seedAfterReenter?.id, hbSeed.id, "重进 seed=当前曲")
        let afterReenter = await rig.snapshot()
        XCTAssertNil(afterReenter.currentPick)
        _ = await rig.waitForUpcoming(1)
        let next = await rig.consumeNext()
        XCTAssertNotNil(next)
        XCTAssertEqual(next?.pick?.channel, .recall)
        let messages = rig.diagnostics.messages
        XCTAssertEqual(messages.filter { $0 == "heartbeat.mode:on" }.count, 2)
        XCTAssertEqual(messages.filter { $0 == "heartbeat.mode:off" }.count, 1)
        await rig.engine.stop()
    }

    // MARK: T11 回退：列表下一项 / 末尾 / 单曲重播 / 无源；不静默停、不 wrap

    func testFallbackListOrderKeepsNoticeAndDoesNotAdoptSeed() async {
        let rig = await HeartbeatTestRig(queue: [hbSeed, hbListA], index: 0, mode: .heartbeat,
                                         hotFailure: .offline)
        await rig.start()
        await rig.pressNext()
        let current = await rig.engine.currentTrack
        XCTAssertEqual(current?.id, hbListA.id, "列表有下一项 → 回退到列表下一首")
        let snapshot = await rig.snapshot()
        XCTAssertEqual(snapshot.notice, HeartbeatCopy.fallbackListOrder, "回退提示保留（不静默）")
        XCTAssertNil(snapshot.currentPick, "回退列表项不是推荐（不造假理由）")
        XCTAssertTrue(snapshot.isActive)
        let seed = await rig.engine.seed
        XCTAssertEqual(seed?.id, hbSeed.id, "回退到列表不 adoptSeed")
        let state = await rig.playback.snapshot()
        XCTAssertEqual(state.currentItem?.id, hbListA.id)
        XCTAssertEqual(state.startIntent, .userTap, "回退走原列表推进")
        let events = await rig.playback.sentEvents
        XCTAssertFalse(events.contains { if case .heartbeatAdvance = $0 { return true } else { return false } },
                       "回退不 heartbeatAdvance")
        XCTAssertTrue(rig.diagnostics.contains("heartbeat.fallback:list"))
        XCTAssertTrue(rig.diagnostics.contains("heartbeat.plan:empty"))
        _ = await rig.waitForPlanningIdle()
        let planningIdle = await rig.snapshot()
        XCTAssertFalse(planningIdle.isPlanning, "规划结束不无限转圈")
        XCTAssertEqual(planningIdle.notice, HeartbeatCopy.fallbackListOrder)

        // 恢复：热榜可用后，观察末尾 paused 触发重规划并补到候选 → 清回退提示（notice 生命周期）。
        let recover1 = HeartbeatFixtures.track("recoverHot1", title: "恢复热一", artist: "恢复歌手甲")
        let recover2 = HeartbeatFixtures.track("recoverHot2", title: "恢复热二", artist: "恢复歌手乙")
        await rig.hot.set([recover1, recover2])
        await rig.playback.update(phase: .paused, position: hbListA.duration,
                                  duration: hbListA.duration)
        let refilled = await rig.waitForUpcoming(2)
        XCTAssertTrue(refilled, "末尾 paused 观察触发重规划（T11）")
        // 慢 runner 上 re-plan 尾部（清 notice）晚于 upcoming 填充：先等规划真正结束，再等 notice 清空；
        // 4s/10s 都偶发不够（run #86、run #97 logic 抖动），给足 30s（绿时立返，不拖慢）。
        _ = await rig.waitForPlanningIdle(timeoutMs: 30_000)
        let noticeCleared = await rig.waitUntil(timeoutMs: 30_000) { await rig.engine.snapshot().notice == nil }
        XCTAssertTrue(noticeCleared, "补到候选后清回退提示")
        let recovered = await rig.engine.upcoming
        XCTAssertEqual(recovered.map(\.track.id), [recover1.id, recover2.id])
        await rig.engine.stop()
    }

    // MARK: 观察 .failed：置提示 + 重规划（不静默停、不无限转圈）

    func testObservedFailedPhaseSetsNoticeAndReplans() async {
        let rig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat, hotFailure: .offline)
        await rig.start()
        _ = await rig.waitForPlanningIdle()

        await rig.playback.update(phase: .failed(.noSource), position: 0, duration: hbSeed.duration)
        let noticed = await rig.waitUntil {
            await rig.engine.snapshot().notice == HeartbeatCopy.fallbackNoSource
        }
        XCTAssertTrue(noticed, "观察到 .failed → 置提示（不静默停）")
        XCTAssertEqual(rig.diagnostics.messages.filter { $0 == "heartbeat.fallback:none" }.count, 1)
        let idle = await rig.waitForPlanningIdle()
        XCTAssertTrue(idle)
        let afterIdle = await rig.snapshot()
        XCTAssertFalse(afterIdle.isPlanning, "重规划有界结束（不无限转圈）")
        XCTAssertEqual(afterIdle.notice, HeartbeatCopy.fallbackNoSource, "规划仍空 → 提示保留")
        XCTAssertTrue(afterIdle.isActive)

        // 同一失败态重复上报不重复触发。
        await rig.playback.update(phase: .failed(.noSource), position: 0, duration: hbSeed.duration)
        try? await Task.sleep(for: .milliseconds(50))
        let repeatedCount = rig.diagnostics.messages.filter { $0 == "heartbeat.fallback:none" }.count
        XCTAssertEqual(repeatedCount, 1, "重复 failed 更新不重复置提示/重规划")

        // 恢复 playing 后再次失败 → 视为新失败，重新重规划（仍不重复置提示，因为 notice 还在）。
        await rig.playback.update(phase: .playing, position: 0, duration: hbSeed.duration)
        await rig.playback.update(phase: .failed(.noSource), position: 0, duration: hbSeed.duration)
        _ = await rig.waitForPlanningIdle()
        let finalSnapshot = await rig.snapshot()
        XCTAssertEqual(finalSnapshot.notice, HeartbeatCopy.fallbackNoSource)
        await rig.engine.stop()
    }

    // MARK: 热榜 7 天内听过跳过（D-05 / C12 旧值；与 T4 seen7d ×0.15 的差异见汇报）

    func testHotSkipsTracksPlayedWithinSevenDays() async {
        let playedHot = HeartbeatFixtures.track("hotPlayed", title: "热一", artist: "热歌手甲")
        let freshHot = HeartbeatFixtures.track("hotFresh", title: "热二", artist: "热歌手乙")
        let listener = HeartbeatFixtures.track("hotListener", title: "听众", artist: "听众歌手")
        func coldSignals(daysAgo: Double) -> HeartbeatSignals {
            HeartbeatSignals(
                plays: [
                    HeartbeatPlayEvent(track: playedHot,
                                       startedAt: HeartbeatFixtures.baseNow.addingTimeInterval(-daysAgo * 86_400),
                                       listenedSeconds: 200, completed: true),
                    HeartbeatPlayEvent(track: listener,
                                       startedAt: HeartbeatFixtures.baseNow.addingTimeInterval(-100),
                                       listenedSeconds: 200, completed: true),
                ],
                now: HeartbeatFixtures.baseNow)
        }

        // 2 天前听过（< 7 天）→ 热榜跳过该曲，取官方第 2 名。
        let recentRig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat,
                                               signals: coldSignals(daysAgo: 2),
                                               hotChart: [playedHot, freshHot])
        await recentRig.start()
        _ = await recentRig.waitForUpcoming(1)
        let recentPick = await recentRig.consumeNext()
        XCTAssertEqual(recentPick?.track.id, freshHot.id, "热榜 7 天内听过跳过")
        XCTAssertEqual(recentPick?.pick?.chartRank, 2)
        XCTAssertEqual(recentPick?.pick?.reasonText, "热歌榜第 2 名")
        await recentRig.engine.stop()

        // 8 天前听过（≥ 7 天）→ 不再跳过，第 1 名可出。
        let oldRig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat,
                                            signals: coldSignals(daysAgo: 8),
                                            hotChart: [playedHot, freshHot])
        await oldRig.start()
        _ = await oldRig.waitForUpcoming(1)
        let oldPick = await oldRig.consumeNext()
        XCTAssertEqual(oldPick?.track.id, playedHot.id, "超过 7 天可再上热榜")
        XCTAssertEqual(oldPick?.pick?.chartRank, 1)
        await oldRig.engine.stop()
    }

    func testFallbackAtEndPausesWithoutWrapping() async {
        let rig = await HeartbeatTestRig(queue: [hbSeed, hbListA], index: 1, mode: .heartbeat,
                                         hotFailure: .offline)
        await rig.start()
        await rig.pressNext()
        let state = await rig.playback.snapshot()
        XCTAssertEqual(state.index, 1, "到末尾不回绕：index 仍在末尾")
        XCTAssertEqual(state.phase, .paused)
        XCTAssertEqual(state.currentItem?.id, hbListA.id)
        let snapshot = await rig.snapshot()
        XCTAssertEqual(snapshot.notice, HeartbeatCopy.fallbackAtEnd, "末尾停住必有提示")
        XCTAssertTrue(snapshot.isActive)
        XCTAssertNil(snapshot.currentPick)
        let seed = await rig.engine.seed
        XCTAssertEqual(seed?.id, hbListA.id, "start 时当前曲=列表末（listA）→ seed=listA；回退不 adoptSeed")
        let events = await rig.playback.sentEvents
        XCTAssertFalse(events.contains { if case .heartbeatAdvance = $0 { return true } else { return false } })
        XCTAssertTrue(rig.diagnostics.contains("heartbeat.fallback:end"))
        _ = await rig.waitForPlanningIdle()
        let planningIdle = await rig.snapshot()
        XCTAssertFalse(planningIdle.isPlanning)
        XCTAssertEqual(planningIdle.notice, HeartbeatCopy.fallbackAtEnd)
        let queueAfter = await rig.playback.snapshot().queue?.items ?? []
        XCTAssertEqual(queueAfter.map(\.id), [hbSeed.id, hbListA.id])
        await rig.engine.stop()
    }

    func testFallbackSingleTrackReplaysCurrentWithNotice() async {
        let rig = await HeartbeatTestRig(queue: [hbSeed], index: 0, mode: .heartbeat,
                                         hotFailure: .offline)
        await rig.start()
        await rig.pressNext()
        let state = await rig.playback.snapshot()
        XCTAssertEqual(state.index, 0)
        XCTAssertEqual(state.currentItem?.id, hbSeed.id, "单曲队列 → 重播当前（不空转）")
        let snapshot = await rig.snapshot()
        XCTAssertEqual(snapshot.notice, HeartbeatCopy.fallbackReplayCurrent, "重播有提示")
        XCTAssertNil(snapshot.currentPick)
        let events = await rig.playback.sentEvents
        XCTAssertTrue(events.contains(.heartbeatAdvance(hbSeed)), "单曲重播经 heartbeatAdvance(current)")
        let queue = state.queue?.items ?? []
        XCTAssertEqual(queue.map(\.id), [hbSeed.id], "重播不重复追加")
        XCTAssertTrue(rig.diagnostics.contains("heartbeat.fallback:replay"))
        _ = await rig.waitForPlanningIdle()
        let planningIdle = await rig.snapshot()
        XCTAssertFalse(planningIdle.isPlanning)
        XCTAssertEqual(planningIdle.notice, HeartbeatCopy.fallbackReplayCurrent)
        await rig.engine.stop()
    }

    func testFallbackNoSourceWithoutQueue() async {
        let rig = await HeartbeatTestRig(queue: [], mode: .heartbeat, hotFailure: .offline)
        await rig.start()
        await rig.playback.send(.command(.next))
        let snapshot = await rig.snapshot()
        XCTAssertEqual(snapshot.notice, HeartbeatCopy.fallbackNoSource, "无源也置提示（不静默）")
        XCTAssertFalse(snapshot.isActive)
        XCTAssertTrue(rig.diagnostics.contains("heartbeat.fallback:none"))
        await rig.engine.stop()
    }

    // MARK: 冷启动离线不造假热歌 + 不静默

    func testColdStartOfflineWithoutHotShowsNoticeAndDoesNotFakeHot() async {
        let rig = await HeartbeatTestRig(queue: [hbSeed, hbListA], index: 0, mode: .heartbeat,
                                         hotFailure: .offline)
        await rig.start()
        await rig.pressNext()
        let snapshot = await rig.snapshot()
        XCTAssertEqual(snapshot.notice, HeartbeatCopy.fallbackListOrder)
        XCTAssertNil(snapshot.currentPick, "离线不假装热歌（无假理由）")
        let current = await rig.engine.currentTrack
        XCTAssertEqual(current?.id, hbListA.id)
        XCTAssertTrue(rig.diagnostics.contains("heartbeat.coldstart:on"))
        await rig.engine.stop()
    }

    // MARK: T2 等待上限 / 现场算

    func testFallbackWaitBoundedThenLivePlanSucceeds() async {
        let c1 = HeartbeatFixtures.track("c1", title: "新歌", artist: "候选歌手一")
        let c2 = HeartbeatFixtures.track("c2", title: "新歌", artist: "候选歌手二")
        let c3 = HeartbeatFixtures.track("c3", title: "新歌", artist: "候选歌手三")
        let timing = HeartbeatTiming(planDelay: .milliseconds(5),
                                     fallbackWait: .milliseconds(120),
                                     livePlanBudget: .seconds(1),
                                     lookaheadBudget: .seconds(4),
                                     candidateResolve: .seconds(3),
                                     planAttempts: 4, lookahead: 2)
        let rig = await HeartbeatTestRig(queue: [hbSeed, hbListA], index: 0, mode: .heartbeat,
                                         hotFailure: .offline, searchDefault: [c1, c2, c3],
                                         timing: timing)
        // 第一次试流慢到被取消（计划挂住）；第二次（现场算）立刻成功。
        await rig.streams.setSlowFirstCalls(1, delay: .seconds(10))
        await rig.start()
        let startedAt = ContinuousClock().now
        let consumed = await rig.consumeNext()
        let elapsed = startedAt.duration(to: ContinuousClock().now)
        XCTAssertEqual(consumed?.track.id, c1.id, "等待到上限后现场算成功接上")
        XCTAssertEqual(consumed?.pick?.channel, .recall)
        XCTAssertLessThan(elapsed, .milliseconds(900),
                          "等待有上限：fallbackWait(120ms) 到点即转现场算，不干等 3s 候选预算")
        XCTAssertGreaterThanOrEqual(elapsed, .milliseconds(80))
        let snapshot = await rig.snapshot()
        XCTAssertNil(snapshot.notice)
        let calls = await rig.streams.calls
        XCTAssertGreaterThanOrEqual(calls.count, 2, "旧规划试流 + 现场算试流")
        XCTAssertEqual(calls.first, c1.id)
        // 现场算成功接上后，本轮规划收尾才写 plan:done；等 idle 再断言诊断。
        _ = await rig.waitForPlanningIdle()
        let messages = rig.diagnostics.messages
        XCTAssertTrue(messages.contains("heartbeat.prefetch:ok"))
        XCTAssertTrue(messages.contains("heartbeat.plan:done"))
        XCTAssertFalse(messages.contains { $0.hasPrefix("heartbeat.fallback:") })
        await rig.engine.stop()
    }

    func testFallbackWaitThenLivePlanFailureFallsBackToList() async {
        let c1 = HeartbeatFixtures.track("c1", title: "新歌", artist: "候选歌手一")
        let c2 = HeartbeatFixtures.track("c2", title: "新歌", artist: "候选歌手二")
        let timing = HeartbeatTiming(planDelay: .milliseconds(5),
                                     fallbackWait: .milliseconds(120),
                                     livePlanBudget: .milliseconds(700),
                                     lookaheadBudget: .seconds(4),
                                     candidateResolve: .seconds(3),
                                     planAttempts: 4, lookahead: 2)
        let rig = await HeartbeatTestRig(queue: [hbSeed, hbListA], index: 0, mode: .heartbeat,
                                         hotFailure: .offline, searchDefault: [c1, c2],
                                         timing: timing)
        // 旧规划与现场算的试流都慢到各自 deadline：总耗时有上限（fallbackWait + livePlanBudget），到点回列表。
        // 之后的补位规划（回退后）快失败，用来验证「不无限转圈 / 提示保留」。
        await rig.streams.setFailAll(true)
        await rig.streams.setSlowFirstCalls(2, delay: .seconds(10))
        await rig.start()
        let startedAt = ContinuousClock().now
        await rig.pressNext()
        let elapsed = startedAt.duration(to: ContinuousClock().now)
        let current = await rig.engine.currentTrack
        XCTAssertEqual(current?.id, hbListA.id, "现场算也失败 → 回列表下一项")
        let snapshot = await rig.snapshot()
        XCTAssertEqual(snapshot.notice, HeartbeatCopy.fallbackListOrder)
        XCTAssertLessThan(elapsed, .seconds(2), "等待有上限（120ms + livePlanBudget 700ms），不无限转圈")
        XCTAssertGreaterThanOrEqual(elapsed, .milliseconds(500), "确实等过现场算预算")
        XCTAssertTrue(rig.diagnostics.contains("heartbeat.fallback:list"))
        _ = await rig.waitForPlanningIdle()
        let idle = await rig.snapshot()
        XCTAssertFalse(idle.isPlanning)
        await rig.engine.stop()
    }

    // MARK: 启动幂等 / 恢复态 / 快照订阅

    func testStartIsIdempotentAndRestoresHeartbeatMode() async {
        let rig = await hbMakeShareRig(share: 1.0 / 3.0)
        let beforeStart = await rig.snapshot()
        XCTAssertEqual(beforeStart, .idle, "未启动前快照为 idle")
        await rig.start()
        await rig.engine.start() // 幂等
        let active = await rig.waitUntil { await rig.engine.snapshot().isActive }
        XCTAssertTrue(active, "初始快照 mode==heartbeat → 自动 activate")
        let seed = await rig.engine.seed
        XCTAssertEqual(seed?.id, hbSeed.id)
        let ready = await rig.waitForUpcoming(1)
        XCTAssertTrue(ready)
        let onCount = rig.diagnostics.messages.filter { $0 == "heartbeat.mode:on" }.count
        XCTAssertEqual(onCount, 1, "start 幂等只激活一次")
        await rig.engine.stop()

        // 初始非心动：start 不激活；观察到 mode 切到心跳才激活。
        let idleRig = await hbMakeShareRig(share: 0.0)
        let repeatRig = await HeartbeatTestRig(queue: [hbSeed], mode: .repeatAll,
                                               signals: hbShareSignals(), searchDefault: hbNewCandidates(),
                                               oldShare: 0.0)
        await repeatRig.start()
        try? await Task.sleep(for: .milliseconds(40))
        let stillInactive = await repeatRig.snapshot()
        XCTAssertFalse(stillInactive.isActive)
        XCTAssertTrue(stillInactive.upcoming.isEmpty)
        await repeatRig.playback.send(.command(.setMode(.heartbeat)))
        let becameActive = await repeatRig.waitUntil { await repeatRig.engine.snapshot().isActive }
        XCTAssertTrue(becameActive)
        let reseed = await repeatRig.engine.seed
        XCTAssertEqual(reseed?.id, hbSeed.id, "初次切心动 seed=当前曲")
        await repeatRig.engine.stop()
        await idleRig.engine.stop()
    }

    func testSnapshotUpdatesEmitCurrentAndTerminateCleanly() async {
        let rig = await HeartbeatTestRig(queue: [hbSeed], mode: .repeatAll,
                                         signals: hbShareSignals(), searchDefault: hbNewCandidates(),
                                         oldShare: 0.0)
        await rig.start()
        let stream = await rig.engine.updates()
        let box = SnapshotBox()
        let consumer = Task {
            for await snapshot in stream {
                await box.add(snapshot)
            }
        }
        let gotFirst = await rig.waitUntil { await box.count >= 1 }
        XCTAssertTrue(gotFirst)
        let first = await box.items.first
        XCTAssertEqual(first?.isActive, false, "updates 先发当前快照")
        let subscriberCount = await rig.engine.subscriberCount
        XCTAssertEqual(subscriberCount, 1)

        await rig.playback.send(.command(.setMode(.heartbeat)))
        let sawActive = await rig.waitUntil {
            let items = await box.items
            return items.contains { $0.isActive }
        }
        XCTAssertTrue(sawActive)
        await rig.playback.send(.command(.setMode(.repeatAll)))
        let sawInactiveAfter = await rig.waitUntil {
            let items = await box.items
            return items.contains { $0.isActive } && items.last?.isActive == false
        }
        XCTAssertTrue(sawInactiveAfter)
        consumer.cancel()
        let removed = await rig.waitUntil { await rig.engine.subscriberCount == 0 }
        XCTAssertTrue(removed, "订阅终止后清理 continuation")
        await rig.engine.stop()
    }

    // MARK: 诊断（只写；各类事件都写出）

    func testDiagnosticsCoverPickPlanPrefetchFallbackDislikeRestoreColdstartMode() async {
        let hot1 = HeartbeatFixtures.track("diagHot1", title: "热一", artist: "热歌手甲")
        let hot2 = HeartbeatFixtures.track("diagHot2", title: "热二", artist: "热歌手乙")
        let rig = await HeartbeatTestRig(queue: [hbSeed], mode: .heartbeat, hotChart: [hot1, hot2])
        await rig.start()
        _ = await rig.waitForUpcoming(1)
        // 等整轮规划收尾（plan:done/prefetch:ok 在循环收尾/候选成功后写），避免慢 runner 读到半截诊断。
        _ = await rig.waitForPlanningIdle()
        let first = await rig.consumeNext()
        XCTAssertEqual(first?.track.id, hot1.id)
        await rig.engine.dislikeCurrent()
        _ = await rig.waitUntil { await rig.engine.currentTrack?.id != hot1.id }
        await rig.engine.restoreNotInterested()
        await rig.playback.send(.command(.setMode(.repeatAll)))
        _ = await rig.waitUntil { await rig.engine.snapshot().isActive == false }

        let messages = rig.diagnostics.messages
        XCTAssertTrue(messages.contains("heartbeat.mode:on"))
        XCTAssertTrue(messages.contains("heartbeat.mode:off"))
        XCTAssertTrue(messages.contains("heartbeat.coldstart:on"))
        XCTAssertTrue(messages.contains("heartbeat.plan:start"))
        XCTAssertTrue(messages.contains("heartbeat.plan:done"))
        XCTAssertTrue(messages.contains("heartbeat.prefetch:ok"))
        XCTAssertTrue(messages.contains("heartbeat.pick:channel=hot,reason=hot,score=" +
                                        "\(HeartbeatEngine.scoreText(first?.pick?.score ?? 0)),track=\(hot1.id.key)"))
        XCTAssertTrue(messages.contains("heartbeat.dislike:track=\(hot1.id.key)"))
        XCTAssertTrue(messages.contains("heartbeat.restore:count=1"))
        await rig.engine.stop()

        // 回退与无源诊断在失败路径写出；prefetch:failed 由候选试流失败写出。
        let failingRig = await HeartbeatTestRig(queue: [hbSeed, hbListA], index: 0, mode: .heartbeat,
                                                hotFailure: .offline)
        await failingRig.start()
        await failingRig.pressNext()
        let failingMessages = failingRig.diagnostics.messages
        XCTAssertTrue(failingMessages.contains("heartbeat.fallback:list"))
        await failingRig.engine.stop()

        let noSourceRig = await HeartbeatTestRig(queue: [], mode: .heartbeat, hotFailure: .offline)
        await noSourceRig.start()
        await noSourceRig.playback.send(.command(.next))
        XCTAssertTrue(noSourceRig.diagnostics.contains("heartbeat.fallback:none"))
        await noSourceRig.engine.stop()
    }

    func testAllCandidatesFailPrefetchSkipsAndReportsFailure() async {
        let c1 = HeartbeatFixtures.track("c1", title: "新歌", artist: "候选歌手一")
        let c2 = HeartbeatFixtures.track("c2", title: "新歌", artist: "候选歌手二")
        let c3 = HeartbeatFixtures.track("c3", title: "新歌", artist: "候选歌手三")
        let signals = HeartbeatSignals(
            downloads: [DatedTrack(track: HeartbeatFixtures.track("old", title: "老歌", artist: "旧歌手",
                                                                 duration: 30),
                                   at: HeartbeatFixtures.baseNow.addingTimeInterval(-86_400))],
            now: HeartbeatFixtures.baseNow)
        let rig = await HeartbeatTestRig(queue: [hbSeed, hbListA], index: 0, mode: .heartbeat,
                                         signals: signals, searchDefault: [c1, c2, c3],
                                         streamFailAll: true, oldShare: 0.0)
        await rig.start()
        await rig.pressNext()
        let allRounds = await rig.waitUntil { await rig.streams.calls.count == 9 }
        XCTAssertTrue(allRounds, "三轮规划（初始/现场算/回退后补位）各试 shortlist 3 个")
        let idle = await rig.waitForPlanningIdle()
        XCTAssertTrue(idle)
        let snapshot = await rig.snapshot()
        XCTAssertEqual(snapshot.notice, HeartbeatCopy.fallbackListOrder, "候选全失败 → 回列表 + 提示")
        XCTAssertNil(snapshot.currentPick)
        let current = await rig.engine.currentTrack
        XCTAssertEqual(current?.id, hbListA.id)
        let messages = rig.diagnostics.messages
        let calls = await rig.streams.calls
        let failedCount = messages.filter { $0 == "heartbeat.prefetch:failed" }.count
        XCTAssertEqual(failedCount, calls.count, "每个试流失败都记诊断")
        // 三轮规划：初始规划（3）+ next 现场算（3）+ 回退列表后的补位规划（3）；每轮只试 shortlist(3)，不无限重试。
        XCTAssertEqual(calls.count, 9, "每轮最多试 shortlist(3) 个候选；共 3 轮，不无限重试")
        XCTAssertEqual(Set(calls), Set([c1.id, c2.id, c3.id]), "只试 shortlist 内候选")
        XCTAssertFalse(messages.contains("heartbeat.prefetch:ok"))
        await rig.engine.stop()
    }
}
