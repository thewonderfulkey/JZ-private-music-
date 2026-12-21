import Foundation
import JZCore

// MARK: - 搭配组合：应用 / 保存 / 删除（FR-SLEEP-003）

extension SleepEngine {
    /// 内置 6 套 + 自定义（自定义优先，同 id 不重复）。
    func findPreset(_ id: SleepPresetID) -> SleepPreset? {
        if let custom = customPresets.first(where: { $0.id == id }) { return custom }
        return builtInPresets.first(where: { $0.id == id })
    }

    /// 当前 active 层的 mix（按 active 顺序；音量取 `levels`）。
    var currentMix: [SleepMixItem] {
        activeIDs.compactMap { id in
            guard soundsByID[id] != nil else { return nil }
            return SleepMixItem(soundID: id, volume: levels[id] ?? SleepPolicies.defaultLayerVolume)
        }
    }

    /// 套用内置/自定义组合：
    /// - 移除不在组合里的层（热层走包络淡出；准备中的取消）；
    /// - 设各层音量（clamp；未开层也可先设）；打开/恢复缺的层；
    /// - 不取消已排期定时；淡出中套组合 → 取消淡出（拍板 D5）；
    /// - 未在播放（暂停/定时停/闲置）→ 恢复播放（旧 2.4.108：定时停后套同层组合也能出声）；
    /// - 定时停后若一个音都没能起来（全失败）→ 保持 retained，不假装在播。
    public func applyPreset(_ id: SleepPresetID) async {
        guard let preset = findPreset(id) else { return }
        let wasRetained = (phase == .retainedAfterTimer)
        let presetStartedAt = clock()
        if timer.isFading {
            cancelFadeForUserAction()
        }

        // 1) 期望层（目录内、去重，保持 preset.mix 顺序）。
        var wantedOrder: [SleepSoundID] = []
        var seen: Set<SleepSoundID> = []
        for item in preset.mix where soundsByID[item.soundID] != nil {
            if seen.insert(item.soundID).inserted {
                wantedOrder.append(item.soundID)
            }
        }
        guard !wantedOrder.isEmpty else { return }
        let wanted = Set(wantedOrder)

        // 2) 移除不在组合里的层（热层交给 ticker 淡出；准备中的作废 token）。
        for existing in activeIDs where !wanted.contains(existing) {
            activeIDs.removeAll { $0 == existing }
            if preparingIDs.remove(existing) != nil {
                prepareTokens[existing, default: 0] &+= 1
            }
            soundingIDs.remove(existing)
        }

        // 3) 设音量（clamp）并打开缺的层。
        var toPrepare: [(sound: SleepSound, token: UInt64)] = []
        for item in preset.mix {
            guard soundsByID[item.soundID] != nil else { continue }
            levels[item.soundID] = SleepMixRule.clampLevel(item.volume)
        }
        for soundID in wantedOrder {
            guard let sound = soundsByID[soundID] else { continue }
            if activeIDs.contains(soundID) {
                // 已在 active：准备中的继续等；已装载的下面按需重放；正在响的保持。
                continue
            }
            activeIDs.append(soundID)
            if liveIDs.contains(soundID) {
                // 仍在 mixer 里（刚关闭未归零 / 暂停保留 / 定时停保留）→ 热层重新激活。
                preparingIDs.remove(soundID)
                prepareTokens[soundID, default: 0] &+= 1
            } else if !preparingIDs.contains(soundID) {
                preparingIDs.insert(soundID)
                prepareTokens[soundID, default: 0] &+= 1
                toPrepare.append((sound, prepareTokens[soundID] ?? 0))
            }
        }

        // 4) 用户动作取消挂起（暂停/定时停/让位后套组合 → 恢复播放）。
        playbackHeld = false
        pausedByInterruption = false
        await arbiter.acquire(.sleep)

        // 5) 已装载但当前没在响的 active 层重新起播（暂停/定时停/让位/刚重新激活的热层）。
        var failed: [SleepSoundID] = []
        for soundID in wantedOrder where activeIDs.contains(soundID) && liveIDs.contains(soundID) {
            if phase == .playing && soundingIDs.contains(soundID) {
                continue
            }
            do {
                let volume = effectiveVolume(for: soundID)
                try await mixer.play(soundID, volume: volume)
                appliedVolumes[soundID] = volume
                soundingIDs.insert(soundID)
            } catch {
                failed.append(soundID)
            }
        }
        await stopDormantLayers()
        if let first = failed.first {
            note("sleep.prepare:failed:\(first.rawValue):start", level: .warning)
            setNotice(kind: .audioUnavailable, message: FailureCopy.sleepStartFailed)
        } else {
            clearPlaybackNoticeOnSuccess()
        }
        phase = derivePhase()
        // 先发一帧组合切换后的状态（被移除层立即消失、缺层显示准备中）。
        publishSnapshot()

        // 6) 冷层并行准备（单一 helper；单条失败只移除该层并保留其余；首层就绪即响，不等慢层）。
        let coldStartedAt = clock()
        let outcomes = await prepareColdLayers(toPrepare)
        if !toPrepare.isEmpty {
            let ready = outcomes.compactMap { $0.ms }
            let coldOffset = elapsedMilliseconds(from: presetStartedAt, to: coldStartedAt)
            let firstMs = coldOffset + (ready.min() ?? 0)
            let allMs = elapsedMilliseconds(since: presetStartedAt)
            note("sleep.preset:timing:\(id.rawValue):layers=\(toPrepare.count)"
                 + ",firstMs=\(firstMs),allMs=\(allMs)")
        }

        // 7) 定时停后套组合若一个音都没起来（全失败）：保持 retained，不占 owner、不假装在播。
        if wasRetained && soundingIDs.isEmpty && preparingIDs.isEmpty && !activeIDs.isEmpty {
            phase = .retainedAfterTimer
            playbackHeld = true
            await arbiter.release(.sleep)
            await nowPlaying.clear()
        } else {
            phase = derivePhase()
        }
        updateTicker()
        await applyVolumes()
        await commit()
    }

