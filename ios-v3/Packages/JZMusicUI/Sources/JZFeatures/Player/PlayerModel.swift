import Foundation
import Observation
import JZCore
import JZDomain

public enum LyricsPhase: Equatable, Sendable {
    case idle
    case loading
    case loaded
    case empty(LyricsEmptyReason)
    case failed(AppFailure)
}

public enum LyricFontChoice: String, CaseIterable, Equatable, Sendable {
    case system
    case large
    case extraLarge

    public var label: String {
        switch self {
        case .system: return "跟随系统"
        case .large: return "大"
        case .extraLarge: return "特大"
        }
    }

    public var cycled: LyricFontChoice {
        let all = LyricFontChoice.allCases
        let index = all.firstIndex(of: self) ?? 0
        return all[(index + 1) % all.count]
    }
}

@MainActor
@Observable
public final class PlayerModel {
    public private(set) var state: PlaybackState
    public private(set) var isPresented = false
    public private(set) var lyricsPhase: LyricsPhase = .idle
    public private(set) var lyricLines: [LyricLine] = []
    public private(set) var lyricsDocument: LyricsDocument?
    public private(set) var currentLyricIndex: Int?
    /// 拖动进度条时的预览位置；松手后保留到音频确认落点，期间进度条/时间/歌词都读这一份。
    public private(set) var scrubPreview: TimeInterval?
    public private(set) var isScrubbing = false
    /// 引擎接受的 seek 修订号（唯一真源；遥控/锁屏 seek 同样递增）。
    public var seekRevision: UInt64 { state.seekRevision }
    public private(set) var offsetMs = 0
    public private(set) var fontChoice: LyricFontChoice
    /// M7-S2 心动模式只读投影（由 `HeartbeatServing` 推送；未注入时恒为 `.idle`，旧构造/旧用例不受影响）。
    public private(set) var heartbeatSnapshot: HeartbeatSnapshot = .idle

    private let engine: any PlaybackControlling
    private let starter: any QueueStarting
    private let lyrics: any LyricsServing
    private let offsets: any LyricsOffsetStoring
    private let settings: SettingsStore
    private let heartbeat: (any HeartbeatServing)?

    @ObservationIgnored private var observation: Task<Void, Never>?
    @ObservationIgnored private var settingsObservation: Task<Void, Never>?
    @ObservationIgnored private var heartbeatObservation: Task<Void, Never>?
    @ObservationIgnored private var lyricsTask: Task<Void, Never>?
    @ObservationIgnored private var loadedTrackID: TrackID?
    /// 已发 seek、等音频确认落点（只有引擎状态里 pendingSeekToken 清掉后才收尾）。
    @ObservationIgnored private var seekAwaitingSettle = false

    /// 偏移范围 ±2000ms（旧版 `LyricOffsetRules.limitMs`；`MotionPolicies.lyricOffsetLimitMs`）。
    private static let offsetFloor = -MotionPolicies.lyricOffsetLimitMs
    private static let offsetCeiling = MotionPolicies.lyricOffsetLimitMs

    public init(engine: any PlaybackControlling,
                starter: any QueueStarting,
                lyrics: any LyricsServing,
                offsets: any LyricsOffsetStoring,
                settings: SettingsStore,
                heartbeat: (any HeartbeatServing)? = nil) {
        self.engine = engine
        self.starter = starter
        self.lyrics = lyrics
        self.offsets = offsets
        self.settings = settings
        self.heartbeat = heartbeat
        self.state = .idle()
        self.fontChoice = LyricFontChoice(rawValue: settings.string(.lyricFont)) ?? .system
    }

    public var current: DisplayedTrack? { state.currentItem }

    public var lastFailure: AppFailure? { state.lastFailure }

    public var isPlaying: Bool { state.phase == .playing }

    public var mode: PlaybackMode { state.mode }

    /// 进度条/时间/歌词当前行共用的显示位置：拖动预览优先，否则用音频已确认位置。
    public var displayPosition: TimeInterval { scrubPreview ?? state.position }

    public var progress: Double {
        guard state.duration > 0 else { return 0 }
        return min(max(displayPosition / state.duration, 0), 1)
    }

    public var positionText: String { Self.timeText(displayPosition) }

    public var durationText: String { Self.timeText(state.duration) }

    public var queue: [DisplayedTrack] { state.queue?.items ?? [] }

    public var currentIndex: Int { state.index }

    public var hasPrevious: Bool {
        guard let queue = state.queue, !queue.isEmpty else { return false }
        if state.mode == .heartbeat { return state.index > 0 }
        return true
    }

    public var hasNext: Bool {
        guard let queue = state.queue, !queue.isEmpty else { return false }
        if state.mode == .heartbeat {
            return state.index + 1 < queue.count
                || !heartbeatUpcoming.isEmpty
                || isHeartbeatPlanning
        }
        return true
    }

