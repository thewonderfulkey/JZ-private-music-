import Foundation
import JZCore

/// 最新单曲排序（FR-HOME-008）：
/// - `releaseDate` 倒序（`yyyy-MM-dd` 可直接字典序比较）；
/// - 同日保持接口原序（稳定排序）；
/// - 缺日期/空日期排最后；
/// - 同 `TrackID` 去重（保留首次出现）。
public enum DiscoverLatestRules {
    public static func ordered(_ releases: [DiscoverRelease]) -> [DiscoverRelease] {
        var seen = Set<TrackID>()
        let unique = releases.filter { seen.insert($0.track.id).inserted }
        let indexed = Array(unique.enumerated())
        let sorted = indexed.sorted { lhs, rhs in
            let left = dateKey(lhs.element.releaseDate)
            let right = dateKey(rhs.element.releaseDate)
            if left != right {
                if left.isEmpty { return false }
                if right.isEmpty { return true }
                return left > right
            }
            return lhs.offset < rhs.offset
        }
        return sorted.map(\.element)
    }

    private static func dateKey(_ raw: String?) -> String {
        (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// 分页「还有没有下一页」的唯一口径：`loaded < total`（`loadedCount < total`）。
/// `total` 未知/为 0 或 `loadedCount` 非法时收敛为 false，避免无限翻页。
enum DiscoverPagingRule {
    static func hasMore(loadedCount: Int, total: Int) -> Bool {
        guard loadedCount >= 0, total > 0 else { return false }
        return loadedCount < total
    }
}

/// 歌单广场分页规则（FR-HOME-010）：
/// 按 id 去重合并、`hasMore = loaded < total`、同页不重发、失败后由调用方移除 requested 允许重试。
public enum DiscoverSquarePaging {
    /// `loadedCount < total`；`total <= 0` 或 `loadedCount < 0` → false。
    public static func hasMore(loadedCount: Int, total: Int) -> Bool {
        DiscoverPagingRule.hasMore(loadedCount: loadedCount, total: total)
    }

    /// 按 `id` 去重合并：先 `existing`（自身也去重、保序），再追加 `incoming` 里新出现的 id（保序）。
    public static func merge(existing: [PlaylistSummary],
                             incoming: [PlaylistSummary]) -> [PlaylistSummary] {
        var seen = Set<String>()
        var out: [PlaylistSummary] = []
        out.reserveCapacity(existing.count + incoming.count)
        for item in existing where seen.insert(item.id).inserted {
            out.append(item)
        }
        for item in incoming where seen.insert(item.id).inserted {
            out.append(item)
        }
        return out
    }

    /// 是否应发起该页请求：
    /// - `page >= 1` 且该页不在 `requested` 里（同页不重发）；
    /// - 首屏 `page == 1` 且 `loadedCount == 0` 时即使 `total` 还未知也允许请求；
    /// - 其余情况要求 `hasMore(loadedCount:total:)`。
    /// 调用方：发请求前把 `page` 插入 `requested`；请求失败时移除，即可重试。
    public static func shouldRequest(page: Int, requested: Set<Int>,
                                     loadedCount: Int, total: Int) -> Bool {
        guard page >= 1, !requested.contains(page) else { return false }
        if loadedCount == 0 && page == 1 { return true }
        return hasMore(loadedCount: loadedCount, total: total)
    }
}

/// 歌手目录 / 歌手页分页规则（FR-HOME-011）：
/// 按 id（目录）或 `TrackID`（歌曲）去重追加、`hasMore = loaded < total`；
/// `added == 0` 时由调用方把 `total` 收敛为 `items.count` 以结束翻页。
public enum DiscoverArtistPaging {
    /// 按歌手 `id` 去重追加；`existing` 自身也去重（保序）；`added` = 实际追加的 incoming 条数。
    public static func appendArtists(existing: [ArtistSummary],
                                     incoming: [ArtistSummary]) -> (items: [ArtistSummary], added: Int) {
        var seen = Set<String>()
        var out: [ArtistSummary] = []
        out.reserveCapacity(existing.count + incoming.count)
        for item in existing where seen.insert(item.id).inserted {
            out.append(item)
        }
        var added = 0
        for item in incoming where seen.insert(item.id).inserted {
            out.append(item)
            added += 1
        }
        return (out, added)
    }

    /// 按 `TrackID`（`DisplayedTrack.id`）去重追加；`existing` 自身也去重（保序）；`added` = 实际追加条数。
    public static func appendTracks(existing: [DisplayedTrack],
                                    incoming: [DisplayedTrack]) -> (items: [DisplayedTrack], added: Int) {
        var seen = Set<TrackID>()
        var out: [DisplayedTrack] = []
        out.reserveCapacity(existing.count + incoming.count)
        for item in existing where seen.insert(item.id).inserted {
            out.append(item)
        }
        var added = 0
        for item in incoming where seen.insert(item.id).inserted {
            out.append(item)
            added += 1
        }
        return (out, added)
    }

    /// `loadedCount < total`；`total <= 0` 或 `loadedCount < 0` → false。
    public static func hasMore(loadedCount: Int, total: Int) -> Bool {
        DiscoverPagingRule.hasMore(loadedCount: loadedCount, total: total)
    }
}

/// 歌手目录 / 播放页歌手查找的模糊排序（唯一口径）：
/// 用 `ArtistSearchRules.matchScore` 过滤 + 排序；同分优先歌曲数多、名字短、id 小；按 id/归一化名去重。
public enum DiscoverArtistSearchRank {
    /// 返回匹配到的歌手（最多 `limit` 位；不匹配的丢弃）。空 query → []。
    public static func rank(_ artists: [ArtistSummary], query: String,
                            limit: Int = DiscoverLimits.artistSearchLimit) -> [ArtistSummary] {
        guard limit > 0 else { return [] }
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else { return [] }
        let scored = artists.compactMap { artist -> (ArtistSummary, Int)? in
            guard let score = ArtistSearchRules.matchScore(name: artist.name,
                                                           alias: artist.alias,
                                                           query: trimmedQuery) else { return nil }
            return (artist, score)
        }
        let ordered = scored.sorted { lhs, rhs in
            if lhs.1 != rhs.1 { return lhs.1 < rhs.1 }
            if lhs.0.songCount != rhs.0.songCount { return lhs.0.songCount > rhs.0.songCount }
            if lhs.0.name.count != rhs.0.name.count { return lhs.0.name.count < rhs.0.name.count }
            return lhs.0.id < rhs.0.id
        }
        var seenIDs = Set<String>()
        var seenNames = Set<String>()
        var out: [ArtistSummary] = []
        for (artist, _) in ordered {
            let nameKey = ArtistSearchRules.fold(artist.name)
            guard seenIDs.insert(artist.id).inserted else { continue }
            guard nameKey.isEmpty || seenNames.insert(nameKey).inserted else { continue }
            out.append(artist)
            if out.count >= limit { break }
        }
        if out.isEmpty {
            // 本地归一化（拼音/全角/繁简）没命中时，服务端已经把候选按相关度返回；
            // 与旧版 `rankProfiles` 一致保留服务端前 limit 条，避免服务端变体/拼音结果被本地规则全部丢掉。
            for artist in artists {
                let nameKey = ArtistSearchRules.fold(artist.name)
                guard seenIDs.insert(artist.id).inserted else { continue }
                guard nameKey.isEmpty || seenNames.insert(nameKey).inserted else { continue }
                out.append(artist)
                if out.count >= limit { break }
            }
        }
        return out
    }

    /// 播放页歌手点击：在候选档案里取最佳匹配（无匹配返回 nil，调用方回退搜索）。
    public static func bestMatch(_ artists: [ArtistSummary], for name: String) -> ArtistSummary? {
        let query = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return nil }
        let scored = artists.compactMap { artist -> (ArtistSummary, Int)? in
            guard let score = ArtistSearchRules.matchScore(name: artist.name,
                                                           alias: artist.alias,
                                                           query: query) else { return nil }
            return (artist, score)
        }
        return scored.sorted { lhs, rhs in
            if lhs.1 != rhs.1 { return lhs.1 < rhs.1 }
            if lhs.0.songCount != rhs.0.songCount { return lhs.0.songCount > rhs.0.songCount }
            if lhs.0.name.count != rhs.0.name.count { return lhs.0.name.count < rhs.0.name.count }
            return lhs.0.id < rhs.0.id
        }.first?.0
    }
}

/// Banner 规则（S2；唯一源）：真实网易首页 Banner 的可用性过滤、标题清洗与轮播节奏。
/// - 只收「有图 + 有歌单目标」的条目（`targetType == 1000` 且 `targetId` 非空 → 解析器产出 `playlistID`）；
/// - 标题走 `DiscoverCopy.neteaseBannerCaption`（空/泛化词/≤2 字 → 不显示假文案，无障碍用「推荐歌单」）；
/// - 4s 自动轮播：只有多张才轮播（单张不动）；Reduce Motion 由视图层停自动位移（这里只给节奏与索引规则）。
public enum BannerRules {
    public static let autoAdvanceSec: Double = 4
    public static let maxPixel: Int = 1400

    public static func shouldShow(count: Int) -> Bool { count > 0 }

    public static func shouldAutoAdvance(count: Int) -> Bool { count > 1 }

    /// 归一化当前页（越界/负数取模回绕；空列表 → 0）。
    public static func nextIndex(current: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        let value = current % count
        return value < 0 ? value + count : value
    }

    /// 自动轮播的下一张：单张不轮播（恒 0），多张循环前进。
    public static func advanced(from current: Int, count: Int) -> Int {
        guard shouldAutoAdvance(count: count) else { return 0 }
        return nextIndex(current: current + 1, count: count)
    }

    /// 可用 Banner：图非空 + 歌单目标非空（空/失败 → 上层隐藏，不造内容）。
    public static func usable(_ items: [BannerItem]) -> [BannerItem] {
        items.filter { item in
            let image = item.imageURL.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !image.isEmpty else { return false }
            guard let target = item.playlistID?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !target.isEmpty else { return false }
            return true
        }
    }

    /// 用户可见标题：空/泛化词 → nil（视图不显示假文案，无障碍回退「推荐歌单」）。
    public static func caption(_ item: BannerItem) -> String? {
        DiscoverCopy.neteaseBannerCaption(item.title)
    }
}
