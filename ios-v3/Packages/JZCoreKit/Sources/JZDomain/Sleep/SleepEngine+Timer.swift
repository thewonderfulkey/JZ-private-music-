import Foundation
import JZCore

// MARK: - 定时 / 30s 淡出 / 后台校准（FR-SLEEP-004/007）

extension SleepEngine {
    // MARK: 定时命令

    /// 设定/取消定时：`nil` 取消；自定义 1…720 clamp；未播放/暂停/保留态也可设；新定时替换旧定时。
    /// 播放中到点：先 30s 线性淡出再停；暂停/闲置时到点：只清定时、不置 retained。
    public func setTimer(minutes: Int?) async {
        if let minutes {
            let clamped = SleepTimerRules.clampMinutes(minutes)
            cancelTimerTask()
            if timer.isFading {
                // 新定时替换淡出中的旧定时：恢复主音量，随后按新定时重新计时。
                master = 1
            }
            let now = clock()
            let wait = TimeInterval(clamped) * 60
            timer = .scheduled(minutes: clamped, endsAt: now.addingTimeInterval(wait))
            scheduleTimerTask(after: wait)
            note("sleep.timer:set:\(clamped)")
            updateTicker()
            await applyVolumes()
            await commit()
            return
        }
        guard timer != .none else { return }
        cancelTimerTask()
        let wasFading = timer.isFading
        timer = .none
        master = 1
        note("sleep.timer:cancel")
        updateTicker()
        if wasFading {
            await applyVolumes()
        }
        await commit()
    }

    // MARK: 定时/淡出内部件

    func scheduleTimerTask(after wait: TimeInterval) {
        timerTask?.cancel()
        timerTask = scheduler.schedule(after: .seconds(wait)) { [weak self] in
            await self?.timerFired()
        }
    }

    func cancelTimerTask() {
        timerTask?.cancel()
        timerTask = nil
    }

    /// 淡出中用户开始/恢复/套组合/重置：取消淡出并恢复主音量（拍板 D5）；已到点的定时不再保留。
    func cancelFadeForUserAction() {
        guard timer.isFading else { return }
        cancelTimerTask()
        timer = .none
        master = 1
        note("sleep.timer:cancel")
    }

    /// 定时到点（由注入 scheduler 的一次性任务触发）：播放中 → 进 `.fading`（30s 线性，按绝对时间算）；
    /// 否则 → 只清定时、不置 retained（暂停时到点不进淡出）。
    func timerFired() async {
        let now = clock()
        guard case .scheduled(let minutes, let endsAt) = timer else { return }
        timerTask = nil
        if now < endsAt {
            // 提前触发（时钟抖动）：按剩余时间重排，不提前淡出。
            scheduleTimerTask(after: endsAt.timeIntervalSince(now))
            return
        }
        note("sleep.timer:fired")
        let elapsed = now.timeIntervalSince(endsAt)
        guard phase == .playing else {
            // 暂停/闲置/准备中/保留态：清定时，不淡出、不置 retained、不停止任何东西。
            timer = .none
            master = 1
            updateTicker()
            await applyVolumes()
            await commit()
            return
        }
        if elapsed >= SleepPolicies.fadeOutSeconds {
            // 调度迟到超过整个淡出窗口：直接按淡出完成收尾，不先响一下再淡。
            await finishTimerStop(fadeCompleted: false)
            return
        }
        let fadeEndsAt = endsAt.addingTimeInterval(SleepPolicies.fadeOutSeconds)
        timer = .fading(minutes: minutes, startedAt: endsAt, endsAt: fadeEndsAt)
        master = FadePlanner.master(elapsed: elapsed)
        note("sleep.fade:start")
        updateTicker()
        await applyVolumes()
        await commit()
    }

