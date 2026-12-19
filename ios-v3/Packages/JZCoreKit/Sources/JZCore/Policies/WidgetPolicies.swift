import Foundation

/// 主屏 Widget 的一首歌（纯静态展示数据，不来自主 App 数据/网络）。
public struct WidgetSong: Equatable, Hashable, Sendable {
    public let title: String
    public let artist: String

    public init(title: String, artist: String) {
        self.title = title
        self.artist = artist
    }
}

/// Widget 的一组歌（组名显示在卡面标题上）。
public struct WidgetSongGroup: Equatable, Sendable {
    public let title: String
    public let songs: [WidgetSong]

    public init(title: String, songs: [WidgetSong]) {
        self.title = title
        self.songs = songs
    }
}

/// 主屏 Widget 的静态池与按本地日轮换规则（FR-SYS-003 / K1）。
///
/// - 池：4 组 × 6 首（华语经典 / 粤语金曲 / 影视 OST / 欧美热单），全部静态写死，不读主 App 数据；
/// - `dayIndex`：以 2026-01-01 本地零点为基准的本地日序号（支持负值）；
/// - 组：`floorMod(dayIndex, groupCount)`；组内起始：`floorMod(floorDiv(dayIndex, groupCount), pagesPerGroup) * dailyCount`；
/// - 每天取 3 首 → 同本地日稳定、相邻两天必不同组、8 天一轮；
/// - 刷新：本地次日 00:00（`nextRefresh`），不依赖系统是否在零点唤醒。
public enum WidgetPolicies {
    /// 每天展示几首。
    public static let dailyCount = 3

    static let groupCount = 4
    static let groupSize = 6
    /// 每组按 3 首切成两页（6 / 3 = 2）；8 天 = 4 组 × 2 页轮完一轮。
    static let pagesPerGroup = groupSize / dailyCount

    private static let baseYear = 2026
    private static let baseMonth = 1
    private static let baseDay = 1
    private static let secondsPerDay: TimeInterval = 24 * 60 * 60

    /// 4 组 × 6 首，组顺序即轮换顺序；24 首歌名互不重复。
    public static let groups: [WidgetSongGroup] = [
        WidgetSongGroup(title: "华语经典", songs: [
            WidgetSong(title: "晴天", artist: "周杰伦"),
            WidgetSong(title: "七里香", artist: "周杰伦"),
            WidgetSong(title: "青花瓷", artist: "周杰伦"),
            WidgetSong(title: "稻香", artist: "周杰伦"),
            WidgetSong(title: "演员", artist: "薛之谦"),
            WidgetSong(title: "后来", artist: "刘若英"),
        ]),
        WidgetSongGroup(title: "粤语金曲", songs: [
            WidgetSong(title: "光辉岁月", artist: "Beyond"),
            WidgetSong(title: "海阔天空", artist: "Beyond"),
            WidgetSong(title: "喜欢你", artist: "Beyond"),
            WidgetSong(title: "富士山下", artist: "陈奕迅"),
            WidgetSong(title: "红日", artist: "李克勤"),
            WidgetSong(title: "千千阙歌", artist: "陈慧娴"),
        ]),
        WidgetSongGroup(title: "影视 OST", songs: [
            WidgetSong(title: "体面", artist: "于文文"),
            WidgetSong(title: "大鱼", artist: "周深"),
            WidgetSong(title: "凉凉", artist: "张碧晨 杨宗纬"),
            WidgetSong(title: "时间煮雨", artist: "郁可唯"),
            WidgetSong(title: "匆匆那年", artist: "王菲"),
            WidgetSong(title: "追光者", artist: "岑宁儿"),
        ]),
        WidgetSongGroup(title: "欧美热单", songs: [
            WidgetSong(title: "Shape of You", artist: "Ed Sheeran"),
            WidgetSong(title: "Perfect", artist: "Ed Sheeran"),
            WidgetSong(title: "See You Again", artist: "Wiz Khalifa"),
            WidgetSong(title: "Let It Go", artist: "Idina Menzel"),
            WidgetSong(title: "Hello", artist: "Adele"),
            WidgetSong(title: "Counting Stars", artist: "OneRepublic"),
        ]),
    ]

    /// 当前本地日要展示的 3 首（同本地日稳定；跨本地零点换日）。
    public static func picks(for date: Date, calendar: Calendar = .current) -> [WidgetSong] {
        let count = groups.count
        guard count > 0 else { return [] }
        let index = dayIndex(for: date, calendar: calendar)
        let group = groups[floorMod(index, count)]
        let page = floorMod(floorDiv(index, count), pagesPerGroup)
        let start = page * dailyCount
        return Array(group.songs[start..<(start + dailyCount)])
    }

    /// 当前本地日所属组的标题（与 `picks` 用同一组序号）。
    public static func groupTitle(for date: Date, calendar: Calendar = .current) -> String {
        let count = groups.count
        guard count > 0 else { return "" }
        return groups[floorMod(dayIndex(for: date, calendar: calendar), count)].title
    }

    /// 本地次日 00:00（Widget 时间线的下次刷新点）。
    public static func nextRefresh(after date: Date, calendar: Calendar = .current) -> Date {
        let dayStart = calendar.startOfDay(for: date)
        if let next = calendar.date(byAdding: .day, value: 1, to: dayStart) {
            return next
        }
        return dayStart.addingTimeInterval(secondsPerDay)
    }

    // MARK: - 日序号与负数取模（K1）

    /// 本地日序号：以 2026-01-01 本地零点为第 0 天，按日历天差计算；基准日之前为负。
    static func dayIndex(for date: Date, calendar: Calendar) -> Int {
        guard let base = calendar.date(from: DateComponents(year: baseYear,
                                                             month: baseMonth,
                                                             day: baseDay)) else {
            return 0
        }
        let baseStart = calendar.startOfDay(for: base)
        let dayStart = calendar.startOfDay(for: date)
        return calendar.dateComponents([.day], from: baseStart, to: dayStart).day ?? 0
    }

    /// 向下取整除法（Swift 的 `/` 向零截断，负值需先向下取整再取模）。
    static func floorDiv(_ value: Int, _ divisor: Int) -> Int {
        guard divisor != 0 else { return 0 }
        let quotient = value / divisor
        let remainder = value % divisor
        if remainder != 0, (remainder < 0) != (divisor < 0) {
            return quotient - 1
        }
        return quotient
    }

    /// 非负取模（结果符号跟随除数）；`floorMod(-1, 4) == 3`。
    static func floorMod(_ value: Int, _ divisor: Int) -> Int {
        guard divisor != 0 else { return 0 }
        let remainder = value % divisor
        if remainder != 0, (remainder < 0) != (divisor < 0) {
            return remainder + divisor
        }
        return remainder
    }
}
