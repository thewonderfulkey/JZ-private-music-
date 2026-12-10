import AVFoundation
import Foundation









final class AudioCapture {


    static let targetRate: Double = 8_000

    enum CaptureError: LocalizedError {
        case noInput
        case converterFailed(String)
        case engineFailed(String)

        var errorDescription: String? {
            switch self {
            case .noInput: return "拿不到麦克风输入通道"
            case .converterFailed(let m): return "音频转换器创建失败：\(m)"
            case .engineFailed(let m): return "麦克风启动失败：\(m)"
            }
        }
    }

    private let lock = NSLock()
    private var engine: AVAudioEngine?
    private var converter: AVAudioConverter?
    private var outFormat: AVAudioFormat?
    private var pcm = Data()
    private var peak: Float = 0

    private(set) var isRunning = false


    var onLevel: ((Float) -> Void)?




    func requestPermission() async -> Bool {
        await withCheckedContinuation { continuation in
            AVAudioApplication.requestRecordPermission { granted in
                continuation.resume(returning: granted)
            }
        }
    }



    func start() throws {
        discardInput()
        let session = AVAudioSession.sharedInstance()





        try session.setCategory(.playAndRecord, mode: .default,
                                options: [.mixWithOthers, .defaultToSpeaker])
        try session.setActive(true, options: [])
        try? session.overrideOutputAudioPort(.speaker)

        let engine = AVAudioEngine()
        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw CaptureError.noInput
        }
        guard let outputFormat = AVAudioFormat(commonFormat: .pcmFormatInt16,
                                               sampleRate: Self.targetRate,
                                               channels: 1,
                                               interleaved: true),
              let converter = AVAudioConverter(from: inputFormat, to: outputFormat) else {
            throw CaptureError.converterFailed("\(inputFormat.sampleRate)Hz → 8000Hz")
        }

        self.converter = converter
        self.outFormat = outputFormat
        lock.lock()
        pcm.removeAll(keepingCapacity: true)
        peak = 0
        lock.unlock()

        input.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { [weak self] buffer, _ in
            self?.consume(buffer)
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)

            restorePlaybackSession()
            throw CaptureError.engineFailed(error.localizedDescription)
        }
        self.engine = engine
        isRunning = true
    }


    func snapshot() -> (pcm: Data, peak: Float) {
        lock.lock()
        defer { lock.unlock() }
        return (pcm, peak)
    }





    @discardableResult
    func stop() -> (pcm: Data, peak: Float) {
        let wasRunning = isRunning
        if wasRunning, let engine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        self.engine = nil
        isRunning = false
        let result = snapshot()
        discardInput()
        if wasRunning { restorePlaybackSession() }
        return result
    }

    func cancel() {
        _ = stop()
    }



    private func discardInput() {
        converter = nil
        outFormat = nil
        lock.lock()
        pcm.removeAll(keepingCapacity: false)
        peak = 0
        lock.unlock()
    }

    private func consume(_ buffer: AVAudioPCMBuffer) {
        guard let converter, let outFormat else { return }
        let ratio = Self.targetRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard capacity > 0,
              let out = AVAudioPCMBuffer(pcmFormat: outFormat, frameCapacity: capacity) else { return }

        var supplied = false
        var conversionError: NSError?
        let status = converter.convert(to: out, error: &conversionError) { _, outStatus in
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
        for i in 0..<frames {
            let value = Float(samples[0][i]) / 32768
            sum += Double(value * value)
            localPeak = max(localPeak, abs(value))
        }
        let rms = frames > 0 ? Float((sum / Double(frames)).squareRoot()) : 0

        lock.lock()
        pcm.append(chunk)
        peak = max(peak, localPeak)
        lock.unlock()

        DispatchQueue.main.async { [weak self] in
            self?.onLevel?(rms)
        }
    }

    private func restorePlaybackSession() {
        let session = AVAudioSession.sharedInstance()





        try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true, options: [])
    }
}
