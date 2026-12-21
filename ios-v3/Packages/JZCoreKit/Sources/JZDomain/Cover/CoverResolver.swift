import Foundation
import JZCore

// MARK: - 网络/本地取数端口（JZNetwork 唯一 live 实现；测试 fake）

/// 一条封面腿的取数结果。
public struct CoverLegResult: Equatable, Sendable {
    public let candidates: [DisplayedTrack]
    public let failure: AppFailure?

    public init(candidates: [DisplayedTrack] = [], failure: AppFailure? = nil) {
        self.candidates = candidates
        self.failure = failure
    }
}

/// 封面兜底的取数端口：
/// - `candidates`：按 `CoverLeg` 查候选（身份字段 + 封面 URL）；`samePlatformDetail` 返回“源曲 + 精确图 URL”；
/// - `localCoverPath`：本地旁车定位（`Download/Cover/...`；找不到返回 nil）；
/// - `isOffline`：离线短路，不发起任何外部查询。
public protocol CoverSourceFetching: Sendable {
    func isOffline() async -> Bool
    func localCoverPath(for track: DisplayedTrack) async -> String?
    func candidates(for track: DisplayedTrack, leg: CoverLeg, before deadline: Deadline) async -> CoverLegResult
}

// MARK: - CoverResolver（唯一封面解析编排；纯逻辑可测）