    /// 保存当前混音为自定义组合：空 mix 拒绝（nil）；空名由规则 → 默认名；同名覆盖并置顶；写盘失败给提示且不改内存列表。
    public func savePreset(name: String) async -> SleepPresetID? {
        let mix = currentMix
        guard !mix.isEmpty else { return nil }
        let newID = SleepPresetID(UUID().uuidString)
        guard let updated = SleepPresetRules.upsert(name: name, mix: mix, id: newID,
                                                    existing: customPresets, soundNames: soundNames) else {
            return nil
        }
        do {
            try await presets.save(updated)
        } catch let failure {
            note("sleep.preset:save:failed:\(sleepFailureToken(failure))", level: .error)
            setNotice(kind: .storage, message: FailureCopy.sleepPresetSaveFailed)
            publishSnapshot()
            return nil
        }
        customPresets = updated
        clearNoticeIfKind([.storage])
        note("sleep.preset:save:\(newID.rawValue)")
        publishSnapshot()
        return newID
    }

    /// 删除自定义组合（无确认）；持久化失败则不改内存列表并给提示；删内置 id 为空操作。
    public func deletePreset(_ id: SleepPresetID) async {
        let updated = SleepPresetRules.remove(id, from: customPresets)
        guard updated.count != customPresets.count else { return }
        do {
            try await presets.save(updated)
        } catch let failure {
            note("sleep.preset:delete:failed:\(sleepFailureToken(failure))", level: .error)
            setNotice(kind: .storage, message: FailureCopy.sleepPresetSaveFailed)
            publishSnapshot()
            return
        }
        customPresets = updated
        clearNoticeIfKind([.storage])
        note("sleep.preset:delete:\(id.rawValue)")
        publishSnapshot()
    }
}
