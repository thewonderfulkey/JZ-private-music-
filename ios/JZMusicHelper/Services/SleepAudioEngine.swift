import AVFoundation
import MediaPlayer
import Observation




















@MainActor
@Observable
final class SleepAudioEngine {

    static let shared = SleepAudioEngine()



    private(set) var activeIDs: [String] = []
    private(set) var levels: [String: Float] = [:]
    private(set) var isPlaying = false
    private(set) var timerEndsAt: Date?
    private(set) var timerSelection: SleepTimerMinutes?

    private(set) var timerMinutes: Int?

    private(set) var preparing: Set<String> = []

    private(set) var stoppedByTimer = false

    private(set) var lastError: String?

    private var errorTask: Task<Void, Never>?

    func clearError() { lastError = nil }

    private func setError(_ text: String) {
        lastError = text
        errorTask?.cancel()
        errorTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 4_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run { self?.lastError = nil }
        }
    }


    var isSleeping: Bool { sessionActive }

    var summary: String {
        activeIDs.compactMap { SleepSound.find($0)?.name }.joined(separator: " + ")
    }



    private final class Layer {
        let sound: SleepSound
        let node = AVAudioPlayerNode()
        var files: [AVAudioFile] = []
        var cursor = 0
        var envelope: Float = 0
        var connected = false
        var queued = false

        init(_ s: SleepSound) { self.sound = s }
    }

    private let engine = AVAudioEngine()
    private var layers: [String: Layer] = [:]
    private var engineRunning = false
    private var sessionActive = false
    private var master: Float = 1
    private var ticker: Timer?
    private var timerTask: Task<Void, Never>?
    private var fadeTask: Task<Void, Never>?
    private var observersWired = false


    static let defaultLevel: Float = 0.7


    var onWillStart: (() -> Void)?

    private init() {
        for s in SleepSound.all { levels[s.id] = Self.defaultLevel }


        _ = engine.mainMixerNode
    }



    func toggle(_ id: String) {
        if stoppedByTimer && !isPlaying { resume(); return }
        if activeIDs.contains(id) { switchOff(id) } else { switchOn(id) }
    }

    func switchOn(_ id: String) {
        guard let sound = SleepSound.find(id) else { return }
        onWillStart?()
        if !activeIDs.contains(id) { activeIDs.append(id) }
        master = 1
        startTicker()
        applyVolumes()




        if layers[id]?.connected == true {
            ensureEngine()
            guard engineRunning, let layer = layers[id] else {
                if activeIDs.contains(id) { activeIDs.removeAll { $0 == id } }
                if activeIDs.isEmpty { isPlaying = false }
                return
            }
            if !layer.queued { schedule(layer); schedule(layer) }
            layer.node.play()
            stoppedByTimer = false
            isPlaying = true
            applyVolumes()
            publishNowPlaying()
            return
        }

        guard !preparing.contains(id) else { return }
        preparing.insert(id)
        Task { await prepareAndStart(sound) }
    }


    private func prepareAndStart(_ sound: SleepSound) async {
        defer { preparing.remove(sound.id) }
        do {
            let url = try await SleepLibrary.shared.playableFile(for: sound)
            guard let layer = makeLayer(sound, url: url) else { return }
            connect(layer)
            ensureEngine()
            guard activeIDs.contains(sound.id) else {
                disconnect(layer)
                return
            }
            schedule(layer)
            schedule(layer)
            layer.node.play()
            isPlaying = true
            stoppedByTimer = false
            applyVolumes()
            publishNowPlaying()
        } catch {
            setError("「\(sound.name)」没准备好：\(error.localizedDescription)")
            activeIDs.removeAll { $0 == sound.id }
            if activeIDs.isEmpty { isPlaying = false }
        }
    }

    func switchOff(_ id: String) {
        guard layers[id] != nil || activeIDs.contains(id) else { return }
        activeIDs.removeAll { $0 == id }
        startTicker()
        publishNowPlaying()
    }

    func pause() {
        guard isPlaying else { return }
        isPlaying = false
        for l in layers.values { l.node.pause() }
        publishNowPlaying()
    }

    func resume() {
        guard !activeIDs.isEmpty else { return }
        onWillStart?()
        ensureEngine()
        guard engineRunning else {
            isPlaying = false
            setError("声音没能启动，点一下重试")
            publishNowPlaying()
            return
        }
        for id in activeIDs {
            guard let l = layers[id] else {

                if let s = SleepSound.find(id), !preparing.contains(id) {
                    preparing.insert(id)
                    Task { await prepareAndStart(s) }
                }
                continue
            }
            if !l.queued { schedule(l); schedule(l) }
            l.node.play()
        }
        isPlaying = true
        stoppedByTimer = false
        master = 1
        startTicker()
        applyVolumes()
        publishNowPlaying()
    }

    func togglePlayPause() { isPlaying ? pause() : resume() }



    func setLevel(_ v: Float, for id: String) {
        levels[id] = min(max(v, 0), 1)
        applyVolumes()
    }

    func level(for id: String) -> Float { levels[id] ?? 0.7 }






    func apply(_ preset: SleepPreset) {
        let wanted = Set(preset.mix.map { $0.soundID })


        for id in activeIDs where !wanted.contains(id) {
            activeIDs.removeAll { $0 == id }
        }

        for item in preset.mix {
            levels[item.soundID] = min(max(item.volume, 0), 1)
            if !activeIDs.contains(item.soundID) {
                switchOn(item.soundID)
            }
        }


        stoppedByTimer = false
        if !isPlaying { resume() }

        startTicker()
        applyVolumes()
        publishNowPlaying()
    }










    func yieldToMusic(releaseSession: Bool = true) {
        timerTask?.cancel(); timerTask = nil
        fadeTask?.cancel(); fadeTask = nil
        timerEndsAt = nil; timerSelection = nil; timerMinutes = nil
        ticker?.invalidate(); ticker = nil
        for l in layers.values {
            l.node.stop()
            l.envelope = 0
            l.queued = false
        }
        isPlaying = false
        master = 1
        stoppedByTimer = false
        stopEngine()
        if releaseSession {
            deactivateSession()
        } else {

            sessionActive = false
        }
        clearNowPlaying()
    }



    func resetAll() {
        activeIDs.removeAll()
        for key in Array(levels.keys) { levels[key] = Self.defaultLevel }
        master = 1
        stoppedByTimer = false
        startTicker()
        applyVolumes()
        publishNowPlaying()
    }


    func currentMix() -> [SleepMixItem] {
        activeIDs.map { SleepMixItem(soundID: $0, volume: levels[$0] ?? 0.7) }
    }



    func startTimer(_ minutes: SleepTimerMinutes) {
        startTimer(minutes: minutes.rawValue)
    }


    func startTimer(minutes: Int) {
        let m = min(max(minutes, SleepTimerMinutes.customRange.lowerBound),
                    SleepTimerMinutes.customRange.upperBound)
        timerTask?.cancel()
        fadeTask?.cancel(); fadeTask = nil
        timerMinutes = m
        timerSelection = SleepTimerMinutes(rawValue: m)
        timerEndsAt = Date().addingTimeInterval(TimeInterval(m * 60))
        timerTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(m) * 60 * 1_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run { self?.beginTimerFadeOut() }
        }
    }

    func cancelTimer() {
        timerTask?.cancel(); timerTask = nil
        fadeTask?.cancel(); fadeTask = nil
        timerEndsAt = nil
        timerSelection = nil
        timerMinutes = nil
        master = 1
        applyVolumes()
    }

    private func beginTimerFadeOut() {
        timerEndsAt = nil
        timerSelection = nil
        timerMinutes = nil
        guard isPlaying else { return }
        let steps = Int(SleepTimerMinutes.fadeOutSeconds * 10)
        fadeTask?.cancel()
        fadeTask = Task { @MainActor in
            for i in 1...max(steps, 1) {
                guard !Task.isCancelled else { return }
                master = 1 - Float(i) / Float(steps)
                applyVolumes()
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            guard !Task.isCancelled else { return }
            finishTimerStop()
        }
    }


    private func finishTimerStop() {
        ticker?.invalidate(); ticker = nil
        for l in layers.values {
            l.node.stop(); l.envelope = 0; l.queued = false
        }
        isPlaying = false
        master = 1
        applyVolumes()
        stopEngine()
        deactivateSession()
        clearNowPlaying()
        stoppedByTimer = true
    }



    func stopAll() {
        yieldToMusic()
        activeIDs.removeAll()
        for key in Array(levels.keys) { levels[key] = Self.defaultLevel }
        publishNowPlaying()
    }



    private func makeLayer(_ sound: SleepSound, url: URL) -> Layer? {
        if let l = layers[sound.id], l.connected { return l }
        let l = Layer(sound)
        do {
            l.files = [try AVAudioFile(forReading: url), try AVAudioFile(forReading: url)]
        } catch {
            setError("「\(sound.name)」打不开：\(error.localizedDescription)")
            return nil
        }
        engine.attach(l.node)
        layers[sound.id] = l
        return l
    }

    private func connect(_ l: Layer) {
        guard !l.connected, let fmt = l.files.first?.processingFormat else { return }
        engine.connect(l.node, to: engine.mainMixerNode, format: fmt)
        l.connected = true
    }

    private func disconnect(_ l: Layer) {
        guard l.connected else { return }
        l.node.stop()
        engine.disconnectNodeOutput(l.node)
        engine.detach(l.node)
        l.connected = false
        l.queued = false
        layers.removeValue(forKey: l.sound.id)
    }




    private func ensureEngine() {
        _ = activateSession()
        guard !engineRunning else { return }
        engine.prepare()
        do {
            try engine.start()
            engineRunning = true
        } catch {
            engineRunning = false
            setError("音频引擎起不来：\(error.localizedDescription)")
        }
        wireObserversIfNeeded()
    }

    private func stopEngine() {
        guard engineRunning else { return }
        engine.stop()
        engineRunning = false
    }

    private func schedule(_ l: Layer) {
        guard l.files.count == 2 else { return }
        let f = l.files[l.cursor]
        l.cursor = (l.cursor + 1) % 2
        f.framePosition = 0
        l.queued = true
        l.node.scheduleFile(f, at: nil) { [weak self, weak l] in
            guard let l else { return }
            Task { @MainActor in
                guard let self, self.layers[l.sound.id] === l else { return }
                guard self.activeIDs.contains(l.sound.id), l.envelope > 0.001 else { return }
                self.schedule(l)
            }
        }
    }



    private func startTicker() {
        guard ticker == nil else { return }
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(t, forMode: .common)
        ticker = t
    }

    private func tick() {
        var moving = false
        let step: Float = 1.0 / 15.0
        for (id, l) in layers {
            let want: Float = activeIDs.contains(id) ? 1 : 0
            if l.envelope < want {
                l.envelope = min(l.envelope + step, want); moving = true
            } else if l.envelope > want {
                l.envelope = max(l.envelope - step, want); moving = true
            }
            if want == 0 && l.envelope <= 0.0005 {
                l.envelope = 0
                if l.node.isPlaying { l.node.stop() }
                l.queued = false
            }
        }
        applyVolumes()
        if !moving && activeIDs.isEmpty {
            ticker?.invalidate(); ticker = nil
            if isPlaying { isPlaying = false; publishNowPlaying() }
            stopEngine()
            deactivateSession()
            clearNowPlaying()
        }
    }

    private func applyVolumes() {

        let trim: Float = 1.0 / Float(max(1.0, Double(max(activeIDs.count, 1)).squareRoot()))
        for (id, l) in layers {
            let lv = levels[id] ?? 0.7
            l.node.volume = max(0, min(1, l.envelope * lv * master * trim))
        }
    }



    @discardableResult
    private func activateSession() -> Bool {
        let s = AVAudioSession.sharedInstance()
        do {
            try s.setCategory(.playback, mode: .default, options: [])
            try s.setActive(true)
            sessionActive = true
            return true
        } catch {
            sessionActive = false
            setError("音频会话起不来：\(error.localizedDescription)")
            return false
        }
    }

    private func deactivateSession() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        sessionActive = false
    }

    private func wireObserversIfNeeded() {
        guard !observersWired else { return }
        observersWired = true
        let nc = NotificationCenter.default
        nc.addObserver(forName: AVAudioSession.interruptionNotification,
                       object: AVAudioSession.sharedInstance(), queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            Task { @MainActor in
                guard let self, self.isSleeping else { return }
                switch type {
                case .began: self.pause()
                case .ended:
                    let o = AVAudioSession.InterruptionOptions(
                        rawValue: note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
                    if o.contains(.shouldResume) { self.resume() }
                @unknown default: break
                }
            }
        }
        nc.addObserver(forName: AVAudioSession.routeChangeNotification,
                       object: AVAudioSession.sharedInstance(), queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw),
                  reason == .oldDeviceUnavailable else { return }
            Task { @MainActor in
                guard let self, self.isSleeping else { return }
                self.pause()
            }
        }
    }



    private func publishNowPlaying() {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: "助眠模式",
            MPMediaItemPropertyArtist: activeIDs.isEmpty ? "未选择声音" : summary,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
        ]
        info[MPMediaItemPropertyAlbumTitle] = timerEndsAt == nil ? "整夜循环" : "定时中"
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = isPlaying ? .playing : .paused
    }

    private func clearNowPlaying() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
    }
}
