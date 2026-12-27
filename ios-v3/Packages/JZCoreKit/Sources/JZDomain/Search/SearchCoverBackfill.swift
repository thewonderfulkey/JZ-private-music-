import Foundation
import JZCore

/// 搜索结果“同一结果集内”的跨源封面回填（T42）。
///
/// 背景：酷我搜索响应只给部分行专辑封面（真实夹具 20 条中 9 条），其余行的封面原本只能
/// 交给 `CoverResolver` 兜底引擎（要发外部搜索请求，且有 20 次/分、60 次/启动预算）；
/// 搜索一次返回四平台各 20 条，同一首歌常常在其它平台那一行已经带着封面——直接在手里复用即可，
/// 不额外联网、不占用兜底预算。
///
/// 口径（与封面兜底同一套身份闸，不另写规则）：
/// - 只给**自身没有可用远程封面**的保留行补图；
/// - 候选池 = 本次搜索的保留行 + 被折叠的 `alternates`（其它平台/其它版本）；
/// - 只从**其它平台**的候选里挑，且必须过 `CoverMatch.accepts`（版本/歌手/标题证据/4s 时长闸）；
/// - 只是**展示映射**（`[TrackID: String]`）：不改 `DisplayedTrack`（let），不写收藏/最近/下载记录。
public enum SearchCoverBackfill {
    public static func covers(songs: [DisplayedTrack],
                              alternates: [TrackID: [DisplayedTrack]]) -> [TrackID: String] {
        let pool = songs + alternates.values.flatMap { $0 }
        var out: [TrackID: String] = [:]
        for song in songs where CoverMatch.acceptableRemoteURL(song.coverURL) == nil {
            let candidates = pool.filter { $0.id != song.id && $0.platform != song.platform }
            if let url = CoverMatch.pickFirstCoverURL(from: candidates, for: song) {
                out[song.id] = url
            }
        }
        return out
    }
}
