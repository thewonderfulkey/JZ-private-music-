import Foundation
import JZCore

/// 酷我歌单解析：最新单曲（`playListInfo` + 稳定排序）、歌单广场（`getRcmPlayList`）、歌单详情（`playListInfo` 原序）。
public enum KuwoPlaylistParser {
    /// 最新单曲：`data.musicList[]` 解析后按 FR-HOME-008 稳定排序去重（`DiscoverLatestRules.ordered`）。
    /// 空/缺 `musicList` → `.unknown("kuwo-latest-empty")`；`code` 须 200。
    public static func parseLatest(_ data: Data) -> Result<[DiscoverRelease], AppFailure> {
        switch DiscoverJSON.object(data) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let root):
            if let failure = DiscoverParse.requireOK(root, label: "kuwo-latest") {
                return .failure(failure)
            }
            switch rows(from: root, label: "kuwo-latest") {
            case .failure(let failure):
                return .failure(failure)
            case .success(let parsed):
                let releases = parsed.map {
                    DiscoverRelease(track: $0.track, releaseDate: $0.releaseDate)
                }
                let ordered = DiscoverLatestRules.ordered(releases)
                guard !ordered.isEmpty else { return .failure(.unknown("kuwo-latest-empty")) }
                return .success(ordered)
            }
        }
    }

    /// 歌单广场：`data.data[]` → 歌单摘要；`total = data.total`；封面 `img | img1` 升 https；
    /// 缺 id/名称的行丢弃（数据有效性）；空列表 → `.unknown("kuwo-square-empty")`；`code` 须 200。
    public static func parseSquare(_ data: Data) -> Result<PlaylistSquarePage, AppFailure> {
        switch DiscoverJSON.object(data) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let root):
            if let failure = DiscoverParse.requireOK(root, label: "kuwo-square") {
                return .failure(failure)
            }
            guard let payload = root["data"] as? [String: Any] else {
                return .failure(.unknown("kuwo-square-empty"))
            }
            let rawItems = DiscoverJSON.array(payload["data"])
            var items: [PlaylistSummary] = []
            items.reserveCapacity(rawItems.count)
            for item in rawItems {
                guard let id = DiscoverSongRow.songID(item["id"]) else { continue }
                let name = DiscoverText.clean(DiscoverJSON.text(item["name"]))
                guard !name.isEmpty else { continue }
                let coverRaw = DiscoverText.firstNonEmpty([
                    DiscoverJSON.text(item["img"]),
                    DiscoverJSON.text(item["img1"]),
                ])
                let cover = ImagePolicy.upgradedURLString(coverRaw)
                let creator = DiscoverText.clean(DiscoverJSON.text(item["uname"]))
                let songCount = DiscoverJSON.number(item["total"]) ?? 0
                let playCount = DiscoverJSON.number(item["listencnt"]) ?? 0
                items.append(PlaylistSummary(
                    id: id,
                    name: name,
                    coverURL: cover,
                    creator: creator,
                    songCount: songCount,
                    playCount: playCount))
            }
            guard !items.isEmpty else { return .failure(.unknown("kuwo-square-empty")) }
            let total = DiscoverJSON.number(payload["total"]) ?? items.count
            return .success(PlaylistSquarePage(total: total, items: items))
        }
    }

    /// 歌单详情：**保持接口顺序**（不排序、不过 Junk 过滤）；
    /// `totalSongCount = data.total`、`playCount = data.listencnt`、`creator = data.userName | uname`、
    /// `coverURL = data.img`（https）；`id = data.id | requestedID`。
    /// 空/缺 `musicList` → `.unknown("kuwo-detail-empty")`；`code` 须 200。
    public static func parseDetail(_ data: Data,
                                   requestedID: String = "") -> Result<KuwoPlaylistDetail, AppFailure> {
        switch DiscoverJSON.object(data) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let root):
            if let failure = DiscoverParse.requireOK(root, label: "kuwo-detail") {
                return .failure(failure)
            }
            guard let payload = root["data"] as? [String: Any] else {
                return .failure(.unknown("kuwo-detail-empty"))
            }
            switch rows(from: root, label: "kuwo-detail") {
            case .failure(let failure):
                return .failure(failure)
            case .success(let parsed):
                let songs = parsed.map(\.track)
                let responseID = DiscoverSongRow.songID(payload["id"]) ?? ""
                let identifier = responseID.isEmpty ? requestedID : responseID
                let name = DiscoverText.clean(DiscoverJSON.text(payload["name"]))
                let creator = DiscoverText.firstNonEmpty([
                    DiscoverJSON.text(payload["userName"]),
                    DiscoverJSON.text(payload["uname"]),
                ]) ?? ""
                let cover = ImagePolicy.upgradedURLString(DiscoverJSON.text(payload["img"]))
                let total = DiscoverJSON.number(payload["total"]) ?? songs.count
                let playCount = DiscoverJSON.number(payload["listencnt"]) ?? 0
                return .success(KuwoPlaylistDetail(
                    id: identifier,
                    name: name,
                    coverURL: cover,
                    creator: creator,
                    totalSongCount: total,
                    playCount: playCount,
                    songs: songs))
            }
        }
    }

    // MARK: - 行解析

    private static func rows(from root: [String: Any],
                             label: String) -> Result<[(track: DisplayedTrack, releaseDate: String?)], AppFailure> {
        guard let payload = root["data"] as? [String: Any] else {
            return .failure(.unknown("\(label)-empty"))
        }
        let rawItems = DiscoverJSON.array(payload["musicList"])
        var parsed: [(track: DisplayedTrack, releaseDate: String?)] = []
        parsed.reserveCapacity(rawItems.count)
        for item in rawItems {
            if let row = DiscoverSongRow.parse(item, coverKeys: ["pic"]) {
                parsed.append(row)
            }
        }
        guard !parsed.isEmpty else { return .failure(.unknown("\(label)-empty")) }
        return .success(parsed)
    }
}
