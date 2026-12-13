import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

#if canImport(AVFoundation)

/// 音频会话通知 → 播放器事件（打断 / 路由）。只转发系统回调，不持有播放状态。
final class AudioSessionObserver: @unchecked Sendable {
    private let events: EventBroadcaster<AudioPlayerEvent>
    private let lock = NSLock()
    private var tokens: [NSObjectProtocol] = []

    init(events: EventBroadcaster<AudioPlayerEvent>) {
        self.events = events
        let center = NotificationCenter.default
        let interruption = center.addObserver(forName: AVAudioSession.interruptionNotification,
                                              object: nil, queue: nil) { [weak self] note in
            self?.handleInterruption(note)
        }
        let route = center.addObserver(forName: AVAudioSession.routeChangeNotification,
                                       object: nil, queue: nil) { [weak self] note in
            self?.handleRouteChange(note)
        }
        lock.lock()
        tokens = [interruption, route]
        lock.unlock()
    }

    deinit {
        lock.lock()
        let tokens = self.tokens
        self.tokens = []
        lock.unlock()
        let center = NotificationCenter.default
        for token in tokens { center.removeObserver(token) }
    }

    private func handleInterruption(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        if type == .began {
            events.emit(.interrupted(true))
        } else if type == .ended {
            events.emit(.interrupted(false))
        }
    }

    private func handleRouteChange(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
        if reason == .oldDeviceUnavailable {
            events.emit(.routeLost)
            return
        }
        events.emit(.routeChanged(AudioRouteMapping.currentRoute()))
    }
}

enum AudioRouteMapping {
    static func currentRoute() -> AudioRoute {
        guard let output = AVAudioSession.sharedInstance().currentRoute.outputs.first else {
            return .unknown
        }
        return map(output.portType)
    }

    static func map(_ port: AVAudioSession.Port) -> AudioRoute {
        if port == .builtInSpeaker { return .builtInSpeaker }
        if port == .headphones || port == .headsetMic { return .headphones }
        if port == .bluetoothA2DP || port == .bluetoothHFP || port == .bluetoothLE { return .bluetooth }
        if port == .carAudio { return .carAudio }
        if port == .usbAudio { return .usbAudio }
        if port == .airPlay { return .airplay }
        return .unknown
    }
}

#endif
