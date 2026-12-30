import Foundation
import JZCore

/// 助眠引擎（M7-S3 / FR-SLEEP-001~008）：多层混音 + 定时/30s 淡出 + 搭配组合 + 下载/提示 + 锁屏投影。
///
/// 边界（G26/G27）：
/// - 不 sleep、不 Timer、不碰 AVFoundation/FileManager/URLSession/UserDefaults；时间只从注入的 `clock` 读，
///   定时与节拍只经注入的 `scheduler`（见 `SleepEngine+Timer.swift`、`SleepEngine+Mix.swift`）。
/// - 不直接调 audio session、不自造 owner：起播/让位/停声只经 `AudioOwnerArbitrating` 与 sleep scoped `NowPlayingPort`。
/// - 混音数学只经 `SleepMixRule`/`FadePlanner`/`SleepTimerRules`（JZCore）；本类型只做事件与状态机。
///
/// 状态语义（`SleepEngineTests` 逐条钉住）：
/// - `layers` 只含用户已打开的层（准备中/播放中，按目录顺序）；关层后立即从快照消失，包络收尾在引擎内部
///   （`envelopes`/`liveIDs`/`soundingIDs` 不暴露）。
/// - `levels` 是 84 条音量的唯一真值（默认 0.7）；未开层也可先调；重置时全部回 0.7。
/// - 定时与 phase 正交：`timer == .fading` 可在 `.playing` 或 `.paused` 下按绝对时间走完，结束恒进 `.retainedAfterTimer`。
///   `timer` 到点先 30s 线性淡出再停；暂停时到点（尚未进入淡出）只清定时、不置 retained；淡出中暂停按绝对时间走完并 retained。
/// - `yieldToMusic()`（owner 被音乐/识曲抢走）：停声、取消定时/淡出、保留层与音量，不 release、不自动恢复。
/// - 诊断只写不参与判断（G10）。引擎记录 `sleep.start/toggle/prepare/timer/fade/stop/yield/reconcile/preset/notice`；
///   资产类 `sleep.asset:*` 由资产存储实现自行记录（避免真/假两条路径各写一份）。
public actor SleepEngine: SleepServing {
    // MARK: - 依赖（构造后不变）

    let mixer: any SleepMixerPort
    let assets: any SleepAssetStoring
    let presets: any SleepPresetStoring
    let scheduler: any SleepScheduling
    let arbiter: any AudioOwnerArbitrating
    let nowPlaying: any NowPlayingPort
    let diagnostics: any DiagnosticsPort
    let clock: @Sendable () -> Date
    /// T80：钢琴层依赖（可空=未装配；demo/旧测试可不传）。钢琴不占静态 84 条目录。
    let pianoCatalog: (any SleepPianoCatalogProviding)?
    let pianoStreams: (any StreamServing)?
    let pianoPlayer: (any SleepPianoPlayerPort)?

    // MARK: - 目录派生（构造时一次）

    let soundsByID: [SleepSoundID: SleepSound]
    let soundNames: [SleepSoundID: String]
    let builtInPresets: [SleepPreset]
    /// 84 条音量的唯一真值（初值 `SleepPolicies.defaultLayerVolume`）。
    var levels: [SleepSoundID: Float]

    // MARK: - 运行态（actor 串行；拆分扩展共享 internal 访问）

    var started = false
    var customPresets: [SleepPreset] = []

    /// 用户已打开的层（有序：点开顺序 / 套组合的 mix 顺序；快照投影时按目录顺序排）。
    var activeIDs: [SleepSoundID] = []
    /// 正在取流/装载的层（⊆ activeIDs）。
    var preparingIDs: Set<SleepSoundID> = []
    /// 已装载进 mixer 的层（active 播放中 + 正在做关闭包络的层）。
    var liveIDs: Set<SleepSoundID> = []
    /// 层包络 0…1（仅 live 层；目标：active→1、关闭→0；`playbackHeld` 时冻结）。
    var envelopes: [SleepSoundID: Float] = [:]
    /// mixer.play 成功、当前有声音的层（暂停/让位/定时停/重置时清空）。
    var soundingIDs: Set<SleepSoundID> = []
    /// 已下发给 mixer 的最终音量（只在变化时再下发）。
    var appliedVolumes: [SleepSoundID: Float] = [:]
    /// 每次装载/取消递增；用于丢弃迟到的准备完成（actor 重入保护）。
    var prepareTokens: [SleepSoundID: UInt64] = [:]
    /// 全局主音量（30s 淡出）：1 正常，1→0 淡出。
    var master: Float = 1
    var phase: SleepPhase = .idle
    var timer: SleepTimerState = .none
    var notice: SleepNotice?
    var assetsStatus: SleepAssetStatus = .empty
    /// 播放被挂起（让位 / 定时停 retained）：包络冻结在 0，直到用户再次开始/恢复。
    var playbackHeld = false
    /// 因系统中断而暂停（只有这种情况在 `interruptionEnded(shouldResume:)` 时自动恢复）。
    var pausedByInterruption = false

    // MARK: T80 钢琴层运行态（独立于 84 条静态环境音目录）

    /// 用户已打开钢琴层（准备中/播放中/暂停/定时保留/让位保留）。
    var pianoActive = false
    var pianoPreparing = false
    /// 播放器里已装载当前曲（播放/暂停；定时停/让位/失败后为 false，列表循环播完自动续下一首）。
    var pianoLive = false
    /// 当前确实在出声（暂停/定时停/让位/淡出中不算）。
    var pianoSounding = false
    var pianoEnvelope: Float = 0
    var pianoLevel: Float = SleepPolicies.defaultLayerVolume
    var pianoAppliedVolume: Float?
    var pianoMode: SleepPianoMode = .sequential
    var pianoQueue: SleepPianoQueue?
    var pianoCurrent: Track?
    var pianoCatalogSnapshot: SleepPianoSnapshot = .empty
    /// 每次开关/重置/让位递增；丢弃迟到的取流/播放结果。
    var pianoToken: UInt64 = 0
    var pianoEventTask: Task<Void, Never>?
    /// 已发起的下一首预取（同一首不重复 resolve；仅当前+下一首会进 StreamEngine）。
    var pianoPrefetching: TrackID?
    /// 预取到的下一首音频（自动前进时直接复用，不再重复 resolve；暂停保留/定时停/让位会清掉）。
    var pianoPrefetchedAudio: ResolvedAudio?
    var pianoPrefetchedTrackID: TrackID?

    /// 当前活动层数（钢琴打开时计入等响度 trim，与白噪音共用一套混音数学）。
    var activeLayerCount: Int { activeIDs.count + (pianoActive ? 1 : 0) }
    var hasAnyActive: Bool { !activeIDs.isEmpty || pianoActive }
    var hasAnyLive: Bool { !liveIDs.isEmpty || pianoLive }
    var hasAnySounding: Bool { !soundingIDs.isEmpty || pianoSounding }
    var hasAnyPreparing: Bool { !preparingIDs.isEmpty || pianoPreparing }

    var timerTask: SleepScheduledTask?
    var tickerTask: SleepScheduledTask?
    var mixerEventsTask: Task<Void, Never>?
    var assetChangesTask: Task<Void, Never>?
    var commandTask: Task<Void, Never>?
    /// 预热任务（进页/切分类）：只经 assets.prefetch 写 cache；取消后丢弃迟到结果；不占 owner/phase。
    var prefetchTask: Task<Void, Never>?
    var prefetchGeneration: UInt64 = 0

    var continuations: [UUID: AsyncStream<SleepSnapshot>.Continuation] = [:]
    var lastPublishedSnapshot: SleepSnapshot?

    // MARK: - 初始化

    public init(mixer: any SleepMixerPort,
                assets: any SleepAssetStoring,
                presets: any SleepPresetStoring,
                scheduler: any SleepScheduling,
                arbiter: any AudioOwnerArbitrating,
                nowPlaying: any NowPlayingPort,
                diagnostics: any DiagnosticsPort,
                clock: @escaping @Sendable () -> Date = Date.init,
                pianoCatalog: (any SleepPianoCatalogProviding)? = nil,
                pianoStreams: (any StreamServing)? = nil,
                pianoPlayer: (any SleepPianoPlayerPort)? = nil) {
        self.mixer = mixer
        self.assets = assets
        self.presets = presets
        self.scheduler = scheduler
        self.arbiter = arbiter
        self.nowPlaying = nowPlaying
        self.diagnostics = diagnostics
        self.clock = clock
        self.pianoCatalog = pianoCatalog
        self.pianoStreams = pianoStreams
        self.pianoPlayer = pianoPlayer
        let ordered = SleepCatalog.all
        self.soundsByID = Dictionary(uniqueKeysWithValues: ordered.map { ($0.id, $0) })
        self.soundNames = Dictionary(uniqueKeysWithValues: ordered.map { ($0.id, $0.name) })
        self.builtInPresets = SleepCatalog.builtInPresets
        self.levels = Dictionary(uniqueKeysWithValues: ordered.map { ($0.id, SleepPolicies.defaultLayerVolume) })
    }

    deinit {
        timerTask?.cancel()
        tickerTask?.cancel()
        mixerEventsTask?.cancel()
        assetChangesTask?.cancel()
        commandTask?.cancel()
        prefetchTask?.cancel()
        pianoEventTask?.cancel()
    }

    // MARK: - 生命周期

    /// 懒启动（幂等）：读自定义组合 + 刷新资产 + 订阅资产变更/混音事件/锁屏命令。
    /// 不 acquire、不联网、不碰 session、不写 NowPlaying。
    public func start() async {
        guard !started else { return }
        started = true
        let loaded = await presets.load()
        customPresets = SleepPresetRules.customOnly(loaded)

        // 资产状态单一来源：启动先 refresh 取初始快照，随后只由 `assets.changes()` 推送（按提交顺序，不会被旧值回写）。
        let refreshed = await assets.refresh()
        assetsStatus = refreshed
        let assetStream = await assets.changes()
        assetChangesTask = Task { [weak self] in
            for await status in assetStream {
                await self?.applyAssetStatus(status)
            }
        }

        let mixerStream = await mixer.events()
        mixerEventsTask = Task { [weak self] in
            for await event in mixerStream {
                await self?.handleMixerEvent(event)
            }
        }
        let commandStream = await nowPlaying.commands()
        commandTask = Task { [weak self] in
            for await command in commandStream {
                await self?.handleNowPlayingCommand(command)
            }
        }
        // T80：读本地钢琴歌单快照（不联网）；订阅钢琴播放器事件（播完→下一首 / 失败）。
        if let pianoCatalog {
            pianoCatalogSnapshot = await pianoCatalog.load()
        }
        if let pianoPlayer {
            let pianoEvents = await pianoPlayer.events()
            pianoEventTask = Task { [weak self] in
                for await event in pianoEvents {
                    await self?.handlePianoEvent(event)
                }
            }
        }
        note("sleep.start:presets=\(customPresets.count),downloaded=\(assetsStatus.downloaded.count)")
        if pianoCatalog != nil {
            note("sleep.piano:catalog-loaded:count=\(pianoCatalogSnapshot.tracks.count)")
        }
        publishSnapshot()
    }

    // MARK: - SleepServing（只读投影）

    public func snapshot() async -> SleepSnapshot { currentSnapshot }

    /// 订阅快照：先发当前值，之后每次变化再发；终止时摘掉 continuation。
    public func updates() async -> AsyncStream<SleepSnapshot> {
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

    // MARK: - 快照 / 发布

    var currentSnapshot: SleepSnapshot {
        SleepSnapshot(categories: SleepCatalog.categories,
                      sounds: SleepCatalog.all,
                      builtInPresets: builtInPresets,
                      customPresets: customPresets,
                      layers: currentLayers,
                      levels: levels,
                      phase: phase,
                      timer: timer,
                      assets: assetsStatus,
                      notice: notice,
                      piano: pianoState)
    }

    /// 只含用户已打开的层（准备中/播放中；按目录顺序）；关闭层立即消失，包络收尾在引擎内部。
    var currentLayers: [SleepLayerState] {
        SleepCatalog.all.compactMap { sound in
            guard activeIDs.contains(sound.id) else { return nil }
            let layerPhase: SleepLayerPhase = preparingIDs.contains(sound.id) ? .preparing : .playing
            return SleepLayerState(id: sound.id,
                                   level: levels[sound.id] ?? SleepPolicies.defaultLayerVolume,
                                   phase: layerPhase)
        }
    }

    func publishSnapshot() {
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

    // MARK: - 诊断 / 提示

    func note(_ message: String, level: DiagnosticLevel = .info) {
        diagnostics.record(message, level: level)
    }

    /// 计时诊断毫秒差（只进诊断 payload；时钟由注入 `clock` 提供，测试可注入固定时钟）。
    func elapsedMilliseconds(from start: Date, to end: Date) -> Int {
        Int((end.timeIntervalSince(start) * SleepPolicies.millisecondsPerSecond).rounded())
    }

    func elapsedMilliseconds(since start: Date) -> Int {
        elapsedMilliseconds(from: start, to: clock())
    }

    /// 设置提示并记录 `sleep.notice:<kind>`；再由调用方发布快照。
    func setNotice(kind: SleepNoticeKind, message: String) {
        notice = SleepNotice(kind: kind, message: message)
        note("sleep.notice:\(kind.rawValue)", level: .warning)
    }

    func clearNoticeIfKind(_ kinds: Set<SleepNoticeKind>) {
        guard let current = notice, kinds.contains(current.kind) else { return }
        notice = nil
    }

    /// 播放/准备成功后可清掉播放类提示（离线/取不到/启动失败）。
    func clearPlaybackNoticeOnSuccess() {
        clearNoticeIfKind([.offline, .sourceUnavailable, .audioUnavailable])
    }

    /// 下载成功后可清掉下载类提示。
    func clearDownloadNoticeOnSuccess() {
        clearNoticeIfKind([.downloadFailed, .downloadPartial])
    }

    // MARK: - 混音数学（唯一入口在 SleepMixRule）

    func effectiveVolume(for id: SleepSoundID) -> Float {
        SleepMixRule.effectiveVolume(level: levels[id] ?? SleepPolicies.defaultLayerVolume,
                                     envelope: envelopes[id] ?? 0,
                                     master: master,
                                     activeCount: activeLayerCount)
    }

    /// 把 live 层当前生效音量下发给 mixer / 钢琴播放器（只在变化时下发；按目录顺序稳定）。
    func applyVolumes() async {
        for sound in SleepCatalog.all where liveIDs.contains(sound.id) {
            let volume = effectiveVolume(for: sound.id)
            if appliedVolumes[sound.id] != volume {
                appliedVolumes[sound.id] = volume
                await mixer.setVolume(sound.id, volume: volume)
            }
        }
        if pianoLive, let pianoPlayer {
            let volume = effectivePianoVolume()
            if pianoAppliedVolume != volume {
                pianoAppliedVolume = volume
                await pianoPlayer.setVolume(volume)
            }
        }
    }

    // MARK: - 锁屏投影：一段标题/层名/整夜循环或定时中；暂停也写（isPlaying=false）

    var nowPlayingArtist: String {
        var names = activeIDs.compactMap { soundsByID[$0]?.name }
        if pianoActive { names.append(SleepCopy.pianoName) }
        return names.isEmpty ? SleepCopy.nowPlayingEmpty : SleepCopy.mixBarSummary(names)
    }

    var nowPlayingAlbum: String {
        (timer.isScheduled || timer.isFading) ? SleepCopy.nowPlayingTimed : SleepCopy.nowPlayingLoop
    }

    /// 有层（准备/播放/暂停）且未挂起时写「助眠模式」；无层、定时停 retained、让位后清空。
    func publishNowPlaying() async {
        let wantsLockScreen = hasAnyActive && !playbackHeld && phase != .idle && phase != .retainedAfterTimer
        guard wantsLockScreen else {
            await nowPlaying.clear()
            return
        }
        let item = NowPlayingItem(title: SleepCopy.nowPlayingTitle,
                                  artist: nowPlayingArtist,
                                  album: nowPlayingAlbum,
                                  duration: 0,
                                  position: 0,
                                  isPlaying: phase == .playing,
                                  artworkURL: nil)
        await nowPlaying.update(item)
    }

    /// 同时刷新锁屏与快照（状态变化后的统一出口）。
    func commit() async {
        await publishNowPlaying()
        publishSnapshot()
    }

    // MARK: - 资产变更 / 锁屏命令 / 混音事件

    func applyAssetStatus(_ status: SleepAssetStatus) {
        guard status != assetsStatus else { return }
        assetsStatus = status
        publishSnapshot()
    }

    /// sleep scoped 的锁屏命令（已过滤为 play/pause/toggle）：暂停/恢复/切换；next/prev/seek 忽略。
    func handleNowPlayingCommand(_ command: NowPlayingCommand) async {
        switch command {
        // T80：锁屏仅 play/pause/toggle；钢琴层随 SleepEngine 相位一起暂停/恢复，不新增远程 next。
        case .play:
            await play()
        case .pause:
            await pause()
        case .toggle:
            if phase == .playing {
                await pause()
            } else {
                await play()
            }
        case .next, .previous, .seek:
            break
        }
    }

    /// 混音事件：中断→暂停（仅中断导致的暂停才在 shouldResume 时自动恢复）；拔耳机→暂停（不自动恢复）。
    func handleMixerEvent(_ event: SleepMixerEvent) async {
        switch event {
        case .interruptionBegan:
            guard phase == .playing else { return }
            pausedByInterruption = true
            await pauseInternal()
        case .interruptionEnded(let shouldResume):
            let wasPausedByInterruption = pausedByInterruption
            pausedByInterruption = false
            guard wasPausedByInterruption, shouldResume, phase == .paused else { return }
            // 不抢音乐 owner：只有 sleep 仍持 owner（或无人持有）时才自动恢复。
            let owner = await arbiter.currentOwner()
            guard owner == nil || owner == .sleep else { return }
            await resumePlayback()
        case .routeLost:
            guard phase == .playing else { return }
            await pauseInternal()
        }
    }
}
