import Foundation

/// 纯函数 reducer（D5）：`(state, event, now) → [effect]`。
/// 不碰 I/O、不读时钟（`now` 由调用方给；只有 Deadline 预算按 TimeBudget 生成）。
public func reduce(_ state: inout PlaybackState, _ event: PlaybackEvent,
                   now: Date = Date()) -> [PlaybackEffect] {
    PlaybackReducer.reduce(&state, event, now: now)
}

public enum PlaybackReducer {
    public static func reduce(_ state: inout PlaybackState, _ event: PlaybackEvent,
                              now: Date = Date()) -> [PlaybackEffect] {
        switch event {
        case .startQueue(let queue, let index, let intent):
            guard index >= 0, index < queue.count else { return [] }
            state.consecutiveNoSource = 0
            return start(&state, queue: queue, index: index, intent: intent, position: 0,
                         resetShuffle: true)

        case .adoptQueue(let queue, let index):
            guard index >= 0, index < queue.count,
                  state.canAdoptQueue(for: queue.items[index].id) else { return [] }
            state.queue = queue
            state.index = index
            state.invalidatePrefetch()
            state.startIntent = .userTap
            syncShuffle(&state, reset: true)
            return [.cancelPrefetch, .updateNowPlaying, .persistSnapshot]

        case .userTappedRow(let index):
            guard let queue = state.queue, index >= 0, index < queue.count else { return [] }
            state.consecutiveNoSource = 0
            return start(&state, queue: queue, index: index, intent: .userTap, position: 0,
                         resetShuffle: true)

        case .command(let command):
            return handle(command, &state, now: now)

        case .resolveSucceeded(let generation, let audio):
            guard generation == state.generation else { return [] }
            state.resolved = audio
            state.phase = .loading
            if let measured = audio.facts.measuredDuration, measured > 0 {
                state.duration = measured
            }
            return [.load(audio, position: state.position, generation: generation),
                    .updateNowPlaying]

        case .resolveFailed(let generation, let failure):
            guard generation == state.generation else { return [] }
            // T46：已经拿到音频、但播放器装载/在播失败（含预取直载失败）→ 先把坏源拉黑，
            // 同一首自动重新取流；换源上限 3 条（FR-SRC-007），不用人工点重试。
            if state.resolved != nil {
                return loadFailed(&state, failure: failure)
            }
            return fail(&state, failure: failure)

        case .itemReady(let generation):
            guard generation == state.generation else { return [] }
            state.phase = .playing
            state.consecutiveNoSource = 0
            state.lastFailure = nil
            return [.play, .scheduleTick, .updateNowPlaying, .persistSnapshot]

        case .itemEnded(let generation):
            guard generation == state.generation else { return [] }
            var effects: [PlaybackEffect] = [.persistSnapshot]
            effects += advance(&state, direction: .forward, intent: .autoNext)
            return effects

        case .tick(let generation, let position, let duration):
            guard generation == state.generation else { return [] }
            guard state.applyTick(position: position, duration: duration) else { return [] }
            return tickPrefetch(&state)

        case .seekSettled(let generation, let token, let position):
            guard generation == state.generation, state.pendingSeekToken == token else { return [] }
            state.settleSeek(position: position)
            // T122：落点确认后把锁屏/控制中心 Now Playing 进度同步到新位置（系统按 elapsed + rate 外推，
            // 不重写就会永远按 seek 前的旧位置走）。
            return [.updateNowPlaying]

        case .interruption(let began):
            return interruption(began, &state)

        case .audioRouteChanged:
            return []

        case .audioRouteLost:
            guard state.phase == .playing else { return [] }
            state.phase = .paused
            return [.pause, .persistSnapshot, .updateNowPlaying]

        case .enterBackground:
            return [.persistSnapshot]

        case .enterForeground:
            return []

        case .prefetchReady(let token, let index, let audio):
            guard state.prefetch.token == token, state.prefetch.index == index,
                  state.prefetch.phase == .resolving else { return [] }
            state.prefetch.phase = .ready
            state.prefetch.audio = audio
            return []

        case .prefetchFailed(let token, let index, let failure):
            guard state.prefetch.token == token, state.prefetch.index == index,
                  state.prefetch.phase == .resolving else { return [] }
            state.prefetch.attempts += 1
            // 只有瞬态失败才重试一次；403/429/cancelled/noSource 等立即停（与归一口径一致）。
            guard RetryPolicies.isRetryable(failure),
                  state.prefetch.attempts < PlaybackPolicies.prefetchMaxAttempts else {
                state.prefetch.phase = .failed
                return []
            }
            return [.prefetch(index: index, token: token,
                              deadline: Deadline.after(TimeBudget.firstAudio))]

        case .restore(let snapshot):
            return restore(&state, snapshot: snapshot)

        case .heartbeatAdvance(let track):
            return heartbeatAdvance(track, &state)
        }
    }

    // MARK: - 命令

