import Foundation
import JZCore

/// 网易发现源解析（S2）：热歌榜 `NeteaseChartPage`、歌单详情 `PlaylistDetail`、歌单列表 `PlaylistSquarePage`。
///
/// 口径（`work/m6-s2-netease-banner.md` §1.2-§1.4；`work/m6-legacy-research.md` §3 N1/N3/N5）：
/// - v3/v1 两套字段都认：`playlist`/`result`、`ar`/`artists`、`al`/`album`、`dt`/`duration`；
/// - `code` 若存在必须 200，缺失接受（旧 v1 样本/自测夹具无 code）；HTTP 非 2xx 由适配器映射；
/// - `tracks` 缺失/非数组/空/全无效行 → `.unknown("netease-detail-empty")`；最多 100 首（夹 1…100）；
/// - **不重排、不删行、不过 Junk**：只丢缺/0 id 或空歌名的无效行；官方名次由展示层按下标 + 1；
/// - 歌手按 `ar`/`artists` 数组走 `ArtistText.sanitizedArray`：不 join 再按 `&` 劈开（`A&B` 不被拆），
///   但数组元素里的斜杠类脏分隔符（`A//B`）会被拆开/去空项；
/// - 时长 `dt` 正数优先、`duration` 兜底，毫秒精确 `/1000.0`（0/负 → 0）；
/// - 封面 `ImagePolicy.upgradedURLString` 升 https；缺失 → nil（不造假）；
/// - 详情 `totalSongCount = max(trackCount ?? songs.count, songs.count)`；`playCount` 有则解析、无则 0；
/// - 列表无服务端 total → `total = items.count`；`creator=""`、`playCount=0`、`songCount=trackCount ?? 0`（哨兵，不伪造）。
public enum NeteaseDiscoverParser {
    /// 热歌/详情共用的空失败标签（回退 helper 以它判“软失败”）。
    static let emptyFailureLabel = "netease-detail-empty"

