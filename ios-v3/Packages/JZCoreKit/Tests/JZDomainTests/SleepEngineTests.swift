import XCTest
import JZCore
@testable import JZDomain

/// 助眠引擎全事件表（S3-3/4/5/6/7/8/9；FR-SLEEP-002~008）：
/// 冷热层 / 准备失败 / 取消 / 关层包络 / 全关释放 owner / pause-resume / yield / applyPreset /
/// 定时 30s 淡出 / 暂停到点清 / 淡出中暂停 retained / 用户动作取消淡出 / 重置保留定时 /
/// reconcile 超时 / interruption / routeLost / 下载与 notice / asset changes / nowPlaying / 诊断。
///
/// 全部用假件 + 手动调度器 + 可控时钟：零真实等待、不联网、不碰 session/文件系统。
final class SleepEngineTests: XCTestCase {
    // MARK: - 辅助

    private func tap(_ rig: SleepTestRig, _ id: String) async {
        await rig.engine.toggleLayer(SleepSoundID(id))
    }

    private func setTimer(_ rig: SleepTestRig, _ minutes: Int?) async {
        await rig.engine.setTimer(minutes: minutes)
    }

    private func layerIDs(_ snapshot: SleepSnapshot) -> [String] {
        snapshot.layers.map { $0.id.rawValue }
    }

    private func assertVolume(_ rig: SleepTestRig, _ id: String, _ expected: Float,
                              accuracy: Float = 0.003,
                              file: StaticString = #filePath, line: UInt = #line) async {
        let actual = await rig.mixer.volume(of: SleepSoundID(id))
        guard let actual else {
            XCTFail("层 \(id) 没有已下发音量", file: file, line: line)
            return
        }
        XCTAssertEqual(actual, expected, accuracy: accuracy, file: file, line: line)
    }

    private func scheduledEndsAt(_ rig: SleepTestRig) async -> Date? {
        let timer = await rig.snapshot().timer
        guard case .scheduled(_, let endsAt) = timer else { return nil }
        return endsAt
    }

    private func fadingState(_ rig: SleepTestRig) async -> (minutes: Int, startedAt: Date, endsAt: Date)? {
        let timer = await rig.snapshot().timer
        guard case .fading(let minutes, let startedAt, let endsAt) = timer else { return nil }
        return (minutes, startedAt, endsAt)
    }

    // MARK: - 启动 / 快照流

