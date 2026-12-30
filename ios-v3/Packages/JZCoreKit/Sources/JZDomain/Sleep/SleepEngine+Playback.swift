import Foundation
import JZCore

// MARK: - 暂停 / 恢复 / 让位（FR-SLEEP-006/007）

extension SleepEngine {
    // MARK: 播放/暂停命令

    /// 恢复保留混音/暂停恢复；无层为空操作；已在播放/准备中为空操作。
    public func play() async {
        guard !activeIDs.isEmpty || pianoActive else { return }
        switch phase {
        case .paused, .retainedAfterTimer:
            await resumePlayback()
        case .idle, .preparing, .playing:
            return
        }
    }

    /// 暂停：保留层/音量/定时/owner；不取消淡出（淡出按绝对时间继续，到点进 retained）。
    public func pause() async {
        guard phase == .playing else { return }
        pausedByInterruption = false
        await pauseInternal()
    }

    /// 暂停内部实现（用户暂停 / 系统中断 / 拔耳机共用）：保留层与定时，不释放 owner，不取消淡出。
    func pauseInternal() async {
        guard phase == .playing else { return }
        phase = .paused
        soundingIDs.removeAll()
        await mixer.pauseAll()
        if pianoSounding {
            await pianoPlayer?.pause()
            pianoSounding = false
        }
        await commit()
    }

    /// 恢复保留的混音（暂停恢复 / 定时停后点一下回来 / 开新层或套组合触发的恢复）。
    /// - 淡出中恢复 → 取消淡出（拍板 D5）；已排期定时保留；
    /// - 定时停（retained）→ 层已停声，重新 `mixer.play` 并让包络从 0 淡入；不重新取流/装载；
    /// - 让位后恢复同样走这里（不自动恢复，只有用户动作才进）；
    /// - 全部起播失败 → 保持暂停/retained 并给「声音没能启动」提示，不假装在播。
    func resumePlayback() async {
        let fromRetained = (phase == .retainedAfterTimer)
        guard phase == .paused || fromRetained else { return }
        guard !activeIDs.isEmpty || pianoActive else {
            if fromRetained { await finishIdle() }
            return
        }
        if timer.isFading {
            cancelFadeForUserAction()
        }
        playbackHeld = false
        pausedByInterruption = false
        await arbiter.acquire(.sleep)
        if fromRetained {
            // 定时停后层已停声：包络归 0，恢复时重新淡入。
            for id in activeIDs where liveIDs.contains(id) {
                envelopes[id] = 0
            }
            if pianoLive { pianoEnvelope = 0 }
        }
        var failed: [SleepSoundID] = []
        var started = 0
        for id in activeIDs where liveIDs.contains(id) {
            do {
                let volume = effectiveVolume(for: id)
                try await mixer.play(id, volume: volume)
                appliedVolumes[id] = volume
                soundingIDs.insert(id)
                started += 1
            } catch {
                failed.append(id)
            }
        }
        // 兜底：active 但既不在 mixer 也没在准备（例如让位时被打断的冷层）→ 重新准备。
        var toPrepare: [(sound: SleepSound, token: UInt64)] = []
        for id in activeIDs where !liveIDs.contains(id) && !preparingIDs.contains(id) {
            guard let sound = soundsByID[id] else { continue }
            preparingIDs.insert(id)
            prepareTokens[id, default: 0] &+= 1
            toPrepare.append((sound, prepareTokens[id] ?? 0))
        }
        // T80 钢琴层：仍在播放器里则恢复；定时停/让位后 player 已卸下则重新取流（缓存命中优先）。
        var pianoStarted = false
        var pianoNeedsPrepare = false
        if pianoActive {
            if pianoLive {
                do {
                    try await pianoPlayer?.resume()
                    pianoSounding = true
                    pianoStarted = true
                } catch {
                    note("sleep.piano:resume-failed", level: .warning)
                    await pianoPlayer?.stop()
                    pianoLive = false
                    pianoSounding = false
                    pianoAppliedVolume = nil
                    pianoNeedsPrepare = true
                }
            } else {
                pianoNeedsPrepare = true
            }
        }
        if fromRetained && started == 0 && toPrepare.isEmpty && !pianoStarted && !pianoNeedsPrepare {
            // 定时停后恢复失败：保持「已停止 · 层保留」，不假装在播、不占 owner。
            phase = .retainedAfterTimer
            playbackHeld = true
            await arbiter.release(.sleep)
            await nowPlaying.clear()
            publishSnapshot()
            return
        }
        if failed.isEmpty {
            clearPlaybackNoticeOnSuccess()
        } else if let first = failed.first {
            note("sleep.prepare:failed:\(first.rawValue):start", level: .warning)
            setNotice(kind: .audioUnavailable, message: FailureCopy.sleepStartFailed)
        }
        phase = derivePhase()
        // 恢复路径同样并行准备冷层（单一 helper；首层就绪即响，不等慢层）。
        _ = await prepareColdLayers(toPrepare)
        if pianoNeedsPrepare {
            await preparePianoCurrent(resume: true)
        }
        phase = derivePhase()
        updateTicker()
        await applyVolumes()
        await commit()
    }

    /// 音乐/识曲抢占（arbiter 让位回调）：停声、取消定时/淡出、保留层与音量；不 release、不自动恢复。
    /// 正在准备的冷层也一并作废（不自动起播）；恢复时再重新准备。
    /// 诊断 `sleep.yield:<新 owner>`：arbiter 在调 yielder 前已切到新 owner，据此区分 music / recognize。
    public func yieldToMusic() async {
        let newOwner = await arbiter.currentOwner()
        let yieldReason = (newOwner == .recognize) ? "recognize" : "music"
        timerTask?.cancel()
        timerTask = nil
        timer = .none
        master = 1
        playbackHeld = true
        pausedByInterruption = false
        for id in preparingIDs {
            prepareTokens[id, default: 0] &+= 1
        }
        preparingIDs.removeAll()
        await mixer.stopAll()
        // T80 钢琴层让位：停声、取消在途准备；保留 active/队列，恢复时重新取流（不自动恢复）。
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
        // 关闭收尾中的层直接卸下；保留的 active 层留在 mixer（已装载，待用户恢复）。
        for id in Array(liveIDs) where !activeIDs.contains(id) {
            await mixer.stop(id)
            liveIDs.remove(id)
            envelopes.removeValue(forKey: id)
            appliedVolumes.removeValue(forKey: id)
        }
        for id in liveIDs {
            envelopes[id] = 0
        }
        soundingIDs.removeAll()
        appliedVolumes.removeAll()
        note("sleep.yield:\(yieldReason)")
        if activeIDs.isEmpty && liveIDs.isEmpty && !pianoActive {
            playbackHeld = false
            await finishIdle()
            return
        }
        phase = derivePhase()
        updateTicker()
        await nowPlaying.clear()
        publishSnapshot()
    }
}