    /// 网易热歌榜（`id=3778678`）：官方原序、≤limit、不删行；`updateTime` 取 `playlist.updateTime` 原值（ms）。
    public static func parseHotChart(_ data: Data,
                                     limit: Int = DiscoverLimits.neteaseHotPage)
        -> Result<NeteaseChartPage, AppFailure> {
        switch parsePage(data, requestedID: "", limit: limit) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let page):
            return .success(NeteaseChartPage(songs: page.songs, updateTime: page.updateTime))
        }
    }

    /// 网易歌单详情：`PlaylistDetail`（= `KuwoPlaylistDetail`）；≤limit（≤100）首原序；空/失败不造内容。
    public static func parsePlaylistDetail(_ data: Data,
                                           requestedID: String = "",
                                           limit: Int = DiscoverLimits.playlistDetailPage)
        -> Result<PlaylistDetail, AppFailure> {
        switch parsePage(data, requestedID: requestedID, limit: limit) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let page):
            return .success(PlaylistDetail(
                id: page.id,
                name: page.name,
                coverURL: page.coverURL,
                creator: page.creator,
                totalSongCount: page.totalSongCount,
                playCount: page.playCount,
                songs: page.songs))
        }
    }

    /// 网易歌单列表（`/api/playlist/list`）：≤limit（≤30）项；无 total/分页/creator/playCount 字段 → 不伪造。
    public static func parsePlaylistList(_ data: Data,
                                         limit: Int = DiscoverLimits.neteasePlaylistLimit)
        -> Result<PlaylistSquarePage, AppFailure> {
        switch DiscoverJSON.object(data) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let root):
            if let failure = DiscoverParse.optionalCodeFailure(root, label: "netease-playlists") {
                return .failure(failure)
            }
            guard let rawItems = dictArray(root["playlists"]), !rawItems.isEmpty else {
                return .failure(.unknown("netease-playlists-empty"))
            }
            let cap = min(max(limit, 1), DiscoverLimits.neteasePlaylistLimit)
            var items: [PlaylistSummary] = []
            items.reserveCapacity(min(rawItems.count, cap))
            for item in rawItems {
                guard let id = positiveID(item["id"]) else { continue }
                let name = DiscoverText.clean(DiscoverJSON.text(item["name"]))
                guard !name.isEmpty else { continue }
                let cover = ImagePolicy.upgradedURLString(DiscoverJSON.text(item["coverImgUrl"]))
                let songCount = max(0, DiscoverJSON.number(item["trackCount"]) ?? 0)
                items.append(PlaylistSummary(
                    id: id,
                    name: name,
                    coverURL: cover,
                    creator: "",
                    songCount: songCount,
                    playCount: 0))
                if items.count >= cap { break }
            }
            guard !items.isEmpty else { return .failure(.unknown("netease-playlists-empty")) }
            // total 来自接口（实测 676）；缺省/更小时收敛为已解析条数，防止 hasMore 永远为真。
            let total = max(DiscoverJSON.number(root["total"]) ?? 0, items.count)
            return .success(PlaylistSquarePage(total: total, items: items))
        }
    }

    // MARK: - 热歌/详情共用页解析

    private struct PageData {
        let id: String
        let name: String
        let coverURL: String?
        let creator: String
        let totalSongCount: Int
        let playCount: Int
        let updateTime: Int?
        let songs: [DisplayedTrack]
    }

    private static func parsePage(_ data: Data, requestedID: String,
                                  limit: Int) -> Result<PageData, AppFailure> {
        switch DiscoverJSON.object(data) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let root):
            if let failure = DiscoverParse.optionalCodeFailure(root, label: "netease-detail") {
                return .failure(failure)
            }
            guard let payload = (root["playlist"] as? [String: Any])
                    ?? (root["result"] as? [String: Any]) else {
                return .failure(.unknown(emptyFailureLabel))
            }
            guard let rawTracks = dictArray(payload["tracks"]), !rawTracks.isEmpty else {
                return .failure(.unknown(emptyFailureLabel))
            }
            let cap = min(max(limit, 1), DiscoverLimits.playlistDetailPage)
            var songs: [DisplayedTrack] = []
            songs.reserveCapacity(min(rawTracks.count, cap))
            for raw in rawTracks {
                if let track = track(from: raw) {
                    songs.append(track)
                    if songs.count >= cap { break }
                }
            }
            guard !songs.isEmpty else { return .failure(.unknown(emptyFailureLabel)) }

            let responseID = positiveID(payload["id"])
            let identifier = responseID ?? requestedID.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = DiscoverText.clean(DiscoverJSON.text(payload["name"]))
            let cover = ImagePolicy.upgradedURLString(DiscoverJSON.text(payload["coverImgUrl"]))
            let creator = creatorText(payload["creator"])
            let rawTotal = DiscoverJSON.number(payload["trackCount"])
            let totalSongCount = max(rawTotal ?? songs.count, songs.count)
            let playCount = max(0, DiscoverJSON.number(payload["playCount"]) ?? 0)
            let rawUpdate = DiscoverJSON.number(payload["updateTime"])
            let updateTime: Int? = (rawUpdate ?? 0) > 0 ? rawUpdate : nil
            return .success(PageData(
                id: identifier,
                name: name,
                coverURL: cover,
                creator: creator,
                totalSongCount: totalSongCount,
                playCount: playCount,
                updateTime: updateTime,
                songs: songs))
        }
    }

    private static func track(from item: [String: Any]) -> DisplayedTrack? {
        guard let id = positiveID(item["id"]) else { return nil }
        let title = DiscoverText.clean(DiscoverJSON.text(item["name"]))
        guard !title.isEmpty else { return nil }

        // `ar` 为数组（含空数组）就用 `ar`，否则回退 `artists`；数组元素只按斜杠类分隔符清洗（`&` 保留）。
        let artistItems = dictArray(item["ar"]) ?? dictArray(item["artists"]) ?? []
        let artists = ArtistText.sanitizedArray(
            artistItems.compactMap { DiscoverJSON.text($0["name"]) })
        let albumDict = (item["al"] as? [String: Any])
            ?? (item["album"] as? [String: Any]) ?? [:]
        let album = DiscoverText.clean(DiscoverJSON.text(albumDict["name"]))
        let cover = ImagePolicy.upgradedURLString(DiscoverJSON.text(albumDict["picUrl"]))

        // 毫秒：`dt` 正数优先，缺失/≤0 回退 `duration` 正数；都无 → 0；精确换算不截断。
        let rawMillis = positiveInt(item["dt"]) ?? positiveInt(item["duration"]) ?? 0
        let length = TimeInterval(rawMillis) / 1000.0
        return DisplayedTrack(
            id: TrackID(platform: MusicPlatform.netease.rawValue, raw: id),
            title: title,
            artists: artists,
            album: album,
            duration: length,
            coverURL: cover,
            platform: .netease)
    }

    private static func creatorText(_ any: Any?) -> String {
        guard let creator = any as? [String: Any] else { return "" }
        if let nickname = DiscoverText.cleanOrNil(DiscoverJSON.text(creator["nickname"])) {
            return nickname
        }
        // userId 可能是 Int 或数字字符串；只收正向数字（0/负数不冒充创建者）。
        return positiveID(creator["userId"]) ?? ""
    }

    // MARK: - 共享取值（BannerParser 复用同一份数组/正向 id 口径）

    /// JSON 数组 → 对象数组；**非数组返回 nil**（用于区分“缺失/非数组”失败与空数组失败）；非对象元素忽略。
    static func dictArray(_ any: Any?) -> [[String: Any]]? {
        guard let raw = any as? [Any] else { return nil }
        return raw.compactMap { $0 as? [String: Any] }
    }

    /// 正向数字 id（Int/NSNumber/数字字符串，>0）→ 字符串；缺失/0/负/非数字 → nil。
    static func positiveID(_ any: Any?) -> String? {
        guard let value = DiscoverJSON.number(any), value > 0 else { return nil }
        return String(value)
    }

    private static func positiveInt(_ any: Any?) -> Int? {
        guard let value = DiscoverJSON.number(any), value > 0 else { return nil }
        return value
    }
}

