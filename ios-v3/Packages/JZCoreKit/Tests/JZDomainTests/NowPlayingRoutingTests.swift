import Foundation
import XCTest
import JZCore
@testable import JZDomain

/// S3-7：锁屏 / 远程命令按 owner 路由（D3；旧 2.4.110 根因：音乐/助眠抢写 Now Playing、锁屏命令跟错 owner）。
///
/// - `nowPlayingPort(for:)` 的 `update/clear` 只在当前 owner 匹配时转发；切换途中旧 owner 迟到写入/清除被丢弃；
/// - `commands()` 按当前 owner + 命令白名单过滤：sleep 只收 play/pause/toggle（忽略 next/prev/seek），music 全收；
/// - owner 切换先清旧锁屏再交给新 owner；release 清锁屏；music owner 恢复后重新写歌名。
final class NowPlayingRoutingTests: XCTestCase {
    private struct Harness {
        let arbiter: AudioSessionArbiter
        let session: FakeSession
        let nowPlaying: FakeNowPlaying
        let log: FakeCallLog
    }

    private func makeHarness() -> Harness {
        let log = FakeCallLog()
        let session = FakeSession(log: log)
        let nowPlaying = FakeNowPlaying(log: log)
        let arbiter = AudioSessionArbiter(session: session, capture: FakeCaptureSession(log: log),
                                          nowPlaying: nowPlaying, diagnostics: FakeDiagnostics())
        return Harness(arbiter: arbiter, session: session, nowPlaying: nowPlaying, log: log)
    }

    private func item(_ title: String, isPlaying: Bool = true) -> NowPlayingItem {
        NowPlayingItem(title: title, artist: "歌手", album: "专辑", duration: 200,
                       position: 0, isPlaying: isPlaying, artworkURL: nil)
    }

