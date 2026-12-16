import Foundation
import JZCore

extension RecognizeEngine {
    // MARK: - 解析（候选搜索 + 闸/兜底 + 宽搜 + 池/其他版本；总预算 resolveBudget，到点不挂死）

    /// 解析一轮候选：
    /// 1. 对 `ordered` 里每个候选并发搜索（`"title artistLine"`，limit 20，`recordHistory:false`）；
    /// 2. 按官方顺序取第一条 `RecognizeRules.resolve != nil` 为主结果；无则 `fallbackOriginal`；再无则 main=nil；
    /// 3. 宽搜 `baseTitle(heard.title)`（limit 30，`recordHistory:false`），池 = 候选解析结果（带 mark）+ 宽搜（unknown）；
    /// 4. `otherVersions`/`mainBadge`/`evidence`/`heard` 组装 `RecognizeResult`；`main != nil` 先写历史再 emit；
    /// 5. 总预算到点（任何候选搜索超时 / 宽搜超时）都不挂死：候选阶段到点 → `main=nil, others=[], heard=第一个候选`。
    func resolve(candidates: [RecognizeCandidate], earlyHit: Bool, generation runGeneration: UInt64) async {
        let deadline = Deadline.after(resolveBudget)
        let searchResults = await gatherCandidateSearches(candidates: candidates, before: deadline)
        guard isCurrent(runGeneration), !Task.isCancelled else { return }

        // 候选阶段到点（任一搜索超时或预算耗尽）→ 不转圈：无主结果、无其他版本、heard=第一个候选。
        let timedOut = searchResults.contains { $0 == nil } || deadline.remaining <= .zero
        if timedOut {
            let heard = candidates[0]
            let evidence = RecognizeRules.evidence(heard: heard, main: nil, channel: heard.channel,
                                                   earlyHit: earlyHit)
            diagnostics?.record("recognize.resolve:timeout", level: .warning)
            let result = RecognizeResult(heard: heard, main: nil, mainBadge: nil, others: [],
                                         evidence: evidence)
            diagnostics?.record("recognize.resolve:main=0,others=0", level: .info)
            guard isCurrent(runGeneration), !Task.isCancelled else { return }
            setState(.result(result))
            return
        }

        let landed = searchResults.map { $0 ?? [] }
        var resolvedPairs: [(candidate: RecognizeCandidate, track: DisplayedTrack?)] = []
        var fallbackPool: [TrackID: DisplayedTrack] = [:]
        for (index, candidate) in candidates.enumerated() {
            let songs = landed[index]
            let track = RecognizeRules.resolve(candidate: candidate, songs: songs)
            resolvedPairs.append((candidate, track))
            for song in songs { fallbackPool[song.id] = song }
        }

        var main: DisplayedTrack?
        var heard = candidates[0]
        if let hit = resolvedPairs.first(where: { $0.track != nil }), let track = hit.track {
            main = track
            heard = hit.candidate
        } else if let fallback = RecognizeRules.fallbackOriginal(candidates: candidates,
                                                                 resolved: fallbackPool) {
            main = fallback.track
            heard = fallback.candidate
        }

        // 宽搜：baseTitle(heard.title)；只搜非空，与剩余预算竞速（超时保留已解析主结果）。
        var broadSongs: [DisplayedTrack] = []
        var broadTimedOut = false
        let broadText = RecognizeRules.broadSearchText(heard: heard)
        if !broadText.isEmpty {
            if deadline.remaining > .zero {
                let request = SearchRequest(text: broadText, scope: .all, page: 1,
                                            limit: RecognizePolicies.titleSearchLimit,
                                            recordHistory: false)
                let searchPort = search
                if let songs = await Self.race({ await searchPort.search(request).songs },
                                               before: deadline) {
                    broadSongs = songs
                } else {
                    broadTimedOut = true
                }
                guard isCurrent(runGeneration), !Task.isCancelled else { return }
            } else {
                broadTimedOut = true
            }
        }

        var pool: [(track: DisplayedTrack, mark: RecognizeOriginalMark)] = []
        for pair in resolvedPairs {
            if let track = pair.track {
                pool.append((track: track, mark: pair.candidate.originalMark))
            }
        }
        for song in broadSongs { pool.append((track: song, mark: .unknown)) }
        let others = RecognizeRules.otherVersions(heard: heard, main: main, pool: pool)
        let mainBadge = RecognizeRules.mainBadge(heard: heard, main: main)
        let evidence = RecognizeRules.evidence(heard: heard, main: main, channel: heard.channel,
                                               earlyHit: earlyHit)
        let result = RecognizeResult(heard: heard, main: main, mainBadge: mainBadge,
                                     others: others, evidence: evidence)

        if broadTimedOut {
            diagnostics?.record("recognize.resolve:timeout", level: .warning)
        }
        diagnostics?.record("recognize.resolve:main=\(main == nil ? 0 : 1),others=\(others.count)",
                            level: .info)
        guard isCurrent(runGeneration), !Task.isCancelled else { return }
        if let main {
            await history.recordRecognized(main)
            guard isCurrent(runGeneration), !Task.isCancelled else { return }
            diagnostics?.record("recognize.history:written", level: .info)
        }
        setState(.result(result))
    }

    // MARK: - 候选搜索（并发、同预算、全部 recordHistory:false）

    private func gatherCandidateSearches(candidates: [RecognizeCandidate], before deadline: Deadline)
        async -> [[DisplayedTrack]?] {
        let searchPort = search
        return await withTaskGroup(of: (Int, [DisplayedTrack]?).self) { group in
            for (index, candidate) in candidates.enumerated() {
                let text = RecognizeRules.searchText(for: candidate)
                group.addTask {
                    guard !text.isEmpty else { return (index, [DisplayedTrack]()) }
                    let request = SearchRequest(text: text, scope: .all, page: 1,
                                                limit: RecognizePolicies.candidateSearchLimit,
                                                recordHistory: false)
                    let songs = await Self.race({ await searchPort.search(request).songs },
                                                before: deadline)
                    return (index, songs)
                }
            }
            var results = [[DisplayedTrack]?](repeating: nil, count: candidates.count)
            for await (index, songs) in group where index < results.count {
                results[index] = songs
            }
            return results
        }
    }

    // MARK: - 超时竞速（不等待未响应的搜索子任务；到点/取消立刻返回 nil）

    static func race<T: Sendable>(_ operation: @escaping @Sendable () async -> T,
                                  before deadline: Deadline) async -> T? {
        let gate = RecognizeRaceGate<T>()
        Task { await gate.finish(await operation()) }
        Task {
            do {
                try await ContinuousClock().sleep(until: deadline.instant)
            } catch {
                return
            }
            await gate.finish(nil)
        }
        return await withTaskCancellationHandler {
            await gate.wait()
        } onCancel: {
            Task { await gate.finish(nil) }
        }
    }
}

/// 单次竞速闸：结果/超时/取消三选一，首个 finish 生效；迟到结果丢弃。
actor RecognizeRaceGate<T: Sendable> {
    private var finished = false
    private var value: T?
    private var waiter: CheckedContinuation<T?, Never>?

    func finish(_ result: T?) {
        guard !finished else { return }
        finished = true
        if let waiter {
            self.waiter = nil
            waiter.resume(returning: result)
        } else {
            value = result
        }
    }

    func wait() async -> T? {
        if finished { return value }
        return await withCheckedContinuation { (continuation: CheckedContinuation<T?, Never>) in
            if finished {
                continuation.resume(returning: value)
            } else {
                waiter = continuation
            }
        }
    }
}