/// 网易 `playlist/detail` 双版本回退的唯一口径（v3 主腿、v1 兜底）。
///
/// 规则（`work/m6-s2-netease-banner.md` §1.2.1）：
/// - v3 可用（`isUsable`）→ 直接返回；非空即不回退（<100 也不补源）；
/// - v3 `.offline`/`.cancelled` → 不回退，原样返回；
/// - 其余失败/空 → 试 v1；v1 可用 → 返回；
/// - 两版都失败：取消优先；硬失败（非 `.decodeFailed`/非空失败）优先于软失败；同类取主腿。
public enum NeteaseDetailFallback {
    public static func load<Page: Sendable>(
        primary: @Sendable () async -> Result<Page, AppFailure>,
        fallback: @Sendable () async -> Result<Page, AppFailure>,
        isUsable: @Sendable (Page) -> Bool
    ) async -> Result<Page, AppFailure> {
        let emptyFailure = AppFailure.unknown(NeteaseDiscoverParser.emptyFailureLabel)
        let primaryResult = await primary()
        if case .success(let page) = primaryResult, isUsable(page) { return .success(page) }
        let primaryFailure: AppFailure
        switch primaryResult {
        case .failure(let failure): primaryFailure = failure
        case .success: primaryFailure = emptyFailure
        }
        if primaryFailure == .offline || primaryFailure == .cancelled {
            return .failure(primaryFailure)
        }

        let fallbackResult = await fallback()
        if case .success(let page) = fallbackResult, isUsable(page) { return .success(page) }
        let fallbackFailure: AppFailure
        switch fallbackResult {
        case .failure(let failure): fallbackFailure = failure
        case .success: fallbackFailure = emptyFailure
        }
        if fallbackFailure == .cancelled { return .failure(.cancelled) }
        if isSoft(primaryFailure) && !isSoft(fallbackFailure) { return .failure(fallbackFailure) }
        return .failure(primaryFailure)
    }

    private static func isSoft(_ failure: AppFailure) -> Bool {
        failure == .decodeFailed
            || failure == .unknown(NeteaseDiscoverParser.emptyFailureLabel)
    }
}
