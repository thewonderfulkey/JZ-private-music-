import XCTest
import Foundation
import JZCore
@testable import JZDomain

/// 识曲引擎（M7-S1）：状态机/取消/暂停顺序/早命中/双通道/闸与兜底/其他版本/历史/预算/诊断。
final class RecognizeEngineTests: XCTestCase {
    private typealias Fixture = RecognizeFixture

    private func collectUntilTerminal(_ stream: AsyncStream<RecognizeState>) -> Task<[RecognizeState], Never> {
        Task {
            var seen: [RecognizeState] = []
            for await state in stream {
                seen.append(state)
                if RecognizeHarnessFactory.isTerminal(state) { break }
            }
            return seen
        }
    }

    private func hours(_ deadline: Deadline) -> Double {
        deadline.remaining.timeInterval
    }

    // MARK: - 权限 / 暂停 / 采集失败

    func testPermissionDeniedFailsWithoutPausingOrStartingCapture() async {
        let harness = RecognizeHarnessFactory.make(permissionGranted: false)
        let stream = await harness.engine.updates()
        let collector = collectUntilTerminal(stream)
        await harness.engine.start(seconds: 12)
        let states = await collector.value

        let state = await harness.engine.state()
        XCTAssertEqual(state, .failed(.permissionDenied))
        XCTAssertEqual(states, [.idle, .failed(.permissionDenied)])

        let permissionRequests = await harness.capture.permissionRequests
        let starts = await harness.capture.starts
        let snapshots = await harness.capture.snapshots
        let pauses = await harness.pauser.pauses
        let log = harness.log.all
        let kugouCalls = await harness.kugou.callCount
        let neteaseCalls = await harness.netease.callCount
        let texts = await harness.search.requestTexts()
        let recorded = await harness.history.recorded

        XCTAssertEqual(permissionRequests, 1)
        XCTAssertEqual(starts, 0)
        XCTAssertEqual(snapshots, 0)
        XCTAssertEqual(pauses, 0)
        XCTAssertEqual(log, ["capture.requestPermission"])
        XCTAssertEqual(kugouCalls, 0)
        XCTAssertEqual(neteaseCalls, 0)
        XCTAssertTrue(texts.isEmpty)
        XCTAssertTrue(recorded.isEmpty)

        let events = harness.diagnostics.recorded
        XCTAssertTrue(events.contains("recognize.start:seconds=12"))
        XCTAssertTrue(events.contains("recognize.permission.denied"))
        XCTAssertTrue(events.contains("recognize.fail:permissionDenied"))
        XCTAssertFalse(events.contains("recognize.cancel"))
    }

