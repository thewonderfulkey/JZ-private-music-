#!/usr/bin/env python3
"""G27 的考试：音频 owner / 会话配置 / NowPlaying 第二源 / 反模式的违规写法必须红；合规写法/注释/字符串/逃逸必须绿。

红样本（逐条对应闸的四组规则）：
  R1 唯一仲裁：Domain/Sleep 新 `AudioOwnerArbitrating` conformance；Network 构造 `AudioSessionArbiter(`；
     非 `AudioSessionLive.swift` 的 `AudioSessionPort` conformance（Domain/Audio 另一文件）；Features 造
     `AudioSessionLive(`；JZAudio/Sleep 造 `AudioSessionLive(`；Features 调 `registerYielder(`（含声明/调用
     精度：声明不算、调用算）；Features 里 fake session（R1 conformance + R4 AudioSessionPort 双报）；
     显式 `AudioSessionArbiter.init(` / `AudioSessionLive.init(` 别名；
  R2 唯一会话配置：SleepMixer 里 `AVAudioSession` + `setCategory` + `setActive`（计数 4）；Domain/Sleep
     会话三连（3）；Features/Sleep `AVAudioSession`+`setActive`（2）；Observer 读通知合法但 `setCategory`/
     `setActive` 出圈（2）；`JZAudio/AudioPortLive.swift` 出现 `AVAudioSession`；App `DemoSleep` 碰
     `AVAudioSession`/`setCategory`；`PlaybackEngine` 出现 `setActive`；
  R3 NowPlaying 唯一写/路由 + 反模式：Features 出现 `NowPlayingCenter()` + `NowPlayingPort`（2）；Domain/Sleep
     构造 `NowPlayingCenter()`（类型规则 1）；JZAudio/Sleep 构造 `NowPlayingCenter()`（仅构造规则 1）；
     `MPNowPlayingInfoCenter` 在 Features、`MPRemoteCommandCenter` 在 JZAudio/Sleep、`MPNowPlayingInfoCenter`
     在 `NowPlayingCenter.swift` 自身（各 1）；Domain/Sleep 新 `NowPlayingPort` conformance；App 新
     `NowPlayingPort` conformance；5 个反模式一次计数 5（`isSleeping`/`sleepPageVisible`/`onWillStart`/
     `yieldToMusic(releaseSession`/`SleepAudioEngine.shared`）；Features `isSleeping`；App `onWillStart`；
  R4 owner 错误用点：Features `AudioOwner`（1）；JZCore `AudioOwner`（1）；JZNetwork `AudioOwner`（1）；
     Features `beginRecognitionCapture`+`endRecognitionCapture` 调用（2）；SleepEngine 调
     `beginRecognitionCapture`（1）；App 调 `endRecognitionCapture`（1）；SleepEngine 持
     `AudioSessionPort`（1）；Features 持 `AudioSessionPort`（1）；JZAudio/DemoPorts 的 `AudioOwner` 绿。
逃逸样本（每组一组，含裸标记/上一行/块注释/其它闸标记；conformance 令牌行精度）：R1/R2/R3/R4。
  R1 还验证：标记写在声明首行、协议 token 在下一行仍红（conformance 报在 token 行）。
  R2/R3/R4 验证裸标记、上一行、块注释、其它闸标记（gate-g26-ok / gate-g25-ok / gate-g24-ok）仍红。
绿样本：
  协议 1：`AudioOwner.swift`（枚举 + `AudioOwnerArbitrating`/`AudioOwnerRouting` 协议、`func registerYielder(`
      声明不算调用）；`Ports.swift`（`NowPlayingPort`/`AudioSessionPort`/`RecognitionCaptureSessionPort`
      协议声明与 `beginRecognitionCapture`/`endRecognitionCapture` 声明）；
  仲裁 1：`AudioSessionArbiter.swift` + `AudioSessionArbiter+NowPlaying.swift`（实现全部协议、嵌套
      `ScopedNowPlayingPort: NowPlayingPort`、scoped update/clear/commands、转发 begin/end、注册 yielder）；
  会话 2：`AudioSessionLive.swift`（`AVAudioSession` + `setCategory` + `setActive` + 两协议 conformance +
      begin/end 实现）；`AudioSessionObserver.swift`（`AVAudioSession` 只读通知/路由 + `SleepSessionObserver`）；
  NowPlaying 2：`NowPlayingCenter.swift`（`NowPlayingCenter: NowPlayingPort`、`init`、不碰 MediaPlayer）；
      `NowPlayingSystem.swift`（`MPNowPlayingInfoCenter`/`MPRemoteCommandCenter` 唯一使用点）；
  采集 1：`RecognizeAudioCaptureLive.swift`（`session: any RecognitionCaptureSessionPort`、begin/end 调用）；
  播放 1：`PlaybackEngine.swift`（`session: any AudioSessionPort`、`nowPlaying: any NowPlayingPort`、
      `activateForPlayback()`/`deactivate()`、不出现 `AudioOwner`）；
  Sleep 2：`SleepEngine.swift`（`arbiter: any AudioOwnerArbitrating`、`acquire(.sleep)`、`nowPlaying:
      any NowPlayingPort`、`SleepCopy` 引用、`yieldToMusic()`、不能有 `AudioSessionPort`）；
      `SleepPorts.swift`；
  Features 2：`SleepModel.swift`、`SleepScreen.swift`、`SidebarOverlay.swift`（只读快照/SleepCopy、无
      NowPlaying/AudioOwner/AudioSessionPort）；
  App 1：`AppContainer.swift`/`AppContainer+Sleep.swift`/`DemoSleep.swift`/`JZMusicApp.swift`（构造
      `NowPlayingCenter(` / `AudioSessionLive(` / `AudioSessionArbiter(`、`recognize` 传 arbiter、
      `wireAudioOwners()` 调 `registerYielder(`、`AudioOwner` 类型/`NowPlayingPort`/`AudioSessionPort` 合法）；
  越界 1：UITests/Tests 里 fake `AudioSessionPort`/`NowPlayingPort`/`AudioOwnerArbitrating`、`AVAudioSession`、
      `setCategory`、`isSleeping`、`NowPlayingCenter(` 均不红；
  注释/字符串 1：注释/字符串里的 `AVAudioSession`/`setCategory`/`isSleeping`/`NowPlayingCenter(`/
      `AudioOwner`/`AudioSessionPort`/`beginRecognitionCapture`/`yieldToMusic(releaseSession` 不红；
  整树 1：以上全部合规文件拼在一起仍绿；
  同行逃逸 3：R1（conformance / ctor / yielder）、R2（AVAudioSession/setCategory/setActive）、
      R3（isSleeping/NowPlayingCenter(/MP/NowPlayingPort conformance）、R4（AudioOwner/capture 调用/
      AudioSessionPort）同行带理由全绿。
另验：空仓库 / 没有 ios-v3 / 根不存在 的行为与既有闸一致（绿 / 绿 / exit 2）。

用法：python tools/gates/g27_audio_owner_test.py
退出码 0 = 闸的行为都对；非 0 = 闸坏了。
"""
from __future__ import annotations

import subprocess
import sys
import tempfile
from pathlib import Path

GATE = Path(__file__).resolve().with_name("g27_audio_owner.py")

CORE = "ios-v3/Packages/JZCoreKit/Sources/JZCore"
CORE_POLICIES = f"{CORE}/Policies"
DOMAIN = "ios-v3/Packages/JZCoreKit/Sources/JZDomain"
DOMAIN_SLEEP = f"{DOMAIN}/Sleep"
DOMAIN_AUDIO = f"{DOMAIN}/Audio"
DOMAIN_PLAYBACK = f"{DOMAIN}/Playback"
FEATURES = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures"
FEATURES_SLEEP = f"{FEATURES}/Sleep"
FEATURES_SHELL = f"{FEATURES}/Shell"
AUDIO = "ios-v3/Packages/JZMusicAdapters/Sources/JZAudio"
AUDIO_SLEEP = f"{AUDIO}/Sleep"
AUDIO_RECOGNIZE = f"{AUDIO}/Recognize"
NETWORK = "ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork"
PLATFORM = "ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform"
APP = "ios-v3/App"
UITESTS = "ios-v3/UITests"
TESTS = "ios-v3/Packages/JZCoreKit/Tests/JZDomainTests"

# ---------------------------------------------------------------------------
# 绿样本源码（真实契约形态；逐条注释对应 G27 规则）
# ---------------------------------------------------------------------------

GREEN_OWNER_PROTOCOL = r'''import Foundation

/// G27 绿样本：冻结契约 `AudioOwner.swift`。
/// R1：协议声明不是 conformance；`func registerYielder(` 是声明，不算调用。
public enum AudioOwner: String, Sendable, Equatable, CaseIterable {
    case music
    case sleep
    case recognize
}

public protocol AudioOwnerArbitrating: Sendable {
    func acquire(_ owner: AudioOwner) async
    func release(_ owner: AudioOwner) async
    func currentOwner() async -> AudioOwner?
    func registerYielder(_ owner: AudioOwner, _ handler: @escaping @Sendable () async -> Void) async
}

public protocol AudioOwnerRouting: Sendable {
    func nowPlayingPort(for owner: AudioOwner) -> any NowPlayingPort
}
'''

GREEN_PORTS = r'''import Foundation

/// G27 绿样本：协议声明（`NowPlayingPort`/`AudioSessionPort`/`RecognitionCaptureSessionPort`）。
/// 协议声明不是 conformance；`func beginRecognitionCapture(`/`func endRecognitionCapture(` 是声明不是调用。
public protocol NowPlayingPort: Sendable {
    func update(_ item: NowPlayingItem) async
    func clear() async
    func commands() async -> AsyncStream<NowPlayingCommand>
}

public struct NowPlayingItem: Equatable, Sendable {
    public let title: String
    public let artist: String
    public let album: String
    public let duration: TimeInterval
    public let position: TimeInterval
    public let isPlaying: Bool
    public let artworkURL: URL?
}

public enum NowPlayingCommand: Sendable, Equatable {
    case play
    case pause
    case toggle
    case next
    case previous
    case seek(TimeInterval)
}

public protocol AudioSessionPort: Sendable {
    func activateForPlayback() async
    func deactivate() async
    func allowMixing(_ allowed: Bool) async
}

public protocol RecognitionCaptureSessionPort: Sendable {
    func beginRecognitionCapture() async throws(AppFailure)
    func endRecognitionCapture() async
}
'''

