import Foundation
import JZCore

// MARK: - 层开关 / 音量 / 重置 / 包络 / 空闲收尾（FR-SLEEP-002/003/007）

extension SleepEngine {
    // MARK: 对外命令

    /// 点一下某层：定时停后（retained）点任意层 = 恢复保留的混音（旧行为，不改变层集合）；
    /// 否则已开→关、未开→开。
    public func toggleLayer(_ id: SleepSoundID) async {
        guard let sound = soundsByID[id] else { return }
        if phase == .retainedAfterTimer {
            note("sleep.toggle:\(id.rawValue):resume")
            await resumePlayback()
            return
        }
        if activeIDs.contains(id) {
            await turnOff(id)
        } else {
            await turnOn(sound)
        }
    }

    /// 单层音量：clamp 0…1；未开层也可先调；只改这一层的 level 并立即重算生效音量。
    public func setLevel(_ id: SleepSoundID, _ volume: Float) async {
        guard soundsByID[id] != nil else { return }
        levels[id] = SleepMixRule.clampLevel(volume)
        if liveIDs.contains(id) {
            await applyVolumes()
        }
        publishSnapshot()
    }

    /// 重置：清空层（包络淡出收尾）、84 条音量全部回 0.7；保留已排期定时；淡出中重置取消淡出（拍板 D5）。
    public func resetMix() async {
        if timer.isFading {
            cancelFadeForUserAction()
        }
        activeIDs.removeAll()
        preparingIDs.removeAll()
        prepareTokens.removeAll()
        soundingIDs.removeAll()
        for key in Array(levels.keys) {
            levels[key] = SleepPolicies.defaultLayerVolume
        }
        pianoToken &+= 1
        await stopPianoPlayback()
        pianoLevel = SleepPolicies.defaultLayerVolume
        pianoAppliedVolume = nil
        master = 1
        playbackHeld = false
        await stopDormantLayers()
        if !hasAnyActive && !hasAnyLive {
            await finishIdle()
            return
        }
        phase = derivePhase()
        updateTicker()
        await applyVolumes()
        await commit()
    }

    // MARK: 开层（冷/热）

    func turnOn(_ sound: SleepSound) async {
        let id = sound.id
        if phase == .paused {
            // 旧行为：暂停中点开新层 → 先恢复保留的混音，再准备新层。
            await resumePlayback()
        }
        if timer.isFading {
            // 淡出中用户开始一层：取消淡出（拍板 D5）。
            cancelFadeForUserAction()
        }
        note("sleep.toggle:\(id.rawValue):on")

        // 登记必须放在第一个 await（arbiter.acquire）之前：否则 acquire 悬挂期间再次点同卡会
        // 走另一个 turnOn 并重复登记 activeIDs / 重复起播（重入竞态）。token 用来丢弃被后一次点击替换的旧 turnOn。
        let wasHot = liveIDs.contains(id)
        activeIDs.append(id)
        if !wasHot {
            preparingIDs.insert(id)
        }
        prepareTokens[id, default: 0] &+= 1
        let token = prepareTokens[id] ?? 0
        if !wasHot {
            phase = derivePhase()
            // 先发一帧「准备中」（卡片可显示加载态；失败后由 failPrepare 发回 idle/notice，不假装在播）。
            publishSnapshot()
        }

        await arbiter.acquire(.sleep)
        guard activeIDs.contains(id), prepareTokens[id] == token else {
            // acquire await 期间被用户关掉/被新一轮点击替换：不得继续 prepare/play。
            // 若此时已无任何层（包括被取消的预热/准备），释放本次可能拿到的 owner，避免泄漏。
            if !hasAnyActive && !hasAnyLive && !hasAnyPreparing {
                if await arbiter.currentOwner() == .sleep { await arbiter.release(.sleep) }
                await nowPlaying.clear()
                if phase != .idle { phase = .idle }
                publishSnapshot()
            }
            return
        }
        pausedByInterruption = false
        playbackHeld = false

        if wasHot {
            // 热层：仍在 mixer 里（刚关掉、包络还没归零）→ 直接重新激活，不重新取流/装载。
            preparingIDs.remove(id)
            await playLiveLayer(id)
            await stopDormantLayers()
            if !hasAnyActive && !hasAnyLive {
                await finishIdle()
                return
            }
            phase = derivePhase()
            updateTicker()
            await applyVolumes()
            await commit()
            return
        }

        // 冷层：active/preparing 已登记；取流/装载/起播（不假装在播）。
        await prepareLayer(sound, token: token)
        await stopDormantLayers()
        if !hasAnyActive && !hasAnyLive {
            await finishIdle()
            return
        }
        phase = derivePhase()
        updateTicker()
        await applyVolumes()
        await commit()
    }

    // MARK: 关层（立即从快照消失；包络收尾在引擎内部）

    func turnOff(_ id: SleepSoundID) async {
        guard activeIDs.contains(id) else { return }
        activeIDs.removeAll { $0 == id }
        preparingIDs.remove(id)
        // 无条件递增 token：即使层还在 acquire 悬挂期（尚未进 preparing），也让旧 turnOn 迟到后作废。
        prepareTokens[id, default: 0] &+= 1
        soundingIDs.remove(id)
        note("sleep.toggle:\(id.rawValue):off")
        if liveIDs.contains(id) {
            // 留在 mixer 里交给包络淡到 0；`tick` 在 0 时调 `mixer.stop` 卸下。
            envelopes[id] = envelopes[id] ?? 0
        } else {
            envelopes.removeValue(forKey: id)
            appliedVolumes.removeValue(forKey: id)
        }
        await stopDormantLayers()
        if !hasAnyActive && !hasAnyLive {
            await finishIdle()
            return
        }
        phase = derivePhase()
        updateTicker()
        await applyVolumes()
        await commit()
    }

