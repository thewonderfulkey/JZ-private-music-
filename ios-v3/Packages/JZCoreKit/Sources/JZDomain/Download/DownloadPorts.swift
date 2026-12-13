import Foundation
import JZCore

/// 下载选档结果：只解析，不落盘（FR-DL-002：选档后先核实际能拿到什么）。
public struct DownloadPreparation: Equatable, Sendable {
    public let track: DisplayedTrack
    public let requestedQuality: QualityTier
    public let actualQuality: QualityTier
    public let backend: BackendID
    public let container: AudioContainer
    /// 已过闸的音频。**不向视图暴露直链**（FR-SRC-010）：视图只读 facts / backend。
    public let audio: ResolvedAudio

    public init(track: DisplayedTrack, requestedQuality: QualityTier,
                actualQuality: QualityTier, backend: BackendID,
                container: AudioContainer, audio: ResolvedAudio) {
        self.track = track
        self.requestedQuality = requestedQuality
        self.actualQuality = actualQuality
        self.backend = backend
        self.container = container
        self.audio = audio
    }

    /// 实际档位低于所选：必须先问用户，不许悄悄降级（FR-DL-002）。
    public var needsConfirmation: Bool {
        actualQuality.rank < requestedQuality.rank
    }
}

public enum DownloadPreparationResult: Equatable, Sendable {
    case ready(DownloadPreparation)
    case failed(AppFailure)
}

/// 已落盘的文件。
public struct DownloadedFile: Equatable, Sendable {
    public let trackID: TrackID
    public let url: URL
    public let fileName: String
    public let bytes: Int64
    public let quality: QualityTier
    public let backend: BackendID
    public let container: AudioContainer

    public init(trackID: TrackID, url: URL, fileName: String, bytes: Int64,
                quality: QualityTier, backend: BackendID, container: AudioContainer) {
        self.trackID = trackID
        self.url = url
        self.fileName = fileName
        self.bytes = bytes
        self.quality = quality
        self.backend = backend
        self.container = container
    }
}

public enum DownloadOutcome: Equatable, Sendable {
    case saved(DownloadedFile)
    case failed(AppFailure)
}

/// 下载唯一入口（FR-DL-001）：播放页/结果行/收藏页/下载页都调这一个。
/// 两段式：`prepare` 只解析选档，`commit` 才落盘——"只有低档先问用户"必须发生在两者之间。
public protocol DownloadServing: Sendable {
    func prepare(_ track: DisplayedTrack, quality: QualityTier) async -> DownloadPreparationResult
    func commit(_ preparation: DownloadPreparation) async -> DownloadOutcome
    func downloadedFile(for id: TrackID) async -> DownloadedFile?
}
