import AVFoundation
import Foundation
import Observation
import UIKit


















struct PlaybackTraceEntry: Identifiable {
    let id = UUID()
    let at: Date
    let stage: String
    let appState: String
    let note: String
}

final class PlaybackTrace: @unchecked Sendable {

    static let shared = PlaybackTrace()

    private let lock = NSLock()
    private var buffer: [PlaybackTraceEntry] = []

    private static let limit = 2000

    private static let stamp: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()

    private init() {}


    @MainActor
    func log(_ stage: String, _ note: String = "") {
        let entry = PlaybackTraceEntry(at: Date(), stage: stage,
                                       appState: Self.appStateText(), note: note)
        lock.lock()
        buffer.append(entry)
        if buffer.count > Self.limit { buffer.removeFirst(buffer.count - Self.limit) }
        lock.unlock()


        CrashReporter.trace(Self.line(entry))
        #if DEBUG
        print("[PlaybackTrace] \(Self.line(entry))")
        #endif
    }

    func snapshot() -> [PlaybackTraceEntry] {
        lock.lock()
        defer { lock.unlock() }
        return buffer
    }

    func clear() {
        lock.lock()
        buffer.removeAll()
        lock.unlock()
    }

    static func line(_ e: PlaybackTraceEntry) -> String {
        "\(stamp.string(from: e.at))  \(e.appState)  \(e.stage)  \(e.note)"
    }

    @MainActor
    private static func appStateText() -> String {
        switch UIApplication.shared.applicationState {
        case .active: return "前台"
        case .inactive: return "未激活"
        case .background: return "后台"
        @unknown default: return "未知"
        }
    }
}

@MainActor
@Observable
final class PlayerEngine {



    private(set) var queue: [Song] = []
    private(set) var index: Int = -1
    private(set) var currentSong: Song?
    private(set) var source: StreamSource?


    private var upgradeTask: Task<Void, Never>?
    private var upgradedSongID: String?





    private var itemReplacementSongID: String?
    private var itemReplacementCount = 0
    private var lastTickSeconds: Double?


    private var lastTickItemToken: ObjectIdentifier?

    private var backwardCandidate: Double?


    var hasVerifiedDuration: Bool { durationVerified || trustedDurationSec != nil }

    private(set) var isPlaying = false
    private(set) var isResolving = false

    private(set) var statusText: String?

    private(set) var errorText: String?

    private(set) var currentTime: Double = 0






    private(set) var duration: Double = 0

    private var durationLocked = false




    private var durationVerified = false

    private var cacheSession: CacheSession?

    private var cacheFallbackUsed = false

    private var endGuardFired = false



    var preciseTime: Double {
        let t = player.currentTime().seconds
        return t.isFinite ? max(0, t) : currentTime
    }










    var displayTime: Double {
        guard let optimistic = seekOptimistic else { return currentTime }
        let rawMs = Int(preciseTime * 1000)
        let source = LyricsUXRules.seekClockSource(
            positionMs: rawMs,
            targetMs: optimistic.targetMs,
            optimisticExpired: Date() >= optimistic.until)
        return source == .useTarget ? Double(optimistic.targetMs) / 1000 : currentTime
    }


    var displayProgress: Double {
        guard duration > 0 else { return 0 }
        return min(max(displayTime / duration, 0), 1)
    }


    private(set) var lyrics: [LyricLine] = []
    private(set) var lyricsSource: String = ""
    private(set) var lyricIndex: Int = -1





    private(set) var lyricScrollIndex: Int = -1









    var lyricPositionMs: Int { Int(preciseTime * 1000) + lyricOffsetMs }


    var lyricOffsetMs: Int {
        SettingsStore.shared.offsetMs(forSong: currentSong?.id)
    }


    private(set) var seekNonce: Int = 0









    private var seekOptimistic: (targetMs: Int, until: Date)?

    private var seekToken: Int = 0






    private var loadToken: Int = 0

    private var loadTask: Task<Void, Never>?







    private var pendingLyricLine: Int?






    private(set) var deadSongKeys: Set<String> = []
    private(set) var isLoadingLyrics = false
    var hasLyrics: Bool { !lyrics.isEmpty }
    var currentLyricLine: LyricLine? {
        guard lyricIndex >= 0, lyrics.indices.contains(lyricIndex) else { return nil }
        return lyrics[lyricIndex]
    }

    private(set) var bufferedTime: Double = 0





    var mode: PlayMode {
        didSet {
            defaults.set(mode.rawValue, forKey: Self.keyMode)
            if oldValue != mode { syncHeartbeatMode() }
        }
    }






    var quality: QualityLevel {
        didSet { defaults.set(quality.rawValue, forKey: Self.keyQuality) }
    }



    private let player = AVPlayer()




    let heartbeat: HeartbeatEngine


    var heartbeatReason: String { heartbeat.reason }
    var heartbeatNotice: String? { heartbeat.notice }
    var isHeartbeatPlanning: Bool { heartbeat.isPlanning }
    var heartbeatUpcoming: [HeartbeatEngine.Pick] { heartbeat.upcoming }

    private let defaults = UserDefaults.standard
    private static let keyMode = "play_mode"
    private static let keyQuality = "quality"

    private var timeObserver: Any?
    private var lyricTicker: Task<Void, Never>?
    private var endObserver: NSObjectProtocol?
    private var failedObserver: NSObjectProtocol?
    private var statusObservation: NSKeyValueObservation?

    private var durationObservation: NSKeyValueObservation?

    private var consecutiveSkips = 0

    private var rejectedSourceURLs: Set<String> = []

    private var rejectedFingerprints: Set<String> = []

    private var pendingRestoreSeconds: Double?











    private var trustedDurationSec: Double?


    private var pendingLocal: (songID: String, url: URL)?


    private var pendingStream: (songID: String, url: String)?






    private var cacheUpgradePending: [String: Int64] = [:]
    private var cacheUpgradeTask: Task<Void, Never>?





    static let playbackQuality: QualityLevel = .high


    private var prefetchTask: Task<Void, Never>?

    private var prefetchSongID: String?


    private var plannedNext: (index: Int, songID: String)?

    private var resolveBackgroundTask: UIBackgroundTaskIdentifier = .invalid

    private var userPaused = false

    private var interrupted = false

    private var sameSongSwitches = 0


    private var cachedFileFallbacks = 0



    private var lastAdvanceAt = Date.distantPast



    private var heartbeatStartIndex = -1

    var hasCurrentSong: Bool { currentSong != nil }
    var progress: Double {
        guard duration > 0 else { return 0 }
        return min(max(currentTime / duration, 0), 1)
    }





    init() {
        let store = UserDefaults.standard
        let savedMode = store.string(forKey: Self.keyMode).flatMap(PlayMode.init(rawValue:))
        mode = savedMode ?? .listLoop


        quality = .lossless
        heartbeat = HeartbeatEngine()


        NotificationCenter.default.addObserver(
            forName: .songMetadataUpdated, object: nil, queue: .main) { [weak self] note in
                guard let song = note.object as? Song else { return }
                MainActor.assumeIsolated { self?.applySongMetadata(song) }
            }
    }






    func applySongMetadata(_ song: Song) {
        for i in queue.indices where queue[i].id == song.id {
            if queue[i].name != song.name || queue[i].singer != song.singer
                || queue[i].album != song.album || queue[i].picURL != song.picURL
                || queue[i].meta != song.meta {
                queue[i] = song
            }
        }
        guard let current = currentSong, current.id == song.id else { return }
        let renamed = current.name != song.name || current.singer != song.singer
        currentSong = song

        updateNowPlaying()
        if renamed { prepareLyrics(for: song) }
    }

    private var systemAttached = false


    private func attachSystemIfNeeded() {
        if !systemAttached {
            systemAttached = true
            NowPlayingCenter.shared.attach(engine: self)
            installTimeObserver()
            startLyricTicker()
        }


        NowPlayingCenter.shared.ensurePlaybackSession()
    }






    func play(queue songs: [Song], startAt start: Int) {
        play(queue: songs, startAt: start, resumeAt: nil)
    }


    private func syncHeartbeatSeed(_ song: Song) {
        guard mode == .heartbeat else { return }

        heartbeatStartIndex = queue.count - 1
        if heartbeat.isActive {
            heartbeat.adoptSeed(song)
        } else {
            heartbeat.activate(seed: song)
        }
    }





