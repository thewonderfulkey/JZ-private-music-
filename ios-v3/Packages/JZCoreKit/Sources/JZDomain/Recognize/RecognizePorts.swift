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
    /// 开始一轮识别（T109：只跑这一轮；`.noMatch`/失败都停在当前态，重试必须手动再调一次）。
    func start(seconds: Int) async
    func cancel() async
    /// T131：失败/没听出后是否允许后台保活音频会话等 45 秒重试窗口
    /// （App 非前台 + 开启后台识别时由 RecognizeModel 置 true；回 App / 关后台识别置 false）。
    func setBackgroundRetryAllowed(_ allowed: Bool) async
    /// T131：后台重试窗口状态（订阅先收到当前值，开/关时再收到一次）；模型据此收起灵动岛。
    func retryWindowUpdates() async -> AsyncStream<Bool>
    func history() async -> [DisplayedTrack]
    /// 只转发 `LibraryStore.clearRecognizeHistory()`；设置页清空仍走 SettingsModel 既有入口。
    func clearHistory() async
}
