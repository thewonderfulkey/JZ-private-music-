import XCTest
@testable import JZCore

final class WidgetPoliciesTests: XCTestCase {
    private func makeCalendar(_ identifier: String) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: identifier))
        return calendar
    }

    private func makeDate(_ calendar: Calendar, year: Int, month: Int, day: Int,
                          hour: Int = 0, minute: Int = 0, second: Int = 0) throws -> Date {
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        components.second = second
        return try XCTUnwrap(calendar.date(from: components))
    }

    // MARK: - 静态池

    func testPoolIsFourGroupsOfSixSongs() {
        XCTAssertEqual(WidgetPolicies.dailyCount, 3, "每天展示 3 首")
        XCTAssertEqual(WidgetPolicies.groupCount, 4, "池为 4 组")
        XCTAssertEqual(WidgetPolicies.groupSize, 6, "每组 6 首")
        XCTAssertEqual(WidgetPolicies.pagesPerGroup, 2, "每组 6 首切成 2 页（每页 3 首）")
        XCTAssertEqual(WidgetPolicies.groups.count, WidgetPolicies.groupCount)
        XCTAssertEqual(WidgetPolicies.groups.map(\.title), ["华语经典", "粤语金曲", "影视 OST", "欧美热单"])

        var titles: [String] = []
        for group in WidgetPolicies.groups {
            XCTAssertEqual(group.songs.count, WidgetPolicies.groupSize, "\(group.title) 应有 6 首")
            for song in group.songs {
                XCTAssertFalse(song.title.isEmpty, "歌名不能为空")
                XCTAssertFalse(song.artist.isEmpty, "歌手不能为空")
                titles.append(song.title)
            }
        }
        XCTAssertEqual(titles.count, 24, "静态池共 24 首")
        XCTAssertEqual(Set(titles).count, 24, "4 组歌名必须互不重复")
        // Widget 用 `ForEach(entry.songs, id: \.self)`，WidgetSong 必须 Hashable。
        let allSongs = Set(WidgetPolicies.groups.flatMap(\.songs))
        XCTAssertEqual(allSongs.count, 24, "WidgetSong 需可哈希且池内无重复")
    }

    // MARK: - 日序号 / 负数取模

    func testDayIndexUsesLocalMidnightBaseAndSupportsNegativeDays() throws {
        let shanghai = try makeCalendar("Asia/Shanghai")
        let cases: [(Int, Int, Int, Int, Int, Int, Int)] = [
            (2026, 1, 1, 0, 0, 0, 0),
            (2026, 1, 1, 0, 1, 0, 0),
            (2026, 1, 1, 23, 59, 59, 0),
            (2026, 1, 2, 0, 0, 0, 1),
            (2027, 1, 1, 0, 0, 0, 365),         // 2026 非闰年
            (2025, 12, 31, 23, 59, 59, -1),
            (2025, 12, 31, 0, 0, 1, -1),
            (2025, 12, 24, 12, 0, 0, -8),
        ]
        for (year, month, day, hour, minute, second, expected) in cases {
            let date = try makeDate(shanghai, year: year, month: month, day: day,
                                    hour: hour, minute: minute, second: second)
            XCTAssertEqual(WidgetPolicies.dayIndex(for: date, calendar: shanghai), expected,
                           "日序号不对：\(year)-\(month)-\(day) \(hour):\(minute):\(second)")
        }
    }

    func testFloorDivAndFloorModHandleNegativeValues() {
        let cases: [(Int, Int, Int, Int)] = [
            (0, 4, 0, 0),
            (1, 4, 0, 1),
            (4, 4, 1, 0),
            (5, 4, 1, 1),
            (-1, 4, -1, 3),
            (-4, 4, -1, 0),
            (-5, 4, -2, 3),
            (-8, 4, -2, 0),
            (-1, 2, -1, 1),
            (-2, 2, -1, 0),
            (-3, 2, -2, 1),
        ]
        for (value, divisor, quotient, remainder) in cases {
            XCTAssertEqual(WidgetPolicies.floorDiv(value, divisor), quotient,
                           "floorDiv(\(value), \(divisor))")
            XCTAssertEqual(WidgetPolicies.floorMod(value, divisor), remainder,
                           "floorMod(\(value), \(divisor))")
            XCTAssertEqual(WidgetPolicies.floorDiv(value, divisor) * divisor
                           + WidgetPolicies.floorMod(value, divisor), value,
                           "商/余数必须还原原值：\(value)")
        }
        for value in -20...20 {
            let mod = WidgetPolicies.floorMod(value, 4)
            XCTAssertTrue((0..<4).contains(mod), "floorMod 结果必须落在 0..<4：\(value) → \(mod)")
        }
        XCTAssertEqual(WidgetPolicies.floorMod(-1, 4), 3, "负日序号不能直接套 Swift 的 %（-1 % 4 = -1）")
    }

    // MARK: - 轮换

    func testPicksAndGroupTitleUseExpectedGroupAndPagePerDay() throws {
        let shanghai = try makeCalendar("Asia/Shanghai")
        let base = try makeDate(shanghai, year: 2026, month: 1, day: 1, hour: 12)
        let daily = WidgetPolicies.dailyCount
        for day in 0..<8 {
            let date = try XCTUnwrap(shanghai.date(byAdding: .day, value: day, to: base))
            let group = WidgetPolicies.groups[day % 4]
            let page = (day / 4) % 2
            let start = page * daily
            let expected = Array(group.songs[start..<(start + daily)])
            XCTAssertEqual(WidgetPolicies.groupTitle(for: date, calendar: shanghai), group.title,
                           "第 \(day) 天组标题不对")
            XCTAssertEqual(WidgetPolicies.picks(for: date, calendar: shanghai), expected,
                           "第 \(day) 天应取「\(group.title)」第 \(page) 页 3 首")
            XCTAssertEqual(WidgetPolicies.picks(for: date, calendar: shanghai).count, 3)
        }
    }

    func testAdjacentDaysAlwaysUseDifferentGroupsAndDisjointSongs() throws {
        let shanghai = try makeCalendar("Asia/Shanghai")
        let base = try makeDate(shanghai, year: 2026, month: 1, day: 1, hour: 12)
        for day in -3..<9 {
            let date = try XCTUnwrap(shanghai.date(byAdding: .day, value: day, to: base))
            let next = try XCTUnwrap(shanghai.date(byAdding: .day, value: 1, to: date))
            let picks = WidgetPolicies.picks(for: date, calendar: shanghai)
            let nextPicks = WidgetPolicies.picks(for: next, calendar: shanghai)
            XCTAssertNotEqual(WidgetPolicies.groupTitle(for: date, calendar: shanghai),
                              WidgetPolicies.groupTitle(for: next, calendar: shanghai),
                              "相邻两天必须换组（day=\(day)）")
            XCTAssertNotEqual(picks, nextPicks, "相邻两天 3 首不能相同")
            XCTAssertTrue(Set(picks).isDisjoint(with: Set(nextPicks)),
                          "相邻两天 3 首不能重复（day=\(day)）")
        }
    }

    func testEightDayCycleCoversAllTwentyFourSongsOnceAndRepeats() throws {
        let shanghai = try makeCalendar("Asia/Shanghai")
        let base = try makeDate(shanghai, year: 2026, month: 1, day: 1, hour: 12)
        var signatures: [String] = []
        var titles: [String] = []
        for day in 0..<8 {
            let date = try XCTUnwrap(shanghai.date(byAdding: .day, value: day, to: base))
            let picks = WidgetPolicies.picks(for: date, calendar: shanghai)
            signatures.append(picks.map(\.title).joined(separator: "|"))
            titles.append(contentsOf: picks.map(\.title))
        }
        XCTAssertEqual(Set(signatures).count, 8, "8 天应每天一组不同的 3 首")
        XCTAssertEqual(titles.count, 24)
        XCTAssertEqual(Set(titles).count, 24, "8 天应把池里 24 首各展示一次")
        XCTAssertEqual(Set(titles), Set(WidgetPolicies.groups.flatMap { $0.songs.map(\.title) }))

        // 8 天一轮：第 8 天 == 第 0 天；第 9 天 == 第 1 天；负向同样成立。
        let day0 = WidgetPolicies.picks(for: base, calendar: shanghai)
        let day8Date = try XCTUnwrap(shanghai.date(byAdding: .day, value: 8, to: base))
        XCTAssertEqual(WidgetPolicies.picks(for: day8Date, calendar: shanghai), day0)
        let day9Date = try XCTUnwrap(shanghai.date(byAdding: .day, value: 9, to: base))
        let day1Date = try XCTUnwrap(shanghai.date(byAdding: .day, value: 1, to: base))
        XCTAssertEqual(WidgetPolicies.picks(for: day9Date, calendar: shanghai),
                       WidgetPolicies.picks(for: day1Date, calendar: shanghai))
        let minus8 = try XCTUnwrap(shanghai.date(byAdding: .day, value: -8, to: base))
        XCTAssertEqual(WidgetPolicies.picks(for: minus8, calendar: shanghai), day0,
                       "负日序号也要 8 天一轮")
    }

    func testSameLocalDayIsStable() throws {
        let shanghai = try makeCalendar("Asia/Shanghai")
        let start = try makeDate(shanghai, year: 2026, month: 1, day: 1, hour: 0)
        let noon = try makeDate(shanghai, year: 2026, month: 1, day: 1, hour: 12, minute: 34, second: 56)
        let end = try makeDate(shanghai, year: 2026, month: 1, day: 1, hour: 23, minute: 59, second: 59)
        let startTitle = WidgetPolicies.groupTitle(for: start, calendar: shanghai)
        let noonTitle = WidgetPolicies.groupTitle(for: noon, calendar: shanghai)
        let endTitle = WidgetPolicies.groupTitle(for: end, calendar: shanghai)
        let startPicks = WidgetPolicies.picks(for: start, calendar: shanghai)
        let noonPicks = WidgetPolicies.picks(for: noon, calendar: shanghai)
        let endPicks = WidgetPolicies.picks(for: end, calendar: shanghai)
        XCTAssertEqual(startTitle, noonTitle)
        XCTAssertEqual(noonTitle, endTitle)
        XCTAssertEqual(startPicks, noonPicks)
        XCTAssertEqual(noonPicks, endPicks)
        XCTAssertEqual(WidgetPolicies.picks(for: noon, calendar: shanghai), noonPicks, "同输入应稳定")
    }

    func testMidnightBoundarySwitchesDayAndNextRefresh() throws {
        let shanghai = try makeCalendar("Asia/Shanghai")
        let before = try makeDate(shanghai, year: 2026, month: 1, day: 1, hour: 23, minute: 59, second: 59)
        let midnight = try makeDate(shanghai, year: 2026, month: 1, day: 2, hour: 0, minute: 0, second: 0)
        let after = try makeDate(shanghai, year: 2026, month: 1, day: 2, hour: 0, minute: 1, second: 0)
        let day3Midnight = try makeDate(shanghai, year: 2026, month: 1, day: 3, hour: 0, minute: 0, second: 0)

        XCTAssertEqual(WidgetPolicies.dayIndex(for: before, calendar: shanghai), 0)
        XCTAssertEqual(WidgetPolicies.dayIndex(for: midnight, calendar: shanghai), 1)
        XCTAssertEqual(WidgetPolicies.dayIndex(for: after, calendar: shanghai), 1)
        XCTAssertEqual(WidgetPolicies.picks(for: midnight, calendar: shanghai),
                       WidgetPolicies.picks(for: after, calendar: shanghai),
                       "00:00 与 00:01 属于同一本地日")
        XCTAssertNotEqual(WidgetPolicies.picks(for: before, calendar: shanghai),
                          WidgetPolicies.picks(for: midnight, calendar: shanghai),
                          "23:59:59 → 00:00 必须换日")
        XCTAssertNotEqual(WidgetPolicies.groupTitle(for: before, calendar: shanghai),
                          WidgetPolicies.groupTitle(for: after, calendar: shanghai))
        XCTAssertTrue(Set(WidgetPolicies.picks(for: before, calendar: shanghai))
            .isDisjoint(with: Set(WidgetPolicies.picks(for: after, calendar: shanghai))))

        XCTAssertEqual(WidgetPolicies.nextRefresh(after: before, calendar: shanghai), midnight)
        XCTAssertEqual(WidgetPolicies.nextRefresh(after: midnight, calendar: shanghai), day3Midnight)
        XCTAssertEqual(WidgetPolicies.nextRefresh(after: after, calendar: shanghai), day3Midnight)
    }

    func testUTCDayDiffersFromLocalDay() throws {
        let shanghai = try makeCalendar("Asia/Shanghai")
        let utc = try makeCalendar("UTC")

        // 上海 2026-01-02 00:30 == UTC 2026-01-01 16:30：本地已是 1 月 2 日，UTC 仍是 1 月 1 日。
        let shanghaiInstant = try makeDate(shanghai, year: 2026, month: 1, day: 2, hour: 0, minute: 30)
        let utcInstant = try makeDate(utc, year: 2026, month: 1, day: 1, hour: 16, minute: 30)
        XCTAssertEqual(shanghaiInstant.timeIntervalSince1970, utcInstant.timeIntervalSince1970, accuracy: 0.001)

        let shanghaiDay = WidgetPolicies.dayIndex(for: shanghaiInstant, calendar: shanghai)
        let utcDay = WidgetPolicies.dayIndex(for: utcInstant, calendar: utc)
        XCTAssertEqual(shanghaiDay, 1)
        XCTAssertEqual(utcDay, 0)
        XCTAssertNotEqual(shanghaiDay, utcDay, "UTC 日不能当本地日用")

        let shanghaiTitle = WidgetPolicies.groupTitle(for: shanghaiInstant, calendar: shanghai)
        let utcTitle = WidgetPolicies.groupTitle(for: utcInstant, calendar: utc)
        XCTAssertEqual(shanghaiTitle, WidgetPolicies.groups[1].title)
        XCTAssertEqual(utcTitle, WidgetPolicies.groups[0].title)
        XCTAssertNotEqual(shanghaiTitle, utcTitle)
        XCTAssertNotEqual(WidgetPolicies.picks(for: shanghaiInstant, calendar: shanghai),
                          WidgetPolicies.picks(for: utcInstant, calendar: utc))

        // 刷新点也按各自本地次日 00:00：上海 1/3 00:00 vs UTC 1/2 00:00。
        let shanghaiNext = WidgetPolicies.nextRefresh(after: shanghaiInstant, calendar: shanghai)
        let utcNext = WidgetPolicies.nextRefresh(after: utcInstant, calendar: utc)
        XCTAssertEqual(shanghaiNext, try makeDate(shanghai, year: 2026, month: 1, day: 3, hour: 0))
        XCTAssertEqual(utcNext, try makeDate(utc, year: 2026, month: 1, day: 2, hour: 0))
        XCTAssertNotEqual(shanghaiNext, utcNext)

        // 上海 2026-01-01 00:30 == UTC 2025-12-31 16:30：UTC 还在负日序号。
        let earlyShanghai = try makeDate(shanghai, year: 2026, month: 1, day: 1, hour: 0, minute: 30)
        let earlyUTC = try makeDate(utc, year: 2025, month: 12, day: 31, hour: 16, minute: 30)
        XCTAssertEqual(earlyShanghai.timeIntervalSince1970, earlyUTC.timeIntervalSince1970, accuracy: 0.001)
        XCTAssertEqual(WidgetPolicies.dayIndex(for: earlyShanghai, calendar: shanghai), 0)
        XCTAssertEqual(WidgetPolicies.dayIndex(for: earlyUTC, calendar: utc), -1)
        XCTAssertEqual(WidgetPolicies.groupTitle(for: earlyUTC, calendar: utc),
                       WidgetPolicies.groups[3].title)
    }

    func testNegativeDayIndexRotationAndIds() throws {
        let shanghai = try makeCalendar("Asia/Shanghai")
        let dec31 = try makeDate(shanghai, year: 2025, month: 12, day: 31, hour: 23, minute: 59)
        let dec30 = try makeDate(shanghai, year: 2025, month: 12, day: 30, hour: 12)
        let dec24 = try makeDate(shanghai, year: 2025, month: 12, day: 24, hour: 12)
        let dec25 = try makeDate(shanghai, year: 2025, month: 12, day: 25, hour: 12)
        let jan1 = try makeDate(shanghai, year: 2026, month: 1, day: 1, hour: 0, minute: 1)
        let jan2 = try makeDate(shanghai, year: 2026, month: 1, day: 2, hour: 12)

        XCTAssertEqual(WidgetPolicies.dayIndex(for: dec31, calendar: shanghai), -1)
        XCTAssertEqual(WidgetPolicies.dayIndex(for: dec30, calendar: shanghai), -2)

        // dayIndex = -1 → 组 3、页 1（floorDiv(-1,4) = -1 → floorMod(-1,2) = 1 → 起始 3）。
        XCTAssertEqual(WidgetPolicies.groupTitle(for: dec31, calendar: shanghai),
                       WidgetPolicies.groups[3].title)
        XCTAssertEqual(WidgetPolicies.picks(for: dec31, calendar: shanghai),
                       Array(WidgetPolicies.groups[3].songs[3..<6]))
        // dayIndex = -2 → 组 2、页 1。
        XCTAssertEqual(WidgetPolicies.groupTitle(for: dec30, calendar: shanghai),
                       WidgetPolicies.groups[2].title)
        XCTAssertEqual(WidgetPolicies.picks(for: dec30, calendar: shanghai),
                       Array(WidgetPolicies.groups[2].songs[3..<6]))

        // 负向 8 天一轮：-8 对应 0，-7 对应 1。
        XCTAssertEqual(WidgetPolicies.picks(for: dec24, calendar: shanghai),
                       WidgetPolicies.picks(for: jan1, calendar: shanghai))
        XCTAssertEqual(WidgetPolicies.picks(for: dec25, calendar: shanghai),
                       WidgetPolicies.picks(for: jan2, calendar: shanghai))

        // 跨年相邻两天：12/31（组 3）→ 1/1（组 0）不同组、不重复。
        XCTAssertNotEqual(WidgetPolicies.groupTitle(for: dec31, calendar: shanghai),
                          WidgetPolicies.groupTitle(for: jan1, calendar: shanghai))
        XCTAssertTrue(Set(WidgetPolicies.picks(for: dec31, calendar: shanghai))
            .isDisjoint(with: Set(WidgetPolicies.picks(for: jan1, calendar: shanghai))))
    }

    // MARK: - 刷新点

    func testNextRefreshIsLocalNextMidnight() throws {
        let shanghai = try makeCalendar("Asia/Shanghai")
        let utc = try makeCalendar("UTC")
        let cases: [(Calendar, Int, Int, Int, Int, Int, Int, Int, Int, Int)] = [
            (shanghai, 2026, 1, 1, 0, 0, 0, 2026, 1, 2),
            (shanghai, 2026, 1, 1, 0, 1, 0, 2026, 1, 2),
            (shanghai, 2026, 1, 1, 23, 59, 59, 2026, 1, 2),
            (utc, 2026, 1, 1, 23, 59, 0, 2026, 1, 2),
            (utc, 2026, 12, 31, 23, 59, 0, 2027, 1, 1),
        ]
        for (calendar, year, month, day, hour, minute, second,
             nextYear, nextMonth, nextDay) in cases {
            let date = try makeDate(calendar, year: year, month: month, day: day,
                                    hour: hour, minute: minute, second: second)
            let expected = try makeDate(calendar, year: nextYear, month: nextMonth, day: nextDay)
            let next = WidgetPolicies.nextRefresh(after: date, calendar: calendar)
            XCTAssertEqual(next, expected, "nextRefresh 应为本地次日 00:00")
            XCTAssertGreaterThan(next, date)
            XCTAssertEqual(calendar.component(.hour, from: next), 0)
            XCTAssertEqual(calendar.component(.minute, from: next), 0)
            XCTAssertEqual(calendar.component(.second, from: next), 0)
            XCTAssertTrue(calendar.isDate(next, inSameDayAs: expected))
        }
    }

    func testNextRefreshHandlesDSTDay() throws {
        let newYork = try makeCalendar("America/New_York")
        // 2026-03-08 是美国夏令时开始日（当天只有 23 小时）。
        let dayStart = try makeDate(newYork, year: 2026, month: 3, day: 8, hour: 0)
        let late = try makeDate(newYork, year: 2026, month: 3, day: 8, hour: 23, minute: 59)
        let nextMidnight = try makeDate(newYork, year: 2026, month: 3, day: 9, hour: 0)
        let afterLunch = try makeDate(newYork, year: 2026, month: 3, day: 9, hour: 12, minute: 30)

        XCTAssertEqual(WidgetPolicies.nextRefresh(after: dayStart, calendar: newYork), nextMidnight)
        XCTAssertEqual(WidgetPolicies.nextRefresh(after: late, calendar: newYork), nextMidnight)
        XCTAssertEqual(nextMidnight.timeIntervalSince(dayStart), 23 * 3600, accuracy: 0.5,
                       "夏令时开始日的本地次日零点应比 24h 少 1h")
        XCTAssertEqual(WidgetPolicies.picks(for: WidgetPolicies.nextRefresh(after: late, calendar: newYork),
                                            calendar: newYork),
                       WidgetPolicies.picks(for: afterLunch, calendar: newYork),
                       "刷新点应落在次日，与次日其它时刻同一组")
        XCTAssertEqual(WidgetPolicies.dayIndex(for: late, calendar: newYork), 66)
        XCTAssertEqual(WidgetPolicies.dayIndex(for: nextMidnight, calendar: newYork), 67)
    }

    func testPicksAndGroupTitleAlwaysAgree() throws {
        let shanghai = try makeCalendar("Asia/Shanghai")
        let base = try makeDate(shanghai, year: 2026, month: 1, day: 1, hour: 15)
        for day in -10...20 {
            let date = try XCTUnwrap(shanghai.date(byAdding: .day, value: day, to: base))
            let title = WidgetPolicies.groupTitle(for: date, calendar: shanghai)
            let picks = WidgetPolicies.picks(for: date, calendar: shanghai)
            let group = try XCTUnwrap(WidgetPolicies.groups.first { $0.title == title })
            XCTAssertEqual(picks.count, WidgetPolicies.dailyCount)
            XCTAssertEqual(Set(picks.map(\.title)).count, WidgetPolicies.dailyCount,
                           "同一天 3 首不能重复")
            for song in picks {
                XCTAssertTrue(group.songs.contains(song),
                              "picker 的 3 首必须都来自「\(title)」组：\(song.title)")
            }
        }
    }
}
