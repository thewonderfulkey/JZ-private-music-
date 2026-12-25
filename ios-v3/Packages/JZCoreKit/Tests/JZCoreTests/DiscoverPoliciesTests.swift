import XCTest
@testable import JZCore

final class DiscoverPoliciesTests: XCTestCase {
    private func shanghaiCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? TimeZone(secondsFromGMT: 8 * 3600)!
        return calendar
    }

    private func utcCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int,
                      _ second: Int, calendar: Calendar) -> Date {
        let components = DateComponents(calendar: calendar, timeZone: calendar.timeZone,
                                        year: year, month: month, day: day,
                                        hour: hour, minute: minute, second: second)
        return calendar.date(from: components) ?? Date(timeIntervalSince1970: 0)
    }

    // MARK: - 模块顺序（FR-HOME-001 / D-09）

    func testSectionOrderMatchesD09() {
        let expected = [
            "banner", "artists", "recentPlays", "myPlaylists", "newReleases",
            "kuwoHot", "neteaseHot", "bilibiliChart", "playlistSquare",
        ]
        XCTAssertEqual(DiscoverPolicies.sectionOrder.map(\.rawValue), expected,
                       "数据 section 顺序必须等于 D-09（搜索入口是 UI 固定第一块）")
        XCTAssertEqual(DiscoverSectionID.allCases.map(\.rawValue), expected)
        XCTAssertEqual(DiscoverPolicies.index(of: .banner), 0)
        XCTAssertEqual(DiscoverPolicies.index(of: .playlistSquare), expected.count - 1)
    }

    func testOrderedFiltersAndSortsByD09() {
        let shuffled: [DiscoverSectionID] = [.kuwoHot, .artists, .playlistSquare, .recentPlays, .newReleases]
        XCTAssertEqual(DiscoverPolicies.ordered(shuffled),
                       [.artists, .recentPlays, .newReleases, .kuwoHot, .playlistSquare],
                       "乱序 loader 也必须按 D-09 输出")
        XCTAssertEqual(DiscoverPolicies.ordered([]), [])
        XCTAssertEqual(DiscoverPolicies.ordered([.kuwoHot]), [.kuwoHot])
        // 未实现的模块（没有 loader）不会凭空出现
        XCTAssertFalse(DiscoverPolicies.ordered([.artists, .recentPlays]).contains(.banner))
    }

    // MARK: - 策略表（FR-HOME-002/014 / D-14 / D-15）

    func testRuleTableCoversEverySection() {
        let rules = Dictionary(uniqueKeysWithValues: DiscoverSectionID.allCases.map {
            ($0, DiscoverPolicies.rule(for: $0))
        })
        XCTAssertEqual(rules.count, 9, "策略表必须覆盖全部 9 个数据 section")

        // 内容型：失败行 + 重试；加载有骨架；每日缓存
        for id in [DiscoverSectionID.artists, .newReleases, .kuwoHot, .neteaseHot, .playlistSquare] {
            let rule = rules[id]!
            XCTAssertEqual(rule.failure, .failureRow, "\(id) 内容型失败必须失败行")
            XCTAssertEqual(rule.empty, .failureRow, "\(id) 空数据按失败行")
            XCTAssertEqual(rule.loading, .skeleton, "\(id) 加载显示骨架")
            XCTAssertTrue(rule.cachesDaily, "\(id) 远程内容每日缓存")
        }
        // 个性化：空/失败/加载都隐藏（D-15），不落每日缓存
        for id in [DiscoverSectionID.recentPlays, .myPlaylists] {
            let rule = rules[id]!
            XCTAssertEqual(rule.failure, .hidden)
            XCTAssertEqual(rule.empty, .hidden)
            XCTAssertEqual(rule.loading, .hidden)
            XCTAssertFalse(rule.cachesDaily)
        }
        // Banner：运营位，空/失败隐藏；加载骨架；每日缓存
        XCTAssertEqual(rules[.banner]?.failure, .hidden)
        XCTAssertEqual(rules[.banner]?.empty, .hidden)
        XCTAssertEqual(rules[.banner]?.loading, .skeleton)
        XCTAssertEqual(rules[.banner]?.cachesDaily, true)
        // B 站：D-14 模块整块隐藏（无缓存失败/空/加载都不渲染）
        XCTAssertEqual(rules[.bilibiliChart]?.failure, .hidden)
        XCTAssertEqual(rules[.bilibiliChart]?.empty, .hidden)
        XCTAssertEqual(rules[.bilibiliChart]?.loading, .hidden)
        XCTAssertEqual(rules[.bilibiliChart]?.cachesDaily, true)
    }

    func testDisplayPolicyMatrix() {
        for id in DiscoverSectionID.allCases {
            let rule = DiscoverPolicies.rule(for: id)
            let emptyFailure = DiscoverDisplayPolicy.display(runtime: .loading, rule: rule)
            XCTAssertEqual(emptyFailure, rule.loading == .skeleton ? .skeleton : .hidden,
                           "\(id) loading 映射")

            let empty = DiscoverDisplayPolicy.display(runtime: .loaded(isEmpty: true), rule: rule)
            XCTAssertEqual(empty, rule.empty == .failureRow ? .failure(reason: FailureCopy.discoverEmpty) : .hidden,
                           "\(id) 空数据映射")

            let content = DiscoverDisplayPolicy.display(runtime: .loaded(isEmpty: false), rule: rule)
            XCTAssertEqual(content, .content(notice: nil), "\(id) 有内容映射")

            let stale = DiscoverDisplayPolicy.display(
                runtime: .stale(isEmpty: false), rule: rule)
            XCTAssertEqual(stale, .content(notice: FailureCopy.discoverStaleNotice),
                           "\(id) 有旧内容刷新失败=旧内容+提示（FR-HOME-004）")

            let failed = DiscoverDisplayPolicy.display(runtime: .failed(.offline), rule: rule)
            XCTAssertEqual(failed, rule.failure == .failureRow
                           ? .failure(reason: FailureCopy.message(for: .offline)) : .hidden,
                           "\(id) 无内容失败映射")
        }
    }

    func testStaleKeepsContentWithNoticeForEveryContentType() {
        let contentTypes: [DiscoverSectionID] = [.artists, .newReleases, .kuwoHot, .neteaseHot, .playlistSquare]
        for id in contentTypes {
            let display = DiscoverDisplayPolicy.display(
                runtime: .stale(isEmpty: false), rule: DiscoverPolicies.rule(for: id))
            XCTAssertEqual(display, .content(notice: FailureCopy.discoverStaleNotice),
                           "\(id) 刷新失败不得清空旧内容")
        }
        // B 站有旧内容刷新失败也保留旧块 + 提示（D-14 的隐藏只针对无内容失败）
        XCTAssertEqual(
            DiscoverDisplayPolicy.display(runtime: .stale(isEmpty: false),
                                          rule: DiscoverPolicies.rule(for: .bilibiliChart)),
            .content(notice: FailureCopy.discoverStaleNotice))
    }

    func testFailureRowCopyComesFromFailureCopy() {
        for failure in [AppFailure.offline, .timeout, .httpStatus(500), .decodeFailed] {
            let display = DiscoverDisplayPolicy.display(
                runtime: .failed(failure), rule: DiscoverPolicies.rule(for: .kuwoHot))
            XCTAssertEqual(display, .failure(reason: FailureCopy.message(for: failure)))
        }
        XCTAssertFalse(FailureCopy.discoverEmpty.isEmpty)
        XCTAssertFalse(FailureCopy.discoverStaleNotice.isEmpty)
        XCTAssertFalse(FailureCopy.retry.isEmpty)
    }

    // MARK: - 本地日（FR-HOME-005）

    func testLocalDayBoundaries() {
        let shanghai = shanghaiCalendar()
        let beforeMidnight = date(2026, 12, 15, 23, 59, 59, calendar: shanghai)
        let midnight = date(2026, 12, 16, 0, 0, 0, calendar: shanghai)
        XCTAssertEqual(LocalDay.today(now: beforeMidnight, calendar: shanghai).raw, "2026-12-15")
        XCTAssertEqual(LocalDay.today(now: midnight, calendar: shanghai).raw, "2026-12-16")
        XCTAssertLessThan(LocalDay.today(now: beforeMidnight, calendar: shanghai),
                          LocalDay.today(now: midnight, calendar: shanghai))

        // 本地时区语义：同一时刻在 UTC 还是前一天
        let utc = utcCalendar()
        let shanghaiEight = date(2026, 12, 16, 7, 30, 0, calendar: shanghai)
        XCTAssertEqual(LocalDay.today(now: shanghaiEight, calendar: shanghai).raw, "2026-12-16")
        XCTAssertEqual(LocalDay.today(now: shanghaiEight, calendar: utc).raw, "2026-12-15")
        XCTAssertEqual(LocalDay(raw: "2026-12-15"), LocalDay.today(now: shanghaiEight, calendar: utc))
    }

    func testLocalDayCodableRoundTrip() throws {
        let day = LocalDay(raw: "2026-12-15")
        let data = try JSONEncoder().encode(day)
        let decoded = try JSONDecoder().decode(LocalDay.self, from: data)
        XCTAssertEqual(decoded, day)
    }

    // MARK: - 数量/来源常量（唯一口径）

    func testLimitsAndSourceIDs() {
        XCTAssertEqual(DiscoverSourceIDs.kuwoHotMobileID, "16")
        XCTAssertNotEqual(DiscoverSourceIDs.kuwoHotMobileID, DiscoverSourceIDs.kuwoHotWebID,
                          "ksong.s 必须用手机榜 id；web id 喂进去回 {}")
        XCTAssertEqual(DiscoverSourceIDs.kuwoLatestPlaylistID, "1082685104")
        XCTAssertEqual(DiscoverSourceIDs.neteaseHotChartID, "3778678")
        XCTAssertEqual(DiscoverLimits.maxConcurrentLoads, 4)
        XCTAssertEqual(DiscoverLimits.kuwoHotModule, 21)
        XCTAssertEqual(DiscoverLimits.kuwoHotPage, 100)
        XCTAssertEqual(DiscoverLimits.latestModule, 12)
        XCTAssertEqual(DiscoverLimits.latestPage, 100)
        XCTAssertEqual(DiscoverLimits.squarePageSize, 30)
        XCTAssertEqual(DiscoverLimits.artistPageSize, 30)
        XCTAssertEqual(DiscoverLimits.artistSongsPageSize, 50)
        XCTAssertEqual(DiscoverLimits.playlistDetailPage, 100)
        XCTAssertEqual(DiscoverCacheLocation.evidencePath, "Library/Caches/Discover")
    }

    // MARK: - 歌手分类/字母（FR-HOME-011）

    func testArtistDirectoryCategoriesAndLetters() {
        let categories = DiscoverArtistDirectory.categories
        XCTAssertEqual(categories.map(\.id), [0, 11, 13, 12, 4, 5, 6])
        XCTAssertEqual(categories.map(\.title), ["全部", "华语", "欧美", "组合", "日韩男", "日韩女", "日韩组合"])
        XCTAssertEqual(DiscoverArtistDirectory.allCategoryID, 0)
        XCTAssertEqual(DiscoverArtistDirectory.letters.first, "热门")
        XCTAssertEqual(DiscoverArtistDirectory.letters.count, 27)
        XCTAssertEqual(DiscoverArtistDirectory.letters.last, "Z")
        XCTAssertFalse(DiscoverArtistDirectory.letters.contains("#"), "旧版字母条没有 #，不造假的 #")
        XCTAssertEqual(DiscoverArtistDirectory.categoryTitle(11), "华语")
        XCTAssertEqual(DiscoverArtistDirectory.categoryTitle(999), "全部")
    }

    // MARK: - 本页搜索（G09：复用 IdentityEngine，不另造口径）

    func testListSearchPolicyUsesIdentityKeys() {
        let track = DisplayedTrack(id: TrackID(platform: "kuwo", raw: "1"),
                                   title: "晴天", artists: ["周杰伦"], album: "叶惠美",
                                   duration: 269, coverURL: nil, platform: .kuwo)
        XCTAssertTrue(DiscoverListSearchPolicy.matches(track: track, query: ""))
        XCTAssertTrue(DiscoverListSearchPolicy.matches(track: track, query: "   "))
        XCTAssertTrue(DiscoverListSearchPolicy.matches(track: track, query: "晴天"))
        XCTAssertTrue(DiscoverListSearchPolicy.matches(track: track, query: "周杰伦"))
        XCTAssertTrue(DiscoverListSearchPolicy.matches(track: track, query: "叶惠美"))
        XCTAssertTrue(DiscoverListSearchPolicy.matches(track: track, query: "周杰伦 晴天"),
                      "多词 AND")
        XCTAssertFalse(DiscoverListSearchPolicy.matches(track: track, query: "稻香"))
        XCTAssertFalse(DiscoverListSearchPolicy.matches(track: track, query: "周杰伦 稻香"))

        let english = DisplayedTrack(id: TrackID(platform: "qq", raw: "2"),
                                     title: "Yesterday", artists: ["The Beatles"], album: "Help!",
                                     duration: 120, coverURL: nil, platform: .qq)
        XCTAssertTrue(DiscoverListSearchPolicy.matches(track: english, query: "yester"))
        XCTAssertTrue(DiscoverListSearchPolicy.matches(track: english, query: "beatles"))
        XCTAssertFalse(DiscoverListSearchPolicy.matches(track: english, query: "rolling"))

        // 繁→简折叠复用 IdentityEngine
        let traditional = DisplayedTrack(id: TrackID(platform: "qq", raw: "3"),
                                         title: "後來", artists: ["劉若英"], album: "我等你",
                                         duration: 300, coverURL: nil, platform: .qq)
        XCTAssertTrue(DiscoverListSearchPolicy.matches(track: traditional, query: "后来"))
        XCTAssertTrue(DiscoverListSearchPolicy.matches(track: traditional, query: "刘若英"))
    }

    // MARK: - 文案真实性与格式

    func testCopyTruthfulness() {
        let allSources = [
            DiscoverCopy.kuwoHotSource, DiscoverCopy.newReleasesSource,
            DiscoverCopy.neteaseHotSource, DiscoverCopy.artistsSource,
            DiscoverCopy.squareSource,
        ]
        for source in allSources {
            XCTAssertFalse(source.isEmpty)
            XCTAssertFalse(source.contains("猜你喜欢"), "猜你喜欢已下线（D-09）")
            XCTAssertFalse(source.contains("编辑精选"), "编辑精选已下线")
            XCTAssertFalse(source.contains("四平台合并"), "种子兜底不继承，不得有假来源（FR-HOME-003）")
        }
        XCTAssertTrue(DiscoverCopy.kuwoHotSource.contains("酷我"))
        XCTAssertTrue(DiscoverCopy.newReleasesSource.contains("酷我"))
        XCTAssertTrue(DiscoverCopy.artistsSource.contains("酷我"))
        XCTAssertTrue(DiscoverCopy.squareSource.contains("酷我"))
        XCTAssertTrue(DiscoverCopy.kuwoChartMeta(21).contains("21"))
        XCTAssertTrue(DiscoverCopy.kuwoChartMeta(21).contains("酷我官方榜"))
        XCTAssertTrue(DiscoverCopy.newSongsMeta(100).contains("100"))
        XCTAssertTrue(DiscoverCopy.artistCount(8849).contains("8849"))
        XCTAssertTrue(DiscoverCopy.squareCount(1754).contains("1754"))
    }

    func testCopyFormats() {
        XCTAssertEqual(DiscoverCopy.playlistLoadedNote(loaded: 100, total: 653), "已载入 100 首 / 共 653 首")
        XCTAssertEqual(DiscoverCopy.playlistLoadedNote(loaded: 100, total: 100), "共 100 首")
        XCTAssertEqual(DiscoverCopy.playlistLoadedNote(loaded: 100, total: 0), "共 100 首")
        XCTAssertEqual(DiscoverCopy.artistProgress(shown: 50, total: 1707), "已显示 50 / 1707")
        XCTAssertEqual(DiscoverCopy.artistAllLoaded(70), "已全部加载 · 70 首")
        XCTAssertEqual(DiscoverCopy.artistMeta(fans: 0, songCount: 0, albumCount: 0), "",
                       "0 粉丝/0 首不显示，避免假 0")
        XCTAssertEqual(DiscoverCopy.artistMeta(fans: 1664000, songCount: 1707, albumCount: 35),
                       "166.4万粉丝 · 1707 首 · 35 张专辑")
        XCTAssertEqual(DiscoverCopy.shortCount(999), "999")
        XCTAssertEqual(DiscoverCopy.shortCount(912116), "91.2万")
        XCTAssertEqual(DiscoverCopy.shortCount(230_000_000), "2.3亿")
        XCTAssertEqual(DiscoverCopy.chartRowLabel(rank: 5, title: "晴天", artist: "周杰伦"),
                       "第 5 名 晴天 周杰伦")
        XCTAssertEqual(DiscoverCopy.noMatch("abc"), "没有匹配「abc」的歌")
        XCTAssertEqual(DiscoverCopy.locatedElsewhere("晴天"), "《晴天》不在这个列表里")
        XCTAssertEqual(DiscoverCopy.listCount(shown: 21, total: 21), "共 21 首")
        XCTAssertEqual(DiscoverCopy.listCount(shown: 2, total: 21), "共 2 首（筛选后 · 全部 21 首）")
        XCTAssertEqual(DiscoverCopy.playlistEnd(100), "已显示全部 100 首 · 没有更多了")
    }

    func testBannerCaptionRule() {
        XCTAssertNil(DiscoverCopy.neteaseBannerCaption(""))
        XCTAssertNil(DiscoverCopy.neteaseBannerCaption("歌单"))
        XCTAssertNil(DiscoverCopy.neteaseBannerCaption("活动"))
        XCTAssertNil(DiscoverCopy.neteaseBannerCaption("新歌"))
        XCTAssertNil(DiscoverCopy.neteaseBannerCaption("AB"))
        XCTAssertEqual(DiscoverCopy.neteaseBannerCaption("  夜跑慢歌清单  "), "夜跑慢歌清单")
    }

    // MARK: - S2 子行策略 / 文案 / 来源标签

    func testSubRowPolicyCoversNeteasePlaylists() {
        XCTAssertEqual(DiscoverSubRowID.allCases, [.neteasePlaylists])
        let rule = DiscoverSubRowDisplayPolicy.rule(for: .neteasePlaylists)
        XCTAssertEqual(rule.loading, .skeleton)
        XCTAssertEqual(rule.empty, .failureRow)
        XCTAssertEqual(rule.failure, .failureRow)
        XCTAssertTrue(rule.cachesDaily)

        XCTAssertEqual(DiscoverSubRowDisplayPolicy.display(runtime: .loading, rule: rule), .skeleton)
        XCTAssertEqual(DiscoverSubRowDisplayPolicy.display(runtime: .loaded(isEmpty: false), rule: rule),
                       .content(notice: nil))
        XCTAssertEqual(DiscoverSubRowDisplayPolicy.display(runtime: .loaded(isEmpty: true), rule: rule),
                       .failure(reason: FailureCopy.discoverNeteasePlaylistUnavailable),
                       "空数据按失败行（不静默消失）")
        XCTAssertEqual(DiscoverSubRowDisplayPolicy.display(runtime: .stale(isEmpty: false), rule: rule),
                       .content(notice: FailureCopy.discoverStaleNotice), "有旧内容刷新失败=旧内容+提示")
        XCTAssertEqual(DiscoverSubRowDisplayPolicy.display(runtime: .stale(isEmpty: true), rule: rule),
                       .failure(reason: FailureCopy.discoverNeteasePlaylistUnavailable))
        XCTAssertEqual(DiscoverSubRowDisplayPolicy.display(runtime: .failed(.offline), rule: rule),
                       .failure(reason: FailureCopy.discoverNeteasePlaylistReason(.offline)),
                       "失败原因只来 FailureCopy（标题+真实原因）")
        XCTAssertEqual(FailureCopy.discoverNeteasePlaylistReason(.offline),
                       "网易歌单暂时取不到：网络不可用，等网恢复后重试")
        XCTAssertEqual(DiscoverSubRowDisplayPolicy.display(runtime: .dismissed, rule: rule), .hidden,
                       "关闭仅隐藏本子行，不影响其它块")
    }

    func testS2CopyFormats() {
        XCTAssertEqual(DiscoverCopy.neteasePlaylistCardMeta(0), "网易歌单")
        XCTAssertEqual(DiscoverCopy.neteasePlaylistCardMeta(20), "20 首")
        XCTAssertEqual(DiscoverCopy.neteasePlaylistMeta(songCount: 3, creator: "小明"),
                       "3 首 · 网易歌单 · 小明")
        XCTAssertEqual(DiscoverCopy.neteasePlaylistMeta(songCount: 3, creator: ""),
                       "3 首 · 网易歌单")
        XCTAssertEqual(DiscoverCopy.squareNeteaseMeta(30), "30 张 · 网易歌单")
        XCTAssertEqual(DiscoverCopy.biliModuleMeta(period: 234, weekdayText: "每周五"),
                       "第234期 · 每周五更新")
        XCTAssertEqual(DiscoverCopy.biliModuleMeta(period: 234, weekdayText: nil), "第234期")
        XCTAssertEqual(DiscoverCopy.biliModuleMeta(period: 234, weekdayText: ""), "第234期")
        XCTAssertEqual(DiscoverCopy.biliPeriodPill(period: 56, dateText: "12月8日"),
                       "第56期 · 12月8日更新")
        XCTAssertEqual(DiscoverCopy.biliPeriodRow(period: 56, dateText: "12月8日"),
                       "第56期 · 12月8日")
        XCTAssertEqual(DiscoverCopy.biliPeriodYear(2026), "2026 年", "年份分组头不得带千分位（2,026）")
        XCTAssertEqual(DiscoverCopy.biliPeriodYear(2025), "2025 年")
        XCTAssertEqual(DiscoverCopy.biliChartMeta(20), "共 20 首 · Bilibili全站音乐榜")
        XCTAssertEqual(DiscoverCopy.biliHeatText(64_000), "6.4万热")
        XCTAssertEqual(DiscoverCopy.biliHeatText(9_999), "9999热")
        XCTAssertEqual(DiscoverCopy.biliHeatText(0), "0热")
        XCTAssertEqual(DiscoverCopy.biliHeatText(-5), "0热")
        XCTAssertEqual(DiscoverCopy.biliRowLabel(rank: 1, title: "雨爱", artist: "杨丞琳", heat: 64_000),
                       "第 1 名 雨爱 杨丞琳 6.4万热")
        XCTAssertEqual(DiscoverCopy.biliHotTab, "热歌榜")
        XCTAssertEqual(DiscoverCopy.biliCreationTab, "二创榜")
        XCTAssertEqual(DiscoverCopy.biliPeriods, "往期")
        XCTAssertEqual(DiscoverCopy.squareSourceKuwo, "酷我")
        XCTAssertEqual(DiscoverCopy.squareSourceNetease, "网易")
        XCTAssertEqual(DiscoverCopy.squareNeteaseShown(30), "已显示全部 30 张 · 网易歌单")
        XCTAssertEqual(DiscoverCopy.squareNeteaseProgress(shown: 100, total: 676),
                       "已显示 100 / 676 张 · 网易歌单")
        XCTAssertEqual(DiscoverCopy.squareNeteaseProgress(shown: 676, total: 676),
                       "已显示 676 / 676 张 · 网易歌单")
        XCTAssertEqual(DiscoverCopy.bannerPageLabel(current: 0, count: 3), "第 1 张，共 3 张")
        XCTAssertEqual(DiscoverCopy.bannerPageLabel(current: 2, count: 3), "第 3 张，共 3 张")
        XCTAssertEqual(DiscoverCopy.bannerCardLabel(caption: "夜跑慢歌清单", index: 1, count: 3),
                       "夜跑慢歌清单，第 2 张，共 3 张")
        XCTAssertEqual(DiscoverCopy.bannerCardLabel(caption: nil, index: 0, count: 2),
                       "推荐歌单，第 1 张，共 2 张", "无真实标题时回退通用无障碍文案，不造标题")
        XCTAssertEqual(DiscoverCopy.biliClose, "关闭")
        XCTAssertEqual(DiscoverCopy.biliPeriodPlaceholder, "选择期数")
        XCTAssertEqual(DiscoverCopy.neteasePlaylistDismiss, "关闭这一行")
        XCTAssertEqual(DiscoverCopy.biliPeriodsTitle, "往期期数")
    }

    func testBiliRowIdentitySourceLabelsAndSeedFailureCopy() {
        let biliRow = DisplayedTrack(
            id: TrackID(platform: DiscoverSourceIDs.bilibiliTrackPlatform, raw: "MA1001"),
            title: "雨爱", artists: ["杨丞琳"], album: "Rainie & Love", duration: 0,
            coverURL: "https://img.example/bili.jpg", platform: .local)
        XCTAssertTrue(biliRow.isBilibiliChartRow, "B 站榜行由合成 id 平台识别，不新增 MusicPlatform")
        XCTAssertEqual(ShareText.make(biliRow),
                       "《雨爱》 · 杨丞琳 · Rainie & Love · 来自B站",
                       "B 站行不写被复用的 .local 占位（不出现「来自本地文件」）")

        let normal = DisplayedTrack(id: TrackID(platform: "kuwo", raw: "1"),
                                    title: "晴天", artists: ["周杰伦"], album: "叶惠美",
                                    duration: 269, coverURL: nil, platform: .kuwo)
        XCTAssertFalse(normal.isBilibiliChartRow)
        XCTAssertTrue(ShareText.make(normal).hasSuffix("来自酷我音乐"), "普通记录分享文案不变")

        // 解析失败专属文案（展示身份不会因此变化；行保留、当前首停住提示）
        XCTAssertEqual(FailureCopy.message(for: .unknown(BiliSeedFailure.unresolved)),
                       "没搜到这首歌的原曲，稍后再试")
        XCTAssertEqual(FailureCopy.message(for: .unknown("whatever")), "出了点问题，重试一次")
    }

    // MARK: - M8-10 T6 歌手搜索模糊匹配（唯一规则）

    func testArtistSearchRulesMatchFuzzyAliasAndSubsequence() {
        XCTAssertEqual(ArtistSearchRules.matchScore(name: "周杰伦", alias: "Jay Chou", query: "周杰伦"), 0)
        XCTAssertEqual(ArtistSearchRules.matchScore(name: "周杰伦", alias: "Jay Chou", query: "jay chou"), 0)
        XCTAssertEqual(ArtistSearchRules.matchScore(name: "周杰伦", alias: "Jay Chou", query: "周杰"), 1)
        XCTAssertEqual(ArtistSearchRules.matchScore(name: "周杰伦", alias: "Jay Chou", query: "杰伦"), 2)
        XCTAssertEqual(ArtistSearchRules.matchScore(name: "周杰伦", alias: "Jay Chou", query: "周伦"), 3,
                       "非连续子序列也命中（周…伦）")
        XCTAssertNil(ArtistSearchRules.matchScore(name: "周杰伦", alias: nil, query: "林俊杰"))
        XCTAssertNil(ArtistSearchRules.matchScore(name: "周杰伦", alias: nil, query: " "))
        XCTAssertTrue(ArtistSearchRules.isSubsequence("周伦", of: "周杰伦"))
        XCTAssertFalse(ArtistSearchRules.isSubsequence("伦周", of: "周杰伦"))

        // M8-10 复核补充：拼音、首字母、全角、繁简都算模糊匹配。
        XCTAssertEqual(ArtistSearchRules.matchScore(name: "周杰伦", alias: nil, query: "zhoujielun"), 0)
        XCTAssertEqual(ArtistSearchRules.matchScore(name: "周杰伦", alias: nil, query: "zhoujie"), 1)
        XCTAssertEqual(ArtistSearchRules.matchScore(name: "周杰伦", alias: nil, query: "zjl"), 0)
        XCTAssertEqual(ArtistSearchRules.matchScore(name: "周杰伦", alias: nil, query: "周杰伦"), 0)
        XCTAssertEqual(ArtistSearchRules.matchScore(name: "周杰倫", alias: nil, query: "周杰伦"), 0)
        XCTAssertEqual(ArtistSearchRules.matchScore(name: "周杰伦", alias: "Jay Chou", query: "ＪＡＹ"), 1)
        XCTAssertEqual(ArtistSearchRules.matchScore(name: "周杰伦", alias: "Jay Chou", query: "jay chou"), 0)
        XCTAssertNil(ArtistSearchRules.matchScore(name: "周杰伦", alias: nil, query: "zzzz"))
        // 短拉丁查询不走子序列：避免 pinyin 散落 j…a…y 的无关名字被搜出来。
        XCTAssertNil(ArtistSearchRules.matchScore(name: "徐佳莹", alias: nil, query: "jay"))
        XCTAssertNil(ArtistSearchRules.matchScore(name: "蔡健雅", alias: nil, query: "jay"))
        XCTAssertNil(ArtistSearchRules.matchScore(name: "周杰伦", alias: nil, query: "jay"))
    }

    func testArtistSearchRulesUniqueNamesSplitsDedupesAndLimits() {
        let names = ArtistSearchRules.uniqueNames(["周杰伦/方文山", "周杰伦", "方文山、A & B"])
        XCTAssertEqual(names, ["周杰伦", "方文山", "A", "B"])
        let limited = ArtistSearchRules.uniqueNames(["A/B/C/D"], limit: 2)
        XCTAssertEqual(limited, ["A", "B"])
        XCTAssertEqual(ArtistSearchRules.uniqueNames([" ", "/", "&"]), [])
    }

    func testSquareNeteaseProgressCopyDoesNotPretend30IsAll() {
        XCTAssertEqual(DiscoverCopy.squareNeteaseProgress(shown: 100, total: 676),
                       "已显示 100 / 676 张 · 网易歌单")
        XCTAssertEqual(DiscoverCopy.squareNeteaseShown(676), "已显示全部 676 张 · 网易歌单")
        XCTAssertEqual(DiscoverLimits.neteasePlaylistLimit, 100, "实测接口单页上限 100")
        XCTAssertEqual(DiscoverLimits.artistSearchLimit, 24)
    }
}
