import Foundation
import JZCore
import JZDomain
#if canImport(AVFoundation)
import AVFoundation
#endif

#if canImport(AVFoundation)

/// 识曲采集（JZAudio 实现）：麦克风权限 → 采集会话 → `AVAudioEngine` → 8k 单声道 Int16 → 只内存 PCM/peak/电平。
///
/// - 会话配置只在 `AudioSessionLive`（`beginRecognitionCapture`/`endRecognitionCapture`）：
///   一次识别会话只开始一次（`.playAndRecord + [.mixWithOthers, .defaultToSpeaker]` + 外放），
///   会话结束才恢复 `.playback + [.mixWithOthers]`（FR-PLAY-014）。
/// - T107/T109：`AVAudioEngine` 与音频会话都按一轮识别持有——本轮 `stopCapture` 只取走 PCM 切片，
///   引擎保持到本轮结束；iOS 在后台拒绝重设 category/重新 start 引擎（否则下一轮“没采到声音”）。
///   T109 不自动续轮：本轮结束释放会话，下一轮只能由用户手动重试重新开始。
/// - PCM 只在内存（`Data`），不写任何文件、不落盘（NFR-PRIV-002 / G24 R4）。
/// - 线程安全：`pcm`/`peak`/电平订阅者/引擎/转换器状态由 `lock` 保护；tap 回调在音频线程，只做转换、
///   加锁累加、给当前电平订阅者各发一条原始 RMS（0...1，增益/平滑由展示层按 `RecognizePolicies` 处理）。
/// - 电平流按「一次会话」生命周期：`levels()` 每次返回新 stream（可多订阅）；会话结束（`endSession`/
///   `cancelCapture`/启动失败）时 finish 当前所有订阅者。
/// - 失败一律抛 `AppFailure` 并先收尾（`removeTap` + 引擎清理），不把半启动状态留给下一次。
public final class RecognizeAudioCaptureLive: RecognizeAudioCapturePort, @unchecked Sendable {
    private let session: any RecognitionCaptureSessionPort
    private let diagnostics: (any DiagnosticsPort)?
    private let lock = NSLock()

    private var engine: AVAudioEngine?
    private var converter: AVAudioConverter?
    private var outputFormat: AVAudioFormat?
    private var pcm = Data()
    private var peak: Float = 0
    private var running = false
    private var levelContinuations: [UUID: AsyncStream<Float>.Continuation] = [:]

    public init(session: any RecognitionCaptureSessionPort, diagnostics: (any DiagnosticsPort)? = nil) {
        self.session = session
        self.diagnostics = diagnostics
    }

    // MARK: - RecognizeAudioCapturePort（会话级音频会话 + 每轮采集）

    /// 一轮识别只获取一次音频会话（在 App 前台调用）；本轮内保持激活，
    /// 不在后台重设 AVAudioSession category（iOS 会拒绝）；本轮结束由 `endSession` 释放。
    public func beginSession() async throws(AppFailure) {
        do {
            try await session.beginRecognitionCapture()
        } catch let failure as AppFailure {
            diagnostics?.record("recognize.capture.live:\(failureToken(failure))", level: .error)
            finishLevels()
            await session.endRecognitionCapture()
            throw failure
        } catch {
            diagnostics?.record("recognize.capture.live:session", level: .error)
            finishLevels()
            await session.endRecognitionCapture()
            throw AppFailure.unknown("recognize-capture-session")
        }
    }

    /// 本轮结束（结果/没听出/失败/取消）才停采集引擎、释放音频会话并恢复播放会话。
    public func endSession() async {
        stopEngine(finishStreams: true)
        await session.endRecognitionCapture()
    }