    // MARK: - 心动模式投影（T11：理由/提示/规划中/即将播放全部来自引擎快照，视图不拼文案）

    public var heartbeatReasonText: String? { heartbeatSnapshot.currentReasonText }

    public var heartbeatNotice: String? {
        guard let notice = heartbeatSnapshot.notice, !notice.isEmpty else { return nil }
        return notice
    }

    public var isHeartbeatPlanning: Bool { heartbeatSnapshot.isPlanning }

    public var heartbeatUpcoming: [HeartbeatPick] { heartbeatSnapshot.upcoming }

    public var shareText: String {
        guard let track = current else { return "" }
        return ShareText.make(track)
    }

    public var artistKeyword: String? {
        guard let first = current?.artists.first else { return nil }
        let keyword = first.trimmingCharacters(in: .whitespacesAndNewlines)
        return keyword.isEmpty ? nil : keyword
    }

    public func observe() async {
        guard observation == nil else { return }
        state = await engine.snapshot()
        syncTrack(force: false)
        let updates = await engine.updates()
        observation = Task { [weak self] in
            for await next in updates {
                guard let self else { return }
                self.apply(next)
            }
        }
        let settingsChanges = settings.changes()
        settingsObservation = Task { [weak self] in
            for await change in settingsChanges {
                guard let self else { return }
                self.applySettingsChange(change)
            }
        }
        syncSettings()
        await observeHeartbeat()
    }

    /// 心动投影：先取一次快照，再订阅增量（顺序固定，避免先订阅后快照的覆盖竞态）。
    private func observeHeartbeat() async {
        guard let heartbeat, heartbeatObservation == nil else { return }
        let initial = await heartbeat.snapshot()
        heartbeatSnapshot = initial
        let updates = await heartbeat.updates()
        heartbeatObservation = Task { [weak self] in
            for await next in updates {
                guard let self else { return }
                self.heartbeatSnapshot = next
            }
        }
    }

    public func syncSettings() {
        applyFont(settings.string(.lyricFont))
    }

    public func openPlayer() {
        isPresented = true
        if lyricLines.isEmpty, lyricsPhase != .loading {
            syncTrack(force: true)
        }
    }

    public func closePlayer() {
        isPresented = false
        if isScrubbing {
            isScrubbing = false
            scrubPreview = nil
            updateLyricIndex()
        }
    }

    public func toggle() async {
        await engine.send(.command(.toggle))
    }

    public func next() async {
        await engine.send(.command(.next))
    }

    public func previous() async {
        await engine.send(.command(.previous))
    }

    // MARK: - 心动命令（T11：不感兴趣/点播即将播放都走引擎，UI 不自己拼 next）

    public func dislikeCurrent() async {
        guard let heartbeat else { return }
        await heartbeat.dislikeCurrent()
    }

    public func dislikeUpcoming(_ id: TrackID) async {
        guard let heartbeat else { return }
        await heartbeat.dislikeUpcoming(id)
    }

    public func playUpcoming(_ id: TrackID) async {
        guard let heartbeat else { return }
        await heartbeat.playNowUpcoming(id)
    }

    /// 拖动进度条：只改显示预览（进度条/时间/歌词），音频与队列不动。
    public func updateScrub(to position: TimeInterval) {
        guard state.duration > 0 else { return }
        isScrubbing = true
        scrubPreview = min(max(position, 0), state.duration)
        updateLyricIndex()
    }

    /// 松手：结束预览手势，但预览位置保留到音频确认落点。
    public func endScrub() {
        isScrubbing = false
    }

    /// 发出 seek；不自行递增版本号、不写确认位置，等引擎发布音频确认落点。
    public func seek(to position: TimeInterval) async {
        if isScrubbing { isScrubbing = false }
        let before = state.seekRevision
        await engine.send(.command(.seek(position)))
        let latest = await engine.snapshot()
        if latest.seekRevision == before, !isScrubbing {
            scrubPreview = nil
            updateLyricIndex()
        }
    }

    public func cycleMode() async {
        await engine.send(.command(.setMode(state.mode.cycled)))
    }

    /// P6：点行 = 起播 + 自动打开播放页（旧版 `SongListPlay.play` 后 `router.showPlayer = true`）。
    /// 只包用户点行/点歌卡：Intent 的 playFavorites 走 `shuffleAll`、队列行 `playRow` 不动。
    public func play(from visible: [DisplayedTrack], tapped: TrackID,
                     origin: QueueOrigin) async {
        // 用户点行成立即进播放页（加载/起播状态由播放页自己显示），
        // 不等待引擎落盘/Now Playing 等副作用；否则 0.30s 亮带结束后页面迟迟不弹，用户会再点一次导致反馈重复。
        guard visible.contains(where: { $0.id == tapped }) else { return }
        openPlayer()
        _ = await starter.play(from: visible, tapped: tapped, origin: origin)
    }