    func play(queue songs: [Song], startAt start: Int, positionSeconds: Double) {
        play(queue: songs, startAt: start, resumeAt: positionSeconds)
    }


    private func play(queue songs: [Song], startAt start: Int, resumeAt: Double?) {
        guard !songs.isEmpty else { return }
        attachSystemIfNeeded()
        cancelNetworkRetry()
        userInitiatedPlay = true
        let target = min(max(start, 0), songs.count - 1)
        if resumeAt == nil,
           PlaybackRules.shouldReuseCurrentSong(currentID: currentSong?.id,
                                                targetID: songs[target].id,
                                                hasLoadedItem: player.currentItem != nil,
                                                hasError: errorText != nil) {
            adoptQueue(songs, at: target)
            return
        }
        heartbeat.trackEnded(listened: preciseTime, completed: false)
        stopCurrentForSwitch()
        queue = songs
        index = target
        currentSong = songs[target]
        resetForNewQueue()
        if let resumeAt, resumeAt.isFinite, resumeAt > 0 {
            pendingRestoreSeconds = max(0, resumeAt)
        }
        prepareLyrics(for: songs[target])
        syncHeartbeatSeed(songs[target])
        beginResolveBackgroundTask()
        beginLoad()
    }


    private func resetForNewQueue() {
        rejectedSourceURLs.removeAll(); rejectedFingerprints.removeAll()
        consecutiveSkips = 0
        sameSongSwitches = 0
        plannedNext = nil
        prefetchSongID = nil
        shuffleHistory.reset()
        resetProgress()
    }




    func flushSnapshot(finished: Bool = false, force: Bool = false) {
        guard let song = currentSong else { return }
        let tail: [Song]
        if queue.indices.contains(index) {
            tail = Array(queue[index...].prefix(50))
        } else {
            tail = [song]
        }
        let total = duration > 0 ? duration : Double(song.durationSec)
        let snapshot = PlaybackSnapshot(song: song,
                                        songs: tail,
                                        positionSec: max(0, currentTime),
                                        durationSec: total,
                                        savedAt: Date(),
                                        finished: finished)
        PlaybackSnapshotStore.shared.save(snapshot, force: force || finished)
    }


    private func adoptQueue(_ songs: [Song], at newIndex: Int) {
        queue = songs
        index = newIndex

        updateNowPlaying()
    }

    func toggle() {
        guard currentSong != nil else { return }
        attachSystemIfNeeded()





        if isResolving {
            if !isPlaying {
                PlaybackTrace.shared.log("toggle", "解析中重试")
                beginLoad()
            }
            return
        }
        if isPlaying {
            player.pause()
            isPlaying = false
            userPaused = true

            flushSnapshot(force: true)
        } else if player.currentItem != nil {
            player.play()
            isPlaying = true
            userPaused = false
        } else {
            userPaused = false
            beginLoad()
            return
        }
        updateNowPlaying()
    }


    private var shuffleHistory = ShuffleHistory()


    func nextTrack() {
        guard !queue.isEmpty else { return }
        if mode == .heartbeat {

            heartbeat.trackEnded(listened: preciseTime, completed: false)

            let queuedNext = index + 1
            if queuedNext < queue.count, queuedNext > heartbeatStartIndex {
                goTo(queuedNext)
                return
            }
            if let pick = heartbeat.takeNext() {
                playHeartbeat(pick: pick)
            } else {
                planAndPlayHeartbeat()
            }
            return
        }

        if mode == .shuffle, let fwd = shuffleHistory.stepForward(from: index) {
            goTo(fwd, recordHistory: false)
            return
        }
        guard let next = PlaybackRules.nextIndex(
            count: queue.count, current: index, mode: mode,
            randomIn: { Int.random(in: $0) }) else { return }
        goTo(next)
    }

    func previousTrack() {
        guard !queue.isEmpty else { return }

        if mode == .shuffle {
            guard let prev = shuffleHistory.stepBack(from: index) else {
                statusText = "已经是这次随机的第一首"
                return
            }
            goTo(prev, recordHistory: false)
            return
        }
        guard let prev = PlaybackRules.previousIndex(
            count: queue.count, current: index, mode: mode,
            randomIn: { Int.random(in: $0) }) else { return }
        goTo(prev)
    }

    func cycleMode() {
        mode = mode.cycled()
        statusText = mode.displayName
        shuffleHistory.reset()
    }


    func setMode(_ newMode: PlayMode) {
        guard mode != newMode else { return }
        mode = newMode
        statusText = newMode.displayName
        shuffleHistory.reset()
        updateNowPlaying()
    }


    private func syncHeartbeatMode() {
        if mode == .heartbeat {

            heartbeatStartIndex = queue.count - 1
            heartbeat.activate(seed: currentSong)
        } else {
            heartbeatStartIndex = -1
            heartbeat.deactivate()
        }
    }






    func seek(toSeconds seconds: Double) {
        guard duration > 0 else { return }
        let safe = seconds.isFinite ? seconds : 0
        let target = max(0, min(duration, safe))
        seekToken &+= 1
        let token = seekToken


        pendingLyricLine = nil
        currentTime = target

        seekOptimistic = (Int(target * 1000),
                          Date().addingTimeInterval(LyricsUXRules.seekOptimisticMaxSeconds))
        seekNonce &+= 1


        lyricIndex = LyricsCleaning.indexAt(
            lyrics,
            positionMs: Int(target * 1000) + lyricOffsetMs)
        lyricScrollIndex = lyricIndex
        updateNowPlaying()
        issueSeek(target: target, token: token, attempt: 0)
    }








    private func issueSeek(target: Double, token: Int, attempt: Int) {
        if attempt == 0, let item = player.currentItem, item.status != .readyToPlay {
            Task { @MainActor [weak self] in
                for _ in 0..<20 {
                    guard let self, self.seekToken == token else { return }
                    if self.player.currentItem?.status == .readyToPlay { break }
                    try? await Task.sleep(nanoseconds: 50_000_000)
                }
                guard let self, self.seekToken == token else { return }
                self.issueSeek(target: target, token: token, attempt: attempt)
            }
            return
        }
        player.seek(to: CMTime(seconds: target, preferredTimescale: 600),
                    toleranceBefore: .zero, toleranceAfter: .zero) { [weak self] finished in
            Task { @MainActor in
                guard let self, self.seekToken == token else { return }

                try? await Task.sleep(nanoseconds: 20_000_000)
                let landed = self.preciseTime
                let off = abs(landed - target)
                if SeekVerify.shouldRetry(off: off, attempt: attempt) {
                    PlaybackTrace.shared.log("seek 重跳",
                                             "目标 \(Int(target))s / 实际落地 \(Int(landed))s"
                                             + "（差 \(Int(off))s，第 \(attempt + 1) 次重跳）")
                    self.issueSeek(target: target, token: token, attempt: attempt + 1)
                    return
                }
                self.settleSeek()
            }
        }
    }






    private func settleSeek() {
        let raw = Int(preciseTime * 1000)
        if let opt = seekOptimistic {
            let offMs = abs(raw - opt.targetMs)
            if offMs <= LyricsUXRules.seekLandToleranceMs {
                seekOptimistic = nil
            } else if offMs > 2_000 {


                PlaybackTrace.shared.log("seek 落点偏了",
                                         "目标 \(opt.targetMs / 1000)s / 实际落地 \(raw / 1000)s"
                                         + "（差 \(offMs / 1000)s），按真实位置显示")
                seekOptimistic = nil
            }
        }
        updateLyricIndex()
    }

    func seek(toFraction fraction: Double) {

        let f = min(max(fraction.isFinite ? fraction : 0, 0), 1)
        seek(toSeconds: SeekTargetRules.target(fraction: f, duration: duration))
    }






    func seek(toLyricLine index: Int) {
        guard lyrics.indices.contains(index) else { return }
        let offset = lyricOffsetMs
        let targetMs = LyricsCleaning.seekTargetMs(lineMs: lyrics[index].timeMs, userOffsetMs: offset)
        seek(toSeconds: Double(targetMs) / 1000)
        lyricIndex = index
        lyricScrollIndex = index

        pendingLyricLine = index
    }


    func jump(to newIndex: Int) {
        guard queue.indices.contains(newIndex) else { return }
        if newIndex == index {
            if !isPlaying { toggle() }
            return
        }
        goTo(newIndex)
    }









