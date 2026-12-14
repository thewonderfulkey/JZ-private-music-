import Foundation
import JZCore

/// 本地文件与已有在线曲目的同一首判定（FR-LIB-008）。
///
/// 只复用 `IdentityEngine.verdict` 这一套身份原语：版本类、歌名、歌手、时长容差都在引擎里，
/// 这里不写第二套 `contains` / 相似度 / 手工阈值。
public protocol LocalDuplicateJudging: Sendable {
    /// 在已有下载记录里找与 `track` 同一首的那条；没有返回 nil。
    func duplicateID(for track: DisplayedTrack, in records: [DownloadItem]) async -> DownloadID?
}

public struct LocalDedupe: LocalDuplicateJudging {
    public init() {}

    public func duplicateID(for track: DisplayedTrack, in records: [DownloadItem]) async -> DownloadID? {
        let candidate = track.recordingRef
        for record in records {
            let existing = record.track.recordingRef
            // 双向都过才算同一首：`IdentityEngine.versionAllows` 有方向（studio 可顶替 live，
            // 反之不行），只判单向会把 live 文件并到 studio 记录或反过来，版本类必须先对齐。
            guard IdentityEngine.verdict(existing, candidate).isSame,
                  IdentityEngine.verdict(candidate, existing).isSame else { continue }
            return record.id
        }
        return nil
    }
}