    // MARK: 收尾 / 相位 / 节拍

    /// 包络已为 0 的关闭层立即卸下（不留给 ticker）；只处理非 active 层。
    func stopDormantLayers() async {
        for id in Array(liveIDs) where !activeIDs.contains(id) && (envelopes[id] ?? 0) <= 0 {
            await stopLayer(id)
        }
    }

    /// 卸下一个层：停节点并从 mixer 移除（之后要再播须重新装载，所以先调这里再清 live 状态）。
    func stopLayer(_ id: SleepSoundID) async {
        await mixer.stop(id)
        liveIDs.remove(id)
        envelopes.removeValue(forKey: id)
        appliedVolumes.removeValue(forKey: id)
        soundingIDs.remove(id)
    }

    /// 相位由当前真值推导：
    /// 有声→playing；有准备中→preparing；有层无声→paused；仅收尾→playing（暂停中维持 paused）；否则 idle。
    func derivePhase() -> SleepPhase {
        if hasAnySounding { return .playing }
        if hasAnyPreparing { return .preparing }
        if hasAnyActive { return .paused }
        if !hasAnyLive { return .idle }
        return phase == .paused ? .paused : .playing
    }

    /// 是否需要节拍：淡出中，或（未挂起时）有层包络未到目标。只在需要时开，稳定播放/暂停时停。
    func updateTicker() {
        let noiseMoving: Bool = !playbackHeld && liveIDs.contains { id in
            let target: Float = activeIDs.contains(id) ? 1 : 0
            return (envelopes[id] ?? 0) != target
        }
        let pianoTarget: Float = pianoActive ? 1 : 0
        let pianoMoving = !playbackHeld && pianoLive && pianoEnvelope != pianoTarget
        let envelopeMoving = noiseMoving || pianoMoving
        let needed = timer.isFading || envelopeMoving
        if needed {
            if tickerTask == nil {
                tickerTask = scheduler.startTicker(interval: .seconds(SleepPolicies.tickSeconds)) { [weak self] in
                    await self?.tick()
                }
            }
        } else if tickerTask != nil {
            tickerTask?.cancel()
            tickerTask = nil
        }
    }

    /// 30Hz 节拍：30s 淡出按绝对时间算 master（不累加步数，后台不漂移）；层包络每拍走一步；到 0 卸层。
    /// 落点对齐：距淡出结束/包络目标不足半拍即视为到位（消除浮点累计误差导致多走一拍）。
    func tick() async {
        let now = clock()
        let fadeEdge = SleepPolicies.tickSeconds * 0.5
        if case .fading(_, let startedAt, let endsAt) = timer {
            let elapsed = now.timeIntervalSince(startedAt)
            if elapsed >= SleepPolicies.fadeOutSeconds - fadeEdge || now >= endsAt.addingTimeInterval(-fadeEdge) {
                master = 0
                await finishTimerStop()
                return
            }
            master = FadePlanner.master(elapsed: elapsed)
        }
        if !playbackHeld {
            let stepEdge = SleepPolicies.layerFadeStep * 0.5
            for id in Array(liveIDs) {
                let isOn = activeIDs.contains(id)
                let current = envelopes[id] ?? 0
                var next = SleepMixRule.advanceEnvelope(current, isOn: isOn, step: SleepPolicies.layerFadeStep)
                if isOn {
                    if next >= 1 - stepEdge { next = 1 }
                } else if next <= stepEdge {
                    next = 0
                }
                if next != current {
                    envelopes[id] = next
                }
                if !isOn && next <= 0 {
                    await stopLayer(id)
                }
            }
            if pianoLive {
                let isOn = pianoActive
                let current = pianoEnvelope
                var next = SleepMixRule.advanceEnvelope(current, isOn: isOn, step: SleepPolicies.layerFadeStep)
                if isOn {
                    if next >= 1 - stepEdge { next = 1 }
                } else if next <= stepEdge {
                    next = 0
                }
                if next != current {
                    pianoEnvelope = next
                }
                if !isOn && next <= 0 {
                    await stopPianoPlayback()
                }
            }
        }
        await applyVolumes()
        if !hasAnyActive && !hasAnyLive {
            await finishIdle()
            return
        }
        updateTicker()
    }

    /// 无层无声收尾：清内部态、释放 owner、清锁屏。
    /// 已排期定时保留（重置不取消定时）；淡出中的定时在此取消（已无层可淡）。
    func finishIdle() async {
        let wasIdle = (phase == .idle && liveIDs.isEmpty && !pianoLive)
        tickerTask?.cancel()
        tickerTask = nil
        if timer.isFading {
            timer = .none
            note("sleep.timer:cancel")
        }
        pianoToken &+= 1
        await stopPianoPlayback()
        preparingIDs.removeAll()
        prepareTokens.removeAll()
        activeIDs.removeAll()
        soundingIDs.removeAll()
        liveIDs.removeAll()
        envelopes.removeAll()
        appliedVolumes.removeAll()
        playbackHeld = false
        master = 1
        phase = .idle
        if !wasIdle {
            await arbiter.release(.sleep)
            await nowPlaying.clear()
            note("sleep.stop:idle")
        }
        publishSnapshot()
    }
}
