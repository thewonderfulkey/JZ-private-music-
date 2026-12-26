import Foundation
import JZCore

/// 网易歌单详情页原始解析结果（尚未补歌/合并；适配器负责按 `trackIds` 批量补 `song/detail`）。
public struct NeteasePlaylistPage: Equatable, Sendable {
    public let sourceID: String
    public let name: String
    public let creator: String
    public let coverURL: String?
    public let reportedTotal: Int?
    /// 接口 `playCount`（缺失/负数 → 0；发现页歌单详情展示用）。
    public let playCount: Int
    /// 歌单顺序 id（已去重/去 0，最多 `ImportPolicies.maxSongs` 个）。
    public let trackIDs: [String]
    /// 原始有效 `trackIds` 数（用于判断是否超过 1000 截断）。
    public let trackIDCount: Int
    /// 详情接口 `tracks[]` 直接给的歌（**可能被截断**；如「我喜欢的音乐」只回 6 首）。
    public let songs: [Track]
}

/// 网易歌单解析（纯函数；`api/v6` 与 `api/v3`/v1 两套字段都认）。
///
/// 关键口径（旧版 2026-11-19「我喜欢的音乐 729 首只进 6 首」修复）：
/// - 详情 `tracks` 可能被服务端截断；`trackIds` 是全量顺序来源；
/// - 缺的 id 由适配器按 `ImportPolicies.neteaseSongBatch`（200）批量请求 `api/song/detail`；
/// - `merge` 按 `trackIds` 顺序合并，`trackIds` 里取不到的 id 跳过；
/// - `tracks` 与补歌 `songs` 两套字段：`ar/al/dt` 与 `artists/album/duration`（毫秒）都认；
/// - `playCount` 读取接口原值（缺失/负数 → 0），供发现页歌单详情展示。
public enum NeteasePlaylistParser {
    // MARK: 详情页

    public static func parseDetail(_ data: Data, requestedID: String) -> Result<NeteasePlaylistPage, AppFailure> {
        switch DiscoverJSON.object(data) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let root):
            if let code = DiscoverJSON.number(root["code"]), code != 200 {
                return .failure(.unknown(ImportFailureCode.unavailable))
            }
            let payload: [String: Any]?
            if let playlist = root["playlist"] as? [String: Any] {
                payload = playlist
            } else if let result = root["result"] as? [String: Any] {
                payload = result
            } else {
                payload = nil
            }
            guard let payload else { return .failure(.unknown(ImportFailureCode.unavailable)) }

            let rawIDs = trackIDs(from: payload["trackIds"])
            let rawTracks = DiscoverJSON.array(payload["tracks"])
            let primary = ImportRules.dedupeTracks(rawTracks.compactMap(track(from:)))
            guard !primary.isEmpty || !rawIDs.isEmpty else {
                return .failure(.unknown(ImportFailureCode.empty))
            }
            let creator = (payload["creator"] as? [String: Any])
                .flatMap { DiscoverJSON.text($0["nickname"]) ?? DiscoverJSON.text($0["nickName"]) }
            let responseID = DiscoverJSON.text(payload["id"])?
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let identifier = (responseID?.isEmpty ?? true) ? requestedID : responseID!
            return .success(NeteasePlaylistPage(
                sourceID: identifier,
                name: DiscoverText.clean(DiscoverJSON.text(payload["name"])),
                creator: DiscoverText.clean(creator ?? ""),
                coverURL: ImagePolicy.upgradedURLString(DiscoverJSON.text(payload["coverImgUrl"])),
                reportedTotal: DiscoverJSON.number(payload["trackCount"]),
                playCount: max(0, DiscoverJSON.number(payload["playCount"]) ?? 0),
                trackIDs: Array(rawIDs.prefix(ImportPolicies.maxSongs)),
                trackIDCount: rawIDs.count,
                songs: Array(primary.prefix(ImportPolicies.maxSongs))))
        }
    }

    // MARK: 批量单曲（`api/song/detail?ids=[...]`）

    public static func parseSongDetail(_ data: Data) -> Result<[Track], AppFailure> {
        switch DiscoverJSON.object(data) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let root):
            if let code = DiscoverJSON.number(root["code"]), code != 200 {
                return .failure(.decodeFailed)
            }
            let raw = DiscoverJSON.array(root["songs"])
            let tracks = ImportRules.dedupeTracks(raw.compactMap(track(from:)))
            guard !tracks.isEmpty else { return .failure(.decodeFailed) }
            return .success(tracks)
        }
    }

    // MARK: 合并（按 trackIds 顺序；缺的跳过；不丢顺序）

    public static func merge(page: NeteasePlaylistPage, fetched: [Track]) -> [Track] {
        guard !page.trackIDs.isEmpty else {
            return Array(ImportRules.dedupeTracks(page.songs).prefix(ImportPolicies.maxSongs))
        }
        var byID: [String: Track] = [:]
        for song in page.songs where byID[song.platformID] == nil {
            byID[song.platformID] = song
        }
        for song in fetched where byID[song.platformID] == nil {
            byID[song.platformID] = song
        }
        var seen = Set<String>()
        var out: [Track] = []
        out.reserveCapacity(min(page.trackIDs.count, ImportPolicies.maxSongs))
        for id in page.trackIDs where out.count < ImportPolicies.maxSongs {
            guard seen.insert(id).inserted, let song = byID[id] else { continue }
            out.append(song)
        }
        return out
    }

    // MARK: 行解析（唯一字段映射；详情与补歌共用）

    public static func track(from item: [String: Any]) -> Track? {
        guard let id = positiveID(item["id"]) else { return nil }
        let title = DiscoverText.clean(DiscoverJSON.text(item["name"]))
        guard !title.isEmpty else { return nil }
        let artistItems = (item["ar"] as? [[String: Any]])
            ?? (item["artists"] as? [[String: Any]])
            ?? []
        let artists = artistItems
            .compactMap { DiscoverJSON.text($0["name"]) }
            .map(DiscoverText.clean)
            .filter { !$0.isEmpty }
        let album = (item["al"] as? [String: Any]) ?? (item["album"] as? [String: Any])
        let albumName = DiscoverText.clean(DiscoverJSON.text(album?["name"]))
        let cover = ImagePolicy.upgradedURLString(DiscoverJSON.text(album?["picUrl"]))
        let milliseconds = DiscoverJSON.number(item["dt"]) ?? DiscoverJSON.number(item["duration"]) ?? 0
        let duration = Double(milliseconds) / ImportPolicies.millisecondsPerSecond
        return ImportRules.makeTrack(platform: .netease, platformID: id, title: title,
                                     artists: artists, album: albumName, duration: duration,
                                     coverURL: cover)
    }

    // MARK: 内部

    private static func positiveID(_ raw: Any?) -> String? {
        guard let text = DiscoverJSON.text(raw)?
            .trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        if let number = Int(text), number <= 0 { return nil }
        return text
    }

    private static func trackIDs(from raw: Any?) -> [String] {
        var out: [String] = []
        var seen = Set<String>()
        if let items = raw as? [[String: Any]] {
            for item in items {
                guard let id = positiveID(item["id"]), seen.insert(id).inserted else { continue }
                out.append(id)
            }
        } else if let items = raw as? [Any] {
            for item in items {
                guard let id = positiveID(item), seen.insert(id).inserted else { continue }
                out.append(id)
            }
        }
        return out
    }
}