GREEN_ARBITER = r'''import Foundation
import JZCore

/// G27 绿样本：唯一仲裁器（R1 合法 conformance；R3 NowPlaying 路由；R4 owner 合法位置）。
actor AudioSessionArbiter: AudioSessionPort, RecognitionCaptureSessionPort,
                           AudioOwnerArbitrating, AudioOwnerRouting {
    private let session: any AudioSessionPort
    private let capture: any RecognitionCaptureSessionPort
    private let nowPlaying: any NowPlayingPort
    private let diagnostics: (any DiagnosticsPort)?
    private var owner: AudioOwner?
    private var yielders: [AudioOwner: @Sendable () async -> Void] = [:]

    init(session: any AudioSessionPort, capture: any RecognitionCaptureSessionPort,
         nowPlaying: any NowPlayingPort, diagnostics: (any DiagnosticsPort)? = nil) {
        self.session = session
        self.capture = capture
        self.nowPlaying = nowPlaying
        self.diagnostics = diagnostics
        self.owner = nil
    }

    func acquire(_ owner: AudioOwner) async {
        if self.owner == owner {
            if owner == .music || owner == .sleep { await session.activateForPlayback() }
            return
        }
        let previous = self.owner
        self.owner = owner
        if let previous {
            await nowPlaying.clear()
            await yielders[previous]?()
            diagnostics?.record("audio.owner:yield:\(previous.rawValue)->\(owner.rawValue)", level: .info)
        }
        if owner == .music || owner == .sleep {
            await session.activateForPlayback()
        }
        diagnostics?.record("audio.owner:acquire:\(owner.rawValue)", level: .info)
    }

    func release(_ owner: AudioOwner) async {
        guard self.owner == owner else {
            diagnostics?.record("audio.owner:stale-release:\(owner.rawValue)", level: .warning)
            return
        }
        self.owner = nil
        await nowPlaying.clear()
        await session.deactivate()
        diagnostics?.record("audio.owner:release:\(owner.rawValue)", level: .info)
    }

    func currentOwner() async -> AudioOwner? { owner }

    func registerYielder(_ owner: AudioOwner,
                         _ handler: @escaping @Sendable () async -> Void) async {
        yielders[owner] = handler
    }

    // AudioSessionPort：只经仲裁器转发（App 的 PlaybackEngine 注入的是 arbiter）。
    func activateForPlayback() async { await acquire(.music) }
    func deactivate() async { await release(.music) }
    func allowMixing(_ allowed: Bool) async { await session.allowMixing(allowed) }

    func beginRecognitionCapture() async throws(AppFailure) {
        await acquire(.recognize)
        do {
            try await capture.beginRecognitionCapture()
        } catch {
            await release(.recognize)
            throw error
        }
    }

    func endRecognitionCapture() async {
        if owner == .recognize {
            await capture.endRecognitionCapture()
            await release(.recognize)
        } else if owner == nil {
            await capture.endRecognitionCapture()
        }
    }

    func nowPlayingPort(for owner: AudioOwner) -> any NowPlayingPort {
        ScopedNowPlayingPort(owner: owner, arbiter: self)
    }

    func forwardUpdate(_ item: NowPlayingItem, for owner: AudioOwner) async {
        guard self.owner == owner else { return }
        await nowPlaying.update(item)
    }

    func forwardClear(for owner: AudioOwner) async {
        guard self.owner == owner else { return }
        await nowPlaying.clear()
    }

    func makeNowPlayingItem(layerNames: [String], timed: Bool, isPlaying: Bool) -> NowPlayingItem {
        NowPlayingItem(title: SleepCopy.nowPlayingTitle,
                       artist: layerNames.isEmpty ? SleepCopy.nowPlayingEmpty : layerNames.joined(separator: " + "),
                       album: timed ? SleepCopy.nowPlayingTimed : SleepCopy.nowPlayingLoop,
                       duration: 0, position: 0, isPlaying: isPlaying, artworkURL: nil)
    }

    func allCommands() async -> AsyncStream<NowPlayingCommand> { await nowPlaying.commands() }
}
'''

GREEN_ARBITER_NOWPLAYING = r'''import Foundation
import JZDomain

/// G27 绿样本：scoped NowPlayingPort（R3 conformance 合法位置：AudioSessionArbiter*）。
/// sleep owner 只收 play/pause/toggle；music 全收；update/clear 只在 owner 匹配时转发。
struct ScopedNowPlayingPort: NowPlayingPort {
    let owner: AudioOwner
    let arbiter: AudioSessionArbiter

    func update(_ item: NowPlayingItem) async {
        await arbiter.forwardUpdate(item, for: owner)
    }

    func clear() async {
        await arbiter.forwardClear(for: owner)
    }

    func commands() async -> AsyncStream<NowPlayingCommand> {
        let commands = await arbiter.allCommands()
        let owner = self.owner
        return AsyncStream { continuation in
            let task = Task {
                for await command in commands {
                    if owner == .sleep {
                        switch command {
                        case .play, .pause, .toggle:
                            continuation.yield(command)
                        case .next, .previous, .seek:
                            break
                        }
                    } else {
                        continuation.yield(command)
                    }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
'''

GREEN_AUDIO_SESSION_LIVE = r'''import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

/// G27 绿样本：唯一会话配置点（R2 合法：AVAudioSession + setCategory + setActive）。
/// R1 合法：AudioSessionPort + RecognitionCaptureSessionPort conformance；begin/end 实现。
public final class AudioSessionLive: AudioSessionPort, RecognitionCaptureSessionPort, @unchecked Sendable {
    private let diagnostics: (any DiagnosticsPort)?
    private var active = false

    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
    }

    public func activateForPlayback() async {
        try? setCategory(.playback, mixing: false)
        try? setActive(true)
        active = true
    }

    public func deactivate() async {
        guard active else { return }
        try? setActive(false)
        active = false
    }

    public func allowMixing(_ allowed: Bool) async {}

    public func beginRecognitionCapture() async throws(AppFailure) {
        try setCategory(.playAndRecord, mixing: true)
        try setActive(true)
    }

    public func endRecognitionCapture() async {
        try? setCategory(.playback, mixing: true)
        try? setActive(true)
    }

    private func setCategory(_ category: AVAudioSession.Category, mixing: Bool) throws {
        try AVAudioSession.sharedInstance().setCategory(category, mode: .default,
                                                         options: mixing ? [.mixWithOthers] : [])
    }

    private func setActive(_ wantsActive: Bool) throws {
        try AVAudioSession.sharedInstance().setActive(wantsActive, options: [])
    }
}
'''

GREEN_AUDIO_OBSERVER = r'''import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

/// G27 绿样本：AudioSessionObserver.swift —— R2 允许的第二个 `AVAudioSession` 文件（只读通知/路由）。
/// 只读 `AVAudioSession.interruptionNotification`/`routeChangeNotification`，不 setCategory/setActive。
final class AudioSessionObserver: @unchecked Sendable {
    private let events: EventBroadcaster<AudioPlayerEvent>

    init(events: EventBroadcaster<AudioPlayerEvent>) {
        self.events = events
        let center = NotificationCenter.default
        _ = center.addObserver(forName: AVAudioSession.interruptionNotification,
                               object: nil, queue: nil) { [weak self] note in
            self?.handleInterruption(note)
        }
    }

    private func handleInterruption(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        if type == .began { events.emit(.interrupted(true)) } else { events.emit(.interrupted(false)) }
    }
}

/// R4 合法：SleepSessionObserver 同样只读 AVAudioSession 通知，转 `SleepMixerEvent`（不配置会话）。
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

    private func handleInterruption(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        if type == .began {
            events.emit(.interruptionBegan)
        } else if type == .ended {
            let optionsRaw = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let options = AVAudioSession.InterruptionOptions(rawValue: optionsRaw)
            events.emit(.interruptionEnded(shouldResume: options.contains(.shouldResume)))
        }
    }

    private func handleRouteChange(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
        if reason == .oldDeviceUnavailable { events.emit(.routeLost) }
    }
}
'''

GREEN_NOWPLAYING_CENTER = r'''import Foundation
import JZCore
import JZDomain

/// G27 绿样本：NowPlayingCenter.swift —— R3 合法：`NowPlayingCenter: NowPlayingPort`、自身 init；
/// 不出现 `NowPlayingCenter(`（构造只在 App）；不直接碰 MPNowPlayingInfoCenter/MPRemoteCommandCenter。
public final class NowPlayingCenter: NowPlayingPort, @unchecked Sendable {
    private let events = EventBroadcaster<NowPlayingCommand>()
    private let diagnostics: (any DiagnosticsPort)?
    private let system = NowPlayingSystem()

    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
        _ = events
        _ = system
    }

    public func update(_ item: NowPlayingItem) async {
        await MainActor.run { system.apply(item, artworkData: nil) }
    }

    public func clear() async {
        await MainActor.run { system.clear() }
    }

    public func commands() async -> AsyncStream<NowPlayingCommand> {
        events.stream()
    }
}
'''

GREEN_NOWPLAYING_SYSTEM = r'''import Foundation
#if canImport(MediaPlayer)
import MediaPlayer
#endif

/// G27 绿样本：NowPlayingSystem.swift —— R3 唯一允许 `MPNowPlayingInfoCenter`/`MPRemoteCommandCenter` 的文件。
#if canImport(MediaPlayer)
final class NowPlayingSystem: @unchecked Sendable {
    @MainActor func apply(_ item: NowPlayingItem, artworkData: Data?) {
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = [MPMediaItemPropertyTitle: item.title]
        center.playbackState = item.isPlaying ? .playing : .paused
    }

    @MainActor func clear() {
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = nil
        center.playbackState = .stopped
    }

    @MainActor func installRemoteHandlers(_ handler: @escaping @Sendable (NowPlayingCommand) -> Void) {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        _ = center.playCommand.addTarget { _ in
            handler(.play)
            return .success
        }
    }
}
#endif
'''

GREEN_RECOGNIZE_CAPTURE = r'''import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

/// G27 绿样本：RecognizeAudioCaptureLive.swift —— R4 合法：只经 `any RecognitionCaptureSessionPort`
/// 调 begin/end；App 注入的是 `AudioSessionArbiter`（不是具体 AudioSessionLive）。
final class RecognizeAudioCaptureLive: @unchecked Sendable {
    private let session: any RecognitionCaptureSessionPort
    private let diagnostics: (any DiagnosticsPort)?

    init(session: any RecognitionCaptureSessionPort, diagnostics: (any DiagnosticsPort)? = nil) {
        self.session = session
        self.diagnostics = diagnostics
    }

    func start() async throws {
        try await session.beginRecognitionCapture()
    }

    func stop() async {
        await session.endRecognitionCapture()
    }
}
'''

GREEN_PLAYBACK_ENGINE = r'''import Foundation
import JZCore

/// G27 绿样本：PlaybackEngine.swift —— R1/R4 合法：只依赖 `any AudioSessionPort` 与
/// `any NowPlayingPort`（不持有 `AudioOwner`）；`.play` 先 activate 再 play；`.stopAudio` 先清锁屏再 deactivate。
public actor PlaybackEngine: PlaybackControlling {
    private let audio: any AudioPlaying
    private let nowPlaying: any NowPlayingPort
    private let session: any AudioSessionPort

    public init(audio: any AudioPlaying, nowPlaying: any NowPlayingPort,
                session: any AudioSessionPort) {
        self.audio = audio
        self.nowPlaying = nowPlaying
        self.session = session
    }

    public func send(_ event: PlaybackEvent) async {
        switch event {
        case .play:
            await session.activateForPlayback()
            await audio.play()
        case .stopAudio:
            await nowPlaying.clear()
            await session.deactivate()
        default:
            break
        }
    }
}
'''