    func replaceQueue(_ songs: [Song], startAt start: Int? = nil, shuffle: Bool = false) {
        guard !songs.isEmpty else { return }
        guard shuffle else {
            play(queue: songs, startAt: start ?? 0)
            return
        }
        mode = .shuffle
        let pick = start ?? ShuffleStart.index(ids: songs.map { $0.id },
                                               currentID: currentSong?.id,
                                               randomIn: { Int.random(in: $0) }) ?? 0
        play(queue: songs, startAt: pick)
    }


    func appendToQueue(_ songs: [Song]) {
        guard !songs.isEmpty else { return }
        let existing = Set(queue.map { $0.id })
        let fresh = songs.filter { !existing.contains($0.id) }
        guard !fresh.isEmpty else { return }
        queue.append(contentsOf: fresh)
    }









    private func goTo(_ newIndex: Int, localURL: URL? = nil, streamURL: String? = nil,
                      pauseFirst: Bool = true, recordHistory: Bool = true,
                      userInitiated: Bool = true) {
        guard queue.indices.contains(newIndex) else { return }
        cancelNetworkRetry()
        userInitiatedPlay = userInitiated

        if mode == .shuffle, recordHistory, newIndex != index {
            shuffleHistory.recordAdvance(from: index)
        }
        lastAdvanceAt = Date()


        if let leaving = currentSong, let cachedKbps = cacheUpgradePending[leaving.id] {
            cacheUpgradePending[leaving.id] = nil
            scheduleCacheUpgrade(for: leaving, cachedKbps: cachedKbps)
        }
        PlaybackTrace.shared.log("goTo", "→\(newIndex)/\(queue.count) pauseFirst=\(pauseFirst)")
        heartbeat.trackEnded(listened: preciseTime, completed: false)

        if let localURL {
            pendingLocal = (songID: queue[newIndex].id, url: localURL)
        } else if pendingLocal?.songID != queue[newIndex].id {
            pendingLocal = nil
        }
        if let streamURL {
            pendingStream = (songID: queue[newIndex].id, url: streamURL)
        } else if pendingStream?.songID != queue[newIndex].id {
            pendingStream = nil
        }
        if pauseFirst {
            stopCurrentForSwitch()
        } else {
            cancelUpgradeForSwitch()
        }
        plannedNext = nil
        sameSongSwitches = 0
        cachedFileFallbacks = 0
        index = newIndex
        currentSong = queue[newIndex]
        rejectedSourceURLs.removeAll(); rejectedFingerprints.removeAll()
        resetProgress()
        prepareLyrics(for: queue[newIndex])
        beginResolveBackgroundTask()
        beginLoad()
    }








    private func stopCurrentForSwitch() {
        cancelUpgradeForSwitch()
        guard PlaybackRules.shouldPauseBeforeSwitch(hasLoadedItem: player.currentItem != nil) else { return }
        player.pause()
        isPlaying = false
        updateNowPlaying()
    }


    private func cancelUpgradeForSwitch() {
        upgradeTask?.cancel()
        upgradeTask = nil
        prefetchTask?.cancel()
        prefetchTask = nil
    }









    private func beginResolveBackgroundTask() {


        if resolveBackgroundTask != .invalid {
            PlaybackTrace.shared.log("后台任务", "复用")
            return
        }
        endResolveBackgroundTask()
        resolveBackgroundTask = UIApplication.shared.beginBackgroundTask(withName: "jz-resolve-next") { [weak self] in

            MainActor.assumeIsolated {
                PlaybackTrace.shared.log("后台任务", "到期")
                self?.endResolveBackgroundTask()
            }
        }
        if resolveBackgroundTask != .invalid {
            PlaybackTrace.shared.log("后台任务", "开始")
        }
    }

    private func endResolveBackgroundTask() {
        guard resolveBackgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(resolveBackgroundTask)
        resolveBackgroundTask = .invalid
    }




    private func maybePrefetchNext() {
        let remaining = PrefetchRules.remainingSeconds(duration: duration, elapsed: currentTime)
        let should = PrefetchRules.shouldPrefetch(remainingSec: remaining,
                                                  hasItem: player.currentItem != nil,
                                                  isResolving: isResolving,
                                                  mode: mode)
        guard should else { return }
        let next: Int
        if let planned = plannedNext,
           queue.indices.contains(planned.index),
           queue[planned.index].id == planned.songID,
           planned.index != index {
            next = planned.index
        } else {
            guard let picked = PlaybackRules.nextIndex(
                count: queue.count, current: index, mode: mode,
                randomIn: { Int.random(in: $0) }) else { return }
            next = picked

            plannedNext = (picked, queue[picked].id)
        }
        guard queue.indices.contains(next) else { return }
        let song = queue[next]
        guard prefetchSongID != song.id else { return }
        prefetchSongID = song.id
        prefetchTask?.cancel()
        prefetchTask = Task { [weak self] in
            await self?.prefetch(song: song)
        }
    }


    private func prefetch(song: Song) async {

        if DownloadManager.shared.localFileURL(for: song) != nil { return }

        if PlaybackCache.shared.hasComplete(song) { return }
        if pendingStream?.songID == song.id || pendingLocal?.songID == song.id { return }
        var src: StreamSource?
        for attempt in 1...PrefetchRules.maxResolveAttempts {
            src = await resolveForPrefetch(song: song)
            if src != nil { break }
            let canRetry = attempt < PrefetchRules.maxResolveAttempts
                && !Task.isCancelled
                && prefetchSongID == song.id
                && DownloadResolver.hasAvailableBackend(for: song)
            guard canRetry else { break }
            try? await Task.sleep(nanoseconds: UInt64(PrefetchRules.retryDelaySeconds * 1_000_000_000))
            guard !Task.isCancelled, prefetchSongID == song.id else { return }
        }
        guard !Task.isCancelled, prefetchSongID == song.id else { return }
        guard let src else {
            PlaybackTrace.shared.log("预取失败", song.name)
            return
        }
        pendingStream = (songID: song.id, url: src.url)


        PlaybackCache.shared.prefetch(song: song, source: src)
        PlaybackTrace.shared.log("预取", "\(song.name) ← \(src.backendName) \(src.kbps)kbps")
    }








    private func scheduleCacheUpgrade(for song: Song, cachedKbps: Int64) {
        cacheUpgradeTask?.cancel()
        cacheUpgradeTask = Task { [weak self] in
            guard let self else { return }
            guard self.currentSong?.id != song.id else { return }
            let plan = await DownloadResolver.plan(song: song, want: Self.playbackQuality)
            guard !Task.isCancelled, self.currentSong?.id != song.id else { return }
            let better = plan.ranked
                .map(\.source)
                .filter { PlaybackQualityRules.isPlayable($0) }
                .first { $0.kbps >= 296 && $0.kbps > cachedKbps + 50 }
            guard let better else {
                PlaybackTrace.shared.log("补档无更好源", "\(song.name)（原 \(cachedKbps)kbps）")
                return
            }

            PlaybackCache.shared.cancel(songID: song.id)
            PlaybackCache.shared.discard(songID: song.id)
            PlaybackCache.shared.prefetch(song: song, source: better)
            PlaybackTrace.shared.log("缓存补档",
                "\(song.name)：\(cachedKbps)kbps → \(better.backendName) \(better.kbps)kbps（下次播生效）")
        }
    }

    private func resetProgress() {
        currentTime = 0


        duration = Double(currentSong?.durationSec ?? 0)
        durationLocked = false
        durationVerified = false
        trustedDurationSec = nil
        endGuardFired = false
        bufferedTime = 0
        errorText = nil


        seekOptimistic = nil

        pendingLyricLine = nil

        pendingRestoreSeconds = nil
    }







    private func beginLoad() {
        loadToken &+= 1
        loadTask?.cancel()

        isResolving = false
        loadTask = Task { [weak self] in
            await self?.loadCurrent()
        }
    }

