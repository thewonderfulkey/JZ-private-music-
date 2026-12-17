import Foundation
import JZCore

// 心动引擎：规划调度（planDelay → ensureLookahead → makePick → shortlist 试流）与现场算（livePlan）。
extension HeartbeatEngine {
    // MARK: - 调度

    /// 延迟规划（T2）：取消旧计划、换 generation 丢弃迟到结果；等待用 `ContinuousClock().sleep(until:)`。
    func schedulePlan(delay: Duration) {
        let previousGeneration = planGeneration
        planGeneration &+= 1
        let generation = planGeneration
        planTask?.cancel()
        planTask = nil
        finishPlanWaiters(generation: previousGeneration)
        let wake = Deadline(instant: ContinuousClock().now.advanced(by: delay))
        planTask = Task { [weak self] in
            guard let self else { return }
            let slept = await Self.sleep(until: wake)
            guard slept, !Task.isCancelled else {
                await self.endPlan(generation: generation)
                return
            }
            await self.ensureLookahead(target: self.timing.lookahead, generation: generation)
        }
    }

    /// 睡到 `wake`；任务取消返回 false（G25 R6：不用 `Task.sleep`）。
    static func sleep(until deadline: Deadline) async -> Bool {
        do {
            try await ContinuousClock().sleep(until: deadline.instant)
            return true
        } catch {
            return false
        }
    }

    /// 一轮规划收尾：清 `isPlanning`（仅自己的 generation）、唤醒该代等待者、清 `planTask`（仅自己的 generation）。
    func endPlan(generation: UInt64) {
        if planningGeneration == generation {
            planningGeneration = nil
            isPlanning = false
        }
        finishPlanWaiters(generation: generation)
        if planGeneration == generation {
            planTask = nil
        }
        publishIfChanged()
    }

    // MARK: - lookahead

    /// 填满 `upcoming` 到 `target`：每首候选受 `Deadline.after(lookaheadBudget)` 总预算与
    /// `timing.candidateResolve` 单候选预算约束；`position = plannedCount + 1`（Bresenham 新旧比例）。
    func ensureLookahead(target: Int, generation: UInt64) async {
        guard isActive, planGeneration == generation, !Task.isCancelled else {
            endPlan(generation: generation)
            return
        }
        guard planningGeneration != generation else { return }
        planningGeneration = generation
        isPlanning = true
        publishIfChanged()
        diagnostics?.record("heartbeat.plan:start", level: .info)

        let budget = Deadline.after(timing.lookaheadBudget)
        let noticeBeforePlan = notice
        var attempts = 0
        var added = 0
        while upcoming.count < target, attempts < timing.planAttempts,
              !Task.isCancelled, isActive, planGeneration == generation {
            guard budget.remaining > .zero else { break }
            attempts += 1
            guard let pick = await makePick(deadline: budget, generation: generation) else { break }
            guard !Task.isCancelled, isActive, planGeneration == generation else { break }
            plannedCount += 1
            upcoming.append(pick)
            added += 1
            recordPick(pick)
            publishIfChanged()
        }

        if planGeneration == generation {
            // 恢复：本轮补到候选时清掉旧回退提示；仍为空则保留提示（不静默），并记诊断。
            if added > 0, noticeBeforePlan != nil {
                notice = nil
            }
            if added == 0, upcoming.isEmpty {
                diagnostics?.record("heartbeat.plan:empty", level: .warning)
            } else {
                diagnostics?.record("heartbeat.plan:done", level: .info)
            }
        }
        endPlan(generation: generation)
    }

    /// 现场算一首（降级路径）：取消旧规划、独立 generation 取一首可播推荐，成功即置为 `currentPick`。
    ///
    /// 用户意图保护：现场算期间用户可能手点/停止/切模式——落 `currentPick` 前用
    /// `stillOnEntryTrack(entryTrackID)`（当前曲仍是发起接续时的那首）+ generation 再校验；
    /// 过期则丢弃迟到 pick（不置 currentPick、不返回），由 `handlePlaybackState` 在新曲上 adoptSeed 自愈。
    func livePlan(entryTrackID: TrackID?) async -> HeartbeatPick? {
        planGeneration &+= 1
        let generation = planGeneration
        planTask?.cancel()
        planTask = nil
        planningGeneration = generation
        isPlanning = true
        publishIfChanged()
        diagnostics?.record("heartbeat.plan:start", level: .info)

        let pick = await makePick(deadline: Deadline.after(timing.livePlanBudget),
                                  generation: generation)
        if planningGeneration == generation {
            planningGeneration = nil
            isPlanning = false
        }
        guard let pick else {
            if planGeneration == generation {
                diagnostics?.record("heartbeat.plan:empty", level: .warning)
            }
            publishIfChanged()
            return nil
        }
        // 现场算期间若用户手点/停止/切模式或规划被换掉：丢弃迟到 pick（不置 currentPick、不返回）。
        guard isActive, planGeneration == generation else {
            publishIfChanged()
            return nil
        }
        guard await stillOnEntryTrack(entryTrackID), isActive, planGeneration == generation else {
            publishIfChanged()
            return nil
        }
        plannedCount += 1
        currentPick = pick
        notice = nil
        fallbackPending = false
        recordPick(pick)
        diagnostics?.record("heartbeat.plan:done", level: .info)
        publishIfChanged()
        return pick
    }

