import Foundation
import JZCore

/// 分享歌曲文件元数据内嵌结果：只有 `.written` 才算成功。
/// - `.missingCover`：没有可用封面，不能静默发无信息文件；
/// - `.sidecarOnly`：该容器不能原地写封面（由 `TagWritingPort` 返回）；
/// - `.failed`：写入/回读失败。
public enum ShareMetadataEmbeddingOutcome: Equatable, Sendable {
    case written
    case missingCover
    case sidecarOnly
    case failed(AppFailure)

    public var isWritten: Bool { self == .written }
}

/// 把封面/歌名/歌手/专辑写进分享临时音频文件的唯一端口（`LocalLibrary` 实现）。
/// 复用 `TagWritingPort` + `CoverResolving` + `RemoteImageLoading`；不得写用户下载目录。
public protocol ShareMetadataEmbedding: Sendable {
    func embedShareMetadata(for track: DisplayedTrack,
                            filePath: String,
                            container: AudioContainer) async -> ShareMetadataEmbeddingOutcome
}