    private func loadCurrent() async {

        guard !Task.isCancelled else { return }

        let token = loadToken
        guard let song = currentSong else { return }








        if let localURL = DownloadManager.shared.localFileURL(for: song) {
            let fileSeconds = LocalAudioFacts.duration(url: localURL)
            let mismatch = fileSeconds.map { secs in
                song.duration > 0 && abs(secs - song.duration) > PlaybackCacheRules.durationMismatchSec
            } ?? false
            if mismatch, let secs = fileSeconds {
                PlaybackTrace.shared.log("本地文件不符",
                                         "\(song.name)：文件 \(Int(secs))s / 曲目 \(Int(song.duration))s，改在线解析")
                statusText = "本地文件长度不符（\(Int(secs))s），改在线解析…"
            } else {
                let local = StreamSource(url: localURL.absoluteString,
                                         backendName: "本地文件",
                                         platform: song.platform,
                                         quality: quality,
                                         format: localURL.pathExtension.lowercased(),
                                         note: "已下载")
                statusText = "本地文件 · \(localURL.lastPathComponent)"
                start(item: Self.makeItem(url: localURL), song: song, source: local,
                      trustedDuration: fileSeconds)
                return
            }
        }





        if let cached = PlaybackCache.shared.cachedFile(for: song) {


            let kbps = StreamSource.kbps(totalBytes: cached.totalBytes,
                                         durationSec: Int((cached.measuredDurationSec
                                                           ?? song.duration).rounded()))
            var local = StreamSource(url: cached.url.absoluteString,
                                     backendName: "播放缓存",
                                     platform: song.platform,
                                     quality: quality,
                                     format: cached.url.pathExtension.lowercased(),
                                     note: "整首已缓存")
            local.kbps = kbps
            local.totalBytes = cached.totalBytes
            local.directId = false
            local.matchedName = cached.matchedName
            local.matchedSinger = cached.matchedSinger
            local.matchedPlatformID = cached.matchedPlatformID
            local.matchedDurationSec = cached.matchedDurationSec
            statusText = "播放缓存 · \(cached.url.lastPathComponent)"


            if kbps > 0, kbps < 296 {
                cacheUpgradePending[song.id] = kbps
                PlaybackTrace.shared.log("缓存低档",
                    "\(song.name)：缓存只有 \(kbps)kbps，等切走后后台补档")
            }

            let trusted = cached.measuredDurationSec ?? LocalAudioFacts.duration(url: cached.url)
            start(item: Self.makeItem(url: cached.url), song: song, source: local,
                  durationVerified: true, trustedDuration: trusted)
            return
        }


        if let pending = pendingLocal, pending.songID == song.id {
            pendingLocal = nil
            pendingStream = nil
            if FileManager.default.fileExists(atPath: pending.url.path) {
                let local = StreamSource(url: pending.url.absoluteString,
                                         backendName: "心动缓存",
                                         platform: song.platform,
                                         quality: .high,
                                         format: pending.url.pathExtension.lowercased(),
                                         note: "播放中预取")
                statusText = "心动缓存 · \(pending.url.lastPathComponent)"
                start(item: Self.makeItem(url: pending.url), song: song, source: local,
                      trustedDuration: LocalAudioFacts.duration(url: pending.url))




                return
            }
        }
        pendingLocal = nil



        if let pending = pendingStream, pending.songID == song.id,
           let url = URL(string: pending.url) {
            pendingStream = nil
            let src = StreamSource(url: pending.url,
                                   backendName: "预取源",
                                   platform: song.platform,
                                   quality: PlayerEngine.playbackQuality,
                                   format: url.pathExtension.lowercased(),
                                   note: "播放中预取")
            statusText = "预取 · \(src.format.isEmpty ? "流" : src.format.uppercased())"
            PlaybackTrace.shared.log("预取命中", "\(song.name)")
            await startRemote(song: song, src: src)
            return
        }
        pendingStream = nil

        isResolving = true
        statusText = "正在解析音源…"
        PlaybackTrace.shared.log("resolve 开始", song.name)
        let startedAt = Date()

        let resolved: DownloadResolver.Resolved? = await resolveStream(for: song)


        guard PlaybackRules.isCurrentLoad(token: token, currentToken: loadToken),
              !Task.isCancelled,
              currentSong?.id == song.id else {
            PlaybackTrace.shared.log("resolve 丢弃", "\(song.name)（已切到别的歌）")
            return
        }
        isResolving = false
        let outcome: String
        if let resolved {
            outcome = "\(resolved.source.backendName) \(resolved.source.kbps)kbps"
        } else {
            outcome = "无源"
        }
        PlaybackTrace.shared.log("resolve 结束",
                                 "\(Int(Date().timeIntervalSince(startedAt) * 1000))ms \(outcome)")

        guard let hit = resolved else {
            handleNoSource()
            return
        }


        statusText = "音源 \(hit.source.backendName) · \(hit.source.format.uppercased())"
            + " · \(hit.source.kbps) kbps · \(PlaybackQualityRules.label)"
        await startRemote(song: song, resolved: hit)






    }







    private func startRemote(song: Song, resolved: DownloadResolver.Resolved) async {
        await startRemote(song: song, src: resolved.source, gate: resolved.gate)
    }


    private func startRemote(song: Song, src: StreamSource) async {
        let gate = await playbackGate(song: song, src: src)
        if let reason = gate.reason {
            PlaybackTrace.shared.log("时长不符", "\(song.name)：\(reason)（预取源）")
            rejectedSourceURLs.insert(src.url)
            if let again = await resolveStream(for: song) {
                await startRemote(song: song, resolved: again)
            } else {
                handleNoSource()
            }
            return
        }
        await startRemote(song: song, src: src, gate: gate)
    }


    private func playbackGate(song: Song, src: StreamSource) async -> DownloadResolver.GateResult {
        let probe = await PlaybackCache.shared.probe(song: song, source: src)
        if case .mismatch(let diff) = probe.gate {
            return .reject("时长差 \(Int(diff))s（不是同一份文件）")
        }
        var verified = false
        if case .match = probe.gate { verified = true }
        let total = src.totalBytes > 0 ? src.totalBytes : probe.totalBytes
        return .pass(headHash: probe.headHash, totalBytes: total, verified: verified,
                     durationSec: probe.durationSec)
    }

    private func startRemote(song: Song, src: StreamSource,
                             gate: DownloadResolver.GateResult) async {
        var ready = src

        if ready.totalBytes <= 0, gate.totalBytes > 0 { ready.totalBytes = gate.totalBytes }

        if !cacheFallbackUsed,
           let built = PlaybackCache.shared.playbackItem(
            song: song, source: ready, container: ready.format,
            headHash: gate.headHash,
            resolver: { [weak self] tried in
                guard let self else { return nil }
                return await self.refreshSource(for: song, tried: tried)
            }) {
            cacheSession?.cancel()
            cacheSession = built.session
            start(item: built.item, song: song, source: ready,
                  durationVerified: gate.verified, trustedDuration: gate.durationSec)
            return
        }

        guard let url = URL(string: ready.url) else { return }
        start(item: Self.makeItem(url: url), song: song, source: ready,
              durationVerified: gate.verified, trustedDuration: gate.durationSec)
    }





    private func refreshSource(for song: Song, tried: Set<String>) async -> StreamSource? {
        rejectedSourceURLs.formUnion(tried)
        guard currentSong?.id == song.id else { return nil }
        PlaybackTrace.shared.log("缓存续拉解析", "\(song.name)（已排除 \(tried.count) 条）")
        return await resolveStream(for: song)?.source
    }