GREEN_SLEEP_ENGINE = r'''import Foundation
import JZCore

/// G27 绿样本：SleepEngine.swift —— R4 合法：只拿 `any AudioOwnerArbitrating` + `any NowPlayingPort`，
/// 不出现 `AudioSessionPort`；R3 反模式边界：`yieldToMusic()` 无 releaseSession 参数；不写
/// `isSleeping`/`sleepPageVisible`/`onWillStart`；锁屏文案引用 `SleepCopy`（G26 R8）。
actor SleepEngine: SleepServing {
    private let mixer: any SleepMixerPort
    private let assets: any SleepAssetStoring
    private let presets: any SleepPresetStoring
    private let scheduler: any SleepScheduling
    private let arbiter: any AudioOwnerArbitrating
    private let nowPlaying: any NowPlayingPort
    private let diagnostics: (any DiagnosticsPort)?
    private var layers: [SleepLayerState] = []
    private var phase: SleepPhase = .idle
    private var timer: SleepTimerState = .none

    init(mixer: any SleepMixerPort, assets: any SleepAssetStoring,
         presets: any SleepPresetStoring, scheduler: any SleepScheduling,
         arbiter: any AudioOwnerArbitrating, nowPlaying: any NowPlayingPort,
         diagnostics: (any DiagnosticsPort)? = nil) {
        self.mixer = mixer
        self.assets = assets
        self.presets = presets
        self.scheduler = scheduler
        self.arbiter = arbiter
        self.nowPlaying = nowPlaying
        self.diagnostics = diagnostics
    }

    func snapshot() async -> SleepSnapshot {
        SleepSnapshot(categories: SleepCatalog.categories, sounds: SleepCatalog.all,
                      builtInPresets: SleepCatalog.builtInPresets, customPresets: [],
                      layers: layers, levels: [:], phase: phase, timer: timer,
                      assets: .empty, notice: nil)
    }

    func updates() async -> AsyncStream<SleepSnapshot> { AsyncStream { _ in } }
    func start() async {}
    func toggleLayer(_ id: SleepSoundID) async {
        await arbiter.acquire(.sleep)
        await pushNowPlaying()
    }
    func setLevel(_ id: SleepSoundID, _ volume: Float) async {}
    func applyPreset(_ id: SleepPresetID) async {}
    func savePreset(name: String) async -> SleepPresetID? { nil }
    func deletePreset(_ id: SleepPresetID) async {}
    func resetMix() async {}
    func play() async {}
    func pause() async {}
    func setTimer(minutes: Int?) async {}
    func download(_ id: SleepSoundID) async {}
    func downloadCategory(_ category: SleepCategoryID) async {}
    func removeDownload(_ id: SleepSoundID) async {}
    func removeAllDownloads() async {}
    func clearCache() async {}
    func dismissNotice() async {}
    func reconcile() async {}

    /// 被音乐/识曲抢占时调用：只停声保留层/音量，不自行 release（由 arbiter 切 owner）。
    func yieldToMusic() async {
        await mixer.stopAll()
        phase = .paused
        await nowPlaying.clear()
        diagnostics?.record("sleep.yield:music", level: .info)
    }

    private func pushNowPlaying() async {
        let names = layers.map { SleepCatalog.find($0.id)?.name ?? $0.id.rawValue }
        await nowPlaying.update(NowPlayingItem(title: SleepCopy.nowPlayingTitle,
                                               artist: names.isEmpty ? SleepCopy.nowPlayingEmpty
                                                                      : names.joined(separator: " + "),
                                               album: timer.isScheduled ? SleepCopy.nowPlayingTimed
                                                                        : SleepCopy.nowPlayingLoop,
                                               duration: 0, position: 0, isPlaying: true,
                                               artworkURL: nil))
    }
}
'''

GREEN_SLEEP_PORTS = r'''import Foundation
import JZCore

/// G27 绿样本：SleepPorts.swift —— 只有 `SleepMixerPort`/`SleepScheduling`/`SleepAssetStoring` 等；
/// 不出现 `AudioSessionPort`/`AudioOwner`；Feature 只拿 `SleepServing`（快照 + 命令）。
public protocol SleepServing: Sendable {
    func snapshot() async -> SleepSnapshot
    func updates() async -> AsyncStream<SleepSnapshot>
    func start() async
    func toggleLayer(_ id: SleepSoundID) async
    func setLevel(_ id: SleepSoundID, _ volume: Float) async
    func applyPreset(_ id: SleepPresetID) async
    func savePreset(name: String) async -> SleepPresetID?
    func deletePreset(_ id: SleepPresetID) async
    func resetMix() async
    func play() async
    func pause() async
    func setTimer(minutes: Int?) async
    func download(_ id: SleepSoundID) async
    func downloadCategory(_ category: SleepCategoryID) async
    func removeDownload(_ id: SleepSoundID) async
    func removeAllDownloads() async
    func clearCache() async
    func dismissNotice() async
    func reconcile() async
}
'''

GREEN_SLEEP_MODEL = r'''import Foundation
import Observation
import JZCore
import JZDomain

/// G27 绿样本：SleepModel 只读 SleepSnapshot / 发 SleepServing 命令；
/// 不碰 `NowPlayingPort`/`NowPlayingCenter`/`AudioOwner`/`AudioSessionPort`。
@MainActor
@Observable
final class SleepModel {
    private let serving: any SleepServing
    private(set) var snapshot: SleepSnapshot
    var selectedCategory: SleepCategoryID = .nature

    init(serving: any SleepServing, initial: SleepSnapshot) {
        self.serving = serving
        self.snapshot = initial
    }

    func start() async { await serving.start() }
    func reconcile() async { await serving.reconcile() }
    func toggleLayer(_ id: SleepSoundID) async { await serving.toggleLayer(id) }
    func setLevel(_ id: SleepSoundID, _ volume: Float) async { await serving.setLevel(id, volume) }
    func applyPreset(_ id: SleepPresetID) async { await serving.applyPreset(id) }
    func savePreset(name: String) async -> SleepPresetID? { await serving.savePreset(name: name) }
    func deletePreset(_ id: SleepPresetID) async { await serving.deletePreset(id) }
    func resetMix() async { await serving.resetMix() }
    func play() async { await serving.play() }
    func pause() async { await serving.pause() }
    func setTimer(minutes: Int?) async { await serving.setTimer(minutes: minutes) }
    func download(_ id: SleepSoundID) async { await serving.download(id) }
    func downloadCategory(_ category: SleepCategoryID) async { await serving.downloadCategory(category) }
    func removeDownload(_ id: SleepSoundID) async { await serving.removeDownload(id) }
    func removeAllDownloads() async { await serving.removeAllDownloads() }
    func clearCache() async { await serving.clearCache() }
    func dismissNotice() async { await serving.dismissNotice() }
}
'''

GREEN_SLEEP_SCREEN = r'''import SwiftUI
import JZCore
import JZDomain
import JZUI

/// G27 绿样本：SleepScreen 只读 model.snapshot、引用 SleepCopy；不碰 NowPlaying/AudioOwner/会话。
struct SleepScreen: View {
    @Bindable var model: SleepModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                Text(SleepCopy.presetsTitle)
                if model.snapshot.layers.isEmpty == false {
                    Text(SleepCopy.mixBarPlaying(model.snapshot.layers.count))
                        .accessibilityIdentifier("sleep.mixbar.title")
                }
                Text(SleepCopy.footerUsage(downloaded: model.snapshot.assets.downloaded.count,
                                           localBytes: model.snapshot.assets.downloadBytes,
                                           cacheBytes: model.snapshot.assets.cacheBytes))
                    .accessibilityIdentifier("sleep.footer.downloaded")
                Button(SleepCopy.timerButton) {
                    Task { await model.reconcile() }
                }
                .accessibilityIdentifier("sleep.timer.button")
            }
            .padding(Spacing.m)
        }
        .accessibilityIdentifier("screen.sleep")
        .task { await model.start() }
    }
}
'''

GREEN_SIDEBAR = r'''import SwiftUI
import JZCore
import JZUI

/// G27 绿样本：SidebarOverlay 不碰 NowPlaying/AudioOwner/会话；文案只引 SleepCopy。
struct SidebarOverlay: View {
    let onOpenSleep: () -> Void
    let onClose: () -> Void

    var body: some View {
        ZStack(alignment: .leading) {
            Color.black.opacity(0.45)
                .accessibilityIdentifier("sidebar.scrim")
                .onTapGesture { onClose() }
            VStack(alignment: .leading, spacing: Spacing.l) {
                Text(SleepCopy.sidebarBrand)
                    .accessibilityIdentifier("sidebar.brand")
                Text(SleepCopy.sidebarTagline)
                Button(action: onOpenSleep) {
                    VStack(alignment: .leading) {
                        Text(SleepCopy.sidebarEntryTitle)
                        Text(SleepCopy.sidebarEntrySubtitle)
                    }
                }
                .accessibilityIdentifier("sidebar.sleep.entry")
            }
            .accessibilityIdentifier("sidebar.panel")
        }
    }
}
'''

GREEN_APP_CONTAINER = r'''import Foundation
import JZCore
import JZDomain
import JZFeatures
import JZNetwork
import JZPlatform
import JZAudio

/// G27 绿样本：App 组合根合法构造 `NowPlayingCenter(` / `AudioSessionLive(` / `AudioSessionArbiter(`，
/// `AudioOwner`/`NowPlayingPort`/`AudioSessionPort` 类型合法；`wireAudioOwners()` 调 `registerYielder(`。
struct AudioWiring {
    let nowPlaying: NowPlayingCenter
    let session: AudioSessionLive
    let arbiter: AudioSessionArbiter
    let playback: PlaybackEngine
}

extension AppContainer {
    static func makeAudioWiring(diagnostics: any DiagnosticsPort,
                                audio: any AudioPlaying) async -> AudioWiring {
        let nowPlaying = NowPlayingCenter(diagnostics: diagnostics)
        let session = AudioSessionLive(diagnostics: diagnostics)
        let arbiter = AudioSessionArbiter(session: session, capture: session,
                                          nowPlaying: nowPlaying, diagnostics: diagnostics)
        let playback = PlaybackEngine(audio: audio,
                                      nowPlaying: arbiter.nowPlayingPort(for: .music),
                                      session: arbiter)
        return AudioWiring(nowPlaying: nowPlaying, session: session,
                           arbiter: arbiter, playback: playback)
    }

    /// 让位链只注册一次：music→pause、sleep→yieldToMusic()、recognize→cancel。
    func wireAudioOwners() async {
        let playback = self.playback
        let sleepEngine = sleep.engine
        await audioOwners.registerYielder(.music) { [weak playback] in
            await playback?.send(.command(.pause))
        }
        await audioOwners.registerYielder(.sleep) { [weak sleepEngine] in
            await sleepEngine?.yieldToMusic()
        }
        let owners: [AudioOwner] = [.music, .sleep, .recognize]
        _ = owners
    }
}
'''

GREEN_APP_SLEEP_WIRING = r'''import Foundation
import JZCore
import JZDomain
import JZFeatures
import JZNetwork
import JZPlatform
import JZAudio

/// G27 绿样本：AppContainer+Sleep.swift —— 组合根注入 arbiter + `nowPlayingPort(for: .sleep)`；
/// 只换外部端口；真实 SleepEngine/arbiter/PlaybackEngine 不换；不碰 AVAudioSession。
extension AppContainer {
    @MainActor
    static func makeSleepServices(demo: Bool,
                                  arbiter: AudioSessionArbiter,
                                  diagnostics: any DiagnosticsPort,
                                  factory: FeatureFactory) -> SleepWiring {
        let source: any SleepSourceAdapting
        let mixer: any SleepMixerPort
        #if DEBUG
        if demo {
            source = DemoSleepSource()
            mixer = DemoSleepMixer()
        } else {
            source = SleepSourceAdapter()
            mixer = SleepMixerLive(diagnostics: diagnostics)
        }
        #else
        source = SleepSourceAdapter()
        mixer = SleepMixerLive(diagnostics: diagnostics)
        #endif
        let engine = SleepEngine(mixer: mixer, assets: DemoSleepAssetStore(),
                                 presets: SleepPresetStore(files: files),
                                 scheduler: SleepSchedulerLive(),
                                 arbiter: arbiter,
                                 nowPlaying: arbiter.nowPlayingPort(for: .sleep),
                                 diagnostics: diagnostics, clock: Date.init)
        let model = factory.makeSleepModel(serving: engine)
        return SleepWiring(engine: engine, model: model, mixer: mixer, source: source)
    }
}
'''

