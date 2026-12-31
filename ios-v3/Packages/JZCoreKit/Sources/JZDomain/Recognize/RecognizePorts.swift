import Foundation
import JZCore

/// 一次采集快照：PCM（8k 单声道 Int16，只在内存）+ 峰值（0…1）。
public struct RecognizeCaptureSnapshot: Equatable, Sendable {
    public let pcm: Data
    public let peak: Float

    public init(pcm: Data, peak: Float) {
        self.pcm = pcm
        self.peak = peak
    }
}

/// 麦克风采集端口（JZAudio 实现；只内存、不落盘、不上传录音）。
public protocol RecognizeAudioCapturePort: Sendable {
    /// 会话级音频会话（T107）：一次识别会话只获取一次（权限通过后、第一轮采集前），
    /// 会话结束（结果/失败/取消）才释放。轮与轮之间不重设 AVAudioSession category——
    /// iOS 在后台拒绝改 category，每轮重开会把“离开 App 继续听”打成“没采到声音”。
    func beginSession() async throws(AppFailure)
    func endSession() async
    func requestPermission() async -> Bool
    func startCapture() async throws(AppFailure)
    func snapshot() async -> RecognizeCaptureSnapshot
    func stopCapture() async -> RecognizeCaptureSnapshot
    func cancelCapture() async
    func levels() async -> AsyncStream<Float>
}

/// 识别通道端口（酷狗 PCM 指纹 / 网易 afp 指纹；JZNetwork 适配器实现）。
public protocol RecognizeChannelPort: Sendable {
    var channel: RecognizeChannel { get }
    func identify(pcm: Data, before deadline: Deadline) async -> Result<[RecognizeCandidate], AppFailure>
}

/// 网易指纹编码端口（WKWebView 桥实现；酷狗通道不用）。
public protocol RecognizeFingerprintEncoding: Sendable {
    func encode(pcm16: Data, before deadline: Deadline) async -> Result<String, AppFailure>
}

/// 一秒节拍（可取消；测试注入假 ticker 瞬时推进）。
public protocol RecognizeTicking: Sendable {
    func tick() async throws
}

/// 采集前暂停本机播放（不自动恢复；FR-REC-002 / FR-PLAY-014）。
public protocol RecognizePlaybackPausing: Sendable {
    func pauseForRecognition() async
}

/// 打开系统设置（无麦克风权限时的「去设置」入口；由 Features/Model 注入，Engine 不依赖）。
public protocol SystemSettingsOpening: Sendable {
    func openAppSettings() async
}

/// 识曲失败种类（文案全部由 `FailureCopy` 映射；`noMatch` 是独立状态、不是 failure）。
public enum RecognizeFailure: Equatable, Sendable {
    case permissionDenied
    case captureUnavailable
    case tooQuiet
    case channelFailed(reason: String)
}

/// 识曲状态机（NFR-ARCH-006）：`idle → listening → resolving → result/noMatch/failed`；
/// 任何非终态可 `cancel()` 回 `idle`。
public enum RecognizeState: Equatable, Sendable {
    case idle
    case listening(remainingSeconds: Int, totalSeconds: Int)
    case resolving
    case result(RecognizeResult)
    case noMatch
    case failed(RecognizeFailure)
}

/// 识曲引擎对 Feature 暴露的最小接口（不暴露采集/搜索/身份/规则实现；G24 R2）。
public protocol RecognizeControlling: Sendable {
    func state() async -> RecognizeState
    func updates() async -> AsyncStream<RecognizeState>
    func levels() async -> AsyncStream<Float>
    /// 开始一轮识别（单轮；`.noMatch` 停在 noMatch，不自动续轮）。
    func start(seconds: Int) async
    /// 持续识别会话（T107）：一轮 `.noMatch` 自动再听一轮，直到 result/failed 或 cancel。
    func startSession(seconds: Int) async
    func cancel() async
    func history() async -> [DisplayedTrack]
    /// 只转发 `LibraryStore.clearRecognizeHistory()`；设置页清空仍走 SettingsModel 既有入口。
    func clearHistory() async
}

public extension RecognizeControlling {
    /// 默认回退到单轮 `start`（测试假件/旧实现不必实现会话循环）；真实引擎 `RecognizeEngine` 实现循环。
    func startSession(seconds: Int) async {
        await start(seconds: seconds)
    }
}
