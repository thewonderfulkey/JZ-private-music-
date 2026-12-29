import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

#if canImport(AVFoundation)

/// 本地 FLAC 播放后端：`AVAudioFile` + `AVAudioPlayerNode`（`AVAudioEngine`）按采样帧定位。
///
/// 只作为 `AudioPortLive` 的内部实现：不是第二个 `AudioPlayerPort`，不自己发事件流；
/// tick/ended/failed 都经回调交回 `AudioPortLive` 的同一个 EventBroadcaster 出口（KB-0009/KB-0041）。
/// 所有引擎/节点读写串行在 `controlQueue` 上；引擎只在 `play` 时启动（FR-PLAY-014）。
final class LocalLosslessAudioPlayer: @unchecked Sendable {
    private let diagnostics: (any DiagnosticsPort)?
    private let onEvent: @Sendable (AudioPlayerEvent) -> Void
    private let file: AVAudioFile
    private let format: AVAudioFormat
    private let sampleRate: Double
    private let totalFrames: AVAudioFramePosition
    private let controlQueue = DispatchQueue(label: "com.jz.audio.lossless-control")

    private var engine: AVAudioEngine
    private var node: AVAudioPlayerNode
    private var observer: NSObjectProtocol?
    private var segmentStartFrame: AVAudioFramePosition
    private var segmentToken: UInt64 = 0
    private var cachedFrame: AVAudioFramePosition
    private var playing = false
    private var engineHasStarted = false
    private var needsRebuild = false
    private var detached = false
    private var tickTimer: DispatchSourceTimer?

    let durationSeconds: TimeInterval