    /// 麦克风权限：iOS 17 的 `AVAudioApplication.requestRecordPermission`（旧 `AVAudioSession` API 已弃用）。
    public func requestPermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }

    public func startCapture() async throws(AppFailure) {
        // T107：一轮识别内不重启 AVAudioEngine（iOS 在后台会拒绝重新 start 引擎）；
        // 引擎已在跑 → 只清空缓冲，从本轮重新累计。T109：本轮结束后引擎已停，手动重试重新开始。
        let alreadyRunning = lock.withLock { self.engine != nil && self.running }
        lock.withLock {
            pcm.removeAll(keepingCapacity: false)
            peak = 0
        }
        if alreadyRunning { return }

        let engine = AVAudioEngine()
        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            diagnostics?.record("recognize.capture.live:no-input", level: .error)
            finishLevels()
            throw AppFailure.unknown("recognize-no-input")
        }
        guard let outputFormat = AVAudioFormat(commonFormat: .pcmFormatInt16,
                                               sampleRate: Double(RecognizePolicies.sampleRate),
                                               channels: 1,
                                               interleaved: true),
              let converter = AVAudioConverter(from: inputFormat, to: outputFormat) else {
            diagnostics?.record("recognize.capture.live:converter", level: .error)
            finishLevels()
            throw AppFailure.unknown("recognize-converter")
        }

        lock.withLock {
            self.engine = engine
            self.converter = converter
            self.outputFormat = outputFormat
            self.running = true
        }
        input.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { [weak self] buffer, _ in
            self?.consume(buffer)
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            lock.withLock {
                self.engine = nil
                self.converter = nil
                self.outputFormat = nil
                self.running = false
                pcm.removeAll(keepingCapacity: false)
                peak = 0
            }
            diagnostics?.record("recognize.capture.live:engine", level: .error)
            finishLevels()
            throw AppFailure.unknown("recognize-engine")
        }
    }

    public func snapshot() async -> RecognizeCaptureSnapshot {
        lock.withLock { RecognizeCaptureSnapshot(pcm: pcm, peak: peak) }
    }

    /// 取回本轮采集（拷贝后清空缓冲）；引擎与电平流保持到本轮结束（T107：本轮“辨认”期间
    /// 继续听着，不重启引擎；T109 本轮结束后释放，手动重试重新开始）。
    public func stopCapture() async -> RecognizeCaptureSnapshot {
        lock.withLock { () -> RecognizeCaptureSnapshot in
            let snapshot = RecognizeCaptureSnapshot(pcm: pcm, peak: peak)
            pcm.removeAll(keepingCapacity: false)
            peak = 0
            return snapshot
        }
    }

    /// 取消采集：停引擎并丢掉本轮缓冲（结果不返回、不留内存）；随后本轮收尾释放音频会话。
    public func cancelCapture() async {
        stopEngine(finishStreams: true)
    }

    /// 停采集引擎（幂等）。音频会话留给会话级收尾。
    private func stopEngine(finishStreams: Bool) {
        let stop = lock.withLock { () -> (engine: AVAudioEngine?, wasActive: Bool) in
            let active = running || engine != nil
            running = false
            let current = engine
            engine = nil
            converter = nil
            outputFormat = nil
            pcm.removeAll(keepingCapacity: false)
            peak = 0
            return (current, active)
        }
        if let current = stop.engine {
            current.inputNode.removeTap(onBus: 0)
            current.stop()
        }
        if finishStreams, stop.wasActive {
            finishLevels()
        }
    }

    /// 每次调用返回一条新的电平流（多订阅者各自收同一份 RMS）；整段会话结束（endSession/cancel/启动失败）才 finish。
    public func levels() async -> AsyncStream<Float> {
        AsyncStream { continuation in
            let id = UUID()
            lock.withLock { levelContinuations[id] = continuation }
            continuation.onTermination = { [weak self] _ in
                guard let self else { return }
                self.lock.withLock { self.levelContinuations[id] = nil }
            }
        }
    }

    // MARK: - 音频线程：转换 + 累加 + 电平

    private func consume(_ buffer: AVAudioPCMBuffer) {
        let active = lock.withLock { () -> (converter: AVAudioConverter, format: AVAudioFormat)? in
            guard running, let converter, let outputFormat else { return nil }
            return (converter, outputFormat)
        }
        guard let active else { return }

        let ratio = Double(RecognizePolicies.sampleRate) / buffer.format.sampleRate
        // 输出容量按采样率比例换算，再多留一整块输入帧数，避免转换器在边界上因容量不足丢帧。
        let outFrames = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + buffer.frameLength
        guard outFrames > 0,
              let out = AVAudioPCMBuffer(pcmFormat: active.format, frameCapacity: outFrames) else { return }

        var supplied = false
        var conversionError: NSError?
        let status = active.converter.convert(to: out, error: &conversionError) { _, outStatus in
            if supplied {
                outStatus.pointee = .noDataNow
                return nil
            }
            supplied = true
            outStatus.pointee = .haveData
            return buffer
        }
        guard status != .error, out.frameLength > 0, let samples = out.int16ChannelData else { return }

        let frames = Int(out.frameLength)
        let chunk = Data(bytes: samples[0], count: frames * 2)

        var sum: Double = 0
        var localPeak: Float = 0
        for index in 0..<frames {
            let value = Float(samples[0][index]) / 32768
            sum += Double(value * value)
            localPeak = max(localPeak, abs(value))
        }
        let rms = frames > 0 ? Float((sum / Double(frames)).squareRoot()) : 0

        lock.withLock {
            guard running else { return }
            pcm.append(chunk)
            peak = max(peak, localPeak)
        }
        emitLevel(rms)
    }

    // MARK: - 电平订阅（加锁登记；音频线程发、任意线程收）

    private func emitLevel(_ value: Float) {
        let targets = lock.withLock { Array(levelContinuations.values) }
        for continuation in targets { continuation.yield(value) }
    }

    /// 结束当前所有电平订阅（下一次采集由调用方重新 `levels()`）。
    private func finishLevels() {
        let targets = lock.withLock { () -> [AsyncStream<Float>.Continuation] in
            let current = Array(levelContinuations.values)
            levelContinuations = [:]
            return current
        }
        for continuation in targets { continuation.finish() }
    }

    private func failureToken(_ failure: AppFailure) -> String {
        if case .unknown(let reason) = failure { return reason }
        return "capture"
    }
}

#else

/// 非 Apple 平台的占位实现（Linux 编译用；JZMusicAdapters 不参与 Linux 测试）。
public final class RecognizeAudioCaptureLive: RecognizeAudioCapturePort, @unchecked Sendable {
    private let diagnostics: (any DiagnosticsPort)?

    public init(session: any RecognitionCaptureSessionPort, diagnostics: (any DiagnosticsPort)? = nil) {
        self.diagnostics = diagnostics
    }

    public func beginSession() async throws(AppFailure) {
        diagnostics?.record("recognize.capture.live:avfoundation-unavailable", level: .error)
        throw AppFailure.unknown("avfoundation-unavailable")
    }

    public func endSession() async {}

    public func requestPermission() async -> Bool { false }

    public func startCapture() async throws(AppFailure) {
        diagnostics?.record("recognize.capture.live:avfoundation-unavailable", level: .error)
        throw AppFailure.unknown("avfoundation-unavailable")
    }

    public func snapshot() async -> RecognizeCaptureSnapshot {
        RecognizeCaptureSnapshot(pcm: Data(), peak: 0)
    }

    public func stopCapture() async -> RecognizeCaptureSnapshot {
        RecognizeCaptureSnapshot(pcm: Data(), peak: 0)
    }

    public func cancelCapture() async {}

    public func levels() async -> AsyncStream<Float> {
        AsyncStream { continuation in continuation.finish() }
    }
}

#endif
