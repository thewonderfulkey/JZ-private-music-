import Foundation
import JZCore

/// 往期按年分组（`BiliPeriodRules.sections` 的输出；年降序、组内保持期号降序）。
public struct BiliPeriodSection: Identifiable, Equatable, Sendable {
    public let year: Int
    public let periods: [BiliPeriod]

    public init(year: Int, periods: [BiliPeriod]) {
        self.year = year
        self.periods = periods
    }

    public var id: Int { year }
}

/// B 站期数展示规则（S2）：日/星期/期数副标题/往期分组全部固定东八区（不随运行环境时区漂移）。
///
/// - `dateText`：`12月4日`；
/// - `periodPill` / `periodRow`：复用 `DiscoverCopy` 唯一文案；
/// - `moduleMeta`：`第N期 · 每周X更新`，仅当「上一期存在且东八区日历日差 == 7」才宣称每周；
///   单期/异常间隔/无上一期 → 退化为 `第N期 · M月D日更新`（不编造星期）；
/// - `sections`：按年份 key 的年降序分组，组内保持输入顺序（`all_period` 已按期号降序）。
public enum BiliPeriodRules {
    public static func scheduleCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: BiliChartSchedule.timeZoneIdentifier)
            ?? TimeZone(secondsFromGMT: BiliChartSchedule.fallbackGMTOffsetSeconds)
            ?? TimeZone.current
        return calendar
    }

    /// 东八区日期文案：`12月4日`（不补零；与旧版 `M月d日` 一致）。
    public static func dateText(_ date: Date) -> String {
        let parts = scheduleCalendar().dateComponents([.month, .day], from: date)
        return "\(parts.month ?? 0)月\(parts.day ?? 0)日"
    }

    /// 东八区星期文案：`每周五`。
    public static func weekdayText(for date: Date) -> String {
        let weekday = scheduleCalendar().component(.weekday, from: date)
        let index = weekday - 1
        let names = BiliChartSchedule.weekdayNames
        guard index >= 0, index < names.count else { return "" }
        return "每\(names[index])"
    }

    /// 东八区年份（`all_period` 年份 key 非数字时的回退）。
    public static func year(of date: Date) -> Int {
        scheduleCalendar().component(.year, from: date)
    }

    /// 两个时刻的东八区日历日差（`to - from`，按各自 startOfDay 计算）。
    public static func dayDistance(from: Date, to: Date) -> Int {
        let calendar = scheduleCalendar()
        let start = calendar.startOfDay(for: from)
        let end = calendar.startOfDay(for: to)
        return calendar.dateComponents([.day], from: start, to: end).day ?? 0
    }

    /// 仅当上一期存在且间隔正好 7 个东八区日历日时返回 `每周X`；否则 nil（不宣称每周）。
    public static func weeklyText(current: BiliPeriod, previous: BiliPeriod?) -> String? {
        guard let previous else { return nil }
        return weeklyText(current: current, previousPublishedAt: previous.publishedAt)
    }

    public static func weeklyText(current: BiliPeriod, previousPublishedAt: Date?) -> String? {
        guard let previousPublishedAt else { return nil }
        let delta = dayDistance(from: previousPublishedAt, to: current.publishedAt)
        guard delta == BiliChartSchedule.weeklyIntervalDays else { return nil }
        return weekdayText(for: current.publishedAt)
    }

    /// 模块副标题：`第N期 · 每周X更新`；单期 / 间隔非 7 天 / 缺上一期 → `第N期 · M月D日更新`。
    public static func moduleMeta(period: Int, publishedAt: Date, previousPublishedAt: Date?) -> String {
        if let previousPublishedAt,
           dayDistance(from: previousPublishedAt, to: publishedAt) == BiliChartSchedule.weeklyIntervalDays {
            return DiscoverCopy.biliModuleMeta(period: period,
                                               weekdayText: weekdayText(for: publishedAt))
        }
        return DiscoverCopy.biliPeriodPill(period: period, dateText: dateText(publishedAt))
    }

    public static func moduleMeta(period: BiliPeriod, previousPublishedAt: Date?) -> String {
        moduleMeta(period: period.period, publishedAt: period.publishedAt,
                   previousPublishedAt: previousPublishedAt)
    }

    public static func moduleMeta(current: BiliPeriod, previous: BiliPeriod?) -> String {
        moduleMeta(period: current.period, publishedAt: current.publishedAt,
                   previousPublishedAt: previous?.publishedAt)
    }

    /// 最新期 + 其上一期（`periods` 已按 priod 降序）。
    public static func moduleMeta(periods: [BiliPeriod]) -> String {
        guard let current = periods.first else { return "" }
        let previous = periods.count > 1 ? periods[1] : nil
        return moduleMeta(current: current, previous: previous)
    }

    /// 模块 section：`page` 由仓库从 `periods` 相邻项填 `previousPublishedAt`（缺字段旧缓存 → nil → 日期 fallback）。
    public static func moduleMeta(page: BiliChartPage) -> String {
        moduleMeta(period: page.period, publishedAt: page.publishedAt,
                   previousPublishedAt: page.previousPublishedAt)
    }

    /// 整页当前期 pill：`第N期 · M月D日更新`。
    public static func periodPill(_ period: BiliPeriod) -> String {
        DiscoverCopy.biliPeriodPill(period: period.period, dateText: dateText(period.publishedAt))
    }

    /// 往期 sheet 行：`第N期 · M月D日`。
    public static func periodRow(_ period: BiliPeriod) -> String {
        DiscoverCopy.biliPeriodRow(period: period.period, dateText: dateText(period.publishedAt))
    }

    public static func pill(for period: BiliPeriod) -> String { periodPill(period) }
    public static func sheetRow(for period: BiliPeriod) -> String { periodRow(period) }

    /// 往期按年份分组：年降序；组内保持输入顺序（`periods` 已按期号降序）。
    public static func sections(_ periods: [BiliPeriod]) -> [BiliPeriodSection] {
        var byYear: [Int: [BiliPeriod]] = [:]
        for period in periods {
            byYear[period.year, default: []].append(period)
        }
        return byYear.keys.sorted(by: >).map { year in
            BiliPeriodSection(year: year, periods: byYear[year] ?? [])
        }
    }

    public static func groupedByYear(_ periods: [BiliPeriod]) -> [BiliPeriodSection] {
        sections(periods)
    }
}

