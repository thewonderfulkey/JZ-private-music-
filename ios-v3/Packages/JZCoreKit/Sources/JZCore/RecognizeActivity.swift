import Foundation

/// 识曲实时活动（灵动岛 / 锁屏小卡）的展示阶段（T107）。
/// 与 `RecognizeState` 的展示态一一对应；只用于纯快照，不参与识别状态机。
public enum RecognizeActivityPhase: String, Codable, Hashable, Sendable {
    case listening
    case resolving
    case result
    case noMatch
    case failed
}

/// 识曲实时活动的纯状态输入（JZCore 无 UI 依赖）。
/// `RecognizeModel` 把 `RecognizeState` + `isSessionActive` 映射到这里：
/// - 结果直接带 `RecognizeResult`（标题/歌手取 `main`，与结果卡/播放页同源）；
/// - failed 带上模型已算好的失败标题/说明（文案仍只来自 `FailureCopy`）。
public enum RecognizeActivityState: Equatable, Sendable {
    case idle
    case listening(remainingSeconds: Int, totalSeconds: Int)
    case resolving
    case result(RecognizeResult)
    case noMatch
    case failed(title: String, detail: String)
}

/// 系统实时活动（灵动岛/锁屏）内容状态：App 与 Widget 共用同一份 JZCore 类型。
///
/// 只带文字/秒数（Codable/Hashable/Sendable），不带封面图、不读主 App 文件、不用 App Group。
/// 文案字段的文案模板在 `RecognizeCopy`；本结构只承载数据。
public struct RecognizeActivitySnapshot: Codable, Hashable, Sendable {
    /// 当前阶段（listening/resolving/result/noMatch/failed）。
    public let phase: RecognizeActivityPhase
    /// listening 的剩余秒数（其余阶段为 0）。
    public let remainingSeconds: Int
    /// 本轮总秒数（12/15/20；非 listening 为 0）。
    public let totalSeconds: Int
    /// result 的歌名（无主结果时为听到的候选，与结果卡同源）。
    public let title: String
    /// result 的歌手行（同上；空字符串 = 无）。
    public let artist: String
    /// failed 的标题（来自 `FailureCopy`；其余阶段为空）。
    public let failureTitle: String
    /// failed 的说明（来自 `FailureCopy`；其余阶段为空）。
    public let failureDetail: String

    public init(phase: RecognizeActivityPhase,
                remainingSeconds: Int,
                totalSeconds: Int,
                title: String,
                artist: String,
                failureTitle: String,
                failureDetail: String) {
        self.phase = phase
        self.remainingSeconds = remainingSeconds
        self.totalSeconds = totalSeconds
        self.title = title
        self.artist = artist
        self.failureTitle = failureTitle
        self.failureDetail = failureDetail
    }
}

/// 识曲实时活动发布端口（T107）。
///
/// JZCore 只定义协议；ActivityKit 适配器在 App 目标（`RecognizeActivityPublisherLive`），
/// Feature 层不 import ActivityKit（G02）。`nil` 表示结束当前活动（App 内不显示小卡）。
@MainActor
public protocol RecognitionActivityPublishing: Sendable {
    func publish(_ snapshot: RecognizeActivitySnapshot?) async
}
