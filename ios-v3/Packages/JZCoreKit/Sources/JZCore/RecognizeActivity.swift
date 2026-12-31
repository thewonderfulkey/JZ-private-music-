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
/// 只带文字/秒数/收藏状态（Codable/Hashable/Sendable），不带封面图、不读主 App 文件、不用 App Group。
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
    /// T110：result 的主结果是否已收藏（App 写入；Widget 只读显示「收藏/已收藏」）。
    public let isFavorite: Bool
    /// T112：listening 的结束时间（epoch 秒；整轮固定不变）——Widget 用 `Text(timerInterval:)`
    /// 原生走秒，App 不再每秒 update 活动（避免灵动岛每秒重绘闪动）。旧 JSON 缺失为 nil。
    public let listeningEndsAt: Double?

    public init(phase: RecognizeActivityPhase,
                remainingSeconds: Int,
                totalSeconds: Int,
                title: String,
                artist: String,
                failureTitle: String,
                failureDetail: String,
                isFavorite: Bool = false,
                listeningEndsAt: Double? = nil) {
        self.phase = phase
        self.remainingSeconds = remainingSeconds
        self.totalSeconds = totalSeconds
        self.title = title
        self.artist = artist
        self.failureTitle = failureTitle
        self.failureDetail = failureDetail
        self.isFavorite = isFavorite
        self.listeningEndsAt = listeningEndsAt
    }

    private enum CodingKeys: String, CodingKey {
        case phase, remainingSeconds, totalSeconds, title, artist
        case failureTitle, failureDetail, isFavorite, listeningEndsAt
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        phase = try container.decode(RecognizeActivityPhase.self, forKey: .phase)
        remainingSeconds = try container.decode(Int.self, forKey: .remainingSeconds)
        totalSeconds = try container.decode(Int.self, forKey: .totalSeconds)
        title = try container.decode(String.self, forKey: .title)
        artist = try container.decode(String.self, forKey: .artist)
        failureTitle = try container.decode(String.self, forKey: .failureTitle)
        failureDetail = try container.decode(String.self, forKey: .failureDetail)
        isFavorite = try container.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        listeningEndsAt = try container.decodeIfPresent(Double.self, forKey: .listeningEndsAt)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(phase, forKey: .phase)
        try container.encode(remainingSeconds, forKey: .remainingSeconds)
        try container.encode(totalSeconds, forKey: .totalSeconds)
        try container.encode(title, forKey: .title)
        try container.encode(artist, forKey: .artist)
        try container.encode(failureTitle, forKey: .failureTitle)
        try container.encode(failureDetail, forKey: .failureDetail)
        try container.encode(isFavorite, forKey: .isFavorite)
        try container.encodeIfPresent(listeningEndsAt, forKey: .listeningEndsAt)
    }

    // T110：小卡上的动作由阶段唯一决定（按钮显隐只读这里，Widget 不另写一套阶段判断）。
    public var showsCancelAction: Bool {
        phase == .listening || phase == .resolving
    }

    public var showsViewResultAction: Bool {
        phase != .result
    }

    /// T109：没听出/失败后必须手动点「重试」，不自动续轮。
    public var showsManualRetry: Bool {
        phase == .noMatch || phase == .failed
    }

    /// T110：识别成功后显示「播放 / 收藏(已收藏) / 继续识别」（与华为录屏一致）。
    public var showsResultActions: Bool {
        phase == .result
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
