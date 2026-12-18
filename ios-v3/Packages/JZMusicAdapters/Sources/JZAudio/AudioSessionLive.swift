import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

#if canImport(AVFoundation)

/// AVAudioSession 薄适配：起播才独占，识曲等场景可混音（FR-PLAY-014）。
///
/// 识曲采集会话（FR-PLAY-014 / R13）：`beginRecognitionCapture()` 配
/// `.playAndRecord + [.mixWithOthers, .defaultToSpeaker]` + 外放；`endRecognitionCapture()` 恢复
/// `.playback + [.mixWithOthers]`（不掐其他 App），并把 `mixingAllowed` 归零，保证采集结束后
/// 下一次 `activateForPlayback()` 仍按独占起播。
public final class AudioSessionLive: AudioSessionPort, RecognitionCaptureSessionPort, @unchecked Sendable {
    private let diagnostics: (any DiagnosticsPort)?
    private let lock = NSLock()
    private var mixingAllowed = false
    private var active = false
    /// 识曲采集是否持有当前会话（采集期间 `allowMixing` 不得把分类改回 `.playback`；
    /// 若播放中途抢回会话，`activateForPlayback` 会清掉它，采集收尾不再回写播放分类）。
    private var capturing = false

    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
    }

    public func activateForPlayback() async {
        let mixing = lock.withLock { mixingAllowed }
        do {
            try configure(mixing: mixing)
            try setActive(true)
            lock.withLock {
                active = true
                capturing = false
            }
        } catch {
            diagnostics?.record("audio-session-activate-failed:\(error)", level: .error)
        }
    }

    public func deactivate() async {
        let wasActive = lock.withLock { active }
        guard wasActive else { return }
        do {
            try setActive(false)
            lock.withLock {
                active = false
                capturing = false
            }
        } catch {
            diagnostics?.record("audio-session-deactivate-failed:\(error)", level: .warning)
        }
    }

    public func allowMixing(_ allowed: Bool) async {
        let needsReconfigure = lock.withLock { () -> Bool in
            let changed = mixingAllowed != allowed
            mixingAllowed = allowed
            return changed && active && !capturing
        }
        guard needsReconfigure else { return }
        do {
            try configure(mixing: allowed)
        } catch {
            diagnostics?.record("audio-session-mixing-failed:\(error)", level: .warning)
        }
    }

    // MARK: - 识曲采集会话（唯一 AVAudioSession 配置点；采集实现只调这两个方法）

    /// 进入识曲采集会话：`.playAndRecord + [.mixWithOthers, .defaultToSpeaker]`、激活、强制外放。
    /// 失败记录诊断并抛 `AppFailure`（不静默继续采集）。
    public func beginRecognitionCapture() async throws(AppFailure) {
        do {
            try configureRecognitionCapture()
            try setActive(true)
        } catch {
            diagnostics?.record("audio-session-recognize-start-failed:\(error)", level: .error)
            throw error
        }
        do {
            try AVAudioSession.sharedInstance().overrideOutputAudioPort(.speaker)
        } catch {
            // 外放失败不阻断采集（听筒也能录到声源；与旧版一致只记诊断）。
            diagnostics?.record("audio-session-recognize-speaker-failed:\(error)", level: .warning)
        }
        lock.withLock {
            capturing = true
            active = true
        }
    }

    /// 退出识曲采集会话：恢复 `.playback + [.mixWithOthers]` 并保持激活；`mixingAllowed` 归零，
    /// 下次 `activateForPlayback()` 重新独占。重复调用/未进入采集时为空操作。
    public func endRecognitionCapture() async {
        let ownsSession = lock.withLock { () -> Bool in
            guard capturing else { return false }
            capturing = false
            mixingAllowed = false
            return true
        }
        guard ownsSession else { return }
        do {
            try configure(mixing: true)
            try setActive(true)
            lock.withLock { active = true }
        } catch {
            diagnostics?.record("audio-session-recognize-restore-failed:\(error)", level: .warning)
        }
    }

    // MARK: - 分类/激活

    private func configure(mixing: Bool) throws(AppFailure) {
        let options: AVAudioSession.CategoryOptions = mixing ? [.mixWithOthers] : []
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: options)
        } catch {
            throw AppFailure.unknown("audio-session-category")
        }
    }

    private func configureRecognitionCapture() throws(AppFailure) {
        do {
            try AVAudioSession.sharedInstance().setCategory(
                .playAndRecord,
                mode: .default,
                options: [.mixWithOthers, .defaultToSpeaker]
            )
        } catch {
            throw AppFailure.unknown("audio-session-recognize-category")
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
public final class AudioSessionLive: AudioSessionPort, RecognitionCaptureSessionPort, @unchecked Sendable {
    public init() {}

    public func activateForPlayback() async {}
    public func deactivate() async {}
    public func allowMixing(_ allowed: Bool) async {}

    public func beginRecognitionCapture() async throws(AppFailure) {
        throw AppFailure.unknown("avfoundation-unavailable")
    }

    public func endRecognitionCapture() async {}
}

#endif