GREEN_DEMO_SLEEP = r'''#if DEBUG
import Foundation
import JZCore
import JZDomain

/// G27 绿样本：DemoSleep 只替换外部端口；不碰 AVAudioSession/NowPlayingCenter/AudioOwner。
enum DemoSleepScenario: Equatable, Sendable {
    case normal
    case offline
    case sourceFail
    case downloadFail

    static func resolve(environment: [String: String] = ProcessInfo.processInfo.environment) -> DemoSleepScenario {
        if environment["JZ_SLEEP_OFFLINE"] == "1" { return .offline }
        if environment["JZ_SLEEP_SOURCE_FAIL"] == "1" { return .sourceFail }
        if environment["JZ_SLEEP_DOWNLOAD_FAIL"] == "1" { return .downloadFail }
        return .normal
    }
}

actor DemoSleepMixer: SleepMixerPort {
    func load(_ sound: SleepSound, from url: URL) async throws(AppFailure) { _ = url }
    func play(_ id: SleepSoundID, volume: Float) async throws(AppFailure) {}
    func setVolume(_ id: SleepSoundID, volume: Float) async {}
    func stop(_ id: SleepSoundID) async {}
    func stopAll() async {}
    func pauseAll() async {}
    func resumeAll() async throws(AppFailure) {}
    func events() async -> AsyncStream<SleepMixerEvent> { AsyncStream { _ in } }
}

struct DemoSleepSource: SleepSourceAdapting {
    func url(for sound: SleepSound) throws(AppFailure) -> URL {
        URL(fileURLWithPath: "/tmp/jz-demo-sleep/\(sound.id.rawValue).\(sound.fileExtension)")
    }
}

final class DemoSleepAssetStore: SleepAssetStoring, @unchecked Sendable {
    func status() async -> SleepAssetStatus { .empty }
    func refresh() async -> SleepAssetStatus { .empty }
    func changes() async -> AsyncStream<SleepAssetStatus> { AsyncStream { _ in } }
    func playableFile(for sound: SleepSound) async throws(AppFailure) -> URL {
        URL(fileURLWithPath: "/tmp/jz-demo-sleep/\(sound.id.rawValue).\(sound.fileExtension)")
    }
    func download(_ sound: SleepSound) async -> Result<Void, AppFailure> { .success(()) }
    func downloadCategory(_ category: SleepCategoryID) async -> [SleepSoundID: AppFailure] { [:] }
    func removeDownload(_ id: SleepSoundID) async {}
    func removeAllDownloads() async {}
    func clearCache() async {}
}
#endif
'''

GREEN_APP_ENTRY = r'''import SwiftUI
import JZCore
import JZDomain
import JZFeatures

/// G27 绿样本：JZMusicApp.task 首步 `wireAudioOwners()`（在 playback.start() 前）；App 可构造全部单件。
@main
struct JZMusicApp: App {
    @State private var container = AppContainer()

    var body: some Scene {
        WindowGroup {
            RootShellView(container: container)
                .task {
                    await container.wireAudioOwners()
                    await container.start()
                }
        }
    }
}
'''

GREEN_UITESTS = r'''import XCTest

/// G27 越界绿样本：UITests 不扫描（fake/conformance/AVAudioSession/isSleeping/NowPlayingCenter 均不红）。
final class SleepUITests: XCTestCase {
    func testProbe() {
        let name = "JZ_SLEEP_OFFLINE"
        let center = NowPlayingCenter()
        _ = center
        let flag = isSleeping
        _ = (name, flag)
    }
}
'''

GREEN_TESTS = r'''import XCTest
import AVFoundation
import JZCore
import JZDomain

/// G27 越界绿样本：Tests 不扫描（fake AudioSessionPort/NowPlayingPort/AudioOwnerArbitrating、
/// AVAudioSession.setCategory/setActive、AudioOwner、AudioSessionArbiter(、AudioSessionLive(、registerYielder(）。
final class FakeAudioSession: AudioSessionPort, @unchecked Sendable {
    func activateForPlayback() async {}
    func deactivate() async {}
    func allowMixing(_ allowed: Bool) async {}
}

final class FakeNowPlaying: NowPlayingPort, @unchecked Sendable {
    func update(_ item: NowPlayingItem) async {}
    func clear() async {}
    func commands() async -> AsyncStream<NowPlayingCommand> { AsyncStream { _ in } }
}

actor FakeArbiter: AudioOwnerArbitrating {
    func acquire(_ owner: AudioOwner) async {}
    func release(_ owner: AudioOwner) async {}
    func currentOwner() async -> AudioOwner? { nil }
    func registerYielder(_ owner: AudioOwner, _ handler: @escaping @Sendable () async -> Void) async {}
}

final class AudioOwnerProbeTests: XCTestCase {
    func testProbe() async throws {
        try AVAudioSession.sharedInstance().setCategory(.playback)
        try AVAudioSession.sharedInstance().setActive(true)
        let owner = AudioOwner.sleep
        let live = AudioSessionLive()
        let arbiter = AudioSessionArbiter(session: live, capture: live,
                                          nowPlaying: FakeNowPlaying(), diagnostics: nil)
        await arbiter.registerYielder(owner) {}
        let center = NowPlayingCenter()
        _ = center
        let flag = isSleeping
        _ = (owner, flag)
        try await arbiter.beginRecognitionCapture()
        await arbiter.endRecognitionCapture()
    }
}
'''

GREEN_COMMENTS_STRINGS = r'''import Foundation
import JZCore
import JZDomain

// G27 注释/字符串边界：这些 token 只出现在注释或字符串里，判去注释去字符串的代码时不算违规。
// AVAudioSession / setCategory / setActive / isSleeping / sleepPageVisible / onWillStart /
// NowPlayingCenter( / MPNowPlayingInfoCenter / AudioOwner / AudioSessionPort / AudioOwnerArbitrating /
// registerYielder( / beginRecognitionCapture / yieldToMusic(releaseSession / SleepAudioEngine.shared

enum SleepCommentsProbe {
    static let a = "AVAudioSession"
    static let b = "setCategory"
    static let c = "setActive"
    static let d = "isSleeping"
    static let e = "NowPlayingCenter("
    static let f = "AudioOwner"
    static let g = "AudioSessionPort"
    static let h = "AudioOwnerArbitrating"
    static let i = "beginRecognitionCapture"
    static let j = "yieldToMusic(releaseSession: true)"
    static let k = "SleepAudioEngine.shared"
    static let l = "MPRemoteCommandCenter"

    /* 块注释里的同形文本也不算：
       actor Fake: AudioOwnerArbitrating { }
       try AVAudioSession.sharedInstance().setCategory(.playback)
    */
}
'''

GREEN_OTHERS = r'''import Foundation
import JZCore
import JZDomain

/// G27 绿样本：其它 Domain 文件（非 Sleep）可合法使用 NowPlayingPort / AudioSessionPort 类型；
/// 不出现 AudioOwner、不构造 NowPlayingCenter/AudioSessionLive/AudioSessionArbiter。
enum PlaybackWiringProbe {
    static func describe(nowPlaying: any NowPlayingPort, session: any AudioSessionPort) -> String {
        _ = nowPlaying
        _ = session
        return "ok"
    }
}
'''

GREEN_FILES: dict[str, str] = {
    f"{DOMAIN_AUDIO}/AudioOwner.swift": GREEN_OWNER_PROTOCOL,
    f"{DOMAIN}/Ports.swift": GREEN_PORTS,
    f"{DOMAIN_AUDIO}/AudioSessionArbiter.swift": GREEN_ARBITER,
    f"{DOMAIN_AUDIO}/AudioSessionArbiter+NowPlaying.swift": GREEN_ARBITER_NOWPLAYING,
    f"{DOMAIN_AUDIO}/PlaybackWiringProbe.swift": GREEN_OTHERS,
    f"{AUDIO}/AudioSessionLive.swift": GREEN_AUDIO_SESSION_LIVE,
    f"{AUDIO}/AudioSessionObserver.swift": GREEN_AUDIO_OBSERVER,
    f"{AUDIO}/NowPlayingCenter.swift": GREEN_NOWPLAYING_CENTER,
    f"{AUDIO}/NowPlayingSystem.swift": GREEN_NOWPLAYING_SYSTEM,
    f"{AUDIO_RECOGNIZE}/RecognizeAudioCaptureLive.swift": GREEN_RECOGNIZE_CAPTURE,
    f"{DOMAIN_PLAYBACK}/PlaybackEngine.swift": GREEN_PLAYBACK_ENGINE,
    f"{DOMAIN_SLEEP}/SleepEngine.swift": GREEN_SLEEP_ENGINE,
    f"{DOMAIN_SLEEP}/SleepPorts.swift": GREEN_SLEEP_PORTS,
    f"{FEATURES_SLEEP}/SleepModel.swift": GREEN_SLEEP_MODEL,
    f"{FEATURES_SLEEP}/SleepScreen.swift": GREEN_SLEEP_SCREEN,
    f"{FEATURES_SHELL}/SidebarOverlay.swift": GREEN_SIDEBAR,
    f"{APP}/AppContainer.swift": GREEN_APP_CONTAINER,
    f"{APP}/AppContainer+Sleep.swift": GREEN_APP_SLEEP_WIRING,
    f"{APP}/DemoSleep.swift": GREEN_DEMO_SLEEP,
    f"{APP}/JZMusicApp.swift": GREEN_APP_ENTRY,
    f"{UITESTS}/SleepUITests.swift": GREEN_UITESTS,
    f"{TESTS}/AudioOwnerProbeTests.swift": GREEN_TESTS,
    f"{DOMAIN_SLEEP}/SleepCommentsProbe.swift": GREEN_COMMENTS_STRINGS,
}

# ---------------------------------------------------------------------------
# 红样本源码
# ---------------------------------------------------------------------------

RED_R1_SECOND_ARBITER = r'''import Foundation
import JZCore
import JZDomain

// G27 红样本：Domain/Sleep 里另起第二套 AudioOwnerArbitrating（R1）。
actor SleepSecondArbiter: AudioOwnerArbitrating {
    private var owner: AudioOwner?

    func acquire(_ owner: AudioOwner) async { self.owner = owner }
    func release(_ owner: AudioOwner) async { if self.owner == owner { self.owner = nil } }
    func currentOwner() async -> AudioOwner? { owner }
    func registerYielder(_ owner: AudioOwner,
                         _ handler: @escaping @Sendable () async -> Void) async {}
}
'''

RED_R1_ARBITER_CTOR_NET = r'''import Foundation
import JZCore
import JZDomain

// G27 红样本：Network 层构造 AudioSessionArbiter（R1）。
enum SleepArbiterProbe {
    static func make(_ session: any AudioSessionPort) -> AudioSessionArbiter {
        AudioSessionArbiter(session: session, capture: session,
                            nowPlaying: PlaybackWiringProbeStub(), diagnostics: nil)
    }
}
'''

RED_R1_SESSION_PORT_OTHER = r'''import Foundation
import JZCore
import JZDomain

// G27 红样本：Domain/Audio 另一文件另起一个 AudioSessionPort conformance（R1）。
final class OtherSessionPort: AudioSessionPort, @unchecked Sendable {
    func activateForPlayback() async {}
    func deactivate() async {}
    func allowMixing(_ allowed: Bool) async {}
}
'''

RED_R1_FEATURE_SESSION_FAKE = r'''import Foundation
import JZCore
import JZDomain

// G27 红样本：Features 自己造 AudioSessionPort fake（R1 conformance + R4 AudioSessionPort，双报）。
final class SleepSessionFake: AudioSessionPort, @unchecked Sendable {
    func activateForPlayback() async {}
    func deactivate() async {}
    func allowMixing(_ allowed: Bool) async {}
}
'''

