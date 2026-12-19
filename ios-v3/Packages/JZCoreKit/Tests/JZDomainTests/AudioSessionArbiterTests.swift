import Foundation
import XCTest
import JZCore
@testable import JZDomain

/// S3-7：三 owner 音频会话仲裁（FR-PLAY-014 / FR-SLEEP-006 / FR-REC-002；架构 §5.12）。
///
/// 不变量（全表）：
/// - 任意时刻最多一个 owner；
/// - `acquire` 同 owner 幂等（music/sleep 重新激活会话、yielder 不重复调、不清锁屏）；
/// - 切 owner 顺序固定：置新 owner → 清旧锁屏 → 旧 yielder 恰好一次 → 新 owner 为 music/sleep 才
///   `session.activateForPlayback()`（recognize 不调）；切换途中不 `deactivate`；
/// - `release(owner)` 仅 owner 匹配时生效（否则 stale-release 诊断 + no-op）；匹配则 owner=nil + 清锁屏 +
///   `session.deactivate()`；
/// - `beginRecognitionCapture` = acquire(.recognize) + capture.begin（失败 release 并 rethrow）；
/// - `endRecognitionCapture` 在 owner 被抢后不碰 capture/session。
final class AudioSessionArbiterTests: XCTestCase {
    private struct Harness {
        let arbiter: AudioSessionArbiter
        let session: FakeSession
        let capture: FakeCaptureSession
        let nowPlaying: FakeNowPlaying
        let log: FakeCallLog
        let diagnostics: FakeDiagnostics
    }

    private func makeHarness(captureFailure: AppFailure? = nil) -> Harness {
        let log = FakeCallLog()
        let session = FakeSession(log: log)
        let capture = FakeCaptureSession(failure: captureFailure, log: log)
        let nowPlaying = FakeNowPlaying(log: log)
        let diagnostics = FakeDiagnostics()
        let arbiter = AudioSessionArbiter(session: session, capture: capture,
                                          nowPlaying: nowPlaying, diagnostics: diagnostics)
        return Harness(arbiter: arbiter, session: session, capture: capture,
                       nowPlaying: nowPlaying, log: log, diagnostics: diagnostics)
    }

    private func item(_ title: String) -> NowPlayingItem {
        NowPlayingItem(title: title, artist: "歌手", album: "专辑", duration: 200,
                       position: 0, isPlaying: true, artworkURL: nil)
    }

    private func registerLoggingYielder(_ owner: AudioOwner, on arbiter: AudioSessionArbiter,
                                        log: FakeCallLog) async {
        await arbiter.registerYielder(owner) {
            let current = await arbiter.currentOwner()?.rawValue ?? "nil"
            await log.append("yield:\(owner.rawValue):owner=\(current)")
        }
    }

    // MARK: - 初始状态 / 入页不 acquire