/// 一套封面兜底引擎（M8-6 T7；老板 2026-12-21 拍板口径）：
///
/// 顺序：本地/旁车 → 已有源 URL → 成功缓存 → 同平台精确补图 → 跨源严格匹配 → iTunes → 失败缓存；
/// 预算：每首最多 `CoverPolicy.maxExternalLookups` 腿、并发 `maxConcurrentResolutions`、每分/每启动限额、单腿/总超时；
/// 身份：候选必须过 `CoverMatch`（复用 `IdentityEngine`）；B 站行不兜底；不修改 `DisplayedTrack`/记录；
/// 缓存：成功 30d、硬失败 24h、瞬态 5m→30m 退避、死链 24h；单飞（同 key 并发只解析一次）；离线短路；
/// 持久化：`CoverCachePersisting`（live 写 `Library/Caches/Covers/resolutions.json`；nil = 纯内存）。
public actor CoverResolver: CoverResolving {
    private let fetcher: any CoverSourceFetching
    private let persisting: (any CoverCachePersisting)?
    private let now: @Sendable () -> Date

    private var state = CoverCacheState.empty
    private var stateLoaded = false
    private var inFlight: [String: Task<CoverResolution, Never>] = [:]

    private var activeResolutions = 0
    private var permitWaiters: [CheckedContinuation<Void, Never>] = []

    private var lookupTimes: [Date] = []
    private var launchLookups = 0

    public init(fetcher: any CoverSourceFetching,
                persisting: (any CoverCachePersisting)? = nil,
                now: @escaping @Sendable () -> Date = Date.init) {
        self.fetcher = fetcher
        self.persisting = persisting
        self.now = now
    }

    // MARK: - CoverResolving

    public func cover(for query: CoverQuery) async -> CoverResolution {
        await ensureLoaded()
        let key = query.cacheKey
        let current = now()

        // 1. 成功缓存（未过期、未判死）。
        if let url = CoverCacheRules.successURL(for: key, in: state, now: current),
           let accepted = CoverPolicy.acceptedExistingSource(url),
           case .remote(let normalized) = accepted,
           !CoverCacheRules.isDeadURL(normalized, in: state, now: current) {
            return .remote(normalized)
        }

        // 2. 已持有来源（已有 URL / 本地旁车；死链跳过）→ 只登记/直读，不搜索。
        if let existing = await existingResolution(for: query, now: current) {
            return existing
        }

        // 3. 失败缓存（硬失败 24h / 瞬态 5m→30m）：期内不重跑搜索链。
        if CoverCacheRules.activeFailure(for: key, in: state, now: current) != nil {
            return .none
        }

        // 4. 平台/身份例外：B 站榜行只认行内 mv_cover；空歌名无可信身份 → 不兜底。
        guard CoverPolicy.allowsFallback(query.track),
              CoverPolicy.hasResolvableIdentity(query.track) else {
            return .none
        }

        // 5. 单飞：同 key 并发只解析一次。
        if let pending = inFlight[key] { return await pending.value }
        let task = Task<CoverResolution, Never> { [weak self] in
            guard let self else { return .none }
            return await self.resolveFresh(query: query, key: key)
        }
        inFlight[key] = task
        let result = await task.value
        inFlight[key] = nil
        return result
    }

    public func reportImageFailure(urlString: String, for query: CoverQuery) async {
        await ensureLoaded()
        let current = now()
        let key = query.cacheKey
        let normalized: String
        if let accepted = CoverPolicy.acceptedExistingSource(urlString) {
            normalized = accepted.urlString
        } else {
            normalized = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !normalized.isEmpty else { return }
        CoverCacheRules.markDeadURL(normalized, now: current, in: &state)
        // 若这正是缓存里的成功 URL：清成功（下次解析会跳过死链再找其它源）。
        // 注意：这里不写瞬态失败——直读 URL 失败时 TrackArtwork 会立刻再调 `cover(for:)` 找兜底；
        // 写退避会让这次降级被自己的失败记录挡住。真正“所有腿都失败”由 `resolveFresh` 记负缓存。
        if CoverCacheRules.successURL(for: key, in: state) == normalized {
            state.successes[key] = nil
        }
        await persist()
    }

    public func isKnownDeadURL(_ urlString: String) async -> Bool {
        await ensureLoaded()
        let normalized: String
        if let accepted = CoverPolicy.acceptedExistingSource(urlString) {
            normalized = accepted.urlString
        } else {
            normalized = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !normalized.isEmpty else { return false }
        return CoverCacheRules.isDeadURL(normalized, in: state, now: now())
    }

    // MARK: - 已有来源/本地

    private func existingResolution(for query: CoverQuery, now current: Date) async -> CoverResolution? {
        let key = query.cacheKey
        for raw in [query.existingURL, query.localCoverHint, query.track.coverURL] {
            guard let raw, let accepted = CoverPolicy.acceptedExistingSource(raw) else { continue }
            switch accepted {
            case .local(let path):
                if !CoverCacheRules.isDeadURL(path, in: state, now: current) {
                    return .local(path)
                }
            case .remote(let url):
                if !CoverCacheRules.isDeadURL(url, in: state, now: current) {
                    // 已有源封面优先：登记为当前 key 的成功选择（不搜索；后续跨屏读同一份）。
                    CoverCacheRules.recordSuccess(key: key, url: url, source: "existing",
                                                  now: current, in: &state)
                    await persist()
                    return .remote(url)
                }
            }
        }
        // 本地旁车定位（失败不缓存：文件可能稍后由下载/导入写出）。
        if let path = await fetcher.localCoverPath(for: query.track),
           let accepted = CoverPolicy.acceptedExistingSource(path),
           case .local(let localPath) = accepted,
           !CoverCacheRules.isDeadURL(localPath, in: state, now: current) {
            return .local(localPath)
        }
        return nil
    }

    // MARK: - 新解析（并发闸 + 预算 + 顺序腿 + 身份闸 + 缓存）

    private func resolveFresh(query: CoverQuery, key: String) async -> CoverResolution {
        // 等待期间可能已有别的任务写入缓存/失败记录。
        let entering = now()
        if let url = CoverCacheRules.successURL(for: key, in: state, now: entering),
           let accepted = CoverPolicy.acceptedExistingSource(url),
           case .remote(let normalized) = accepted,
           !CoverCacheRules.isDeadURL(normalized, in: state, now: entering) {
            return .remote(normalized)
        }
        if CoverCacheRules.activeFailure(for: key, in: state, now: entering) != nil {
            return .none
        }
        // 离线短路：不发任何外部请求；不写失败缓存（恢复网络后还能解析）。
        if await fetcher.isOffline() { return .none }

        await acquirePermit()
        defer { releasePermit() }

        let totalDeadline = Deadline.after(CoverPolicy.totalTimeout)
        let legs = Array(CoverPolicy.legOrder(for: query.track).prefix(CoverPolicy.maxExternalLookups))
        var lookups = 0
        var hadTransientFailure = false

        for leg in legs {
            if totalDeadline.remaining <= .zero { break }
            let checkNow = now()
            guard allowLookup(now: checkNow) else { break }
            recordLookup(now: checkNow)
            lookups += 1

            let legDeadline = Deadline.after(CoverPolicy.legTimeout).capped(by: totalDeadline)
            let result = await fetcher.candidates(for: query.track, leg: leg, before: legDeadline)
            if Task.isCancelled { return .none }
            if let failure = result.failure, failure != .cancelled {
                hadTransientFailure = true
            }
            let dead = deadURLSet(now: now())
            if let url = CoverMatch.pickFirstCoverURL(from: result.candidates,
                                                      for: query.track,
                                                      deadURLs: dead) {
                CoverCacheRules.recordSuccess(key: key, url: url, source: leg.rawValue,
                                              now: now(), in: &state)
                await persist()
                return .remote(url)
            }
        }

        // 未跑满预算（限流/总超时）→ 只记瞬态退避，不写 24h 硬失败（避免把“没来得及查”当成“没有”）。
        let incomplete = lookups < legs.count
        if lookups > 0 || incomplete {
            let finish = now()
            if hadTransientFailure || incomplete {
                CoverCacheRules.recordTransientFailure(for: key, now: finish, in: &state)
            } else {
                CoverCacheRules.recordHardFailure(for: key, now: finish, in: &state)
            }
            await persist()
        }
        return .none
    }

    private func deadURLSet(now current: Date) -> Set<String> {
        Set(state.deadURLs.keys.filter {
            CoverCacheRules.isDeadURL($0, in: state, now: current)
        })
    }

    // MARK: - 并发闸（解析 ≤2）

    private func acquirePermit() async {
        if activeResolutions < CoverPolicy.maxConcurrentResolutions {
            activeResolutions += 1
            return
        }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            permitWaiters.append(continuation)
        }
    }

    private func releasePermit() {
        if !permitWaiters.isEmpty {
            let next = permitWaiters.removeFirst()
            next.resume()
        } else {
            activeResolutions = max(0, activeResolutions - 1)
        }
    }

    // MARK: - 外部查询限流（每分 20 / 每启动 60）

    private func allowLookup(now current: Date) -> Bool {
        if launchLookups >= CoverPolicy.maxLookupsPerLaunch { return false }
        lookupTimes.removeAll { current.timeIntervalSince($0) >= 60 }
        return lookupTimes.count < CoverPolicy.maxLookupsPerMinute
    }

    private func recordLookup(now current: Date) {
        launchLookups += 1
        lookupTimes.append(current)
    }

    // MARK: - 持久化（可失败不阻塞；缓存可丢）

    private func ensureLoaded() async {
        guard !stateLoaded else { return }
        if let persisting {
            let loaded = await persisting.loadState()
            state = CoverCacheRules.pruned(loaded, now: now())
        }
        stateLoaded = true
    }

    private func persist() async {
        state = CoverCacheRules.pruned(state, now: now())
        if let persisting {
            await persisting.saveState(state)
        }
    }

    // MARK: - 测试观测（@testable）

    func currentCacheState() -> CoverCacheState { state }
    var lookupCount: Int { launchLookups }
    var inFlightCount: Int { inFlight.count }
}
