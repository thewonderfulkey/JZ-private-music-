import Foundation
import JZCore

// 心动引擎：播放状态折叠（状态机 T1/T11）与「下一首」接续（T1/T2/T11）。
extension HeartbeatEngine {
    // MARK: - 状态机（T1）

    /// 记录一次本 app 会话起播（任何模式都记；不从持久化 recent 灌，T4）。
    /// 维护 `sessionPlayed`（≤200）、`recentTracks`（≤20）、`recentArtists`（≤20，最新在最后）。
    func trackStarted(_ song: DisplayedTrack) {
        currentTrack = song
        sessionPlayedOrder.append(song.id)
        if sessionPlayedOrder.count > HeartbeatPolicies.sessionPlayedLimit {
            sessionPlayedOrder.removeFirst(sessionPlayedOrder.count - HeartbeatPolicies.sessionPlayedLimit)
        }
        sessionPlayed = Set(sessionPlayedOrder)
        recentTracks.append(song)
        if recentTracks.count > HeartbeatPolicies.artistWindowSize {
            recentTracks.removeFirst(recentTracks.count - HeartbeatPolicies.artistWindowSize)
        }
        let singer = HeartbeatProfileRules.primarySinger(song)
        if !singer.isEmpty {
            recentArtists.append(singer)
            if recentArtists.count > HeartbeatPolicies.artistWindowSize {
                recentArtists.removeFirst(recentArtists.count - HeartbeatPolicies.artistWindowSize)
            }
        }
    }

    /// 进入心动（T1）：seed=当前曲、清 upcoming/currentPick/notice、plannedCount=0、延迟规划。
    /// 不自动切歌/不 append：首条推荐在 next/曲终/锁屏 next 时由 `nextTrackForPlayback` 消费。
    func activate(seed song: DisplayedTrack?) {
        isActive = true
        if let resolved = song ?? currentTrack { seed = resolved }
        currentPick = nil
        upcoming = []
        notice = nil
        fallbackPending = false
        failedNotified = false
        pausedAtTail = false
        plannedCount = 0
        diagnostics?.record("heartbeat.mode:on", level: .info)
        publishIfChanged()
        schedulePlan(delay: timing.planDelay)
    }

    /// 退出心动：取消规划/清 upcoming/currentPick/notice；保留会话已播/最近/队列；不结束当前曲。
    func deactivate() {
        guard isActive else { return }
        isActive = false
        planGeneration &+= 1
        planTask?.cancel()
        planTask = nil
        finishPlanWaiters(generation: nil)
        planningGeneration = nil
        isPlanning = false
        upcoming = []
        currentPick = nil
        notice = nil
        fallbackPending = false
        failedNotified = false
        pausedAtTail = false
        seed = nil
        diagnostics?.record("heartbeat.mode:off", level: .info)
        publishIfChanged()
    }

    /// 手动点歌 / 上一首 / 列表点播（T1）：seed=该曲、清 upcoming/currentPick/notice、重规划。
    func adoptSeed(_ song: DisplayedTrack) {
        seed = song
        currentPick = nil
        upcoming = []
        notice = nil
        fallbackPending = false
        failedNotified = false
        pausedAtTail = false
        publishIfChanged()
        schedulePlan(delay: timing.planDelay)
    }

    // MARK: - 播放状态折叠

