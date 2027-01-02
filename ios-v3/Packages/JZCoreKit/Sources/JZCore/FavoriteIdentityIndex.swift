import Foundation

/// 收藏「心形」身份查询索引（T124 两类身份 + T126 列表热路径）。
///
/// 列表每一行在视图求值时都会问一次「这首是不是已收藏」。如果每次都构造 `RecordingRef`
/// （初始化会跑 `IdentityEngine.classifyVersion`，要扫歌名与专辑）再比别名，681 首下载库的
/// 首屏补行（8→80，共约 790 次行求值）和任何长列表都会反复做完整身份计算（T126：r73 切下载 Tab
/// 过渡冻结 0.27s 的实测根因之一）。
///
/// 这里先用便宜的歌名核心键（`IdentityEngine.identityKey(title:)`）分桶；只有桶命中才构造
/// 完整 `RecordingRef`，最终同录音判定仍只委托唯一的 `IdentityEngine.sameRecordingExactTitle`。
/// 同一行反复求值按 TrackID + 元数据指纹记忆；收藏变化时由调用方整个重建索引。
public final class FavoriteIdentityIndex {
    private struct Memo {
        let title: String
        let artists: [String]
        let album: String
        let duration: TimeInterval
        let isFavorite: Bool

        func isSameTrack(as track: DisplayedTrack) -> Bool {
            title == track.title && artists == track.artists && album == track.album
                && duration == track.duration
        }
    }

    private let refsByTitle: [String: [RecordingRef]]
    private var memo: [TrackID: Memo] = [:]

    public init(refs: [RecordingRef] = []) {
        var buckets: [String: [RecordingRef]] = [:]
        for ref in refs {
            buckets[IdentityEngine.identityKey(ref), default: []].append(ref)
        }
        self.refsByTitle = buckets
    }

    public convenience init(tracks: [DisplayedTrack]) {
        self.init(refs: tracks.map(\.recordingRef))
    }

    /// 索引里有没有收藏（没有任何收藏时列表行直接 false，不用算歌名核心）。
    public var isEmpty: Bool { refsByTitle.isEmpty }

    /// 与收藏里的任一录音是同一首：同名核心 + 同版本类 + 歌手别名身份 + 时长容差（唯一身份引擎口径）。
    public func matches(_ track: DisplayedTrack) -> Bool {
        guard !refsByTitle.isEmpty else { return false }
        if let cached = memo[track.id], cached.isSameTrack(as: track) { return cached.isFavorite }
        let key = IdentityEngine.identityKey(title: track.title)
        var hit = false
        if let bucket = refsByTitle[key], !bucket.isEmpty {
            let ref = track.recordingRef
            hit = bucket.contains { IdentityEngine.sameRecordingExactTitle($0, ref) }
        }
        memo[track.id] = Memo(title: track.title, artists: track.artists, album: track.album,
                              duration: track.duration, isFavorite: hit)
        return hit
    }
}
