import Foundation
import JZCore

/// T131：失败/没听出后的后台重试窗口（R1，45 秒）—— 音频会话与采集引擎保活、后台重试复用会话。
///
/// 口径（老板 2027-01-02 22:5x，选 A + R1）：
/// - 只在 `noMatch`/`failed` 终态、音频会话仍打开、且允许（App 非前台 + 开启后台识别）时保活 45 秒；
/// - 窗口内重试（`start(seconds:)`）复用已激活会话与运行中的采集引擎，不切 App
///   （`RetryRecognitionIntent` 后台执行）；成功结果 / 取消 / 回 App / 关后台识别立即释放会话；
/// - 45 秒到期（`RecognizeRetryWindowPolicy.ticks` 个 1 秒节拍）自动释放会话并关窗口；
/// - 窗口状态经 `retryWindowUpdates()` 推给 `RecognizeModel`，由 `RecognizeActivityPolicy` 决定灵动岛
///   是否继续发布；识别状态（noMatch/failed）保留，窗口内重试/查看结果仍可用。
extension RecognizeEngine {
    // MARK: - RecognizeControlling（T131）

    /// 允许/禁止失败后的后台重试窗口。关闭时若窗口开着且没有进行中的一轮，立即释放保活会话。
    public func setBackgroundRetryAllowed(_ allowed: Bool) async {
        retryHoldAllowed = allowed
        guard !allowed, !isRoundRunning else { return }
        await closeRetryWindow()
    }

    /// 后台重试窗口状态流：先给当前值，开/关各推送一次（模型据此发/收灵动岛）。
    public func retryWindowUpdates() async -> AsyncStream<Bool> {
        let current = retryWindowOpen
        return AsyncStream { continuation in
            let id = UUID()
            retryWindowContinuations[id] = continuation
            continuation.yield(current)
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeRetryWindowContinuation(id) }
            }
        }
    }

    func removeRetryWindowContinuation(_ id: UUID) {
        retryWindowContinuations[id] = nil
    }

    // MARK: - 一轮收尾 / 窗口开闭

    /// 一轮结束收尾：失败/没听出且允许保活 → 保留会话（窗口已在 `setState` 打开）；
    /// 其余（result / 不允许 / 会话未开）→ 立即释放音频会话。
    func finishRound(generation runGeneration: UInt64) async {
        guard isCurrent(runGeneration) else { return }
        if shouldHoldSession(for: currentState) { return }
        await endSessionIfNeeded()
    }

    /// 状态迁移时同步窗口（在 `RecognizeEngine.setState` 里、状态通知之前调用）。
    func syncRetryWindow(for next: RecognizeState) {
        switch next {
        case .listening, .resolving:
            // 窗口内重试的新一轮进行中：保留窗口标志（不通知），终态再按规则续开/关闭，
            // 避免 listening 前闪一次窗口关闭导致灵动岛 end→request。
            break
        case .result, .idle:
            cancelRetryHoldTask()
            closeRetryWindowFlag(reason: "released")
        case .noMatch, .failed:
            if shouldHoldSession(for: next) {
                openRetryWindow()
            } else {
                cancelRetryHoldTask()
                closeRetryWindowFlag(reason: "released")
            }
        }
    }

    /// 是否应保活会话：只有可重试终态 + 会话仍打开 + 允许（App 非前台 + 后台识别）才保活。
    func shouldHoldSession(for state: RecognizeState) -> Bool {
        guard let phase = Self.activityPhase(for: state) else { return false }
        return RecognizeRetryWindowPolicy.shouldHold(after: phase,
                                                     sessionActive: sessionActive,
                                                     allowed: retryHoldAllowed)
    }

    static func activityPhase(for state: RecognizeState) -> RecognizeActivityPhase? {
        switch state {
        case .idle: return nil
        case .listening: return .listening
        case .resolving: return .resolving
        case .result: return .result
        case .noMatch: return .noMatch
        case .failed: return .failed
        }
    }

    /// 打开/续开后台重试窗口：启动 45 个 1 秒节拍的到期计时（注入 ticker，不写 sleep）。
    func openRetryWindow() {
        retryHoldTask?.cancel()
        if !retryWindowOpen {
            retryWindowOpen = true
            for continuation in retryWindowContinuations.values { continuation.yield(true) }
            diagnostics?.record("recognize.retry.open", level: .info)
        }
        let ticks = RecognizeRetryWindowPolicy.ticks
        retryHoldTask = Task { [weak self] in
            guard let self else { return }
            await self.holdRetryWindow(ticks: ticks)
        }
    }

    func holdRetryWindow(ticks: Int) async {
        for _ in 0..<ticks {
            do {
                try await clock.tick()
            } catch {
                return
            }
            if Task.isCancelled { return }
        }
        guard !Task.isCancelled else { return }
        await expireRetryWindow()
    }

    /// 45 秒到期：先释放音频会话（关麦克风），再通知模型窗口关闭（收起灵动岛）。
    func expireRetryWindow() async {
        guard retryWindowOpen else { return }
        retryHoldTask = nil
        await endSessionIfNeeded()
        retryWindowOpen = false
        for continuation in retryWindowContinuations.values { continuation.yield(false) }
        diagnostics?.record("recognize.retry.close:expired", level: .info)
    }

    /// 新一轮开始（窗口内重试）：撤掉 45 秒到期计时，但不结束会话/不改窗口标志（复用已激活会话）。
    func cancelRetryHoldForNewRound() {
        retryHoldTask?.cancel()
        retryHoldTask = nil
    }

    func cancelRetryHoldTask() {
        retryHoldTask?.cancel()
        retryHoldTask = nil
    }

    /// 关窗口并释放保活会话（回 App / 关后台识别 / 取消）：先释放会话，再通知模型收起灵动岛。
    func closeRetryWindow() async {
        cancelRetryHoldTask()
        guard retryWindowOpen else {
            await endSessionIfNeeded()
            return
        }
        await endSessionIfNeeded()
        retryWindowOpen = false
        for continuation in retryWindowContinuations.values { continuation.yield(false) }
        diagnostics?.record("recognize.retry.close:released", level: .info)
    }

    /// 只关窗口标志并通知（不改会话/识别状态）。
    func closeRetryWindowFlag(reason: String) {
        guard retryWindowOpen else { return }
        retryWindowOpen = false
        for continuation in retryWindowContinuations.values { continuation.yield(false) }
        diagnostics?.record("recognize.retry.close:\(reason)", level: .info)
    }
}