    func testInitDoesNotAcquireOrTouchSessionNowPlayingOrCapture() async {
        let h = makeHarness()

        let owner = await h.arbiter.currentOwner()
        XCTAssertNil(owner, "创建仲裁器不自带 owner（入页/启动不 acquire）")
        let sessionCalls = await h.session.calls
        XCTAssertTrue(sessionCalls.isEmpty, "未 acquire 不碰会话")
        let captureCalls = await h.capture.calls
        XCTAssertTrue(captureCalls.isEmpty, "未开始识曲不碰采集")
        let ops = await h.nowPlaying.ops
        XCTAssertTrue(ops.isEmpty, "未切换不清锁屏")
        XCTAssertTrue(h.diagnostics.recorded.isEmpty, "未发生仲裁不写诊断")

        // 取 scoped 端口只是拿视图：不改变 owner、不碰会话/锁屏/采集。
        _ = h.arbiter.nowPlayingPort(for: .music)
        _ = h.arbiter.nowPlayingPort(for: .sleep)
        _ = h.arbiter.nowPlayingPort(for: .recognize)
        let stillNil = await h.arbiter.currentOwner()
        XCTAssertNil(stillNil)
        let activations = await h.session.activations
        XCTAssertEqual(activations, 0)
        let deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 0)
        let clears = await h.nowPlaying.cleared
        XCTAssertEqual(clears, 0)
    }

    // MARK: - 切 owner 顺序（music/sleep/recognize 全组合的显式用例）

    func testMusicToSleepClearsLockScreenYieldsMusicThenActivatesSleep() async {
        let h = makeHarness()
        await registerLoggingYielder(.music, on: h.arbiter, log: h.log)
        await registerLoggingYielder(.sleep, on: h.arbiter, log: h.log)

        await h.arbiter.acquire(.music)
        await h.arbiter.nowPlayingPort(for: .music).update(item("歌A"))
        await h.arbiter.acquire(.sleep)

        let owner = await h.arbiter.currentOwner()
        XCTAssertEqual(owner, .sleep, "切换后 owner 只有 sleep 一个")
        let entries = await h.log.entries
        XCTAssertEqual(entries, [
            "session.activate",
            "nowPlaying.update:歌A",
            "nowPlaying.clear",
            "yield:music:owner=sleep",
            "session.activate",
        ], "顺序：置新 owner → 清旧锁屏 → 旧 yielder（此时 owner 已是 sleep）→ 新 owner 激活")
        let sessionCalls = await h.session.calls
        XCTAssertEqual(sessionCalls, [.activate, .activate], "切换途中不 deactivate")
        let deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 0)
        let yieldCount = await h.log.count(prefix: "yield:")
        XCTAssertEqual(yieldCount, 1, "旧 yielder 恰好一次")
        let sleepYields = await h.log.count(prefix: "yield:sleep")
        XCTAssertEqual(sleepYields, 0, "新 owner 的 yielder 不调")
        let clears = await h.nowPlaying.cleared
        XCTAssertEqual(clears, 1, "切 owner 清一次旧锁屏")
        let recorded = h.diagnostics.recorded
        XCTAssertTrue(recorded.contains("audio.owner:acquire:music"))
        XCTAssertTrue(recorded.contains("audio.owner:acquire:sleep"))
        XCTAssertTrue(recorded.contains("audio.owner:yield:music->sleep"))
        XCTAssertFalse(recorded.contains { $0.contains("stale-release") })
    }

    func testSleepToMusicClearsLockScreenYieldsSleepThenActivatesMusic() async {
        let h = makeHarness()
        await registerLoggingYielder(.music, on: h.arbiter, log: h.log)
        await registerLoggingYielder(.sleep, on: h.arbiter, log: h.log)

        await h.arbiter.acquire(.sleep)
        await h.arbiter.nowPlayingPort(for: .sleep).update(item("助眠模式"))
        await h.arbiter.acquire(.music)

        let owner = await h.arbiter.currentOwner()
        XCTAssertEqual(owner, .music)
        let entries = await h.log.entries
        XCTAssertEqual(entries, [
            "session.activate",
            "nowPlaying.update:助眠模式",
            "nowPlaying.clear",
            "yield:sleep:owner=music",
            "session.activate",
        ], "sleep→music：清助眠锁屏 → 助眠 yielder 停声（owner 已是 music）→ 激活音乐会话")
        let sessionCalls = await h.session.calls
        XCTAssertEqual(sessionCalls, [.activate, .activate], "切换途中不 deactivate")
        let deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 0)
        let yieldCount = await h.log.count(prefix: "yield:")
        XCTAssertEqual(yieldCount, 1, "旧 yielder 恰好一次")
        let musicYields = await h.log.count(prefix: "yield:music")
        XCTAssertEqual(musicYields, 0, "新 owner 的 yielder 不调")
        let recorded = h.diagnostics.recorded
        XCTAssertTrue(recorded.contains("audio.owner:yield:sleep->music"))
        XCTAssertFalse(recorded.contains { $0.contains("stale-release") })
    }

    func testRecognizeToMusicAndSleepSwitchesClearLockScreenAndNeverDeactivate() async {
        for target in [AudioOwner.music, AudioOwner.sleep] {
            let h = makeHarness()
            await registerLoggingYielder(.music, on: h.arbiter, log: h.log)
            await registerLoggingYielder(.sleep, on: h.arbiter, log: h.log)
            await registerLoggingYielder(.recognize, on: h.arbiter, log: h.log)

            try? await h.arbiter.beginRecognitionCapture()
            await h.arbiter.acquire(target)

            let owner = await h.arbiter.currentOwner()
            XCTAssertEqual(owner, target, "recognize→\(target.rawValue)：owner 为新 owner")
            let entries = await h.log.entries
            XCTAssertEqual(entries, [
                "capture.begin",
                "nowPlaying.clear",
                "yield:recognize:owner=\(target.rawValue)",
                "session.activate",
            ], "recognize→\(target.rawValue)：清锁屏 → 旧 recognize yielder → 新 owner 激活；途中不 deactivate")
            let activations = await h.session.activations
            XCTAssertEqual(activations, 1, "recognize→\(target.rawValue)：仅新 owner 激活一次")
            let deactivations = await h.session.deactivations
            XCTAssertEqual(deactivations, 0)
            let yieldCount = await h.log.count(prefix: "yield:")
            XCTAssertEqual(yieldCount, 1)
            let recorded = h.diagnostics.recorded
            XCTAssertTrue(recorded.contains("audio.owner:yield:recognize->\(target.rawValue)"))
        }
    }

    func testMusicToRecognizeDoesNotActivatePlaybackForRecognizeAndEndReleases() async {
        let h = makeHarness()
        await registerLoggingYielder(.music, on: h.arbiter, log: h.log)
        await registerLoggingYielder(.recognize, on: h.arbiter, log: h.log)

        await h.arbiter.acquire(.music)
        await h.arbiter.nowPlayingPort(for: .music).update(item("歌A"))
        try? await h.arbiter.beginRecognitionCapture()

        var owner = await h.arbiter.currentOwner()
        XCTAssertEqual(owner, .recognize)
        var entries = await h.log.entries
        XCTAssertEqual(entries, [
            "session.activate",
            "nowPlaying.update:歌A",
            "nowPlaying.clear",
            "yield:music:owner=recognize",
            "capture.begin",
        ], "music→recognize：清锁屏 → 暂停音乐 yielder → 采集 begin；recognize 不调 activateForPlayback")
        var activations = await h.session.activations
        XCTAssertEqual(activations, 1, "recognize 不额外激活播放会话（采集会话由 capture.begin 负责）")
        var deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 0)

        await h.arbiter.endRecognitionCapture()

        owner = await h.arbiter.currentOwner()
        XCTAssertNil(owner, "采集结束 release(.recognize)：owner=nil")
        entries = await h.log.entries
        XCTAssertEqual(entries, [
            "session.activate",
            "nowPlaying.update:歌A",
            "nowPlaying.clear",
            "yield:music:owner=recognize",
            "capture.begin",
            "capture.end",
            "nowPlaying.clear",
            "session.deactivate",
        ], "endRecognitionCapture = capture.end + release(.recognize)：capture.end → 清锁屏 → deactivate")
        let captureCalls = await h.capture.calls
        XCTAssertEqual(captureCalls, [.begin, .end])
        activations = await h.session.activations
        XCTAssertEqual(activations, 1)
        deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 1)
        let clears = await h.nowPlaying.cleared
        XCTAssertEqual(clears, 2, "切 recognize 清一次 + 结束时 release 清一次")
    }

    func testSleepToRecognizeYieldsSleepWithoutPlaybackActivation() async {
        let h = makeHarness()
        await registerLoggingYielder(.sleep, on: h.arbiter, log: h.log)
        await h.arbiter.acquire(.sleep)
        await h.arbiter.nowPlayingPort(for: .sleep).update(item("助眠模式"))
        try? await h.arbiter.beginRecognitionCapture()

        let owner = await h.arbiter.currentOwner()
        XCTAssertEqual(owner, .recognize)
        let entries = await h.log.entries
        XCTAssertEqual(entries, [
            "session.activate",
            "nowPlaying.update:助眠模式",
            "nowPlaying.clear",
            "yield:sleep:owner=recognize",
            "capture.begin",
        ], "sleep→recognize：清助眠锁屏 → 助眠 yielder → 采集 begin；recognize 不调激活")
        let activations = await h.session.activations
        XCTAssertEqual(activations, 1, "recognize 不调 activateForPlayback")
        let deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 0)
        let clears = await h.nowPlaying.cleared
        XCTAssertEqual(clears, 1)
        let yieldCount = await h.log.count(prefix: "yield:")
        XCTAssertEqual(yieldCount, 1)
        let recorded = h.diagnostics.recorded
        XCTAssertTrue(recorded.contains("audio.owner:yield:sleep->recognize"))
    }

    // MARK: - 同 owner 幂等

    func testSameOwnerAcquireIsIdempotentAndReactivatesSessionForMusicAndSleep() async {
        // music → music
        let music = makeHarness()
        await registerLoggingYielder(.music, on: music.arbiter, log: music.log)
        await music.arbiter.acquire(.music)
        await music.arbiter.nowPlayingPort(for: .music).update(item("歌A"))
        await music.arbiter.acquire(.music)

        var owner = await music.arbiter.currentOwner()
        XCTAssertEqual(owner, .music)
        var activations = await music.session.activations
        XCTAssertEqual(activations, 2, "同 owner 再 acquire：music 重新激活会话")
        let musicClears = await music.nowPlaying.cleared
        XCTAssertEqual(musicClears, 0, "同 owner 不清锁屏")
        let musicOps = await music.nowPlaying.ops
        XCTAssertEqual(musicOps, [.update(item("歌A"))], "同 owner 不产生额外清屏/写入")
        let musicYields = await music.log.count(prefix: "yield:")
        XCTAssertEqual(musicYields, 0, "同 owner 不调 yielder")
        let musicDeactivations = await music.session.deactivations
        XCTAssertEqual(musicDeactivations, 0)

        // sleep → sleep
        let sleep = makeHarness()
        await registerLoggingYielder(.sleep, on: sleep.arbiter, log: sleep.log)
        await sleep.arbiter.acquire(.sleep)
        await sleep.arbiter.nowPlayingPort(for: .sleep).update(item("助眠模式"))
        await sleep.arbiter.acquire(.sleep)

        owner = await sleep.arbiter.currentOwner()
        XCTAssertEqual(owner, .sleep)
        activations = await sleep.session.activations
        XCTAssertEqual(activations, 2, "同 owner 再 acquire：sleep 重新激活会话")
        let sleepClears = await sleep.nowPlaying.cleared
        XCTAssertEqual(sleepClears, 0, "同 owner 不清锁屏")
        let sleepOps = await sleep.nowPlaying.ops
        XCTAssertEqual(sleepOps, [.update(item("助眠模式"))])
        let sleepYields = await sleep.log.count(prefix: "yield:")
        XCTAssertEqual(sleepYields, 0, "同 owner 不调 yielder")

        // recognize → recognize
        let rec = makeHarness()
        await registerLoggingYielder(.recognize, on: rec.arbiter, log: rec.log)
        try? await rec.arbiter.beginRecognitionCapture()
        await rec.arbiter.acquire(.recognize)

        owner = await rec.arbiter.currentOwner()
        XCTAssertEqual(owner, .recognize)
        activations = await rec.session.activations
        XCTAssertEqual(activations, 0, "同 owner recognize：不调 activateForPlayback")
        let recClears = await rec.nowPlaying.cleared
        XCTAssertEqual(recClears, 0)
        let recYields = await rec.log.count(prefix: "yield:")
        XCTAssertEqual(recYields, 0, "同 owner 不调 yielder")
        let recDeactivations = await rec.session.deactivations
        XCTAssertEqual(recDeactivations, 0)
        let recCapture = await rec.capture.calls
        XCTAssertEqual(recCapture, [.begin], "同 owner acquire 不重复 capture.begin")
    }

    // MARK: - release / stale release

    func testReleaseMatchingOwnerClearsNowPlayingAndDeactivates() async {
        let h = makeHarness()
        await h.arbiter.acquire(.music)
        await h.arbiter.nowPlayingPort(for: .music).update(item("歌A"))
        await h.arbiter.release(.music)

        var owner = await h.arbiter.currentOwner()
        XCTAssertNil(owner)
        var entries = await h.log.entries
        XCTAssertEqual(entries, [
            "session.activate",
            "nowPlaying.update:歌A",
            "nowPlaying.clear",
            "session.deactivate",
        ], "release 匹配：owner=nil → 清锁屏 → deactivate")
        var ops = await h.nowPlaying.ops
        XCTAssertEqual(ops, [.update(item("歌A")), .clear])
        var calls = await h.session.calls
        XCTAssertEqual(calls, [.activate, .deactivate])
        let recorded = h.diagnostics.recorded
        XCTAssertTrue(recorded.contains("audio.owner:release:music"))
        XCTAssertTrue(recorded.contains("audio.session:deactivate"))
        XCTAssertFalse(recorded.contains { $0.contains("stale-release") })

        // sleep 对称。
        let s = makeHarness()
        await s.arbiter.acquire(.sleep)
        await s.arbiter.nowPlayingPort(for: .sleep).update(item("助眠模式"))
        await s.arbiter.release(.sleep)

        owner = await s.arbiter.currentOwner()
        XCTAssertNil(owner)
        entries = await s.log.entries
        XCTAssertEqual(entries, [
            "session.activate",
            "nowPlaying.update:助眠模式",
            "nowPlaying.clear",
            "session.deactivate",
        ])
        ops = await s.nowPlaying.ops
        XCTAssertEqual(ops, [.update(item("助眠模式")), .clear])
        calls = await s.session.calls
        XCTAssertEqual(calls, [.activate, .deactivate])
        XCTAssertTrue(s.diagnostics.recorded.contains("audio.owner:release:sleep"))
    }

    func testMatchingReleaseAppliesToEveryOwner() async {
        for owner in AudioOwner.allCases {
            let h = makeHarness()
            await h.arbiter.acquire(owner)
            await h.arbiter.nowPlayingPort(for: owner).update(item("锁屏"))
            await h.arbiter.release(owner)

            let after = await h.arbiter.currentOwner()
            XCTAssertNil(after, "\(owner.rawValue)：匹配 release 后 owner=nil")
            let clears = await h.nowPlaying.cleared
            XCTAssertEqual(clears, 1, "\(owner.rawValue)：release 清锁屏")
            let deactivations = await h.session.deactivations
            XCTAssertEqual(deactivations, 1, "\(owner.rawValue)：release 调一次 deactivate")
            let ops = await h.nowPlaying.ops
            XCTAssertEqual(ops, [.update(item("锁屏")), .clear])
        }
    }

    func testStaleReleaseIsNoOpAndDiagnosed() async {
        let h = makeHarness()
        await h.arbiter.acquire(.music)
        await h.arbiter.acquire(.sleep)
        var clears = await h.nowPlaying.cleared
        XCTAssertEqual(clears, 1)

        // 旧 owner（music）迟到 release：新 owner（sleep）还在，不能撤会话/清锁屏。
        await h.arbiter.release(.music)
        var owner = await h.arbiter.currentOwner()
        XCTAssertEqual(owner, .sleep, "旧 owner 迟到 release 不影响新 owner")
        var deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 0, "stale release 不 deactivate")
        clears = await h.nowPlaying.cleared
        XCTAssertEqual(clears, 1, "stale release 不清锁屏")
        XCTAssertTrue(h.diagnostics.recorded.contains("audio.owner:stale-release:music"))

        // 新 owner 的端口仍可写锁屏（迟到 release 没把路由弄坏）。
        await h.arbiter.nowPlayingPort(for: .sleep).update(item("助眠模式"))
        var updated = await h.nowPlaying.updated
        XCTAssertEqual(updated.map(\.title), ["助眠模式"])

        // 不匹配的 owner（recognize）同样 no-op。
        await h.arbiter.release(.recognize)
        owner = await h.arbiter.currentOwner()
        XCTAssertEqual(owner, .sleep)
        XCTAssertTrue(h.diagnostics.recorded.contains("audio.owner:stale-release:recognize"))
        deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 0)
        clears = await h.nowPlaying.cleared
        XCTAssertEqual(clears, 1)

        // 匹配 release：清锁屏 + deactivate。
        await h.arbiter.release(.sleep)
        owner = await h.arbiter.currentOwner()
        XCTAssertNil(owner)
        deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 1)
        clears = await h.nowPlaying.cleared
        XCTAssertEqual(clears, 2, "匹配 release 清一次锁屏")

        // owner=nil 时再 release：stale no-op，不重复 deactivate / 清屏 / 动锁屏。
        await h.arbiter.release(.sleep)
        owner = await h.arbiter.currentOwner()
        XCTAssertNil(owner)
        deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 1, "owner=nil 时再 release 为 stale no-op")
        clears = await h.nowPlaying.cleared
        XCTAssertEqual(clears, 2)
        updated = await h.nowPlaying.updated
        XCTAssertEqual(updated.map(\.title), ["助眠模式"])
    }

    // MARK: - AudioSessionPort 别名

    func testActivateForPlaybackAndDeactivateMapToMusicAcquireAndRelease() async {
        let h = makeHarness()
        await h.arbiter.activateForPlayback()
        var owner = await h.arbiter.currentOwner()
        XCTAssertEqual(owner, .music, "activateForPlayback() = acquire(.music)")
        var calls = await h.session.calls
        XCTAssertEqual(calls, [.activate])

        await h.arbiter.deactivate()
        owner = await h.arbiter.currentOwner()
        XCTAssertNil(owner, "deactivate() = release(.music)")
        calls = await h.session.calls
        XCTAssertEqual(calls, [.activate, .deactivate])
        let recorded = h.diagnostics.recorded
        XCTAssertTrue(recorded.contains("audio.owner:acquire:music"))
        XCTAssertTrue(recorded.contains("audio.owner:release:music"))

        // 重复 deactivate：owner 已是 nil → stale-release no-op，不再 deactivate。
        await h.arbiter.deactivate()
        calls = await h.session.calls
        XCTAssertEqual(calls, [.activate, .deactivate], "重复 deactivate 不重复撤会话")
        XCTAssertTrue(h.diagnostics.recorded.contains("audio.owner:stale-release:music"))
    }

    func testActivateForRouteObservationForwardsWithoutOwnerOrNowPlaying() async {
        let h = makeHarness()

        await h.arbiter.activateForRouteObservation()

        let calls = await h.session.calls
        XCTAssertEqual(calls, [.routeObservation], "路由观察只透传会话；不 activateForPlayback")
        let observations = await h.session.routeObservations
        XCTAssertEqual(observations, 1)
        let activations = await h.session.activations
        XCTAssertEqual(activations, 0, "不 acquire 会话 owner")
        let owner = await h.arbiter.currentOwner()
        XCTAssertNil(owner, "路由观察不占 owner（重开暂停态仍停在暂停）")
        let ops = await h.nowPlaying.ops
        XCTAssertTrue(ops.isEmpty, "不写/清锁屏")
        XCTAssertTrue(h.diagnostics.recorded.isEmpty, "不产生 owner 仲裁诊断")

        // 观察期间仍可正常起播：activateForPlayback 抢占为 music，随后 release 正常回 nil。
        await h.arbiter.activateForPlayback()
        let afterPlay = await h.arbiter.currentOwner()
        XCTAssertEqual(afterPlay, .music)
        await h.arbiter.deactivate()
        let afterRelease = await h.arbiter.currentOwner()
        XCTAssertNil(afterRelease)
    }

    func testAllowMixingPassesThroughWithoutChangingOwner() async {
        let h = makeHarness()
        await h.arbiter.allowMixing(true)
        var calls = await h.session.calls
        XCTAssertEqual(calls, [.allowMixing(true)])
        var owner = await h.arbiter.currentOwner()
        XCTAssertNil(owner, "allowMixing 不改变 owner")

        await h.arbiter.acquire(.music)
        await h.arbiter.allowMixing(false)
        calls = await h.session.calls
        XCTAssertEqual(calls, [.allowMixing(true), .activate, .allowMixing(false)])
        owner = await h.arbiter.currentOwner()
        XCTAssertEqual(owner, .music)
        let deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 0)
    }

    // MARK: - 全 owner 切换矩阵（≤1 owner / 顺序 / 不 deactivate / yielder 恰好一次）

    func testFullOwnerSwitchMatrixOrderingAndInvariants() async {
        for from in AudioOwner.allCases {
            for to in AudioOwner.allCases {
                let h = makeHarness()
                await registerLoggingYielder(.music, on: h.arbiter, log: h.log)
                await registerLoggingYielder(.sleep, on: h.arbiter, log: h.log)
                await registerLoggingYielder(.recognize, on: h.arbiter, log: h.log)

                await h.arbiter.acquire(from)
                let ownerAfterFirst = await h.arbiter.currentOwner()
                XCTAssertEqual(ownerAfterFirst, from, "\(from.rawValue)→\(to.rawValue)：首步 owner 正确")
                await h.arbiter.nowPlayingPort(for: from).update(item("旧锁屏"))
                await h.arbiter.acquire(to)

                let ownerAfterSwitch = await h.arbiter.currentOwner()
                XCTAssertEqual(ownerAfterSwitch, to,
                               "\(from.rawValue)→\(to.rawValue)：任意时刻只有一个 owner（切换后为新 owner）")

                var expected = (from == .music || from == .sleep) ? ["session.activate"] : []
                expected += ["nowPlaying.update:旧锁屏"]
                if from == to {
                    expected += (to == .music || to == .sleep) ? ["session.activate"] : []
                } else {
                    expected += ["nowPlaying.clear", "yield:\(from.rawValue):owner=\(to.rawValue)"]
                    if to == .music || to == .sleep { expected += ["session.activate"] }
                }
                let entries = await h.log.entries
                XCTAssertEqual(entries, expected, "\(from.rawValue)→\(to.rawValue)：切换顺序/次数")

                let deactivations = await h.session.deactivations
                XCTAssertEqual(deactivations, 0, "\(from.rawValue)→\(to.rawValue)：切换途中不 deactivate")
                let clears = await h.nowPlaying.cleared
                XCTAssertEqual(clears, from == to ? 0 : 1,
                               "\(from.rawValue)→\(to.rawValue)：仅切 owner 时清旧锁屏")
                let yields = await h.log.count(prefix: "yield:")
                XCTAssertEqual(yields, from == to ? 0 : 1,
                               "\(from.rawValue)→\(to.rawValue)：旧 yielder 恰好一次（同 owner 不调）")
                let recorded = h.diagnostics.recorded
                let yieldToken = "audio.owner:yield:\(from.rawValue)->\(to.rawValue)"
                if from == to {
                    XCTAssertFalse(recorded.contains { $0.contains("yield:") },
                                   "\(from.rawValue)→\(to.rawValue)：同 owner 不记 yield")
                } else {
                    XCTAssertTrue(recorded.contains(yieldToken),
                                  "\(from.rawValue)→\(to.rawValue)：记 yield 诊断")
                }
                XCTAssertFalse(recorded.contains { $0.contains("stale-release") },
                               "\(from.rawValue)→\(to.rawValue)：切换不产生 stale-release")
            }
        }
    }

    // MARK: - beginRecognitionCapture / endRecognitionCapture

    func testBeginRecognitionCaptureFailureReleasesRecognizeAndRethrows() async {
        // 场景一：从 music 切 recognize 时采集会话启动失败。
        let h = makeHarness(captureFailure: .unknown("fake-capture-fail"))
        await registerLoggingYielder(.music, on: h.arbiter, log: h.log)
        await h.arbiter.acquire(.music)

        do {
            try await h.arbiter.beginRecognitionCapture()
            XCTFail("begin 失败必须 rethrow")
        } catch {
            XCTAssertEqual(error, .unknown("fake-capture-fail"), "原样 rethrow 采集失败")
        }

        var owner = await h.arbiter.currentOwner()
        XCTAssertNil(owner, "begin 失败：release(.recognize) → owner=nil")
        var entries = await h.log.entries
        XCTAssertEqual(entries, [
            "session.activate",
            "nowPlaying.clear",
            "yield:music:owner=recognize",
            "capture.begin",
            "nowPlaying.clear",
            "session.deactivate",
        ], "begin 失败路径：切 recognize（暂停音乐）→ capture.begin 抛错 → release(.recognize) 清锁屏并 deactivate")
        let activations = await h.session.activations
        XCTAssertEqual(activations, 1, "recognize 不调 activateForPlayback；只有 music 那次")
        let deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 1)
        let captureCalls = await h.capture.calls
        XCTAssertEqual(captureCalls, [.begin], "begin 失败不调 capture.end")
        let recorded = h.diagnostics.recorded
        XCTAssertTrue(recorded.contains("audio.owner:release:recognize"))
        XCTAssertFalse(recorded.contains { $0.contains("stale-release") })

        // 场景二：从空闲直接 begin 失败：不碰音乐/不清旧锁屏（本来就没有），release 撤会话。
        let idle = makeHarness(captureFailure: .offline)
        do {
            try await idle.arbiter.beginRecognitionCapture()
            XCTFail("begin 失败必须 rethrow")
        } catch {
            XCTAssertEqual(error, .offline)
        }
        owner = await idle.arbiter.currentOwner()
        XCTAssertNil(owner)
        entries = await idle.log.entries
        XCTAssertEqual(entries, ["capture.begin", "nowPlaying.clear", "session.deactivate"])
        let idleActivations = await idle.session.activations
        XCTAssertEqual(idleActivations, 0)
        let idleDeactivations = await idle.session.deactivations
        XCTAssertEqual(idleDeactivations, 1)
    }

    /// 切 recognize 途中被别的 owner 抢走（例如让位 yielder 期间用户点了播放）：
    /// 不再启动采集会话（否则 .playAndRecord 会盖住新 owner 的会话），按取消失败返回，且不误 release 新 owner。
    func testBeginRecognitionCaptureAbortsWhenOwnerStolenDuringSwitch() async {
        let h = makeHarness()
        let arbiter = h.arbiter
        let log = h.log
        // 音乐让位 yielder 内又发生一次 owner 切换（sleep 抢到）。
        await arbiter.registerYielder(.music) { await arbiter.acquire(.sleep) }
        await registerLoggingYielder(.sleep, on: arbiter, log: log)
        await arbiter.acquire(.music)

        do {
            try await arbiter.beginRecognitionCapture()
            XCTFail("owner 在切换途中被抢走：begin 不应继续启动采集")
        } catch {
            XCTAssertEqual(error, .cancelled, "被抢走按取消失败返回")
        }

        let owner = await arbiter.currentOwner()
        XCTAssertEqual(owner, .sleep, "最后抢到的是 sleep，begin 失败不得把它 release 掉")
        let captureCalls = await h.capture.calls
        XCTAssertTrue(captureCalls.isEmpty, "owner 已被抢走：不再调用 capture.begin")
        let activations = await h.session.activations
        XCTAssertEqual(activations, 2, "music 激活 + sleep 抢到激活；recognize 不激活")
        let deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 0, "begin abort 不 deactivate 新 owner 的会话")
        XCTAssertFalse(h.diagnostics.recorded.contains { $0.contains("stale-release") },
                       "未调用 release(.recognize)，不产生 stale-release")
        let entries = await log.entries
        XCTAssertEqual(entries, [
            "session.activate",
            "nowPlaying.clear",
            "nowPlaying.clear",
            "session.activate",
        ], "music→(yield 内) recognize→sleep：每次切 owner 都清旧锁屏；sleep 激活；capture.begin 从未发生")
        let sleepYields = await log.count(prefix: "yield:sleep")
        XCTAssertEqual(sleepYields, 0, "sleep 最终是 owner，未被让位")
    }

    func testEndRecognitionCaptureWhenOwnerIsRecognizeEndsCaptureThenReleases() async {
        let h = makeHarness()
        try? await h.arbiter.beginRecognitionCapture()
        await h.arbiter.endRecognitionCapture()

        let owner = await h.arbiter.currentOwner()
        XCTAssertNil(owner)
        let entries = await h.log.entries
        XCTAssertEqual(entries, [
            "capture.begin",
            "capture.end",
            "nowPlaying.clear",
            "session.deactivate",
        ], "owner==recognize：先 capture.end 再 release(.recognize)（清锁屏 + deactivate）")
        let captureCalls = await h.capture.calls
        XCTAssertEqual(captureCalls, [.begin, .end])
        let activations = await h.session.activations
        XCTAssertEqual(activations, 0)
        let deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 1)
        let clears = await h.nowPlaying.cleared
        XCTAssertEqual(clears, 1)
    }

    func testEndRecognitionCaptureWhenOwnerIsNilOnlyEndsCapture() async {
        // 现实路径：采集会话启动失败 → arbiter 已 release(.recognize)；采集层收尾再调 endRecognitionCapture。
        let h = makeHarness(captureFailure: .unknown("fake-capture-fail"))
        do {
            try await h.arbiter.beginRecognitionCapture()
            XCTFail("begin 失败必须 rethrow")
        } catch {
            // 预期路径：失败已由 begin 抛出并 release。
        }
        let clearsAfterFailure = await h.nowPlaying.cleared
        let deactivationsAfterFailure = await h.session.deactivations
        XCTAssertEqual(clearsAfterFailure, 1)
        XCTAssertEqual(deactivationsAfterFailure, 1)

        await h.arbiter.endRecognitionCapture()

        let owner = await h.arbiter.currentOwner()
        XCTAssertNil(owner)
        let captureCalls = await h.capture.calls
        XCTAssertEqual(captureCalls, [.begin, .end], "owner==nil：只 capture.end")
        let clears = await h.nowPlaying.cleared
        XCTAssertEqual(clears, clearsAfterFailure, "owner==nil：不再清锁屏")
        let deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, deactivationsAfterFailure, "owner==nil：不再 deactivate")
        let entries = await h.log.entries
        XCTAssertEqual(entries, [
            "capture.begin",
            "nowPlaying.clear",
            "session.deactivate",
            "capture.end",
        ], "owner==nil：只补 capture.end，不产生额外会话/锁屏动作")
    }

    func testEndRecognitionCaptureAfterOwnerStolenDoesNotTouchSessionOrCapture() async {
        for thief in [AudioOwner.music, AudioOwner.sleep] {
            let h = makeHarness()
            await registerLoggingYielder(.recognize, on: h.arbiter, log: h.log)
            try? await h.arbiter.beginRecognitionCapture()
            await h.arbiter.acquire(thief)
            let activationsBefore = await h.session.activations
            let deactivationsBefore = await h.session.deactivations
            let clearsBefore = await h.nowPlaying.cleared

            await h.arbiter.endRecognitionCapture()

            let owner = await h.arbiter.currentOwner()
            XCTAssertEqual(owner, thief, "\(thief.rawValue) 抢走 owner 后，迟到的 endRecognitionCapture 不得改变 owner")
            let captureCalls = await h.capture.calls
            XCTAssertEqual(captureCalls, [.begin], "\(thief.rawValue)：不碰 capture（不调 capture.end）")
            let activations = await h.session.activations
            XCTAssertEqual(activations, activationsBefore, "\(thief.rawValue)：不额外 activate")
            let deactivations = await h.session.deactivations
            XCTAssertEqual(deactivations, deactivationsBefore, "\(thief.rawValue)：不 deactivate 新 owner 的会话")
            let clears = await h.nowPlaying.cleared
            XCTAssertEqual(clears, clearsBefore, "\(thief.rawValue)：不再清锁屏")
            XCTAssertEqual(activationsBefore, 1, "\(thief.rawValue) 抢到后激活一次")
            XCTAssertEqual(deactivationsBefore, 0)
        }
    }

    func testEndRecognitionCaptureReentrantFromYielderDuringMusicStealDoesNotTouchCapture() async {
        let h = makeHarness()
        let arbiter = h.arbiter
        let log = h.log
        // 模拟真实接线：音乐抢占时 recognize 的 yielder 会取消采集（内部调 endRecognitionCapture）。
        await arbiter.registerYielder(.recognize) {
            await arbiter.endRecognitionCapture()
            await log.append("yield:recognize:cancelled")
        }
        try? await arbiter.beginRecognitionCapture()
        await arbiter.acquire(.music)

        let owner = await arbiter.currentOwner()
        XCTAssertEqual(owner, .music)
        let entries = await log.entries
        XCTAssertEqual(entries, [
            "capture.begin",
            "nowPlaying.clear",
            "yield:recognize:cancelled",
            "session.activate",
        ], "yielder 内重入 endRecognitionCapture：owner 已是 music → 不碰 capture/session，随后才激活 music")
        let captureCalls = await h.capture.calls
        XCTAssertEqual(captureCalls, [.begin], "重入收尾不调 capture.end（否则会把采集会话配置盖回 music 上）")
        let activations = await h.session.activations
        XCTAssertEqual(activations, 1, "只有 music 的激活")
        let deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 0)
        let clears = await h.nowPlaying.cleared
        XCTAssertEqual(clears, 1)
    }

    // MARK: - registerYielder

    func testRegisterYielderDispatchesByOwnerAndReplacesSameOwnerHandler() async {
        let h = makeHarness()
        let arbiter = h.arbiter
        let log = h.log
        await arbiter.registerYielder(.music) { await log.append("yield:music:first") }
        await arbiter.registerYielder(.music) { await log.append("yield:music:second") }
        await registerLoggingYielder(.sleep, on: arbiter, log: log)
        await registerLoggingYielder(.recognize, on: arbiter, log: log)

        await arbiter.acquire(.music)
        await arbiter.acquire(.sleep)
        var entries = await log.entries
        XCTAssertEqual(entries, [
            "session.activate",
            "nowPlaying.clear",
            "yield:music:second",
            "session.activate",
        ], "同 owner 重复注册：后注册替换旧 handler（不叠加、不重复调）")

        await arbiter.acquire(.music)
        entries = await log.entries
        XCTAssertEqual(Array(entries.suffix(2)), ["yield:sleep:owner=music", "session.activate"],
                       "sleep→music：只调 sleep 的 yielder")

        try? await arbiter.beginRecognitionCapture()
        entries = await log.entries
        XCTAssertEqual(Array(entries.suffix(3)),
                       ["nowPlaying.clear", "yield:music:second", "capture.begin"],
                       "music→recognize：调 music 的 yielder，recognize 不激活会话")
        let firstCount = await log.count("yield:music:first")
        XCTAssertEqual(firstCount, 0, "被替换的旧 handler 不再调用")
    }

    // MARK: - 并发（actor 串行 / 迟到释放不撤新 owner）

    func testConcurrentReleaseFromTwoOwnersHasSingleWinnerAndNoDoubleDeactivate() async {
        let h = makeHarness()
        await h.arbiter.acquire(.music)
        await h.arbiter.acquire(.sleep)
        await h.arbiter.acquire(.music)
        let deactivationsBefore = await h.session.deactivations
        XCTAssertEqual(deactivationsBefore, 0)

        async let musicRelease: Void = h.arbiter.release(.music)
        async let sleepRelease: Void = h.arbiter.release(.sleep)
        _ = await (musicRelease, sleepRelease)

        let owner = await h.arbiter.currentOwner()
        XCTAssertNil(owner, "两个 owner 并发释放：匹配者生效，另一个 stale，最终 owner=nil")
        let deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 1, "只 deactivate 一次（stale 不撤会话）")
        let staleCount = h.diagnostics.recorded.filter { $0.hasPrefix("audio.owner:stale-release:") }.count
        XCTAssertEqual(staleCount, 1, "只有一个 stale-release 诊断")
    }

    func testConcurrentAcquiresLeaveSingleOwnerAndNeverDeactivate() async {
        let h = makeHarness()
        await registerLoggingYielder(.music, on: h.arbiter, log: h.log)
        await registerLoggingYielder(.sleep, on: h.arbiter, log: h.log)
        await registerLoggingYielder(.recognize, on: h.arbiter, log: h.log)
        let arbiter = h.arbiter
        let owners = AudioOwner.allCases
        await withTaskGroup(of: Void.self) { group in
            for index in 0..<24 {
                let target = owners[index % owners.count]
                group.addTask { await arbiter.acquire(target) }
            }
        }

        let owner = await arbiter.currentOwner()
        XCTAssertNotNil(owner, "并发 acquire 后仍恰有一个 owner")
        let deactivations = await h.session.deactivations
        XCTAssertEqual(deactivations, 0, "并发 acquire 全程不 deactivate")
        let finalOwner = owner ?? .music
        await arbiter.release(finalOwner)
        let after = await arbiter.currentOwner()
        XCTAssertNil(after, "并发后按当前 owner release 可正常清空")
        let deactivationsAfter = await h.session.deactivations
        XCTAssertEqual(deactivationsAfter, 1, "只 deactivate 一次")
    }
}