    /// P6：播放全部 = 起播 + 自动打开播放页（旧版 playAll 同款）；空列不打开。
    /// 随机 `shuffleAll` 不自动开（旧版只 replaceQueue，留在列表看迷你条）。
    public func playAll(_ visible: [DisplayedTrack], origin: QueueOrigin) async {
        guard !visible.isEmpty else { return }
        openPlayer()
        await starter.playAll(visible, origin: origin)
    }

    public func shuffleAll(_ visible: [DisplayedTrack], origin: QueueOrigin) async {
        await starter.shuffleAll(visible, origin: origin)
    }

    public func playRow(at index: Int) async {
        await engine.send(.userTappedRow(index))
    }

    public func retryLyrics() async {
        syncTrack(force: true)
    }

    public func adjustOffset(by milliseconds: Int) async {
        guard let track = state.currentItem else { return }
        offsetMs = clampOffset(offsetMs + milliseconds)
        updateLyricIndex()
        await offsets.setOffset(LyricsOffset(milliseconds: offsetMs), for: track.id)
    }

    public func resetOffset() async {
        guard let track = state.currentItem else { return }
        offsetMs = 0
        updateLyricIndex()
        await offsets.setOffset(.zero, for: track.id)
    }

    public func cycleFont() {
        let next = fontChoice.cycled
        settings.set(.lyricFont, .string(next.rawValue))
        fontChoice = next
    }

    private func applySettingsChange(_ change: SettingsChange) {
        guard change.key == .lyricFont else { return }
        syncSettings()
    }

    private func applyFont(_ raw: String) {
        let choice = LyricFontChoice(rawValue: raw) ?? .system
        guard choice != fontChoice else { return }
        fontChoice = choice
    }

    private func apply(_ next: PlaybackState) {
        state = next
        syncTrack(force: false)
        if next.pendingSeekToken != nil {
            seekAwaitingSettle = true
        } else if seekAwaitingSettle {
            seekAwaitingSettle = false
            if !isScrubbing { scrubPreview = nil }
        }
        updateLyricIndex()
    }

    private func syncTrack(force: Bool) {
        guard let track = state.currentItem else {
            lyricsTask?.cancel()
            loadedTrackID = nil
            lyricLines = []
            lyricsDocument = nil
            lyricsPhase = .idle
            currentLyricIndex = nil
            offsetMs = 0
            scrubPreview = nil
            isScrubbing = false
            seekAwaitingSettle = false
            return
        }
        let changed = loadedTrackID != track.id
        guard changed || force else { return }
        loadedTrackID = track.id
        lyricsTask?.cancel()
        lyricLines = []
        lyricsDocument = nil
        lyricsPhase = .loading
        currentLyricIndex = nil
        if changed {
            scrubPreview = nil
            isScrubbing = false
            seekAwaitingSettle = false
        }
        if changed {
            offsetMs = 0
        }
        startLyricsLoad(track)
    }

    private func startLyricsLoad(_ track: DisplayedTrack) {
        let trackID = track.id
        let audioDuration = state.duration > 0 ? state.duration : track.duration
        lyricsTask = Task { [weak self] in
            guard let self else { return }
            let stored = await self.offsets.offset(for: trackID)
            guard !Task.isCancelled else { return }
            self.applyOffset(stored.milliseconds)
            let outcome = await self.lyrics.lyrics(for: track, audioDuration: audioDuration)
            guard !Task.isCancelled, self.loadedTrackID == trackID else { return }
            self.applyLyrics(outcome)
        }
    }

    private func applyOffset(_ value: Int) {
        offsetMs = clampOffset(value)
        updateLyricIndex()
    }

    private func applyLyrics(_ outcome: LyricsOutcome) {
        switch outcome {
        case .loaded(let document):
            lyricLines = document.lines
            lyricsDocument = document
            lyricsPhase = .loaded
        case .empty(let reason):
            lyricLines = []
            lyricsDocument = nil
            lyricsPhase = .empty(reason)
        case .failed(let failure):
            lyricLines = []
            lyricsDocument = nil
            lyricsPhase = .failed(failure)
        }
        updateLyricIndex()
    }

    private func updateLyricIndex() {
        currentLyricIndex = LyricsPolicy.lineIndex(at: displayPosition, in: lyricLines,
                                                   offset: LyricsOffset(milliseconds: offsetMs))
    }

    private func clampOffset(_ value: Int) -> Int {
        min(max(value, Self.offsetFloor), Self.offsetCeiling)
    }

    private static func timeText(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds > 0 else { return "00:00" }
        let total = Int(seconds.rounded())
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