    /// 淡出走完（或后台超时）：停声、清定时、保留层/音量、释放 owner、清锁屏、进 `.retainedAfterTimer`。
    /// 保留的 active 层留在 mixer（已装载、停声、包络 0），用户点一下/播放可原样回来（不重新取流/装载）。
    func finishTimerStop(fadeCompleted: Bool = true) async {
        cancelTimerTask()
        tickerTask?.cancel()
        tickerTask = nil
        timer = .none
        master = 1
        // 准备中/收尾中的层不再继续：作废 token，之后迟到完成会被丢弃。
        for id in preparingIDs {
            prepareTokens[id, default: 0] &+= 1
        }
        preparingIDs.removeAll()
        await mixer.stopAll()
        // T80：钢琴层停声但保留 active/队列（恢复时重新取流，缓存命中优先）。
        pianoToken &+= 1
        pianoPreparing = false
        pianoPrefetching = nil
        pianoPrefetchedAudio = nil
        pianoPrefetchedTrackID = nil
        await pianoPlayer?.stop()
        pianoLive = false
        pianoSounding = false
        pianoEnvelope = 0
        pianoAppliedVolume = nil
        // 关闭收尾中的层直接卸下；保留的 active 层留在 mixer（已装载、待恢复）。
        for id in Array(liveIDs) where !activeIDs.contains(id) {
            await mixer.stop(id)
            liveIDs.remove(id)
            envelopes.removeValue(forKey: id)
            appliedVolumes.removeValue(forKey: id)
        }
        liveIDs = liveIDs.intersection(activeIDs)
        for id in liveIDs {
            envelopes[id] = 0
            appliedVolumes.removeValue(forKey: id)
        }
        soundingIDs.removeAll()
        if fadeCompleted {
            note("sleep.fade:done")
        }
        if activeIDs.isEmpty && !pianoActive {
            // 淡出结束时已无保留层（淡出中关掉最后一层、或后台期间层已关完）：
            // 按 idle 收尾（释放 owner、清锁屏），不进入「无层的 retained」。
            playbackHeld = false
            pausedByInterruption = false
            await finishIdle()
            return
        }
        playbackHeld = true
        pausedByInterruption = false
        phase = .retainedAfterTimer
        note("sleep.stop:retained")
        await arbiter.release(.sleep)
        await nowPlaying.clear()
        publishSnapshot()
    }

    // MARK: 后台/回前台校准

    /// 回前台/锁屏恢复后按绝对时间校准：
    /// - scheduled 已到点且播放中：超时 > 30s 直接停（retained）；否则从 `endsAt` 起按已过时间淡出；
    /// - scheduled 已到点但暂停/闲置：只清定时；
    /// - fading 已过 endsAt：直接收尾；未过：按 elapsed 重算 master；
    /// - 未到点：no-op。
    public func reconcile() async {
        let now = clock()
        let fadeEdge = SleepPolicies.tickSeconds * 0.5
        switch timer {
        case .none:
            note("sleep.reconcile:noop")
        case .scheduled(let minutes, let endsAt):
            guard now >= endsAt else {
                note("sleep.reconcile:noop")
                return
            }
            cancelTimerTask()
            note("sleep.timer:fired")
            let elapsed = now.timeIntervalSince(endsAt)
            guard phase == .playing else {
                timer = .none
                master = 1
                updateTicker()
                note("sleep.reconcile:cleared")
                await applyVolumes()
                await commit()
                return
            }
            if elapsed >= SleepPolicies.fadeOutSeconds - fadeEdge {
                // 后台超时 > 30s：淡出窗口已走完 → 直接停，不先响一下再淡。
                note("sleep.reconcile:stop")
                await finishTimerStop(fadeCompleted: false)
                return
            }
            let fadeEndsAt = endsAt.addingTimeInterval(SleepPolicies.fadeOutSeconds)
            timer = .fading(minutes: minutes, startedAt: endsAt, endsAt: fadeEndsAt)
            master = FadePlanner.master(elapsed: elapsed)
            note("sleep.fade:start")
            note("sleep.reconcile:fade")
            updateTicker()
            await applyVolumes()
            await commit()
        case .fading(_, let startedAt, let endsAt):
            guard now < endsAt.addingTimeInterval(-fadeEdge) else {
                note("sleep.reconcile:stop")
                await finishTimerStop(fadeCompleted: true)
                return
            }
            let elapsed = now.timeIntervalSince(startedAt)
            master = FadePlanner.master(elapsed: elapsed)
            note("sleep.reconcile:fade")
            updateTicker()
            await applyVolumes()
            publishSnapshot()
        }
    }
}