    private func waitFor(_ condition: @escaping @Sendable () async -> Bool,
                         timeoutMs: Int = 1_500) async {
        let deadline = ContinuousClock().now.advanced(by: .milliseconds(timeoutMs))
        while ContinuousClock().now < deadline {
            if await condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    /// 订阅 music + sleep 两个 scoped 命令流；等底层 `commands()` 被订阅后再返回（避免早发命令丢失）。
    private func subscribeBoth(_ arbiter: AudioSessionArbiter,
                               nowPlaying: FakeNowPlaying) async -> (music: CommandBox, sleep: CommandBox) {
        let musicBox = CommandBox()
        let sleepBox = CommandBox()
        let musicStream = await arbiter.nowPlayingPort(for: .music).commands()
        let sleepStream = await arbiter.nowPlayingPort(for: .sleep).commands()
        Task { for await command in musicStream { await musicBox.append(command) } }
        Task { for await command in sleepStream { await sleepBox.append(command) } }
        await waitFor { await nowPlaying.commandSubscriptions >= 1 }
        return (musicBox, sleepBox)
    }

    // MARK: - update / clear 的 owner 过滤

    func testScopedUpdateAndClearForwardOnlyWhenOwnerMatches() async {
        let h = makeHarness()
        let musicPort = h.arbiter.nowPlayingPort(for: .music)
        let sleepPort = h.arbiter.nowPlayingPort(for: .sleep)

        // owner=nil：两边更新/清除都被丢弃。
        await musicPort.update(item("空闲-音乐"))
        await sleepPort.update(item("空闲-助眠"))
        await musicPort.clear()
        await sleepPort.clear()
        var updated = await h.nowPlaying.updated
        XCTAssertTrue(updated.isEmpty, "无 owner 时锁屏写入全部丢弃")
        var cleared = await h.nowPlaying.cleared
        XCTAssertEqual(cleared, 0, "无 owner 时锁屏清除全部丢弃")
        let emptyOps = await h.nowPlaying.ops
        XCTAssertTrue(emptyOps.isEmpty)

        // music owner：只转发 music 端口。
        await h.arbiter.acquire(.music)
        await musicPort.update(item("歌A"))
        await sleepPort.update(item("助眠-迟到"))
        await sleepPort.clear()
        updated = await h.nowPlaying.updated
        XCTAssertEqual(updated.map(\.title), ["歌A"])
        cleared = await h.nowPlaying.cleared
        XCTAssertEqual(cleared, 0)

        // sleep owner：只转发 sleep 端口；music 迟到写入/清除被丢弃。
        await h.arbiter.acquire(.sleep)
        await musicPort.update(item("歌A-迟到"))
        await sleepPort.update(item("助眠模式"))
        await musicPort.clear()
        updated = await h.nowPlaying.updated
        XCTAssertEqual(updated.map(\.title), ["歌A", "助眠模式"])
        let ops = await h.nowPlaying.ops
        XCTAssertEqual(ops, [.update(item("歌A")), .clear, .update(item("助眠模式"))],
                       "切 owner 清旧锁屏后只留新 owner 的写入；旧 owner 迟到 update/clear 未落到底层")
        cleared = await h.nowPlaying.cleared
        XCTAssertEqual(cleared, 1, "切换时清一次旧锁屏（music→sleep）；旧端口 clear 被丢弃")
    }

    func testScopedClearForwardsOnlyForCurrentOwner() async {
        let h = makeHarness()
        let musicPort = h.arbiter.nowPlayingPort(for: .music)
        let sleepPort = h.arbiter.nowPlayingPort(for: .sleep)
        await h.arbiter.acquire(.music)
        await musicPort.update(item("歌A"))

        await sleepPort.clear()
        var cleared = await h.nowPlaying.cleared
        XCTAssertEqual(cleared, 0, "sleep 端口在 music owner 下 clear 被丢弃")

        await musicPort.clear()
        cleared = await h.nowPlaying.cleared
        XCTAssertEqual(cleared, 1, "music 端口在 music owner 下 clear 转发")

        await h.arbiter.acquire(.sleep)
        cleared = await h.nowPlaying.cleared
        XCTAssertEqual(cleared, 2, "music→sleep 切换清旧锁屏")
        await musicPort.clear()
        cleared = await h.nowPlaying.cleared
        XCTAssertEqual(cleared, 2, "music 端口在 sleep owner 下 clear 被丢弃")
        await sleepPort.clear()
        cleared = await h.nowPlaying.cleared
        XCTAssertEqual(cleared, 3, "sleep 端口在 sleep owner 下 clear 转发")

        await h.arbiter.release(.sleep)
        cleared = await h.nowPlaying.cleared
        XCTAssertEqual(cleared, 4, "release 清锁屏")
        await sleepPort.clear()
        cleared = await h.nowPlaying.cleared
        XCTAssertEqual(cleared, 4, "release 后旧端口 clear 被丢弃")
    }

    // MARK: - 切换途中旧 owner 迟到写入 / 清除被丢弃

    func testOwnerSwitchDropsLateOldOwnerUpdatesAndClear() async {
        let h = makeHarness()
        let musicPort = h.arbiter.nowPlayingPort(for: .music)
        let sleepPort = h.arbiter.nowPlayingPort(for: .sleep)
        await h.arbiter.acquire(.music)
        await musicPort.update(item("旧歌"))

        await h.arbiter.acquire(.sleep)
        let opsAfterSwitch = await h.nowPlaying.ops
        XCTAssertEqual(opsAfterSwitch, [.update(item("旧歌")), .clear], "切 owner 先清旧锁屏")

        // 切换后才到达的旧 owner 写入/清除（例如音乐暂停的迟到 updateNowPlaying）。
        await musicPort.update(item("迟到旧歌"))
        await musicPort.clear()
        let updated = await h.nowPlaying.updated
        XCTAssertEqual(updated.map(\.title), ["旧歌"], "旧 owner 迟到 update 被丢弃")
        let cleared = await h.nowPlaying.cleared
        XCTAssertEqual(cleared, 1, "旧 owner 迟到 clear 被丢弃")
        let ops = await h.nowPlaying.ops
        XCTAssertEqual(ops, opsAfterSwitch, "迟到写入/清除没有落到底层")

        await sleepPort.update(item("助眠模式"))
        let finalOps = await h.nowPlaying.ops
        XCTAssertEqual(finalOps, [.update(item("旧歌")), .clear, .update(item("助眠模式"))],
                       "切换后底层只接受新 owner 的写入")
        let finalUpdated = await h.nowPlaying.updated
        XCTAssertEqual(finalUpdated.map(\.title), ["旧歌", "助眠模式"])
    }

    func testSwitchClearsOldNowPlayingBeforeNewOwnerWrites() async {
        let h = makeHarness()
        let musicPort = h.arbiter.nowPlayingPort(for: .music)
        let sleepPort = h.arbiter.nowPlayingPort(for: .sleep)
        await h.arbiter.acquire(.music)
        await musicPort.update(item("歌A"))
        await h.arbiter.acquire(.sleep)
        await sleepPort.update(item("助眠模式"))

        let entries = await h.log.entries
        XCTAssertEqual(entries, [
            "session.activate",
            "nowPlaying.update:歌A",
            "nowPlaying.clear",
            "session.activate",
            "nowPlaying.update:助眠模式",
        ], "清旧锁屏发生在助眠写入之前（旧 owner 不覆盖新 owner）")
        let ops = await h.nowPlaying.ops
        XCTAssertEqual(ops, [.update(item("歌A")), .clear, .update(item("助眠模式"))])
    }

    // MARK: - 远程命令白名单（sleep 只收 play/pause/toggle；music 全收）

    func testSleepReceivesOnlyPlayPauseToggleAndIgnoresTransportCommands() async {
        let h = makeHarness()
        let boxes = await subscribeBoth(h.arbiter, nowPlaying: h.nowPlaying)
        await h.arbiter.acquire(.sleep)

        // 末尾 `.play` 是标记命令：它到达 sleep 说明前面 next/prev/seek 都已被过滤（单泵 FIFO）。
        for command in [NowPlayingCommand.play, .pause, .toggle, .next, .previous, .seek(30), .play] {
            await h.nowPlaying.emit(command)
        }
        await waitFor { await boxes.sleep.received.count == 4 }

        let sleepReceived = await boxes.sleep.received
        XCTAssertEqual(sleepReceived, [.play, .pause, .toggle, .play],
                       "sleep owner：只收 play/pause/toggle；next/previous/seek 不投递")
        let musicReceivedWhileSleep = await boxes.music.received
        XCTAssertTrue(musicReceivedWhileSleep.isEmpty, "sleep owner 时 music 收不到任何远程命令（旧 2.4.110）")

        // 切回 music：music 收到全部命令；sleep 不再收。
        await h.arbiter.acquire(.music)
        for command in [NowPlayingCommand.play, .pause, .toggle, .next, .previous, .seek(45)] {
            await h.nowPlaying.emit(command)
        }
        await waitFor { await boxes.music.received.count == 6 }

        let musicReceived = await boxes.music.received
        XCTAssertEqual(musicReceived, [.play, .pause, .toggle, .next, .previous, .seek(45)],
                       "music owner：六种远程命令全收")
        try? await Task.sleep(for: .milliseconds(80))
        let sleepReceivedAfter = await boxes.sleep.received
        XCTAssertEqual(sleepReceivedAfter, sleepReceived, "music owner 时 sleep 不再收命令")
    }

    func testMusicOwnerReceivesAllRemoteCommands() async {
        let h = makeHarness()
        let boxes = await subscribeBoth(h.arbiter, nowPlaying: h.nowPlaying)
        await h.arbiter.acquire(.music)
        let all: [NowPlayingCommand] = [.play, .pause, .toggle, .next, .previous, .seek(12)]
        for command in all { await h.nowPlaying.emit(command) }
        await waitFor { await boxes.music.received.count == all.count }

        let received = await boxes.music.received
        XCTAssertEqual(received, all, "music owner：play/pause/toggle/next/previous/seek 全收")
        let sleepReceived = await boxes.sleep.received
        XCTAssertTrue(sleepReceived.isEmpty, "music owner 时 sleep 不收命令")
    }

    func testCommandRoutingWhileIdleOrRecognizingDropsAllCommands() async {
        let h = makeHarness()
        let boxes = await subscribeBoth(h.arbiter, nowPlaying: h.nowPlaying)

        // 语义：命令在泵消费时按「当时的 owner」过滤（产品侧不猜 emit 时刻的 owner）。
        // 测试里没有「空 owner 的投递」可等，所以切 owner 前给泵留出消费窗口，再断言未投递；
        // 之后用标记命令确认：切到 sleep 后只收到之后的 play，而不是空闲/识曲期积压的旧命令。
        // 空闲：没有任何 owner，远程键全部丢弃（不会凭空拉起音乐/助眠）。
        await h.nowPlaying.emit(.play)
        await h.nowPlaying.emit(.next)
        let idleDrainWindow = Duration.milliseconds(200)
        try? await Task.sleep(for: idleDrainWindow)
        let idleSleep = await boxes.sleep.received
        let idleMusic = await boxes.music.received
        XCTAssertTrue(idleSleep.isEmpty, "空闲时 sleep 收不到命令")
        XCTAssertTrue(idleMusic.isEmpty, "空闲时 music 收不到命令")

        // 识曲：采集期间音乐/助眠都不该被远程键拉起。
        try? await h.arbiter.beginRecognitionCapture()
        await h.nowPlaying.emit(.play)
        await h.nowPlaying.emit(.pause)
        await h.nowPlaying.emit(.toggle)
        await h.nowPlaying.emit(.next)
        await h.nowPlaying.emit(.previous)
        await h.nowPlaying.emit(.seek(5))
        try? await Task.sleep(for: idleDrainWindow)
        let recognizeSleep = await boxes.sleep.received
        let recognizeMusic = await boxes.music.received
        XCTAssertTrue(recognizeSleep.isEmpty, "识曲期间 sleep 收不到命令")
        XCTAssertTrue(recognizeMusic.isEmpty, "识曲期间 music 收不到命令")

        // 切到 sleep 后再发一条 play 作为标记：空闲/识曲期的命令已在上面的窗口内被丢弃，只有这条到达。
        await h.arbiter.acquire(.sleep)
        await h.nowPlaying.emit(.play)
        await waitFor { await boxes.sleep.received.count == 1 }

        let sleepReceived = await boxes.sleep.received
        XCTAssertEqual(sleepReceived, [.play], "空闲/识曲期间的远程命令全部丢弃；切到 sleep 后只收到之后的 play")
        let musicReceived = await boxes.music.received
        XCTAssertTrue(musicReceived.isEmpty, "空闲/识曲期间 music 收不到任何远程命令")
    }

    // MARK: - 2.4.110 回归：music owner 恢复写歌名 / release 清锁屏

    func testMusicOwnerRestoresNowPlayingSongTitleAfterSleep() async {
        let h = makeHarness()
        let musicPort = h.arbiter.nowPlayingPort(for: .music)
        let sleepPort = h.arbiter.nowPlayingPort(for: .sleep)
        let boxes = await subscribeBoth(h.arbiter, nowPlaying: h.nowPlaying)

        // 音乐播放写歌名。
        await h.arbiter.acquire(.music)
        await musicPort.update(item("晴天"))
        var updated = await h.nowPlaying.updated
        XCTAssertEqual(updated.last?.title, "晴天")
        await h.nowPlaying.emit(.play)
        await waitFor { await boxes.music.received.count == 1 }

        // 切助眠：清旧歌名 → 助眠写「助眠模式」；旧歌迟到写入被丢。
        await h.arbiter.acquire(.sleep)
        await sleepPort.update(item("助眠模式"))
        await musicPort.update(item("晴天-迟到"))
        updated = await h.nowPlaying.updated
        XCTAssertEqual(updated.map(\.title), ["晴天", "助眠模式"],
                       "助眠 owner 下锁屏显示助眠模式，不显示歌名；旧歌迟到写入被丢弃")

        // 音乐抢回 owner（用户点播放/切歌）：清助眠锁屏 → 音乐重新写歌名 → 锁屏恢复歌名。
        await h.arbiter.acquire(.music)
        await musicPort.update(item("晴天"))
        updated = await h.nowPlaying.updated
        XCTAssertEqual(updated.map(\.title), ["晴天", "助眠模式", "晴天"],
                       "music owner 恢复写歌名（旧 2.4.110 回归）")
        let ops = await h.nowPlaying.ops
        XCTAssertEqual(ops, [
            .update(item("晴天")),
            .clear,
            .update(item("助眠模式")),
            .clear,
            .update(item("晴天")),
        ], "每次 owner 切换先清旧锁屏，再交给新 owner 写")

        // 歌名恢复后远程命令也只到 music。
        await h.nowPlaying.emit(.next)
        await waitFor { await boxes.music.received.count == 2 }
        let musicReceived = await boxes.music.received
        XCTAssertEqual(musicReceived, [.play, .next])
        let sleepReceived = await boxes.sleep.received
        XCTAssertTrue(sleepReceived.isEmpty, "music owner 恢复后助眠收不到远程命令")
    }

    func testReleaseClearsNowPlayingAndLateUpdatesAreDropped() async {
        let h = makeHarness()
        let musicPort = h.arbiter.nowPlayingPort(for: .music)
        let sleepPort = h.arbiter.nowPlayingPort(for: .sleep)
        await h.arbiter.acquire(.music)
        await musicPort.update(item("歌A"))
        await h.arbiter.release(.music)

        var ops = await h.nowPlaying.ops
        XCTAssertEqual(ops, [.update(item("歌A")), .clear], "release：清锁屏")
        let owner = await h.arbiter.currentOwner()
        XCTAssertNil(owner)

        await musicPort.update(item("迟到"))
        await sleepPort.update(item("迟到2"))
        await musicPort.clear()
        await sleepPort.clear()
        let updated = await h.nowPlaying.updated
        XCTAssertEqual(updated.map(\.title), ["歌A"], "release 后旧 owner 迟到写入被丢弃")
        let cleared = await h.nowPlaying.cleared
        XCTAssertEqual(cleared, 1, "release 后旧 owner 迟到 clear 被丢弃")
        ops = await h.nowPlaying.ops
        XCTAssertEqual(ops.count, 2, "release 后不再有底层写入/清除")
    }

    // MARK: - 订阅共享（路由只订阅底层 commands() 一次）

    func testScopedCommandStreamsShareSingleUnderlyingSubscription() async {
        let h = makeHarness()
        _ = await subscribeBoth(h.arbiter, nowPlaying: h.nowPlaying)
        let subscriptions = await h.nowPlaying.commandSubscriptions
        XCTAssertEqual(subscriptions, 1, "多个 owner 视图共享一次底层 commands() 订阅（路由只订阅一次）")

        let extra = await h.arbiter.nowPlayingPort(for: .music).commands()
        _ = extra
        let after = await h.nowPlaying.commandSubscriptions
        XCTAssertEqual(after, 1, "重复 commands() 不重复订阅底层")
    }
}
