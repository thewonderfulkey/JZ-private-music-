import Foundation
import JZCore

/// B 站榜单解析（S2）：`all_period`（期数索引）与 `music_list`（榜单行）。
///
/// 硬口径：
/// - `all_period`：`data.list` 是「年份 key → 数组」字典；`ID` = `list_id` 指针、`priod` = 期数（上游拼写错误，
///   原样读）、`publish_time` = 秒级时间戳；保留年份 key；输出按 `priod` 降序、按 `listID` 去重、空 → failure；
/// - `music_list`：**接口原序**（不排序/不筛原唱/不过 Junk/不读 `can_listen`）；`rank` 缺省/0 → 保留行下标+1；
///   `heat` 缺省/负 → 0；`coverURL` 只取 `mv_cover` 并升 https（空/非法 → nil；不用 `creation_cover` 兜底）；
///   `singer` 走 `ArtistText.sanitize`（只折叠连续斜杠/去首尾分隔符与空白，逗号与 `&` 原样保留）；
///   缺/空 `music_id` 或 `music_title` 的行丢弃（数据有效性，非 Junk 过滤）；
///   空/非数组/`code != 0`/回显 `list_id` 不一致 → failure。
/// - 不读 `creation_duration`（视频时长，不是原曲时长）、`can_listen`、`arc_list`、`achievements`、`last_rank`。
///
/// 错误标签（稳定，供测试/证据）：`bili-periods-code-missing|code-<n>|list|empty`、
/// `bili-chart-code-missing|code-<n>|list|list-mismatch|empty`；坏 JSON → `.decodeFailed`。
public enum BiliChartParser {
    // MARK: - all_period

    public static func parsePeriods(_ data: Data) -> Result<[BiliPeriod], AppFailure> {
        switch DiscoverJSON.object(data) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let root):
            guard let code = DiscoverJSON.number(root["code"]) else {
                return .failure(.unknown("bili-periods-code-missing"))
            }
            guard code == 0 else {
                return .failure(.unknown("bili-periods-code-\(code)"))
            }
            guard let payload = root["data"] as? [String: Any],
                  let rawList = payload["list"] as? [String: Any] else {
                return .failure(.unknown("bili-periods-list"))
            }
            var byID: [Int: BiliPeriod] = [:]
            for (yearKey, value) in rawList {
                guard let rows = value as? [[String: Any]] else { continue }
                for row in rows {
                    guard let listID = DiscoverJSON.number(row["ID"]), listID > 0,
                          let period = DiscoverJSON.number(row["priod"]), period > 0,
                          let timestamp = DiscoverJSON.number(row["publish_time"]),
                          timestamp > 0 else { continue }
                    let publishedAt = Date(timeIntervalSince1970: TimeInterval(timestamp))
                    let trimmedYear = yearKey.trimmingCharacters(in: .whitespacesAndNewlines)
                    let year = Int(trimmedYear) ?? BiliPeriodRules.year(of: publishedAt)
                    let candidate = BiliPeriod(listID: listID, period: period,
                                               publishedAt: publishedAt, year: year)
                    if let existing = byID[listID] {
                        if period > existing.period
                            || (period == existing.period && publishedAt > existing.publishedAt) {
                            byID[listID] = candidate
                        }
                    } else {
                        byID[listID] = candidate
                    }
                }
            }
            var out = Array(byID.values)
            guard !out.isEmpty else { return .failure(.unknown("bili-periods-empty")) }
            out.sort { lhs, rhs in
                if lhs.period != rhs.period { return lhs.period > rhs.period }
                if lhs.publishedAt != rhs.publishedAt { return lhs.publishedAt > rhs.publishedAt }
                return lhs.listID > rhs.listID
            }
            return .success(out)
        }
    }

    // MARK: - music_list

    public static func parseChart(_ data: Data, expectedListID: Int? = nil)
        -> Result<[BiliChartItem], AppFailure> {
        switch DiscoverJSON.object(data) {
        case .failure(let failure):
            return .failure(failure)
        case .success(let root):
            guard let code = DiscoverJSON.number(root["code"]) else {
                return .failure(.unknown("bili-chart-code-missing"))
            }
            guard code == 0 else {
                return .failure(.unknown("bili-chart-code-\(code)"))
            }
            guard let payload = root["data"] as? [String: Any] else {
                return .failure(.unknown("bili-chart-list"))
            }
            // 回显校验：响应带 list_id 且与请求不一致 → 防串期/缓存错配（缺失则接受）
            if let expectedListID, let echo = DiscoverJSON.number(payload["list_id"]),
               echo != expectedListID {
                return .failure(.unknown("bili-chart-list-mismatch"))
            }
            guard let rows = payload["list"] as? [[String: Any]] else {
                return .failure(.unknown("bili-chart-list"))
            }
            var out: [BiliChartItem] = []
            var seen = Set<String>()
            for row in rows {
                guard let musicID = trimmedText(row["music_id"]), !musicID.isEmpty else {
                    continue
                }
                guard seen.insert(musicID).inserted else { continue }
                let title = DiscoverText.clean(DiscoverJSON.text(row["music_title"]))
                guard !title.isEmpty else { continue }
                let singer = ArtistText.sanitize(DiscoverJSON.text(row["singer"]) ?? "")
                let album = DiscoverText.clean(DiscoverJSON.text(row["album"]))
                let heat = max(0, DiscoverJSON.number(row["heat"]) ?? 0)
                let parsedRank = DiscoverJSON.number(row["rank"])
                let rank = (parsedRank ?? 0) > 0 ? (parsedRank ?? 0) : out.count + 1
                let cover = ImagePolicy.upgradedURLString(DiscoverJSON.text(row["mv_cover"]))
                out.append(BiliChartItem(musicID: musicID, title: title, singer: singer,
                                         album: album, heat: heat, rank: rank,
                                         coverURL: cover))
            }
            guard !out.isEmpty else { return .failure(.unknown("bili-chart-empty")) }
            return .success(out)
        }
    }

    // MARK: - 内部

    private static func trimmedText(_ any: Any?) -> String? {
        guard let text = DiscoverJSON.text(any) else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
