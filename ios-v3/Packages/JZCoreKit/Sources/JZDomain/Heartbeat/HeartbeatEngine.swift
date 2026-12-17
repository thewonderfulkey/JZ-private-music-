import Foundation
import JZCore

/// 心动引擎（M7-S2 / FR-HB-001~008）：五路信号 → 画像/打分/理由/惩罚/MMR（纯逻辑在 JZCore）→
/// 候选池梯子 → shortlist 试流/预取 → `upcoming`；曲终 / 用户下一首 / 锁屏下一首经
/// `HeartbeatNextProviding` 接续（fast pop → 等规划 ≤ `fallbackWait` → 现场算 → 回退，T1/T2/T11）。
///
/// 边界（G25）：不构队列（只经 `PlaybackControlling.send(.heartbeatAdvance/.command(.next))`）、
/// 不直接取流/落盘/升档（候选只经 `HeartbeatStreamResolving`；状态只经 `HeartbeatSignalStoring`）、
/// 不读设置存储（只经 `HeartbeatSettingsReading`）、不读收藏/下载/搜索（只经 `HeartbeatSignalReading`）。
///
/// 诊断（只写，不参与判断，G10）：`heartbeat.pick:channel=…,reason=…,score=…,track=…`、
/// `heartbeat.plan:start|done|empty`、`heartbeat.prefetch:ok|failed`、
/// `heartbeat.fallback:list|end|replay|none`、`heartbeat.dislike:track=…`、
/// `heartbeat.restore:count=…`、`heartbeat.coldstart:on|off`、`heartbeat.mode:on|off`。
public actor HeartbeatEngine: HeartbeatServing, HeartbeatAdmin, HeartbeatNextProviding {
    // MARK: - 依赖（构造后不变）

    let signals: any HeartbeatSignalReading
    let hot: any HeartbeatHotChartReading
    let search: any SearchServing
    let streams: any HeartbeatStreamResolving
    let settings: any HeartbeatSettingsReading
    let store: any HeartbeatSignalStoring
    let playback: any PlaybackControlling
    let diagnostics: (any DiagnosticsPort)?
    let clock: @Sendable () -> Date
    let timing: HeartbeatTiming

    // MARK: - 运行态（actor 串行；拆分扩展文件共享 internal 访问）

    var started = false
    var isActive = false
    var currentTrack: DisplayedTrack?
    var seed: DisplayedTrack?
    var currentPick: HeartbeatPick?
    var upcoming: [HeartbeatPick] = []
    var notice: String?
    var isPlanning = false
    /// 回退到列表下一项后置位：下一次曲目变化不 adoptSeed（T1/T11）。
    var fallbackPending = false
    var plannedCount = 0

    var sessionPlayedOrder: [TrackID] = []
    var sessionPlayed: Set<TrackID> = []
    var recentTracks: [DisplayedTrack] = []
    var recentArtists: [String] = []

    var dislikedSongSet: Set<TrackID> = []
    var dislikedArtistSet: Set<String> = []
    var dislikesLoaded = false

    var planGeneration: UInt64 = 0
    var planTask: Task<Void, Never>?
    var planningGeneration: UInt64?
    var playbackTask: Task<Void, Never>?
    var planWaiters: [UUID: (generation: UInt64, continuation: AsyncStream<Void>.Continuation)] = [:]

    var inFlightNextTask: Task<DisplayedTrack?, Never>?
    var inFlightNextID: UUID?

    var failedNotified = false
    var pausedAtTail = false

    var continuations: [UUID: AsyncStream<HeartbeatSnapshot>.Continuation] = [:]
    var lastPublishedSnapshot: HeartbeatSnapshot = .idle

    public init(signals: any HeartbeatSignalReading,
                hot: any HeartbeatHotChartReading,
                search: any SearchServing,
                streams: any HeartbeatStreamResolving,
                settings: any HeartbeatSettingsReading,
                store: any HeartbeatSignalStoring,
                playback: any PlaybackControlling,
                diagnostics: (any DiagnosticsPort)? = nil,
                clock: @escaping @Sendable () -> Date = Date.init,
                timing: HeartbeatTiming = .standard) {
        self.signals = signals
        self.hot = hot
        self.search = search
        self.streams = streams
        self.settings = settings
        self.store = store
        self.playback = playback
        self.diagnostics = diagnostics
        self.clock = clock
        self.timing = timing
    }

    deinit {
        playbackTask?.cancel()
        planTask?.cancel()
        inFlightNextTask?.cancel()
    }

    // MARK: - 生命周期

    /// 启动（幂等）：载入不感兴趣集合 → 处理初始播放快照（若已是心动模式则激活）→ 订阅播放更新。
    /// 不自己接线 `setHeartbeatNext`（App 组合根按 `playback.setHeartbeatNext(heartbeat)` → `recorder.start()`
    /// → `heartbeat.start()` 顺序调用）。
    public func start() async {
        guard !started else { return }
        started = true
        await ensureDislikesLoaded()
        let initial = await playback.snapshot()
        await handlePlaybackState(initial)
        let stream = await playback.updates()
        playbackTask = Task { [weak self] in
            for await state in stream {
                guard let self else { return }
                await self.handlePlaybackState(state)
            }
        }
    }

    /// 停止订阅 + 退出心动（测试清理用；App 单例由容器持有至进程结束）。
    func stop() async {
        started = false
        playbackTask?.cancel()
        playbackTask = nil
        inFlightNextTask?.cancel()
        inFlightNextTask = nil
        inFlightNextID = nil
        deactivate()
    }

    // MARK: - HeartbeatServing（只读投影 + 命令）

    public func snapshot() async -> HeartbeatSnapshot { currentSnapshot }

    /// 订阅：先发当前快照，之后每次变化再发一次；终止时摘掉 continuation。
    public func updates() async -> AsyncStream<HeartbeatSnapshot> {
        let current = currentSnapshot
        return AsyncStream { continuation in
            let id = UUID()
            continuations[id] = continuation
            continuation.yield(current)
            continuation.onTermination = { [weak self] _ in
                Task { await self?.removeContinuation(id) }
            }
        }
    }

    /// 当前曲不感兴趣：记录（歌曲硬排除 + 主歌手 ×0.15）后经播放引擎「下一首」接续。
    public func dislikeCurrent() async {
        await ensureDislikesLoaded()
        let state = await playback.snapshot()
        guard let current = state.currentItem else { return }
        await recordDislike(current)
        await playback.send(.command(.next))
    }

    /// 即将播放行不感兴趣：移出 upcoming + 记录 + 补位规划；不打断当前曲。
    public func dislikeUpcoming(_ id: TrackID) async {
        await ensureDislikesLoaded()
        guard let pick = upcoming.first(where: { $0.track.id == id }) else { return }
        await recordDislike(pick.track)
        if isActive { schedulePlan(delay: timing.planDelay) }
    }

    /// 即将播放行「播放」：移出 upcoming，置为当前推荐，经 `heartbeatAdvance` 追加并起播（T11）。
    public func playNowUpcoming(_ id: TrackID) async {
        await ensureDislikesLoaded()
        guard let index = upcoming.firstIndex(where: { $0.track.id == id }) else { return }
        let pick = upcoming.remove(at: index)
        currentPick = pick
        notice = nil
        fallbackPending = false
        publishIfChanged()
        await playback.send(.heartbeatAdvance(pick.track))
    }

    // MARK: - HeartbeatAdmin

    public func dislikedCount() async -> Int {
        await ensureDislikesLoaded()
        return dislikedSongSet.count
    }

    /// 一键恢复：清空不感兴趣歌曲与歌手（持久化 + 本地 + 重规划）。
    public func restoreNotInterested() async {
        await ensureDislikesLoaded()
        let restored = dislikedSongSet.count
        await store.restoreDislikes()
        dislikedSongSet.removeAll()
        dislikedArtistSet.removeAll()
        diagnostics?.record("heartbeat.restore:count=\(restored)", level: .info)
        publishIfChanged()
        if isActive { schedulePlan(delay: timing.planDelay) }
    }

    // MARK: - HeartbeatNextProviding

    /// 曲终 / 用户下一首 / 锁屏下一首统一入口。
    ///
    /// 快速连点保护：**先做 fast pop**（与当前状态一致且已有预取时各 pop 一条，两次 next 拿两首不同曲），
    /// 只有 upcoming 为空/需对齐迟到更新时才进入慢路径；慢路径同一时刻只跑一份 in-flight 任务，
    /// 后到的调用复用同一结果（T11 重入保护）。
    public func nextTrackForPlayback(reason: HeartbeatNextReason) async -> DisplayedTrack? {
        let entryState = await playback.snapshot()
        if entryState.mode == .heartbeat, isActive,
           entryState.currentItem?.id == currentTrack?.id,
           let pick = popUpcoming() {
            return pick.track
        }
        if let task = inFlightNextTask {
            return await task.value
        }
        let id = UUID()
        let task = Task<DisplayedTrack?, Never> { [weak self] in
            guard let self else { return nil }
            return await self.resolveNextTrack(reason: reason, entryState: entryState)
        }
        inFlightNextID = id
        inFlightNextTask = task
        let track = await task.value
        if inFlightNextID == id {
            inFlightNextID = nil
            inFlightNextTask = nil
        }
        return track
    }

    // MARK: - 快照发布 / 不感兴趣（内部）

    var currentSnapshot: HeartbeatSnapshot {
        HeartbeatSnapshot(isActive: isActive, currentPick: currentPick, upcoming: upcoming,
                          notice: notice, isPlanning: isPlanning,
                          dislikedCount: dislikedSongSet.count)
    }

    func publishIfChanged() {
        let snapshot = currentSnapshot
        guard snapshot != lastPublishedSnapshot else { return }
        lastPublishedSnapshot = snapshot
        for continuation in continuations.values {
            continuation.yield(snapshot)
        }
    }

    func removeContinuation(_ id: UUID) {
        continuations[id] = nil
    }

    /// 测试观测点：当前存活订阅数（验证终止后清理）。
    var subscriberCount: Int { continuations.count }

    func ensureDislikesLoaded() async {
        guard !dislikesLoaded else { return }
        let songs = await store.dislikedSongs()
        let artists = await store.dislikedArtists()
        guard !dislikesLoaded else { return }
        dislikedSongSet = songs
        dislikedArtistSet = artists
        dislikesLoaded = true
    }

    /// 记录不感兴趣：写唯一存储（`Data/HeartbeatState.json`）+ 本地集合 + 从 upcoming 摘掉该曲。
    func recordDislike(_ track: DisplayedTrack) async {
        let singer = HeartbeatProfileRules.primarySinger(track)
        await store.dislike(track: track.id, artist: singer.isEmpty ? nil : singer)
        dislikedSongSet.insert(track.id)
        if !singer.isEmpty { dislikedArtistSet.insert(singer) }
        upcoming.removeAll { $0.track.id == track.id }
        diagnostics?.record("heartbeat.dislike:track=\(track.id.key)", level: .info)
        publishIfChanged()
    }
}