    private static func handle(_ command: PlaybackCommand, _ state: inout PlaybackState,
                               now: Date) -> [PlaybackEffect] {
        switch command {
        case .play:
            return play(&state)
        case .pause:
            return pause(&state)
        case .toggle:
            return state.phase == .playing ? pause(&state) : play(&state)
        case .next:
            return advance(&state, direction: .forward, intent: .userTap)
        case .previous:
            return advance(&state, direction: .backward, intent: .userTap)
        case .seek(let seconds):
            guard state.phase == .playing || state.phase == .paused else { return [] }
            let upper = state.duration > 0 ? state.duration : max(seconds, 0)
            let target = min(max(seconds, 0), upper)
            return [state.beginSeek(to: target)]
        case .setMode(let mode):
            state.mode = mode
            refreshShuffle(&state)
            state.invalidatePrefetch()
            return [.cancelPrefetch, .persistSnapshot]
        case .stop:
            let revision = state.seekRevision
            let prefetchSeq = state.prefetchPlanSeq
            state = PlaybackState.idle(mode: state.mode)
            state.seekRevision = revision
            state.prefetchPlanSeq = prefetchSeq
            state.invalidatePrefetch()
            return [.cancelPrefetch, .stopAudio, .clearSnapshot, .updateNowPlaying]
        }
    }

    private static func play(_ state: inout PlaybackState) -> [PlaybackEffect] {
        switch state.phase {
        case .playing:
            return []
        case .paused:
            guard state.resolved != nil else { return retry(&state) }
            if state.duration > 0, state.position >= state.duration {
                state.phase = .playing
                state.position = 0
                return [state.beginSeek(to: 0), .play, .scheduleTick, .updateNowPlaying,
                        .persistSnapshot]
            }
            state.phase = .playing
            return [.play, .scheduleTick, .updateNowPlaying]
        case .failed:
            return retry(&state)
        case .idle, .resolving, .loading:
            return []
        }
    }

    /// 用户点播放 = 对当前曲重试一次（不换歌，FR-PLAY-006）。
    private static func retry(_ state: inout PlaybackState) -> [PlaybackEffect] {
        guard state.currentItem != nil else { return [] }
        if state.duration > 0, state.position >= state.duration {
            state.position = 0
        }
        state.startIntent = .userTap
        state.generation &+= 1
        state.phase = .resolving
        state.pendingSeekToken = nil
        state.resolved = nil
        state.blacklist.reset()
        return [.resolve(index: state.index, deadline: Deadline.after(TimeBudget.firstAudio)),
                .updateNowPlaying]
    }

    private static func pause(_ state: inout PlaybackState) -> [PlaybackEffect] {
        // 暂停不清 seek 在途令牌：已接受的 seek（含排队中的最新一次）仍要落地，
        // 否则音频停在旧位置而 UI 仍等不到确认落点。
        switch state.phase {
        case .playing:
            state.phase = .paused
            return [.pause, .persistSnapshot, .updateNowPlaying]
        case .resolving, .loading:
            state.phase = .paused
            state.generation &+= 1
            return [.cancelResolve, .persistSnapshot]
        default:
            return []
        }
    }

    // MARK: - 起播与推进

    static func start(_ state: inout PlaybackState, queue: PlayQueue, index: Int,
                      intent: UserIntentKind, position: TimeInterval,
                      resetShuffle: Bool = false) -> [PlaybackEffect] {
        let wasPlaying = state.phase == .playing
        state.queue = queue
        state.index = index
        state.phase = .resolving
        state.position = position
        state.duration = queue[index]?.duration ?? 0
        state.pendingSeekToken = nil
        state.resolved = nil
        state.startIntent = intent
        state.generation &+= 1
        state.interrupted = false
        state.lastFailure = nil
        state.invalidatePrefetch()
        if let track = queue[index]?.id {
            state.blacklist.begin(track)
        }
        syncShuffle(&state, reset: resetShuffle)
        var effects: [PlaybackEffect] = [.cancelPrefetch]
        if wasPlaying { effects.append(.pause) }
        effects += [.resolve(index: index, deadline: Deadline.after(TimeBudget.firstAudio)),
                    .updateNowPlaying,
                    .persistSnapshot]
        return effects
    }

    private enum Direction { case forward, backward }

    private static func advance(_ state: inout PlaybackState, direction: Direction,
                                intent: UserIntentKind) -> [PlaybackEffect] {
        guard let queue = state.queue, !queue.isEmpty else { return [] }
        let count = queue.count
        var target: Int?
        switch direction {
        case .forward:
            target = state.mode == .shuffle
                ? shuffleNextWithPlan(&state, count: count)
                : PlaybackAdvance.nextIndex(count: count, current: state.index, mode: state.mode)
        case .backward:
            target = state.mode == .shuffle
                ? shufflePrevious(&state, count: count)
                : PlaybackAdvance.previousIndex(count: count, current: state.index, mode: state.mode)
        }
        guard let target, target >= 0, target < count else {
            // 心动到末尾不回开头：停住而不是回到第 1 首（FR-PLAY-005）
            state.phase = .paused
            state.position = state.duration
            state.pendingSeekToken = nil
            return [.pause, .persistSnapshot]
        }
        // 前进且目标就是已预取的那一首：直接装载预取音频，不再 resolve（T33）。
        if direction == .forward, state.mode == .repeatAll || state.mode == .shuffle,
           state.prefetch.index == target, state.prefetch.phase == .ready,
           let audio = state.prefetch.audio {
            return startWithPrefetchedAudio(&state, queue: queue, index: target,
                                            intent: intent, audio: audio)
        }
        return start(&state, queue: queue, index: target, intent: intent, position: 0)
    }

