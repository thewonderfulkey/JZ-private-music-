import Foundation

/// 队列来源（只用于诊断与"播完放热门"这类分支，不参与队列构造）。
public enum QueueOrigin: String, Codable, Sendable, CaseIterable, Equatable {
    case search
    case chart
    case playlist
    case artist
    case album
    case favorites
    case recent
    case downloads
    case myPlaylists
    case discover
    case recognize
    case heartbeat
    case restore
    case unknown
}

/// 播放队列：永远是"当前可见的那一列"。
/// 构造被锁在本文件（D4）：外面拿不到 `PlayQueue`，只能经 `QueueFactory`。
public struct PlayQueue: Equatable, Sendable {
    public let items: [DisplayedTrack]
    public let origin: QueueOrigin

    fileprivate init(items: [DisplayedTrack], origin: QueueOrigin) {
        self.items = items
        self.origin = origin
    }

    public var count: Int { items.count }
    public var isEmpty: Bool { items.isEmpty }
    public var first: DisplayedTrack? { items.first }

    public subscript(index: Int) -> DisplayedTrack? {
        guard index >= 0, index < items.count else { return nil }
        return items[index]
    }

    public var trackIDs: [TrackID] { items.map(\.id) }

    public func index(of id: TrackID) -> Int? {
        items.firstIndex { $0.id == id }
    }
}

/// 队列唯一工厂（D4）：`tapped` 不在 `visible` 里就返回 nil，绝不退回单曲。
public enum QueueFactory {
    public static func make(visible: [DisplayedTrack], tapped: TrackID,
                            origin: QueueOrigin) -> PlayQueue? {
        guard !visible.isEmpty, visible.contains(where: { $0.id == tapped }) else { return nil }
        return PlayQueue(items: visible, origin: origin)
    }

    public static func all(_ visible: [DisplayedTrack], origin: QueueOrigin) -> PlayQueue? {
        guard !visible.isEmpty else { return nil }
        return PlayQueue(items: visible, origin: origin)
    }

    /// 随机起播：整列打乱但一首不丢（FR-PLAY-004）。
    public static func shuffled(_ visible: [DisplayedTrack], origin: QueueOrigin,
                                seed: UInt64) -> PlayQueue? {
        guard !visible.isEmpty else { return nil }
        return PlayQueue(items: PlaybackShuffle.shuffled(visible, seed: seed), origin: origin)
    }

    /// 心动/识曲这类"追加式"队列：只追加，不改已有顺序（FR-REC-011 / FR-HB）。
    public static func appended(_ queue: PlayQueue, with items: [DisplayedTrack]) -> PlayQueue {
        var merged = queue.items
        var seen = Set(merged.map(\.id))
        for item in items where seen.insert(item.id).inserted {
            merged.append(item)
        }
        return PlayQueue(items: merged, origin: queue.origin)
    }
}

/// Feature 层唯一能碰到的起播入口（D4）。
public protocol QueueStarting: Sendable {
    @discardableResult
    func play(from visible: [DisplayedTrack], tapped: TrackID, origin: QueueOrigin) async -> Bool
    /// 显式「播放」动作（识曲结果卡 / 灵动岛结果，T117）：同 `play` 口径建队列；当前曲就是这一首
    /// 且处于暂停时必须恢复播放（列表点行仍走 `play`——T32 只换队列不重载）。
    @discardableResult
    func playAndStart(from visible: [DisplayedTrack], tapped: TrackID,
                      origin: QueueOrigin) async -> Bool
    func playAll(_ visible: [DisplayedTrack], origin: QueueOrigin) async
    func shuffleAll(_ visible: [DisplayedTrack], origin: QueueOrigin) async
}

/// 播放阶段。
public enum PlaybackPhase: Equatable, Sendable {
    case idle
    case resolving
    case loading
    case playing
    case paused
    case failed(AppFailure)

    public var isActive: Bool {
        switch self {
        case .resolving, .loading, .playing: return true
        case .idle, .paused, .failed: return false
        }
    }
}

