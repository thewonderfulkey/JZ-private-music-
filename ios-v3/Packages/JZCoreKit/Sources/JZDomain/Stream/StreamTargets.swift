import Foundation
import JZCore

/// 取流目标构造的唯一 helper（G23：`PlaybackTarget(` 只允许出现在 Playback/Stream/Download 层）。
///
/// T80 助眠钢琴的曲目来自公开歌单快照（`Track`，平台 id + 元数据就是取流身份，没有外部榜单解析），
/// 展示身份与取流身份同源：复用 `DownloadRecordCodec.displayTrack` 的 Track → 展示投影，不另写映射。
public enum StreamTargets {
    public static func target(for track: Track) -> PlaybackTarget {
        PlaybackTarget(display: DownloadRecordCodec.displayTrack(from: track))
    }
}
