import Foundation
import JZCore

// MARK: - 单层准备 / 热层激活 / 准备失败（FR-SLEEP-002/008）

extension SleepEngine {
    /// 准备失败阶段（决定用户文案与诊断 reason）。
    enum PrepareStage {
        case fetch
        case load
        case start
    }

    /// 迟到的准备完成是否仍然有效：仍在 active+preparing 且 token 未被取消/替换。
    func prepareStillWanted(_ id: SleepSoundID, token: UInt64) -> Bool {
        activeIDs.contains(id) && preparingIDs.contains(id) && (prepareTokens[id] ?? 0) == token
    }

    /// 取流 → 装载 → 起播（冷层；包络从 0 由 ticker 淡入）。
    /// 全程不假装在播：任一步失败都移除该层并给 FailureCopy 提示；用户在准备期间取消 → 丢弃已装载层。
    /// 返回：成功时本层总耗时（ms，供 `sleep.preset:timing` 取首层/全层）；失败/取消返回 nil。
    @discardableResult
    func prepareLayer(_ sound: SleepSound, token: UInt64) async -> Int? {
        let id = sound.id
        let started = clock()

        // 1) 取流/命中本地（downloads > cache > remote；离线未下载 → .offline）。
        let url: URL
        do {
            url = try await assets.playableFile(for: sound)
        } catch let failure {
            // 用户已取消（关层/让位/重置/换组合）后迟到的失败：不弹提示，不打扰当前状态。
            guard prepareStillWanted(id, token: token) else { return nil }
            await failPrepare(sound, failure: failure, stage: .fetch)
            return nil
        }
        let fetchedAt = clock()
        guard prepareStillWanted(id, token: token) else { return nil }

        // 2) 装载进 mixer（不启动 engine/不碰 session；session 由 arbiter 管）。
        do {
            try await mixer.load(sound, from: url)
        } catch let failure {
            guard prepareStillWanted(id, token: token) else { return nil }
            await failPrepare(sound, failure: failure, stage: .load)
            return nil
        }
        let loadedAt = clock()
        guard prepareStillWanted(id, token: token) else {
            await discardPreparedLayer(id)
            return nil
        }
        liveIDs.insert(id)
        envelopes[id] = 0
        appliedVolumes.removeValue(forKey: id)

        // 3) 起播（音量由引擎算好；冷层 envelope=0，随后由 ticker 淡入）。
        do {
            let volume = effectiveVolume(for: id)
            try await mixer.play(id, volume: volume)
            appliedVolumes[id] = volume
        } catch let failure {
            // 已装载但起播失败：先把层从 mixer 卸下；若期间用户已取消，只清理、不弹提示。
            await discardPreparedLayer(id)
            guard prepareStillWanted(id, token: token) else { return nil }
            await failPrepare(sound, failure: failure, stage: .start)
            return nil
        }
        guard prepareStillWanted(id, token: token) else {
            await discardPreparedLayer(id)
            return nil
        }
        let finishedAt = clock()

        preparingIDs.remove(id)
        soundingIDs.insert(id)
        clearPlaybackNoticeOnSuccess()
        // 首层就绪即响：组合/恢复是并行准备，慢层可能还在取流；此时必须立刻启动包络节拍，
        // 让已就绪层从 0 淡入出声，而不是等所有冷层结束（旧实现把 ticker 留到 prepareColdLayers 之后，
        // 导致首声=最慢层；单层路径的 updateTicker 在外层，这里补上组合路径的起点）。
        updateTicker()
        note("sleep.prepare:ok:\(id.rawValue)")
        note("sleep.prepare:timing:\(id.rawValue)"
             + ":fetchMs=\(elapsedMilliseconds(from: started, to: fetchedAt))"
             + ",loadMs=\(elapsedMilliseconds(from: fetchedAt, to: loadedAt))"
             + ",startMs=\(elapsedMilliseconds(from: loadedAt, to: finishedAt))"
             + ",totalMs=\(elapsedMilliseconds(from: started, to: finishedAt))")
        phase = derivePhase()
        publishSnapshot()
        return elapsedMilliseconds(from: started, to: finishedAt)
    }

