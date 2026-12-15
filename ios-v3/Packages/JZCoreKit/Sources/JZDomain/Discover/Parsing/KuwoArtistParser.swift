import Foundation
import JZCore

/// 酷我歌手解析：`artistInfo`（目录）与 `artistMusic`（歌手歌曲，接口原序 50/页）。
public enum KuwoArtistParser {
    /// 歌手目录：`data.artistList[]`；头像 `pic300 | pic | pic120` 升 https；
    /// `alias = aartist`（空 → nil）；`fans/musicNum/albumNum`；`total = data.total`。
    /// 缺 id/名称的行丢弃（数据有效性）；空列表 → `.unknown("kuwo-artists-empty")`；`code` 须 200。
    public static func parseDirectory(_ data: Data) -> Result<ArtistPage, AppFailure> {
        switch DiscoverJSON.object(data) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let root):
            if let failure = DiscoverParse.requireOK(root, label: "kuwo-artists") {
                return .failure(failure)
            }
            guard let payload = root["data"] as? [String: Any] else {
                return .failure(.unknown("kuwo-artists-empty"))
            }
            let rawItems = DiscoverJSON.array(payload["artistList"])
            var items: [ArtistSummary] = []
            items.reserveCapacity(rawItems.count)
            for item in rawItems {
                guard let id = DiscoverSongRow.songID(item["id"]) else { continue }
                let name = DiscoverText.clean(DiscoverJSON.text(item["name"]))
                guard !name.isEmpty else { continue }
                let avatarRaw = DiscoverText.firstNonEmpty([
                    DiscoverJSON.text(item["pic300"]),
                    DiscoverJSON.text(item["pic"]),
                    DiscoverJSON.text(item["pic120"]),
                ])
                let avatar = ImagePolicy.upgradedURLString(avatarRaw)
                items.append(ArtistSummary(
                    id: id,
                    name: name,
                    alias: DiscoverText.cleanOrNil(DiscoverJSON.text(item["aartist"])),
                    avatarURL: avatar,
                    fans: DiscoverJSON.number(item["artistFans"]) ?? 0,
                    songCount: DiscoverJSON.number(item["musicNum"]) ?? 0,
                    albumCount: DiscoverJSON.number(item["albumNum"]) ?? 0))
            }
            guard !items.isEmpty else { return .failure(.unknown("kuwo-artists-empty")) }
            let total = DiscoverJSON.number(payload["total"]) ?? items.count
            return .success(ArtistPage(total: total, items: items))
        }
    }

    /// 歌手歌曲：`data.list[]`，**保持接口顺序**（不排序、不过 Junk 过滤）；封面 `pic | albumpic` 升 https；
    /// `total = data.total`。空列表 → `.unknown("kuwo-artist-songs-empty")`；`code` 须 200。
    public static func parseSongs(_ data: Data) -> Result<ArtistSongPage, AppFailure> {
        switch DiscoverJSON.object(data) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let root):
            if let failure = DiscoverParse.requireOK(root, label: "kuwo-artist-songs") {
                return .failure(failure)
            }
            guard let payload = root["data"] as? [String: Any] else {
                return .failure(.unknown("kuwo-artist-songs-empty"))
            }
            let rawItems = DiscoverJSON.array(payload["list"])
            var items: [DisplayedTrack] = []
            items.reserveCapacity(rawItems.count)
            for item in rawItems {
                if let row = DiscoverSongRow.parse(item, coverKeys: ["pic", "albumpic"]) {
                    items.append(row.track)
                }
            }
            guard !items.isEmpty else { return .failure(.unknown("kuwo-artist-songs-empty")) }
            let total = DiscoverJSON.number(payload["total"]) ?? items.count
            return .success(ArtistSongPage(total: total, items: items))
        }
    }
}
