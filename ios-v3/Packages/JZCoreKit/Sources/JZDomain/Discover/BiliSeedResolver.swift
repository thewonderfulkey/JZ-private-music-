import Foundation
import JZCore

/// B 站榜行取流种子解析（S2 / FR-HOME-009 / 计划 E5）：`TrackSeedProviding` 唯一 B 站实现。
///
/// 职责边界：
/// - **只返回 `TrackSeed`**（候选身份：platform/platformID/title/artists/album/duration/coverURL）；
///   绝不构造/改写 `DisplayedTrack` —— 展示身份永远来自调用方传入的榜单行快照；
/// - 复用唯一搜索引擎 `SearchEngine` 与唯一身份引擎 `IdentityEngine`（`BiliSeedPolicies` 只做纯打分/择优）；
/// - 查询变体最多 4 条，**每条查询都与剩余 seed 子预算竞速**（`TimeBudget.externalSeedResolve`，
///   从总起播预算切出，超时即停；不让 8s 搜索吃光 8s 首播预算）；跨查询累积候选、完美早停；
/// - 自动搜索不写用户搜索历史（`recordHistory: false`）；
/// - 进程内缓存**只存 seed**，key 含行身份（`musicID|title|singer|album`）；LRU 上限 400；
///   单飞去重；失败不缓存；
/// - 本地/缓存早退（离线可播）：已下载/已缓存且同曲时直接返回可走通 `StreamEngine` 本地/缓存分支的
///   seed（不搜索、不写缓存，离线也能播）；缓存 identity 不同曲则不采用，走正常网络解析。
public actor BilibiliSeedResolver: TrackSeedProviding {
    private enum SearchRaceResult: Sendable {
        case outcome(SearchOutcome)
        case timedOut
        case cancelled
    }

    private let search: any SearchServing
    private let diagnostics: any DiagnosticsPort
    private let local: (any LocalAudioLocating)?
    private let cache: (any MediaCachePort)?
    private let capacity: Int

    /// 只存 seed（不存展示字段）；LRU 用 `order`（尾=最近使用）。
    private var seeds: [String: TrackSeed] = [:]
    private var order: [String] = []
    /// 单飞：同 key 并发只跑一轮解析。
    private var inFlight: [String: (id: UUID, task: Task<Result<TrackSeed, AppFailure>, Never>)] = [:]

    public init(search: any SearchServing,
                diagnostics: any DiagnosticsPort,
                local: (any LocalAudioLocating)? = nil,
                cache: (any MediaCachePort)? = nil,
                capacity: Int = DiscoverLimits.biliSeedCacheLimit) {
        self.search = search
        self.diagnostics = diagnostics
        self.local = local
        self.cache = cache
        self.capacity = max(capacity, 1)
    }

    // MARK: - 测试/诊断

    public func cachedSeedCount() -> Int { seeds.count }

    public func clearCache() {
        seeds.removeAll()
        order.removeAll()
    }

    // MARK: - TrackSeedProviding

    public func seed(for display: DisplayedTrack, before deadline: Deadline) async
        -> Result<TrackSeed, AppFailure> {
        // 普通四平台/本地行：展示身份即种子（零网络/零缓存）。
        guard display.isBilibiliChartRow else {
            return .success(TrackSeed(display: display))
        }
        let musicID = display.id.raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !musicID.isEmpty else {
            return .failure(.unknown(BiliSeedFailure.unresolved))
        }
        if Task.isCancelled { return .failure(.cancelled) }

        // ① 已下载（本地文件）：返回行身份 seed，让 StreamEngine 本地分支走通（离线可播）。
        if let local, await local.localURL(for: display.id) != nil {
            diagnostics.record("bili.seed.local \(display.id.key)", level: .info)
            return .success(TrackSeed(display: display))
        }

        // ② 播放缓存：仅当 sidecar identity 与行同曲时早退（用 cached identity 构造 seed，带时长）；
        //    缓存分支只看 trackID + identity；identity 不同曲 → 不采用，继续正常网络解析。
        if let cache, await cache.cachedURL(for: display.id) != nil {
            let rowRef = RecordingRef(title: display.title, artists: display.artists,
                                      album: display.album, duration: nil)
            if let identity = await cache.cachedIdentity(for: display.id),
               IdentityEngine.verdict(rowRef, identity).isSame {
                diagnostics.record("bili.seed.cached \(display.id.key)", level: .info)
                let cachedSeed = TrackSeed(platform: .local,
                                           platformID: display.id.raw,
                                           title: identity.title,
                                           artists: identity.artists,
                                           album: identity.album,
                                           duration: identity.duration ?? 0,
                                           coverURL: display.coverURL)
                return .success(cachedSeed)
            }
        }

        // ③ 行身份 key（含 title/singer/album，不含封面）；命中只取 seed。
        let key = BiliSeedPolicies.cacheKey(musicID: musicID, title: display.title,
                                            singer: display.artists.first ?? "",
                                            album: display.album)
        if let hit = seeds[key] {
            touch(key)
            diagnostics.record("bili.seed.hit \(display.id.key)", level: .info)
            return .success(hit)
        }

        // ④ 子预算：从总起播预算里切出；已过期直接超时；单飞 join 也受自己的子预算约束。
        let seedDeadline = Deadline.after(TimeBudget.externalSeedResolve).capped(by: deadline)
        guard seedDeadline.remaining > .zero else { return .failure(.timeout) }

        if let existing = inFlight[key] {
            diagnostics.record("bili.seed.singleflight \(display.id.key)", level: .info)
            // 单飞共享 task 自身被 seedDeadline 约束（每条 query 与子预算竞速）；这里直接等它收尾，
            // 不再用同一 deadline 抢先超时（否则「q1 有 best、q2 超时」会在 task 返回 best 前被抢成 timeout）。
            let result = await existing.task.value
            if Task.isCancelled { return .failure(.cancelled) }
            return result
        }

        let taskID = UUID()
        let created = Task<Result<TrackSeed, AppFailure>, Never> { [weak self] in
            guard let self else { return .failure(.cancelled) }
            let result = await self.resolveRow(display, before: seedDeadline)
            await self.finish(key: key, taskID: taskID, result: result)
            return result
        }
        inFlight[key] = (id: taskID, task: created)
        let result = await created.value
        if Task.isCancelled { return .failure(.cancelled) }
        return result
    }

    // MARK: - 一轮解析（逐查询竞速 + 跨查询累积 + 完美早停）

    private func resolveRow(_ display: DisplayedTrack, before deadline: Deadline) async
        -> Result<TrackSeed, AppFailure> {
        let rowRef = RecordingRef(title: display.title, artists: display.artists,
                                  album: display.album, duration: nil)
        let queryArtists = BiliSeedRules.queryArtists(singerRaw: display.artists.first ?? "")
        let queries = BiliSeedPolicies.queries(title: display.title, artists: queryArtists)
        guard !queries.isEmpty else {
            return .failure(.unknown(BiliSeedFailure.unresolved))
        }

        var best: BiliSeedPolicies.PickResult?
        var sawCandidate = false
        var timedOut = false
        var statuses: [PlatformStatus] = []

        queryLoop: for (index, query) in queries.enumerated() {
            if Task.isCancelled { return .failure(.cancelled) }
            if deadline.remaining <= .zero {
                timedOut = true
                break queryLoop
            }
            switch await searchOnce(query, before: deadline) {
            case .cancelled:
                return .failure(.cancelled)
            case .timedOut:
                timedOut = true
                break queryLoop
            case .outcome(let outcome):
                statuses.append(contentsOf: outcome.platformStatus)
                if !outcome.songs.isEmpty { sawCandidate = true }
                if let picked = BiliSeedPolicies.pickBest(from: outcome.songs, row: rowRef,
                                                          queryIndex: index) {
                    if let current = best {
                        if picked.score < current.score { best = picked }
                    } else {
                        best = picked
                    }
                    if picked.isPerfect { break queryLoop }
                }
            }
        }

        if let best {
            let candidate = best.candidate
            let seed = TrackSeed(platform: candidate.platform,
                                 platformID: candidate.id.raw,
                                 title: candidate.title,
                                 artists: candidate.artists,
                                 album: candidate.album,
                                 duration: candidate.duration,
                                 coverURL: candidate.coverURL)
            diagnostics.record("bili.seed.resolved \(display.id.key) -> \(candidate.id.key)",
                               level: .info)
            return .success(seed)
        }

        if Task.isCancelled { return .failure(.cancelled) }

        let failure = classifyFailure(sawCandidate: sawCandidate, timedOut: timedOut,
                                      statuses: statuses)
        diagnostics.record("bili.seed.failed \(display.id.key) \(failure)", level: .warning)
        return .failure(failure)
    }

    private func classifyFailure(sawCandidate: Bool, timedOut: Bool,
                                 statuses: [PlatformStatus]) -> AppFailure {
        if sawCandidate { return .unknown(BiliSeedFailure.unresolved) }
        if timedOut { return .timeout }
        let failures = statuses.compactMap(\.failure)
        if !failures.isEmpty, failures.allSatisfy({ $0 == .offline }) {
            return .offline
        }
        if !failures.isEmpty, failures.count == statuses.count,
           failures.allSatisfy({ $0 == .timeout }) {
            return .timeout
        }
        return .unknown(BiliSeedFailure.unresolved)
    }

    // MARK: - 搜索竞速（每条 query 与剩余 seed 子预算）

    private func searchOnce(_ query: String, before deadline: Deadline) async -> SearchRaceResult {
        if Task.isCancelled { return .cancelled }
        let search = self.search
        let request = SearchRequest(text: query, scope: .all, page: 1,
                                    limit: BiliSeedPolicies.candidateLimit,
                                    recordHistory: false)
        let raced: SearchRaceResult? = await withTaskGroup(of: SearchRaceResult?.self) { group in
            group.addTask {
                SearchRaceResult.outcome(await search.search(request))
            }
            group.addTask {
                do {
                    try await ContinuousClock().sleep(until: deadline.instant)
                } catch {
                    return SearchRaceResult.cancelled
                }
                return SearchRaceResult.timedOut
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        if Task.isCancelled { return .cancelled }
        return raced ?? .timedOut
    }

    // MARK: - 缓存（LRU；失败不缓存）

    private func touch(_ key: String) {
        order.removeAll { $0 == key }
        order.append(key)
    }

    private func finish(key: String, taskID: UUID, result: Result<TrackSeed, AppFailure>) {
        if inFlight[key]?.id == taskID {
            inFlight[key] = nil
        }
        guard case .success(let seed) = result else { return }
        if seeds[key] == nil, order.count >= capacity, let oldest = order.first {
            order.removeFirst()
            seeds[oldest] = nil
            diagnostics.record("bili.seed.evict \(oldest)", level: .info)
        }
        seeds[key] = seed
        touch(key)
    }
}