    /// 记录一条推荐诊断（只写，不参与判断 G10）。
    func recordPick(_ pick: HeartbeatPick) {
        let channel = pick.channel.rawValue
        let reason = pick.reason.rawValue
        let score = Self.scoreText(pick.score)
        diagnostics?.record(
            "heartbeat.pick:channel=\(channel),reason=\(reason),score=\(score),track=\(pick.track.id.key)",
            level: .info)
    }

    static func scoreText(_ score: Double) -> String {
        String(format: "%.2f", score)
    }

    // MARK: - makePick（候选池梯子）

    /// 做一首推荐：固定 `now` 采集五路信号 → 画像/冷启动/新旧 → 候选池梯子 → shortlist 试流 → Pick。
    /// 每次规划都重新读 `settings.heartbeatOldShare()`（不缓存，T5）。
    func makePick(deadline: Deadline, generation: UInt64) async -> HeartbeatPick? {
        guard isActive, planGeneration == generation, !Task.isCancelled else { return nil }
        await ensureDislikesLoaded()
        let now = clock()
        let collected = await signals.signals(now: now)
        guard isActive, planGeneration == generation, !Task.isCancelled else { return nil }

        let profile = HeartbeatProfileRules.buildProfile(collected)
        let oldShare = HeartbeatMix.clampOldShare(await settings.heartbeatOldShare())
        let coldStart = HeartbeatColdStart.isColdStart(collected)
        let position = plannedCount + 1
        let wantOld = HeartbeatMix.wantsOld(position: position, oldShare: oldShare)
        diagnostics?.record(coldStart ? "heartbeat.coldstart:on" : "heartbeat.coldstart:off",
                            level: .info)

        let state = await playback.snapshot()
        let queuedIDs = Set(state.queue?.trackIDs ?? [])
        let excluded = sessionPlayed
            .union(queuedIDs)
            .union(dislikedSongSet)
            .union(upcoming.map(\.track.id))
        let context = HeartbeatRankContext(sessionPlayed: sessionPlayed,
                                           queuedIDs: queuedIDs,
                                           recentTracks: recentTracks,
                                           recentArtists: recentArtists,
                                           recentTags: recentTags(),
                                           dislikedSongs: dislikedSongSet,
                                           dislikedArtists: dislikedArtistSet,
                                           seen7d: profile.seen7d)

        let pools: [CandidatePool]
        if coldStart {
            pools = [.hot, .recall, .library]
        } else if wantOld {
            pools = [.oldLove, .playlist, .recall, .hot, .library]
        } else {
            pools = [.recall, .oldLove, .playlist, .hot, .library]
        }

        for pool in pools {
            guard isActive, planGeneration == generation, !Task.isCancelled else { return nil }
            guard deadline.remaining > .zero else { return nil }
            let candidates = await candidates(for: pool, profile: profile, signals: collected,
                                              now: now, excluded: excluded, context: context,
                                              deadline: deadline, generation: generation)
            guard isActive, planGeneration == generation, !Task.isCancelled else { return nil }
            guard !candidates.isEmpty else { continue }
            if let pick = await pickFrom(candidates, pool: pool, deadline: deadline,
                                         generation: generation) {
                return pick
            }
        }
        return nil
    }

    /// 最近 5 首的风格标签并集（`penalty` 的标签断裂判定口径）。
    func recentTags() -> Set<String> {
        var tags = Set<String>()
        for track in recentTracks.suffix(HeartbeatPolicies.tagWindowSize) {
            tags.formUnion(HeartbeatProfileRules.tags(track))
        }
        return tags
    }

    // MARK: - shortlist 试流

    /// `shortlist = diversify(prefix(14), limit: 3)` → 逐个 `streams.resolve`（`candidateResolve` 预算）
    /// → 首个可播即 `HeartbeatPick(channel: 当前池, chartRank: 热榜)`；失败换下一个；全失败 → 下一级池子。
    func pickFrom(_ candidates: [HeartbeatScored], pool: CandidatePool,
                  deadline: Deadline, generation: UInt64) async -> HeartbeatPick? {
        guard !candidates.isEmpty else { return nil }
        let shortlist = HeartbeatRanker.diversify(
            Array(candidates.prefix(HeartbeatPolicies.shortlistPrefix)),
            limit: HeartbeatPolicies.shortlistLimit,
            recent: recentTracks)
        for scored in shortlist {
            guard isActive, planGeneration == generation, !Task.isCancelled else { return nil }
            guard deadline.remaining > .zero else { return nil }
            let candidateDeadline = Deadline.after(timing.candidateResolve).capped(by: deadline)
            let resolution = await streams.resolve(scored.track, before: candidateDeadline)
            guard isActive, planGeneration == generation, !Task.isCancelled else { return nil }
            switch resolution {
            case .resolved:
                diagnostics?.record("heartbeat.prefetch:ok", level: .info)
                let rank: Int? = pool == .hot ? Int(scored.detail) : nil
                return HeartbeatPick(track: scored.track, reason: scored.reason,
                                     detail: scored.detail, score: scored.score,
                                     channel: pool.channel, chartRank: rank)
            case .failed:
                diagnostics?.record("heartbeat.prefetch:failed", level: .warning)
                continue
            }
        }
        return nil
    }
}
