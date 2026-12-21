import Foundation
import JZCore

/// QQ 歌单解析（纯函数；旧版 `fcg_ucc_getcdinfo_byids_cp` 字段口径）。
///
/// - `code` 若存在必须为 0（`subcode` 不单独判；`code=0` 但 `cdlist` 空 → 打不开）；
/// - `cdlist[0]`：`dissname`/`nickname`/`nick`/`logo`/`songnum`/`songlist[]`；
/// - 单曲：`mid`（缺/空丢弃）、`name`（缺/空丢弃）、`singer[].name`（数组保留）、`album.name`、
///   `album.mid` 拼封面、`interval` 秒；重复 `mid` 只留第一次；
/// - 解析层不按 1000 外的地方截断；引擎统一截断，这里只早停 `maxSongs`。
public enum QQPlaylistParser {
    public static func parse(_ data: Data, sourceID: String) -> Result<PlaylistImportDraft, AppFailure> {
        switch DiscoverJSON.object(data) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let root):
            if let code = DiscoverJSON.number(root["code"]), code != 0 {
                return .failure(.unknown(ImportFailureCode.unavailable))
            }
            guard let cdlist = root["cdlist"] as? [[String: Any]], let cd = cdlist.first else {
                return .failure(.unknown(ImportFailureCode.unavailable))
            }
            let rawSongs = DiscoverJSON.array(cd["songlist"])
            var tracks: [Track] = []
            tracks.reserveCapacity(rawSongs.count)
            for item in rawSongs {
                guard let mid = DiscoverJSON.text(item["mid"])?
                    .trimmingCharacters(in: .whitespacesAndNewlines), !mid.isEmpty else { continue }
                let name = DiscoverText.clean(DiscoverJSON.text(item["name"]))
                guard !name.isEmpty else { continue }
                let singers = (item["singer"] as? [[String: Any]] ?? [])
                    .compactMap { DiscoverJSON.text($0["name"]) }
                    .map(DiscoverText.clean)
                    .filter { !$0.isEmpty }
                let album = item["album"] as? [String: Any]
                let albumName = DiscoverText.clean(DiscoverJSON.text(album?["name"]))
                let albumMid = DiscoverJSON.text(album?["mid"])?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let cover = albumMid.isEmpty
                    ? nil
                    : ImagePolicy.upgradedURLString(
                        "https://y.gtimg.cn/music/photo_new/T002R300x300M000\(albumMid).jpg")
                let duration = TimeInterval(DiscoverJSON.number(item["interval"]) ?? 0)
                tracks.append(ImportRules.makeTrack(platform: .qq, platformID: mid,
                                                    title: name, artists: singers,
                                                    album: albumName, duration: duration,
                                                    coverURL: cover))
            }
            let deduped = ImportRules.dedupeTracks(tracks)
            guard !deduped.isEmpty else { return .failure(.unknown(ImportFailureCode.empty)) }
            let capped = Array(deduped.prefix(ImportPolicies.maxSongs))
            let reported = DiscoverJSON.number(cd["songnum"])
            let truncated = deduped.count > capped.count
                || ((reported ?? 0) > ImportPolicies.maxSongs && capped.count >= ImportPolicies.maxSongs)
            let creator = DiscoverText.clean(DiscoverJSON.text(cd["nickname"]) ?? DiscoverJSON.text(cd["nick"]) ?? "")
            return .success(PlaylistImportDraft(
                platform: .qq,
                sourceID: sourceID,
                name: DiscoverText.clean(DiscoverJSON.text(cd["dissname"])),
                creator: creator,
                coverURL: ImagePolicy.upgradedURLString(DiscoverJSON.text(cd["logo"])),
                songs: capped,
                reportedTotal: reported,
                truncated: truncated))
        }
    }
}
