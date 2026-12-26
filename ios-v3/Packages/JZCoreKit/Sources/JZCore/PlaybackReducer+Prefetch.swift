import Foundation

/// 预取计划/消费、随机顺序推进与心动接续（`PlaybackReducer` 的纯函数扩展）。
extension PlaybackReducer {
    /// 消费已就绪的预取：状态进入 loading、直接发 `.load`（不经 resolve）。
    /// 后续沿用 `.load` → AudioPort ready → `.itemReady` → `.play` 的既有链路。
    static func startWithPrefetchedAudio(_ state: inout PlaybackState, queue: PlayQueue,
                                         index: Int, intent: UserIntentKind,
                                         audio: ResolvedAudio) -> [PlaybackEffect] {
        let wasPlaying = state.phase == .playing
        state.queue = queue
        state.index = index
        state.phase = .loading
        state.position = 0
        state.duration = queue[index]?.duration ?? 0
        if let measured = audio.facts.measuredDuration, measured > 0 {
            state.duration = measured
        }
        state.pendingSeekToken = nil
        state.resolved = audio
        state.startIntent = intent
        state.generation &+= 1
        state.interrupted = false
        state.lastFailure = nil
        state.invalidatePrefetch()
        if let track = queue[index]?.id {
            state.blacklist.begin(track)
        }
        syncShuffle(&state, reset: false)
        var effects: [PlaybackEffect] = [.cancelPrefetch]
        if wasPlaying { effects.append(.pause) }
        effects += [.load(audio, position: 0, generation: state.generation),
                    .updateNowPlaying, .persistSnapshot]
        return effects
    }

    // MARK: - 心动接续（FR-HB-007 / T1）

    /// 心动下一首：只往队尾追加（去重），跳到该曲起播；已在队列则跳到已有下标、不重复 append。
    /// 不改 `advance` 的末尾分支（到末尾不回绕仍由 `itemEnded` 的 `nil` 分支负责）；
    /// 心动不是随机模式，`start` 默认 `resetShuffle: false` 时 `syncShuffle` 也会清空随机顺序。
    static func heartbeatAdvance(_ track: DisplayedTrack,
                                 _ state: inout PlaybackState) -> [PlaybackEffect] {
        let merged: PlayQueue
        if let queue = state.queue {
            merged = QueueFactory.appended(queue, with: [track])
        } else {
            guard let created = QueueFactory.all([track], origin: .heartbeat) else { return [] }
            merged = created
        }
        guard let target = merged.index(of: track.id) else { return [] }
        state.consecutiveNoSource = 0
        return start(&state, queue: merged, index: target, intent: .heartbeat, position: 0)
    }

    // MARK: - 随机顺序

    /// 随机顺序只在队列/模式变化时重算；自动推进时沿用同一轮顺序（否则永远走不完一轮）。
    static func syncShuffle(_ state: inout PlaybackState, reset: Bool) {
        guard state.mode == .shuffle, let queue = state.queue, !queue.isEmpty else {
            state.shuffleOrder = []
            state.shuffleCursor = -1
            return
        }
        if reset || state.shuffleOrder.count != queue.count {
            state.shuffleOrder = PlaybackShuffle.order(count: queue.count, current: state.index,
                                                       seed: state.generation)
            state.shuffleCursor = state.shuffleOrder.firstIndex(of: state.index) ?? 0
            return
        }
        if let cursor = state.shuffleOrder.firstIndex(of: state.index) {
            state.shuffleCursor = cursor
        }
    }

    static func refreshShuffle(_ state: inout PlaybackState) {
        syncShuffle(&state, reset: true)
    }

    /// 推进优先消费「计划下一首」（旧版 plannedNext 口径）：
    /// 预取计划有效时推进与预取选同一首；计划缺失/失效时按当前随机顺序算。
    static func shuffleNextWithPlan(_ state: inout PlaybackState, count: Int) -> Int? {
        if let planned = state.prefetch.index, planned >= 0, planned < count,
           let applied = applyPlannedShuffle(&state, planned: planned, count: count) {
            return applied
        }
        return shuffleNext(&state, count: count)
    }