    /// 处理一份播放状态（`start()` 初始快照 + `updates()` 每帧 + `nextTrackForPlayback` 入口对齐）。
    /// 区分：推荐消费（`currentPick?.track.id == 新当前曲`）/ 回退到列表（`fallbackPending`）/
    /// 手动点歌（其余曲目变化 → `adoptSeed`）；并观察 `.failed`/末尾 `paused` 置提示 + 重规划（T11）。
    func handlePlaybackState(_ state: PlaybackState) async {
        let mode = state.mode
        let item = state.currentItem
        let trackChanged = item?.id != currentTrack?.id

        // 1) 本 app 会话起播（任何模式都记）。
        if let item {
            if trackChanged { trackStarted(item) }
        } else if currentTrack != nil {
            currentTrack = nil
        }

        // 2) 模式 / 曲目变化 → 状态机。
        if mode == .heartbeat {
            if !isActive {
                if let item { activate(seed: item) }
            } else if let item, trackChanged {
                if currentPick?.track.id == item.id {
                    // 推荐消费：保留 currentPick 作为当前理由；seed 不换（nil 时补当前曲）；清提示。
                    if seed == nil { seed = item }
                    notice = nil
                    fallbackPending = false
                    schedulePlan(delay: timing.planDelay)
                } else if fallbackPending {
                    // 回退到列表下一项：不 adoptSeed；保留回退提示；为该曲重新规划（恢复后再清提示）。
                    fallbackPending = false
                    currentPick = nil
                    schedulePlan(delay: timing.planDelay)
                } else {
                    // 手动点歌 / 上一首 / 列表点播：换 seed、清 upcoming、重规划。
                    adoptSeed(item)
                }
            } else if item == nil, isActive {
                deactivate()
            }
        } else if isActive {
            deactivate()
        }

        // 3) 失败 / 末尾停住 → 置提示并重规划（T11：不静默停、不无限转圈）。
        if isActive, mode == .heartbeat, item != nil {
            switch state.phase {
            case .failed:
                pausedAtTail = false
                if !failedNotified {
                    failedNotified = true
                    if notice == nil {
                        notice = HeartbeatCopy.fallbackNoSource
                        diagnostics?.record("heartbeat.fallback:none", level: .warning)
                    }
                    schedulePlan(delay: timing.planDelay)
                }
            case .paused:
                failedNotified = false
                if Self.isPausedAtTail(state) {
                    if !pausedAtTail {
                        pausedAtTail = true
                        if notice == nil {
                            notice = HeartbeatCopy.fallbackAtEnd
                            diagnostics?.record("heartbeat.fallback:end", level: .info)
                        }
                        schedulePlan(delay: timing.planDelay)
                    }
                } else {
                    pausedAtTail = false
                }
            default:
                failedNotified = false
                pausedAtTail = false
            }
        } else {
            failedNotified = false
            pausedAtTail = false
        }

        publishIfChanged()
    }

    /// 末尾停住判定：`itemEnded/command(.next)` 在心动末尾把 `phase=.paused, position=duration`（不回绕）。
    static func isPausedAtTail(_ state: PlaybackState) -> Bool {
        guard state.phase == .paused, state.duration > 0 else { return false }
        return state.position >= state.duration - HeartbeatPolicies.playCompleteToleranceSeconds
    }

    // MARK: - 接续（T1/T2/T11）

    /// `nextTrackForPlayback` 慢路径主体（fast pop 已在入口尝试）：
    /// 入口对齐 → 无源提示 → 再 pop → 等当前规划（≤ `fallbackWait`）→ 现场算（`livePlanBudget`）→ 回退。
    func resolveNextTrack(reason: HeartbeatNextReason,
                          entryState: PlaybackState) async -> DisplayedTrack? {
        await handlePlaybackState(entryState)
        guard entryState.mode == .heartbeat else { return nil }

        // 无源（没有队列/当前曲）：不静默，置提示；返回 nil 让播放引擎走原逻辑（无可推进）。
        guard let queue = entryState.queue, !queue.isEmpty, entryState.currentItem != nil else {
            notice = HeartbeatCopy.fallbackNoSource
            diagnostics?.record("heartbeat.fallback:none", level: .warning)
            publishIfChanged()
            return nil
        }
        guard isActive else { return nil }
        let entryTrackID = entryState.currentItem?.id

        // fast pop：已有预取好的下一首（正常路径 ≤2s）。
        if let pick = popUpcoming() { return pick.track }

        // 慢路径：等当前规划（含 planDelay）到 fallbackWait 上限（异步信号 + deadline race，不轮询）。
        if planTask != nil {
            let waitingGeneration = planGeneration
            let (waiterID, waiter) = makePlanWaiter(generation: waitingGeneration)
            let finished = await Self.awaitSignal(waiter, until: Deadline.after(timing.fallbackWait))
            removePlanWaiter(waiterID)
            guard isActive else { return nil }
            if planGeneration == waitingGeneration {
                // 等待期间用户若手点/停止/切模式（当前曲已变），不消费 upcoming、不返回迟到 pick。
                guard await stillOnEntryTrack(entryTrackID) else { return nil }
                if let pick = popUpcoming() { return pick.track }
                if !finished {
                    // 到点未完成：取消旧规划、换 generation 丢弃迟到结果，转入现场算。
                    planGeneration &+= 1
                    planTask?.cancel()
                    planTask = nil
                    if planningGeneration != nil {
                        planningGeneration = nil
                        isPlanning = false
                        publishIfChanged()
                    }
                }
            }
        }

        // 等待期间若模式退出 / 当前曲被手动换掉，放弃本次接续（不置错提示，交给播放引擎/新状态）。
        guard await stillOnEntryTrack(entryTrackID) else { return nil }
        if let pick = popUpcoming() { return pick.track }

        // 现场算前再确认一次：用户在现场算期间手点/停止/切模式 → 不把迟到 pick 返给 PlaybackEngine
        // （livePlan 内部还会在落 currentPick 前用 stillOnEntryTrack + generation 再校验一次）。
        guard await stillOnEntryTrack(entryTrackID) else { return nil }
        if let pick = await livePlan(entryTrackID: entryTrackID) { return pick.track }

        // 现场算期间若曲目/模式又变了，放弃回退（不置错提示）。
        guard await stillOnEntryTrack(entryTrackID) else { return nil }

        // 回退：按最新播放状态决定（列表下一项 / 末尾多曲 / 单曲重播 / 无源；不 wrap）。
        let state = await playback.snapshot()
        guard isActive, state.mode == .heartbeat else { return nil }
        return fallbackTrack(for: state)
    }