    func testPausePlaybackBeforeStartingCapture() async {
        let heard = Fixture.candidate("晴天", duration: 269, mark: .original)
        let main = Fixture.track("m1", "晴天", duration: 269)
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([heard])],
            searchResponses: ["晴天 周杰伦": [main], "晴天": [main]])
        await harness.engine.start(seconds: 12)
        let log = harness.log.all
        let pause = log.firstIndex(of: "playback.pause")
        let start = log.firstIndex(of: "capture.start")
        let permission = log.firstIndex(of: "capture.requestPermission")
        XCTAssertNotNil(pause)
        XCTAssertNotNil(start)
        XCTAssertNotNil(permission)
        if let pause, let start, let permission {
            XCTAssertLessThan(permission, pause)
            XCTAssertLessThan(pause, start, "必须先暂停本机播放再启动采集")
        }
        let pauses = await harness.pauser.pauses
        XCTAssertEqual(pauses, 1)
    }

    func testCaptureStartFailureFailsWithCaptureUnavailable() async {
        let harness = RecognizeHarnessFactory.make(startFailure: .unknown("recognize-no-input"))
        await harness.engine.start(seconds: 12)
        let state = await harness.engine.state()
        XCTAssertEqual(state, .failed(.captureUnavailable))
        let log = harness.log.all
        XCTAssertEqual(log, ["capture.requestPermission", "playback.pause",
                             "capture.beginSession", "capture.start", "capture.endSession"])
        let events = harness.diagnostics.recorded
        XCTAssertTrue(events.contains("recognize.capture.failed:recognize-no-input"))
        XCTAssertTrue(events.contains("recognize.fail:captureUnavailable"))
        let snapshots = await harness.capture.snapshots
        let kugouCalls = await harness.kugou.callCount
        XCTAssertEqual(snapshots, 0)
        XCTAssertEqual(kugouCalls, 0)
    }

    // MARK: - 早命中 / 满时长双通道

    func testEarlyKugouHitStopsAtSixSecondsAndSkipsNetease() async {
        let heard = Fixture.candidate("晴天", artists: ["周杰伦"], duration: 269, mark: .original)
        let main = Fixture.track("m1", "晴天", artists: ["周杰伦"], duration: 269)
        let early = Fixture.snapshot(seconds: 2, fill: 0x22)
        let clock = AutoRecognizeClock()
        let harness = RecognizeHarnessFactory.make(
            earlySnapshot: early,
            kugouResults: [.success([heard])],
            neteaseDefault: .success([Fixture.candidate("网易候选", channel: .netease, rank: 0)]),
            searchResponses: ["晴天 周杰伦": [main], "晴天": [main]],
            clockOverride: clock)
        let stream = await harness.engine.updates()
        let collector = collectUntilTerminal(stream)
        await harness.engine.start(seconds: 12)
        let states = await collector.value

        let state = await harness.engine.state()
        guard case .result(let result) = state else { return XCTFail("应出结果，实际 \(state)") }
        XCTAssertEqual(result.main, main)
        XCTAssertEqual(result.heard, heard)
        XCTAssertEqual(result.mainBadge, "原唱")
        XCTAssertTrue(result.others.isEmpty)
        XCTAssertEqual(result.evidence, "识别依据：酷狗 · 听到《晴天》周杰伦 · 时长 269s · 早命中")

        let ticks = await clock.ticks
        let kugouCalls = await harness.kugou.callCount
        let neteaseCalls = await harness.netease.callCount
        let snapshots = await harness.capture.snapshots
        let stops = await harness.capture.stops
        let cancels = await harness.capture.cancels
        let receivedPCMs = await harness.kugou.receivedPCMs
        let recorded = await harness.history.recorded

        XCTAssertEqual(ticks, 6, "早命中应在第 6 秒收工，不录满 12 秒")
        XCTAssertEqual(kugouCalls, 1)
        XCTAssertEqual(neteaseCalls, 0, "早命中不再请求网易")
        XCTAssertEqual(snapshots, 1)
        XCTAssertEqual(stops, 1)
        XCTAssertEqual(cancels, 0)
        XCTAssertEqual(receivedPCMs, [early.pcm])
        XCTAssertEqual(recorded, [main])

        // 状态序列：idle → listening(12..6) → resolving → result（没有 listening(5)）。
        let expectedListening = (0...6).map {
            RecognizeState.listening(remainingSeconds: 12 - $0, totalSeconds: 12)
        }
        XCTAssertEqual(states.first, .idle)
        XCTAssertEqual(Array(states.dropFirst().prefix(7)), expectedListening)
        XCTAssertEqual(states.count, 10)
        XCTAssertEqual(states[8], .resolving)
        XCTAssertEqual(states.last, .result(result))

        let events = harness.diagnostics.recorded
        XCTAssertTrue(events.contains("recognize.start:seconds=12"))
        XCTAssertTrue(events.contains("recognize.early.kugou:hit=1"))
        XCTAssertTrue(events.contains("recognize.resolve:main=1,others=0"))
        XCTAssertTrue(events.contains("recognize.history:written"))
        XCTAssertFalse(events.contains { $0.hasPrefix("recognize.channel.") },
                       "channel 事件归 adapter；engine 不重复记")
        let earlyCapture = events.first { $0.hasPrefix("recognize.capture.early:peak=") }
        XCTAssertNotNil(earlyCapture, "6s 早问前记录捕获画像（有声样本，供真机标定）")
        XCTAssertTrue(earlyCapture?.contains("active=1.00") ?? false,
                      "6s 快照（2s 采集裁首尾后 1s）在新门槛下全有效：\(earlyCapture ?? "nil")")
        XCTAssertFalse(events.contains { $0.hasPrefix("recognize.capture:") },
                       "早命中不录满、不记满时长画像")

        let requests = await harness.search.requests
        XCTAssertEqual(requests.count, 2)
        XCTAssertEqual(Set(requests.map(\.text)), ["晴天 周杰伦", "晴天"])
        XCTAssertTrue(requests.allSatisfy { !$0.recordHistory })
        XCTAssertTrue(requests.allSatisfy { $0.scope == .all && $0.page == 1 })
        let byText = Dictionary(uniqueKeysWithValues: requests.map { ($0.text, $0.limit) })
        XCTAssertEqual(byText["晴天 周杰伦"] ?? 0, RecognizePolicies.candidateSearchLimit)
        XCTAssertEqual(byText["晴天"] ?? 0, RecognizePolicies.titleSearchLimit)
    }

    func testEarlyMissThenFullRunQueriesBothChannels() async {
        let heard = Fixture.candidate("晴天", artists: ["周杰伦"], duration: 269, mark: .original)
        let main = Fixture.track("m1", "晴天", artists: ["周杰伦"], duration: 269)
        let live = Fixture.track("l1", "晴天 (Live)", artists: ["周杰伦"], duration: 300)
        let early = Fixture.snapshot(seconds: 2, fill: 0x22)
        let full = Fixture.snapshot(seconds: 12, fill: 0x33)
        let clock = AutoRecognizeClock()
        let harness = RecognizeHarnessFactory.make(
            earlySnapshot: early, finalSnapshot: full,
            kugouResults: [.success([]), .success([heard])],
            neteaseResults: [.success([])],
            searchResponses: ["晴天 周杰伦": [main], "晴天": [main, live]],
            clockOverride: clock)
        await harness.engine.start(seconds: 12)

        let state = await harness.engine.state()
        guard case .result(let result) = state else { return XCTFail("应出结果，实际 \(state)") }
        XCTAssertEqual(result.main, main)
        XCTAssertEqual(result.heard, heard)
        XCTAssertEqual(result.mainBadge, "原唱")
        XCTAssertEqual(result.others.map(\.track), [live])
        XCTAssertEqual(result.others.first?.badge, "版本")
        XCTAssertEqual(result.evidence, "识别依据：酷狗 · 听到《晴天》周杰伦 · 时长 269s",
                       "早问未命中后录满解析 → 不标早命中")

        let ticks = await clock.ticks
        let kugouCalls = await harness.kugou.callCount
        let neteaseCalls = await harness.netease.callCount
        let kugouPCMs = await harness.kugou.receivedPCMs
        let neteasePCMs = await harness.netease.receivedPCMs
        let kugouDeadlines = await harness.kugou.deadlines
        let neteaseDeadlines = await harness.netease.deadlines
        let snapshots = await harness.capture.snapshots
        let stops = await harness.capture.stops

        XCTAssertEqual(ticks, 12)
        XCTAssertEqual(kugouCalls, 2, "6s 早问一次 + 满时长一次")
        XCTAssertEqual(neteaseCalls, 1)
        XCTAssertEqual(snapshots, 1)
        XCTAssertEqual(stops, 1)
        XCTAssertEqual(kugouPCMs, [early.pcm, full.pcm])
        XCTAssertEqual(neteasePCMs, [full.pcm])
        // 早问用 6s 预算，满时长两通道各 15s 预算（各传 Deadline）。
        XCTAssertEqual(kugouDeadlines.count, 2)
        XCTAssertLessThanOrEqual(hours(kugouDeadlines[0]), TimeBudget.recognizeChannel.timeInterval + 0.5)
        XCTAssertGreaterThan(hours(kugouDeadlines[0]), 0)
        XCTAssertLessThanOrEqual(hours(kugouDeadlines[1]), TimeBudget.recognizeFinalChannel.timeInterval + 0.5)
        XCTAssertLessThanOrEqual(hours(neteaseDeadlines[0]), TimeBudget.recognizeFinalChannel.timeInterval + 0.5)

        let events = harness.diagnostics.recorded
        XCTAssertTrue(events.contains("recognize.early.kugou:miss"))
        XCTAssertTrue(events.contains("recognize.resolve:main=1,others=1"))
        XCTAssertTrue(events.contains("recognize.history:written"))
        let recorded = await harness.history.recorded
        XCTAssertEqual(recorded, [main])
    }

    func testKugouFailureNeteaseSuccessUsesNetease() async {
        let neteaseCand = Fixture.candidate("晴天", artists: ["周杰伦"], duration: 269,
                                            channel: .netease, rank: 0, mark: .unknown)
        let main = Fixture.track("m1", "晴天", artists: ["周杰伦"], duration: 269)
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([]), .failure(.timeout)],
            neteaseResults: [.success([neteaseCand])],
            searchResponses: ["晴天 周杰伦": [main], "晴天": [main]])
        await harness.engine.start(seconds: 12)

        let state = await harness.engine.state()
        guard case .result(let result) = state else { return XCTFail("应出结果，实际 \(state)") }
        XCTAssertEqual(result.main, main)
        XCTAssertEqual(result.heard, neteaseCand)
        XCTAssertEqual(result.heard.channel, .netease)
        XCTAssertNil(result.mainBadge, "网易无原唱证据 → 不得标原唱")
        XCTAssertEqual(result.evidence, "识别依据：网易 · 听到《晴天》周杰伦 · 时长 269s")
        let recorded = await harness.history.recorded
        XCTAssertEqual(recorded, [main])
        let events = harness.diagnostics.recorded
        XCTAssertTrue(events.contains("recognize.resolve:main=1,others=0"))
        XCTAssertFalse(events.contains { $0.hasPrefix("recognize.fail") })
    }

    func testNeteaseFailureKugouSuccessUsesKugou() async {
        let heard = Fixture.candidate("晴天", artists: ["周杰伦"], duration: 269, mark: .original)
        let main = Fixture.track("m1", "晴天", artists: ["周杰伦"], duration: 269)
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([]), .success([heard])],
            neteaseResults: [.failure(.unknown("recognize-fingerprint-missing"))],
            searchResponses: ["晴天 周杰伦": [main], "晴天": [main]])
        await harness.engine.start(seconds: 12)

        let state = await harness.engine.state()
        guard case .result(let result) = state else { return XCTFail("应出结果，实际 \(state)") }
        XCTAssertEqual(result.main, main)
        XCTAssertEqual(result.heard, heard)
        XCTAssertEqual(result.mainBadge, "原唱")
        XCTAssertEqual(result.evidence, "识别依据：酷狗 · 听到《晴天》周杰伦 · 时长 269s")
        let events = harness.diagnostics.recorded
        XCTAssertFalse(events.contains { $0.hasPrefix("recognize.fail") })
        XCTAssertTrue(events.contains("recognize.resolve:main=1,others=0"))
    }

    func testBothChannelsFailProducesChannelFailedWithReadableReason() async {
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([]), .failure(.timeout)],
            neteaseResults: [.failure(.unknown("recognize-fingerprint-missing"))])
        await harness.engine.start(seconds: 12)

        let expectedReason = "酷狗通道：请求超时，稍后重试；网易通道：识别功能缺失"
        let state = await harness.engine.state()
        XCTAssertEqual(state, .failed(.channelFailed(reason: expectedReason)))
        let detail = FailureCopy.recognizeChannelFailedDetail(expectedReason)
        XCTAssertTrue(detail.contains("酷狗通道"))
        XCTAssertTrue(detail.contains("网易通道"))
        XCTAssertTrue(detail.contains("再试一次"))
        let events = harness.diagnostics.recorded
        XCTAssertTrue(events.contains("recognize.fail:channelFailed"))
        XCTAssertFalse(events.contains { $0.hasPrefix("recognize.resolve") })
        let texts = await harness.search.requestTexts()
        let recorded = await harness.history.recorded
        XCTAssertTrue(texts.isEmpty)
        XCTAssertTrue(recorded.isEmpty)
    }

    func testOneChannelFailsOtherEmptyGivesChannelFailedWithFailedChannelOnly() async {
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([]), .failure(.offline)],
            neteaseResults: [.success([])])
        await harness.engine.start(seconds: 12)
        let state = await harness.engine.state()
        XCTAssertEqual(state, .failed(.channelFailed(reason: "酷狗通道：网络不可用，等网恢复后重试")))
    }

    func testBothChannelsEmptyIsNoMatch() async {
        let clock = AutoRecognizeClock()
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([]), .success([])],
            neteaseResults: [.success([])],
            clockOverride: clock)
        await harness.engine.start(seconds: 12)

        let state = await harness.engine.state()
        XCTAssertEqual(state, .noMatch)
        let ticks = await clock.ticks
        let kugouCalls = await harness.kugou.callCount
        let neteaseCalls = await harness.netease.callCount
        let texts = await harness.search.requestTexts()
        let recorded = await harness.history.recorded
        XCTAssertEqual(ticks, 12)
        XCTAssertEqual(kugouCalls, 2)
        XCTAssertEqual(neteaseCalls, 1)
        XCTAssertTrue(texts.isEmpty)
        XCTAssertTrue(recorded.isEmpty)
        let events = harness.diagnostics.recorded
        XCTAssertFalse(events.contains { $0.hasPrefix("recognize.fail") })
        XCTAssertFalse(events.contains { $0.hasPrefix("recognize.resolve") })
    }

    // MARK: - 没采到声音 / 几乎没声音

    func testNoCapturedPCMFailsWithCaptureUnavailable() async {
        let short = RecognizeCaptureSnapshot(pcm: Data(repeating: 0x11, count: 8_000), peak: 0.5)
        let harness = RecognizeHarnessFactory.make(
            finalSnapshot: short,
            kugouResults: [.success([])],
            neteaseDefault: .success([]))
        await harness.engine.start(seconds: 12)

        let state = await harness.engine.state()
        XCTAssertEqual(state, .failed(.captureUnavailable))
        let kugouCalls = await harness.kugou.callCount
        let neteaseCalls = await harness.netease.callCount
        let texts = await harness.search.requestTexts()
        XCTAssertEqual(kugouCalls, 1, "只做了 6s 早问；满时长不再请求")
        XCTAssertEqual(neteaseCalls, 0)
        XCTAssertTrue(texts.isEmpty)
        let events = harness.diagnostics.recorded
        XCTAssertTrue(events.contains("recognize.capture.failed:short"))
        XCTAssertTrue(events.contains("recognize.fail:captureUnavailable"))
        let recorded = await harness.history.recorded
        XCTAssertTrue(recorded.isEmpty)
    }

    func testTooQuietFailsAndThresholdBoundaryPasses() async {
        let quietEarly = RecognizeFixture.quietSnapshot(seconds: 2)
        let quiet = RecognizeFixture.quietSnapshot(seconds: 12)
        let harness = RecognizeHarnessFactory.make(
            earlySnapshot: quietEarly,
            finalSnapshot: quiet,
            kugouResults: [.success([])],
            neteaseResults: [.success([])])
        await harness.engine.start(seconds: 12)
        let state = await harness.engine.state()
        XCTAssertEqual(state, .failed(.tooQuiet))
        let kugouCalls = await harness.kugou.callCount
        let neteaseCalls = await harness.netease.callCount
        let texts = await harness.search.requestTexts()
        XCTAssertEqual(kugouCalls, 0, "静音连 6s 早问都不发；不再拿静音白问通道")
        XCTAssertEqual(neteaseCalls, 0)
        XCTAssertTrue(texts.isEmpty)
        let events = harness.diagnostics.recorded
        XCTAssertTrue(events.contains("recognize.early.kugou:skip-silent"))
        XCTAssertTrue(events.contains("recognize.fail:tooQuiet"))
        XCTAssertTrue(events.contains { $0.hasPrefix("recognize.capture:peak=") },
                      "诊断页应记录捕获出的 peak/rms/active/wmed/wmax/探针秒数，供真机标定")
        XCTAssertTrue(events.contains { $0.hasPrefix("recognize.capture.early:peak=") },
                      "6s 早问前的同一套画像也要记（安静时同样可标定）")
        XCTAssertFalse(events.contains("recognize.capture.failed:short"))

        // 窗 RMS 刚过门槛（量化：门槛×32767 向下取整 +1，新门槛 0.010 下即 328/32767 ≈ 0.01001）且持续 12s
        // → 不算太小声，满时长走双通道（全空 → noMatch）。
        let boundarySteps = Int((Double(RecognizePolicies.silenceWindowRMSThreshold) * 32767.0).rounded(.down)) + 1
        let boundaryAmplitude = Double(boundarySteps) / 32767.0
        let boundary = RecognizeFixture.snapshot(seconds: 12, amplitude: boundaryAmplitude)
        let boundaryHarness = RecognizeHarnessFactory.make(
            earlySnapshot: quietEarly,
            finalSnapshot: boundary,
            kugouResults: [.success([])],
            neteaseResults: [.success([])])
        await boundaryHarness.engine.start(seconds: 12)
        let boundaryState = await boundaryHarness.engine.state()
        XCTAssertEqual(boundaryState, .noMatch)
        let boundaryKugou = await boundaryHarness.kugou.callCount
        let boundaryNetease = await boundaryHarness.netease.callCount
        XCTAssertEqual(boundaryKugou, 1)
        XCTAssertEqual(boundaryNetease, 1)
    }

    func testSingleClickDoesNotUnlockChannels() async {
        let quietEarly = RecognizeFixture.quietSnapshot(seconds: 2)
        let click = RecognizeCaptureSnapshot(
            pcm: RecognizeFixture.pcm(seconds: 12, base: 0.0005,
                                      burstAt: 5.0, burstSeconds: 0.1, burstAmplitude: 0.4),
            peak: 0.4)
        let harness = RecognizeHarnessFactory.make(
            earlySnapshot: quietEarly,
            finalSnapshot: click,
            kugouResults: [.success([])],
            neteaseResults: [.success([])])
        await harness.engine.start(seconds: 12)
        let state = await harness.engine.state()
        XCTAssertEqual(state, .failed(.tooQuiet), "安静底噪 + 单次瞬态仍是太小声，不能送通道")
        let kugouCalls = await harness.kugou.callCount
        let neteaseCalls = await harness.netease.callCount
        XCTAssertEqual(kugouCalls, 0)
        XCTAssertEqual(neteaseCalls, 0)
    }

    func testQuietEarlySnapshotSkipsAskButAudibleFullStillQueriesBoth() async {
        let quietEarly = RecognizeFixture.quietSnapshot(seconds: 2)
        let audibleFinal = RecognizeFixture.snapshot(seconds: 12)
        let harness = RecognizeHarnessFactory.make(
            earlySnapshot: quietEarly,
            finalSnapshot: audibleFinal,
            kugouResults: [.success([])],
            neteaseResults: [.success([])])
        await harness.engine.start(seconds: 12)
        let state = await harness.engine.state()
        XCTAssertEqual(state, .noMatch)
        let kugouCalls = await harness.kugou.callCount
        let neteaseCalls = await harness.netease.callCount
        XCTAssertEqual(kugouCalls, 1, "6s 静音没有早问；满时长有声才问一次")
        XCTAssertEqual(neteaseCalls, 1)
        let events = harness.diagnostics.recorded
        XCTAssertTrue(events.contains("recognize.early.kugou:skip-silent"))
        XCTAssertFalse(events.contains("recognize.early.kugou:miss"))
    }

    /// 真机 r3b 二次标定的回归画像：安静房间实测底噪 rms≈0.0052（旧门槛 0.004 时 active=11.63s、peak=0.0196）。
    /// 新门槛 0.010 下：6s 与 12s 都判静音 → 不发任何通道请求；两套诊断画像都带窗口分布与多门槛有效秒数。
    func testQuietRoomCalibrationProfileSkipsChannelsAndRecordsDistribution() async {
        let early = RecognizeFixture.snapshot(seconds: 2, amplitude: 0.0052)
        let full = RecognizeFixture.snapshot(seconds: 12, amplitude: 0.0052)
        let harness = RecognizeHarnessFactory.make(
            earlySnapshot: early,
            finalSnapshot: full,
            kugouResults: [.success([])],
            neteaseResults: [.success([])])
        await harness.engine.start(seconds: 12)

        let state = await harness.engine.state()
        XCTAssertEqual(state, .failed(.tooQuiet))
        let kugouCalls = await harness.kugou.callCount
        let neteaseCalls = await harness.netease.callCount
        XCTAssertEqual(kugouCalls, 0, "安静底噪连 6s 早问都不发")
        XCTAssertEqual(neteaseCalls, 0)
        let events = harness.diagnostics.recorded
        XCTAssertTrue(events.contains("recognize.early.kugou:skip-silent"))
        let earlyCapture = events.first { $0.hasPrefix("recognize.capture.early:") }
        let fullCapture = events.first { $0.hasPrefix("recognize.capture:") }
        guard let earlyCapture, let fullCapture else {
            return XCTFail("应记录 6s 与满时长两套捕获画像")
        }
        XCTAssertTrue(earlyCapture.contains("act0.004=1.00"),
                      "6s 快照（裁首尾后 1s）在旧线下全有效：\(earlyCapture)")
        XCTAssertTrue(earlyCapture.contains("act0.010=0.00"),
                      "6s 快照在新线下 0 有效：\(earlyCapture)")
        XCTAssertTrue(fullCapture.contains("rms=0.0052"), "满时长整段 rms：\(fullCapture)")
        XCTAssertTrue(fullCapture.contains("wmed=0.0052") && fullCapture.contains("wmax=0.0052"),
                      "底噪窗口分布：\(fullCapture)")
        XCTAssertTrue(fullCapture.contains("active=0.00"), "新门槛下满时长 0 有效：\(fullCapture)")
        XCTAssertTrue(fullCapture.contains("act0.004=11.00"), "旧线下裁首尾后 11s 全有效：\(fullCapture)")
        XCTAssertTrue(fullCapture.contains("act0.020=0.00"), "0.020 探针下 0 有效：\(fullCapture)")
    }

    // MARK: - 剪辑 / 翻唱 / Live / 同名不同歌手

    func testClipCandidateDoesNotBecomeMainAndStudioWins() async {
        let clipCandidate = Fixture.candidate("晴天 (片段)", artists: ["周杰伦"], duration: 108,
                                              rank: 0, mark: .original)
        let studioCandidate = Fixture.candidate("晴天", artists: ["周杰伦"], duration: 240,
                                                rank: 1, mark: .original)
        let main = Fixture.track("m240", "晴天", artists: ["周杰伦"], duration: 240)
        let clip = Fixture.track("c108", "晴天 (片段)", artists: ["周杰伦"], duration: 108)
        let live = Fixture.track("l250", "晴天 (Live)", artists: ["周杰伦"], duration: 250)
        let hits = [main, clip, live]
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([clipCandidate, studioCandidate])],
            searchResponses: [
                "晴天 (片段) 周杰伦": hits,
                "晴天 周杰伦": hits,
                "晴天": hits,
            ])
        await harness.engine.start(seconds: 12)

        let state = await harness.engine.state()
        guard case .result(let result) = state else { return XCTFail("应出结果，实际 \(state)") }
        XCTAssertEqual(result.main, main, "1:48 片段候选不得当主结果；studio 240 才是主结果")
        XCTAssertEqual(result.heard, studioCandidate)
        XCTAssertEqual(result.mainBadge, "原唱")
        XCTAssertEqual(result.evidence, "识别依据：酷狗 · 听到《晴天》周杰伦 · 时长 240s · 早命中")
        XCTAssertEqual(result.others.map(\.track), [clip, live])
        XCTAssertEqual(result.others.map(\.badge), ["片段", "版本"])
        let recorded = await harness.history.recorded
        XCTAssertEqual(recorded, [main])
    }

    func testLiveCoverAndRemixDoNotBecomeMainForUnknownMark() async {
        let heard = Fixture.candidate("晴天", artists: ["周杰伦"], duration: 269, mark: .unknown)
        let live = Fixture.track("l1", "晴天 (Live)", artists: ["周杰伦"], duration: 269)
        let cover = Fixture.track("c1", "晴天 (Cover)", artists: ["林俊杰"], duration: 269)
        let remix = Fixture.track("r1", "晴天 (DJ版)", artists: ["周杰伦"], duration: 269)
        let hits = [live, cover, remix]
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([heard])],
            searchResponses: ["晴天 周杰伦": hits, "晴天": hits])
        await harness.engine.start(seconds: 12)

        let state = await harness.engine.state()
        guard case .result(let result) = state else { return XCTFail("应出结果，实际 \(state)") }
        XCTAssertNil(result.main, "Live/翻唱/Remix 都不过闸；无平台原唱证据 → 不给播放键")
        XCTAssertNil(result.mainBadge)
        XCTAssertEqual(result.evidence, "识别依据：酷狗 · 听到《晴天》周杰伦 · 时长 269s · 早命中")
        XCTAssertEqual(result.others.count, 3)
        XCTAssertEqual(result.others.map(\.badge), ["版本", "版本", "版本"])
        XCTAssertFalse(result.others.map(\.badge).contains("原唱"))
        let recorded = await harness.history.recorded
        XCTAssertTrue(recorded.isEmpty)
        let events = harness.diagnostics.recorded
        XCTAssertTrue(events.contains("recognize.resolve:main=0,others=3"))
        XCTAssertFalse(events.contains("recognize.history:written"))
    }

    func testStudioResultWinsOverLiveAndCoverWhenAvailable() async {
        let heard = Fixture.candidate("晴天", artists: ["周杰伦"], duration: 269, mark: .original)
        let studio = Fixture.track("s1", "晴天", artists: ["周杰伦"], duration: 269)
        let live = Fixture.track("l1", "晴天 (Live)", artists: ["周杰伦"], duration: 269)
        let cover = Fixture.track("c1", "晴天 (Cover)", artists: ["林俊杰"], duration: 269)
        let hits = [live, cover, studio]
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([heard])],
            searchResponses: ["晴天 周杰伦": hits, "晴天": hits])
        await harness.engine.start(seconds: 12)

        let state = await harness.engine.state()
        guard case .result(let result) = state else { return XCTFail("应出结果，实际 \(state)") }
        XCTAssertEqual(result.main, studio)
        XCTAssertEqual(result.heard, heard)
        XCTAssertEqual(result.mainBadge, "原唱")
        let recorded = await harness.history.recorded
        XCTAssertEqual(recorded, [studio])
    }

    func testSameTitleDifferentSingerDoesNotAutoplay() async {
        let heard = Fixture.candidate("晴天", artists: ["周杰伦"], duration: 200, mark: .unknown)
        let otherSinger = Fixture.track("other", "晴天", artists: ["林俊杰"], duration: 202)
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([heard])],
            searchResponses: ["晴天 周杰伦": [otherSinger], "晴天": [otherSinger]])
        await harness.engine.start(seconds: 12)

        let state = await harness.engine.state()
        guard case .result(let result) = state else { return XCTFail("应出结果，实际 \(state)") }
        XCTAssertNil(result.main)
        XCTAssertEqual(result.heard, heard)
        XCTAssertEqual(result.others.map(\.track), [otherSinger])
        XCTAssertNil(result.others.first?.badge)
        XCTAssertEqual(result.evidence, "识别依据：酷狗 · 听到《晴天》周杰伦 · 时长 200s · 早命中")
        let recorded = await harness.history.recorded
        XCTAssertTrue(recorded.isEmpty)

        // 平台标原唱也不能跨歌手兜底（歌手硬闸）。
        let originalHeard = Fixture.candidate("晴天", artists: ["周杰伦"], duration: 200, mark: .original)
        let originalHarness = RecognizeHarnessFactory.make(
            kugouResults: [.success([originalHeard])],
            searchResponses: ["晴天 周杰伦": [otherSinger], "晴天": [otherSinger]])
        await originalHarness.engine.start(seconds: 12)
        let originalState = await originalHarness.engine.state()
        guard case .result(let originalResult) = originalState else {
            return XCTFail("应出结果，实际 \(originalState)")
        }
        XCTAssertNil(originalResult.main, "同名不同歌手不自动播，也不兜底")
        let originalRecorded = await originalHarness.history.recorded
        XCTAssertTrue(originalRecorded.isEmpty)
    }

    // MARK: - 兜底 / 无主结果

    func testFallbackToPlatformOriginalWhenNoCandidatePassesGate() async {
        let heard = Fixture.candidate("晴天", artists: ["周杰伦"], duration: 240, mark: .original)
        let fallbackTrack = Fixture.track("f232", "晴天", artists: ["周杰伦"], duration: 232)
        let live = Fixture.track("l250", "晴天 (Live)", artists: ["周杰伦"], duration: 250)
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([heard])],
            searchResponses: ["晴天 周杰伦": [fallbackTrack, live], "晴天": [fallbackTrack, live]])
        await harness.engine.start(seconds: 12)

        let state = await harness.engine.state()
        guard case .result(let result) = state else { return XCTFail("应出结果，实际 \(state)") }
        XCTAssertEqual(result.main, fallbackTrack)
        XCTAssertEqual(result.heard, heard, "fallback 时 heard = 平台原唱候选")
        XCTAssertEqual(result.mainBadge, "原唱")
        XCTAssertEqual(result.evidence,
                       "识别依据：酷狗 · 听到《晴天》周杰伦 · 时长 240s · 播放《晴天》周杰伦 · 早命中")
        XCTAssertEqual(result.others.map(\.track), [live])
        XCTAssertEqual(result.others.first?.badge, "版本")
        let recorded = await harness.history.recorded
        XCTAssertEqual(recorded, [fallbackTrack])
        let events = harness.diagnostics.recorded
        XCTAssertTrue(events.contains("recognize.resolve:main=1,others=1"))
        XCTAssertTrue(events.contains("recognize.history:written"))
    }

    func testNoPassAndNoPlatformOriginalGivesMainNilAndOthersFromBroad() async {
        let heard = Fixture.candidate("晴天", artists: ["周杰伦"], duration: 240, mark: .unknown)
        let slow = Fixture.track("s232", "晴天", artists: ["周杰伦"], duration: 232)
        let live = Fixture.track("l250", "晴天 (Live)", artists: ["周杰伦"], duration: 250)
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([heard])],
            searchResponses: ["晴天 周杰伦": [slow], "晴天": [slow, live]])
        await harness.engine.start(seconds: 12)

        let state = await harness.engine.state()
        guard case .result(let result) = state else { return XCTFail("应出结果，实际 \(state)") }
        XCTAssertNil(result.main)
        XCTAssertEqual(result.heard, heard)
        XCTAssertEqual(result.others.map(\.track), [slow, live])
        XCTAssertEqual(result.others.map(\.badge), [nil, "版本"])
        XCTAssertEqual(result.evidence, "识别依据：酷狗 · 听到《晴天》周杰伦 · 时长 240s · 早命中")
        let recorded = await harness.history.recorded
        XCTAssertTrue(recorded.isEmpty)
        let events = harness.diagnostics.recorded
        XCTAssertTrue(events.contains("recognize.resolve:main=0,others=2"))
    }

    // MARK: - 历史 / 重试 / 取消

    func testHistoryReadWriteAndClearForwarding() async {
        let harness = RecognizeHarnessFactory.make()
        let first = Fixture.track("h1", "晴天", duration: 269)
        let second = Fixture.track("h2", "稻香", duration: 220)
        await harness.history.seed([first, second])
        let listed = await harness.engine.history()
        XCTAssertEqual(listed, [first, second])
        await harness.engine.clearHistory()
        let cleared = await harness.engine.history()
        XCTAssertTrue(cleared.isEmpty)
        let clearCalls = await harness.history.clearCalls
        XCTAssertEqual(clearCalls, 1)
    }

    func testRestartFromResultStartsFreshAndWritesNewHistory() async {
        let candidateA = Fixture.candidate("晴天", artists: ["周杰伦"], duration: 269,
                                           rank: 0, mark: .original)
        let candidateB = Fixture.candidate("稻香", artists: ["周杰伦"], duration: 220,
                                           rank: 0, mark: .original)
        let trackA = Fixture.track("a", "晴天", duration: 269)
        let trackB = Fixture.track("b", "稻香", duration: 220)
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([candidateA]), .success([candidateB])],
            searchResponses: [
                "晴天 周杰伦": [trackA], "晴天": [trackA],
                "稻香 周杰伦": [trackB], "稻香": [trackB],
            ])
        await harness.engine.start(seconds: 12)
        let firstState = await harness.engine.state()
        guard case .result(let first) = firstState else { return XCTFail("首轮应出结果") }
        XCTAssertEqual(first.main, trackA)

        await harness.engine.start(seconds: 12)
        let secondState = await harness.engine.state()
        guard case .result(let second) = secondState else { return XCTFail("次轮应出结果") }
        XCTAssertEqual(second.main, trackB, "再次 start 清空旧结果并产出新结果")
        XCTAssertEqual(second.heard, candidateB)

        let recorded = await harness.history.recorded
        XCTAssertEqual(recorded, [trackA, trackB])
        let events = harness.diagnostics.recorded
        XCTAssertEqual(events.filter { $0 == "recognize.cancel" }.count, 0,
                       "result 态 cancel 是 no-op，不记 cancel")
        XCTAssertEqual(events.filter { $0 == "recognize.resolve:main=1,others=0" }.count, 2)
        XCTAssertEqual(events.filter { $0 == "recognize.history:written" }.count, 2)
    }

    func testCancelWhileListeningStopsCaptureAndReturnsIdle() async {
        let clock = GatedRecognizeClock()
        let heard = Fixture.candidate("晴天", duration: 269, mark: .original)
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([heard])],
            clockOverride: clock)
        let startTask = Task { await harness.engine.start(seconds: 12) }
        await clock.waitUntilTicking(1)
        let listening = await harness.engine.state()
        XCTAssertEqual(listening, .listening(remainingSeconds: 12, totalSeconds: 12))

        await harness.engine.cancel()
        let afterCancel = await harness.engine.state()
        XCTAssertEqual(afterCancel, .idle)

        await clock.releaseAll()
        await startTask.value

        let finalState = await harness.engine.state()
        XCTAssertEqual(finalState, .idle)
        let cancels = await harness.capture.cancels
        let stops = await harness.capture.stops
        let kugouCalls = await harness.kugou.callCount
        let texts = await harness.search.requestTexts()
        let recorded = await harness.history.recorded
        XCTAssertEqual(cancels, 1, "取消要停采集")
        XCTAssertEqual(stops, 0)
        XCTAssertEqual(kugouCalls, 0)
        XCTAssertTrue(texts.isEmpty)
        XCTAssertTrue(recorded.isEmpty)
        let events = harness.diagnostics.recorded
        XCTAssertEqual(events.filter { $0 == "recognize.cancel" }.count, 1)
        XCTAssertFalse(events.contains { $0.hasPrefix("recognize.resolve") })

        // 幂等：再 cancel 一次不重复记事件。
        await harness.engine.cancel()
        let again = harness.diagnostics.recorded
        XCTAssertEqual(again.filter { $0 == "recognize.cancel" }.count, 1)
    }

    func testCancelWhileResolvingDoesNotEmitLateResultOrWriteHistory() async {
        let heard = Fixture.candidate("晴天", duration: 269, mark: .original)
        let main = Fixture.track("m1", "晴天", duration: 269)
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([heard])],
            searchResponses: ["晴天 周杰伦": [main], "晴天": [main]])
        await harness.search.hold("晴天 周杰伦")
        let startTask = Task { await harness.engine.start(seconds: 12) }
        await harness.search.waitForRequests(1)
        let resolving = await harness.engine.state()
        XCTAssertEqual(resolving, .resolving)

        await harness.engine.cancel()
        let afterCancel = await harness.engine.state()
        XCTAssertEqual(afterCancel, .idle)
        await harness.search.releaseAll()
        await startTask.value

        let finalState = await harness.engine.state()
        XCTAssertEqual(finalState, .idle, "解析中取消后不得晚到覆盖")
        let recorded = await harness.history.recorded
        XCTAssertTrue(recorded.isEmpty, "取消后不写历史")
        let events = harness.diagnostics.recorded
        XCTAssertEqual(events.filter { $0 == "recognize.cancel" }.count, 1)
        XCTAssertFalse(events.contains { $0.hasPrefix("recognize.resolve") },
                       "取消后不得 emission resolve 事件")
        XCTAssertFalse(events.contains("recognize.history:written"))
    }

    func testCancelInTerminalStatesIsNoOpAndPreservesResult() async {
        let heard = Fixture.candidate("晴天", duration: 269, mark: .original)
        let main = Fixture.track("m1", "晴天", duration: 269)
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([heard])],
            searchResponses: ["晴天 周杰伦": [main], "晴天": [main]])
        await harness.engine.start(seconds: 12)
        let before = await harness.engine.state()
        await harness.engine.cancel()
        let after = await harness.engine.state()
        XCTAssertEqual(after, before, "result 态 cancel no-op，保留结果")
        guard case .result = after else { return XCTFail("应保留 result") }
        let events = harness.diagnostics.recorded
        XCTAssertFalse(events.contains("recognize.cancel"))

        let denied = RecognizeHarnessFactory.make(permissionGranted: false)
        await denied.engine.start(seconds: 12)
        await denied.engine.cancel()
        let deniedState = await denied.engine.state()
        XCTAssertEqual(deniedState, .failed(.permissionDenied), "failed 态 cancel no-op")
        let deniedEvents = denied.diagnostics.recorded
        XCTAssertFalse(deniedEvents.contains("recognize.cancel"))

        let idle = RecognizeHarnessFactory.make()
        await idle.engine.cancel()
        let idleState = await idle.engine.state()
        XCTAssertEqual(idleState, .idle)
        let idleEvents = idle.diagnostics.recorded
        XCTAssertTrue(idleEvents.isEmpty)
    }

    // MARK: - 预算（到点不挂死）

    func testSearchTimeoutReturnsResultWithoutHanging() async {
        let heard = Fixture.candidate("晴天", artists: ["周杰伦"], duration: 269, mark: .original)
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([heard])],
            resolveBudget: .milliseconds(120))
        await harness.search.neverReturn("晴天 周杰伦")
        let started = ContinuousClock().now
        await harness.engine.start(seconds: 12)
        let elapsed = started.duration(to: ContinuousClock().now)

        XCTAssertLessThan(elapsed, .seconds(3), "搜索永不返回也必须在预算内出结果")
        let state = await harness.engine.state()
        guard case .result(let result) = state else { return XCTFail("应出 result，实际 \(state)") }
        XCTAssertNil(result.main)
        XCTAssertNil(result.mainBadge)
        XCTAssertTrue(result.others.isEmpty)
        XCTAssertEqual(result.heard, heard, "超时 heard = 第一个候选")
        XCTAssertEqual(result.evidence, "识别依据：酷狗 · 听到《晴天》周杰伦 · 时长 269s · 早命中")
        let recorded = await harness.history.recorded
        XCTAssertTrue(recorded.isEmpty)
        let events = harness.diagnostics.recorded
        XCTAssertTrue(events.contains("recognize.resolve:timeout"))
        XCTAssertTrue(events.contains("recognize.resolve:main=0,others=0"))
        XCTAssertFalse(events.contains("recognize.history:written"))
    }

    func testBroadSearchTimeoutKeepsResolvedMain() async {
        let heard = Fixture.candidate("晴天", artists: ["周杰伦"], duration: 269, mark: .original)
        let main = Fixture.track("m1", "晴天", artists: ["周杰伦"], duration: 269)
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([heard])],
            searchResponses: ["晴天 周杰伦": [main]],
            resolveBudget: .milliseconds(140))
        await harness.search.neverReturn("晴天")
        let started = ContinuousClock().now
        await harness.engine.start(seconds: 12)
        let elapsed = started.duration(to: ContinuousClock().now)

        XCTAssertLessThan(elapsed, .seconds(3))
        let state = await harness.engine.state()
        guard case .result(let result) = state else { return XCTFail("应出 result，实际 \(state)") }
        XCTAssertEqual(result.main, main, "候选已解析出主结果时，宽搜超时不丢主结果")
        XCTAssertEqual(result.heard, heard)
        XCTAssertEqual(result.mainBadge, "原唱")
        XCTAssertTrue(result.others.isEmpty)
        let recorded = await harness.history.recorded
        XCTAssertEqual(recorded, [main])
        let events = harness.diagnostics.recorded
        XCTAssertTrue(events.contains("recognize.resolve:timeout"))
        XCTAssertTrue(events.contains("recognize.resolve:main=1,others=0"))
        XCTAssertTrue(events.contains("recognize.history:written"))
    }

    // MARK: - 时长归一化 / 订阅 / 电平 / 暂停器

    func testDurationNormalizationDrivesCountdownAndTotal() async {
        let cases: [(Int, Int)] = [(12, 12), (15, 15), (20, 20), (99, 12), (13, 12), (-5, 12)]
        for (requested, expected) in cases {
            let clock = AutoRecognizeClock()
            let harness = RecognizeHarnessFactory.make(clockOverride: clock)
            let stream = await harness.engine.updates()
            let collector = Task { () -> [RecognizeState] in
                var seen: [RecognizeState] = []
                for await state in stream {
                    seen.append(state)
                    if RecognizeHarnessFactory.isTerminal(state) { break }
                }
                return seen
            }
            await harness.engine.start(seconds: requested)
            let states = await collector.value
            let ticks = await clock.ticks
            let state = await harness.engine.state()

            XCTAssertEqual(state, .noMatch, "requested=\(requested)")
            XCTAssertEqual(ticks, expected, "requested=\(requested)")
            XCTAssertEqual(states.first, .idle)
            XCTAssertEqual(states.dropFirst().first,
                           .listening(remainingSeconds: expected, totalSeconds: expected))
            XCTAssertTrue(states.contains(.listening(remainingSeconds: 0, totalSeconds: expected)))
            let listeningCount = states.filter {
                if case .listening = $0 { return true }
                return false
            }.count
            XCTAssertEqual(listeningCount, expected + 1)
            XCTAssertEqual(states.last, .noMatch)
            let events = harness.diagnostics.recorded
            XCTAssertTrue(events.contains("recognize.start:seconds=\(expected)"))
            XCTAssertFalse(events.contains { $0.hasPrefix("recognize.resolve") })
        }
    }

    func testUpdatesYieldsCurrentStateOnSubscribe() async {
        let harness = RecognizeHarnessFactory.make(permissionGranted: false)
        await harness.engine.start(seconds: 12)
        let stream = await harness.engine.updates()
        var iterator = stream.makeAsyncIterator()
        let first = await iterator.next()
        XCTAssertEqual(first, .failed(.permissionDenied), "订阅先得到当前状态")
    }

    func testLevelsForwardsCaptureStream() async {
        let harness = RecognizeHarnessFactory.make()
        let stream = await harness.engine.levels()
        var values: [Float] = []
        for await value in stream { values.append(value) }
        XCTAssertEqual(values, [0.25])
        let calls = await harness.capture.levelsCalls
        XCTAssertEqual(calls, 1)
    }

    func testPauserPausesOnlyActivePlaybackAndDoesNotResume() async {
        let activePhases: [PlaybackPhase] = [.playing, .loading, .resolving]
        for phase in activePhases {
            let playback = FakePlaybackControl(phase: phase)
            let pauser = PlaybackRecognizePauser(playback: playback)
            await pauser.pauseForRecognition()
            let sent = await playback.sent
            let snapshot = await playback.snapshot()
            XCTAssertEqual(sent, [PlaybackEvent.command(.pause)], "phase=\(phase)")
            XCTAssertEqual(snapshot.phase, .paused)
        }
        let inactivePhases: [PlaybackPhase] = [.paused, .idle, .failed(.timeout)]
        for phase in inactivePhases {
            let playback = FakePlaybackControl(phase: phase)
            let pauser = PlaybackRecognizePauser(playback: playback)
            await pauser.pauseForRecognition()
            let sent = await playback.sent
            let snapshot = await playback.snapshot()
            XCTAssertTrue(sent.isEmpty, "phase=\(phase) 不应被打断")
            XCTAssertEqual(snapshot.phase, phase)
        }
    }

    // MARK: - T109：一次开始只跑一轮；noMatch 不自动续轮；手动重试才开下一轮

    func testSingleRoundStopsAfterNoMatchAndManualRetryStartsNextRound() async {
        let heard = Fixture.candidate("晴天", duration: 269, mark: .original)
        let main = Fixture.track("m1", "晴天", duration: 269)
        let clock = AutoRecognizeClock()
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([]), .success([]), .success([heard])],
            searchResponses: ["晴天 周杰伦": [main], "晴天": [main]],
            clockOverride: clock)

        await harness.engine.start(seconds: 12)
        let firstState = await harness.engine.state()
        XCTAssertEqual(firstState, .noMatch, "第一轮没听出停在 noMatch，不自动续轮")
        let firstTicks = await clock.ticks
        let firstKugouCalls = await harness.kugou.callCount
        let firstNeteaseCalls = await harness.netease.callCount
        let firstStarts = await harness.capture.starts
        let firstPermissionRequests = await harness.capture.permissionRequests
        let firstPauses = await harness.pauser.pauses
        let firstStops = await harness.capture.stops
        let firstSessionBegins = await harness.capture.sessionBegins
        let firstSessionEnds = await harness.capture.sessionEnds
        let firstRecorded = await harness.history.recorded
        XCTAssertEqual(firstTicks, 12, "只听一轮")
        XCTAssertEqual(firstKugouCalls, 2, "第一轮早问/满时长")
        XCTAssertEqual(firstNeteaseCalls, 1, "只问一轮网易")
        XCTAssertEqual(firstStarts, 1)
        XCTAssertEqual(firstPermissionRequests, 1)
        XCTAssertEqual(firstPauses, 1)
        XCTAssertEqual(firstStops, 1)
        XCTAssertEqual(firstSessionBegins, 1)
        XCTAssertEqual(firstSessionEnds, 1, "一轮结束就释放音频会话，不挂第二轮")
        XCTAssertTrue(firstRecorded.isEmpty)
        let firstEvents = harness.diagnostics.recorded
        XCTAssertEqual(firstEvents.filter { $0 == "recognize.start:seconds=12" }.count, 1)
        XCTAssertFalse(firstEvents.contains("recognize.session.retry"))

        await harness.engine.start(seconds: 12)
        let secondState = await harness.engine.state()
        guard case .result(let result) = secondState else {
            return XCTFail("手动重试应出结果，实际 \(secondState)")
        }
        XCTAssertEqual(result.main, main)
        let totalTicks = await clock.ticks
        let totalKugouCalls = await harness.kugou.callCount
        let totalNeteaseCalls = await harness.netease.callCount
        let totalStarts = await harness.capture.starts
        let totalSessionBegins = await harness.capture.sessionBegins
        let totalSessionEnds = await harness.capture.sessionEnds
        let totalRecorded = await harness.history.recorded
        XCTAssertEqual(totalTicks, 18, "手动重试的第二轮 6 秒早命中")
        XCTAssertEqual(totalKugouCalls, 3)
        XCTAssertEqual(totalNeteaseCalls, 1)
        XCTAssertEqual(totalStarts, 2)
        XCTAssertEqual(totalSessionBegins, 2, "每次手动开始都是新一轮会话")
        XCTAssertEqual(totalSessionEnds, 2)
        XCTAssertEqual(totalRecorded, [main])
        let totalEvents = harness.diagnostics.recorded
        XCTAssertEqual(totalEvents.filter { $0 == "recognize.start:seconds=12" }.count, 2)
        XCTAssertFalse(totalEvents.contains("recognize.session.retry"))
    }

    func testCancelDuringRoundStopsCaptureAndReleasesSession() async {
        let clock = GatedRecognizeClock()
        let harness = RecognizeHarnessFactory.make(clockOverride: clock)
        let startTask = Task { await harness.engine.start(seconds: 12) }
        await clock.waitUntilTicking(1)
        let listening = await harness.engine.state()
        XCTAssertEqual(listening, .listening(remainingSeconds: 12, totalSeconds: 12))

        await harness.engine.cancel()
        let afterCancel = await harness.engine.state()
        XCTAssertEqual(afterCancel, .idle)

        await clock.releaseAll()
        await startTask.value
        let finalState = await harness.engine.state()
        XCTAssertEqual(finalState, .idle, "取消后保持 idle（不会晚到结果）")
        let cancels = await harness.capture.cancels
        let recorded = await harness.history.recorded
        XCTAssertEqual(cancels, 1, "取消要停采集")
        let sessionEnds = await harness.capture.sessionEnds
        XCTAssertEqual(sessionEnds, 1, "取消要释放音频会话")
        XCTAssertTrue(recorded.isEmpty)
    }

    /// T107 回归：音频会话启动失败（真机后台重设 category 的失败形态）→ captureUnavailable，
    /// 不启动本机采集，且不重复 endSession。
    func testSessionBeginFailureStopsAsCaptureUnavailable() async {
        let harness = RecognizeHarnessFactory.make(
            sessionFailure: .unknown("audio-session-recognize-category"))
        await harness.engine.start(seconds: 12)

        let state = await harness.engine.state()
        XCTAssertEqual(state, .failed(.captureUnavailable))
        let starts = await harness.capture.starts
        let sessionBegins = await harness.capture.sessionBegins
        let sessionEnds = await harness.capture.sessionEnds
        XCTAssertEqual(starts, 0, "音频会话没开成功不得启动采集")
        XCTAssertEqual(sessionBegins, 1)
        XCTAssertEqual(sessionEnds, 0, "beginSession 失败由实现自行收尾，引擎不重复 end")
        let events = harness.diagnostics.recorded
        XCTAssertFalse(events.contains("recognize.session.retry"))
        XCTAssertTrue(events.contains("recognize.capture.failed:audio-session-recognize-category"))
    }

    // MARK: - T131：失败/没听出后 45 秒后台重试窗口（R1）

    func testNoMatchHoldsSessionUntilRetryWindowExpires() async {
        let clock = SteppingRecognizeClock()
        let harness = RecognizeHarnessFactory.make(clockOverride: clock)
        await harness.engine.setBackgroundRetryAllowed(true)
        let windows = await harness.engine.retryWindowUpdates()
        var iterator = windows.makeAsyncIterator()
        let initial = await iterator.next()
        XCTAssertEqual(initial, false, "初始窗口关闭")

        let startTask = Task { await harness.engine.start(seconds: 12) }
        await clock.advance(12)
        await startTask.value
        let opened = await iterator.next()
        XCTAssertEqual(opened, true, "没听出后后台重试窗口打开")
        let state = await harness.engine.state()
        XCTAssertEqual(state, .noMatch)
        let beginsMid = await harness.capture.sessionBegins
        let endsMid = await harness.capture.sessionEnds
        XCTAssertEqual(beginsMid, 1)
        XCTAssertEqual(endsMid, 0, "45 秒窗口内不 endSession（保持音频会话与采集引擎）")

        await clock.advance(45)
        let closed = await iterator.next()
        XCTAssertEqual(closed, false, "45 秒到点窗口关闭")
        let ends = await harness.capture.sessionEnds
        XCTAssertEqual(ends, 1, "到期释放会话")
        let stateAfter = await harness.engine.state()
        XCTAssertEqual(stateAfter, .noMatch, "到期只收窗口/会话，保留没听出状态")
        let events = harness.diagnostics.recorded
        XCTAssertTrue(events.contains("recognize.retry.open"))
        XCTAssertTrue(events.contains("recognize.retry.close:expired"))
    }

    func testFailedTerminalAlsoHoldsSessionWithinRetryWindow() async {
        let clock = SteppingRecognizeClock()
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([]), .failure(.timeout)],
            neteaseResults: [.failure(.unknown("recognize-fingerprint-missing"))],
            clockOverride: clock)
        await harness.engine.setBackgroundRetryAllowed(true)
        let windows = await harness.engine.retryWindowUpdates()
        var iterator = windows.makeAsyncIterator()
        _ = await iterator.next()
        let startTask = Task { await harness.engine.start(seconds: 12) }
        await clock.advance(12)
        await startTask.value
        let opened = await iterator.next()
        XCTAssertEqual(opened, true, "失败后也进入 45 秒重试窗口")
        let state = await harness.engine.state()
        guard case .failed = state else { return XCTFail("应失败，实际 \(state)") }
        let endsMid = await harness.capture.sessionEnds
        XCTAssertEqual(endsMid, 0)
        await clock.advance(45)
        let closed = await iterator.next()
        XCTAssertEqual(closed, false)
        let ends = await harness.capture.sessionEnds
        XCTAssertEqual(ends, 1)
    }

    func testRetryWithinWindowReusesActiveSessionAndStartsNewRound() async {
        let clock = SteppingRecognizeClock()
        let harness = RecognizeHarnessFactory.make(clockOverride: clock)
        await harness.engine.setBackgroundRetryAllowed(true)
        let windows = await harness.engine.retryWindowUpdates()
        var iterator = windows.makeAsyncIterator()
        _ = await iterator.next()

        let first = Task { await harness.engine.start(seconds: 12) }
        await clock.advance(12)
        await first.value
        let firstWindow = await iterator.next()
        XCTAssertEqual(firstWindow, true)

        // 窗口内后台重试：直接再开新一轮（不切 App）。
        let second = Task { await harness.engine.start(seconds: 12) }
        await clock.waitUntilTicking(14)
        await clock.advance(12)
        await second.value
        let sessionBegins = await harness.capture.sessionBegins
        let starts = await harness.capture.starts
        let ends = await harness.capture.sessionEnds
        let state = await harness.engine.state()
        XCTAssertEqual(sessionBegins, 1, "窗口内重试必须复用已激活音频会话（跳过 beginSession）")
        XCTAssertEqual(starts, 2, "新一轮重新 startCapture（复用运行中引擎，只清 PCM）")
        XCTAssertEqual(ends, 0)
        XCTAssertEqual(state, .noMatch)

        // 第二轮失败后再次拥有 45 秒窗口；到期释放。
        await clock.advance(45)
        let closed = await iterator.next()
        XCTAssertEqual(closed, false)
        let endsAfter = await harness.capture.sessionEnds
        XCTAssertEqual(endsAfter, 1)
    }

    func testResultReleasesSessionImmediatelyEvenWhenBackgroundRetryAllowed() async {
        let clock = SteppingRecognizeClock()
        let heard = Fixture.candidate("晴天", duration: 269, mark: .original)
        let main = Fixture.track("m1", "晴天", duration: 269)
        let harness = RecognizeHarnessFactory.make(
            kugouResults: [.success([heard])],
            searchResponses: ["晴天 周杰伦": [main], "晴天": [main]],
            clockOverride: clock)
        await harness.engine.setBackgroundRetryAllowed(true)
        let startTask = Task { await harness.engine.start(seconds: 12) }
        await clock.waitUntilTicking(1)
        await clock.advance(6)
        await startTask.value
        let state = await harness.engine.state()
        guard case .result = state else { return XCTFail("应出结果，实际 \(state)") }
        let ends = await harness.capture.sessionEnds
        let begins = await harness.capture.sessionBegins
        XCTAssertEqual(ends, 1, "成功结果立即释放音频会话（成功不保活麦克风）")
        XCTAssertEqual(begins, 1)
    }

    func testClosingBackgroundRetryReleasesHeldSessionAndKeepsState() async {
        let clock = SteppingRecognizeClock()
        let harness = RecognizeHarnessFactory.make(clockOverride: clock)
        await harness.engine.setBackgroundRetryAllowed(true)
        let windows = await harness.engine.retryWindowUpdates()
        var iterator = windows.makeAsyncIterator()
        _ = await iterator.next()
        let startTask = Task { await harness.engine.start(seconds: 12) }
        await clock.advance(12)
        await startTask.value
        let opened = await iterator.next()
        XCTAssertEqual(opened, true)

        await harness.engine.setBackgroundRetryAllowed(false)
        let closed = await iterator.next()
        XCTAssertEqual(closed, false)
        let ends = await harness.capture.sessionEnds
        XCTAssertEqual(ends, 1, "回 App / 关后台识别立即释放保活会话")
        let state = await harness.engine.state()
        XCTAssertEqual(state, .noMatch, "只收窗口与会话，保留识别状态")
    }

    func testCancelWhileRetryWindowOpenReleasesSessionAndKeepsTerminalState() async {
        let clock = SteppingRecognizeClock()
        let harness = RecognizeHarnessFactory.make(clockOverride: clock)
        await harness.engine.setBackgroundRetryAllowed(true)
        let windows = await harness.engine.retryWindowUpdates()
        var iterator = windows.makeAsyncIterator()
        _ = await iterator.next()
        let startTask = Task { await harness.engine.start(seconds: 12) }
        await clock.advance(12)
        await startTask.value
        let opened = await iterator.next()
        XCTAssertEqual(opened, true)

        await harness.engine.cancel()
        let closed = await iterator.next()
        XCTAssertEqual(closed, false)
        let ends = await harness.capture.sessionEnds
        XCTAssertEqual(ends, 1, "取消要释放保活会话")
        let state = await harness.engine.state()
        XCTAssertEqual(state, .noMatch, "取消只收窗口，不抹掉没听出状态")
        let events = harness.diagnostics.recorded
        XCTAssertTrue(events.contains("recognize.retry.close:released"))
    }

    func testNoRetryWindowWhenBackgroundRetryNotAllowed() async {
        let clock = SteppingRecognizeClock()
        let harness = RecognizeHarnessFactory.make(clockOverride: clock)
        let windows = await harness.engine.retryWindowUpdates()
        var iterator = windows.makeAsyncIterator()
        _ = await iterator.next()
        let startTask = Task { await harness.engine.start(seconds: 12) }
        await clock.advance(12)
        await startTask.value
        let state = await harness.engine.state()
        XCTAssertEqual(state, .noMatch)
        let ends = await harness.capture.sessionEnds
        XCTAssertEqual(ends, 1, "前台/未开启后台识别：本轮结束立即释放会话（不保活）")
    }
}