/// B 站榜行 → 展示身份的唯一映射（FR-HOME-009 / 计划 E5；G23 R2）。
///
/// 硬口径：`id = TrackID(platform: "bilibili", raw: music_id)`、`platform = .local`（仅表示非四平台直连）、
/// `artists = [singer 清洗后原串]`（`ArtistText.sanitize`：连续斜杠折叠为单个 `/`，逗号原样保留；
/// 身份匹配仍走 `IdentityEngine.singerTokens` 拆分）、
/// `duration = 0`（B 站无原曲时长；`creation_duration` 是视频时长）、`title/album/coverURL` 取自榜单行。
/// 本类型是 B 站行 `DisplayedTrack` 的**唯一**构造点：解析结果只进 `TrackSeed`，永不回写这里。
public enum BiliRowRules {
    public static func track(from item: BiliChartItem) -> DisplayedTrack {
        let singer = ArtistText.sanitize(item.singer)
        return DisplayedTrack(
            id: TrackID(platform: DiscoverSourceIDs.bilibiliTrackPlatform, raw: item.musicID),
            title: item.title,
            artists: singer.isEmpty ? [] : [singer],
            album: item.album,
            duration: 0,
            coverURL: item.coverURL,
            platform: .local)
    }

    public static func tracks(from items: [BiliChartItem]) -> [DisplayedTrack] {
        items.map(track(from:))
    }

    /// 官方名次：按 `TrackID` → `item.rank`（不按下标重算；本页搜索后仍显示官方名次）。
    public static func ranks(from items: [BiliChartItem]) -> [TrackID: Int] {
        var out: [TrackID: Int] = [:]
        for item in items {
            out[TrackID(platform: DiscoverSourceIDs.bilibiliTrackPlatform, raw: item.musicID)] = item.rank
        }
        return out
    }

    /// 热度：按 `TrackID` → `item.heat`（0 也保留；不删行）。
    public static func heatMap(from items: [BiliChartItem]) -> [TrackID: Int] {
        var out: [TrackID: Int] = [:]
        for item in items {
            out[TrackID(platform: DiscoverSourceIDs.bilibiliTrackPlatform, raw: item.musicID)] = item.heat
        }
        return out
    }
}

public extension BiliChartItem {
    /// 展示身份（唯一映射 `BiliRowRules.track(from:)` 的便捷入口）。
    var displayedTrack: DisplayedTrack { BiliRowRules.track(from: self) }

    /// 查询变体用的歌手拆分（`ArtistText.split(rawJoined:)`）；**不改变展示** `displayedTrack.artists`。
    var seedArtists: [String] { BiliSeedRules.queryArtists(singerRaw: singer) }
}

public extension BiliChartPage {
    /// 整页展示行（全量，不截断；官方原序）。
    var displayTracks: [DisplayedTrack] { BiliRowRules.tracks(from: items) }

    /// 模块只展示前 `DiscoverLimits.bilibiliModule`（21）行；全站实测 20 行 → 20 行，不补第 21 行。
    var moduleItems: [BiliChartItem] {
        Array(items.prefix(DiscoverLimits.bilibiliModule))
    }

    var moduleDisplayTracks: [DisplayedTrack] {
        BiliRowRules.tracks(from: moduleItems)
    }
}

/// 取流种子解析的辅助纯函数（不构造 `TrackSeed`：解析器只返回 seed，构造在 `BilibiliSeedResolver`）。
public enum BiliSeedRules {
    /// 行 `singer` 原串 → 主歌手候选（`ArtistText.split(rawJoined:)`，保序）；仅用于查询变体，改展示不经过这里。
    public static func queryArtists(singerRaw: String) -> [String] {
        ArtistText.split(rawJoined: singerRaw)
    }
}