    static func applyPlannedShuffle(_ state: inout PlaybackState, planned: Int,
                                    count: Int) -> Int? {
        guard state.shuffleOrder.count == count, !state.shuffleOrder.isEmpty else { return nil }
        let nextCursor = state.shuffleCursor + 1
        if nextCursor >= 0, nextCursor < count, state.shuffleOrder[nextCursor] == planned {
            state.shuffleCursor = nextCursor
            return planned
        }
        if state.shuffleCursor == count - 1, let seed = state.prefetch.wrapSeed {
            let reseeded = PlaybackShuffle.order(count: count, current: state.index, seed: seed)
            guard reseeded.first == planned else { return nil }
            state.generation &+= 1
            state.shuffleOrder = reseeded
            state.shuffleCursor = 0
            return planned
        }
        return nil
    }

    static func shuffleNext(_ state: inout PlaybackState, count: Int) -> Int? {
        if state.shuffleOrder.count != count {
            refreshShuffle(&state)
        }
        guard !state.shuffleOrder.isEmpty else { return nil }
        var cursor = state.shuffleCursor + 1
        if cursor >= state.shuffleOrder.count {
            state.generation &+= 1
            state.shuffleOrder = PlaybackShuffle.order(count: count, current: state.index,
                                                       seed: state.generation)
            cursor = 0
        }
        guard cursor >= 0, cursor < state.shuffleOrder.count else { return nil }
        state.shuffleCursor = cursor
        return state.shuffleOrder[cursor]
    }

    static func shufflePrevious(_ state: inout PlaybackState, count: Int) -> Int? {
        if state.shuffleOrder.count != count {
            refreshShuffle(&state)
        }
        let cursor = state.shuffleCursor - 1
        guard cursor >= 0, cursor < state.shuffleOrder.count else { return nil }
        state.shuffleCursor = cursor
        return state.shuffleOrder[cursor]
    }

    // MARK: - 预取计划

    static func tickPrefetch(_ state: inout PlaybackState) -> [PlaybackEffect] {
        guard state.phase == .playing, state.prefetch.phase == .idle,
              let queue = state.queue else { return [] }
        guard PrefetchRules.shouldPrefetch(remaining: state.duration - state.position,
                                           index: state.index,
                                           queueCount: queue.count,
                                           mode: state.mode) else { return [] }
        guard let plan = plannedPrefetch(state) else { return [] }
        state.prefetchPlanSeq &+= 1
        let token = state.prefetchPlanSeq
        state.prefetch = PrefetchState(index: plan.index, phase: .resolving,
                                       wrapSeed: plan.wrapSeed, token: token)
        return [.prefetch(index: plan.index, token: token,
                          deadline: Deadline.after(TimeBudget.firstAudio))]
    }

    struct PrefetchPlan {
        let index: Int
        let wrapSeed: UInt64?
    }

    /// 真正将要播放的下一首（预取与推进共用同一口径）：
    /// 列表循环用 nextIndex（含回绕）；随机用当前随机顺序的下一首，
    /// 一轮走完时按 generation+1 重洗的确定性首曲必须与 `shuffleNext` 一致。
    static func plannedPrefetch(_ state: PlaybackState) -> PrefetchPlan? {
        guard let queue = state.queue, !queue.isEmpty else { return nil }
        switch state.mode {
        case .repeatAll:
            guard let next = PlaybackAdvance.nextIndex(count: queue.count,
                                                       current: state.index,
                                                       mode: .repeatAll) else { return nil }
            return PrefetchPlan(index: next, wrapSeed: nil)
        case .shuffle:
            return shufflePrefetchPlan(state, count: queue.count)
        case .repeatOne, .heartbeat:
            return nil
        }
    }

    /// 纯函数版 `shuffleNext` 目标计算（不改 generation/order/cursor）。
    static func shufflePrefetchPlan(_ state: PlaybackState,
                                    count: Int) -> PrefetchPlan? {
        guard count > 0 else { return nil }
        var order = state.shuffleOrder
        var cursor = state.shuffleCursor
        if order.count != count {
            order = PlaybackShuffle.order(count: count, current: state.index,
                                          seed: state.generation)
            cursor = order.firstIndex(of: state.index) ?? 0
        }
        guard !order.isEmpty else { return nil }
        let next = cursor + 1
        if next >= order.count {
            let seed = state.generation &+ 1
            let reseeded = PlaybackShuffle.order(count: count, current: state.index, seed: seed)
            guard let first = reseeded.first else { return nil }
            return PrefetchPlan(index: first, wrapSeed: seed)
        }
        guard next >= 0, next < order.count else { return nil }
        return PrefetchPlan(index: order[next], wrapSeed: nil)
    }
}