    private static func makeItem(url: URL) -> AVPlayerItem {
        if url.isFileURL {
            let asset = AVURLAsset(url: url,
                                   options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
            return AVPlayerItem(asset: asset)
        }
        return AVPlayerItem(url: url)
    }





    private func start(item: AVPlayerItem, song: Song, source: StreamSource,
                       durationVerified: Bool = false,
                       trustedDuration: Double? = nil) {


        guard song.id == currentSong?.id else {
            PlaybackTrace.shared.log("起播丢弃", "\(song.name)（已切到别的歌）")
            return
        }
        self.durationVerified = durationVerified
            || source.backendName == "本地文件"
            || source.backendName == "播放缓存"

        self.trustedDurationSec = trustedDuration
        self.source = source
        consecutiveSkips = 0
        sameSongSwitches = 0
        cancelNetworkRetry()

        if !PlaybackCacheRules.isCacheBackedLocalSource(source.backendName) {
            cachedFileFallbacks = 0
        }
        userPaused = false
        interrupted = false
        errorText = nil

        endResolveBackgroundTask()

        let reinstall = itemReplacementSongID == song.id
        if reinstall {
            itemReplacementCount += 1
        } else {
            itemReplacementSongID = song.id
            itemReplacementCount = 1
        }
        lastTickSeconds = nil
        backwardCandidate = nil
        PlaybackTrace.shared.log("item 替换",
            "\(song.name) ← \(source.backendName) \(source.format.uppercased()) "
            + "\(source.kbps)kbps 本曲第\(itemReplacementCount)次"
            + (reinstall ? "（同曲重装）" : ""))
        PlaybackTrace.shared.log("play", "\(song.name) ← \(source.backendName) "
            + "\(source.format.uppercased()) \(source.kbps)kbps")
        wire(item: item, song: song, source: source)
        player.replaceCurrentItem(with: item)
        player.play()
        isPlaying = true

        if mode == .heartbeat, !heartbeat.isActive {
            heartbeatStartIndex = queue.count - 1
            heartbeat.activate(seed: song)
        }

        heartbeat.trackStarted(song)
        updateNowPlaying()

        flushSnapshot()
    }










    /// 判一条源能不能当这首歌（纯函数、非隔离；三条并行腿共用）。
    nonisolated private static func usableSource(_ src: StreamSource, song: Song,
                                                 rejectedURLs: Set<String>,
                                                 rejectedFP: Set<String>,
                                                 allowLossless: Bool) -> Bool {
        if rejectedURLs.contains(src.url) { return false }
        let fp = PlaybackQualityRules.fingerprint(totalBytes: src.totalBytes,
                                                  durationSec: song.durationSec)
        if rejectedFP.contains(fp) { return false }
        return PlaybackQualityRules.isUsable(src, songDurationSec: song.durationSec,
                                             allowLossless: allowLossless)
    }

    /// 取流只有这一条管线：主腿 / 跨平台 / 真无损兜底三路**同时**跑，谁先过闸用谁。
    ///
    /// 2026-12-12 真机 trace：旧实现是串行 8s → 8s → 6s，`恋人 / 只对你有感觉 / 小跳蛙 /
    /// 雨爱…` 连着 7 首各等 22.0s 才说“无源”，然后自动跳下一首；网恢复后同一首 0.8s 就取到了。
    /// 串行把三份超时叠起来，等于把一次网络抖动放大成 22 秒。
    private func resolveStream(for song: Song) async -> DownloadResolver.Resolved? {
        if !NetworkReachability.shared.isOnline {
            lastFailureKind = .offline
            statusText = "现在没有网络，等网恢复…"
            PlaybackTrace.shared.log("取流", "离线，停在这首等网")
            return nil
        }

        // 判可用性必须在非隔离上下文里做：三条腿是并行任务，不能为了判一下
        // 又 await 跳回主线程（那样三条腿会被主线程串起来）。
        let rejectedURLs = (song.id == currentSong?.id) ? rejectedSourceURLs : []
        let rejectedFP = (song.id == currentSong?.id) ? rejectedFingerprints : []

        let log: (String) -> Void = { msg in
            Task { @MainActor in PlaybackTrace.shared.log("候选", msg) }
        }

        let validator: DownloadResolver.Validator = { src in
            if rejectedURLs.contains(src.url) { return .reject("这条以前失败过") }
            let fp = PlaybackQualityRules.fingerprint(totalBytes: src.totalBytes,
                                                      durationSec: song.durationSec)
            if rejectedFP.contains(fp) { return .reject("同一指纹的源失败过") }
            let probe = await PlaybackCache.shared.probe(song: song, source: src)
            if case .mismatch(let diff) = probe.gate {
                return .reject("时长差 \(Int(diff))s（不是同一份文件）")
            }
            var verified = false
            if case .match = probe.gate { verified = true }
            let total = src.totalBytes > 0 ? src.totalBytes : probe.totalBytes
            var checked = src
            checked.totalBytes = total
            guard PlaybackSourceSanity.isPlausible(checked, songDurationSec: song.durationSec) else {
                return .reject("体积/码率不像这首歌")
            }
            return .pass(headHash: probe.headHash, totalBytes: total, verified: verified,
                         durationSec: probe.durationSec)
        }

        let startedAt = Date()
        let want = PlayerEngine.playbackQuality

        enum Leg: String, Sendable {
            case main = "主腿"
            case cross = "跨平台"
            case lossless = "无损兜底"
        }

        let resolved = await withTaskGroup(of: (Leg, DownloadResolver.Resolved?).self) { group
            -> DownloadResolver.Resolved? in
            group.addTask {
                let hit = await DownloadResolver.firstValidated(
                    song: song, want: want, budget: NetTimeouts.standard,
                    validate: validator, log: log)
                return (.main, hit)
            }
            group.addTask {
                let cross = await SameSongCrossResolver.resolveWithDiagnostic(
                    song: song, quality: want, triedKeys: TriedKeys(), timeout: 10)
                guard let hit = cross.source,
                      Self.usableSource(hit, song: song, rejectedURLs: rejectedURLs,
                                        rejectedFP: rejectedFP,
                                        allowLossless: false) else {
                    if cross.source != nil { log("跨平台候选被本地闸拒") }
                    return (.cross, nil)
                }
                let gate = await validator(hit)
                guard gate.reason == nil else { return (.cross, nil) }
                return (.cross, DownloadResolver.Resolved(source: hit, gate: gate))
            }
            group.addTask {
                guard let hit = await DownloadResolver.firstPlayable(
                    song: song, want: .lossless, allowLossless: true),
                      Self.usableSource(hit.source, song: song,
                                        rejectedURLs: rejectedURLs,
                                        rejectedFP: rejectedFP,
                                        allowLossless: true)
                else { return (.lossless, nil) }
                let gate = await validator(hit.source)
                guard gate.reason == nil else { return (.lossless, nil) }
                return (.lossless, DownloadResolver.Resolved(source: hit.source, gate: gate))
            }

            for await (leg, hit) in group {
                if let hit {
                    group.cancelAll()
                    PlaybackTrace.shared.log("取流", String(
                        format: "%@ 先过闸 %.1fs ← %@ %dkbps", leg.rawValue,
                        Date().timeIntervalSince(startedAt), hit.source.backendName,
                        hit.source.kbps))
                    return hit
                }
            }
            return nil
        }

        guard let resolved else {
            let offline = !NetworkReachability.shared.isOnline
            lastFailureKind = offline ? .offline : .noSource
            PlaybackTrace.shared.log("取流", String(
                format: "%@（三路并行 %.1fs）",
                offline ? "没网" : "没有可用源",
                Date().timeIntervalSince(startedAt)))
            return nil
        }

        lastFailureKind = .noSource
        networkRetryAttempt = 0
        if !PlaybackQualityRules.isTopTier(resolved.source) {
            PlaybackTrace.shared.log("起播低档",
                "\(song.name) ← \(resolved.source.backendName) \(resolved.source.kbps)kbps（先到先用）")
        }
        return resolved
    }



    private func resolveForPrefetch(song: Song) async -> StreamSource? {
        let rejectedURLs = (song.id == currentSong?.id) ? rejectedSourceURLs : []
        let rejectedFP = (song.id == currentSong?.id) ? rejectedFingerprints : []
        let log: (String) -> Void = { msg in
            Task { @MainActor in PlaybackTrace.shared.log("候选", "预取·" + msg) }
        }
        let validator: DownloadResolver.Validator = { src in
            if rejectedURLs.contains(src.url) { return .reject("这条以前失败过") }
            let fp = PlaybackQualityRules.fingerprint(totalBytes: src.totalBytes,
                                                      durationSec: song.durationSec)
            if rejectedFP.contains(fp) { return .reject("同一指纹的源失败过") }
            let probe = await PlaybackCache.shared.probe(song: song, source: src)
            if case .mismatch(let diff) = probe.gate {
                return .reject("时长差 \(Int(diff))s（不是同一份文件）")
            }
            var verified = false
            if case .match = probe.gate { verified = true }
            let total = src.totalBytes > 0 ? src.totalBytes : probe.totalBytes
            return .pass(headHash: probe.headHash, totalBytes: total, verified: verified,
                         durationSec: probe.durationSec)
        }
        let hit = await DownloadResolver.bestValidated(
            song: song, want: PlayerEngine.playbackQuality, budget: 8,
            validate: validator, log: log)
        return hit?.source
    }











    private func schedulePlaybackUpgrade(for song: Song) {
        guard let cur = source, PlaybackQualityRules.isPlayable(cur) else { return }
        guard !PlaybackQualityRules.isTopTier(cur) else { return }
        guard upgradedSongID != song.id else { return }
        upgradeTask?.cancel()
        upgradeTask = Task { [weak self] in
            guard let self else { return }
            let plan = await DownloadResolver.plan(song: song, want: PlayerEngine.playbackQuality)
            guard !Task.isCancelled, self.currentSong?.id == song.id else { return }
            let best = plan.ranked
                .map(\.source)
                .filter { PlaybackQualityRules.isPlayable($0) }
                .max { PlaybackQualityRules.isBetter($1, than: $0) }
            guard let better = best,
                  PlaybackQualityRules.isBetter(better, than: self.source) else { return }
            self.upgradedSongID = song.id
            PlaybackTrace.shared.log("升档", "\(better.backendName) \(better.kbps)kbps")
            self.swapToBetterSource(better)
        }
    }

    private func swapToBetterSource(_ src: StreamSource) {
        guard let url = URL(string: src.url), let song = currentSong else { return }
        let pos = player.currentTime().seconds

        pendingRestoreSeconds = (pos.isFinite && pos > 1) ? pos : nil
        statusText = "换源 \(src.backendName) · \(src.format.uppercased()) · \(src.kbps) kbps"
        start(item: Self.makeItem(url: url), song: song, source: src)
    }



    private func wire(item: AVPlayerItem, song: Song, source: StreamSource) {
        teardownObservers()



        durationObservation = item.observe(\.duration, options: [.initial, .new]) { [weak self] item, _ in
            let seconds = item.duration.seconds
            guard seconds.isFinite, seconds > 0 else { return }
            Task { @MainActor in self?.adoptDuration(seconds) }
        }

        statusObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
            Task { @MainActor in
                guard let self else { return }
                switch item.status {
                case .readyToPlay:
                    let actual = item.duration.seconds

                    let durationText = actual.isFinite ? "\(Int(actual))s" : "时长未知"
                    PlaybackTrace.shared.log("item ready", "\(song.name) \(durationText)")
                    self.adoptDuration(actual)

                    if let restore = self.pendingRestoreSeconds {
                        self.pendingRestoreSeconds = nil
                        self.seek(toSeconds: restore)
                    }




                    let isLocalSource = source.backendName == "本地文件" || source.backendName == "心动缓存"
                        || PlaybackCacheRules.isCacheBackedLocalSource(source.backendName)

                    if !isLocalSource, self.cacheSession == nil,
                       PlaybackRules.durationMismatch(actual: actual, expected: song.duration) {
                        self.rejectSource(source, reason: "拿到的音频时长 \(Int(actual))s 与曲目 \(Int(song.duration))s 不符（±\(Int(PlaybackRules.durationToleranceSec))s），已换源")
                    }
                    self.updateNowPlaying()
                case .failed:



                    if self.handleCachedFileFailure(song: song, source: source,
                                                    reason: "缓存文件读不出来") {
                        break
                    }



                    if self.handleDownloadedFileFailure(song: song, source: source,
                                                        reason: "本地文件播不出来") {
                        break
                    }

                    if self.cacheSession != nil {
                        self.stopBecauseFileUnavailable(reason: "音频读取失败")
                    } else {
                        self.rejectSource(source, reason: "播放失败（源可能已失效），已换源")
                    }
                default:
                    break
                }
            }
        }

        endObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.didPlayToEndTimeNotification,
            object: item, queue: .main
        ) { [weak self] note in
            Task { @MainActor in
                guard let self else { return }


                guard let finished = note.object as? AVPlayerItem,
                      finished === self.player.currentItem else {
                    self.statusText = "忽略上一首的迟到结束通知"
                    return
                }




                if self.currentTime > 1, self.duration - self.currentTime > 2 {
                    PlaybackTrace.shared.log("时长头偏长",
                        "\(song.name)：头 \(Int(self.duration))s / 实际 \(Int(self.currentTime))s")
                    self.duration = self.currentTime
                    self.durationLocked = true
                }
                self.handleTrackFinished()
            }
        }