    init(url: URL, startAt position: TimeInterval,
         diagnostics: (any DiagnosticsPort)?,
         onEvent: @escaping @Sendable (AudioPlayerEvent) -> Void) throws {
        self.diagnostics = diagnostics
        self.onEvent = onEvent
        let file = try AVAudioFile(forReading: url)
        let format = file.processingFormat
        guard format.sampleRate > 0, file.length > 0 else { throw AppFailure.decodeFailed }
        self.file = file
        self.format = format
        self.sampleRate = format.sampleRate
        self.totalFrames = file.length
        self.durationSeconds = LocalLosslessPlaybackPolicy.seconds(
            forFrame: file.length, sampleRate: format.sampleRate)
        let engine = AVAudioEngine()
        let node = AVAudioPlayerNode()
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        self.engine = engine
        self.node = node
        let startFrame = LocalLosslessPlaybackPolicy.frame(
            for: position, sampleRate: format.sampleRate, frameCount: Int64(file.length))
        self.segmentStartFrame = startFrame
        self.cachedFrame = startFrame
        scheduleSegmentLocked(from: startFrame)
        // 路由/采样率变化会让旧图失效：监听配置变化，播放中重建并从最后位置继续（不静默失声）。
        self.observer = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: nil, queue: nil
        ) { [weak self] note in
            guard let changed = note.object as? AVAudioEngine else { return }
            self?.controlQueue.async { [weak self] in
                self?.handleConfigurationChange(changed)
            }
        }
    }

    deinit {
        controlQueue.sync {
            tearDownLocked()
        }
    }

    // MARK: - AudioPortLive 调用

    func play() {
        controlQueue.sync {
            guard !detached else { return }
            if playing {
                if !node.isPlaying { node.play() }
                return
            }
            if needsRebuild || (engineHasStarted && !engine.isRunning) {
                rebuildGraphLocked()
            }
            startEngineAndPlayLocked()
        }
    }

    func pause() {
        controlQueue.sync {
            guard !detached else { return }
            cachedFrame = currentFrameLocked()
            if playing || node.isPlaying {
                node.pause()
            }
            playing = false
            stopTimerLocked()
        }
    }

    func seek(to position: TimeInterval) -> TimeInterval {
        controlQueue.sync {
            guard !detached else { return 0 }
            let wasPlaying = playing
            let targetFrame = LocalLosslessPlaybackPolicy.frame(
                for: position, sampleRate: sampleRate, frameCount: Int64(totalFrames))
            segmentToken &+= 1
            node.stop()
            scheduleSegmentLocked(from: targetFrame)
            cachedFrame = targetFrame
            if wasPlaying {
                if targetFrame >= totalFrames {
                    playing = false
                    stopTimerLocked()
                    onEvent(.ended)
                } else {
                    if !engine.isRunning {
                        rebuildGraphLocked()
                        startEngineAndPlayLocked()
                    } else {
                        node.play()
                        startTimerLocked()
                    }
                }
            }
            return LocalLosslessPlaybackPolicy.seconds(forFrame: targetFrame, sampleRate: sampleRate)
        }
    }

    func detach() {
        controlQueue.sync {
            guard !detached else { return }
            tearDownLocked()
        }
    }

    // MARK: - 引擎 / 图

    private func startEngineAndPlayLocked() {
        guard !detached else { return }
        do {
            if !engine.isRunning {
                engine.prepare()
                try engine.start()
                engineHasStarted = true
            }
            playing = true
            node.play()
            startTimerLocked()
        } catch {
            playing = false
            stopTimerLocked()
            diagnostics?.record("audio.lossless.engine-start-failed", level: .error)
            onEvent(.failed(.decodeFailed))
        }
    }

    private func rebuildGraphLocked() {
        guard !detached else { return }
        let resumeFrame = cachedFrame
        segmentToken &+= 1
        stopTimerLocked()
        node.stop()
        engine.stop()
        engine.detach(node)
        let newEngine = AVAudioEngine()
        let newNode = AVAudioPlayerNode()
        newEngine.attach(newNode)
        newEngine.connect(newNode, to: newEngine.mainMixerNode, format: format)
        engine = newEngine
        node = newNode
        playing = false
        engineHasStarted = false
        needsRebuild = false
        cachedFrame = resumeFrame
        scheduleSegmentLocked(from: resumeFrame)
    }

    private func handleConfigurationChange(_ changed: AVAudioEngine) {
        guard !detached, changed === engine else { return }
        diagnostics?.record("audio.lossless.configuration-change", level: .info)
        cachedFrame = currentFrameLocked()
        if playing {
            rebuildGraphLocked()
            startEngineAndPlayLocked()
        } else {
            needsRebuild = true
            engineHasStarted = false
        }
    }

    private func tearDownLocked() {
        guard !detached else { return }
        detached = true
        playing = false
        segmentToken &+= 1
        stopTimerLocked()
        node.stop()
        engine.stop()
        engine.detach(node)
        if let observer {
            NotificationCenter.default.removeObserver(observer)
            self.observer = nil
        }
    }

    // MARK: - 排程 / 位置 / 进度

    private func scheduleSegmentLocked(from frame: AVAudioFramePosition) {
        segmentToken &+= 1
        let token = segmentToken
        segmentStartFrame = frame
        let remaining = LocalLosslessPlaybackPolicy.remainingFrames(
            from: frame, frameCount: Int64(totalFrames))
        guard remaining > 0 else { return }
        let chunkFrames = min(remaining, Int64(UInt32.max))
        node.scheduleSegment(file, startingFrame: frame,
                             frameCount: AVAudioFrameCount(chunkFrames), at: nil) { [weak self] in
            guard let self else { return }
            self.controlQueue.async { [weak self] in
                self?.segmentDidComplete(token: token,
                                         nextFrame: frame + AVAudioFramePosition(chunkFrames))
            }
        }
    }

    private func segmentDidComplete(token: UInt64, nextFrame: AVAudioFramePosition) {
        guard !detached, token == segmentToken else { return }
        if nextFrame < totalFrames {
            scheduleSegmentLocked(from: nextFrame)
            return
        }
        playing = false
        cachedFrame = totalFrames
        stopTimerLocked()
        onEvent(.ended)
    }

    private func currentFrameLocked() -> AVAudioFramePosition {
        if playing, let nodeTime = node.lastRenderTime, nodeTime.isSampleTimeValid,
           let playerTime = node.playerTime(forNodeTime: nodeTime), playerTime.isSampleTimeValid {
            let frame = LocalLosslessPlaybackPolicy.clampedFrame(
                segmentStartFrame + playerTime.sampleTime, frameCount: Int64(totalFrames))
            cachedFrame = frame
            return frame
        }
        return LocalLosslessPlaybackPolicy.clampedFrame(cachedFrame, frameCount: Int64(totalFrames))
    }

    private func emitTick() {
        guard !detached, playing else { return }
        let frame = currentFrameLocked()
        let position = LocalLosslessPlaybackPolicy.seconds(forFrame: frame, sampleRate: sampleRate)
        onEvent(.tick(position: position, duration: durationSeconds))
    }

    private func startTimerLocked() {
        stopTimerLocked()
        let timer = DispatchSource.makeTimerSource(queue: controlQueue)
        timer.schedule(deadline: .now() + PlaybackPolicies.tickIntervalSeconds,
                       repeating: PlaybackPolicies.tickIntervalSeconds)
        timer.setEventHandler { [weak self] in
            self?.emitTick()
        }
        timer.resume()
        tickTimer = timer
    }

    private func stopTimerLocked() {
        tickTimer?.cancel()
        tickTimer = nil
    }
}

#endif