    // MARK: - 失败分流

    private static func fail(_ state: inout PlaybackState,
                             failure: AppFailure) -> [PlaybackEffect] {
        state.lastFailure = failure
        state.pendingSeekToken = nil
        // 没网：停在当前曲等网，不换源循环、不跳歌（FR-SRC-008）
        if failure == .offline {
            state.phase = .failed(.offline)
            return [.report(.offline), .persistSnapshot]
        }
        // 用户亲手点的歌失败：停在该首说明（换源/等网），不替用户跳（FR-PLAY-006）
        if state.startIntent.isUserInitiated {
            state.phase = .failed(failure)
            return [.report(failure), .persistSnapshot]
        }
        // 自动续播失败：允许跳过，但连跳 3 首就停住并提示
        state.consecutiveNoSource += 1
        guard state.consecutiveNoSource < PlaybackPolicies.autoSkipLimit else {
            state.phase = .failed(failure)
            return [.report(failure), .persistSnapshot]
        }
        let previousIndex = state.index
        let effects = advance(&state, direction: .forward, intent: .autoNext)
        // 队列只有一首（或推进回到同一首）时不能原地无限重试，直接停住
        guard !effects.isEmpty, state.index != previousIndex else {
            state.phase = .failed(failure)
            return [.report(failure), .persistSnapshot]
        }
        return [.report(failure)] + effects
    }

    /// 已解析音频在播放器装载/播放阶段失败（T46 / FR-SRC-007）：
    /// 把坏源加入黑名单，同一首自动重新取流（取流引擎按黑名单排除旧 URL），
    /// 同一首最多换 3 条源；403/429/离线/取消不换源（红线 + FR-SRC-008），直接按既有口径失败。
    /// 预取直载（T33）失败也走这里，因此不会再让用户手动点重试。
    private static func loadFailed(_ state: inout PlaybackState,
                                   failure: AppFailure) -> [PlaybackEffect] {
        guard let audio = state.resolved, let track = state.currentTrackID else {
            return fail(&state, failure: failure)
        }
        if failure == .offline || failure == .cancelled {
            return fail(&state, failure: failure)
        }
        if case .httpStatus(let status) = failure, status == 403 || status == 429 {
            return fail(&state, failure: failure)
        }
        state.blacklist.add(track: track, url: audio.url)
        guard !state.blacklist.exhausted(for: track) else {
            return fail(&state, failure: failure)
        }
        state.lastFailure = nil
        state.resolved = nil
        state.phase = .resolving
        state.pendingSeekToken = nil
        state.generation &+= 1
        return [.report(failure),
                .resolve(index: state.index, deadline: Deadline.after(TimeBudget.firstAudio)),
                .updateNowPlaying]
    }

    // MARK: - 其他事件

    private static func interruption(_ began: Bool,
                                     _ state: inout PlaybackState) -> [PlaybackEffect] {
        if began {
            guard state.phase == .playing else { return [] }
            state.phase = .paused
            state.interrupted = true
            return [.pause, .persistSnapshot, .updateNowPlaying]
        }
        guard state.interrupted else { return [] }
        state.interrupted = false
        state.phase = .playing
        return [.play, .scheduleTick]
    }

    private static func restore(_ state: inout PlaybackState,
                                snapshot: PlaybackSnapshot) -> [PlaybackEffect] {
        guard PlaybackMemoryRules.isRestorable(snapshot),
              let queue = QueueFactory.all(snapshot.items, origin: snapshot.origin),
              snapshot.index >= 0, snapshot.index < queue.count else { return [] }
        state.queue = queue
        state.index = snapshot.index
        // 播放模式只以 SettingsStore.playMode 为唯一真值源（`PlaybackEngine.start` 已读入）；
        // 旧快照里的 mode 只留档，不覆盖，避免“设置成列表循环、重启又被旧快照拉回随机”。
        state.phase = .paused
        state.duration = snapshot.duration > 0 ? snapshot.duration : (queue[snapshot.index]?.duration ?? 0)
        state.position = PlaybackMemoryRules.restoredPosition(snapshot)
        state.pendingSeekToken = nil
        state.resolved = nil
        state.startIntent = .restore
        state.generation &+= 1
        state.interrupted = false
        state.lastFailure = nil
        state.consecutiveNoSource = 0
        state.invalidatePrefetch()
        state.blacklist.reset()
        if let track = queue[snapshot.index]?.id {
            state.blacklist.begin(track)
        }
        state.shuffleOrder = []
        state.shuffleCursor = -1
        syncShuffle(&state, reset: true)
        return [.cancelPrefetch, .updateNowPlaying]
    }
}