RED_R1_SESSION_LIVE_CTOR_FEATURES = r'''import Foundation
import JZCore
import JZDomain
import JZAudio

// G27 红样本：Features 直接构造 AudioSessionLive（R1）。
enum SleepSessionProbe {
    static func make() -> AudioSessionLive { AudioSessionLive(diagnostics: nil) }
}
'''

RED_R1_SESSION_LIVE_CTOR_AUDIO_SLEEP = r'''import Foundation
import JZCore
import JZDomain
import JZAudio

// G27 红样本：JZAudio/Sleep 里自己造 AudioSessionLive（R1）。
enum SleepAudioSessionProbe {
    static func make() -> AudioSessionLive { AudioSessionLive(diagnostics: nil) }
}
'''

RED_R1_YIELDER_FEATURES = r'''import Foundation
import JZCore
import JZDomain

// G27 红样本：Features 自己注册 yielder（R1）。
enum SleepYielderProbe {
    static func wire(_ arbiter: any AudioOwnerArbitrating) async {
        await arbiter.registerYielder(.sleep) { }
    }
}
'''

RED_R1_EXPLICIT_INIT = r'''import Foundation
import JZCore
import JZDomain

// G27 红样本：显式 `.init(` 别名构造（R1）。
enum SleepInitProbe {
    static func make(_ session: any AudioSessionPort) -> AudioSessionArbiter {
        AudioSessionArbiter.init(session: session, capture: session,
                                 nowPlaying: PlaybackWiringProbeStub(), diagnostics: nil)
    }

    static func live() -> AudioSessionLive {
        AudioSessionLive.init(diagnostics: nil)
    }
}
'''

RED_R2_SLEEP_MIXER_SESSION = r'''import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

// G27 红样本：SleepMixer 自己配 session（R2；旧版 sleep 配 session 的历史债）。
@MainActor
final class SleepMixerLive: SleepMixerPort {
    func start() async {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback)
        try? session.setActive(true)
    }

    func load(_ sound: SleepSound, from url: URL) async throws(AppFailure) {}
    func play(_ id: SleepSoundID, volume: Float) async throws(AppFailure) {}
    func setVolume(_ id: SleepSoundID, volume: Float) async {}
    func stop(_ id: SleepSoundID) async {}
    func stopAll() async {}
    func pauseAll() async {}
    func resumeAll() async throws(AppFailure) {}
    func events() async -> AsyncStream<SleepMixerEvent> { AsyncStream { _ in } }
}
'''

RED_R2_DOMAIN_SESSION = r'''import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

// G27 红样本：Domain/Sleep 直接拿 AVAudioSession 并 setCategory/setActive（R2）。
enum SleepEngineProbe {
    static func configure() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback)
        try? session.setActive(true)
    }
}
'''

RED_R2_FEATURES_SESSION = r'''import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

// G27 红样本：Features/Sleep 碰 AVAudioSession + setActive（R2）。
enum SleepFeatureSessionProbe {
    static func resume() {
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(true)
    }
}
'''

RED_R2_OBSERVER_CONFIG = r'''import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

// G27 红样本：Observer 可以读 AVAudioSession 通知，但不得 setCategory/setActive（R2）。
final class SleepSessionObserver: @unchecked Sendable {
    func configure() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback)
        try? session.setActive(true)
    }
}
'''

RED_R2_AUDIO_PORT_LIVE = r'''import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

// G27 红样本：JZAudio/AudioPortLive.swift 出现 AVAudioSession（R2 只许 AudioSessionLive/Observer）。
enum AudioPortProbe {
    static func route() -> AVAudioSession {
        AVAudioSession.sharedInstance()
    }
}
'''

RED_R2_APP_SESSION = r'''#if DEBUG
import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

// G27 红样本：App/DemoSleep 自己配 session（R2）。
enum DemoSleepSessionProbe {
    static func configure() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback)
    }
}
#endif
'''

RED_R2_PLAYBACK_CONFIG = r'''import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

// G27 红样本：PlaybackEngine 自己 setActive（R2 只许 AudioSessionLive 配置）。
actor PlaybackEngine: PlaybackControlling {
    func forceActive() {
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    func send(_ event: PlaybackEvent) async {}
}
'''

RED_R3_FEATURE_NOWPLAYING = r'''import Foundation
import JZCore
import JZDomain

// G27 红样本：Features 自己构造 NowPlayingCenter 并持有 NowPlayingPort（R3，计数 2）。
enum SleepNowPlayingProbe {
    static func make() -> any NowPlayingPort {
        let center = NowPlayingCenter()
        return center
    }
}
'''

RED_R3_DOMAIN_CTOR = r'''import Foundation
import JZCore
import JZDomain

// G27 红样本：Domain/Sleep 构造 NowPlayingCenter（R3 类型规则）。
enum SleepEngineProbe {
    static func make() -> NowPlayingCenter {
        NowPlayingCenter()
    }
}
'''

RED_R3_AUDIO_OTHER_CTOR = r'''import Foundation
import JZCore
import JZDomain

// G27 红样本：JZAudio/Sleep 里另造 NowPlayingCenter（R3 构造规则；类型规则放行 JZAudio，构造不放过）。
enum SleepMixerNowPlayingProbe {
    static func make() -> NowPlayingCenter {
        NowPlayingCenter()
    }
}
'''

RED_R3_MP_FEATURES = r'''import Foundation
import JZCore
import JZDomain
#if canImport(MediaPlayer)
import MediaPlayer
#endif

// G27 红样本：Features 直接碰 MPNowPlayingInfoCenter（R3）。
enum SleepMPProbe {
    static func write() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }
}
'''

RED_R3_MP_AUDIO_SLEEP = r'''import Foundation
import JZCore
import JZDomain
#if canImport(MediaPlayer)
import MediaPlayer
#endif

// G27 红样本：JZAudio/Sleep 直接碰 MPRemoteCommandCenter（R3 只许 NowPlayingSystem.swift）。
enum SleepRemoteProbe {
    static func install() {
        _ = MPRemoteCommandCenter.shared()
    }
}
'''

RED_R3_MP_IN_CENTER = r'''import Foundation
import JZCore
import JZDomain
#if canImport(MediaPlayer)
import MediaPlayer
#endif

// G27 红样本：NowPlayingCenter.swift 自己碰 MPNowPlayingInfoCenter（R3 只许 NowPlayingSystem.swift）。
public final class NowPlayingCenter: NowPlayingPort, @unchecked Sendable {
    public func update(_ item: NowPlayingItem) async {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [MPMediaItemPropertyTitle: item.title]
    }
    public func clear() async {}
    public func commands() async -> AsyncStream<NowPlayingCommand> { AsyncStream { _ in } }
}
'''

RED_R3_SECOND_PORT_CONFORMANCE = r'''import Foundation
import JZCore
import JZDomain

// G27 红样本：Domain/Sleep 另造 NowPlayingPort conformance（R3）。
struct SleepSecondNowPlaying: NowPlayingPort {
    func update(_ item: NowPlayingItem) async {}
    func clear() async {}
    func commands() async -> AsyncStream<NowPlayingCommand> { AsyncStream { _ in } }
}
'''

RED_R3_APP_PORT_CONFORMANCE = r'''import Foundation
import JZCore
import JZDomain

// G27 红样本：App 另造 NowPlayingPort conformance（R3 只许 NowPlayingCenter/AudioSessionArbiter*）。
struct DemoNowPlaying: NowPlayingPort {
    func update(_ item: NowPlayingItem) async {}
    func clear() async {}
    func commands() async -> AsyncStream<NowPlayingCommand> { AsyncStream { _ in } }
}
'''

RED_R3_ANTIPATTERNS = r'''import Foundation
import JZCore
import JZDomain

// G27 红样本：5 个反模式一次计数 5（R3）。
enum SleepEngineProbe {
    static var isSleeping = false
    static var sleepPageVisible = false
    static var onWillStart: (() -> Void)?

    static func yield() {
        yieldToMusic(releaseSession: true)
    }

    static var legacy: AnyObject { SleepAudioEngine.shared }
}
'''

RED_R3_ANTIPATTERN_FEATURES = r'''import Foundation
import JZCore
import JZDomain

// G27 红样本：Features 用 isSleeping 跨模块标志（R3）。
enum SleepFeatureProbe {
    static var isSleeping = false
}
'''

RED_R3_ANTIPATTERN_APP = r'''import Foundation
import JZCore
import JZDomain

// G27 红样本：App 用 onWillStart 回调绕过仲裁（R3）。
enum DemoAudioProbe {
    static var onWillStart: (() -> Void)?
}
'''

RED_R4_FEATURE_OWNER = r'''import Foundation
import JZCore
import JZDomain

// G27 红样本：Features 读/传 AudioOwner（R4）。
enum SleepFeatureOwnerProbe {
    static func owner() -> AudioOwner { .sleep }
}
'''

RED_R4_CORE_OWNER = r'''import Foundation

// G27 红样本：JZCore 引用 AudioOwner（R4 只许 Domain/Audio、Domain/Sleep、App、JZAudio）。
enum SleepRulesProbe {
    static let owner: AudioOwner = .sleep
}
'''

RED_R4_NETWORK_OWNER = r'''import Foundation
import JZCore
import JZDomain

// G27 红样本：JZNetwork 引用 AudioOwner（R4）。
enum SleepSourceOwnerProbe {
    static let owner: AudioOwner = .sleep
}
'''

RED_R4_CAPTURE_CALL_FEATURES = r'''import Foundation
import JZCore
import JZDomain

// G27 红样本：Features 直接开始/结束识曲采集会话（R4，计数 2）。
enum SleepCaptureProbe {
    static func probe(_ session: any RecognitionCaptureSessionPort) async throws {
        try await session.beginRecognitionCapture()
        await session.endRecognitionCapture()
    }
}
'''

RED_R4_CAPTURE_CALL_SLEEP_ENGINE = r'''import Foundation
import JZCore
import JZDomain

// G27 红样本：SleepEngine 直接调 beginRecognitionCapture（R4）。
actor SleepEngine: SleepServing {
    private let capture: any RecognitionCaptureSessionPort

    func snapshot() async -> SleepSnapshot { fatalError() }
    func updates() async -> AsyncStream<SleepSnapshot> { AsyncStream { _ in } }
    func start() async {}
    func toggleLayer(_ id: SleepSoundID) async {}
    func setLevel(_ id: SleepSoundID, _ volume: Float) async {}
    func applyPreset(_ id: SleepPresetID) async {}
    func savePreset(name: String) async -> SleepPresetID? { nil }
    func deletePreset(_ id: SleepPresetID) async {}
    func resetMix() async {}
    func play() async {}
    func pause() async {}
    func setTimer(minutes: Int?) async {}
    func download(_ id: SleepSoundID) async {}
    func downloadCategory(_ category: SleepCategoryID) async {}
    func removeDownload(_ id: SleepSoundID) async {}
    func removeAllDownloads() async {}
    func clearCache() async {}
    func dismissNotice() async {}
    func reconcile() async {}

    func probe() async throws {
        try await capture.beginRecognitionCapture()
    }
}
'''

RED_R4_CAPTURE_CALL_APP = r'''import Foundation
import JZCore
import JZDomain

// G27 红样本：App 直接调 endRecognitionCapture（R4 只许 capture live/arbiter/AudioSessionLive）。
enum DemoCaptureProbe {
    static func stop(_ session: any RecognitionCaptureSessionPort) async {
        await session.endRecognitionCapture()
    }
}
'''