    func testStartIsLazyIdempotentAndLoadsPresetsAndAssets() async {
        let custom = SleepFixtures.customPreset("p1", name: "雨夜加长",
                                                mix: SleepFixtures.mix([("heavy-rain", 0.7)]))
        let rig = await SleepTestRig(customPresets: [custom], downloaded: ["rain-on-window"])
        await rig.start()
        await rig.start() // 幂等

        let snap = await rig.snapshot()
        XCTAssertEqual(snap.categories.count, 8)
        XCTAssertEqual(snap.sounds.count, 84)
        XCTAssertEqual(snap.builtInPresets.count, 6)
        XCTAssertEqual(snap.customPresets.map { $0.id }, ["p1"])
        XCTAssertTrue(snap.layers.isEmpty)
        XCTAssertEqual(snap.phase, .idle)
        XCTAssertEqual(snap.timer, .none)
        XCTAssertNil(snap.notice)
        XCTAssertEqual(snap.levels.count, 84)
        XCTAssertTrue(snap.levels.values.allSatisfy { $0 == SleepPolicies.defaultLayerVolume })
        XCTAssertEqual(snap.assets.downloaded, ["rain-on-window"])

        let acquireCalls = await rig.arbiter.acquireCalls
        let releaseCalls = await rig.arbiter.releaseCalls
        let mixerCalls = await rig.mixer.calls
        let playableCalls = await rig.assets.playableCalls
        let refreshCalls = await rig.assets.refreshCalls
        let loadCalls = await rig.presets.loadCalls
        let updates = await rig.nowPlaying.updates
        let clearCount = await rig.nowPlaying.clearCount
        XCTAssertTrue(acquireCalls.isEmpty, "start 不得 acquire owner")
        XCTAssertTrue(releaseCalls.isEmpty)
        XCTAssertTrue(mixerCalls.isEmpty, "start 不得混音/取流")
        XCTAssertTrue(playableCalls.isEmpty)
        XCTAssertEqual(refreshCalls, 1)
        XCTAssertEqual(loadCalls, 1)
        XCTAssertTrue(updates.isEmpty, "start 不得写锁屏")
        XCTAssertEqual(clearCount, 0)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.start:presets=1,downloaded=1"),
                      "诊断: \(rig.diagnostics.messages)")
    }

    func testSnapshotStreamPublishesPreparingThenPlaying() async {
        let rig = await SleepTestRig()
        await rig.start()
        let stream = await rig.engine.updates()
        var iterator = stream.makeAsyncIterator()
        let initial = await iterator.next()
        XCTAssertEqual(initial?.phase, .idle)
        XCTAssertTrue(initial?.layers.isEmpty ?? false)

        let toggleTask = Task { await rig.engine.toggleLayer("heavy-rain") }
        var sawPreparing = false
        var sawPlaying = false
        for _ in 0..<10 {
            guard let next = await iterator.next() else { break }
            if next.layers.first?.phase == .preparing, next.phase == .preparing {
                sawPreparing = true
            }
            if next.layers.first?.phase == .playing, next.phase == .playing {
                sawPlaying = true
                break
            }
        }
        await toggleTask.value
        XCTAssertTrue(sawPreparing, "冷层应先发「准备中」快照（卡片 spinner），不假装在播")
        XCTAssertTrue(sawPlaying, "起播后发「播放中」快照")
    }

    // MARK: - 冷热层 / 准备 / 失败

    func testColdToggleAcquiresPreparesAndPlays() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "heavy-rain")

        let snap = await rig.snapshot()
        XCTAssertEqual(layerIDs(snap), ["heavy-rain"])
        XCTAssertEqual(snap.layers.first?.phase, .playing)
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(snap.level(for: "heavy-rain"), 0.7)
        XCTAssertNil(snap.notice)

        let acquireCalls = await rig.arbiter.acquireCalls
        let owner = await rig.arbiter.owner
        let releaseCalls = await rig.arbiter.releaseCalls
        let loadOrder = await rig.mixer.loadOrder
        let playOrder = await rig.mixer.playOrder
        let loadURLs = await rig.mixer.loadURLs
        let playableCalls = await rig.assets.playableCalls
        let playing = await rig.mixer.isPlaying("heavy-rain")
        let loaded = await rig.mixer.isLoaded("heavy-rain")
        let now = await rig.nowPlaying.lastUpdate
        XCTAssertEqual(acquireCalls, [.sleep])
        XCTAssertEqual(owner, .sleep)
        XCTAssertTrue(releaseCalls.isEmpty)
        XCTAssertEqual(playableCalls, ["heavy-rain"])
        XCTAssertEqual(loadOrder, ["heavy-rain"])
        XCTAssertEqual(playOrder, ["heavy-rain"])
        XCTAssertEqual(loadURLs["heavy-rain"], URL(fileURLWithPath: "/fake/sleep/heavy-rain.mp3"))
        XCTAssertTrue(loaded)
        XCTAssertTrue(playing)
        XCTAssertEqual(now?.title, SleepCopy.nowPlayingTitle)
        XCTAssertEqual(now?.artist, "大雨")
        XCTAssertEqual(now?.album, SleepCopy.nowPlayingLoop)
        XCTAssertEqual(now?.isPlaying, true)
        XCTAssertNil(now?.artworkURL)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.toggle:heavy-rain:on"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.prepare:ok:heavy-rain"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.asset:"), "资产诊断归 AssetStore，引擎不重复写")
    }

    func testToggleThreeLayersAddsThreeTrimVolumesAndSummary() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "heavy-rain")
        await tap(rig, "thunder")
        await tap(rig, "light-rain")

        let beforeFadeIn = await rig.snapshot()
        XCTAssertEqual(layerIDs(beforeFadeIn), ["light-rain", "heavy-rain", "thunder"], "快照层按目录顺序")
        XCTAssertEqual(beforeFadeIn.phase, .playing)

        await rig.advance(0.5) // 15 拍：三层包络都到 1
        let expected = 0.7 / Float(3).squareRoot()
        await assertVolume(rig, "light-rain", expected)
        await assertVolume(rig, "heavy-rain", expected)
        await assertVolume(rig, "thunder", expected)
        let now = await rig.nowPlaying.lastUpdate
        XCTAssertEqual(now?.artist, "大雨 + 雷声 + 细雨", "摘要按点开顺序")
        XCTAssertEqual(now?.isPlaying, true)
        // 稳定后节拍应停（省电）。
        let activeTickers = await rig.scheduler.activeTickerCount
        XCTAssertEqual(activeTickers, 0)
    }

    func testToggleSameLayerTwiceWhilePreparingCancelsPreparation() async {
        let rig = await SleepTestRig()
        await rig.start()
        await rig.mixer.gateNextLoad("heavy-rain")

        let first = Task { await rig.engine.toggleLayer("heavy-rain") }
        let reached = await rig.waitUntil { await rig.mixer.isGateReached("heavy-rain") }
        XCTAssertTrue(reached)

        var snap = await rig.snapshot()
        XCTAssertEqual(layerIDs(snap), ["heavy-rain"])
        XCTAssertEqual(snap.layers.first?.phase, .preparing)
        XCTAssertEqual(snap.phase, .preparing)

        // 准备中再点一次 → 取消（立即从快照消失、回 idle、释放 owner）。
        await tap(rig, "heavy-rain")
        snap = await rig.snapshot()
        XCTAssertTrue(snap.layers.isEmpty)
        XCTAssertEqual(snap.phase, .idle)
        let ownerAfterCancel = await rig.arbiter.owner
        let releaseCalls = await rig.arbiter.releaseCalls
        XCTAssertNil(ownerAfterCancel)
        XCTAssertEqual(releaseCalls, [.sleep])

        await rig.mixer.openGate("heavy-rain")
        await first.value

        let loaded = await rig.mixer.loaded
        let playOrder = await rig.mixer.playOrder
        let stopOrder = await rig.mixer.stopOrder
        let final = await rig.snapshot()
        XCTAssertTrue(loaded.isEmpty, "取消后不得留在 mixer")
        XCTAssertTrue(playOrder.isEmpty, "取消后不得起播")
        XCTAssertEqual(stopOrder, ["heavy-rain"], "已装载但被取消的层应被卸下")
        XCTAssertTrue(final.layers.isEmpty)
        XCTAssertNil(final.notice, "用户取消不是失败，不应有提示")
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.toggle:heavy-rain:on"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.toggle:heavy-rain:off"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.prepare:"), "取消不应记 prepare:ok/failed")
    }

    func testOfflineUndownloadedSetsOfflineNoticeWithoutMixerCalls() async {
        let rig = await SleepTestRig()
        await rig.start()
        await rig.assets.setOffline(true)
        await tap(rig, "heavy-rain")

        let snap = await rig.snapshot()
        XCTAssertTrue(snap.layers.isEmpty, "离线不得假装在播")
        XCTAssertEqual(snap.phase, .idle)
        XCTAssertEqual(snap.notice, SleepNotice(kind: .offline, message: FailureCopy.sleepOffline))
        XCTAssertEqual(snap.notice?.message, "现在没有网络，先下载才能听")
        XCTAssertTrue(snap.assets.downloaded.isEmpty)

        let loadOrder = await rig.mixer.loadOrder
        let playOrder = await rig.mixer.playOrder
        let acquireCalls = await rig.arbiter.acquireCalls
        let releaseCalls = await rig.arbiter.releaseCalls
        let owner = await rig.arbiter.owner
        let clearCount = await rig.nowPlaying.clearCount
        XCTAssertTrue(loadOrder.isEmpty, "离线未下载不应进 mixer")
        XCTAssertTrue(playOrder.isEmpty)
        XCTAssertEqual(acquireCalls, [.sleep])
        XCTAssertEqual(releaseCalls, [.sleep], "首层准备失败释放 owner")
        XCTAssertNil(owner)
        XCTAssertGreaterThanOrEqual(clearCount, 1)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.prepare:failed:heavy-rain:offline"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.notice:offline"))
    }

    func testSourceUnavailableNoticeAndFirstLayerFailureDoesNotResumeMusic() async {
        let rig = await SleepTestRig()
        await rig.start()
        await rig.arbiter.acquire(.music) // 音乐先占 owner（setup）
        await rig.assets.failPlayable("heavy-rain", .decodeFailed)
        await tap(rig, "heavy-rain")

        let snap = await rig.snapshot()
        XCTAssertTrue(snap.layers.isEmpty)
        XCTAssertEqual(snap.phase, .idle)
        XCTAssertEqual(snap.notice, SleepNotice(kind: .sourceUnavailable,
                                                message: FailureCopy.sleepSourceUnavailable))
        XCTAssertEqual(snap.notice?.message, "这个环境音暂时取不到，稍后再试")

        let acquireCalls = await rig.arbiter.acquireCalls
        let releaseCalls = await rig.arbiter.releaseCalls
        let owner = await rig.arbiter.owner
        XCTAssertEqual(acquireCalls, [.music, .sleep], "失败后不得自动 acquire(.music) 恢复音乐")
        XCTAssertEqual(releaseCalls, [.sleep])
        XCTAssertNil(owner, "首层准备失败后不占 owner（音乐被暂停但不自动恢复）")
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.prepare:failed:heavy-rain:source"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.notice:sourceUnavailable"))
    }

    func testMixerLoadFailureSetsLoadNotice() async {
        let rig = await SleepTestRig()
        await rig.start()
        await rig.mixer.setLoadFailure("heavy-rain", .decodeFailed)
        await tap(rig, "heavy-rain")

        let snap = await rig.snapshot()
        XCTAssertTrue(snap.layers.isEmpty)
        XCTAssertEqual(snap.phase, .idle)
        XCTAssertEqual(snap.notice, SleepNotice(kind: .audioUnavailable,
                                                message: FailureCopy.sleepLoadFailed("大雨")))
        XCTAssertEqual(snap.notice?.message, "「大雨」没准备好，稍后再试")
        let playOrder = await rig.mixer.playOrder
        XCTAssertTrue(playOrder.isEmpty, "装载失败不得起播")
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.prepare:failed:heavy-rain:load"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.notice:audioUnavailable"))
    }

    func testMixerPlayFailureDuringPrepareSetsStartNotice() async {
        let rig = await SleepTestRig()
        await rig.start()
        await rig.mixer.setPlayFailure("heavy-rain", .decodeFailed)
        await tap(rig, "heavy-rain")

        let snap = await rig.snapshot()
        XCTAssertTrue(snap.layers.isEmpty)
        XCTAssertEqual(snap.phase, .idle)
        XCTAssertEqual(snap.notice, SleepNotice(kind: .audioUnavailable,
                                                message: FailureCopy.sleepStartFailed))
        XCTAssertEqual(snap.notice?.message, "声音没能启动，点一下重试")
        let loaded = await rig.mixer.loaded
        let stopOrder = await rig.mixer.stopOrder
        let owner = await rig.arbiter.owner
        XCTAssertTrue(loaded.isEmpty, "起播失败后应把已装载层卸下")
        XCTAssertEqual(stopOrder, ["heavy-rain"])
        XCTAssertNil(owner)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.prepare:failed:heavy-rain:start"))
    }

    func testPrepareFailureWithOtherLayerPlayingKeepsOwnerAndLayer() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "heavy-rain")
        await rig.advance(0.5)
        await rig.assets.failPlayable("thunder", .decodeFailed)
        await tap(rig, "thunder")

        let snap = await rig.snapshot()
        XCTAssertEqual(layerIDs(snap), ["heavy-rain"])
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(snap.notice?.kind, .sourceUnavailable)
        let owner = await rig.arbiter.owner
        let releaseCalls = await rig.arbiter.releaseCalls
        XCTAssertEqual(owner, .sleep)
        XCTAssertTrue(releaseCalls.isEmpty, "仍有层在播时不得释放 owner")
        let playing = await rig.mixer.isPlaying("heavy-rain")
        XCTAssertTrue(playing)
        await assertVolume(rig, "heavy-rain", 0.7)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.prepare:failed:thunder:source"))
    }

    func testNoticePersistsUntilDismissedOrRetrySucceeds() async {
        let rig = await SleepTestRig()
        await rig.start()
        await rig.assets.failPlayable("heavy-rain", .decodeFailed)
        await tap(rig, "heavy-rain")
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.notice?.kind, .sourceUnavailable)

        // 不 4s 自动消失：时间前进后提示仍在。
        await rig.advance(10)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.notice?.kind, .sourceUnavailable)

        // 关闭提示。
        await rig.engine.dismissNotice()
        snap = await rig.snapshot()
        XCTAssertNil(snap.notice)

        // 再失败一次 → 重试成功可清除。
        await tap(rig, "heavy-rain")
        snap = await rig.snapshot()
        XCTAssertEqual(snap.notice?.kind, .sourceUnavailable)
        await rig.assets.clearPlayableFailures()
        await tap(rig, "heavy-rain")
        snap = await rig.snapshot()
        XCTAssertNil(snap.notice, "重试成功应清除播放类提示")
        XCTAssertEqual(layerIDs(snap), ["heavy-rain"])
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(rig.diagnostics.count(prefix: "sleep.prepare:ok:"), 1)
    }

    // MARK: - 关层包络 / 全关

    func testToggleOffFadesEnvelopeToZeroThenStops() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "heavy-rain")
        await rig.advance(0.5)
        await assertVolume(rig, "heavy-rain", 0.7)

        await tap(rig, "heavy-rain") // off
        var snap = await rig.snapshot()
        XCTAssertTrue(snap.layers.isEmpty, "关层后立即从快照消失（包络在引擎内部收尾）")
        XCTAssertEqual(snap.phase, .playing, "尾音还在淡出，未回 idle")
        let stopBefore = await rig.mixer.stopOrder
        XCTAssertTrue(stopBefore.isEmpty, "包络未到 0 不得 stop 节点")
        let clearCount = await rig.nowPlaying.clearCount
        XCTAssertGreaterThanOrEqual(clearCount, 1, "全关立即清锁屏")

        // 0.2s = 6 拍 → envelope = 1 - 6/15 = 0.6 → 音量 0.42；仍在淡出中。
        await rig.advance(0.2)
        await assertVolume(rig, "heavy-rain", 0.42)
        let stopMid = await rig.mixer.stopOrder
        XCTAssertTrue(stopMid.isEmpty)
        let loadedMid = await rig.mixer.loaded
        XCTAssertTrue(loadedMid.contains("heavy-rain"))

        // 再 0.3s 走完 15 拍 → envelope 0 → stop；回 idle、释放 owner、清锁屏。
        await rig.advance(0.3)
        let stopAfter = await rig.mixer.stopOrder
        let loadedAfter = await rig.mixer.loaded
        let owner = await rig.arbiter.owner
        let releaseCalls = await rig.arbiter.releaseCalls
        snap = await rig.snapshot()
        XCTAssertEqual(stopAfter, ["heavy-rain"])
        XCTAssertTrue(loadedAfter.isEmpty)
        XCTAssertEqual(snap.phase, .idle)
        XCTAssertTrue(snap.layers.isEmpty)
        XCTAssertNil(owner)
        XCTAssertEqual(releaseCalls, [.sleep])
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.stop:idle"))
    }

    func testToggleOffLastLayerReleasesOwnerClearsNowPlayingAndKeepsTimer() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        let endsAt = await scheduledEndsAt(rig)
        XCTAssertNotNil(endsAt)

        await tap(rig, "waves") // off last layer
        await rig.advance(0.5)  // 包络收尾 → idle
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .idle)
        XCTAssertEqual(snap.timer, .scheduled(minutes: 1, endsAt: endsAt ?? .distantPast),
                       "全关不取消已排期定时")
        let owner = await rig.arbiter.owner
        let releaseCalls = await rig.arbiter.releaseCalls
        let pending = await rig.scheduler.pendingTimerCount
        XCTAssertNil(owner)
        XCTAssertEqual(releaseCalls, [.sleep])
        XCTAssertEqual(pending, 1)
        XCTAssertEqual(rig.diagnostics.count(prefix: "sleep.stop:idle"), 1)

        // 到点但已无层：只清定时，不淡出、不置 retained。
        await rig.advance(60)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.timer, .none)
        XCTAssertEqual(snap.phase, .idle)
        let stopAllCount = await rig.mixer.stopAllCount
        XCTAssertEqual(stopAllCount, 0, "空层到点不推进淡出")
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.timer:fired"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.fade:start"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.stop:retained"))
        let pendingAfter = await rig.scheduler.pendingTimerCount
        XCTAssertEqual(pendingAfter, 0)
    }

    // MARK: - 定时 / 30s 淡出 / retained

    func testRetainedAfterTimerFirstTapResumesWithoutReload() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await assertVolume(rig, "waves", 0.7)
        await setTimer(rig, 1)
        let scheduled = await scheduledEndsAt(rig)
        await rig.advance(60)
        await rig.advance(30)

        var snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .retainedAfterTimer)
        XCTAssertEqual(layerIDs(snap), ["waves"], "定时停后层保留")
        XCTAssertEqual(snap.timer, .none)
        XCTAssertEqual(snap.levels["waves"], 0.7, "音量保留")
        let stopAllCount = await rig.mixer.stopAllCount
        let owner = await rig.arbiter.owner
        let releaseCalls = await rig.arbiter.releaseCalls
        let clearCount = await rig.nowPlaying.clearCount
        let loadOrderAfterStop = await rig.mixer.loadOrder
        XCTAssertEqual(stopAllCount, 1)
        XCTAssertNil(owner)
        XCTAssertEqual(releaseCalls, [.sleep])
        XCTAssertGreaterThanOrEqual(clearCount, 1)
        XCTAssertEqual(loadOrderAfterStop, ["waves"], "重排/停止不重新装载")
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.fade:done"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.stop:retained"))

        // 定时停后点一下（任意层）→ 恢复保留混音，不重新取流/装载；包络从 0 淡入。
        await tap(rig, "waves")
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(layerIDs(snap), ["waves"])
        let ownerAfter = await rig.arbiter.owner
        let playOrder = await rig.mixer.playOrder
        let loadOrder = await rig.mixer.loadOrder
        let playableCalls = await rig.assets.playableCalls
        XCTAssertEqual(ownerAfter, .sleep)
        XCTAssertEqual(playOrder, ["waves", "waves"], "恢复只重新起播已装载层")
        XCTAssertEqual(loadOrder, ["waves"])
        XCTAssertEqual(playableCalls, ["waves"])
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.toggle:waves:resume"))
        XCTAssertEqual(rig.diagnostics.count(prefix: "sleep.prepare:ok:"), 1, "热层恢复不重新准备")
        await rig.advance(0.5)
        await assertVolume(rig, "waves", 0.7)
        _ = scheduled
    }

    func testTimerExpiryStarts30SecondFadeAndStopsLinearly() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        let endsAt = await scheduledEndsAt(rig)
        let e = endsAt ?? .distantPast

        // 59s：仍正常播放。
        await rig.advance(59)
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(snap.timer, .scheduled(minutes: 1, endsAt: e))
        await assertVolume(rig, "waves", 0.7)

        // 60s：到点 → 进 30s 淡出（master 仍为 1）；不立刻停。
        await rig.advance(1)
        let fading = await fadingState(rig)
        XCTAssertEqual(fading?.minutes, 1)
        XCTAssertEqual(fading?.startedAt, e)
        XCTAssertEqual(fading?.endsAt, e.addingTimeInterval(SleepPolicies.fadeOutSeconds))
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .playing)
        let stopAllAtStart = await rig.mixer.stopAllCount
        XCTAssertEqual(stopAllAtStart, 0)
        await assertVolume(rig, "waves", 0.7)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.timer:fired"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.fade:start"))

        // 线性曲线：7.5s→0.75（0.525）、15s→0.5（0.35）、22.5s→0.25（0.175）。
        await rig.advance(7.5)
        await assertVolume(rig, "waves", 0.7 * 0.75)
        let awaited1 = await rig.snapshot()
        XCTAssertEqual(awaited1.phase, .playing)
        await rig.advance(7.5)
        await assertVolume(rig, "waves", 0.7 * 0.5)
        await rig.advance(7.5)
        await assertVolume(rig, "waves", 0.7 * 0.25)

        // 30s：淡出到 0 → 停声、retained、释放 owner、清锁屏。
        await rig.advance(7.5)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .retainedAfterTimer)
        XCTAssertEqual(snap.timer, .none)
        XCTAssertEqual(layerIDs(snap), ["waves"])
        let stopAllCount = await rig.mixer.stopAllCount
        let owner = await rig.arbiter.owner
        let clearCount = await rig.nowPlaying.clearCount
        XCTAssertEqual(stopAllCount, 1)
        XCTAssertNil(owner)
        XCTAssertGreaterThanOrEqual(clearCount, 1)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.fade:done"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.stop:retained"))
    }

    func testCancelTimerMidFadeRestoresMasterAndKeepsPlaying() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        await rig.advance(60)
        await rig.advance(10) // 淡出 10/30 → master 2/3
        await assertVolume(rig, "waves", 0.7 * (2.0 / 3.0))

        await setTimer(rig, nil) // 取消定时
        let snap = await rig.snapshot()
        XCTAssertEqual(snap.timer, .none)
        XCTAssertEqual(snap.phase, .playing)
        await assertVolume(rig, "waves", 0.7)
        let pending = await rig.scheduler.pendingTimerCount
        let tickers = await rig.scheduler.activeTickerCount
        XCTAssertEqual(pending, 0)
        XCTAssertEqual(tickers, 0, "取消淡出后节拍应停")
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.timer:cancel"))

        await rig.advance(30)
        let after = await rig.snapshot()
        XCTAssertEqual(after.phase, .playing)
        XCTAssertEqual(after.timer, .none)
        let stopAllCount = await rig.mixer.stopAllCount
        XCTAssertEqual(stopAllCount, 0)
        await assertVolume(rig, "waves", 0.7)
        XCTAssertFalse(rig.diagnostics.contains("sleep.stop:retained"))
    }

    func testNewTimerDuringFadeReplacesOldAndRestoresVolume() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        await rig.advance(60)
        await rig.advance(10)
        await assertVolume(rig, "waves", 0.7 * (2.0 / 3.0))

        await setTimer(rig, 15)
        var snap = await rig.snapshot()
        let newEndsAt = await scheduledEndsAt(rig)
        XCTAssertEqual(newEndsAt, TestSleepClock.baseNow.addingTimeInterval(0.5 + 60 + 10 + 15 * 60))
        XCTAssertEqual(snap.phase, .playing)
        let pending = await rig.scheduler.pendingTimerCount
        XCTAssertEqual(pending, 1, "同一时刻只保留一个定时")
        await assertVolume(rig, "waves", 0.7)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.timer:set:15"))

        // 旧淡出若未被取消会在此后 20s 停止；新定时未到点 → 继续播放。
        await rig.advance(30)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(snap.timer, .scheduled(minutes: 15, endsAt: newEndsAt ?? .distantPast))
        let stopAllCount = await rig.mixer.stopAllCount
        XCTAssertEqual(stopAllCount, 0)
        await assertVolume(rig, "waves", 0.7)
    }

    func testFadeDuringPauseFinishesAndRetains() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        await rig.advance(60)
        await rig.advance(5) // 淡出 5/30
        await assertVolume(rig, "waves", 0.7 * (25.0 / 30.0))

        await rig.engine.pause()
        var snap = await rig.snapshot()
        let fading = await fadingState(rig)
        XCTAssertEqual(snap.phase, .paused)
        XCTAssertNotNil(fading, "淡出中暂停：定时仍为 fading（按绝对时间走完）")
        let pauseCalls = await rig.mixer.pauseAllCount
        XCTAssertEqual(pauseCalls, 1)
        let owner = await rig.arbiter.owner
        XCTAssertEqual(owner, .sleep, "暂停不释放 owner")
        let releaseCalls = await rig.arbiter.releaseCalls
        XCTAssertTrue(releaseCalls.isEmpty)
        let nowPaused = await rig.nowPlaying.lastUpdate
        XCTAssertEqual(nowPaused?.isPlaying, false)

        // 暂停中继续淡出（按绝对时间）：15s 时 master=0.5。
        await rig.advance(10)
        await assertVolume(rig, "waves", 0.7 * 0.5)
        let awaited2 = await rig.snapshot()
        XCTAssertEqual(awaited2.phase, .paused)
        await rig.engine.pause() // 再点暂停：幂等
        let pauseCallsAgain = await rig.mixer.pauseAllCount
        XCTAssertEqual(pauseCallsAgain, 1)

        // 到 30s：淡出跑完 → retained（层保留、释放 owner、清锁屏）。
        await rig.advance(15)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .retainedAfterTimer)
        XCTAssertEqual(snap.timer, .none)
        XCTAssertEqual(layerIDs(snap), ["waves"])
        let ownerAfter = await rig.arbiter.owner
        let stopAllCount = await rig.mixer.stopAllCount
        let clearCount = await rig.nowPlaying.clearCount
        XCTAssertNil(ownerAfter)
        XCTAssertEqual(stopAllCount, 1)
        XCTAssertGreaterThanOrEqual(clearCount, 1)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.fade:done"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.stop:retained"))
    }

    func testTimerWhilePausedClearsWithoutRetained() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        await rig.engine.pause()
        let awaited3 = await rig.snapshot()
        XCTAssertEqual(awaited3.phase, .paused)

        await rig.advance(60) // 到点但暂停中：只清定时，不淡出、不置 retained
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.timer, .none)
        XCTAssertEqual(snap.phase, .paused)
        XCTAssertEqual(layerIDs(snap), ["waves"])
        let owner = await rig.arbiter.owner
        let releaseCalls = await rig.arbiter.releaseCalls
        let stopAllCount = await rig.mixer.stopAllCount
        XCTAssertEqual(owner, .sleep, "暂停到点不释放 owner")
        XCTAssertTrue(releaseCalls.isEmpty)
        XCTAssertEqual(stopAllCount, 0, "暂停到点不得停止/清层")
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.timer:fired"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.fade:start"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.stop:retained"))
        await rig.advance(30)
        let awaited4 = await rig.snapshot()
        XCTAssertEqual(awaited4.phase, .paused)
        await assertVolume(rig, "waves", 0.7)

        // 以后点播放：照常恢复，定时已清。
        await rig.engine.play()
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(snap.timer, .none)
        let playing = await rig.mixer.isPlaying("waves")
        XCTAssertTrue(playing)
    }

    func testResumeDuringFadeCancelsFade() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        await rig.advance(60)
        await rig.advance(10)
        await rig.engine.pause()
        await rig.advance(5) // 暂停中淡出继续
        await assertVolume(rig, "waves", 0.7 * (15.0 / 30.0))
        let awaited5 = await fadingState(rig)
        XCTAssertNotNil(awaited5)

        await rig.engine.play() // 恢复 → 取消淡出（拍板 D5）
        let snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(snap.timer, .none, "恢复取消淡出，已到点的定时不再保留")
        await assertVolume(rig, "waves", 0.7)
        let tickers = await rig.scheduler.activeTickerCount
        XCTAssertEqual(tickers, 0)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.timer:cancel"))

        await rig.advance(30) // 若未取消，旧淡出会在此停止
        let awaited6 = await rig.snapshot()
        XCTAssertEqual(awaited6.phase, .playing)
        let stopAllCount = await rig.mixer.stopAllCount
        XCTAssertEqual(stopAllCount, 0)
        XCTAssertFalse(rig.diagnostics.contains("sleep.fade:done"))
    }

    func testToggleOnDuringFadeCancelsFade() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        await rig.advance(60)
        await rig.advance(10)
        await assertVolume(rig, "waves", 0.7 * (2.0 / 3.0))

        await tap(rig, "wind") // 淡出中开始新层 → 取消淡出
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.timer, .none)
        XCTAssertEqual(layerIDs(snap), ["waves", "wind"])
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.timer:cancel"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.prepare:ok:wind"))

        await rig.advance(0.5) // 两层包络都到 1 → trim = 1/√2
        let expected = 0.7 / Float(2).squareRoot()
        await assertVolume(rig, "waves", expected)
        await assertVolume(rig, "wind", expected)
        await rig.advance(30)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .playing)
        let stopAllCount = await rig.mixer.stopAllCount
        XCTAssertEqual(stopAllCount, 0)
        XCTAssertFalse(rig.diagnostics.contains("sleep.stop:retained"))
    }

    func testApplyPresetDuringFadeCancelsFade() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        await rig.advance(60)
        await rig.advance(10)

        await rig.engine.applyPreset("seaside")
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.timer, .none, "套组合取消淡出")
        XCTAssertEqual(layerIDs(snap), ["waves", "wind", "seagulls"])
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(snap.level(for: "waves"), 0.8)
        XCTAssertEqual(snap.level(for: "wind"), 0.3)
        XCTAssertEqual(snap.level(for: "seagulls"), 0.12)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.timer:cancel"))

        await rig.advance(0.5) // 三层包络到 1 → trim = 1/√3
        let trim = Float(3).squareRoot()
        await assertVolume(rig, "waves", 0.8 / trim)
        await assertVolume(rig, "wind", 0.3 / trim)
        await assertVolume(rig, "seagulls", 0.12 / trim)
        await rig.advance(30)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .playing)
        let stopAllCount = await rig.mixer.stopAllCount
        XCTAssertEqual(stopAllCount, 0)
        XCTAssertFalse(rig.diagnostics.contains("sleep.stop:retained"))
    }

    // MARK: - 重置

    func testResetClearsLayersResetsAllLevelsAndKeepsScheduledTimer() async {
        let rig = await SleepTestRig()
        await rig.start()
        await rig.engine.setLevel("river", 0.2)      // 未开层先调音量
        await rig.engine.setLevel("heavy-rain", 0.95)
        await tap(rig, "heavy-rain")
        await rig.advance(0.5)
        await setTimer(rig, 15)
        let endsAt = await scheduledEndsAt(rig)
        let e = endsAt ?? .distantPast

        await rig.engine.resetMix()
        var snap = await rig.snapshot()
        XCTAssertTrue(snap.layers.isEmpty, "重置后层立即消失（包络在内部收尾）")
        XCTAssertEqual(snap.levels.count, 84)
        XCTAssertTrue(snap.levels.values.allSatisfy { $0 == SleepPolicies.defaultLayerVolume },
                      "重置后 84 条音量全回 0.7")
        XCTAssertEqual(snap.level(for: "river"), 0.7)
        XCTAssertEqual(snap.timer, .scheduled(minutes: 15, endsAt: e), "重置保留已排期定时")
        XCTAssertEqual(snap.phase, .playing, "重置前在播 → 尾音淡出中")

        await rig.advance(0.5) // 包络收尾 → idle
        snap = await rig.snapshot()
        let owner = await rig.arbiter.owner
        let releaseCalls = await rig.arbiter.releaseCalls
        let stopOrder = await rig.mixer.stopOrder
        XCTAssertEqual(snap.phase, .idle)
        XCTAssertNil(owner)
        XCTAssertEqual(releaseCalls, [.sleep])
        XCTAssertEqual(stopOrder, ["heavy-rain"])
        XCTAssertEqual(snap.timer, .scheduled(minutes: 15, endsAt: e), "收尾后定时仍在")
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.stop:idle"))

        // 到点但已无层：清定时、不淡出、不置 retained。
        await rig.advance(15 * 60)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.timer, .none)
        XCTAssertEqual(snap.phase, .idle)
        let stopAllCount = await rig.mixer.stopAllCount
        XCTAssertEqual(stopAllCount, 0)
        XCTAssertFalse(rig.diagnostics.contains("sleep.stop:retained"))
        let releaseAfter = await rig.arbiter.releaseCalls
        XCTAssertEqual(releaseAfter, [.sleep], "空层到点不再额外 release")
    }

    func testResetDuringFadeCancelsFadeAndClearsTimer() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        await rig.advance(60)
        await rig.advance(10)
        await assertVolume(rig, "waves", 0.7 * (2.0 / 3.0))

        await rig.engine.resetMix()
        var snap = await rig.snapshot()
        XCTAssertTrue(snap.layers.isEmpty)
        XCTAssertEqual(snap.timer, .none, "重置取消淡出并清掉已到点的定时")
        XCTAssertEqual(snap.level(for: "waves"), 0.7)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.timer:cancel"))

        await rig.advance(0.5)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .idle)
        XCTAssertEqual(snap.timer, .none)
        let stopAllCount = await rig.mixer.stopAllCount
        let owner = await rig.arbiter.owner
        XCTAssertEqual(stopAllCount, 0, "淡出被取消后走层包络收尾，不出现 30s 淡出停")
        XCTAssertNil(owner)
        XCTAssertFalse(rig.diagnostics.contains("sleep.fade:done"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.stop:idle"))
    }

    func testResetWhileIdleOnlyResetsLevels() async {
        let rig = await SleepTestRig()
        await rig.start()
        await rig.engine.setLevel("river", 0.1)
        await rig.engine.setLevel("waves", 1.0)
        await rig.engine.resetMix()

        let snap = await rig.snapshot()
        XCTAssertTrue(snap.layers.isEmpty)
        XCTAssertEqual(snap.phase, .idle)
        XCTAssertTrue(snap.levels.values.allSatisfy { $0 == SleepPolicies.defaultLayerVolume })
        let acquireCalls = await rig.arbiter.acquireCalls
        let releaseCalls = await rig.arbiter.releaseCalls
        let mixerCalls = await rig.mixer.calls
        XCTAssertTrue(acquireCalls.isEmpty, "空态重置不 acquire")
        XCTAssertTrue(releaseCalls.isEmpty, "空态重置不 release")
        XCTAssertTrue(mixerCalls.isEmpty)
        XCTAssertFalse(rig.diagnostics.contains("sleep.stop:idle"), "本来就是 idle，不记重复 stop:idle")
    }

    // MARK: - 组合

    func testApplyPresetReplacesLayersSetsLevelsAndResumes() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "heavy-rain")
        await tap(rig, "campfire")
        await rig.advance(0.5)
        await assertVolume(rig, "heavy-rain", 0.7 / Float(2).squareRoot())

        await rig.engine.applyPreset("seaside")
        var snap = await rig.snapshot()
        XCTAssertEqual(layerIDs(snap), ["waves", "wind", "seagulls"])
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(snap.level(for: "waves"), 0.8)
        XCTAssertEqual(snap.level(for: "wind"), 0.3)
        XCTAssertEqual(snap.level(for: "seagulls"), 0.12)
        XCTAssertEqual(snap.timer, .none)

        // 被替换的层：包络淡出后 stop（不是立即卸下）；新三层淡入。
        await rig.advance(0.5)
        let stopOrder = await rig.mixer.stopOrder
        let loaded = await rig.mixer.loaded
        XCTAssertEqual(Set(stopOrder), Set(["heavy-rain", "campfire"]))
        XCTAssertFalse(loaded.contains("heavy-rain"))
        XCTAssertFalse(loaded.contains("campfire"))
        let trim = Float(3).squareRoot()
        await assertVolume(rig, "waves", 0.8 / trim)
        await assertVolume(rig, "wind", 0.3 / trim)
        await assertVolume(rig, "seagulls", 0.12 / trim)
        snap = await rig.snapshot()
        XCTAssertEqual(layerIDs(snap), ["waves", "wind", "seagulls"])
        XCTAssertEqual(rig.diagnostics.count(prefix: "sleep.prepare:ok:"), 5)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.prepare:ok:waves"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.prepare:ok:wind"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.prepare:ok:seagulls"))
    }

    func testApplySameLayersAfterTimerStopResumesWithoutReload() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await rig.engine.applyPreset("seaside")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        await rig.advance(60)
        await rig.advance(30)
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .retainedAfterTimer)
        XCTAssertEqual(layerIDs(snap), ["waves", "wind", "seagulls"])
        let playsBefore = await rig.mixer.playOrder
        let loadsBefore = await rig.mixer.loadOrder
        let playableBefore = await rig.assets.playableCalls
        XCTAssertEqual(playsBefore.count, 3)
        XCTAssertEqual(loadsBefore.count, 3)

        // 旧 2.4.108：定时停后套同层组合能出声（不重新取流/装载，只重新起播 + 淡入）。
        await rig.engine.applyPreset("seaside")
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(snap.timer, .none)
        let owner = await rig.arbiter.owner
        XCTAssertEqual(owner, .sleep)
        let playsAfter = await rig.mixer.playOrder
        let loadsAfter = await rig.mixer.loadOrder
        let playableAfter = await rig.assets.playableCalls
        XCTAssertEqual(playsAfter.count, 6, "三层各重新起播一次")
        XCTAssertEqual(loadsAfter, loadsBefore, "不重新装载")
        XCTAssertEqual(playableAfter, playableBefore, "不重新取流")
        XCTAssertEqual(rig.diagnostics.count(prefix: "sleep.prepare:ok:"), 3, "热层恢复不重新准备")

        await rig.advance(0.5)
        let trim = Float(3).squareRoot()
        await assertVolume(rig, "waves", 0.8 / trim)
        await assertVolume(rig, "wind", 0.3 / trim)
        await assertVolume(rig, "seagulls", 0.12 / trim)
    }

    func testApplyPresetWhilePausedResumes() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await rig.engine.pause()
        let awaited7 = await rig.snapshot()
        XCTAssertEqual(awaited7.phase, .paused)

        await rig.engine.applyPreset("seaside")
        let snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .playing, "暂停中套组合 → 恢复播放（旧行为）")
        XCTAssertEqual(layerIDs(snap), ["waves", "wind", "seagulls"])
        let owner = await rig.arbiter.owner
        XCTAssertEqual(owner, .sleep)

        await rig.advance(0.5)
        let trim = Float(3).squareRoot()
        await assertVolume(rig, "waves", 0.8 / trim)
        await assertVolume(rig, "wind", 0.3 / trim)
        await assertVolume(rig, "seagulls", 0.12 / trim)
    }

    func testApplyPresetFromIdle() async {
        let rig = await SleepTestRig()
        await rig.start()
        await rig.engine.applyPreset("fireplace")

        let snap = await rig.snapshot()
        XCTAssertEqual(layerIDs(snap), ["campfire", "howling-wind"])
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(snap.level(for: "campfire"), 0.8)
        XCTAssertEqual(snap.level(for: "howling-wind"), 0.2)
        let owner = await rig.arbiter.owner
        XCTAssertEqual(owner, .sleep)
        let now = await rig.nowPlaying.lastUpdate
        XCTAssertEqual(now?.artist, "篝火 + 呼啸的风")
        XCTAssertEqual(now?.isPlaying, true)

        await rig.advance(0.5)
        let trim = Float(2).squareRoot()
        await assertVolume(rig, "campfire", 0.8 / trim)
        await assertVolume(rig, "howling-wind", 0.2 / trim)
    }

    func testApplyPresetKeepsScheduledTimerAndUnknownIsIgnored() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await setTimer(rig, 30)
        let endsAt = await scheduledEndsAt(rig)
        let e = endsAt ?? .distantPast

        await rig.engine.applyPreset("seaside")
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.timer, .scheduled(minutes: 30, endsAt: e), "换组合不取消已排期定时")
        let pending = await rig.scheduler.pendingTimerCount
        XCTAssertEqual(pending, 1)

        // 不存在的组合：空操作（不 acquire、不改层）。
        let acquireBefore = await rig.arbiter.acquireCalls
        await rig.engine.applyPreset("no-such-preset")
        let acquireAfter = await rig.arbiter.acquireCalls
        XCTAssertEqual(acquireAfter, acquireBefore)
        snap = await rig.snapshot()
        XCTAssertEqual(layerIDs(snap), ["waves", "wind", "seagulls"])

        // 定时到点仍生效（从原 endsAt 起 30s 淡出）。
        await rig.advance(30 * 60)
        let fading = await fadingState(rig)
        XCTAssertEqual(fading?.startedAt, e)
        await rig.advance(30)
        let awaited8 = await rig.snapshot()
        XCTAssertEqual(awaited8.phase, .retainedAfterTimer)
    }

    func testRetainedPlayCommandResumes() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        await rig.advance(90)
        let awaited9 = await rig.snapshot()
        XCTAssertEqual(awaited9.phase, .retainedAfterTimer)

        await rig.engine.play()
        let snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .playing)
        let owner = await rig.arbiter.owner
        XCTAssertEqual(owner, .sleep)
        await rig.advance(0.5)
        await assertVolume(rig, "waves", 0.7)
        let playableCalls = await rig.assets.playableCalls
        XCTAssertEqual(playableCalls, ["waves"], "定时停后播放不重新取流")
    }

    func testRetainedTapOtherLayerResumesRetainedMixOnly() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        await rig.advance(90)
        let awaited10 = await rig.snapshot()
        XCTAssertEqual(awaited10.phase, .retainedAfterTimer)

        // 定时停后点「另一层」：按旧行为恢复保留混音，不把被点的层加进来。
        await tap(rig, "thunder")
        let snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(layerIDs(snap), ["waves"])
        XCTAssertEqual(snap.level(for: "thunder"), 0.7)
        let loaded = await rig.mixer.loaded
        let playableCalls = await rig.assets.playableCalls
        XCTAssertEqual(loaded, ["waves"])
        XCTAssertEqual(playableCalls, ["waves"])
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.toggle:thunder:resume"))
        await rig.advance(0.5)
        await assertVolume(rig, "waves", 0.7)
    }

    // MARK: - 保存 / 删除组合

    func testSavePresetRulesAndPersistence() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "heavy-rain")
        await rig.engine.setLevel("heavy-rain", 0.5)
        await tap(rig, "thunder")

        let firstID = await rig.engine.savePreset(name: "  我的夜  ")
        let first = firstID?.rawValue ?? ""
        XCTAssertFalse(first.isEmpty)
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.customPresets.count, 1)
        let saved = snap.customPresets.first
        XCTAssertEqual(saved?.id.rawValue, first)
        XCTAssertEqual(saved?.name, "我的夜")
        XCTAssertEqual(saved?.caption, "大雨 + 雷声")
        XCTAssertEqual(saved?.mix, SleepFixtures.mix([("heavy-rain", 0.5), ("thunder", 0.7)]))
        XCTAssertEqual(saved?.isCustom, true)
        var saveCalls = await rig.presets.saveCalls
        XCTAssertEqual(saveCalls.count, 1)
        XCTAssertEqual(saveCalls.last, snap.customPresets)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.preset:save:\(first)"))

        // 同名覆盖并置顶：只有 1 条、id 换新、内容更新。
        let secondID = await rig.engine.savePreset(name: "我的夜")
        let second = secondID?.rawValue ?? ""
        XCTAssertNotEqual(second, first)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.customPresets.map { $0.id.rawValue }, [second])
        saveCalls = await rig.presets.saveCalls
        XCTAssertEqual(saveCalls.count, 2)
        XCTAssertEqual(saveCalls.last?.map { $0.id.rawValue }, [second])

        // 空名 → 默认名；新项在前（先关掉旧两层，只留 wind）。
        await tap(rig, "heavy-rain")
        await tap(rig, "thunder")
        await tap(rig, "wind")
        let thirdID = await rig.engine.savePreset(name: "   ")
        let third = thirdID?.rawValue ?? ""
        snap = await rig.snapshot()
        XCTAssertEqual(snap.customPresets.map { $0.id.rawValue }, [third, second])
        XCTAssertEqual(snap.customPresets.first?.name, SleepCopy.defaultPresetName)
        XCTAssertEqual(snap.customPresets.first?.caption, "风")
        XCTAssertEqual(snap.customPresets.first?.mix, SleepFixtures.mix([("wind", 0.7)]))
        XCTAssertEqual(rig.diagnostics.count(prefix: "sleep.preset:save:"), 3)

        // 空 mix 拒绝：清空层后保存 → nil，不写盘、不改列表。
        await rig.engine.resetMix()
        await rig.advance(0.5)
        let saveCallsBefore = await rig.presets.saveCalls
        let rejected = await rig.engine.savePreset(name: "空的")
        let saveCallsAfter = await rig.presets.saveCalls
        XCTAssertNil(rejected)
        XCTAssertEqual(saveCallsAfter.count, saveCallsBefore.count)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.customPresets.count, 2)
    }

    func testSavePresetWriteFailureSetsNoticeAndRetryClears() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.presets.setSaveFailure(.diskFull)

        let rejected = await rig.engine.savePreset(name: "写不进")
        XCTAssertNil(rejected)
        var snap = await rig.snapshot()
        XCTAssertTrue(snap.customPresets.isEmpty, "写失败不得改内存列表")
        XCTAssertEqual(snap.notice, SleepNotice(kind: .storage, message: FailureCopy.sleepPresetSaveFailed))
        XCTAssertEqual(snap.notice?.message, "组合没保存成功，稍后再试")
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.preset:save:failed:diskFull"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.notice:storage"))
        let saveCalls = await rig.presets.saveCalls
        XCTAssertEqual(saveCalls.count, 1)

        // 重试成功 → 提示清除、列表更新、持久化。
        await rig.presets.setSaveFailure(nil)
        let okID = await rig.engine.savePreset(name: "写进了")
        XCTAssertNotNil(okID)
        snap = await rig.snapshot()
        XCTAssertNil(snap.notice, "重试成功应清除组合保存提示")
        XCTAssertEqual(snap.customPresets.map { $0.name }, ["写进了"])
        XCTAssertEqual(rig.diagnostics.count(prefix: "sleep.preset:save:failed:"), 1)
    }

    func testDeletePresetPersistsAndHandlesFailure() async {
        let a = SleepFixtures.customPreset("p-a", name: "A", mix: SleepFixtures.mix([("river", 0.5)]))
        let b = SleepFixtures.customPreset("p-b", name: "B", mix: SleepFixtures.mix([("waves", 0.6)]))
        let rig = await SleepTestRig(customPresets: [a, b])
        await rig.start()
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.customPresets.map { $0.id }, ["p-a", "p-b"])

        await rig.engine.deletePreset("p-a")
        snap = await rig.snapshot()
        XCTAssertEqual(snap.customPresets.map { $0.id }, ["p-b"])
        var saveCalls = await rig.presets.saveCalls
        XCTAssertEqual(saveCalls.count, 1)
        XCTAssertEqual(saveCalls.last?.map { $0.id }, ["p-b"])
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.preset:delete:p-a"))

        // 删内置 id / 不存在的 id：空操作（不写盘）。
        await rig.engine.deletePreset("rainy-night")
        await rig.engine.deletePreset("missing")
        saveCalls = await rig.presets.saveCalls
        XCTAssertEqual(saveCalls.count, 1)

        // 写盘失败：不改内存列表 + 提示；重试成功清提示。
        await rig.presets.setSaveFailure(.diskFull)
        await rig.engine.deletePreset("p-b")
        snap = await rig.snapshot()
        XCTAssertEqual(snap.customPresets.map { $0.id }, ["p-b"], "删除写盘失败不得假装删掉")
        XCTAssertEqual(snap.notice, SleepNotice(kind: .storage, message: FailureCopy.sleepPresetSaveFailed))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.preset:delete:failed:diskFull"))

        await rig.presets.setSaveFailure(nil)
        await rig.engine.deletePreset("p-b")
        snap = await rig.snapshot()
        XCTAssertTrue(snap.customPresets.isEmpty)
        XCTAssertNil(snap.notice)
        saveCalls = await rig.presets.saveCalls
        XCTAssertEqual(saveCalls.count, 3)
        XCTAssertEqual(saveCalls.last, [])
    }

    func testSavedPresetRestoresLayersAndVolumes() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "heavy-rain")
        await rig.engine.setLevel("heavy-rain", 0.4)
        await tap(rig, "thunder")
        let id = await rig.engine.savePreset(name: "我的雨")
        let savedID = id?.rawValue ?? ""
        XCTAssertFalse(savedID.isEmpty)

        await rig.engine.resetMix()
        await rig.advance(0.5)
        let awaited11 = await rig.snapshot()
        XCTAssertEqual(awaited11.phase, .idle)
        let awaited12 = await rig.snapshot()
        XCTAssertTrue(awaited12.layers.isEmpty)

        await rig.engine.applyPreset(SleepPresetID(savedID))
        let snap = await rig.snapshot()
        XCTAssertEqual(layerIDs(snap), ["heavy-rain", "thunder"])
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(snap.level(for: "heavy-rain"), 0.4)
        XCTAssertEqual(snap.level(for: "thunder"), 0.7)
        await rig.advance(0.5)
        let trim = Float(2).squareRoot()
        await assertVolume(rig, "heavy-rain", 0.4 / trim)
        await assertVolume(rig, "thunder", 0.7 / trim)
    }

    // MARK: - 音量

    func testSetLevelClampsAppliesImmediatelyAndKeepsInactiveLevel() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "heavy-rain")
        await rig.advance(0.5)
        await assertVolume(rig, "heavy-rain", 0.7)

        await rig.engine.setLevel("heavy-rain", 1.5)
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.level(for: "heavy-rain"), 1.0, "clamp 上限")
        await assertVolume(rig, "heavy-rain", 1.0)

        await rig.engine.setLevel("heavy-rain", -0.3)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.level(for: "heavy-rain"), 0.0, "clamp 下限")
        await assertVolume(rig, "heavy-rain", 0.0)

        await rig.engine.setLevel("heavy-rain", 0.25)
        await assertVolume(rig, "heavy-rain", 0.25)
        let playOrderBefore = await rig.mixer.playOrder
        XCTAssertEqual(playOrderBefore, ["heavy-rain"], "调音量不重新起播/不改层集合")

        // 未开层也可先调；开层后沿用该音量；不改其它层。
        await rig.engine.setLevel("river", 0.2)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.level(for: "river"), 0.2)
        XCTAssertEqual(snap.level(for: "heavy-rain"), 0.25)
        let loadOrderBefore = await rig.mixer.loadOrder
        XCTAssertEqual(loadOrderBefore, ["heavy-rain"], "未开层调音量不触发装载")

        await tap(rig, "river")
        await rig.advance(0.5)
        let trim = Float(2).squareRoot()
        await assertVolume(rig, "heavy-rain", 0.25 / trim)
        await assertVolume(rig, "river", 0.2 / trim)

        // 未知 id：忽略。
        await rig.engine.setLevel("not-a-sound", 0.5)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.levels.count, 84)
    }

    // MARK: - 锁屏 / 命令 / 中断 / 让位

    func testNowPlayingReflectsLayersTimerPlayPauseAndClears() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "heavy-rain")
        await rig.advance(0.5)

        var now = await rig.nowPlaying.lastUpdate
        XCTAssertEqual(now?.title, "助眠模式")
        XCTAssertEqual(now?.artist, "大雨")
        XCTAssertEqual(now?.album, "整夜循环")
        XCTAssertEqual(now?.isPlaying, true)

        await setTimer(rig, 30)
        now = await rig.nowPlaying.lastUpdate
        XCTAssertEqual(now?.album, "定时中")
        XCTAssertEqual(now?.isPlaying, true)

        await rig.engine.pause()
        now = await rig.nowPlaying.lastUpdate
        XCTAssertEqual(now?.isPlaying, false)
        XCTAssertEqual(now?.album, "定时中")
        XCTAssertEqual(now?.artist, "大雨")

        await rig.engine.play()
        now = await rig.nowPlaying.lastUpdate
        XCTAssertEqual(now?.isPlaying, true)
        XCTAssertEqual(now?.album, "定时中")

        await setTimer(rig, nil)
        now = await rig.nowPlaying.lastUpdate
        XCTAssertEqual(now?.album, "整夜循环")
        XCTAssertEqual(now?.isPlaying, true)

        // 全关 → 清锁屏（不是写「未选择声音」）。
        await tap(rig, "heavy-rain")
        let eventLog = await rig.nowPlaying.eventLog
        XCTAssertEqual(eventLog.last, "clear", "全关清锁屏: \(eventLog)")
        let clearCount = await rig.nowPlaying.clearCount
        XCTAssertGreaterThanOrEqual(clearCount, 1)
        await rig.advance(0.5)
        let awaited13 = await rig.nowPlaying.eventLog.last
        XCTAssertEqual(awaited13, "clear")
    }

    func testNowPlayingCommandsDrivePlayPauseToggleAndIgnoreTransport() async {
        let rig = await SleepTestRig()
        await rig.start()
        let subscribed = await rig.nowPlaying.subscribed
        XCTAssertTrue(subscribed, "start 应订阅 sleep scoped 锁屏命令流")
        await tap(rig, "waves")
        await rig.advance(0.5)

        await rig.nowPlaying.send(.pause)
        let paused = await rig.waitUntil { await rig.snapshot().phase == .paused }
        XCTAssertTrue(paused, "锁屏暂停应暂停助眠")
        let pauseCalls = await rig.mixer.pauseAllCount
        XCTAssertEqual(pauseCalls, 1)

        await rig.nowPlaying.send(.play)
        let resumed = await rig.waitUntil { await rig.snapshot().phase == .playing }
        XCTAssertTrue(resumed, "锁屏播放应恢复助眠")
        var playOrder = await rig.mixer.playOrder
        XCTAssertEqual(playOrder.count, 2)

        await rig.nowPlaying.send(.toggle)
        let toggledPause = await rig.waitUntil { await rig.snapshot().phase == .paused }
        XCTAssertTrue(toggledPause)
        await rig.nowPlaying.send(.toggle)
        let toggledPlay = await rig.waitUntil { await rig.snapshot().phase == .playing }
        XCTAssertTrue(toggledPlay)
        playOrder = await rig.mixer.playOrder
        XCTAssertEqual(playOrder.count, 3)

        // next/previous/seek：sleep scoped 已过滤；引擎也忽略，不得触发音乐/切层/停止。
        await rig.nowPlaying.send(.next)
        await rig.nowPlaying.send(.previous)
        await rig.nowPlaying.send(.seek(30))
        await rig.settle()
        let snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(layerIDs(snap), ["waves"])
        let playOrderAfter = await rig.mixer.playOrder
        let loadOrder = await rig.mixer.loadOrder
        let stopAllCount = await rig.mixer.stopAllCount
        XCTAssertEqual(playOrderAfter, playOrder)
        XCTAssertEqual(loadOrder, ["waves"])
        XCTAssertEqual(stopAllCount, 0)
        let acquireCalls = await rig.arbiter.acquireCalls
        XCTAssertFalse(acquireCalls.contains(.music), "sleep owner 时锁屏 next/seek 不得触发音乐")
    }

    func testInterruptionPausesAndShouldResumeResumes() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 30)
        let timerBefore = await rig.snapshot().timer

        await rig.mixer.emit(.interruptionBegan)
        let paused = await rig.waitUntil { await rig.snapshot().phase == .paused }
        XCTAssertTrue(paused)
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.timer, timerBefore, "中断暂停保留定时")
        XCTAssertEqual(layerIDs(snap), ["waves"])
        let pauseCalls = await rig.mixer.pauseAllCount
        XCTAssertEqual(pauseCalls, 1)
        let owner = await rig.arbiter.owner
        XCTAssertEqual(owner, .sleep, "中断暂停保留 owner")
        let now = await rig.nowPlaying.lastUpdate
        XCTAssertEqual(now?.isPlaying, false)

        // shouldResume = false：保持暂停，不自动恢复。
        await rig.mixer.emit(.interruptionEnded(shouldResume: false))
        await rig.settle()
        let awaited14 = await rig.snapshot()
        XCTAssertEqual(awaited14.phase, .paused)
        var playOrder = await rig.mixer.playOrder
        XCTAssertEqual(playOrder.count, 1)

        // 用户手动恢复后再次中断：shouldResume = true → 自动恢复（owner 仍为 sleep）。
        await rig.engine.play()
        let awaited15 = await rig.snapshot()
        XCTAssertEqual(awaited15.phase, .playing)
        await rig.mixer.emit(.interruptionBegan)
        let pausedAgain = await rig.waitUntil { await rig.snapshot().phase == .paused }
        XCTAssertTrue(pausedAgain)
        await rig.mixer.emit(.interruptionEnded(shouldResume: true))
        let resumed = await rig.waitUntil { await rig.snapshot().phase == .playing }
        XCTAssertTrue(resumed, "中断结束 shouldResume=true 且 owner=sleep → 自动恢复")
        snap = await rig.snapshot()
        XCTAssertEqual(snap.timer, timerBefore, "中断恢复保留原定时")
        XCTAssertEqual(layerIDs(snap), ["waves"])
        playOrder = await rig.mixer.playOrder
        XCTAssertEqual(playOrder.count, 3)
        let ownerAfter = await rig.arbiter.owner
        XCTAssertEqual(ownerAfter, .sleep)
    }

    func testUserPauseIsNotAutoResumedByInterruptionEnd() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await rig.engine.pause()
        let awaited16 = await rig.snapshot()
        XCTAssertEqual(awaited16.phase, .paused)

        // 用户自己暂停的：中断开始不覆盖标记，中断结束 shouldResume 也不得自动恢复。
        await rig.mixer.emit(.interruptionBegan)
        await rig.settle()
        await rig.mixer.emit(.interruptionEnded(shouldResume: true))
        await rig.settle()
        let snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .paused, "不得把用户暂停误当「中断暂停」自动恢复")
        let pauseCalls = await rig.mixer.pauseAllCount
        let playOrder = await rig.mixer.playOrder
        XCTAssertEqual(pauseCalls, 1)
        XCTAssertEqual(playOrder.count, 1)
    }

    func testInterruptionEndedDoesNotStealOwnerFromMusic() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await rig.mixer.emit(.interruptionBegan)
        let paused = await rig.waitUntil { await rig.snapshot().phase == .paused }
        XCTAssertTrue(paused)
        // 中断期间音乐抢走 owner（不经过 yielder：模拟 owner 已被切走）。
        await rig.arbiter.setOwner(.music)
        await rig.mixer.emit(.interruptionEnded(shouldResume: true))
        await rig.settle()
        let snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .paused, "音乐 owner 时中断结束不得抢回播放")
        let owner = await rig.arbiter.owner
        let playOrder = await rig.mixer.playOrder
        let acquireCalls = await rig.arbiter.acquireCalls
        XCTAssertEqual(owner, .music)
        XCTAssertEqual(playOrder.count, 1)
        XCTAssertEqual(acquireCalls, [.sleep], "不得自动 acquire(.sleep) 抢 owner")
    }

    func testMusicAcquireYieldsSleepAndUserPlayResumes() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        await rig.advance(60) // 淡出中
        let awaited17 = await fadingState(rig)
        XCTAssertNotNil(awaited17)

        // 音乐起播 → arbiter 把 owner 从 sleep 切到 music → 调 sleep yielder → yieldToMusic。
        await rig.arbiter.acquire(.music)
        var snap = await rig.snapshot()
        let awaited18 = await rig.arbiter.owner
        XCTAssertEqual(awaited18, .music)
        XCTAssertEqual(snap.phase, .paused, "让位后停声保留层（底栏显示已暂停）")
        XCTAssertEqual(layerIDs(snap), ["waves"])
        XCTAssertEqual(snap.timer, .none, "让位取消定时/淡出")
        let stopAllCount = await rig.mixer.stopAllCount
        let releaseCalls = await rig.arbiter.releaseCalls
        let yieldCounts = await rig.arbiter.yieldCounts
        let clearCount = await rig.nowPlaying.clearCount
        XCTAssertEqual(stopAllCount, 1)
        XCTAssertTrue(releaseCalls.isEmpty, "让位不自行 release（由 arbiter 切 owner）")
        XCTAssertEqual(yieldCounts[.sleep], 1)
        XCTAssertGreaterThanOrEqual(clearCount, 1)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.yield:music"))

        // 不自动恢复：时间前进/淡出窗口走完也不得自己响或进 retained。
        await rig.advance(30)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .paused)
        XCTAssertEqual(snap.timer, .none)
        let awaited19 = await rig.mixer.playOrder.count
        XCTAssertEqual(awaited19, 1, "让位后不得自动恢复")
        XCTAssertFalse(rig.diagnostics.contains("sleep.stop:retained"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.fade:done"))

        // 用户点播放 → 重新 acquire(.sleep)（把 music 让位）→ 从已装载层恢复（不重新取流/装载）。
        await rig.engine.play()
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .playing)
        let awaited20 = await rig.arbiter.owner
        XCTAssertEqual(awaited20, .sleep)
        let playOrder = await rig.mixer.playOrder
        let loadOrder = await rig.mixer.loadOrder
        let playableCalls = await rig.assets.playableCalls
        XCTAssertEqual(playOrder.count, 2)
        XCTAssertEqual(loadOrder, ["waves"])
        XCTAssertEqual(playableCalls, ["waves"])
        await rig.advance(0.5)
        await assertVolume(rig, "waves", 0.7)
    }

    func testYieldToMusicStopsKeepsLayersCancelsTimerAndDoesNotAutoResume() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "heavy-rain")
        await tap(rig, "thunder")
        await rig.advance(0.5)
        await setTimer(rig, 30)
        let expected = 0.7 / Float(2).squareRoot()
        await assertVolume(rig, "heavy-rain", expected)
        await assertVolume(rig, "thunder", expected)

        await rig.engine.yieldToMusic()
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .paused)
        XCTAssertEqual(layerIDs(snap), ["heavy-rain", "thunder"], "保留层")
        XCTAssertEqual(snap.level(for: "heavy-rain"), 0.7, "保留音量")
        XCTAssertEqual(snap.timer, .none)
        let stopAllCount = await rig.mixer.stopAllCount
        let pending = await rig.scheduler.pendingTimerCount
        let owner = await rig.arbiter.owner
        let releaseCalls = await rig.arbiter.releaseCalls
        let eventLog = await rig.nowPlaying.eventLog
        XCTAssertEqual(stopAllCount, 1)
        XCTAssertEqual(pending, 0)
        XCTAssertEqual(owner, .sleep, "直接调用 yield 不改 owner（真实路径由 arbiter 切）")
        XCTAssertTrue(releaseCalls.isEmpty)
        XCTAssertEqual(eventLog.last, "clear")
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.yield:music"))

        // 不自动恢复；到点也不会再响。
        await rig.advance(30)
        await rig.advance(30 * 60)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .paused)
        let playOrder = await rig.mixer.playOrder
        let stopAllAfter = await rig.mixer.stopAllCount
        XCTAssertEqual(playOrder.count, 2, "让位后不得自动恢复")
        XCTAssertEqual(stopAllAfter, 1)
        XCTAssertFalse(rig.diagnostics.contains("sleep.timer:fired"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.stop:retained"))

        // 用户点播放：恢复两层，包络重新淡入。
        await rig.engine.play()
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(layerIDs(snap), ["heavy-rain", "thunder"])
        let playOrderAfter = await rig.mixer.playOrder
        XCTAssertEqual(playOrderAfter.count, 4)
        await rig.advance(0.5)
        await assertVolume(rig, "heavy-rain", expected)
        await assertVolume(rig, "thunder", expected)
    }

    func testYieldDuringFadeCancelsFade() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        await rig.advance(60)
        await rig.advance(10)
        let awaited21 = await fadingState(rig)
        XCTAssertNotNil(awaited21)

        await rig.engine.yieldToMusic()
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.timer, .none, "让位取消淡出")
        XCTAssertEqual(snap.phase, .paused)
        XCTAssertEqual(layerIDs(snap), ["waves"])
        let stopAllCount = await rig.mixer.stopAllCount
        XCTAssertEqual(stopAllCount, 1)

        await rig.advance(30) // 旧淡出窗口走完也不得自行停止/进 retained
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .paused)
        let awaited22 = await rig.mixer.stopAllCount
        XCTAssertEqual(awaited22, 1)
        XCTAssertFalse(rig.diagnostics.contains("sleep.fade:done"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.stop:retained"))

        await rig.engine.play()
        let awaited23 = await rig.snapshot()
        XCTAssertEqual(awaited23.phase, .playing)
        await rig.advance(0.5)
        await assertVolume(rig, "waves", 0.7)
    }

    func testYieldDuringRecognizeTakeoverLogsRecognizeAndKeepsLayers() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 30)

        // 识曲抢 owner：arbiter 先切 owner 再调 sleep yielder；yield 读当前 owner 记 recognize。
        await rig.arbiter.acquire(.recognize)
        let snap = await rig.snapshot()
        let owner = await rig.arbiter.owner
        let releaseCalls = await rig.arbiter.releaseCalls
        let stopAllCount = await rig.mixer.stopAllCount
        XCTAssertEqual(owner, .recognize)
        XCTAssertEqual(snap.phase, .paused)
        XCTAssertEqual(layerIDs(snap), ["waves"])
        XCTAssertEqual(snap.timer, .none)
        XCTAssertTrue(releaseCalls.isEmpty)
        XCTAssertEqual(stopAllCount, 1)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.yield:recognize"),
                      "诊断: \(rig.diagnostics.messages)")
        XCTAssertFalse(rig.diagnostics.containsExact("sleep.yield:music"))

        // 用户回到助眠点播放 → 重新 acquire(.sleep) 恢复（不重新取流/装载）。
        await rig.engine.play()
        let ownerAfterPlay = await rig.arbiter.owner
        let phaseAfterPlay = await rig.snapshot().phase
        XCTAssertEqual(ownerAfterPlay, .sleep)
        XCTAssertEqual(phaseAfterPlay, .playing)
        await rig.advance(0.5)
        await assertVolume(rig, "waves", 0.7)
    }

    func testCloseLastLayerDuringFadeGoesIdleAndClearsFadeTimer() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        await rig.advance(60)
        await rig.advance(10)
        let fadingWhileClosing = await fadingState(rig)
        XCTAssertNotNil(fadingWhileClosing)

        // 淡出中关掉最后一层：层包络先收尾（0.5s），随后回 idle 并清掉已到点的淡出定时。
        await tap(rig, "waves")
        var snap = await rig.snapshot()
        XCTAssertTrue(snap.layers.isEmpty)
        XCTAssertEqual(snap.phase, .playing, "包络收尾中")
        await rig.advance(0.5)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .idle)
        XCTAssertEqual(snap.timer, .none, "无层可淡 → 清掉 fading 定时")
        XCTAssertEqual(snap.timer, .none)
        let owner = await rig.arbiter.owner
        let releaseCalls = await rig.arbiter.releaseCalls
        let stopAllCount = await rig.mixer.stopAllCount
        XCTAssertNil(owner)
        XCTAssertEqual(releaseCalls, [.sleep])
        XCTAssertEqual(stopAllCount, 0, "层包络收尾，不走 30s 淡出停")
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.timer:cancel"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.stop:idle"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.stop:retained"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.fade:done"))

        // 旧淡出窗口走完也不得再有任何动作。
        await rig.advance(30)
        let finalSnap = await rig.snapshot()
        XCTAssertEqual(finalSnap.phase, .idle)
    }

    func testYieldDuringPreparationDoesNotAutoStartAndResumesOnPlay() async {
        let rig = await SleepTestRig()
        await rig.start()
        await rig.mixer.gateNextLoad("heavy-rain")
        let toggleTask = Task { await rig.engine.toggleLayer("heavy-rain") }
        let reached = await rig.waitUntil { await rig.mixer.isGateReached("heavy-rain") }
        XCTAssertTrue(reached)
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.layers.first?.phase, .preparing)

        // 准备中音乐抢 owner：yield 作废准备（不自动起播），层保留在 active 里但未装载。
        await rig.arbiter.acquire(.music)
        snap = await rig.snapshot()
        let ownerWhilePreparing = await rig.arbiter.owner
        XCTAssertEqual(ownerWhilePreparing, .music)
        XCTAssertEqual(snap.phase, .paused)
        XCTAssertEqual(layerIDs(snap), ["heavy-rain"], "准备中的层也保留在 active")
        XCTAssertEqual(snap.timer, .none)

        await rig.mixer.openGate("heavy-rain")
        await toggleTask.value
        await rig.settle()
        let loadedAfter = await rig.mixer.loaded
        let playOrderAfter = await rig.mixer.playOrder
        let stopOrderAfter = await rig.mixer.stopOrder
        XCEqualNoPlay(loadedAfter, playOrderAfter, stopOrderAfter)
        let pausedAfterLatePrepare = await rig.snapshot()
        XCTAssertEqual(pausedAfterLatePrepare.phase, .paused, "让位后不得自动起播/自动恢复")
        XCTAssertFalse(rig.diagnostics.contains("sleep.prepare:ok:"))
        XCTAssertEqual(rig.diagnostics.count(prefix: "sleep.stop:idle"), 0)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.yield:music"))

        // 用户点播放：重新 acquire(.sleep)，层重新准备并起播。
        await rig.engine.play()
        snap = await rig.snapshot()
        let ownerResumed = await rig.arbiter.owner
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(ownerResumed, .sleep)
        XCTAssertEqual(layerIDs(snap), ["heavy-rain"])
        await rig.advance(0.5)
        await assertVolume(rig, "heavy-rain", 0.7)
    }

    private func XCEqualNoPlay(_ loaded: Set<SleepSoundID>, _ playOrder: [SleepSoundID],
                               _ stopOrder: [SleepSoundID]) {
        XCTAssertTrue(playOrder.isEmpty, "让位后迟到完成的准备不得起播")
        XCTAssertTrue(loaded.isEmpty, "让位后迟到完成的装载应被卸下")
        XCTAssertEqual(stopOrder, ["heavy-rain"])
    }

    func testRouteLostPausesWithoutAutoResume() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 30)
        let timerBefore = await rig.snapshot().timer

        await rig.mixer.emit(.routeLost)
        let paused = await rig.waitUntil { await rig.snapshot().phase == .paused }
        XCTAssertTrue(paused)
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.timer, timerBefore, "拔耳机暂停保留定时")
        let pauseCalls = await rig.mixer.pauseAllCount
        let owner = await rig.arbiter.owner
        let now = await rig.nowPlaying.lastUpdate
        XCTAssertEqual(pauseCalls, 1)
        XCTAssertEqual(owner, .sleep)
        XCTAssertEqual(now?.isPlaying, false)

        // 拔耳机不是中断：interruptionEnded(shouldResume) 不得自动恢复。
        await rig.mixer.emit(.interruptionEnded(shouldResume: true))
        await rig.settle()
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .paused)
        let playOrder = await rig.mixer.playOrder
        XCTAssertEqual(playOrder.count, 1)

        // 暂停到点：只清定时，不置 retained。
        await rig.advance(30 * 60)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.timer, .none)
        XCTAssertEqual(snap.phase, .paused)
        XCTAssertFalse(rig.diagnostics.contains("sleep.fade:start"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.stop:retained"))
    }

    // MARK: - 准备 await 期间被取消后的迟到失败（不弹提示）

    func testCancelledFetchFailureDoesNotSetNotice() async {
        let rig = await SleepTestRig()
        await rig.start()
        await rig.assets.failPlayable("heavy-rain", .decodeFailed)
        await rig.assets.gateNextPlayable("heavy-rain")
        let toggleTask = Task { await rig.engine.toggleLayer("heavy-rain") }
        let reached = await rig.waitUntil { await rig.assets.isPlayableGateReached("heavy-rain") }
        XCTAssertTrue(reached)

        await tap(rig, "heavy-rain") // 取流 await 期间用户关层（token 作废）
        await rig.assets.openPlayableGate("heavy-rain")
        await toggleTask.value
        await rig.settle()

        let snap = await rig.snapshot()
        XCTAssertTrue(snap.layers.isEmpty)
        XCTAssertEqual(snap.phase, .idle)
        XCTAssertNil(snap.notice, "已取消的层迟到取流失败不应弹提示")
        let owner = await rig.arbiter.owner
        let mixerCalls = await rig.mixer.calls
        XCTAssertNil(owner)
        XCTAssertTrue(mixerCalls.isEmpty, "取流期间已取消：不装载、不起播")
        XCTAssertFalse(rig.diagnostics.contains("sleep.prepare:failed:"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.notice:"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.toggle:heavy-rain:on"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.toggle:heavy-rain:off"))
    }

    func testCancelledLoadFailureDoesNotSetNotice() async {
        let rig = await SleepTestRig()
        await rig.start()
        await rig.mixer.setLoadFailure("heavy-rain", .decodeFailed)
        await rig.mixer.gateNextLoad("heavy-rain")
        let toggleTask = Task { await rig.engine.toggleLayer("heavy-rain") }
        let reached = await rig.waitUntil { await rig.mixer.isGateReached("heavy-rain") }
        XCTAssertTrue(reached)

        await tap(rig, "heavy-rain") // 装载 await 期间用户关层
        await rig.mixer.openGate("heavy-rain")
        await toggleTask.value
        await rig.settle()

        let snap = await rig.snapshot()
        XCTAssertTrue(snap.layers.isEmpty)
        XCTAssertEqual(snap.phase, .idle)
        XCTAssertNil(snap.notice, "已取消的层迟到装载失败不应弹提示")
        let owner = await rig.arbiter.owner
        let loaded = await rig.mixer.loaded
        let playOrder = await rig.mixer.playOrder
        let stopOrder = await rig.mixer.stopOrder
        XCTAssertNil(owner)
        XCTAssertTrue(loaded.isEmpty)
        XCTAssertTrue(playOrder.isEmpty)
        XCTAssertTrue(stopOrder.isEmpty, "装载失败未产生层，无需 stop")
        XCTAssertFalse(rig.diagnostics.contains("sleep.prepare:failed:"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.notice:"))
    }

    func testCancelledPlayFailureDoesNotSetNotice() async {
        let rig = await SleepTestRig()
        await rig.start()
        await rig.mixer.setPlayFailure("heavy-rain", .decodeFailed)
        await rig.mixer.gateNextPlay("heavy-rain")
        let toggleTask = Task { await rig.engine.toggleLayer("heavy-rain") }
        let reached = await rig.waitUntil { await rig.mixer.isPlayGateReached("heavy-rain") }
        XCTAssertTrue(reached)

        await tap(rig, "heavy-rain") // 起播 await 期间用户关层（已装载层被包络收尾卸下）
        await rig.mixer.openPlayGate("heavy-rain")
        await toggleTask.value
        await rig.settle()

        let snap = await rig.snapshot()
        XCTAssertTrue(snap.layers.isEmpty)
        XCTAssertEqual(snap.phase, .idle)
        XCTAssertNil(snap.notice, "已取消的层迟响起播失败不应弹提示")
        let owner = await rig.arbiter.owner
        let loaded = await rig.mixer.loaded
        let stopOrder = await rig.mixer.stopOrder
        XCTAssertNil(owner)
        XCTAssertTrue(loaded.isEmpty)
        XCTAssertTrue(stopOrder.contains("heavy-rain"), "已装载层应被卸下")
        XCTAssertFalse(rig.diagnostics.contains("sleep.prepare:failed:"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.notice:"))
    }

    // MARK: - 后台 reconcile

    func testReconcileDuringFadeWithNoLayersGoesIdle() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        await rig.advance(60)
        await rig.advance(10)
        let fadingWhileClosing = await fadingState(rig)
        XCTAssertNotNil(fadingWhileClosing)

        // 淡出中关掉最后一层（后台挂起前包络收尾还没走）→ active 空、timer 仍 fading。
        await tap(rig, "waves")
        var snap = await rig.snapshot()
        XCTAssertTrue(snap.layers.isEmpty)
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertNotNil(snap.timer.endsAt)

        await rig.jumpClock(40) // 后台期间淡出窗口走完
        await rig.engine.reconcile()
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .idle, "无层可保留时淡出结束按 idle 收尾，不进 retained")
        XCTAssertEqual(snap.timer, .none)
        XCTAssertTrue(snap.layers.isEmpty)
        let owner = await rig.arbiter.owner
        let releaseCalls = await rig.arbiter.releaseCalls
        let stopAllCount = await rig.mixer.stopAllCount
        let clearCount = await rig.nowPlaying.clearCount
        XCTAssertNil(owner)
        XCTAssertEqual(releaseCalls, [.sleep])
        XCTAssertEqual(stopAllCount, 1)
        XCTAssertGreaterThanOrEqual(clearCount, 1)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.reconcile:stop"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.stop:idle"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.stop:retained"))

        // 之后点任意层/播放：按冷层正常开始（不能停在「无层 retained」怪异态）。
        await tap(rig, "waves")
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(layerIDs(snap), ["waves"])
    }

    // MARK: - 后台 reconcile（到点/超时/淡出中/暂停）

    func testReconcileNoopBeforeDue() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        let endsAt = await scheduledEndsAt(rig)
        let e = endsAt ?? .distantPast

        await rig.jumpClock(30) // 只拨时钟、不触发调度（模拟后台挂起）
        await rig.engine.reconcile()
        let snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(snap.timer, .scheduled(minutes: 1, endsAt: e))
        await assertVolume(rig, "waves", 0.7)
        let pending = await rig.scheduler.pendingTimerCount
        XCTAssertEqual(pending, 1)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.reconcile:noop"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.fade:start"))
    }

    func testReconcileOvershootOver30SecondsStopsImmediately() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        await rig.jumpClock(100) // 到点后超时 40s > 30s

        await rig.engine.reconcile()
        let snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .retainedAfterTimer, "后台超时 >30s 直接停")
        XCTAssertEqual(snap.timer, .none)
        XCTAssertEqual(layerIDs(snap), ["waves"], "层保留")
        let stopAllCount = await rig.mixer.stopAllCount
        let owner = await rig.arbiter.owner
        let releaseCalls = await rig.arbiter.releaseCalls
        let clearCount = await rig.nowPlaying.clearCount
        XCTAssertEqual(stopAllCount, 1)
        XCTAssertNil(owner)
        XCTAssertEqual(releaseCalls, [.sleep])
        XCTAssertGreaterThanOrEqual(clearCount, 1)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.timer:fired"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.reconcile:stop"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.stop:retained"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.fade:start"), "超时直接停，不先响一下再淡")
        XCTAssertFalse(rig.diagnostics.contains("sleep.fade:done"))
        let pending = await rig.scheduler.pendingTimerCount
        XCTAssertEqual(pending, 0)

        // 点一下仍可原样回来（层保留在 mixer）。
        await rig.engine.play()
        let awaited24 = await rig.snapshot()
        XCTAssertEqual(awaited24.phase, .playing)
        await rig.advance(0.5)
        await assertVolume(rig, "waves", 0.7)
    }

    func testReconcileOvershootUnder30SecondsFadesFromElapsed() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        let endsAt = await scheduledEndsAt(rig)
        let e = endsAt ?? .distantPast
        await rig.jumpClock(75) // 到点后超时 15s：应从 endsAt 起按 elapsed 接续淡出

        await rig.engine.reconcile()
        let fading = await fadingState(rig)
        XCTAssertEqual(fading?.minutes, 1)
        XCTAssertEqual(fading?.startedAt, e)
        XCTAssertEqual(fading?.endsAt, e.addingTimeInterval(SleepPolicies.fadeOutSeconds))
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(snap.timer, .fading(minutes: 1, startedAt: e,
                                           endsAt: e.addingTimeInterval(SleepPolicies.fadeOutSeconds)))
        await assertVolume(rig, "waves", 0.7 * 0.5) // elapsed 15 → master 0.5
        let owner = await rig.arbiter.owner
        XCTAssertEqual(owner, .sleep)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.timer:fired"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.fade:start"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.reconcile:fade"))

        // 剩余 15s 走完 → retained。
        await rig.advance(15)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .retainedAfterTimer)
        XCTAssertEqual(snap.timer, .none)
        XCTAssertEqual(layerIDs(snap), ["waves"])
        let stopAllCount = await rig.mixer.stopAllCount
        XCTAssertEqual(stopAllCount, 1)
        let awaited25 = await rig.arbiter.owner
        XCTAssertNil(awaited25)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.fade:done"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.stop:retained"))
    }

    func testReconcileMidFadeUpdatesMasterAndStopsAtEnd() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        let endsAt = await scheduledEndsAt(rig)
        let e = endsAt ?? .distantPast
        await rig.advance(60) // 淡出开始（startedAt = e）
        await rig.advance(5)  // elapsed 5 → master 25/30
        await assertVolume(rig, "waves", 0.7 * (25.0 / 30.0))

        await rig.jumpClock(10) // 后台又过了 10s：总 elapsed 15
        await rig.engine.reconcile()
        let fading = await fadingState(rig)
        XCTAssertEqual(fading?.startedAt, e)
        XCTAssertEqual(fading?.endsAt, e.addingTimeInterval(SleepPolicies.fadeOutSeconds))
        await assertVolume(rig, "waves", 0.7 * 0.5)
        let awaited26 = await rig.snapshot()
        XCTAssertEqual(awaited26.phase, .playing)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.reconcile:fade"))

        await rig.advance(15) // 到 endsAt
        let snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .retainedAfterTimer)
        XCTAssertEqual(snap.timer, .none)
        let awaited27 = await rig.arbiter.owner
        XCTAssertNil(awaited27)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.fade:done"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.stop:retained"))
    }

    func testReconcileWhilePausedAtExpiryClearsWithoutRetained() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        await rig.engine.pause()
        await rig.jumpClock(70) // 到点后超时 10s，但处于暂停

        await rig.engine.reconcile()
        let snap = await rig.snapshot()
        XCTAssertEqual(snap.timer, .none)
        XCTAssertEqual(snap.phase, .paused, "暂停到点不清层、不置 retained")
        XCTAssertEqual(layerIDs(snap), ["waves"])
        let owner = await rig.arbiter.owner
        let releaseCalls = await rig.arbiter.releaseCalls
        let stopAllCount = await rig.mixer.stopAllCount
        XCTAssertEqual(owner, .sleep)
        XCTAssertTrue(releaseCalls.isEmpty)
        XCTAssertEqual(stopAllCount, 0)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.timer:fired"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.reconcile:cleared"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.fade:start"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.stop:retained"))
    }

    func testReconcileWhileIdleAtExpiryClears() async {
        let rig = await SleepTestRig()
        await rig.start()
        await setTimer(rig, 1)
        await rig.jumpClock(70)

        await rig.engine.reconcile()
        let snap = await rig.snapshot()
        XCTAssertEqual(snap.timer, .none)
        XCTAssertEqual(snap.phase, .idle)
        let owner = await rig.arbiter.owner
        let releaseCalls = await rig.arbiter.releaseCalls
        let acquireCalls = await rig.arbiter.acquireCalls
        let mixerCalls = await rig.mixer.calls
        XCTAssertNil(owner)
        XCTAssertTrue(releaseCalls.isEmpty)
        XCTAssertTrue(acquireCalls.isEmpty)
        XCTAssertTrue(mixerCalls.isEmpty)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.timer:fired"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.reconcile:cleared"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.stop:retained"))
    }

    func testReconcileDuringPausedFadePastEndRetains() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        await rig.advance(60)
        await rig.advance(10)
        await rig.engine.pause()
        let awaited28 = await rig.snapshot()
        XCTAssertEqual(awaited28.phase, .paused)
        await rig.jumpClock(25) // 淡出窗口已过（总 elapsed 35s）

        await rig.engine.reconcile()
        let snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .retainedAfterTimer, "淡出中暂停按绝对时间走完 → retained")
        XCTAssertEqual(snap.timer, .none)
        XCTAssertEqual(layerIDs(snap), ["waves"])
        let owner = await rig.arbiter.owner
        let stopAllCount = await rig.mixer.stopAllCount
        let releaseCalls = await rig.arbiter.releaseCalls
        XCTAssertNil(owner)
        XCTAssertEqual(stopAllCount, 1)
        XCTAssertEqual(releaseCalls, [.sleep])
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.reconcile:stop"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.fade:done"))
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.stop:retained"))
    }

    // MARK: - 下载 / 资产 / 提示

    func testDownloadFailureSetsNoticeAndRetryClears() async {
        let rig = await SleepTestRig()
        await rig.start()
        await rig.assets.failDownload("heavy-rain", .decodeFailed)

        await rig.engine.download("heavy-rain")
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.notice, SleepNotice(kind: .downloadFailed,
                                                message: FailureCopy.sleepDownloadFailed("大雨")))
        XCTAssertEqual(snap.notice?.message, "「大雨」没下载成功，检查网络后再试")
        XCTAssertTrue(snap.assets.downloaded.isEmpty, "失败不得标记为已下载")
        var downloadCalls = await rig.assets.downloadCalls
        XCTAssertEqual(downloadCalls, ["heavy-rain"])
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.notice:downloadFailed"))
        XCTAssertFalse(rig.diagnostics.contains("sleep.asset:"), "下载资产诊断由 AssetStore 发，引擎不重复")

        // 重试成功：清提示、快照资产经 changes() 更新。
        await rig.assets.clearDownloadFailures()
        await rig.engine.download("heavy-rain")
        let downloaded = await rig.waitUntil { await rig.snapshot().assets.downloaded == ["heavy-rain"] }
        XCTAssertTrue(downloaded, "下载成功后 assets.changes 应更新快照")
        snap = await rig.snapshot()
        XCTAssertNil(snap.notice, "重试成功清除下载类提示")
        XCTAssertEqual(snap.assets.downloaded, ["heavy-rain"])
        downloadCalls = await rig.assets.downloadCalls
        XCTAssertEqual(downloadCalls, ["heavy-rain", "heavy-rain"])
    }

    func testDownloadCategoryPartialFailureSetsPartialNotice() async {
        let rig = await SleepTestRig()
        await rig.start()
        await rig.assets.failDownload("heavy-rain", .decodeFailed)
        await rig.assets.failDownload("thunder", .httpStatus(500))

        await rig.engine.downloadCategory(.rain)
        let partialDownloaded = await rig.waitUntil { await rig.snapshot().assets.downloaded.count == 6 }
        XCTAssertTrue(partialDownloaded, "部分成功后 6 条应经 changes() 反映到快照")
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.notice, SleepNotice(kind: .downloadPartial,
                                                message: FailureCopy.sleepDownloadPartial("大雨")))
        XCTAssertEqual(snap.notice?.message, "「大雨」没下载成功，其余已下载")
        XCTAssertEqual(snap.assets.downloaded.count, 6)
        XCTAssertFalse(snap.assets.downloaded.contains("heavy-rain"))
        XCTAssertFalse(snap.assets.downloaded.contains("thunder"))
        XCTAssertTrue(snap.assets.downloaded.contains("light-rain"))
        let categoryCalls = await rig.assets.downloadCategoryCalls
        XCTAssertEqual(categoryCalls, [.rain])
        let downloadCalls = await rig.assets.downloadCalls
        XCTAssertEqual(downloadCalls.count, 8, "整类逐条下载 8 条；失败继续")
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.notice:downloadPartial"))

        // 重试整类：补齐失败的 2 条并清提示（不冒充全成功，也不残留 partial）。
        await rig.assets.clearDownloadFailures()
        await rig.engine.downloadCategory(.rain)
        let allDownloaded = await rig.waitUntil { await rig.snapshot().assets.downloaded.count == 8 }
        XCTAssertTrue(allDownloaded)
        snap = await rig.snapshot()
        XCTAssertNil(snap.notice)
        XCTAssertEqual(snap.assets.downloaded.count, 8)
        XCTAssertTrue(snap.assets.downloaded.contains("heavy-rain"))
        XCTAssertTrue(snap.assets.downloaded.contains("thunder"))
    }

    func testDownloadCategoryAllFailUsesSingleFailureCopy() async {
        let rig = await SleepTestRig()
        await rig.start()
        for sound in SleepCatalog.sounds(in: .rain) {
            await rig.assets.failDownload(sound.id, .timeout)
        }
        await rig.engine.downloadCategory(.rain)
        let snap = await rig.snapshot()
        XCTAssertEqual(snap.notice, SleepNotice(kind: .downloadFailed,
                                                message: FailureCopy.sleepDownloadFailed("细雨")))
        XCTAssertEqual(snap.notice?.message, "「细雨」没下载成功，检查网络后再试",
                       "全部失败不能说「其余已下载」")
        XCTAssertTrue(snap.assets.downloaded.isEmpty)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.notice:downloadFailed"))
    }

    func testDownloadCategorySuccessClearsDownloadNotice() async {
        let rig = await SleepTestRig()
        await rig.start()
        await rig.assets.failDownload("heavy-rain", .decodeFailed)
        await rig.engine.downloadCategory(.rain)
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.notice?.kind, .downloadPartial)

        await rig.assets.clearDownloadFailures()
        await rig.engine.downloadCategory(.noise)
        let noiseDownloaded = await rig.waitUntil { await rig.snapshot().assets.downloaded.count == 10 }
        XCTAssertTrue(noiseDownloaded, "雨 7 条成功 + 噪声 3 条")
        snap = await rig.snapshot()
        XCTAssertNil(snap.notice, "后续下载成功应清掉下载类提示")
        XCTAssertEqual(snap.assets.downloaded.count, 10, "雨 7 条成功 + 噪声 3 条")
        XCTAssertTrue(snap.assets.downloaded.contains("white-noise"))
        XCTAssertTrue(snap.assets.downloaded.contains("brown-noise"))
    }

    func testAssetChangesUpdateSnapshot() async {
        let rig = await SleepTestRig()
        await rig.start()
        let status = SleepAssetStatus(downloaded: ["river", "waves"], downloading: ["wind"],
                                      downloadBytes: 2048, cacheBytes: 4096)
        await rig.assets.emitStatus(status)
        let updated = await rig.waitUntil { await rig.snapshot().assets == status }
        XCTAssertTrue(updated, "assets.changes → 快照资产应更新")
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.assets, status)

        let next = SleepAssetStatus(downloaded: ["river"], downloading: [],
                                    downloadBytes: 1024, cacheBytes: 0)
        await rig.assets.emitStatus(next)
        let updatedAgain = await rig.waitUntil { await rig.snapshot().assets == next }
        XCTAssertTrue(updatedAgain)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.assets.downloaded, ["river"])
        XCTAssertEqual(snap.assets.cacheBytes, 0)
    }

    func testRemoveDownloadRemoveAllAndClearCacheForwardAndProject() async {
        let rig = await SleepTestRig(downloaded: ["river", "waves"])
        await rig.start()
        let initial = await rig.snapshot()
        XCTAssertEqual(initial.assets.downloaded, ["river", "waves"])

        await rig.engine.removeDownload("river")
        let removed = await rig.waitUntil { await rig.snapshot().assets.downloaded == ["waves"] }
        XCTAssertTrue(removed, "removeDownload 后经 changes() 投影到快照")
        var snap = await rig.snapshot()
        XCTAssertEqual(snap.assets.downloaded, ["waves"])
        let removeCalls = await rig.assets.removeDownloadCalls
        XCTAssertEqual(removeCalls, ["river"])

        await rig.engine.removeAllDownloads()
        let clearedDownloads = await rig.waitUntil { await rig.snapshot().assets.downloaded.isEmpty }
        XCTAssertTrue(clearedDownloads)
        snap = await rig.snapshot()
        XCTAssertTrue(snap.assets.downloaded.isEmpty)
        let removeAllCalls = await rig.assets.removeAllDownloadsCalls
        XCTAssertEqual(removeAllCalls, 1)

        await rig.engine.clearCache()
        snap = await rig.snapshot()
        XCTAssertEqual(snap.assets.cacheBytes, 0)
        let clearCacheCalls = await rig.assets.clearCacheCalls
        XCTAssertEqual(clearCacheCalls, 1)
        XCTAssertNil(snap.notice, "清理/删除成功不产生错误提示")
    }

    // MARK: - 边界：淡出中关层 / 关闭中重开 / 未知 id / 定时状态

    func testToggleOffDuringFadeKeepsFadeForRemainingLayers() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "waves")
        await tap(rig, "wind")
        await rig.advance(0.5)
        await setTimer(rig, 1)
        await rig.advance(60) // 淡出开始
        await rig.advance(10) // elapsed 10 → master 2/3

        // 淡出中关掉一层：不是「开始/恢复/套组合/重置」→ 不取消淡出。
        await tap(rig, "waves")
        var snap = await rig.snapshot()
        XCTAssertEqual(layerIDs(snap), ["wind"])
        let awaited29 = await fadingState(rig)
        XCTAssertNotNil(awaited29, "关层不取消淡出")
        XCTAssertNotNil(snap.timer.endsAt)

        // 0.5s 后旧层包络归零卸下；wind 剩 1 层（trim=1），elapsed=10.5 → master=0.65。
        await rig.advance(0.5)
        let stopOrder = await rig.mixer.stopOrder
        XCTAssertEqual(stopOrder, ["waves"])
        await assertVolume(rig, "wind", 0.7 * (19.5 / 30.0))

        // 淡出窗口余下 19.5s 走完 → retained，只保留 wind。
        await rig.advance(19.5)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .retainedAfterTimer)
        XCTAssertEqual(layerIDs(snap), ["wind"])
        XCTAssertEqual(snap.timer, .none)
        let stopAllCount = await rig.mixer.stopAllCount
        XCTAssertEqual(stopAllCount, 1)
        let awaited30 = await rig.arbiter.owner
        XCTAssertNil(awaited30)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.stop:retained"))
    }

    func testToggleOnWhileClosingReactivatesWithoutReload() async {
        let rig = await SleepTestRig()
        await rig.start()
        await tap(rig, "heavy-rain")
        await rig.advance(0.5)
        await assertVolume(rig, "heavy-rain", 0.7)

        await tap(rig, "heavy-rain") // off：包络开始淡出（仍在 mixer）
        await rig.advance(0.2)       // 6 拍 → envelope 0.6，音量 0.42
        await assertVolume(rig, "heavy-rain", 0.42)
        let awaited31 = await rig.mixer.stopOrder.isEmpty
        XCTAssertTrue(awaited31)

        await tap(rig, "heavy-rain") // 关闭收尾中再打开 → 热层重新激活，不重新取流/装载
        var snap = await rig.snapshot()
        XCTAssertEqual(layerIDs(snap), ["heavy-rain"])
        XCTAssertEqual(snap.phase, .playing)
        let playableCalls = await rig.assets.playableCalls
        let loadOrder = await rig.mixer.loadOrder
        let playOrder = await rig.mixer.playOrder
        XCTAssertEqual(playableCalls, ["heavy-rain"])
        XCTAssertEqual(loadOrder, ["heavy-rain"])
        XCTAssertEqual(playOrder.count, 2)
        let awaited32 = await rig.mixer.stopOrder.isEmpty
        XCTAssertTrue(awaited32, "包络未到 0 前不卸层")

        await rig.advance(0.5)
        await assertVolume(rig, "heavy-rain", 0.7)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(layerIDs(snap), ["heavy-rain"])
    }

    func testUnknownSoundCommandsAreIgnored() async {
        let rig = await SleepTestRig()
        await rig.start()
        await rig.engine.toggleLayer("not-a-sound")
        await rig.engine.setLevel("not-a-sound", 0.5)
        await rig.engine.applyPreset("not-a-preset")
        await rig.engine.download("not-a-sound")
        await rig.engine.downloadCategory(.nature) // 合法分类，空失败 → 全成功
        // 上面 downloadCategory(.nature) 会真实下载 12 条（假件）；先只验证未知 id 无副作用。
        let snap = await rig.snapshot()
        XCTAssertTrue(snap.layers.isEmpty)
        XCTAssertEqual(snap.phase, .idle)
        XCTAssertEqual(snap.levels.count, 84)
        let mixerCalls = await rig.mixer.calls
        let acquireCalls = await rig.arbiter.acquireCalls
        let playableCalls = await rig.assets.playableCalls
        XCTAssertTrue(mixerCalls.isEmpty)
        XCTAssertTrue(acquireCalls.isEmpty)
        XCTAssertTrue(playableCalls.isEmpty)
        let removeCalls = await rig.assets.removeDownloadCalls
        XCTAssertTrue(removeCalls.isEmpty)
    }

    func testTimerStateEndsAtAndRemainingSeconds() {
        let base = TestSleepClock.baseNow
        let endsAt = base.addingTimeInterval(900)
        XCTAssertNil(SleepTimerState.none.endsAt)
        XCTAssertEqual(SleepTimerState.scheduled(minutes: 15, endsAt: endsAt).endsAt, endsAt)
        let fading = SleepTimerState.fading(minutes: 15, startedAt: base, endsAt: endsAt)
        XCTAssertEqual(fading.endsAt, endsAt)
        XCTAssertEqual(fading.minutes, 15)
        XCTAssertEqual(SleepTimerRules.clampMinutes(0), 1)
        XCTAssertEqual(SleepTimerRules.clampMinutes(721), 720)
        XCTAssertEqual(SleepTimerRules.clampMinutes(15), 15)
        // UI 倒计时同源：endsAt 版（ceil）：刚设 1 分钟 59.2s 仍显示 60；到点 0。
        XCTAssertEqual(SleepTimerRules.remainingSeconds(endsAt: endsAt, now: endsAt.addingTimeInterval(-59.2)), 60)
        XCTAssertEqual(SleepTimerRules.remainingSeconds(endsAt: endsAt, now: endsAt.addingTimeInterval(-0.1)), 1)
        XCTAssertEqual(SleepTimerRules.remainingSeconds(endsAt: endsAt, now: endsAt), 0)
        XCTAssertEqual(SleepTimerRules.remainingSeconds(endsAt: endsAt, now: endsAt.addingTimeInterval(5)), 0)
        XCTAssertEqual(SleepTimerRules.remainingSeconds(endsAt: nil, now: base), 0)
    }

    func testTimerSetWhileIdleSurvivesLayerStartAndFires() async {
        let rig = await SleepTestRig()
        await rig.start()
        await setTimer(rig, 1) // 未播放也可设定时
        var snap = await rig.snapshot()
        let endsAt = await scheduledEndsAt(rig)
        let e = endsAt ?? .distantPast
        XCTAssertEqual(snap.timer, .scheduled(minutes: 1, endsAt: e))
        XCTAssertEqual(snap.phase, .idle)
        let pending = await rig.scheduler.pendingTimerCount
        XCTAssertEqual(pending, 1)

        await tap(rig, "waves")
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertEqual(snap.timer, .scheduled(minutes: 1, endsAt: e), "开层不取消定时")

        await rig.advance(60) // 到点（endsAt = base + 60）
        let fading = await fadingState(rig)
        XCTAssertEqual(fading?.startedAt, e)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .playing)
        await assertVolume(rig, "waves", 0.7)

        await rig.advance(30)
        snap = await rig.snapshot()
        XCTAssertEqual(snap.phase, .retainedAfterTimer)
        XCTAssertEqual(layerIDs(snap), ["waves"])
        XCTAssertEqual(snap.timer, .none)
    }

    // MARK: - 冷层并行准备（Z-2；12-21 集群）

    func testApplyPresetPreparesColdLayersConcurrently() async {
        let rig = await SleepTestRig()
        await rig.start()
        let ids = ["waves", "wind", "seagulls"]
        for id in ids { await rig.assets.gateNextPlayable(SleepSoundID(id)) }

        let task = Task { await rig.engine.applyPreset("seaside") }
        let allReached = await rig.waitUntil {
            for id in ids {
                if !(await rig.assets.isPlayableGateReached(SleepSoundID(id))) { return false }
            }
            return true
        }
        XCTAssertTrue(allReached, "3 层冷取流必须并发启动：串行只会先到达第 1 个 gate")

        // 最先放行的层应立即起播，不等慢层（首层就绪即响）。
        await rig.assets.openPlayableGate(SleepSoundID("seagulls"))
        let firstPlaying = await rig.waitUntil {
            let snap = await rig.snapshot()
            return snap.layers.first { $0.id == SleepSoundID("seagulls") }?.phase == .playing
                && snap.phase == .playing
        }
        XCTAssertTrue(firstPlaying, "seagulls 放行后应立即起播，不等 waves/wind")
        // 首层就绪必须开始淡入出声（不能只把快照置 playing、音量仍为 0 等最慢层）。
        await rig.advance(0.2)
        let firstVolume = await rig.mixer.volume(of: SleepSoundID("seagulls")) ?? 0
        XCTAssertGreaterThan(firstVolume, 0,
                             "首层就绪后应开始淡入出声（旧缺陷：ticker 等全部冷层结束才启动，首声=最慢层）")
        let stillPreparing = await rig.snapshot().layers
            .filter { $0.phase == .preparing }.map(\.id.rawValue)
        XCTAssertEqual(Set(stillPreparing), Set(["waves", "wind"]),
                       "首层起播时其余冷层仍应是 preparing")

        await rig.assets.openPlayableGate(SleepSoundID("waves"))
        await rig.assets.openPlayableGate(SleepSoundID("wind"))
        await task.value
        await rig.settle()
        let snap = await rig.snapshot()
        XCTAssertEqual(Set(layerIDs(snap)), Set(ids))
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertTrue(rig.diagnostics.contains("sleep.preset:timing:seaside:layers=3,"),
                      "组合就绪应记录 sleep.preset:timing：\(rig.diagnostics.messages.filter { $0.contains("timing") })")
        XCTAssertTrue(rig.diagnostics.contains("sleep.prepare:timing:waves:fetchMs="))
        let owner = await rig.arbiter.owner
        XCTAssertEqual(owner, .sleep)
    }

    func testApplyPresetOneColdLayerFailureKeepsOthersAndOwner() async {
        let rig = await SleepTestRig()
        await rig.start()
        for id in ["waves", "wind", "seagulls"] {
            await rig.assets.gateNextPlayable(SleepSoundID(id))
        }
        await rig.assets.failPlayable("wind", .decodeFailed)

        let task = Task { await rig.engine.applyPreset("seaside") }
        let allReached = await rig.waitUntil {
            for id in ["waves", "wind", "seagulls"] {
                if !(await rig.assets.isPlayableGateReached(SleepSoundID(id))) { return false }
            }
            return true
        }
        XCTAssertTrue(allReached, "单层失败场景仍应三层并发启动")
        for id in ["waves", "wind", "seagulls"] {
            await rig.assets.openPlayableGate(SleepSoundID(id))
        }
        await task.value
        await rig.settle()

        let snap = await rig.snapshot()
        XCTAssertEqual(Set(layerIDs(snap)), Set(["waves", "seagulls"]),
                       "单层失败只移除该层，其余层保留")
        XCTAssertEqual(snap.phase, .playing)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.prepare:failed:wind:source"))
        let owner = await rig.arbiter.owner
        XCTAssertEqual(owner, .sleep, "仍有成功层时保持 owner")
        let releaseCalls = await rig.arbiter.releaseCalls
        XCTAssertTrue(releaseCalls.isEmpty, "有成功层时不得 release")
    }

    func testApplyPresetAllColdLayersFailReleasesOwnerOnce() async {
        let rig = await SleepTestRig()
        await rig.start()
        for id in ["waves", "wind", "seagulls"] {
            await rig.assets.gateNextPlayable(SleepSoundID(id))
            await rig.assets.failPlayable(SleepSoundID(id), .timeout)
        }
        let task = Task { await rig.engine.applyPreset("seaside") }
        let allReached = await rig.waitUntil {
            for id in ["waves", "wind", "seagulls"] {
                if !(await rig.assets.isPlayableGateReached(SleepSoundID(id))) { return false }
            }
            return true
        }
        XCTAssertTrue(allReached)
        for id in ["waves", "wind", "seagulls"] {
            await rig.assets.openPlayableGate(SleepSoundID(id))
        }
        await task.value
        await rig.settle()

        let snap = await rig.snapshot()
        XCTAssertTrue(snap.layers.isEmpty)
        XCTAssertEqual(snap.phase, .idle)
        let owner = await rig.arbiter.owner
        XCTAssertNil(owner)
        let releaseCalls = await rig.arbiter.releaseCalls
        XCTAssertEqual(releaseCalls, [.sleep], "全失败时 owner 只释放一次")
        XCTAssertNotNil(snap.notice, "失败应有提示（不静默）")
    }

    func testResumePlaybackPreparesColdLayersConcurrently() async {
        let rig = await SleepTestRig()
        await rig.start()
        for id in ["waves", "wind"] {
            await rig.assets.gateNextPlayable(SleepSoundID(id))
        }
        let first = Task { await rig.engine.toggleLayer("waves") }
        let wavesReached = await rig.waitUntil {
            return await rig.assets.isPlayableGateReached(SleepSoundID("waves"))
        }
        XCTAssertTrue(wavesReached)
        let second = Task { await rig.engine.toggleLayer("wind") }
        let windReached = await rig.waitUntil {
            return await rig.assets.isPlayableGateReached(SleepSoundID("wind"))
        }
        XCTAssertTrue(windReached)

        // 让位：取消进行中的准备，但保留 active 层（live 为空）。
        await rig.engine.yieldToMusic()
        await rig.assets.openPlayableGate(SleepSoundID("waves"))
        await rig.assets.openPlayableGate(SleepSoundID("wind"))
        await first.value
        await second.value
        await rig.settle()

        // 再点播放恢复：两条冷层应并行重新准备（gate 断言；串行只会先到第 1 个 gate）。
        for id in ["waves", "wind"] {
            await rig.assets.gateNextPlayable(SleepSoundID(id))
        }
        let resume = Task { await rig.engine.play() }
        let allReached = await rig.waitUntil {
            for id in ["waves", "wind"] {
                if !(await rig.assets.isPlayableGateReached(SleepSoundID(id))) { return false }
            }
            return true
        }
        XCTAssertTrue(allReached, "resumePlayback 应并行准备冷层：串行只会先到达第 1 个 gate")
        await rig.assets.openPlayableGate(SleepSoundID("waves"))
        await rig.assets.openPlayableGate(SleepSoundID("wind"))
        await resume.value
        await rig.settle()

        let snap = await rig.snapshot()
        XCTAssertEqual(Set(layerIDs(snap)), Set(["waves", "wind"]))
        XCTAssertEqual(snap.phase, .playing)
        let owner = await rig.arbiter.owner
        XCTAssertEqual(owner, .sleep)
    }

    func testDoubleToggleDuringAcquireDoesNotDuplicateLayerOrFetch() async {
        let rig = await SleepTestRig()
        await rig.start()
        await rig.arbiter.holdNextAcquire()

        let first = Task { await rig.engine.toggleLayer("heavy-rain") }
        let reached = await rig.waitUntil { await rig.arbiter.isAcquireGateReached() }
        XCTAssertTrue(reached, "首次点击应卡在 arbiter.acquire 闸门")

        // acquire await 期间再次点同一卡 = 取消；不得再进 prepare/fetch。
        let second = Task { await rig.engine.toggleLayer("heavy-rain") }
        await second.value
        await rig.arbiter.releaseAcquireGate()
        await first.value
        await rig.settle()

        let snap = await rig.snapshot()
        XCTAssertTrue(snap.layers.isEmpty, "双击取消后不应留下层（更不得重复登记）")
        XCTAssertEqual(snap.phase, .idle)
        let owner = await rig.arbiter.owner
        XCTAssertNil(owner, "acquire 迟到完成也必须释放 owner，不能泄漏")
        let playableCalls = await rig.assets.playableCalls
        XCTAssertTrue(playableCalls.isEmpty, "acquire 期间已取消：不得再发起取流")
        let acquireCalls = await rig.arbiter.acquireCalls
        XCTAssertEqual(acquireCalls, [.sleep], "取消路径不应再发起第二次 acquire")
    }

    // MARK: - 预热（Z-4；12-21 拍板：当前分类 + 6 套内置组合层；蜂窝也预热）

    func testPrefetchWarmsCurrentCategoryAndBuiltInPresetsWithoutOwnerOrPhaseChange() async {
        let rig = await SleepTestRig()
        await rig.start()
        let rain = Set(SleepCatalog.sounds(in: .rain).map(\.id))
        let presetIDs = Set(SleepCatalog.builtInPresets.flatMap { $0.mix.map(\.soundID) })
        let expected = rain.union(presetIDs)

        await rig.engine.prefetch(category: .rain)
        let calls = await rig.assets.prefetchCalls
        XCTAssertEqual(calls.count, 1, "一次预热调用")
        XCTAssertEqual(calls.first?.count ?? -1, expected.count, "预热集合 = 当前分类 + 6 套内置组合层去重")
        XCTAssertEqual(Set(calls.first?.map(\.rawValue) ?? []), Set(expected.map(\.rawValue)))
        XCTAssertTrue(rain.isSubset(of: Set(calls.first ?? [])), "当前分类全部在预热集合")
        for preset in SleepCatalog.builtInPresets {
            for item in preset.mix {
                XCTAssertTrue((calls.first ?? []).contains(item.soundID),
                              "内置组合层 \(item.soundID.rawValue) 应在预热集合")
            }
        }

        let snap = await rig.snapshot()
        XCTAssertTrue(snap.layers.isEmpty)
        XCTAssertEqual(snap.phase, .idle)
        XCTAssertNil(snap.notice)
        let owner = await rig.arbiter.owner
        XCTAssertNil(owner, "预热不占 owner")
        let acquireCalls = await rig.arbiter.acquireCalls
        XCTAssertTrue(acquireCalls.isEmpty, "预热不 acquire")
        let releaseCalls = await rig.arbiter.releaseCalls
        XCTAssertTrue(releaseCalls.isEmpty)
        XCTAssertTrue(rig.diagnostics.contains("sleep.warmup:start:rain:count=\(expected.count)"))
        XCTAssertTrue(rig.diagnostics.contains("sleep.warmup:done:rain:ok=\(expected.count),failed=0,ms="))
    }

    func testPrefetchFailureIsSilentAndDiagnosed() async {
        let rig = await SleepTestRig()
        await rig.start()
        await rig.assets.failPrefetch("heavy-rain", .timeout)
        let rain = Set(SleepCatalog.sounds(in: .rain).map(\.id))
        let presetIDs = Set(SleepCatalog.builtInPresets.flatMap { $0.mix.map(\.soundID) })
        let total = rain.union(presetIDs).count

        await rig.engine.prefetch(category: .rain)
        let snap = await rig.snapshot()
        XCTAssertNil(snap.notice, "预热失败必须静默（不弹 notice）")
        XCTAssertTrue(snap.layers.isEmpty)
        XCTAssertEqual(snap.phase, .idle)
        let owner = await rig.arbiter.owner
        XCTAssertNil(owner)
        XCTAssertTrue(rig.diagnostics.containsExact("sleep.warmup:failed:heavy-rain:timeout"))
        XCTAssertTrue(rig.diagnostics.contains("sleep.warmup:done:rain:ok=\(total - 1),failed=1,ms="))
    }
}