/// 四模式，固定顺序（FR-PLAY-002）。
public enum PlaybackMode: String, Codable, Sendable, CaseIterable, Equatable {
    case repeatOne
    case repeatAll
    case shuffle
    case heartbeat

    public var cycled: PlaybackMode {
        let all = PlaybackMode.allCases
        let index = all.firstIndex(of: self) ?? 0
        return all[(index + 1) % all.count]
    }

    public var displayName: String {
        switch self {
        case .repeatOne: return "单曲循环"
        case .repeatAll: return "列表循环"
        case .shuffle: return "随机播放"
        case .heartbeat: return "心动模式"
        }
    }

    public var symbolName: String {
        switch self {
        case .repeatOne: return "repeat.1"
        case .repeatAll: return "repeat"
        case .shuffle: return "shuffle"
        case .heartbeat: return "sparkles"
        }
    }
}

/// 这次起播是谁要的（决定失败时跳不跳，FR-PLAY-006）。
public enum UserIntentKind: String, Codable, Sendable, Equatable {
    case userTap
    case autoNext
    case restore
    case heartbeat

    public var isUserInitiated: Bool { self == .userTap || self == .restore }
}

/// 音频路由（拔耳机/断蓝牙要暂停并落盘，FR-PLAY-010）。
public enum AudioRoute: String, Codable, Sendable, Equatable {
    case builtInSpeaker
    case headphones
    case bluetooth
    case carAudio
    case usbAudio
    case airplay
    case unknown

    /// 只有车机/蓝牙音频才算「车里」（FR-SYS-005）。
    public var isCarLike: Bool { self == .carAudio || self == .bluetooth }
}

/// 预取状态（FR-PLAY-007）。
public struct PrefetchState: Equatable, Sendable {
    public enum Phase: String, Sendable, Equatable {
        case idle
        case resolving
        case ready
        case failed
    }

    public var index: Int?
    public var phase: Phase
    public var attempts: Int
    public var audio: ResolvedAudio?
    /// 随机一轮走完要重洗时记下的重洗种子；推进据此生成与预取计划一致的新一轮顺序。
    public var wrapSeed: UInt64?
    /// 计划 token（来自 `PlaybackState.prefetchPlanSeq`，单调递增）；迟到结果凭它丢弃。
    public var token: UInt64

    public init(index: Int? = nil, phase: Phase = .idle, attempts: Int = 0,
                audio: ResolvedAudio? = nil, wrapSeed: UInt64? = nil,
                token: UInt64 = 0) {
        self.index = index
        self.phase = phase
        self.attempts = attempts
        self.audio = audio
        self.wrapSeed = wrapSeed
        self.token = token
    }
}

/// 断点快照（FR-PLAY-012）。
public struct PlaybackSnapshot: Codable, Equatable, Sendable {
    public let items: [DisplayedTrack]
    public let origin: QueueOrigin
    public let index: Int
    public let position: TimeInterval
    public let duration: TimeInterval
    /// 仅留档的旧字段：播放模式唯一真值源是 `SettingsStore.playMode`，恢复时不读它。
    public let mode: PlaybackMode
    public let savedAt: Date
    public let completedNaturally: Bool

    public init(items: [DisplayedTrack], origin: QueueOrigin, index: Int,
                position: TimeInterval, duration: TimeInterval, mode: PlaybackMode,
                savedAt: Date, completedNaturally: Bool) {
        self.items = items
        self.origin = origin
        self.index = index
        self.position = position
        self.duration = duration
        self.mode = mode
        self.savedAt = savedAt
        self.completedNaturally = completedNaturally
    }
}