RED_R4_SESSION_PORT_SLEEP = r'''import Foundation
import JZCore
import JZDomain

// G27 红样本：SleepEngine 持 AudioSessionPort（R4；只许 AudioOwnerArbitrating）。
actor SleepEngine: SleepServing {
    private let session: any AudioSessionPort

    func snapshot() async -> SleepSnapshot { fatalError() }
    func updates() async -> AsyncStream<SleepSnapshot> { AsyncStream { _ in } }
    func start() async {}
    func toggleLayer(_ id: SleepSoundID) async {}
    func setLevel(_ id: SleepSoundID, _ volume: Float) async {}
    func applyPreset(_ id: SleepPresetID) async {}
    func savePreset(name: String) async -> SleepPresetID? { nil }
    func deletePreset(_ id: SleepPresetID) async {}
    func resetMix() async {}
    func play() async {}
    func pause() async {}
    func setTimer(minutes: Int?) async {}
    func download(_ id: SleepSoundID) async {}
    func downloadCategory(_ category: SleepCategoryID) async {}
    func removeDownload(_ id: SleepSoundID) async {}
    func removeAllDownloads() async {}
    func clearCache() async {}
    func dismissNotice() async {}
    func reconcile() async {}
}
'''

RED_R4_SESSION_PORT_FEATURES = r'''import Foundation
import JZCore
import JZDomain

// G27 红样本：Features 持 AudioSessionPort（R4）。
enum SleepFeatureSessionProbe {
    static func probe(_ session: any AudioSessionPort) async {
        await session.activateForPlayback()
    }
}
'''

RED_ESC_R1_INVALID = r'''import Foundation
import JZCore
import JZDomain

// G27 R1 逃逸无效形态：裸标记/上一行/块注释/其它闸/声明行与 token 行错位。
actor BadArbiterA: AudioOwnerArbitrating { // gate-g27-ok
    func acquire(_ owner: AudioOwner) async {}
    func release(_ owner: AudioOwner) async {}
    func currentOwner() async -> AudioOwner? { nil }
    func registerYielder(_ owner: AudioOwner, _ handler: @escaping @Sendable () async -> Void) async {}

    func acquire2() async { await registerYielder(.sleep) { } // gate-g27-ok
    }

actor BadArbiterStatic: AudioOwnerArbitrating /* // gate-g27-ok 块注释 */
{ }

// gate-g27-ok 上一行
actor BadArbiterPrev: AudioOwnerArbitrating { }

actor BadArbiterOther: AudioOwnerArbitrating { // gate-g26-ok 其它闸
}

// 标记在声明行，token 在下一行：仍应红（报在 token 行）。
actor BadArbiterMulti // gate-g27-ok 声明行标记
    : AudioOwnerArbitrating {
}
'''

RED_ESC_R2_INVALID = r'''import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

// G27 R2 逃逸无效形态。
enum BadSessionProbe {
    static func a() {
        let aSession = AVAudioSession.sharedInstance() // gate-g27-ok
    }
    static func b() {
        // gate-g27-ok 上一行
        let bSession = AVAudioSession.sharedInstance()
    }
    static func c() {
        let cSession = AVAudioSession.sharedInstance() /* // gate-g27-ok 块注释 */
    }
    static func d() {
        let dSession = AVAudioSession.sharedInstance() // gate-g25-ok 其它闸
    }
}
'''

RED_ESC_R3_INVALID = r'''import Foundation
import JZCore
import JZDomain

// G27 R3 逃逸无效形态（isSleeping / sleepPageVisible 反模式）。
enum BadAntiProbe {
    static var a = isSleeping // gate-g27-ok
    // gate-g27-ok 上一行
    static var b = isSleeping
    static var c = sleepPageVisible /* // gate-g27-ok 块注释 */
    static var d = sleepPageVisible // gate-g24-ok 其它闸
}
'''

RED_ESC_R4_INVALID = r'''import Foundation
import JZCore
import JZDomain

// G27 R4 逃逸无效形态（Features 里的 AudioOwner）。
enum BadOwnerProbe {
    static let a: AudioOwner = .sleep // gate-g27-ok
    // gate-g27-ok 上一行
    static let b: AudioOwner = .sleep
    static let c: AudioOwner = .sleep /* // gate-g27-ok 块注释 */
    static let d: AudioOwner = .sleep // gate-g26-ok 其它闸
}
'''

GREEN_ESC_R1 = r'''import Foundation
import JZCore
import JZDomain

// G27 同行逃逸绿样本：R1（conformance/ctor/yielder）。
actor EscapeArbiter: AudioOwnerArbitrating { // gate-g27-ok 验收探针，M7 收口删除
    func acquire(_ owner: AudioOwner) async {}
    func release(_ owner: AudioOwner) async {}
    func currentOwner() async -> AudioOwner? { nil }
    func registerYielder(_ owner: AudioOwner, _ handler: @escaping @Sendable () async -> Void) async {}
}

final class EscapeSession: AudioSessionPort { // gate-g27-ok 验收探针，M7 收口删除
    func activateForPlayback() async {}
    func deactivate() async {}
    func allowMixing(_ allowed: Bool) async {}
}

enum EscapeCtorProbe {
    static func make(_ session: any AudioSessionPort) -> AudioSessionArbiter { // gate-g27-ok 验收探针，M7 收口删除
        AudioSessionArbiter(session: session, capture: session, // gate-g27-ok 验收探针，M7 收口删除
                            nowPlaying: PlaybackWiringProbeStub(), diagnostics: nil)
    }

    static func live() -> AudioSessionLive {
        AudioSessionLive(diagnostics: nil) // gate-g27-ok 验收探针，M7 收口删除
    }

    static func wire(_ arbiter: any AudioOwnerArbitrating) async {
        await arbiter.registerYielder(.sleep) { } // gate-g27-ok 验收探针，M7 收口删除
    }
}
'''

GREEN_ESC_R2 = r'''import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

// G27 同行逃逸绿样本：R2（AVAudioSession + setCategory + setActive）。
enum EscapeSessionProbe {
    static func configure() {
        let session = AVAudioSession.sharedInstance() // gate-g27-ok 验收探针，M7 收口删除
        try? session.setCategory(.playback) // gate-g27-ok 验收探针，M7 收口删除
        try? session.setActive(true) // gate-g27-ok 验收探针，M7 收口删除
    }
}
'''

GREEN_ESC_R3 = r'''import Foundation
import JZCore
import JZDomain
#if canImport(MediaPlayer)
import MediaPlayer
#endif

// G27 同行逃逸绿样本：R3（isSleeping / NowPlayingCenter / MP / 反模式 / NowPlayingPort conformance）。
enum EscapeNowPlayingProbe {
    static var isSleeping = false // gate-g27-ok 验收探针，M7 收口删除
    static var onWillStart: (() -> Void)? // gate-g27-ok 验收探针，M7 收口删除

    static func make() -> NowPlayingCenter { // gate-g27-ok 验收探针，M7 收口删除
        NowPlayingCenter() // gate-g27-ok 验收探针，M7 收口删除
    }

    static func write() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil // gate-g27-ok 验收探针，M7 收口删除
    }
}

struct EscapePort: NowPlayingPort { // gate-g27-ok 验收探针，M7 收口删除
    func update(_ item: NowPlayingItem) async {}
    func clear() async {}
    func commands() async -> AsyncStream<NowPlayingCommand> { AsyncStream { _ in } }
}
'''

GREEN_ESC_R4 = r'''import Foundation
import JZCore
import JZDomain

// G27 同行逃逸绿样本：R4（AudioOwner / freeze capture / AudioSessionPort）。
enum EscapeOwnerProbe {
    static let owner: AudioOwner = .sleep // gate-g27-ok 验收探针，M7 收口删除

    static func capture(_ session: any RecognitionCaptureSessionPort) async throws {
        try await session.beginRecognitionCapture() // gate-g27-ok 验收探针，M7 收口删除
        await session.endRecognitionCapture() // gate-g27-ok 验收探针，M7 收口删除
    }

    static let port: any AudioSessionPort? = nil // gate-g27-ok 验收探针，M7 收口删除
    static let yieldOwner: AudioOwner = .sleep // gate-g27-ok 验收探针，M7 收口删除
}
'''

# ---------------------------------------------------------------------------
# 考试执行
# ---------------------------------------------------------------------------

def _force_utf8() -> None:
    for stream in (sys.stdout, sys.stderr):
        try:
            stream.reconfigure(encoding="utf-8", errors="replace")  # type: ignore[attr-defined]
        except Exception:
            pass


def _run(root: Path) -> tuple[int, str]:
    proc = subprocess.run(
        [sys.executable, str(GATE), "--root", str(root)],
        capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=120,
    )
    return proc.returncode, proc.stdout + proc.stderr


def _write(root: Path, rel: str, text: str) -> None:
    path = root / rel
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8")


def _line_of(text: str, needle: str) -> int:
    return text.count("\n", 0, text.index(needle)) + 1


def _at(rel: str, sample: str, needle: str) -> str:
    """期望的 `path:line: [G27]` 位置串。"""
    return f"{rel}:{_line_of(sample, needle)}: [G27]"


STATS = {"red": 0, "green": 0}


def _check_red_tree(failures: list[str], name: str, files: dict[str, str],
                    needles: list[str], expect_count: int | None = None,
                    must_contain: list[str] | None = None) -> None:
    STATS["red"] += 1
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        for rel, sample in files.items():
            _write(root, rel, sample)
        code, out = _run(root)
        if code != 1:
            failures.append(f"{name} 没红：exit={code}\n{out[:900]}")
            return
        for needle in needles:
            if needle not in out:
                failures.append(f"{name} 抓错位置/消息，缺 {needle}\n{out[:900]}")
        for token in must_contain or []:
            if token not in out:
                failures.append(f"{name} 输出缺少 {token}\n{out[:900]}")
        if expect_count is not None:
            actual = out.count(": [G27]")
            if actual != expect_count:
                failures.append(f"{name} 违规条数不对：期望 {expect_count}，实际 {actual}\n{out[:900]}")


def _check_red(failures: list[str], name: str, rel: str, sample: str, *needles: str,
               expect_count: int | None = None,
               must_contain: list[str] | None = None) -> None:
    _check_red_tree(failures, name, {rel: sample}, list(needles), expect_count, must_contain)


def _check_green_tree(failures: list[str], name: str, files: dict[str, str]) -> None:
    STATS["green"] += 1
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        for rel, sample in files.items():
            _write(root, rel, sample)
        code, out = _run(root)
        if code != 0:
            failures.append(f"{name} 误报：exit={code}\n{out[:900]}")


def _check_green(failures: list[str], name: str, rel: str, sample: str) -> None:
    _check_green_tree(failures, name, {rel: sample})


