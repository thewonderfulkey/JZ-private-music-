import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

#if canImport(AVFoundation)

/// 助眠混音器（JZAudio 实现）：多层 `AVAudioPlayerNode` + 双 `AVAudioFile` 交替循环 + 单层音量 + 暂停/恢复 + 事件。
///
/// 边界（`SleepMixerPort` 契约）：
/// - 只做「节点 / 文件 / 音量 / 循环 / 暂停恢复 / 事件」；层是否该开、包络、等响度、定时、下载缓存都不在这里，
///   由 `SleepEngine` 算好最终 `volume` 后用 `setVolume` 下发。
/// - 不配置音频会话、不写 Now Playing：会话由 `AudioSessionLive` / `AudioSessionArbiter` 唯一配置，
///   锁屏由 `NowPlayingCenter` 唯一写。
/// - `init` 不建 engine、不启动、不碰 session；首次 `load` 才懒建 engine（只 attach/connect，不 start），
///   首次 `play` 才 `prepare`/`start`（入页不激活，FR-PLAY-014）。
/// - 线程安全：类型整体 `@MainActor`（节点/引擎状态只在主线程改）；对外协议方法是 `nonisolated` 薄入口，
///   只 `await` 跳主线程。循环完成回调通过 `Task { @MainActor in }` 回主线程，并用 `generation` 丢弃旧回调。
/// - 循环（D12）：每层两个 `AVAudioFile` 交替 `scheduleFile`，完成回调补排下一文件；MP3 padding 接缝由真机 D-S10 耳听。
/// - 事件：`SleepSessionObserver` 只读系统通知 → `SleepMixerEvent`（中断 began/ended(shouldResume) / routeLost），
///   引擎订阅 `events()` 决定暂停/恢复，本类不直接改状态。
@MainActor
public final class SleepMixerLive: SleepMixerPort, @unchecked Sendable {
    private enum LayerState {
        case ready
        case running
        case paused
    }

    private final class Layer {
        let soundID: SleepSoundID
        let node: AVAudioPlayerNode
        let files: [AVAudioFile]
        var cursor = 0
        var state: LayerState = .ready
        var generation = 0

        init(soundID: SleepSoundID, node: AVAudioPlayerNode, files: [AVAudioFile]) {
            self.soundID = soundID
            self.node = node
            self.files = files
        }
    }