        failedObserver = NotificationCenter.default.addObserver(
            forName: AVPlayerItem.failedToPlayToEndTimeNotification,
            object: item, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                if self.handleCachedFileFailure(song: song, source: source,
                                                reason: "缓存文件播到一半断了") {
                    return
                }
                if self.handleDownloadedFileFailure(song: song, source: source,
                                                    reason: "本地文件播到一半断了") {
                    return
                }
                if self.cacheSession != nil {

                    self.stopBecauseFileUnavailable(reason: "播放中断")
                } else {
                    self.rejectSource(source, reason: "播放中断（源失效），已换源")
                }
            }
        }
    }

    private func handleTrackFinished() {
        PlaybackTrace.shared.log("didPlayToEnd", "index=\(index)/\(queue.count) mode=\(mode.displayName)")

        guard Date().timeIntervalSince(lastAdvanceAt) > 1.2 else {
            statusText = "忽略切歌瞬间的迟到结束通知"
            return
        }



        flushSnapshot(finished: true)
        switch mode {
        case .singleLoop:

            player.seek(to: .zero)
            player.play()
            currentTime = 0
            isPlaying = true
            endGuardFired = false
        case .listLoop, .shuffle:
            guard let next = plannedNextForAdvance() else { return }

            goTo(next, pauseFirst: false, userInitiated: false)
        case .heartbeat:

            heartbeat.trackEnded(listened: duration > 0 ? duration : currentTime, completed: true)
            if let pick = heartbeat.takeNext() {
                playHeartbeat(pick: pick)
            } else {

                planAndPlayHeartbeat()
            }
        }
    }





    private func plannedNextForAdvance() -> Int? {
        if let planned = plannedNext,
           queue.indices.contains(planned.index),
           queue[planned.index].id == planned.songID {
            plannedNext = nil
            PlaybackTrace.shared.log("下一首", "\(queue[planned.index].name)（预取已定）")
            return planned.index
        }
        return PlaybackRules.nextIndex(count: queue.count, current: index, mode: mode,
                                       randomIn: { Int.random(in: $0) })
    }







    private func playHeartbeat(pick: HeartbeatEngine.Pick) {
        if let existing = queue.firstIndex(where: { $0.id == pick.song.id }) {
            guard existing != index else { return }
            goTo(existing, localURL: pick.localURL, streamURL: pick.streamURL,
                 userInitiated: false)
            return
        }
        queue.append(pick.song)
        goTo(queue.count - 1, localURL: pick.localURL, streamURL: pick.streamURL,
             userInitiated: false)
    }


    private func planAndPlayHeartbeat() {
        guard !isResolving else { return }
        isResolving = true
        statusText = "心动模式正在选下一首…"
        Task { [weak self] in
            guard let self else { return }

            for _ in 0..<20 {
                if let pick = self.heartbeat.takeNext() {
                    self.isResolving = false
                    self.statusText = nil
                    self.playHeartbeat(pick: pick)
                    return
                }
                if !self.heartbeat.isPlanning { break }
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
            let pick = await self.heartbeat.planOneNow()
            self.isResolving = false
            if let pick {
                self.statusText = nil
                self.heartbeat.setNotice(nil)
                self.playHeartbeat(pick: pick)
            } else {
                self.fallbackFromQueue()
            }
        }
    }






    private func fallbackFromQueue() {
        guard !queue.isEmpty, let song = currentSong else {
            isPlaying = false
            errorText = "心动模式暂时选不出下一首（没有可用数据与歌源），点播放再试一次。"
            return
        }
        errorText = nil
        if queue.count > 1 {
            heartbeat.setNotice("暂无新歌，先按列表继续")
            goTo((index + 1) % queue.count, userInitiated: false)
        } else {
            heartbeat.setNotice("暂无新歌，先重播这首")
            heartbeat.trackEnded(listened: duration > 0 ? duration : currentTime, completed: true)
            player.seek(to: .zero)
            player.play()
            isPlaying = true
            currentTime = 0
            endGuardFired = false
            heartbeat.trackStarted(song)
            updateNowPlaying()
        }
    }


    func dislikeCurrentSong() {
        guard let song = currentSong else { return }
        heartbeat.dislike(song)
        statusText = "已减少《\(song.name)》这类推荐"
        if mode == .heartbeat { nextTrack() }
    }


    func playUpcoming(id: String) {
        guard let pick = heartbeat.removeUpcoming(id: id) else { return }
        heartbeat.trackEnded(listened: preciseTime, completed: false)
        playHeartbeat(pick: pick)
    }



    private var skipLimit: Int { PlaybackRules.autoSkipLimit }

    /// 这一次 load 是不是用户亲手点的（点行/点队列）。用户点的歌失败时不自动跳走。
    private var userInitiatedPlay = false
    private var lastFailureKind: PlaybackFailureKind = .noSource
    private var networkRetryAttempt = 0
    private var networkRetryTask: Task<Void, Never>?







    private func adoptDuration(_ seconds: Double) {
        guard seconds.isFinite, seconds > 0 else { return }


        if let trusted = trustedDurationSec, trusted > 1 {
            if !durationLocked || abs(duration - trusted) > 0.2 {
                duration = trusted
                durationLocked = true


                refetchLyricsIfDurationChanged()
            }
            return
        }
        guard !durationLocked else { return }
        guard abs(seconds - duration) > 0.2 else {
            durationLocked = true
            return
        }
        duration = seconds
        durationLocked = true
        refetchLyricsIfDurationChanged()
    }








    private func refetchLyricsIfDurationChanged() {
        guard !lyricsRefetched, !isLoadingLyrics, lyricsTargetSec > 0 else { return }
        let actual = Int(duration)
        guard actual > 0, abs(actual - lyricsTargetSec) > 8 else { return }
        guard let song = currentSong else { return }
        lyricsRefetched = true
        lyricsTargetSec = actual
        isLoadingLyrics = true
        Task { [weak self] in
            let result = await LyricsService.shared.fetch(song, audioSec: actual, force: true)
            guard let self else { return }
            guard self.currentSong?.id == song.id else {
                self.isLoadingLyrics = false
                return
            }
            if let result, !result.lines.isEmpty {
                self.adoptLyrics(result, for: song)
                return
            }
            self.isLoadingLyrics = false
        }
    }













    @discardableResult
    private func handleCachedFileFailure(song: Song, source: StreamSource, reason: String) -> Bool {
        guard PlaybackCacheRules.isCacheBackedLocalSource(source.backendName) else { return false }

        PlaybackCache.shared.discard(songID: song.id)

        cacheUpgradePending[song.id] = nil
        guard cachedFileFallbacks < PlaybackCacheRules.maxCachedFileFallbacks else {
            PlaybackTrace.shared.log("缓存文件放弃", "\(song.name)：\(reason)")
            errorText = "《\(song.name)》的播放缓存读不出来，已删掉；再点一次播放就会走网络。"
            isPlaying = false
            isResolving = false
            endResolveBackgroundTask()
            updateNowPlaying()
            return true
        }
        cachedFileFallbacks += 1
        PlaybackTrace.shared.log("缓存文件坏", "\(song.name)：\(reason)，删掉改网络")
        statusText = "缓存文件读不出来，改走网络"
        beginResolveBackgroundTask()
        beginLoad()
        return true
    }






    @discardableResult
    private func handleDownloadedFileFailure(song: Song, source: StreamSource,
                                             reason: String) -> Bool {
        guard PlaybackCacheRules.isDownloadedLocalSource(source.backendName) else { return false }
        DownloadManager.shared.markLocalFileBroken(song: song, reason: reason)
        PlaybackTrace.shared.log("本地文件坏", "\(song.name)：\(reason)，已标记失败改在线")
        statusText = "本地文件损坏，已改在线播放"
        errorText = "本地文件损坏，已改在线播放"
        beginResolveBackgroundTask()
        beginLoad()
        return true
    }






    private func rejectSource(_ source: StreamSource, reason: String) {
        PlaybackTrace.shared.log("源失败", "\(source.backendName)：\(reason)")
        rejectedSourceURLs.insert(source.url)
        if let song = currentSong {

            rejectedFingerprints.insert(
                PlaybackQualityRules.fingerprint(totalBytes: source.totalBytes,
                                                 durationSec: song.durationSec))
        }
        errorText = reason
        switchSourceWithinSong()
    }


    private func handleNoSource() {
        PlaybackTrace.shared.log("无源",
            "\(currentSong?.name ?? "—") · \(lastFailureKind == .offline ? "没网" : "无源")")
        consecutiveSkips += 1
        isPlaying = false
        let userPick = userInitiatedPlay
        let advance = PlaybackRules.shouldAdvanceAfterFailure(
            kind: lastFailureKind, userInitiated: userPick,
            consecutiveSkips: consecutiveSkips, limit: skipLimit)

        if lastFailureKind == .offline {
            errorText = "现在没有网络，已停在这首；网一回来会自动接着取源。"
            scheduleNetworkRetry()
        } else if userPick {
            errorText = "《\(currentSong?.name ?? "这首")》暂时没取到音源，已停在这首；点播放可重试。"
        } else {
            errorText = PlaybackRules.skipMessage(consecutiveSkips, limit: skipLimit)
        }

        guard advance else {
            endResolveBackgroundTask()
            updateNowPlaying()
            return
        }
        advanceAfterFailure()
    }

    /// 没网时按 2/5/10/20 秒退避重试同一首；换歌/暂停/开始新歌都会取消。
    private func scheduleNetworkRetry() {
        guard networkRetryTask == nil,
              networkRetryAttempt < PlaybackRules.networkRetryDelays.count else { return }
        let attempt = networkRetryAttempt
        networkRetryAttempt += 1
        let delay = PlaybackRules.networkRetryDelays[attempt]
        let expectedSongID = currentSong?.id
        networkRetryTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard let self, !Task.isCancelled else { return }
            self.networkRetryTask = nil
            guard !self.isPlaying,
                  self.currentSong?.id == expectedSongID else { return }
            PlaybackTrace.shared.log("网络重试", "第 \(attempt + 1) 次")
            self.beginLoad()
        }
    }

    private func cancelNetworkRetry() {
        networkRetryTask?.cancel()
        networkRetryTask = nil
        networkRetryAttempt = 0
    }








    private func stopBecauseFileUnavailable(reason: String) {
        let neverStarted = currentTime < 1 && preciseTime < 1
        if neverStarted, cacheSession != nil, !cacheFallbackUsed {
            cacheFallbackUsed = true
            PlaybackTrace.shared.log("缓存层回退", "\(currentSong?.name ?? "—")：\(reason)，改直连")
            statusText = "缓存不可用，改直连播放"
            cacheSession?.cancel()
            cacheSession = nil
            beginLoad()
            return
        }
        PlaybackTrace.shared.log("缓存停止",
                                 "\(currentSong?.name ?? "—")：\(reason)")
        isPlaying = false
        isResolving = false
        errorText = "《\(currentSong?.name ?? "这首")》的文件取不全了（找不到同一份），已停止。点播放可重试。"
        cacheSession?.cancel()
        endResolveBackgroundTask()
        updateNowPlaying()
    }




    private func switchSourceWithinSong() {
        guard let song = currentSong else { return }
        let pos = player.currentTime().seconds
        if pos.isFinite, pos > 1 { pendingRestoreSeconds = pos }
        sameSongSwitches += 1
        guard sameSongSwitches <= PlaybackRules.maxSameSongSwitches else {

            sameSongSwitches = 0
            consecutiveSkips += 1
            PlaybackTrace.shared.log("同曲换源放弃", "\(song.name) 换满 \(PlaybackRules.maxSameSongSwitches) 条")
            if PlaybackRules.shouldStopAfterSkips(consecutiveSkips, limit: skipLimit) {
                isPlaying = false
                errorText = PlaybackRules.skipMessage(consecutiveSkips, limit: skipLimit)
                endResolveBackgroundTask()
                return
            }
            advanceAfterFailure()
            errorText = "《\(song.name)》的几路音源都放不出来，已跳到下一首（第 \(consecutiveSkips) 首）"
            return
        }
        statusText = "这首在换源（第 \(sameSongSwitches) 条）…"
        PlaybackTrace.shared.log("同曲换源",
                                 "\(song.name) 第\(sameSongSwitches)条 pos=\(Int(max(0, pos.isFinite ? pos : 0)))s")
        beginResolveBackgroundTask()
        beginLoad()
    }


    private func advanceAfterFailure() {
        if mode == .heartbeat {
            if let pick = heartbeat.takeNext() {
                playHeartbeat(pick: pick)
            } else {
                planAndPlayHeartbeat()
            }
            return
        }
        guard let next = PlaybackRules.nextIndex(
            count: queue.count, current: index, mode: mode,
            randomIn: { Int.random(in: $0) }) else { return }
        goTo(next, userInitiated: false)
    }



    private func installTimeObserver() {
        let interval = CMTime(seconds: 0.5, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            Task { @MainActor in
                guard let self else { return }
                let seconds = time.seconds
                if seconds.isFinite {



                    let token = self.player.currentItem.map(ObjectIdentifier.init)
                    if token != nil, token == self.lastTickItemToken,
                       let previous = self.lastTickSeconds,
                       PlaybackTraceRules.isBackwardJump(from: previous, to: seconds,
                                                         isPlaying: self.isPlaying) {
                        if let cand = self.backwardCandidate,
                           seconds < cand - PlaybackTraceRules.backwardJumpSec {
                            PlaybackTrace.shared.log("进度回退",
                                "\(self.currentSong?.name ?? "—") \(Int(previous))s → \(Int(seconds))s")
                            self.backwardCandidate = nil
                        } else {
                            self.backwardCandidate = previous
                        }
                    } else {
                        self.backwardCandidate = nil
                    }
                    self.lastTickItemToken = token
                    self.lastTickSeconds = seconds
                    self.currentTime = seconds
                    self.updateLyricIndex()

                    self.maybePrefetchNext()

                    if self.isPlaying, Int(seconds) % 10 == 0 {
                        self.flushSnapshot()
                    }
                }
                if let item = self.player.currentItem {

                    self.adoptDuration(item.duration.seconds)






                    if self.durationVerified, self.trustedDurationSec != nil,
                       self.durationLocked, self.isPlaying, !self.endGuardFired,
                       TrackEndRules.isReached(currentTime: self.currentTime, duration: self.duration) {
                        self.endGuardFired = true
                        PlaybackTrace.shared.log("到点收尾",
                                                 "\(self.currentSong?.name ?? "—") 已到文件头长度 \(Int(self.duration))s")
                        self.handleTrackFinished()
                    }
                    let ranges = item.loadedTimeRanges
                    if let last = ranges.last {
                        let range = last.timeRangeValue
                        let end = range.start.seconds + range.duration.seconds
                        if end.isFinite { self.bufferedTime = end }
                    }
                }
                self.updateNowPlaying()
            }
        }
    }


    private func teardownObservers() {
        statusObservation?.invalidate()
        statusObservation = nil
        durationObservation?.invalidate()
        durationObservation = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
        if let failedObserver { NotificationCenter.default.removeObserver(failedObserver) }
        failedObserver = nil
    }



    func pauseForInterruption() {
        guard isPlaying else { return }
        player.pause()
        isPlaying = false

        interrupted = true
        updateNowPlaying()

        flushSnapshot(force: true)
    }

    func resumeAfterInterruption() {
        guard player.currentItem != nil, !isPlaying else { return }
        player.play()
        isPlaying = true
        interrupted = false
        userPaused = false
        updateNowPlaying()
    }









    func recoverIfStalled() {
        guard currentSong != nil, !isPlaying, !isResolving, errorText == nil else { return }
        guard !userPaused, !interrupted else { return }
        PlaybackTrace.shared.log("回前台自愈", currentSong?.name ?? "—")
        beginLoad()
    }




    private(set) var lyricsFailure: String = ""


    private(set) var lyricsMatchNote: String = ""


    private var lyricsTargetSec: Int = 0

    private var lyricsRetryTask: Task<Void, Never>?

    private var lyricsRefetched = false










    private var lyricSourceBySong: [String: String] = [:]

    private func adoptLyrics(_ result: LyricsResult?, for song: Song) {


        if let result, !result.lines.isEmpty {
            DownloadManager.shared.persistFetchedLyrics(result, for: song)
        }
        if let result {
            let previous = lyricSourceBySong[song.id]

            let tag = result.source.split(separator: "·").first.map {
                $0.trimmingCharacters(in: .whitespaces)
            } ?? result.source
            if let previous, previous != tag {
                SettingsStore.shared.resetOffset(forSong: song.id)
            }
            lyricSourceBySong[song.id] = tag
        }
        lyrics = result?.lines ?? []
        lyricsSource = result?.source ?? ""
        lyricsMatchNote = result?.matchNote ?? ""
        isLoadingLyrics = false

        pendingLyricLine = nil
        updateLyricIndex()
    }


    private var previousLyricSongID: String?

    private func prepareLyrics(for song: Song) {
        if let previous = previousLyricSongID, previous != song.id {
            SettingsStore.shared.resetOffset(forSong: previous)
        }
        previousLyricSongID = song.id
        lyricsRetryTask?.cancel()
        lyricsRetryTask = nil
        lyrics = []
        lyricsSource = ""
        lyricIndex = -1
        lyricScrollIndex = -1
        pendingLyricLine = nil
        lyricsFailure = ""
        lyricsMatchNote = ""
        lyricsRefetched = false
        lyricsTargetSec = duration > 2 ? Int(duration) : song.durationSec

        if let local = DownloadManager.shared.localLyrics(for: song), !local.isEmpty {
            lyrics = local
            lyricsSource = "本地歌词"
            isLoadingLyrics = false
            updateLyricIndex()
            return
        }

        isLoadingLyrics = true
        let targetSec = lyricsTargetSec
        Task { [weak self] in
            let result = await LyricsService.shared.fetch(song, audioSec: targetSec)
            guard let self else { return }

            guard self.currentSong?.id == song.id else { return }
            self.adoptLyrics(result, for: song)
            if result == nil {
                let reason = await LyricsService.shared.failureReason()
                guard self.currentSong?.id == song.id else { return }
                self.lyricsFailure = reason
                self.scheduleLyricsRetry(for: song, targetSec: targetSec)
            }
        }
    }






    private func scheduleLyricsRetry(for song: Song, targetSec: Int) {
        lyricsRetryTask?.cancel()
        lyricsRetryTask = Task { [weak self] in
            for _ in 0..<LyricsUXRules.retryAttempts {
                try? await Task.sleep(
                    nanoseconds: UInt64(LyricsUXRules.retryDelaySeconds * 1_000_000_000))
                guard let self, !Task.isCancelled else { return }
                guard self.currentSong?.id == song.id, self.lyrics.isEmpty,
                      !self.isLoadingLyrics else { return }
                self.isLoadingLyrics = true
                let result = await LyricsService.shared.fetch(song, audioSec: targetSec, force: true)
                guard self.currentSong?.id == song.id else { return }
                if let result, !result.lines.isEmpty {
                    self.adoptLyrics(result, for: song)
                    self.lyricsFailure = ""
                    return
                }
                self.lyricsFailure = await LyricsService.shared.failureReason()
                self.isLoadingLyrics = false
            }
        }
    }

    private func updateLyricIndex() {
        let offset = lyricOffsetMs
        let rawMs = Int(preciseTime * 1000)





        if let pending = pendingLyricLine {
            guard lyrics.indices.contains(pending) else {
                pendingLyricLine = nil

                return finishLyricIndex(position: rawMs + offset)
            }
            let decision = LyricsCleaning.lyricSeekHoldDecision(
                positionMs: rawMs + offset,
                lineMs: lyrics[pending].timeMs,
                toleranceMs: LyricsUXRules.lyricSeekHoldToleranceMs)
            if decision == .hold {
                if lyricIndex != pending { lyricIndex = pending }
                if lyricScrollIndex != pending { lyricScrollIndex = pending }
                return
            }
            pendingLyricLine = nil
        }




        var effectiveMs = rawMs
        if let optimistic = seekOptimistic {
            let source = LyricsUXRules.seekClockSource(
                positionMs: rawMs,
                targetMs: optimistic.targetMs,
                optimisticExpired: Date() >= optimistic.until)
            if source == .useTarget {
                effectiveMs = optimistic.targetMs
            } else {
                seekOptimistic = nil
            }
        }

        finishLyricIndex(position: effectiveMs + offset)
    }


    private func finishLyricIndex(position: Int) {
        let idx = LyricsCleaning.indexAt(lyrics, positionMs: position)
        if idx != lyricIndex { lyricIndex = idx }
        let anchor = LyricsCleaning.scrollAnchorIndex(lyrics, positionMs: position,
                                                     leadMs: LyricsUXRules.scrollLeadMs)
        if anchor != lyricScrollIndex { lyricScrollIndex = anchor }
    }






    private func startLyricTicker() {
        lyricTicker?.cancel()
        lyricTicker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 40_000_000)
                guard let self else { return }
                if self.isPlaying, !self.lyrics.isEmpty { self.updateLyricIndex() }
            }
        }
    }






    func reloadLyrics() {
        guard let song = currentSong, !isLoadingLyrics else { return }
        prepareLyrics(for: song)
    }

    private func updateNowPlaying() {

        NowPlayingCenter.shared.update(
            song: currentSong,
            source: source,
            isPlaying: isPlaying,
            currentTime: currentTime,
            duration: duration,
            buffered: bufferedTime,
            playMode: mode
        )
    }
}

