import Foundation

/// 识曲通道（酷狗 PCM 指纹 / 网易 afp 指纹；FR-REC-003）。
public enum RecognizeChannel: String, Codable, Sendable, CaseIterable, Equatable {
    case kugou
    case netease
}

/// 平台原唱标记（酷狗 `is_original`：0 未知 / 1 原唱 / 2 翻唱 / 4 原唱但非该录音室版本）。
/// 只认平台证据；`unknown` 不得出「原唱」（FR-REC-007）。
public enum RecognizeOriginalMark: Int, Codable, Sendable, Equatable {
    case unknown = 0
    case original = 1
    case cover = 2
    case variant = 4
}

/// 一条通道候选（官方顺序由 `rank` 表示；解析器保持官方原序）。
public struct RecognizeCandidate: Equatable, Hashable, Sendable {
    public let title: String
    public let artists: [String]
    public let album: String
    /// 平台给的时长（秒）；`0` = 未知。
    public let duration: TimeInterval
    public let channel: RecognizeChannel
    /// 通道官方序（0 起；解析时按保留顺序编号）。
    public let rank: Int
    public let originalMark: RecognizeOriginalMark

    public init(title: String, artists: [String], album: String = "",
                duration: TimeInterval, channel: RecognizeChannel, rank: Int,
                originalMark: RecognizeOriginalMark = .unknown) {
        self.title = title
        self.artists = artists
        self.album = album
        self.duration = duration
        self.channel = channel
        self.rank = rank
        self.originalMark = originalMark
    }

    /// 歌手展示行（与搜索/展示统一用 `/` 连接）。
    public var artistLine: String {
        artists.joined(separator: "/")
    }

    /// 复用唯一身份引擎的录音引用（时长未知传 nil，与 `DisplayedTrack.recordingRef` 口径一致）。
    public var recordingRef: RecordingRef {
        RecordingRef(title: title, artists: artists, album: album,
                     duration: duration > 0 ? duration : nil)
    }
}

/// 「其他版本」一行：展示快照 + 平台证据徽标（nil = 无证据不标）。
public struct RecognizeVersionRow: Equatable, Hashable, Sendable {
    public let track: DisplayedTrack
    public let badge: String?

    public init(track: DisplayedTrack, badge: String?) {
        self.track = track
        self.badge = badge
    }
}

/// 一次识曲的结果：`main` 是将要播放的那一条（nil = 不给播放键）；候选只进 `evidence`。
public struct RecognizeResult: Equatable, Sendable {
    /// 识别依据里的候选（听到的那条；fallback 时为平台标原唱的那条）。
    public let heard: RecognizeCandidate
    /// 将要播放的那条；nil = 不给播放键（FR-REC-004/005/006）。
    public let main: DisplayedTrack?
    /// 原唱 / 原唱(Live) / 翻唱 / 片段 / 版本 / nil（只认平台证据）。
    public let mainBadge: String?
    /// 其他版本（展示序，≤10）。
    public let others: [RecognizeVersionRow]
    /// 识别依据整行（模板在 `RecognizeCopy`）。
    public let evidence: String

    public init(heard: RecognizeCandidate, main: DisplayedTrack?, mainBadge: String?,
                others: [RecognizeVersionRow], evidence: String) {
        self.heard = heard
        self.main = main
        self.mainBadge = mainBadge
        self.others = others
        self.evidence = evidence
    }
}