    private let broadcaster: EventBroadcaster<SleepMixerEvent>
    private let diagnostics: (any DiagnosticsPort)?
    private let sessionObserver: SleepSessionObserver
    private var engine: AVAudioEngine?
    private var layers: [SleepSoundID: Layer] = [:]

    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        let broadcaster = EventBroadcaster<SleepMixerEvent>()
        self.broadcaster = broadcaster
        self.diagnostics = diagnostics
        self.sessionObserver = SleepSessionObserver(events: broadcaster)
    }

    deinit {
        // AppContainer 持有到进程结束；兜底销毁时若在主线程就停引擎（避免对象没了还有声）。
        if Thread.isMainThread {
            MainActor.assumeIsolated {
                engine?.stop()
            }
        }
    }

    // MARK: - SleepMixerPort（nonisolated 薄入口 → 主线程）

    nonisolated public func load(_ sound: SleepSound, from url: URL) async throws(AppFailure) {
        try await loadOnMain(sound, from: url)
    }

    nonisolated public func play(_ id: SleepSoundID, volume: Float) async throws(AppFailure) {
        try await playOnMain(id, volume: volume)
    }

    nonisolated public func setVolume(_ id: SleepSoundID, volume: Float) async {
        await setVolumeOnMain(id, volume: volume)
    }

    nonisolated public func stop(_ id: SleepSoundID) async {
        await stopOnMain(id)
    }

    nonisolated public func stopAll() async {
        await stopAllOnMain()
    }

    nonisolated public func pauseAll() async {
        await pauseAllOnMain()
    }

    nonisolated public func resumeAll() async throws(AppFailure) {
        try await resumeAllOnMain()
    }

    nonisolated public func events() async -> AsyncStream<SleepMixerEvent> {
        broadcaster.stream()
    }

    // MARK: - 装载 / 起播

    private func loadOnMain(_ sound: SleepSound, from url: URL) throws(AppFailure) {
        guard url.isFileURL else {
            diagnostics?.record("sleep.mixer.load-failed:\(sound.id)", level: .error)
            throw AppFailure.decodeFailed
        }
        let files: [AVAudioFile]
        do {
            files = [try AVAudioFile(forReading: url), try AVAudioFile(forReading: url)]
        } catch {
            diagnostics?.record("sleep.mixer.load-failed:\(sound.id)", level: .error)
            throw AppFailure.decodeFailed
        }
        guard files[0].length > 0, files[1].length > 0 else {
            diagnostics?.record("sleep.mixer.load-empty:\(sound.id)", level: .error)
            throw AppFailure.decodeFailed
        }

        let engine = ensureEngine()
        removeLayer(sound.id)
        let node = AVAudioPlayerNode()
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: files[0].processingFormat)
        layers[sound.id] = Layer(soundID: sound.id, node: node, files: files)
    }

    private func playOnMain(_ id: SleepSoundID, volume: Float) throws(AppFailure) {
        guard let layer = layers[id] else {
            diagnostics?.record("sleep.mixer.play-missing-layer:\(id)", level: .error)
            throw AppFailure.unknown("sleep-mixer-layer-missing")
        }
        let engineWasRunning = engine?.isRunning ?? false
        try ensureEngineRunning()
        layer.node.volume = Self.clamp(volume)
        switch layer.state {
        case .running:
            if engineWasRunning, layer.node.isPlaying { return }
            if engineWasRunning {
                layer.node.play()
            } else {
                restartLoop(layer)
            }
        case .paused:
            if engineWasRunning {
                layer.state = .running
                layer.node.play()
            } else {
                restartLoop(layer)
            }
        case .ready:
            startLoop(layer)
            layer.node.play()
        }
    }

    // MARK: - 音量 / 暂停 / 停止 / 恢复

    private func setVolumeOnMain(_ id: SleepSoundID, volume: Float) {
        guard let layer = layers[id] else { return }
        layer.node.volume = Self.clamp(volume)
    }

    private func pauseAllOnMain() {
        for layer in layers.values where layer.state == .running {
            layer.node.pause()
            layer.state = .paused
        }
    }

    /// 立即停全部节点但保留已装载文件（定时停 / 让位）；之后 `resumeAll` 重新排程起播。
    private func stopAllOnMain() {
        for layer in layers.values {
            layer.generation += 1
            layer.cursor = 0
            layer.state = .ready
            layer.node.stop()
        }
        stopEngine()
    }

    private func stopOnMain(_ id: SleepSoundID) {
        removeLayer(id)
    }

    private func resumeAllOnMain() throws(AppFailure) {
        guard !layers.isEmpty else { return }
        let engineWasRunning = engine?.isRunning ?? false
        try ensureEngineRunning()
        for layer in layers.values {
            switch layer.state {
            case .running:
                if engineWasRunning {
                    if !layer.node.isPlaying { layer.node.play() }
                } else {
                    restartLoop(layer)
                }
            case .paused:
                if engineWasRunning {
                    layer.state = .running
                    layer.node.play()
                } else {
                    restartLoop(layer)
                }
            case .ready:
                restartLoop(layer)
            }
        }
    }

    // MARK: - engine / 节点生命周期

    private func ensureEngine() -> AVAudioEngine {
        if let engine { return engine }
        let created = AVAudioEngine()
        engine = created
        return created
    }

    private func ensureEngineRunning() throws(AppFailure) {
        let engine = ensureEngine()
        guard !engine.isRunning else { return }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            diagnostics?.record("sleep.mixer.engine-start-failed", level: .error)
            throw AppFailure.unknown("sleep-mixer-engine")
        }
    }

    private func stopEngine() {
        guard let engine, engine.isRunning else { return }
        engine.stop()
    }

    /// 停节点并卸载一个层（`stop(id)` / 重新装载同 id 时用）；层清空就停 engine。
    private func removeLayer(_ id: SleepSoundID) {
        guard let layer = layers.removeValue(forKey: id) else { return }
        layer.generation += 1
        layer.state = .ready
        layer.cursor = 0
        layer.node.stop()
        if let engine {
            engine.disconnectNodeOutput(layer.node)
            engine.detach(layer.node)
        }
        if layers.isEmpty { stopEngine() }
    }

    // MARK: - 双文件交替循环

    private func startLoop(_ layer: Layer) {
        layer.generation += 1
        layer.cursor = 0
        layer.state = .running
        scheduleNext(layer)
        scheduleNext(layer)
    }

    /// 停掉现有排程后重新起两段（engine 被系统停过 / 定时停后恢复用）。
    private func restartLoop(_ layer: Layer) {
        layer.generation += 1
        layer.node.stop()
        startLoop(layer)
        layer.node.play()
    }

    private func scheduleNext(_ layer: Layer) {
        guard layer.files.count == 2 else { return }
        let index = layer.cursor
        layer.cursor = (index + 1) % layer.files.count
        let file = layer.files[index]
        file.framePosition = 0
        let soundID = layer.soundID
        let generation = layer.generation
        layer.node.scheduleFile(file, at: nil) { [weak self] in
            Task { @MainActor in
                self?.scheduledFileCompleted(soundID: soundID, generation: generation)
            }
        }
    }

    /// 一段播完：仍处于 running 且代际一致才补排下一段；停 / 暂停 / 卸载后的旧回调一律丢弃。
    private func scheduledFileCompleted(soundID: SleepSoundID, generation: Int) {
        guard let layer = layers[soundID],
              layer.generation == generation,
              layer.state == .running else { return }
        scheduleNext(layer)
    }

    private static func clamp(_ volume: Float) -> Float {
        let range = SleepPolicies.layerVolumeRange
        guard volume.isFinite else { return range.lowerBound }
        return min(max(volume, range.lowerBound), range.upperBound)
    }
}

#else

/// 非 Apple 平台占位（Linux 编译用；JZMusicAdapters 不参与 Linux 测试）。
public final class SleepMixerLive: SleepMixerPort, @unchecked Sendable {
    private let broadcaster = EventBroadcaster<SleepMixerEvent>()
    private let diagnostics: (any DiagnosticsPort)?

    public init(diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
    }

    public func load(_ sound: SleepSound, from url: URL) async throws(AppFailure) {
        diagnostics?.record("sleep.mixer.unavailable-platform", level: .error)
        throw AppFailure.unknown("avfoundation-unavailable")
    }

    public func play(_ id: SleepSoundID, volume: Float) async throws(AppFailure) {
        diagnostics?.record("sleep.mixer.unavailable-platform", level: .error)
        throw AppFailure.unknown("avfoundation-unavailable")
    }

    public func setVolume(_ id: SleepSoundID, volume: Float) async {}
    public func stop(_ id: SleepSoundID) async {}
    public func stopAll() async {}
    public func pauseAll() async {}

    public func resumeAll() async throws(AppFailure) {
        diagnostics?.record("sleep.mixer.unavailable-platform", level: .error)
        throw AppFailure.unknown("avfoundation-unavailable")
    }

    public func events() async -> AsyncStream<SleepMixerEvent> {
        broadcaster.stream()
    }
}

#endif
