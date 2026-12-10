import AVFoundation
import MediaPlayer
import UIKit









@MainActor
final class NowPlayingCenter {

    static let shared = NowPlayingCenter()

    private weak var engine: PlayerEngine?
    private var configured = false

    private var lastArtworkSongID: String?
    private var artwork: MPMediaItemArtwork?
    private var artworkTask: Task<Void, Never>?

    private init() {}






    func teardown() {
        engine = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        MPNowPlayingInfoCenter.default().playbackState = .stopped
        artworkTask?.cancel()
        artworkTask = nil
        artwork = nil
        lastArtworkSongID = nil
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        } catch {
            #if DEBUG
            print("[NowPlaying] 释放音频会话失败：\(error)")
            #endif
        }
    }



    func attach(engine: PlayerEngine) {
        self.engine = engine
        guard !configured else { return }
        configured = true
        configureAudioSession()
        configureRemoteCommands()
        observeAudioSession()
    }

    private func configureAudioSession() {
        ensurePlaybackSession()
    }




    func ensurePlaybackSession() {
        let session = AVAudioSession.sharedInstance()
        do {

            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)
        } catch {

            #if DEBUG
            print("[NowPlaying] 音频会话配置失败：\(error)")
            #endif
        }
    }

    private func configureRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()

        center.playCommand.isEnabled = true
        center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                if SleepAudioEngine.shared.isSleeping { SleepAudioEngine.shared.resume() }
                else { self?.engine?.toggle() }
            }
            return .success
        }

        center.pauseCommand.isEnabled = true
        center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                if SleepAudioEngine.shared.isSleeping { SleepAudioEngine.shared.pause(); return }
                guard let engine = self?.engine, engine.isPlaying else { return }
                engine.toggle()
            }
            return .success
        }

        center.togglePlayPauseCommand.isEnabled = true
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                if SleepAudioEngine.shared.isSleeping { SleepAudioEngine.shared.togglePlayPause() }
                else { self?.engine?.toggle() }
            }
            return .success
        }

        center.nextTrackCommand.isEnabled = true
        center.nextTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                guard !SleepAudioEngine.shared.isSleeping else { return }
                self?.engine?.nextTrack()
            }
            return .success
        }

        center.previousTrackCommand.isEnabled = true
        center.previousTrackCommand.addTarget { [weak self] _ in
            Task { @MainActor in
                guard !SleepAudioEngine.shared.isSleeping else { return }
                self?.engine?.previousTrack()
            }
            return .success
        }

        center.changePlaybackPositionCommand.isEnabled = true
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let e = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            Task { @MainActor in
                guard !SleepAudioEngine.shared.isSleeping else { return }
                guard let engine = self?.engine, engine.duration > 0 else { return }
                engine.seek(toFraction: e.positionTime / engine.duration)
            }
            return .success
        }
    }

    private func observeAudioSession() {
        let nc = NotificationCenter.default
        nc.addObserver(forName: AVAudioSession.interruptionNotification,
                       object: AVAudioSession.sharedInstance(), queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            Task { @MainActor in
                switch type {
                case .began:
                    self?.engine?.pauseForInterruption()
                case .ended:
                    let optsRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                    let options = AVAudioSession.InterruptionOptions(rawValue: optsRaw)
                    if options.contains(.shouldResume) {
                        try? AVAudioSession.sharedInstance().setActive(true)
                        self?.engine?.resumeAfterInterruption()
                    }
                @unknown default:
                    break
                }
            }
        }


        nc.addObserver(forName: AVAudioSession.routeChangeNotification,
                       object: AVAudioSession.sharedInstance(), queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
            if reason == .oldDeviceUnavailable {
                Task { @MainActor in self?.engine?.pauseForInterruption() }
            }
        }
    }



    func update(song: Song?,
                source: StreamSource?,
                isPlaying: Bool,
                currentTime: Double,
                duration: Double,
                buffered: Double,
                playMode: PlayMode) {


        if SleepAudioEngine.shared.isSleeping {
            guard isPlaying else { return }
            SleepAudioEngine.shared.yieldToMusic(releaseSession: false)
        }
        guard let song else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            MPNowPlayingInfoCenter.default().playbackState = .stopped
            artwork = nil
            lastArtworkSongID = nil
            return
        }

        var info: [String: Any] = [
            MPMediaItemPropertyTitle: song.name,
            MPMediaItemPropertyArtist: song.singer.isEmpty ? "未知歌手" : song.singer,
            MPMediaItemPropertyAlbumTitle: song.album,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,

            MPMediaItemPropertyComments: "\(playMode.displayName)\(source.map { " · \($0.backendName)" } ?? "")",
        ]
        let total = duration > 0 ? duration : Double(song.durationSec)
        if total > 0 {
            info[MPMediaItemPropertyPlaybackDuration] = total
            info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = min(max(currentTime, 0), total)
        }
        if let artwork { info[MPMediaItemPropertyArtwork] = artwork }

        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        MPNowPlayingInfoCenter.default().playbackState = isPlaying ? .playing : .paused

        loadArtworkIfNeeded(for: song)
    }






    private func loadArtworkIfNeeded(for song: Song) {


        let key = "\(song.id)#\(song.coverRevision)"
        guard key != lastArtworkSongID else { return }
        lastArtworkSongID = key
        artworkTask?.cancel()
        artworkTask = Task { [weak self] in
            guard let image = await CoverImageCache.shared.image(for: song) else { return }
            let art = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            await MainActor.run {
                guard let self else { return }

                guard self.lastArtworkSongID == key else { return }
                self.artwork = art
                if var info = MPNowPlayingInfoCenter.default().nowPlayingInfo {
                    info[MPMediaItemPropertyArtwork] = art
                    MPNowPlayingInfoCenter.default().nowPlayingInfo = info
                }
            }
        }
    }
}