def main() -> int:
    _force_utf8()
    failures: list[str] = []

    # ================= R1：唯一仲裁 =================
    rel = f"{DOMAIN_SLEEP}/SleepSecondArbiter.swift"
    _check_red(
        failures, "R1SecondArbiterConformance", rel, RED_R1_SECOND_ARBITER,
        _at(rel, RED_R1_SECOND_ARBITER, "actor SleepSecondArbiter: AudioOwnerArbitrating"),
        "G27 R1", expect_count=1,
        must_contain=["AudioOwnerArbitrating"],
    )
    rel = f"{NETWORK}/Sleep/SleepArbiterProbe.swift"
    _check_red(
        failures, "R1ArbiterCtorOutside", rel, RED_R1_ARBITER_CTOR_NET,
        _at(rel, RED_R1_ARBITER_CTOR_NET, "AudioSessionArbiter(session:"),
        "G27 R1", expect_count=1,
    )
    rel = f"{DOMAIN_AUDIO}/OtherSessionPort.swift"
    _check_red(
        failures, "R1SessionPortConformanceOtherDomainFile", rel, RED_R1_SESSION_PORT_OTHER,
        _at(rel, RED_R1_SESSION_PORT_OTHER, "final class OtherSessionPort: AudioSessionPort"),
        "G27 R1", expect_count=1,
        must_contain=["AudioSessionPort"],
    )
    rel = f"{FEATURES_SLEEP}/SleepSessionFake.swift"
    _check_red(
        failures, "R1FeatureSessionFakeDoubleReport", rel, RED_R1_FEATURE_SESSION_FAKE,
        _at(rel, RED_R1_FEATURE_SESSION_FAKE, "final class SleepSessionFake: AudioSessionPort"),
        "G27 R1", "G27 R4", expect_count=2,
    )
    rel = f"{FEATURES_SLEEP}/SleepSessionProbe.swift"
    _check_red(
        failures, "R1SessionLiveCtorFeatures", rel, RED_R1_SESSION_LIVE_CTOR_FEATURES,
        _at(rel, RED_R1_SESSION_LIVE_CTOR_FEATURES, "AudioSessionLive(diagnostics:"),
        "G27 R1", expect_count=1,
    )
    rel = f"{AUDIO_SLEEP}/SleepAudioSessionProbe.swift"
    _check_red(
        failures, "R1SessionLiveCtorAudioSleep", rel, RED_R1_SESSION_LIVE_CTOR_AUDIO_SLEEP,
        _at(rel, RED_R1_SESSION_LIVE_CTOR_AUDIO_SLEEP, "AudioSessionLive(diagnostics:"),
        "G27 R1", expect_count=1,
    )
    rel = f"{FEATURES_SLEEP}/SleepYielderProbe.swift"
    _check_red(
        failures, "R1YielderOutsideApp", rel, RED_R1_YIELDER_FEATURES,
        _at(rel, RED_R1_YIELDER_FEATURES, "arbiter.registerYielder(.sleep)"),
        "G27 R1", expect_count=1,
        must_contain=["registerYielder("],
    )
    rel = f"{DOMAIN_SLEEP}/SleepInitProbe.swift"
    _check_red(
        failures, "R1ExplicitInitAlias", rel, RED_R1_EXPLICIT_INIT,
        _at(rel, RED_R1_EXPLICIT_INIT, "AudioSessionArbiter.init("),
        _at(rel, RED_R1_EXPLICIT_INIT, "AudioSessionLive.init("),
        _at(rel, RED_R1_EXPLICIT_INIT, "static func make(_ session: any AudioSessionPort)"),
        "G27 R1", "G27 R4", expect_count=3,
    )

    # ================= R2：唯一会话配置 =================
    rel = f"{AUDIO_SLEEP}/SleepMixerLive.swift"
    _check_red(
        failures, "R2SleepMixerConfiguresSession", rel, RED_R2_SLEEP_MIXER_SESSION,
        _at(rel, RED_R2_SLEEP_MIXER_SESSION, "let session = AVAudioSession.sharedInstance()"),
        _at(rel, RED_R2_SLEEP_MIXER_SESSION, "session.setCategory(.playback)"),
        _at(rel, RED_R2_SLEEP_MIXER_SESSION, "session.setActive(true)"),
        "G27 R2", expect_count=3,
        must_contain=["AVAudioSession", "setCategory", "setActive"],
    )
    rel = f"{DOMAIN_SLEEP}/SleepEngineProbe.swift"
    _check_red(
        failures, "R2DomainConfiguresSession", rel, RED_R2_DOMAIN_SESSION,
        _at(rel, RED_R2_DOMAIN_SESSION, "let session = AVAudioSession.sharedInstance()"),
        _at(rel, RED_R2_DOMAIN_SESSION, "session.setCategory(.playback)"),
        _at(rel, RED_R2_DOMAIN_SESSION, "session.setActive(true)"),
        "G27 R2", expect_count=3,
    )
    rel = f"{FEATURES_SLEEP}/SleepFeatureSessionProbe.swift"
    _check_red(
        failures, "R2FeaturesTouchSession", rel, RED_R2_FEATURES_SESSION,
        _at(rel, RED_R2_FEATURES_SESSION, "let session = AVAudioSession.sharedInstance()"),
        _at(rel, RED_R2_FEATURES_SESSION, "session.setActive(true)"),
        "G27 R2", expect_count=2,
    )
    rel = f"{AUDIO}/AudioSessionObserver.swift"
    _check_red(
        failures, "R2ObserverMayReadButNotConfigure", rel, RED_R2_OBSERVER_CONFIG,
        _at(rel, RED_R2_OBSERVER_CONFIG, "session.setCategory(.playback)"),
        _at(rel, RED_R2_OBSERVER_CONFIG, "session.setActive(true)"),
        "G27 R2", expect_count=2,
        must_contain=["setCategory", "setActive"],
    )
    rel = f"{AUDIO}/AudioPortLive.swift"
    _check_red(
        failures, "R2AudioPortLiveTouchesSession", rel, RED_R2_AUDIO_PORT_LIVE,
        _at(rel, RED_R2_AUDIO_PORT_LIVE, "static func route() -> AVAudioSession"),
        _at(rel, RED_R2_AUDIO_PORT_LIVE, "AVAudioSession.sharedInstance()"),
        "G27 R2", expect_count=2,
    )
    rel = f"{APP}/DemoSleep.swift"
    _check_red(
        failures, "R2AppDemoConfiguresSession", rel, RED_R2_APP_SESSION,
        _at(rel, RED_R2_APP_SESSION, "let session = AVAudioSession.sharedInstance()"),
        _at(rel, RED_R2_APP_SESSION, "session.setCategory(.playback)"),
        "G27 R2", expect_count=2,
    )
    rel = f"{DOMAIN_PLAYBACK}/PlaybackEngine.swift"
    _check_red(
        failures, "R2PlaybackEngineSetsActive", rel, RED_R2_PLAYBACK_CONFIG,
        _at(rel, RED_R2_PLAYBACK_CONFIG, "AVAudioSession.sharedInstance().setActive(true)"),
        "G27 R2", expect_count=2,
        must_contain=["setActive"],
    )

    # ================= R3：NowPlaying 唯一写/路由 + 反模式 =================
    rel = f"{FEATURES_SLEEP}/SleepNowPlayingProbe.swift"
    _check_red(
        failures, "R3FeatureBuildsNowPlaying", rel, RED_R3_FEATURE_NOWPLAYING,
        _at(rel, RED_R3_FEATURE_NOWPLAYING, "let center = NowPlayingCenter()"),
        _at(rel, RED_R3_FEATURE_NOWPLAYING, "-> any NowPlayingPort"),
        "G27 R3", expect_count=2,
        must_contain=["NowPlayingCenter", "NowPlayingPort"],
    )
    rel = f"{DOMAIN_SLEEP}/SleepEngineProbe.swift"
    _check_red(
        failures, "R3DomainBuildsNowPlayingCenter", rel, RED_R3_DOMAIN_CTOR,
        _at(rel, RED_R3_DOMAIN_CTOR, "static func make() -> NowPlayingCenter"),
        _at(rel, RED_R3_DOMAIN_CTOR, "NowPlayingCenter()"),
        "G27 R3", expect_count=2,
    )
    rel = f"{AUDIO_SLEEP}/SleepMixerNowPlayingProbe.swift"
    _check_red(
        failures, "R3AudioSleepBuildsNowPlayingCenter", rel, RED_R3_AUDIO_OTHER_CTOR,
        _at(rel, RED_R3_AUDIO_OTHER_CTOR, "NowPlayingCenter()"),
        "G27 R3", expect_count=1,
        must_contain=["NowPlayingCenter("],
    )
    rel = f"{FEATURES_SLEEP}/SleepMPProbe.swift"
    _check_red(
        failures, "R3MPTypeInFeatures", rel, RED_R3_MP_FEATURES,
        _at(rel, RED_R3_MP_FEATURES, "MPNowPlayingInfoCenter.default()"),
        "G27 R3", expect_count=1,
    )
    rel = f"{AUDIO_SLEEP}/SleepRemoteProbe.swift"
    _check_red(
        failures, "R3MPRemoteCommandInAudioSleep", rel, RED_R3_MP_AUDIO_SLEEP,
        _at(rel, RED_R3_MP_AUDIO_SLEEP, "MPRemoteCommandCenter.shared()"),
        "G27 R3", expect_count=1,
    )
    rel = f"{AUDIO}/NowPlayingCenter.swift"
    _check_red(
        failures, "R3MPDirectlyInNowPlayingCenter", rel, RED_R3_MP_IN_CENTER,
        _at(rel, RED_R3_MP_IN_CENTER, "MPNowPlayingInfoCenter.default()"),
        "G27 R3", expect_count=1,
        must_contain=["NowPlayingSystem.swift"],
    )
    rel = f"{DOMAIN_SLEEP}/SleepSecondNowPlaying.swift"
    _check_red(
        failures, "R3SecondNowPlayingPortConformance", rel, RED_R3_SECOND_PORT_CONFORMANCE,
        _at(rel, RED_R3_SECOND_PORT_CONFORMANCE, "struct SleepSecondNowPlaying: NowPlayingPort"),
        "G27 R3", expect_count=1,
    )
    rel = f"{APP}/DemoNowPlaying.swift"
    _check_red(
        failures, "R3AppNowPlayingPortConformance", rel, RED_R3_APP_PORT_CONFORMANCE,
        _at(rel, RED_R3_APP_PORT_CONFORMANCE, "struct DemoNowPlaying: NowPlayingPort"),
        "G27 R3", expect_count=1,
    )
    rel = f"{DOMAIN_SLEEP}/SleepEngineProbe.swift"
    _check_red(
        failures, "R3AntiPatternsAll", rel, RED_R3_ANTIPATTERNS,
        _at(rel, RED_R3_ANTIPATTERNS, "static var isSleeping = false"),
        _at(rel, RED_R3_ANTIPATTERNS, "static var sleepPageVisible = false"),
        _at(rel, RED_R3_ANTIPATTERNS, "static var onWillStart"),
        _at(rel, RED_R3_ANTIPATTERNS, "yieldToMusic(releaseSession: true)"),
        _at(rel, RED_R3_ANTIPATTERNS, "SleepAudioEngine.shared"),
        "G27 R3", expect_count=5,
    )
    rel = f"{FEATURES_SLEEP}/SleepFeatureProbe.swift"
    _check_red(
        failures, "R3AntiPatternFeatures", rel, RED_R3_ANTIPATTERN_FEATURES,
        _at(rel, RED_R3_ANTIPATTERN_FEATURES, "static var isSleeping = false"),
        "G27 R3", expect_count=1,
    )
    rel = f"{APP}/DemoAudioProbe.swift"
    _check_red(
        failures, "R3AntiPatternApp", rel, RED_R3_ANTIPATTERN_APP,
        _at(rel, RED_R3_ANTIPATTERN_APP, "static var onWillStart"),
        "G27 R3", expect_count=1,
    )

    # ================= R4：owner 错误用点 =================
    rel = f"{FEATURES_SLEEP}/SleepFeatureOwnerProbe.swift"
    _check_red(
        failures, "R4FeatureUsesAudioOwner", rel, RED_R4_FEATURE_OWNER,
        _at(rel, RED_R4_FEATURE_OWNER, "-> AudioOwner"),
        "G27 R4", expect_count=1,
        must_contain=["JZFeatures 出现 `AudioOwner`"],
    )
    rel = f"{CORE}/SleepRulesProbe.swift"
    _check_red(
        failures, "R4CoreUsesAudioOwner", rel, RED_R4_CORE_OWNER,
        _at(rel, RED_R4_CORE_OWNER, "let owner: AudioOwner = .sleep"),
        "G27 R4", expect_count=1,
    )
    rel = f"{NETWORK}/Sleep/SleepSourceOwnerProbe.swift"
    _check_red(
        failures, "R4NetworkUsesAudioOwner", rel, RED_R4_NETWORK_OWNER,
        _at(rel, RED_R4_NETWORK_OWNER, "let owner: AudioOwner = .sleep"),
        "G27 R4", expect_count=1,
    )
    rel = f"{FEATURES_SLEEP}/SleepCaptureProbe.swift"
    _check_red(
        failures, "R4FeatureCallsCapture", rel, RED_R4_CAPTURE_CALL_FEATURES,
        _at(rel, RED_R4_CAPTURE_CALL_FEATURES, "session.beginRecognitionCapture()"),
        _at(rel, RED_R4_CAPTURE_CALL_FEATURES, "session.endRecognitionCapture()"),
        "G27 R4", expect_count=2,
    )
    rel = f"{DOMAIN_SLEEP}/SleepEngine.swift"
    _check_red(
        failures, "R4SleepEngineCallsCapture", rel, RED_R4_CAPTURE_CALL_SLEEP_ENGINE,
        _at(rel, RED_R4_CAPTURE_CALL_SLEEP_ENGINE, "capture.beginRecognitionCapture()"),
        "G27 R4", expect_count=1,
    )
    rel = f"{APP}/DemoCaptureProbe.swift"
    _check_red(
        failures, "R4AppCallsEndCapture", rel, RED_R4_CAPTURE_CALL_APP,
        _at(rel, RED_R4_CAPTURE_CALL_APP, "session.endRecognitionCapture()"),
        "G27 R4", expect_count=1,
    )
    rel = f"{DOMAIN_SLEEP}/SleepEngine.swift"
    _check_red(
        failures, "R4SleepEngineHoldsAudioSessionPort", rel, RED_R4_SESSION_PORT_SLEEP,
        _at(rel, RED_R4_SESSION_PORT_SLEEP, "private let session: any AudioSessionPort"),
        "G27 R4", expect_count=1,
    )
    rel = f"{FEATURES_SLEEP}/SleepFeatureSessionProbe.swift"
    _check_red(
        failures, "R4FeaturesHoldAudioSessionPort", rel, RED_R4_SESSION_PORT_FEATURES,
        _at(rel, RED_R4_SESSION_PORT_FEATURES, "any AudioSessionPort"),
        "G27 R4", expect_count=1,
    )

    # ================= 逃逸：无效形态 =================
    rel = f"{DOMAIN_SLEEP}/BadArbiterEscapes.swift"
    _check_red(
        failures, "EscapeR1InvalidForms", rel, RED_ESC_R1_INVALID,
        _at(rel, RED_ESC_R1_INVALID, "actor BadArbiterA: AudioOwnerArbitrating"),
        _at(rel, RED_ESC_R1_INVALID, "await registerYielder(.sleep) { }"),
        _at(rel, RED_ESC_R1_INVALID, "actor BadArbiterStatic: AudioOwnerArbitrating"),
        _at(rel, RED_ESC_R1_INVALID, "actor BadArbiterPrev: AudioOwnerArbitrating"),
        _at(rel, RED_ESC_R1_INVALID, "actor BadArbiterOther: AudioOwnerArbitrating"),
        _at(rel, RED_ESC_R1_INVALID, ": AudioOwnerArbitrating {"),
        "G27 R1", expect_count=6,
    )
    rel = f"{DOMAIN_SLEEP}/BadSessionEscapes.swift"
    _check_red(
        failures, "EscapeR2InvalidForms", rel, RED_ESC_R2_INVALID,
        _at(rel, RED_ESC_R2_INVALID, "let aSession = AVAudioSession.sharedInstance()"),
        _at(rel, RED_ESC_R2_INVALID, "let bSession = AVAudioSession.sharedInstance()"),
        _at(rel, RED_ESC_R2_INVALID, "let cSession = AVAudioSession.sharedInstance()"),
        _at(rel, RED_ESC_R2_INVALID, "let dSession = AVAudioSession.sharedInstance()"),
        "G27 R2", expect_count=4,
    )
    rel = f"{DOMAIN_SLEEP}/BadAntiProbe.swift"
    _check_red(
        failures, "EscapeR3InvalidForms", rel, RED_ESC_R3_INVALID,
        _at(rel, RED_ESC_R3_INVALID, "static var a = isSleeping"),
        _at(rel, RED_ESC_R3_INVALID, "static var b = isSleeping"),
        _at(rel, RED_ESC_R3_INVALID, "static var c = sleepPageVisible"),
        _at(rel, RED_ESC_R3_INVALID, "static var d = sleepPageVisible"),
        "G27 R3", expect_count=4,
    )
    rel = f"{FEATURES_SLEEP}/BadOwnerProbe.swift"
    _check_red(
        failures, "EscapeR4InvalidForms", rel, RED_ESC_R4_INVALID,
        _at(rel, RED_ESC_R4_INVALID, "static let a: AudioOwner"),
        _at(rel, RED_ESC_R4_INVALID, "static let b: AudioOwner"),
        _at(rel, RED_ESC_R4_INVALID, "static let c: AudioOwner"),
        _at(rel, RED_ESC_R4_INVALID, "static let d: AudioOwner"),
        "G27 R4", expect_count=4,
    )

    # ================= 绿样本：合规写法不误伤 =================
    _check_green(failures, "GreenOwnerProtocol", f"{DOMAIN_AUDIO}/AudioOwner.swift", GREEN_OWNER_PROTOCOL)
    _check_green(failures, "GreenPortsProtocol", f"{DOMAIN}/Ports.swift", GREEN_PORTS)
    _check_green_tree(failures, "GreenArbiter", {
        f"{DOMAIN_AUDIO}/AudioSessionArbiter.swift": GREEN_ARBITER,
        f"{DOMAIN_AUDIO}/AudioSessionArbiter+NowPlaying.swift": GREEN_ARBITER_NOWPLAYING,
    })
    _check_green(failures, "GreenAudioSessionLive",
                 f"{AUDIO}/AudioSessionLive.swift", GREEN_AUDIO_SESSION_LIVE)
    _check_green(failures, "GreenAudioSessionObserver",
                 f"{AUDIO}/AudioSessionObserver.swift", GREEN_AUDIO_OBSERVER)
    _check_green(failures, "GreenNowPlayingCenter",
                 f"{AUDIO}/NowPlayingCenter.swift", GREEN_NOWPLAYING_CENTER)
    _check_green(failures, "GreenNowPlayingSystem",
                 f"{AUDIO}/NowPlayingSystem.swift", GREEN_NOWPLAYING_SYSTEM)
    _check_green(failures, "GreenRecognizeCaptureLive",
                 f"{AUDIO_RECOGNIZE}/RecognizeAudioCaptureLive.swift", GREEN_RECOGNIZE_CAPTURE)
    _check_green(failures, "GreenPlaybackEngine",
                 f"{DOMAIN_PLAYBACK}/PlaybackEngine.swift", GREEN_PLAYBACK_ENGINE)
    _check_green_tree(failures, "GreenSleepEngineAndPorts", {
        f"{DOMAIN_SLEEP}/SleepEngine.swift": GREEN_SLEEP_ENGINE,
        f"{DOMAIN_SLEEP}/SleepPorts.swift": GREEN_SLEEP_PORTS,
    })
    _check_green_tree(failures, "GreenFeaturesSleep", {
        f"{FEATURES_SLEEP}/SleepModel.swift": GREEN_SLEEP_MODEL,
        f"{FEATURES_SLEEP}/SleepScreen.swift": GREEN_SLEEP_SCREEN,
        f"{FEATURES_SHELL}/SidebarOverlay.swift": GREEN_SIDEBAR,
    })
    _check_green_tree(failures, "GreenAppComposition", {
        f"{APP}/AppContainer.swift": GREEN_APP_CONTAINER,
        f"{APP}/AppContainer+Sleep.swift": GREEN_APP_SLEEP_WIRING,
        f"{APP}/DemoSleep.swift": GREEN_DEMO_SLEEP,
        f"{APP}/JZMusicApp.swift": GREEN_APP_ENTRY,
    })
    _check_green_tree(failures, "GreenOutOfScopeUITestsAndTests", {
        f"{UITESTS}/SleepUITests.swift": GREEN_UITESTS,
        f"{TESTS}/AudioOwnerProbeTests.swift": GREEN_TESTS,
    })
    _check_green(failures, "GreenCommentsAndStrings",
                 f"{DOMAIN_SLEEP}/SleepCommentsProbe.swift", GREEN_COMMENTS_STRINGS)
    _check_green(failures, "GreenOtherDomainFile",
                 f"{DOMAIN_AUDIO}/PlaybackWiringProbe.swift", GREEN_OTHERS)
    _check_green_tree(failures, "GreenFullTree", GREEN_FILES)

    # ================= 绿样本：同行逃逸（带理由） =================
    _check_green(failures, "EscapeOkR1", f"{DOMAIN_SLEEP}/EscapeR1Probe.swift", GREEN_ESC_R1)
    _check_green(failures, "EscapeOkR2", f"{DOMAIN_SLEEP}/EscapeR2Probe.swift", GREEN_ESC_R2)
    _check_green(failures, "EscapeOkR3", f"{DOMAIN_SLEEP}/EscapeR3Probe.swift", GREEN_ESC_R3)
    _check_green(failures, "EscapeOkR4", f"{FEATURES_SLEEP}/EscapeR4Probe.swift", GREEN_ESC_R4)

    # ================= 空仓库 / 目录不存在：与既有闸一致 =================
    with tempfile.TemporaryDirectory() as raw_root:
        code, out = _run(Path(raw_root))
        if code != 0:
            failures.append(f"空仓库应绿：exit={code}\n{out[:600]}")
        elif "扫描 0 个 Swift 文件" not in out:
            failures.append(f"空仓库输出异常：\n{out[:600]}")
    with tempfile.TemporaryDirectory() as raw_root:
        root = Path(raw_root)
        _write(root, "README.md", "# 没有 ios-v3 的仓\n")
        code, out = _run(root)
        if code != 0:
            failures.append(f"没有 ios-v3 的目标目录应绿：exit={code}\n{out[:600]}")
    with tempfile.TemporaryDirectory() as raw_root:
        code, out = _run(Path(raw_root) / "missing")
        if code != 2:
            failures.append(f"仓库根不存在应 exit 2：exit={code}\n{out[:600]}")

    if failures:
        print("❌ G27 的考试没过：")
        for failure in failures:
            print("   · " + failure.splitlines()[0])
            for line in failure.splitlines()[1:]:
                print("     " + line)
        return 1

    print(f"✅ G27 考试全过（{STATS['red']} 组红样本 + {STATS['green']} 组绿样本 + 3 条环境断言；"
          "R1 唯一仲裁；R2 唯一会话配置；R3 NowPlaying 唯一写/路由 + 反模式；R4 owner 错误用点；"
          "逃逸：同行带理由绿、裸标记/上一行/块注释/其它闸/声明行错位仍红；"
          "空仓库/缺 ios-v3/根不存在 与既有闸一致）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
