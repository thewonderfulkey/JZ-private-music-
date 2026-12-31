import Foundation
import JZCore

/// T106：把封面/歌名/歌手/专辑写进分享临时音频文件。
/// 唯一取封面：`fetchCoverData`（CoverResolver + RemoteImageLoading）；唯一写标签：`TagWritingPort`。
/// 只接受 `.written`（轨道原地写 + 回读一致）；`sidecarOnly`/缺封面/失败都不算成功，调用方负责清理临时文件。
extension LocalLibrary: ShareMetadataEmbedding {
    public func embedShareMetadata(for track: DisplayedTrack,
                                   filePath: String,
                                   container: AudioContainer) async -> ShareMetadataEmbeddingOutcome {
        await start()
        guard LocalLibraryPolicies.Writeback.canWriteInPlace(container) else {
            return .sidecarOnly
        }
        guard let coverData = await fetchCoverData(for: track,
                                                   maxPixel: SharePolicies.coverMaxPixel) else {
            return .missingCover
        }
        let fields = TagFieldSet(title: track.title,
                                 artist: track.artistLine,
                                 album: track.album,
                                 lyrics: nil,
                                 coverData: coverData,
                                 container: container,
                                 duration: track.duration)
        let outcome = await writer.write(fields, toPath: filePath)
        switch outcome {
        case .written:
            return .written
        case .sidecarOnly:
            return .sidecarOnly
        case .failed(let failure):
            return .failed(failure)
        }
    }
}
