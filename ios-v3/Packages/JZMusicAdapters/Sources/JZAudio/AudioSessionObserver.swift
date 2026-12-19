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

/// 车机/蓝牙路由监听（FR-SYS-005；K7）：只把「新设备接入」翻成 `AudioRoute` 事件，
/// 起不起播由 `CarAudioCoordinator` 按规则决定；本类不持播放状态、不配置会话。
///
/// 只响应 `.newDeviceAvailable`，不在启动/回前台主动读路由——避免带蓝牙耳机打开 App 就自动放歌（K7）。
/// r2：App 启动时由组合根经 `AudioSessionArbiter.activateForRouteObservation()` 建一个混音观察会话，
/// 保证重开暂停后连蓝牙/车机仍能收到事件；本类仍只读通知/路由，不 `setCategory`、不 `setActive`
/// （会话配置唯一属于 `AudioSessionLive`；G27 R2）。
public final class CarAudioRouteMonitorLive: CarRouteObserving, @unchecked Sendable {
    private let events = EventBroadcaster<AudioRoute>()
    private let diagnostics: (any DiagnosticsPort)?
    private let lock = NSLock()
    private var token: NSObjectProtocol?

    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
        let observer = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: nil,
            queue: nil) { [weak self] note in
                self?.handleRouteChange(note)
            }
        lock.lock()
        token = observer
        lock.unlock()
        diagnostics?.record("car.monitor:started", level: .info)
    }

    deinit {
        lock.lock()
        let observer = token
        token = nil
        lock.unlock()
        if let observer {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    public func routes() -> AsyncStream<AudioRoute> {
        events.stream()
    }

    private func handleRouteChange(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw),
              reason == .newDeviceAvailable else { return }
        let route = AudioRouteMapping.currentRoute()
        diagnostics?.record("car.route:\(route.rawValue)", level: .info)
        events.emit(route)
    }
}

/// 助眠会话通知 → `SleepMixerEvent`（打断 / 拔耳机）。只读系统通知，不配置 session、不改状态：
/// `shouldResume` 与是否恢复由 `SleepEngine` 决定；本类只把通知翻译成事件。
/// 与 `AudioSessionObserver` 独立（不改现有播放器 observer 的行为）。
final class SleepSessionObserver: @unchecked Sendable {
    private let events: EventBroadcaster<SleepMixerEvent>
    private let lock = NSLock()
    private var tokens: [NSObjectProtocol] = []

    init(events: EventBroadcaster<SleepMixerEvent>) {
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
        switch type {
        case .began:
            events.emit(.interruptionBegan)
        case .ended:
            let optionsRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
            events.emit(.interruptionEnded(shouldResume: options.contains(.shouldResume)))
        @unknown default:
            return
        }
    }

    private func handleRouteChange(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
        if reason == .oldDeviceUnavailable {
            events.emit(.routeLost)
        }
    }
}

#endif
