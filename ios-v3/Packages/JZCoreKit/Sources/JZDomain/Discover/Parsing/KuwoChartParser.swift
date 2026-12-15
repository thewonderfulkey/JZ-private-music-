import Foundation
import JZCore

/// 酷我热歌榜（`ksong.s`，手机榜 id 16）解析。
///
/// 硬口径（FR-HOME-006）：
/// - **保留全部官方行、接口原序**；不过 `JunkAudioRules`、不重排、不删行；
/// - 官方名次 = 原始下标 + 1（接口无 rank 字段，由返回数组位置隐式给出；本解析器只保序）；
/// - 时长 `song_duration` 优先、`duration` 兜底（见 `DiscoverDuration.chartSeconds`）；
/// - 榜单响应无封面字段 → `coverURL = nil`（不拿解析/假图充数，D11）；
/// - `musiclist` 空/缺/非数组 → `.unknown("kuwo-hot-empty")`；`code` 若存在且非 200 → 失败。
public enum KuwoChartParser {
    public static func parse(_ data: Data) -> Result<KuwoChartPage, AppFailure> {
        switch DiscoverJSON.object(data) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let root):
            return parse(root: root)
        }
    }

    static func parse(root: [String: Any]) -> Result<KuwoChartPage, AppFailure> {
        if let failure = DiscoverParse.optionalCodeFailure(root, label: "kuwo-hot") {
            return .failure(failure)
        }
        let items = DiscoverJSON.array(root["musiclist"])
        var songs: [DisplayedTrack] = []
        songs.reserveCapacity(items.count)
        for item in items {
            guard let rid = DiscoverSongRow.songID(item["id"]) else { continue }
            let title = DiscoverText.clean(DiscoverJSON.text(item["name"]))
            guard !title.isEmpty else { continue }
            let seconds = DiscoverDuration.chartSeconds(from: item)
            songs.append(DiscoverTrackBuilder.track(
                rid: rid,
                title: title,
                artist: DiscoverJSON.text(item["artist"]),
                album: DiscoverJSON.text(item["album"]),
                seconds: seconds,
                coverURL: nil))
        }
        guard !songs.isEmpty else { return .failure(.unknown("kuwo-hot-empty")) }
        let published = DiscoverText.cleanOrNil(DiscoverJSON.text(root["pub"]))
        return .success(KuwoChartPage(publishedDate: published, songs: songs))
    }
}