/// 播放状态（reducer 的唯一输入/输出）。
public struct PlaybackState: Equatable, Sendable {
    public var queue: PlayQueue?
    public var index: Int
    public var mode: PlaybackMode
    public var phase: PlaybackPhase
    public var position: TimeInterval
    public var duration: TimeInterval
    /// 在途 seek 的令牌（nil = 无）；延迟 tick 在令牌清掉前不得覆盖目标位置。
    public var pendingSeekToken: UInt64?
    /// 每次接受 seek（用户拖动或从头重播）递增；UI 据此感知 seek 已生效。
    public var seekRevision: UInt64
    public var resolved: ResolvedAudio?
    public var generation: UInt64
    public var startIntent: UserIntentKind
    public var blacklist: SourceBlacklist
    public var consecutiveNoSource: Int
    public var prefetch: PrefetchState
    /// 预取计划序号（单调递增）：每次新建计划或作废计划都递增，保证 token 永不复用。
    public var prefetchPlanSeq: UInt64
    /// 被来电/其它 App 打断而暂停；系统给"可以继续"信号时才知道要不要恢复。
    public var interrupted: Bool
    /// 随机模式的播放顺序（元素是 queue.items 的下标）。
    public var shuffleOrder: [Int]
    public var shuffleCursor: Int
    /// 本次播放因为自动跳歌而连续失败过（用于提示文案与上限）。
    public var lastFailure: AppFailure?

    public static func idle(mode: PlaybackMode = .repeatAll) -> PlaybackState {
        PlaybackState(queue: nil, index: -1, mode: mode, phase: .idle, position: 0,
                      duration: 0, resolved: nil, generation: 0, startIntent: .userTap,
                      blacklist: SourceBlacklist(), consecutiveNoSource: 0,
                      prefetch: PrefetchState(), interrupted: false, shuffleOrder: [],
                      shuffleCursor: -1, lastFailure: nil,
                      pendingSeekToken: nil, seekRevision: 0, prefetchPlanSeq: 0)
    }

    /// 作废旧预取计划（清状态并推进计划序号）；队列/模式/当前曲变化时调用。
    mutating func invalidatePrefetch() {
        prefetch = PrefetchState()
        prefetchPlanSeq &+= 1
    }

    /// 接受一次 seek：只记在途令牌与目标，不改已确认位置；位置等音频返回落点后才更新。
    @discardableResult
    mutating func beginSeek(to target: TimeInterval) -> PlaybackEffect {
        seekRevision &+= 1
        pendingSeekToken = seekRevision
        return .seek(position: target, generation: generation, token: seekRevision)
    }

    /// 结算一次 tick：seek 在途时一律忽略（旧位置 tick 不能冒充已落地），令牌只由音频返回清。
    mutating func applyTick(position: TimeInterval, duration: TimeInterval) -> Bool {
        guard pendingSeekToken == nil else { return false }
        self.position = max(0, position)
        if duration > 0 { self.duration = duration }
        return true
    }

    /// 音频确认落点：写入已确认位置并清在途令牌；越界值夹回时长内。
    mutating func settleSeek(position: TimeInterval) {
        let landed = max(0, position)
        let upper = duration > 0 ? duration : landed
        self.position = min(landed, upper)
        pendingSeekToken = nil
    }

    public var currentItem: DisplayedTrack? {
        guard let queue, index >= 0, index < queue.count else { return nil }
        return queue.items[index]
    }

    /// 再起播同一首时能否只换队列不重载（旧版 shouldReuseCurrentSong 口径，T32）：
    /// 目标就是当前曲、已解析/已加载、处于播放或暂停且无失败。
    public func canAdoptQueue(for tapped: TrackID) -> Bool {
        currentItem?.id == tapped && resolved != nil && lastFailure == nil
            && (phase == .playing || phase == .paused)
    }

    public var currentTrackID: TrackID? {
        currentItem?.id
    }

