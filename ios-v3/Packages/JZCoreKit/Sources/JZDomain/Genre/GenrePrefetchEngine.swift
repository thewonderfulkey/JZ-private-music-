import Foundation
import JZCore

/// 后台标签预取目标：曲目 ID + 只用于查询的录音元数据种子。
public struct GenrePrefetchTarget: Sendable, Equatable {
    public let trackID: TrackID
    public let seed: GenreLookupSeed

    public init(track: DisplayedTrack) {
        self.trackID = track.id
        self.seed = GenreLookupSeed(title: track.title, artists: track.artists,
                                    album: track.album, duration: track.duration)
    }

    public init(trackID: TrackID, seed: GenreLookupSeed) {
        self.trackID = trackID
        self.seed = seed
    }
}

/// 本地库标签预取来源（App 组合根用下载/收藏/最近播放实现）。
public protocol GenrePrefetchTargetProviding: Sendable {
    func genrePrefetchTargets() async -> [GenrePrefetchTarget]
}

/// 播放器/视图层把“新出现的歌”交给唯一后台队列（不自己发标签网络请求）。
public protocol GenrePrefetchEnqueuing: Sendable {
    func prefetch(_ target: GenrePrefetchTarget) async
}

/// 唯一后台标签补全队列（T90/T91）：
/// - 逐首串行（不同时发多首歌的标签请求）；每首前等播放解析空闲；
/// - 当前播放曲/新出现的歌插到队首，不排在本地库全量队列后面；
/// - 403/429 立即停整批（红线），本次运行不再继续后台查询；
/// - 首与首之间短暂让出（Policies 常量）；所有持久化仍由唯一 `GenreStore` 负责。
public actor GenrePrefetchEngine: GenrePrefetchEnqueuing {
    private struct Pending {
        let target: GenrePrefetchTarget
        var waiters: [CheckedContinuation<Void, Never>]
    }

    private let store: GenreStore
    private let source: (any GenrePrefetchTargetProviding)?
    private let diagnostics: (any DiagnosticsPort)?
    private let waitForPlaybackIdle: @Sendable () async -> Void
    private var queue: [Pending] = []
    private var queuedIDs: Set<String> = []
    private var runningID: String?
    private var runningWaiters: [CheckedContinuation<Void, Never>] = []
    private var pumping = false
    private var started = false
    private var stoppedForRateLimit = false
    private var completed = 0

    public init(store: GenreStore,
                source: (any GenrePrefetchTargetProviding)? = nil,
                diagnostics: (any DiagnosticsPort)? = nil,
                waitForPlaybackIdle: @escaping @Sendable () async -> Void = {}) {
        self.store = store
        self.source = source
        self.diagnostics = diagnostics
        self.waitForPlaybackIdle = waitForPlaybackIdle
    }

    /// 启动一次本地库全量预取（幂等；后台执行，不阻塞启动）。
    public func start() {
        guard !started else { return }
        started = true
        guard let source else { return }
        Task { [weak self] in
            let targets = await source.genrePrefetchTargets()
            await self?.enqueueLibrary(targets)
        }
    }

    private func enqueueLibrary(_ targets: [GenrePrefetchTarget]) {
        guard !stoppedForRateLimit else { return }
        for target in targets {
            let key = target.trackID.key
            guard key != runningID, queuedIDs.insert(key).inserted else { continue }
            queue.append(Pending(target: target, waiters: []))
        }
        pump()
    }

    /// 把一首新歌/当前播放曲交给后台队列，返回时该曲已处理完（插队到队首）。
    public func prefetch(_ target: GenrePrefetchTarget) async {
        guard !stoppedForRateLimit else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let key = target.trackID.key
            if runningID == key {
                runningWaiters.append(continuation)
                return
            }
            if let index = queue.firstIndex(where: { $0.target.trackID.key == key }) {
                queue[index].waiters.append(continuation)
                let job = queue.remove(at: index)
                queue.insert(job, at: 0)
            } else {
                queuedIDs.insert(key)
                queue.insert(Pending(target: target, waiters: [continuation]), at: 0)
            }
            pump()
        }
    }

    /// 仅诊断/测试用：是否已因 403/429 停掉本次运行的全部后台查询。
    public func isStoppedForRateLimit() -> Bool { stoppedForRateLimit }
    /// 仅诊断/测试用：排队中（不含正在处理）的曲目数。
    public func pendingCount() -> Int { queue.count }

    private func pump() {
        guard !pumping, !stoppedForRateLimit, !queue.isEmpty else { return }
        pumping = true
        Task { [weak self] in
            await self?.drain()
        }
    }

    private func drain() async {
        while !queue.isEmpty, !stoppedForRateLimit, !Task.isCancelled {
            let job = queue.removeFirst()
            let key = job.target.trackID.key
            queuedIDs.remove(key)
            runningID = key
            runningWaiters = job.waiters
            await waitForPlaybackIdle()
            let outcome = await store.enrichIfNeeded(for: job.target.trackID, seed: job.target.seed)
            completed += 1
            finishRunning()
            if outcome.rateLimited {
                stoppedForRateLimit = true
                diagnostics?.record("genre.prefetch:rate-limited:stopped:done=\(completed)",
                                    level: .warning)
                let remaining = queue
                queue.removeAll()
                queuedIDs.removeAll()
                for item in remaining {
                    for waiter in item.waiters { waiter.resume() }
                }
                break
            }
            if completed % GenrePolicies.prefetchLogEvery == 0 {
                diagnostics?.record("genre.prefetch:progress:done=\(completed)", level: .info)
            }
            if outcome.didLookup {
                do {
                    try await ContinuousClock().sleep(for: GenrePolicies.prefetchSongPause)
                } catch {
                    break
                }
            }
        }
        runningID = nil
        pumping = false
        if !queue.isEmpty, !stoppedForRateLimit, !Task.isCancelled {
            pump()
        }
    }

    private func finishRunning() {
        runningID = nil
        let waiters = runningWaiters
        runningWaiters = []
        for waiter in waiters { waiter.resume() }
    }
}