    /// 冷层并行准备唯一 helper：`applyPreset` 与 `resumePlayback` 都只走这里（12-21 集群）。
    /// 每层仍各自 `prepareLayer`（失败隔离/取消 token/owner 语义不变）；任一层就绪即响，不等其余层。
    /// - Returns: 每层 `(id, ms)`（失败/取消为 nil），供 `sleep.preset:timing` 计算 firstMs/allMs。
    @discardableResult
    func prepareColdLayers(_ entries: [(sound: SleepSound, token: UInt64)]) async
        -> [(id: SleepSoundID, ms: Int?)] {
        guard !entries.isEmpty else { return [] }
        var outcomes: [(id: SleepSoundID, ms: Int?)] = []
        await withTaskGroup(of: (SleepSoundID, Int?).self) { group in
            for entry in entries {
                group.addTask { [self] in
                    let ms = await self.prepareLayer(entry.sound, token: entry.token)
                    return (entry.sound.id, ms)
                }
            }
            for await outcome in group {
                outcomes.append((id: outcome.0, ms: outcome.1))
            }
        }
        return outcomes
    }

    /// 热层重新激活（层仍在 mixer：刚关掉、包络还没归零 / 暂停保留 / 定时停保留）。
    /// 调 `mixer.play` 重新起播；失败则移除该层并给「声音没能启动」提示，不假装在播。
    func playLiveLayer(_ id: SleepSoundID) async {
        do {
            let volume = effectiveVolume(for: id)
            try await mixer.play(id, volume: volume)
            appliedVolumes[id] = volume
            soundingIDs.insert(id)
            clearPlaybackNoticeOnSuccess()
        } catch {
            soundingIDs.remove(id)
            activeIDs.removeAll { $0 == id }
            note("sleep.prepare:failed:\(id.rawValue):start", level: .warning)
            setNotice(kind: .audioUnavailable, message: FailureCopy.sleepStartFailed)
        }
    }

    /// 丢弃一个已装载但用户已取消（关层/让位/重置/新组合）的层：从 mixer 卸下并清内部态。
    func discardPreparedLayer(_ id: SleepSoundID) async {
        await stopLayer(id)
    }

    /// 准备失败收尾：移除层、记录诊断、映射 FailureCopy 提示、必要时回 idle（释放 owner + 清锁屏）。
    /// 不自动恢复音乐（旧行为，拍板 D5）。
    func failPrepare(_ sound: SleepSound, failure: AppFailure, stage: PrepareStage) async {
        let id = sound.id
        preparingIDs.remove(id)
        activeIDs.removeAll { $0 == id }
        prepareTokens[id, default: 0] &+= 1
        soundingIDs.remove(id)

        let reason: String
        let kind: SleepNoticeKind
        let message: String
        switch stage {
        case .fetch:
            if failure == .offline {
                reason = "offline"
                kind = .offline
                message = FailureCopy.sleepPlayFailure(failure, soundName: sound.name)
            } else {
                reason = "source"
                kind = .sourceUnavailable
                message = FailureCopy.sleepSourceUnavailable
            }
        case .load:
            reason = "load"
            kind = .audioUnavailable
            message = FailureCopy.sleepPlayFailure(failure, soundName: sound.name)
        case .start:
            reason = "start"
            kind = .audioUnavailable
            message = FailureCopy.sleepStartFailed
        }
        note("sleep.prepare:failed:\(id.rawValue):\(reason)", level: .warning)
        setNotice(kind: kind, message: message)

        await stopDormantLayers()
        if activeIDs.isEmpty && liveIDs.isEmpty {
            await finishIdle()
            return
        }
        phase = derivePhase()
        updateTicker()
        await applyVolumes()
        await commit()
    }
}