    func stillOnEntryTrack(_ entryTrackID: TrackID?) async -> Bool {
        let current = await playback.snapshot()
        return isActive && current.mode == .heartbeat && current.currentItem?.id == entryTrackID
    }

    /// 消费 upcoming 第一条：置 `currentPick`（当前理由）、清提示/回退标记。
    func popUpcoming() -> HeartbeatPick? {
        guard !upcoming.isEmpty else { return nil }
        let pick = upcoming.removeFirst()
        currentPick = pick
        notice = nil
        fallbackPending = false
        publishIfChanged()
        return pick
    }

    /// 回退决策（T1/T11）：列表有下一项 → nil + 列表提示 + `fallbackPending`；
    /// 末尾多曲 → nil + 末尾提示（停在最后一首，不回绕）；单曲 → 当前曲 + 重播提示；
    /// 无源 → nil + 无源提示。
    func fallbackTrack(for state: PlaybackState) -> DisplayedTrack? {
        guard let queue = state.queue, !queue.isEmpty, let current = state.currentItem else {
            notice = HeartbeatCopy.fallbackNoSource
            fallbackPending = false
            diagnostics?.record("heartbeat.fallback:none", level: .warning)
            publishIfChanged()
            return nil
        }
        if state.index + 1 < queue.count {
            notice = HeartbeatCopy.fallbackListOrder
            fallbackPending = true
            diagnostics?.record("heartbeat.fallback:list", level: .info)
            publishIfChanged()
            return nil
        }
        if queue.count == 1 {
            notice = HeartbeatCopy.fallbackReplayCurrent
            fallbackPending = false
            diagnostics?.record("heartbeat.fallback:replay", level: .info)
            publishIfChanged()
            schedulePlan(delay: timing.planDelay)
            return current
        }
        notice = HeartbeatCopy.fallbackAtEnd
        fallbackPending = false
        diagnostics?.record("heartbeat.fallback:end", level: .info)
        publishIfChanged()
        return nil
    }

    // MARK: - 规划等待（异步信号 + deadline race；不轮询）

    func makePlanWaiter(generation: UInt64) -> (UUID, AsyncStream<Void>) {
        let id = UUID()
        let stream = AsyncStream<Void> { continuation in
            planWaiters[id] = (generation: generation, continuation: continuation)
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removePlanWaiter(id) }
            }
        }
        return (id, stream)
    }

    func removePlanWaiter(_ id: UUID) {
        planWaiters[id] = nil
    }

    /// 结束等待者：`generation == nil` 结束全部；否则只结束该代（避免旧规划收尾误唤醒新规划的等待者）。
    func finishPlanWaiters(generation: UInt64?) {
        let matching = planWaiters.filter { generation == nil || $0.value.generation == generation }
        for (id, waiter) in matching {
            planWaiters[id] = nil
            waiter.continuation.finish()
        }
    }

    /// 等规划结束信号与 `deadline` 赛跑：信号先到 → true；到点 → false（不轮询）。
    static func awaitSignal(_ stream: AsyncStream<Void>, until deadline: Deadline) async -> Bool {
        await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                for await _ in stream {}
                return true
            }
            group.addTask {
                do {
                    try await ContinuousClock().sleep(until: deadline.instant)
                } catch {
                    return false
                }
                return false
            }
            let first = await group.next() ?? false
            group.cancelAll()
            return first
        }
    }
}
