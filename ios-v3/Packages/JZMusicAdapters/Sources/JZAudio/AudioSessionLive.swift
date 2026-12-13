import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

#if canImport(AVFoundation)

/// AVAudioSession 薄适配：起播才独占，识曲等场景可混音（FR-PLAY-014）。
public final class AudioSessionLive: AudioSessionPort, @unchecked Sendable {
    private let diagnostics: (any DiagnosticsPort)?
    private let lock = NSLock()
    private var mixingAllowed = false
    private var active = false

    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
    }

    public func activateForPlayback() async {
        let mixing = lock.withLock { mixingAllowed }
        do {
            try configure(mixing: mixing)
            try setActive(true)
            lock.withLock { active = true }
        } catch {
            diagnostics?.record("audio-session-activate-failed:\(error)", level: .error)
        }
    }

    public func deactivate() async {
        let wasActive = lock.withLock { active }
        guard wasActive else { return }
        do {
            try setActive(false)
            lock.withLock { active = false }
        } catch {
            diagnostics?.record("audio-session-deactivate-failed:\(error)", level: .warning)
        }
    }

    public func allowMixing(_ allowed: Bool) async {
        let needsReconfigure = lock.withLock { () -> Bool in
            let changed = mixingAllowed != allowed
            mixingAllowed = allowed
            return changed && active
        }
        guard needsReconfigure else { return }
        do {
            try configure(mixing: allowed)
        } catch {
            diagnostics?.record("audio-session-mixing-failed:\(error)", level: .warning)
        }
    }

    private func configure(mixing: Bool) throws(AppFailure) {
        let options: AVAudioSession.CategoryOptions = mixing ? [.mixWithOthers] : []
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: options)
        } catch {
            throw AppFailure.unknown("audio-session-category")
        }
    }

    private func setActive(_ wantsActive: Bool) throws(AppFailure) {
        let options: AVAudioSession.SetActiveOptions = wantsActive ? [] : [.notifyOthersOnDeactivation]
        do {
            try AVAudioSession.sharedInstance().setActive(wantsActive, options: options)
        } catch {
            throw AppFailure.unknown("audio-session-active")
        }
    }
}

#else

/// 非 Apple 平台的占位实现（Linux 编译用）。
public final class AudioSessionLive: AudioSessionPort, @unchecked Sendable {
    public init() {}

    public func activateForPlayback() async {}
    public func deactivate() async {}
    public func allowMixing(_ allowed: Bool) async {}
}

#endif