    public init(queue: PlayQueue?, index: Int, mode: PlaybackMode, phase: PlaybackPhase,
                position: TimeInterval, duration: TimeInterval, resolved: ResolvedAudio?,
                generation: UInt64, startIntent: UserIntentKind, blacklist: SourceBlacklist,
                consecutiveNoSource: Int, prefetch: PrefetchState, interrupted: Bool,
                shuffleOrder: [Int], shuffleCursor: Int, lastFailure: AppFailure?,
                pendingSeekToken: UInt64? = nil, seekRevision: UInt64 = 0,
                prefetchPlanSeq: UInt64 = 0) {
        self.queue = queue
        self.index = index
        self.mode = mode
        self.phase = phase
        self.position = position
        self.duration = duration
        self.pendingSeekToken = pendingSeekToken
        self.seekRevision = seekRevision
        self.resolved = resolved
        self.generation = generation
        self.startIntent = startIntent
        self.blacklist = blacklist
        self.consecutiveNoSource = consecutiveNoSource
        self.prefetch = prefetch
        self.prefetchPlanSeq = prefetchPlanSeq
        self.interrupted = interrupted
        self.shuffleOrder = shuffleOrder
        self.shuffleCursor = shuffleCursor
        self.lastFailure = lastFailure
    }
}

/// 播放命令（用户动作）。
public enum PlaybackCommand: Equatable, Sendable {
    case play
    case pause
    case toggle
    case next
    case previous
    case seek(TimeInterval)
    case setMode(PlaybackMode)
    case stop
}

/// 播放事件（用户命令 + 系统/异步回调，全部带 generation 的过期即丢）。
public enum PlaybackEvent: Equatable, Sendable {
    case startQueue(PlayQueue, index: Int, intent: UserIntentKind)
    /// 再点当前正在播/暂停且已加载的这一首：只把队列换成这次点中的整列，
    /// 当前音频/进度/已解析结果不动（旧版 shouldReuseCurrentSong + adoptQueue 口径，T32）。
    case adoptQueue(PlayQueue, index: Int)
    case userTappedRow(Int)
    case command(PlaybackCommand)
    case resolveSucceeded(UInt64, ResolvedAudio)
    case resolveFailed(UInt64, AppFailure)
    case itemReady(UInt64)
    case itemEnded(UInt64)
    case tick(UInt64, position: TimeInterval, duration: TimeInterval)
    /// seek 落地：令牌匹配时写入音频确认落点并清在途标记；迟到或旧代完成忽略。
    case seekSettled(generation: UInt64, token: UInt64, position: TimeInterval)
    case interruption(Bool)
    case audioRouteChanged(AudioRoute)
    case audioRouteLost
    case enterBackground
    case enterForeground
    /// 预取结果必须带计划 token（与 index 同时匹配当前计划才接受）。
    case prefetchReady(token: UInt64, index: Int, audio: ResolvedAudio)
    case prefetchFailed(token: UInt64, index: Int, failure: AppFailure)
    case restore(PlaybackSnapshot)
    /// 心动接续（M7-S2）：队尾追加（去重）并立即起播，旧前缀不变（FR-HB-007）。
    /// 到末尾不回绕仍由 `itemEnded` 的末尾分支负责，不改变 `PlaybackAdvance.nextIndex(.heartbeat)` 语义。
    case heartbeatAdvance(DisplayedTrack)
}

/// reducer 产出的副作用（由 PlaybackEngine / AudioPort 执行）。
public enum PlaybackEffect: Equatable, Sendable {
    case resolve(index: Int, deadline: Deadline)
    case cancelResolve
    case load(ResolvedAudio, position: TimeInterval, generation: UInt64)
    case play
    case pause
    /// 带本次 seek 的令牌与代次：完成事件据此对齐最新一次 seek。
    case seek(position: TimeInterval, generation: UInt64, token: UInt64)
    case prefetch(index: Int, token: UInt64, deadline: Deadline)
    case cancelPrefetch
    case persistSnapshot
    /// 只在用户主动停止时清空快照；刚启动、还没恢复队列时**不许**清（否则冷启动一次就丢断点）
    case clearSnapshot
    case updateNowPlaying
    case stopAudio
    case scheduleTick
    case report(AppFailure)
}
