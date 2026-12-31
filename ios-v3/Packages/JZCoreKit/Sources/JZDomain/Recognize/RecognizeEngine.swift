import Foundation
import JZCore

/// 识曲引擎（M7-S1 / FR-REC-001~011）：显式状态机 + 6s 早问酷狗 + 满时长双通道并行 + 结果闸/兜底/其它版本 + 历史。
///
/// 状态机（NFR-ARCH-006）：`idle → listening(remaining,total) → resolving → result/noMatch/failed`；
/// 活跃期（listening/resolving，含权限/启动阶段）可 `cancel()` → `idle`；终态（result/noMatch/failed/idle）
/// 的 `cancel()` 是 no-op（保留结果）；`start(seconds:)` 从任意态重新开始（单轮，先取消旧活跃 run）；
/// `startSession(seconds:)` 为持续识别会话（T107）：`.noMatch` 自动续轮，直到 result/failed 或 cancel。
///
/// 诊断（真机 grep；`recognize.channel.*` 由 adapter 唯一负责，engine 不重复记）：
/// `recognize.start:seconds=N`（每轮一条）、`recognize.session.retry`（持续识别续轮）、
/// `recognize.permission.denied`、`recognize.capture.failed:<reason>`、
/// `recognize.capture:peak=…,rms=…,active=…,wmed=…,wmax=…,act0.004=…,act0.010=…,act0.020=…`（录满后的响度画像，只内存 ring）、
/// `recognize.capture.early:…`（6s 早问前的同一套画像，只内存 ring）、
/// `recognize.early.kugou:hit=N|miss`、`recognize.early.kugou:skip-silent`（6s 静音不发请求，继续录满）、
/// `recognize.resolve:main=1|0,others=N`（超时再记 `recognize.resolve:timeout`）、
/// `recognize.cancel`、`recognize.fail:<permissionDenied|captureUnavailable|tooQuiet|channelFailed>`、
/// `recognize.history:written`。
public actor RecognizeEngine: RecognizeControlling {
    // MARK: 依赖

    private let capture: any RecognizeAudioCapturePort
    private let kugou: any RecognizeChannelPort
    private let netease: any RecognizeChannelPort
    private let clock: any RecognizeTicking
    private let playback: any RecognizePlaybackPausing
    // 同模块 `RecognizeEngine+Resolve` 需要（模块内可见；对外只暴露 `RecognizeControlling`）
    let search: any SearchServing
    let history: any RecognizeHistoryRecording
    let diagnostics: (any DiagnosticsPort)?
    let resolveBudget: Duration

    // MARK: 运行态

    private var currentState: RecognizeState = .idle
    private var generation: UInt64 = 0
    private var continuations: [UUID: AsyncStream<RecognizeState>.Continuation] = [:]
    private var runTask: Task<Void, Never>?
    private var captureActive = false
    /// T107：一次识别会话的音频会话只开一次（权限通过后、第一轮采集前）——轮间不重设
    /// AVAudioSession category（后台会被 iOS 拒绝），会话结束（结果/失败/取消）才释放。
    private var sessionActive = false

    public init(capture: any RecognizeAudioCapturePort,
                kugou: any RecognizeChannelPort,
                netease: any RecognizeChannelPort,
                search: any SearchServing,
                history: any RecognizeHistoryRecording,
                clock: any RecognizeTicking,
                playback: any RecognizePlaybackPausing,
                diagnostics: (any DiagnosticsPort)? = nil,
                resolveBudget: Duration = TimeBudget.recognizeResolve) {
        self.capture = capture
        self.kugou = kugou
        self.netease = netease
        self.search = search
        self.history = history
        self.clock = clock
        self.playback = playback
        self.diagnostics = diagnostics
        self.resolveBudget = resolveBudget
    }

    // MARK: - RecognizeControlling

    public func state() async -> RecognizeState { currentState }

    /// 订阅：先收到当前状态，之后每次变化再收到一次（UI 只需订一次）。
    public func updates() async -> AsyncStream<RecognizeState> {
        let current = currentState
        return AsyncStream { continuation in
            let id = UUID()
            continuations[id] = continuation
            continuation.yield(current)
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeContinuation(id) }
            }
        }
    }

    /// 电平只转发 capture；engine 不缓存/不订阅（capture 在 stop/cancel 时结束旧 stream，每次 start 重订）。
    public func levels() async -> AsyncStream<Float> {
        await capture.levels()
    }

    public func history() async -> [DisplayedTrack] {
        await history.recognizeHistory()
    }

    /// 只转发 `LibraryStore.clearRecognizeHistory()`（设置页清空仍走 SettingsModel 既有入口）。
    public func clearHistory() async {
        await history.clearRecognizeHistory()
    }

    /// 开始一轮识别（单轮；既有调用/单测保留）：先取消旧活跃 run，再从头开始；`await` 整轮直到终态才返回。
    /// 时长归一化到 12/15/20（非法回默认 12）；`.noMatch` 停在 noMatch，不自动续轮。
    public func start(seconds: Int) async {
        await begin(seconds: seconds, continuous: false)
    }

    /// 持续识别会话（T107）：每轮沿用 12/15/20 秒；一轮 `.noMatch` 自动再听一轮，
    /// 直到 result / failed 或用户 cancel；权限拒绝/采集失败/通道失败仍按现有失败提示停止（不自动重试）。
    /// 唯一会话循环在 `runSession`（同一 `runTask` 跨轮存活，`cancel()` 可停）；续轮策略在 JZCore
    /// `RecognizeSessionPolicy`。
    public func startSession(seconds: Int) async {
        await begin(seconds: seconds, continuous: true)
    }

    /// 单轮/会话共用的任务壳：先取消旧活跃 run，再按 `continuous` 跑 1 轮或多轮。
    private func begin(seconds: Int, continuous: Bool) async {
        await cancel()
        let totalSeconds = RecognizePolicies.normalizedSeconds(seconds)
        generation &+= 1
        let runGeneration = generation
        let task = Task<Void, Never> { [weak self] in
            guard let self else { return }
            await self.runSession(generation: runGeneration, totalSeconds: totalSeconds,
                                  continuous: continuous)
        }
        runTask = task
        await task.value
        if isCurrent(runGeneration) { runTask = nil }
    }

    /// 会话内循环（T107）：单轮 `run` 到终态后按 `RecognizeSessionPolicy` 决定是否续轮；
    /// 整个会话（含续轮）共用一次采集音频会话，循环退出才释放。
    private func runSession(generation runGeneration: UInt64, totalSeconds: Int, continuous: Bool) async {
        while true {
            guard isCurrent(runGeneration), !Task.isCancelled else {
                await endSessionIfNeeded()
                return
            }
            await run(generation: runGeneration, totalSeconds: totalSeconds)
            guard isCurrent(runGeneration), !Task.isCancelled else {
                await endSessionIfNeeded()
                return
            }
            let outcome = sessionOutcome(of: currentState)
            guard continuous, RecognizeSessionPolicy.shouldContinue(after: outcome) else { break }
            diagnostics?.record("recognize.session.retry", level: .info)
        }
        await endSessionIfNeeded()
    }

    /// 会话级收尾（幂等）：结果/失败/单轮 noMatch/取消都走这里释放音频会话。
    private func endSessionIfNeeded() async {
        guard sessionActive else { return }
        sessionActive = false
        await capture.endSession()
    }

    /// Domain 状态 → JZCore 续轮归类（只是映射；续轮策略只在 `RecognizeSessionPolicy`）。
    private func sessionOutcome(of state: RecognizeState) -> RecognizeSessionOutcome {
        switch state {
        case .idle: return .idle
        case .listening: return .listening
        case .resolving: return .resolving
        case .result: return .result
        case .noMatch: return .noMatch
        case .failed: return .failed
        }
    }

    /// 取消：只在活跃期（listening/resolving 或仍有活跃 run）生效 → 停采集、取消 task、清运行态、回 idle；
    /// 终态（result/noMatch/failed/idle）是 no-op（保留结果；`leave()` 不会清掉已出结果）。
    public func cancel() async {
        let hasActiveRun = runTask != nil
        let isTransient: Bool
        switch currentState {
        case .listening, .resolving: isTransient = true
        default: isTransient = false
        }
        guard hasActiveRun || isTransient else { return }
        generation &+= 1
        let task = runTask
        runTask = nil
        task?.cancel()
        if captureActive {
            captureActive = false
            await capture.cancelCapture()
        }
        await endSessionIfNeeded()
        diagnostics?.record("recognize.cancel", level: .info)
        setState(.idle)
    }

    // MARK: - 状态与诊断（内部）

    func removeContinuation(_ id: UUID) {
        continuations[id] = nil
    }

    func setState(_ next: RecognizeState) {
        currentState = next
        for continuation in continuations.values {
            continuation.yield(next)
        }
    }

    func isCurrent(_ value: UInt64) -> Bool {
        generation == value
    }

    private func emitFailure(_ failure: RecognizeFailure, generation runGeneration: UInt64) {
        guard isCurrent(runGeneration), !Task.isCancelled else { return }
        diagnostics?.record("recognize.fail:\(failureKind(failure))", level: .warning)
        setState(.failed(failure))
    }

    private func failureKind(_ failure: RecognizeFailure) -> String {
        switch failure {
        case .permissionDenied: return "permissionDenied"
        case .captureUnavailable: return "captureUnavailable"
        case .tooQuiet: return "tooQuiet"
        case .channelFailed: return "channelFailed"
        }
    }

    private func captureFailureReason(_ failure: AppFailure) -> String {
        if case .unknown(let code) = failure { return code }
        return "\(failure)"
    }

    // MARK: - 一轮流程

    private func run(generation runGeneration: UInt64, totalSeconds: Int) async {
        guard isCurrent(runGeneration), !Task.isCancelled else { return }
        diagnostics?.record("recognize.start:seconds=\(totalSeconds)", level: .info)

        // 1) 权限：拒绝 → 不暂停播放、不启动采集。
        let granted = await capture.requestPermission()
        guard isCurrent(runGeneration), !Task.isCancelled else { return }
        guard granted else {
            diagnostics?.record("recognize.permission.denied", level: .warning)
            emitFailure(.permissionDenied, generation: runGeneration)
            return
        }

        // 2) 采集前先暂停本机播放（不自动恢复）。
        await playback.pauseForRecognition()
        guard isCurrent(runGeneration), !Task.isCancelled else { return }

        // 3) 会话音频会话只在第一轮获取一次；续轮不再重设 category/音频会话。
        if !sessionActive {
            do {
                try await capture.beginSession()
            } catch {
                guard isCurrent(runGeneration), !Task.isCancelled else { return }
                diagnostics?.record("recognize.capture.failed:\(captureFailureReason(error))", level: .error)
                emitFailure(.captureUnavailable, generation: runGeneration)
                return
            }
            sessionActive = true
            guard isCurrent(runGeneration), !Task.isCancelled else {
                await endSessionIfNeeded()
                return
            }
        }

        // 3b) 启动/复用本轮采集（持续会话由采集实现保持引擎不重启）；失败 → captureUnavailable。
        do {
            try await capture.startCapture()
        } catch {
            guard isCurrent(runGeneration), !Task.isCancelled else { return }
            diagnostics?.record("recognize.capture.failed:\(captureFailureReason(error))", level: .error)
            emitFailure(.captureUnavailable, generation: runGeneration)
            return
        }
        captureActive = true
        guard isCurrent(runGeneration), !Task.isCancelled else {
            captureActive = false
            await capture.cancelCapture()
            await endSessionIfNeeded()
            return
        }

        // 4) listening：每秒一跳；第 earlyAskSeconds 秒只问酷狗，命中即提前收工。
        setState(.listening(remainingSeconds: totalSeconds, totalSeconds: totalSeconds))
        var tick = 0
        var earlyCandidates: [RecognizeCandidate]?
        while tick < totalSeconds {
            do {
                try await clock.tick()
            } catch {
                if Task.isCancelled || !isCurrent(runGeneration) { return }
                break
            }
            guard isCurrent(runGeneration), !Task.isCancelled else { return }
            tick += 1
            setState(.listening(remainingSeconds: max(0, totalSeconds - tick), totalSeconds: totalSeconds))
            if tick == RecognizePolicies.earlyAskSeconds {
                let snapshot = await capture.snapshot()
                guard isCurrent(runGeneration), !Task.isCancelled else { return }
                let earlyLevel = RecognizeSilenceRule.analyze(pcm: snapshot.pcm)
                diagnostics?.record(
                    "recognize.capture.early:" + earlyLevel.diagnosticFields(peak: snapshot.peak),
                    level: .info)
                // 静音不白问通道：门槛与录满后同一套；继续录满，晚起播的声源还能在满时长那轮被识别。
                if earlyLevel.isTooQuiet {
                    diagnostics?.record("recognize.early.kugou:skip-silent", level: .info)
                } else {
                    let outcome = await kugou.identify(
                        pcm: snapshot.pcm, before: Deadline.after(TimeBudget.recognizeChannel))
                    guard isCurrent(runGeneration), !Task.isCancelled else { return }
                    switch outcome {
                    case .success(let candidates):
                        if !candidates.isEmpty {
                            diagnostics?.record("recognize.early.kugou:hit=\(candidates.count)", level: .info)
                            earlyCandidates = candidates
                        } else {
                            diagnostics?.record("recognize.early.kugou:miss", level: .info)
                        }
                    case .failure:
                        diagnostics?.record("recognize.early.kugou:miss", level: .info)
                    }
                    if earlyCandidates != nil { break }
                }
            }
        }

        // 5) 早命中：停采集（丢弃返回），不再问网易，直接解析。
        if let earlyCandidates {
            _ = await capture.stopCapture()
            captureActive = false
            guard isCurrent(runGeneration), !Task.isCancelled else { return }
            setState(.resolving)
            await resolve(candidates: earlyCandidates, earlyHit: true, generation: runGeneration)
            return
        }

        // 6) 录满：停采集 → 无输入 / 几乎没声音检查。
        let final = await capture.stopCapture()
        captureActive = false
        guard isCurrent(runGeneration), !Task.isCancelled else { return }
        if final.pcm.count < RecognizePolicies.minimumCaptureBytes {
            diagnostics?.record("recognize.capture.failed:short", level: .error)
            emitFailure(.captureUnavailable, generation: runGeneration)
            return
        }
        let level = RecognizeSilenceRule.analyze(pcm: final.pcm)
        diagnostics?.record(
            "recognize.capture:" + level.diagnosticFields(peak: final.peak),
            level: .info)
        if level.isTooQuiet {
            emitFailure(.tooQuiet, generation: runGeneration)
            return
        }

        // 7) 满时长酷狗 + 网易并行（各 15s 预算；`before` 由 adapter 遵守）。
        setState(.resolving)
        let outcomes = await queryChannels(pcm: final.pcm)
        guard isCurrent(runGeneration), !Task.isCancelled else { return }
        let ordered = RecognizeRules.orderedCandidates(kugou: outcomes.kugouCandidates,
                                                      netease: outcomes.neteaseCandidates)
        if ordered.isEmpty {
            var reasons: [String] = []
            if let failure = outcomes.kugouFailure {
                reasons.append(FailureCopy.recognizeChannelFailure(
                    RecognizeCopy.channelName(.kugou), failure))
            }
            if let failure = outcomes.neteaseFailure {
                reasons.append(FailureCopy.recognizeChannelFailure(
                    RecognizeCopy.channelName(.netease), failure))
            }
            if reasons.isEmpty {
                setState(.noMatch)
            } else {
                emitFailure(.channelFailed(reason: reasons.joined(separator: "；")),
                            generation: runGeneration)
            }
            return
        }
        await resolve(candidates: ordered, earlyHit: false, generation: runGeneration)
    }

    // MARK: - 满时长双通道

    private struct ChannelOutcomes: Sendable {
        let kugouCandidates: [RecognizeCandidate]
        let neteaseCandidates: [RecognizeCandidate]
        let kugouFailure: AppFailure?
        let neteaseFailure: AppFailure?
    }

    private func queryChannels(pcm: Data) async -> ChannelOutcomes {
        let kugouPort = kugou
        let neteasePort = netease
        async let kugouOutcome = kugouPort.identify(
            pcm: pcm, before: Deadline.after(TimeBudget.recognizeFinalChannel))
        async let neteaseOutcome = neteasePort.identify(
            pcm: pcm, before: Deadline.after(TimeBudget.recognizeFinalChannel))
        let (kugouResult, neteaseResult) = await (kugouOutcome, neteaseOutcome)
        return ChannelOutcomes(
            kugouCandidates: Self.candidates(from: kugouResult),
            neteaseCandidates: Self.candidates(from: neteaseResult),
            kugouFailure: Self.failure(from: kugouResult),
            neteaseFailure: Self.failure(from: neteaseResult))
    }

    private static func candidates(from result: Result<[RecognizeCandidate], AppFailure>) -> [RecognizeCandidate] {
        switch result {
        case .success(let candidates): return candidates
        case .failure: return []
        }
    }

    private static func failure(from result: Result<[RecognizeCandidate], AppFailure>) -> AppFailure? {
        switch result {
        case .success: return nil
        case .failure(let failure): return failure
        }
    }
}
