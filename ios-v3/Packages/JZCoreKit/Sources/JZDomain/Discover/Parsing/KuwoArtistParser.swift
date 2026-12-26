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
                let name = ArtistText.sanitize(DiscoverJSON.text(item["name"]) ?? "")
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
                    alias: sanitizedAlias(DiscoverJSON.text(item["aartist"])),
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

    /// 歌手搜索档案：`search.kuwo.cn/r.s?ft=artist` 的 `'abslist'`（ARTISTID / ARTIST / AARTIST / PICPATH /
    /// SONGNUM / ALBUMNUM / ARTISTFANS）。只解析字段，不排序（排序/截断在仓库 `DiscoverArtistSearchRank`）；
    /// 空列表/解码失败 → failure。头像相对路径补 `https://img1.kuwo.cn/star/starheads/`。
    public static func parseSearchProfiles(_ data: Data) -> Result<[ArtistSummary], AppFailure> {
        guard let text = String(data: data, encoding: .utf8) else { return .failure(.decodeFailed) }
        let records = KuwoSearchParser.records(from: text)
        var items: [ArtistSummary] = []
        for record in records {
            let id = (DiscoverJSON.text(record["ARTISTID"]) ?? "").trimmingCharacters(in: .whitespaces)
            let rawName = DiscoverJSON.text(record["ARTIST"]) ?? ""
            let name = ArtistText.sanitize(rawName)
            guard !id.isEmpty, !name.isEmpty else { continue }
            let alias = sanitizedAlias(DiscoverJSON.text(record["AARTIST"]))
            let rawPic = (DiscoverJSON.text(record["PICPATH"]) ?? "").trimmingCharacters(in: .whitespaces)
            let avatar: String?
            if rawPic.isEmpty {
                avatar = nil
            } else if rawPic.hasPrefix("http://") || rawPic.hasPrefix("https://") {
                avatar = ImagePolicy.upgradedURLString(rawPic)
            } else {
                avatar = ImagePolicy.upgradedURLString("https://img1.kuwo.cn/star/starheads/" + rawPic)
            }
            items.append(ArtistSummary(
                id: id,
                name: name,
                alias: alias,
                avatarURL: avatar,
                fans: DiscoverJSON.number(record["ARTISTFANS"]) ?? 0,
                songCount: DiscoverJSON.number(record["SONGNUM"]) ?? 0,
                albumCount: DiscoverJSON.number(record["ALBUMNUM"]) ?? 0))
        }
        // 服务端 200 但 0 条 = 没有匹配歌手（空结果不是网络失败，交给 UI 的空态）。
        return .success(items)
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

    /// 歌手别名：与 name 同一清洗口径（连续斜杠折叠为单个 `/`，空 → nil）。
    private static func sanitizedAlias(_ raw: String?) -> String? {
        let alias = ArtistText.sanitize(raw ?? "")
        return alias.isEmpty ? nil : alias
    }
}
