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

public enum DownloadPhase: Equatable, Sendable {
    case idle
    case preparing
    case needsConfirm(DownloadPreparation)
    case downloading
    case done(DownloadedFile)
    case failed(AppFailure)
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
    public private(set) var offsetMs = 0
    public private(set) var fontChoice: LyricFontChoice
    public private(set) var downloadPhase: DownloadPhase = .idle

    private let engine: any PlaybackControlling
    private let starter: any QueueStarting
    private let lyrics: any LyricsServing
    private let offsets: any LyricsOffsetStoring
    private let download: (any DownloadServing)?

    @ObservationIgnored private var observation: Task<Void, Never>?
    @ObservationIgnored private var lyricsTask: Task<Void, Never>?
    @ObservationIgnored private var loadedTrackID: TrackID?
    @ObservationIgnored private var downloadToken = 0

    private static let fontDefaults = UserDefaults.standard // gate-g02-ok
    private static let fontKey = "player.lyricFont"
    private static let offsetFloor = -5_000
    private static let offsetCeiling = 5_000

    public init(engine: any PlaybackControlling,
                starter: any QueueStarting,
                lyrics: any LyricsServing,
                offsets: any LyricsOffsetStoring,
                download: (any DownloadServing)?) {
        self.engine = engine
        self.starter = starter
        self.lyrics = lyrics
        self.offsets = offsets
        self.download = download
        self.state = .idle()
        let stored = Self.fontDefaults.string(forKey: Self.fontKey) ?? ""
        self.fontChoice = LyricFontChoice(rawValue: stored) ?? .system
    }

    public var current: DisplayedTrack? { state.currentItem }

    public var lastFailure: AppFailure? { state.lastFailure }

    public var isPlaying: Bool { state.phase == .playing }

    public var mode: PlaybackMode { state.mode }

    public var progress: Double {
        guard state.duration > 0 else { return 0 }
        return min(max(state.position / state.duration, 0), 1)
    }

    public var positionText: String { Self.timeText(state.position) }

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
        if state.mode == .heartbeat { return state.index + 1 < queue.count }
        return true
    }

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
    }

    public func openPlayer() {
        isPresented = true
        if lyricLines.isEmpty, lyricsPhase != .loading {
            syncTrack(force: true)
        }
    }

    public func closePlayer() {
        isPresented = false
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

    public func seek(to position: TimeInterval) async {
        await engine.send(.command(.seek(position)))
    }

    public func cycleMode() async {
        await engine.send(.command(.setMode(state.mode.cycled)))
    }

    public func play(from visible: [DisplayedTrack], tapped: TrackID,
                     origin: QueueOrigin) async {
        _ = await starter.play(from: visible, tapped: tapped, origin: origin)
    }

    public func playAll(_ visible: [DisplayedTrack], origin: QueueOrigin) async {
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
        fontChoice = next
        Self.fontDefaults.set(next.rawValue, forKey: Self.fontKey)
    }

    public func requestDownload(_ quality: QualityTier) async {
        guard let download, let track = state.currentItem else { return }
        downloadToken += 1
        let token = downloadToken
        downloadPhase = .preparing
        let result = await download.prepare(track, quality: quality)
        guard token == downloadToken else { return }
        switch result {
        case .failed(let failure):
            downloadPhase = .failed(failure)
        case .ready(let preparation):
            if preparation.needsConfirmation {
                downloadPhase = .needsConfirm(preparation)
            } else {
                await commit(preparation, token: token)
            }
        }
    }

    public func confirmDownload() async {
        guard case .needsConfirm(let preparation) = downloadPhase else { return }
        downloadToken += 1
        await commit(preparation, token: downloadToken)
    }

    public func cancelDownload() {
        downloadToken += 1
        downloadPhase = .idle
    }

    private func commit(_ preparation: DownloadPreparation, token: Int) async {
        guard let download else { return }
        downloadPhase = .downloading
        let outcome = await download.commit(preparation)
        guard token == downloadToken else { return }
        switch outcome {
        case .saved(let file):
            downloadPhase = .done(file)
        case .failed(let failure):
            downloadPhase = .failed(failure)
        }
    }

    private func apply(_ next: PlaybackState) {
        state = next
        syncTrack(force: false)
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
            downloadToken += 1
            downloadPhase = .idle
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
            offsetMs = 0
            downloadToken += 1
            downloadPhase = .idle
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
        currentLyricIndex = LyricsPolicy.lineIndex(at: state.position, in: lyricLines,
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
