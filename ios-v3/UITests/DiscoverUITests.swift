import XCTest
import CoreGraphics

/// M6-S1 发现页 UI 判据（离线 demo：`JZ_DEMO=1` + 按用例追加场景变量）。
///
/// 夹具命名见 `ios-v3/App/DemoDiscover.swift`（"Demo 热歌 001" / "Demo 新歌 001" /
/// "Demo 热门歌单 001" / "Demo 最新歌单 001" / "Demo 歌单曲 001" / "Demo 全部歌手 001" /
/// "Z Demo 歌手 1" / "Demo 歌曲 001" …）；本文件断言与之一致。
///
/// 约定：
/// - 每个用例独立 `launch()`；不连真实网络/真实数据；
/// - 不依赖固定坐标：滚动/定位都按元素或 identifier 做；
/// - 点行 / 播放全部 / 随机不会自动弹播放页（与收藏/详情页一致）→ 经 `player.mini` 打开再断言 `player.title`；
/// - 队列行数：`sheet.queue.row.N` 从 0 数到 N-1，滚到底确认末行存在、下一行不存在（防单曲/漏行）。
final class DiscoverUITests: XCTestCase {
    private var app: XCUIApplication!

    private let d09Order = ["artists", "recentPlays", "newReleases", "kuwoHot", "playlistSquare"]

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["JZ_DEMO"] = "1"
    }

    override func tearDown() {
        app = nil
        super.tearDown()
    }

    // MARK: - 1. 顺序 + 旧标识（S1-1；FR-HOME-001）

    func testModulesAppearInD09Order() {
        launch()

        // 首屏旧标识保留：不等网络立即出现（SearchFocusUITests / JZMusicHelperUITests 依赖）。
        XCTAssertTrue(app.staticTexts["screen.discover"].waitForExistence(timeout: 15),
                      "发现页首屏没有 screen.discover")
        XCTAssertTrue(app.buttons["search.entry"].waitForExistence(timeout: 10),
                      "发现页没有 search.entry")

        // 最近播放由真实 RecentPlayRecorder 产生（JZ_DEMO 预置队列“晴天”）；兼容 FavoritesUITests。
        let recentEntry = element("recent.entry")
        if !recentEntry.waitForExistence(timeout: 20) {
            // 首帧 loadIfNeeded 早于 demo 队列落库时，切走再回发现页触发本地重读（用户可见行为等价）。
            app.buttons["tab.favorites"].tap()
            settle(0.6)
            app.buttons["tab.discover"].tap()
        }
        XCTAssertTrue(recentEntry.waitForExistence(timeout: 20),
                      "发现页没有 recent.entry（最近播放模块没出现）")

        assertNoLegacyOrUnimplementedModules()

        // 从顶到底滚动：记录各 section 首次出现顺序；同屏时按 frame.minY 断言 D-09 顺序。
        var appearance: [String] = []
        for _ in 0..<24 {
            let byFrame = frameOrderedSections()
            let expected = d09Order.filter { byFrame.contains($0) }
            XCTAssertEqual(byFrame, expected,
                           "同屏 section 的 frame.minY 顺序与 D-09 不一致：\(byFrame)")
            for id in byFrame where !appearance.contains(id) {
                appearance.append(id)
            }
            if appearance.contains("playlistSquare") && appearance.count == d09Order.count {
                break
            }
            app.swipeUp()
            settle(0.45)
        }
        XCTAssertEqual(appearance, d09Order,
                       "发现页 sections 首次出现顺序应为 D-09（搜索 → 歌手大全 → 最近播放 → 最新单曲 → 酷我热歌 → 歌单广场），实际：\(appearance)")

        // 滚到底后再确认一次：未实现模块（Banner/我的歌单/网易热歌/B 站榜）无标题、无占位。
        assertNoLegacyOrUnimplementedModules()
        attachScreen("发现-模块顺序")
    }

    // MARK: - 2. 缓存首帧无骨架（S1-5；FR-HOME-005）

    func testCachedFirstFrameHasContentNoSkeleton() {
        launch(["JZ_DISCOVER_CACHED": "1"])

        // 预置今日缓存 + hold loaders：首帧直接是 content，不该先闪骨架/失败行。
        XCTAssertTrue(element("discover.section.artists").waitForExistence(timeout: 5),
                      "缓存首帧没有歌手大全内容 section（可能先闪了骨架，或缓存没 prime 到首帧）")
        XCTAssertTrue(element("discover.section.newReleases").waitForExistence(timeout: 5),
                      "缓存首帧没有最新单曲内容 section")
        assertNoSkeletonOrFailure()
        XCTAssertTrue(waitForText(containing: "Demo 全部歌手 001", timeout: 5),
                      "缓存首帧没有夹具歌手 Demo 全部歌手 001")
        XCTAssertTrue(waitForText(containing: "Demo 新歌 001", timeout: 5),
                      "缓存首帧没有夹具新歌 Demo 新歌 001")
        attachScreen("发现-缓存首帧")

        // 酷我热歌：缓存里也应是内容（loader 被 hold；无缓存的话会一直是骨架）。
        if !element("discover.section.kuwoHot").exists {
            _ = scrollToHomeElement("discover.section.kuwoHot", maxSwipes: 8)
        }
        XCTAssertTrue(element("discover.section.kuwoHot").exists, "缓存场景滚动后没有酷我热歌内容 section")
        XCTAssertTrue(waitForText(containing: "Demo 热歌 001", timeout: 8),
                      "缓存内容里没有 Demo 热歌 001")
        assertNoSkeletonOrFailure()

        // 歌单广场：同样应是内容，无骨架/失败。
        _ = scrollToHomeElement("discover.section.playlistSquare", maxSwipes: 16)
        XCTAssertTrue(element("discover.section.playlistSquare").exists,
                      "缓存场景滚动后没有歌单广场内容 section")
        XCTAssertTrue(waitForText(containing: "Demo 热门歌单 001", timeout: 8),
                      "缓存内容里没有 Demo 热门歌单 001")
        assertNoSkeletonOrFailure()
        attachScreen("发现-缓存滚动到底")
    }

    // MARK: - 3. 离线全失败：失败行 + 重试 + 无假数据（S1-2/S1-3；FR-HOME-002/003）

    func testOfflineShowsFailureRowsAndNoFakeRows() {
        launch(["JZ_DISCOVER_FAIL": "all"])

        // 顶部两块：失败行 + 重试（文案来自 FailureCopy.message(for: .offline)）。
        for id in ["artists", "newReleases"] {
            let failure = element("discover.failure.\(id)")
            XCTAssertTrue(failure.waitForExistence(timeout: 20), "离线场景缺少失败行 discover.failure.\(id)")
            XCTAssertTrue(failure.label.contains("网络不可用"),
                          "离线失败行文案应来自 FailureCopy（网络不可用…），实际：\(failure.label)")
            XCTAssertTrue(element("discover.retry.\(id)").exists, "离线场景缺少重试按钮 discover.retry.\(id)")
            XCTAssertFalse(element("discover.section.\(id)").exists, "离线全失败时不应出现内容 section：\(id)")
        }
        assertNoFixtureFakeRows()
        // 下方两块：滚到失败行（懒加载 section 滚到附近才实例化）。
        for id in ["kuwoHot", "playlistSquare"] {
            let failure = element("discover.failure.\(id)")
            if !failure.exists {
                _ = scrollToHomeElement("discover.failure.\(id)", maxSwipes: 10)
            }
            XCTAssertTrue(failure.exists, "离线场景缺少失败行 discover.failure.\(id)")
            if failure.exists {
                XCTAssertTrue(failure.label.contains("网络不可用"),
                              "离线失败行文案应来自 FailureCopy（网络不可用…），实际：\(failure.label)")
            }
            XCTAssertTrue(element("discover.retry.\(id)").exists, "离线场景缺少重试按钮 discover.retry.\(id)")
            XCTAssertFalse(element("discover.section.\(id)").exists, "离线全失败时不应出现内容 section：\(id)")
        }
        XCTAssertTrue(hasText(containing: "重试"), "离线失败行没有重试文案")

        // 无假数据：夹具歌名一个都不能出现。
        assertNoFixtureFakeRows()

        // 除本地最近播放外（D-15：个性化本地数据；JZ_DEMO 会记录“晴天”），不应有其它内容 section。
        let sectionIDs = Array(Set(elements(prefix: "discover.section.").map(\.identifier)))
        let unexpected = sectionIDs.filter { !$0.hasPrefix("discover.section.recentPlays") }
        XCTAssertTrue(unexpected.isEmpty,
                      "离线全失败时内容模块不应出现内容 section（仅本地最近播放允许）：\(unexpected.sorted())")

        // 再滚一遍，确认懒加载的模块也没有假数据冒出来。
        app.swipeUp()
        settle(0.5)
        app.swipeUp()
        settle(0.5)
        assertNoFixtureFakeRows()
        attachScreen("发现-离线失败行")
    }

    // MARK: - 4. 单块失败 + 重试恢复（S1-4；FR-HOME-002/014）

    func testSingleSectionFailureRetriesAndRecovers() {
        launch(["JZ_DISCOVER_FAIL_ONCE": "kuwoHot"])

        // 其他块正常（单块失败隔离）。
        XCTAssertTrue(element("discover.section.artists").waitForExistence(timeout: 20),
                      "单块失败不应影响歌手大全")
        XCTAssertTrue(element("discover.section.newReleases").waitForExistence(timeout: 15),
                      "单块失败不应影响最新单曲")

        // 酷我热歌：先失败行 + 重试，且此时没有热歌行/内容 section。
        let failure = element("discover.failure.kuwoHot")
        if !failure.waitForExistence(timeout: 6) {
            _ = scrollToHomeElement("discover.failure.kuwoHot", maxSwipes: 10)
        }
        XCTAssertTrue(failure.exists, "首次取数失败后没有酷我热歌失败行")
        XCTAssertTrue(element("discover.retry.kuwoHot").waitForExistence(timeout: 8),
                      "酷我热歌失败行没有重试按钮")
        XCTAssertFalse(element("discover.section.kuwoHot").exists,
                       "酷我热歌失败时不应出现内容 section")
        XCTAssertFalse(element("discover.kuwoHot.row").exists, "酷我热歌失败时不应出现行")
        // 歌单广场（单块失败不影响其它内容块）：此时内容块仍应存在。
        if !element("discover.section.playlistSquare").exists {
            _ = scrollToHomeElement("discover.section.playlistSquare", maxSwipes: 8)
        }
        XCTAssertTrue(element("discover.section.playlistSquare").exists,
                      "单块失败不应影响歌单广场内容")

        // 回到失败行，点重试。
        let retry = element("discover.retry.kuwoHot")
        XCTAssertTrue(reveal(retry, maxSwipes: 12), "重试按钮滚不到可见区域")
        attachScreen("发现-单块失败")
        retry.tap()

        // 重试成功：失败行消失、21 行出现，且仍按官方名次排列。
        XCTAssertTrue(failure.waitForNonExistence(timeout: 20), "点重试后失败行没消失")
        let rows = waitForHomeRows("discover.kuwoHot.row", expected: 21, timeout: 25)
        XCTAssertEqual(rows.count, 21, "重试恢复后酷我热歌模块应有 21 行，实际 \(rows.count)")
        XCTAssertTrue(element("discover.section.kuwoHot").waitForExistence(timeout: 10),
                      "重试恢复后没有酷我热歌内容 section")
        let fifth = element(identifier: "discover.kuwoHot.row",
                            containing: "第 5 名 Demo 热歌 005 Demo 歌手 5")
        XCTAssertTrue(fifth.exists, "重试恢复后没有官方第 5 名行")
        XCTAssertTrue(waitUntil(timeout: 6) { !self.element("discover.retry.kuwoHot").exists },
                      "重试恢复后仍残留重试按钮")
        attachScreen("发现-重试恢复")
    }

    // MARK: - 5. 点第 5 行：整列 21 首队列（S1-6/S1-8；FR-HOME-006/007）

    func testTappingKuwoRowQueuesWholeColumn() {
        launch()
        let rows = waitForHomeRows("discover.kuwoHot.row", expected: 21, timeout: 30)
        XCTAssertEqual(rows.count, 21, "酷我热歌模块应有 21 行，实际 \(rows.count)")

        // 官方名次不重排：按 frame.minY 排的第 i 行 = 第 i+1 名。
        for (index, row) in rows.enumerated() {
            let expectedLabel = "第 \(index + 1) 名 Demo 热歌 \(pad3(index + 1)) Demo 歌手 \(index + 1)"
            XCTAssertEqual(row.label, expectedLabel,
                           "第 \(index + 1) 行不是官方第 \(index + 1) 名（疑似重排/漏行），实际：\(row.label)")
        }

        // 点第 5 行（index 4）。
        let fifth = element(identifier: "discover.kuwoHot.row",
                            containing: "第 5 名 Demo 热歌 005 Demo 歌手 5")
        XCTAssertTrue(fifth.waitForExistence(timeout: 8), "找不到官方第 5 名行")
        revealAndTap(fifth, maxSwipes: 12)

        // 播放页当前项 = 第 5 首；打开队列：21 行、当前 index 4、来源“来自榜单”。
        openPlayerAndAssertTitle("Demo 热歌 005")
        openQueueFromPlayer()
        assertQueueCount(expected: 21,
                         firstTitle: "Demo 热歌 001",
                         lastTitle: "Demo 热歌 021",
                         currentIndex: 4,
                         currentTitle: "Demo 热歌 005",
                         origin: "来自榜单")
        attachScreen("发现-酷我热歌-队列21")
    }

    // MARK: - 6. 最新单曲：排序 + 点卡 12 首队列（S1-7/S1-8；FR-HOME-008/007）

    func testLatestSongsShowDateDescendingOrder() {
        launch()
        if !element("discover.new.card").exists {
            _ = scrollToHomeElement("discover.new.card", maxSwipes: 10)
        }
        XCTAssertTrue(element("discover.new.card").waitForExistence(timeout: 20),
                      "发现页没有最新单曲卡片")

        // 12 张卡都在树里（HStack 非 Lazy），按 minX 从左到右 = 夹具 001..012（日期倒序、同日保序、缺日期最后）。
        let cards = sortedElements("discover.new.card")
        XCTAssertEqual(cards.count, 12, "最新单曲模块应有 12 张卡，实际 \(cards.count)")
        if cards.count == 12 {
            for (index, card) in cards.enumerated() {
                XCTAssertTrue(card.label.contains("Demo 新歌 \(pad3(index + 1))"),
                              "最新单曲第 \(index + 1) 张应为 Demo 新歌 \(pad3(index + 1))（日期倒序），实际：\(card.label)")
            }
        }

        // 点第一张卡（Demo 新歌 001）→ 队列 = 这一排 12 首、当前第 1、来源“来自发现”。
        let first = element(identifier: "discover.new.card", containing: "Demo 新歌 001")
        XCTAssertTrue(first.waitForExistence(timeout: 8), "找不到第一张最新单曲卡 Demo 新歌 001")
        revealAndTap(first, maxSwipes: 8)
        openPlayerAndAssertTitle("Demo 新歌 001")
        openQueueFromPlayer()
        assertQueueCount(expected: 12,
                         firstTitle: "Demo 新歌 001",
                         lastTitle: "Demo 新歌 012",
                         currentIndex: 0,
                         currentTitle: "Demo 新歌 001",
                         origin: "来自发现")
        attachScreen("发现-最新单曲-队列12")
    }

    // MARK: - 7. 歌单广场：切排序 + 滚到底自动加载（S1-9；FR-HOME-010）

    func testSquareSwitchSortAndLoadToEnd() {
        launch()
        let viewAll = element("discover.viewAll.playlistSquare")
        if !viewAll.exists {
            _ = scrollToHomeElement("discover.viewAll.playlistSquare", maxSwipes: 18)
        }
        XCTAssertTrue(viewAll.exists, "发现页没有歌单广场查看全部入口")
        revealAndTap(viewAll, maxSwipes: 14)
        XCTAssertTrue(element("screen.square").waitForExistence(timeout: 15), "歌单广场整页没打开")

        // 默认热门：第一页第一张 Demo 热门歌单 001（只认可点卡：推入后根页隐藏卡不算）。
        let hotFirst = hittableElement("discover.square.card", containing: "Demo 热门歌单 001", timeout: 20)
        XCTAssertTrue(hotFirst.exists && hotFirst.isHittable,
                      "歌单广场默认（热门）没有可点的 Demo 热门歌单 001")

        // 切“最新”：卡片变为 Demo 最新歌单 001，热门卡消失（真实传 sort 参数，不是本地假筛）。
        let sortNew = app.buttons["discover.square.sort.new"]
        XCTAssertTrue(sortNew.waitForExistence(timeout: 10), "歌单广场没有“最新”排序 chip")
        revealAndTap(sortNew, maxSwipes: 6)
        let newFirst = hittableElement("discover.square.card", containing: "Demo 最新歌单 001", timeout: 20)
        XCTAssertTrue(newFirst.exists && newFirst.isHittable,
                      "切“最新”后没有可点的 Demo 最新歌单 001")
        XCTAssertTrue(waitUntil(timeout: 10) {
            !self.hasHittableElement("discover.square.card", containing: "Demo 热门歌单 001")
        }, "切“最新”后仍残留可点的热门歌单卡片")

        // 滚到底：30/30/15 自动翻页；出现“没有更多了”与最后一张 Demo 最新歌单 075。
        let end = element("discover.square.end")
        var swipes = 0
        while !end.exists && swipes < 32 {
            app.swipeUp()
            settle(0.35)
            swipes += 1
        }
        XCTAssertTrue(end.waitForExistence(timeout: 12),
                      "歌单广场滚到底没有出现 discover.square.end（共上滑 \(swipes) 次；分页可能没自动加载）")
        if end.exists {
            XCTAssertTrue(end.label.contains("没有更多了"),
                          "歌单广场到底文案应为「没有更多了」，实际：\(end.label)")
        }
        let lastCard = scrollToHittable("discover.square.card", containing: "Demo 最新歌单 075",
                                        maxSwipes: 8, timeout: 12)
        XCTAssertTrue(lastCard.exists && lastCard.isHittable,
                      "歌单广场到底后没有最后一张 Demo 最新歌单 075（75 张没加载完）")
        let visibleCards = sortedElements("discover.square.card").filter { $0.isHittable }
        XCTAssertGreaterThan(visibleCards.count, 0, "歌单广场到底后没有可见卡片")
        XCTAssertFalse(hasText(containing: "曲风"), "歌单广场不应出现曲风筛选（不做假筛选）")
        XCTAssertFalse(element(identifier: "discover.square.card", containing: "Demo 最新歌单 076").exists,
                       "歌单广场出现了不存在的 Demo 最新歌单 076")
        attachScreen("发现-歌单广场-最新到底")
    }

    // MARK: - 8. 歌单详情：已载入 100 / 共 120 + 播放全部（S1-10；FR-HOME-010）

    func testPlaylistDetailShowsLoadedCountAndActions() {
        launch()
        let viewAll = element("discover.viewAll.playlistSquare")
        if !viewAll.exists {
            _ = scrollToHomeElement("discover.viewAll.playlistSquare", maxSwipes: 18)
        }
        XCTAssertTrue(viewAll.exists, "发现页没有歌单广场查看全部入口")
        revealAndTap(viewAll, maxSwipes: 14)
        XCTAssertTrue(element("screen.square").waitForExistence(timeout: 15), "歌单广场整页没打开")

        // 点第一张卡（默认热门 → Demo 热门歌单 001）→ 歌单详情（只认可点卡，避开 Home 隐藏卡）。
        let firstCard = hittableElement("discover.square.card", containing: "Demo 热门歌单 001", timeout: 20)
        XCTAssertTrue(firstCard.exists && firstCard.isHittable, "歌单广场没有可点的 Demo 热门歌单 001")
        revealAndTap(firstCard, maxSwipes: 8)
        XCTAssertTrue(element("screen.playlist").waitForExistence(timeout: 20), "歌单详情页没打开")
        XCTAssertTrue(waitUntil(timeout: 10) { self.element("screen.playlist").label == "Demo 热门歌单 001" },
                      "歌单详情名称应为「Demo 热门歌单 001」，实际「\(element("screen.playlist").label)」")

        // 已载入 100 / 共 120（FR-HOME-010：不制造「120 首都能播」错觉）。
        let loaded = element("discover.playlist.loaded")
        XCTAssertTrue(loaded.waitForExistence(timeout: 20), "歌单详情没有「已载入 / 共 N 首」说明")
        XCTAssertTrue(waitUntil(timeout: 8) { loaded.label == "已载入 100 首 / 共 120 首" },
                      "已载入说明应为「已载入 100 首 / 共 120 首」，实际：\(loaded.label)")
        XCTAssertTrue(hasText(containing: "已载入 100 首 / 共 120 首"),
                      "页面上看不到「已载入 100 首 / 共 120 首」")
        XCTAssertEqual(elements("discover.playlist.row").count > 0, true,
                       "歌单详情没有歌曲行")

        // 第一行 Demo 歌单曲 001；播放全部 → 从第 1 行起整列（当前 Demo 歌单曲 001，origin 来自歌单）。
        let firstRow = element(identifier: "discover.playlist.row",
                               containing: "Demo 歌单曲 001 Demo 歌手 1")
        XCTAssertTrue(firstRow.waitForExistence(timeout: 15), "歌单详情没有第一行 Demo 歌单曲 001")
        let playAll = app.buttons["discover.list.playAll"]
        XCTAssertTrue(playAll.waitForExistence(timeout: 10), "歌单详情没有播放全部按钮")
        playAll.tap()
        openPlayerAndAssertTitle("Demo 歌单曲 001")
        openQueueFromPlayer()
        XCTAssertTrue(waitForText(containing: "来自歌单", timeout: 6), "歌单详情队列来源应为「来自歌单」")
        closeQueueSheet()
        closePlayer()

        // 返回歌单广场。
        XCTAssertTrue(element("screen.playlist").waitForExistence(timeout: 10), "关掉播放页后没回到歌单详情")
        goBack()
        XCTAssertTrue(element("screen.square").waitForExistence(timeout: 10), "返回后没回到歌单广场")
        attachScreen("发现-歌单详情")
    }

    // MARK: - 9. 歌手大全：切分类 + 点 Z + 进歌手页（S1-11；FR-HOME-011）

    func testArtistDirectorySwitchesCategoriesAndLetter() {
        launch()
        let viewAll = element("discover.viewAll.artists")
        XCTAssertTrue(viewAll.waitForExistence(timeout: 20), "发现页没有歌手大全查看全部入口")
        revealAndTap(viewAll, maxSwipes: 8)
        XCTAssertTrue(element("screen.artists").waitForExistence(timeout: 15), "歌手大全整页没打开")

        // 默认“全部”分类：第一页第一张 Demo 全部歌手 001（只认可点卡，避开 Home 隐藏卡）；总数 45 位。
        let allFirst = hittableElement("discover.artists.card", containing: "Demo 全部歌手 001", timeout: 20)
        XCTAssertTrue(allFirst.exists && allFirst.isHittable,
                      "歌手大全默认分类没有可点的 Demo 全部歌手 001")
        XCTAssertTrue(waitUntil(timeout: 10) {
            self.element("discover.list.count").label == "45 位 · 酷我歌手"
        }, "歌手大全应显示真实总数「45 位 · 酷我歌手」，实际「\(element("discover.list.count").label)」")

        // 切 6 个非默认分类（覆盖 7 个分类、≥5 个）：每类第一张卡都应是该分类夹具（真实传 category，不是本地假筛）。
        let categories: [(id: Int, word: String)] = [
            (11, "华语歌手"), (13, "欧美歌手"), (12, "组合歌手"),
            (4, "日韩男歌手"), (5, "日韩女歌手"), (6, "日韩组合歌手"),
        ]
        for item in categories {
            tapArtistsChip("discover.artists.category.\(item.id)",
                           rowIdentifier: "discover.artists.categories",
                           label: "分类 \(item.id)")
            let expected = hittableElement("discover.artists.card",
                                           containing: "Demo \(item.word) 001", timeout: 20)
            XCTAssertTrue(expected.exists && expected.isHittable,
                          "切到分类 \(item.id) 后没有可点的 Demo \(item.word) 001（分类映射/真实传参不对）")
            let visibleCards = sortedElements("discover.artists.card").filter { $0.isHittable }
            XCTAssertGreaterThan(visibleCards.count, 0, "分类 \(item.id) 没有可见卡片")
            attachScreen("发现-歌手大全-分类\(item.id)")
        }

        // 点字母 Z（字母条横向滚动后点）→ 卡片标签以 Z 开头（名字以字母开头），且旧分类卡片已清空。
        tapArtistsChip("discover.artists.letter.Z",
                       rowIdentifier: "discover.artists.letters",
                       label: "字母 Z")
        let zCard = hittableElement("discover.artists.card", containing: "Z Demo 歌手 1", timeout: 20)
        XCTAssertTrue(zCard.exists && zCard.isHittable, "点字母 Z 后没有可点的 Z 开头歌手卡片")
        XCTAssertTrue(waitUntil(timeout: 12) {
            !self.hasElement("discover.artists.card", containing: "日韩组合歌手")
        }, "点字母 Z 后仍残留旧分类卡片")
        XCTAssertTrue(waitUntil(timeout: 10) { self.element("discover.list.count").label.contains("3 位") },
                      "字母 Z 下总人数应为 3 位，实际「\(element("discover.list.count").label)」")
        let zCards = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@",
                                  "discover.artists.card", "Z"))
            .allElementsBoundByIndex
            .filter { $0.exists }
            .sorted { ($0.frame.minY, $0.frame.minX) < ($1.frame.minY, $1.frame.minX) }
        XCTAssertEqual(zCards.count, 3, "字母 Z 应返回 3 位夹具歌手（Z Demo 歌手 1..3），实际 \(zCards.count)")
        for card in zCards {
            XCTAssertTrue(card.label.hasPrefix("Z"), "Z 字母下卡片标签应以 Z 开头，实际：\(card.label)")
        }

        // 点第一张 Z 卡 → 歌手页（标题 = 歌手名；进度 + 播放全部可见）。
        let firstZ = hittableElement("discover.artists.card", containing: "Z Demo 歌手 1", timeout: 10)
        XCTAssertTrue(firstZ.exists && firstZ.isHittable, "找不到可点的第一张 Z 歌手卡 Z Demo 歌手 1")
        revealAndTap(firstZ, maxSwipes: 8)
        XCTAssertTrue(element("screen.artist").waitForExistence(timeout: 20), "点 Z 歌手卡片后没进歌手页")
        XCTAssertTrue(waitUntil(timeout: 10) { self.element("screen.artist").label == "Z Demo 歌手 1" },
                      "歌手页标题应为「Z Demo 歌手 1」，实际「\(element("screen.artist").label)」")
        XCTAssertTrue(app.buttons["discover.list.playAll"].waitForExistence(timeout: 10),
                      "歌手页没有播放全部按钮")
        attachScreen("发现-歌手页-Z")
    }

    // MARK: - 10. 歌手页：显示更多 → 70 首 + 全部加载 + 点行整列（S1-12；FR-HOME-011/007）

    func testArtistDetailLoadsMoreAndPlays() {
        launch()
        let viewAll = element("discover.viewAll.artists")
        XCTAssertTrue(viewAll.waitForExistence(timeout: 20), "发现页没有歌手大全查看全部入口")
        revealAndTap(viewAll, maxSwipes: 8)
        XCTAssertTrue(element("screen.artists").waitForExistence(timeout: 15), "歌手大全整页没打开")

        // 点默认分类第一位歌手（Demo 全部歌手 001）→ 歌手页（只认可点卡，避开 Home 隐藏卡）。
        let firstCard = hittableElement("discover.artists.card", containing: "Demo 全部歌手 001", timeout: 20)
        XCTAssertTrue(firstCard.exists && firstCard.isHittable, "歌手大全没有可点的 Demo 全部歌手 001")
        revealAndTap(firstCard, maxSwipes: 8)
        XCTAssertTrue(element("screen.artist").waitForExistence(timeout: 20), "点歌手卡片没进歌手页")
        XCTAssertTrue(waitUntil(timeout: 10) { self.element("screen.artist").label == "Demo 全部歌手 001" },
                      "歌手页标题应为「Demo 全部歌手 001」，实际「\(element("screen.artist").label)」")
        XCTAssertTrue(app.buttons["discover.list.playAll"].waitForExistence(timeout: 10),
                      "歌手页没有播放全部按钮")

        // 第一行 Demo 歌曲 001（初始 50 首）。
        let firstRow = element(identifier: "discover.artist.row", containing: "Demo 歌曲 001 Demo 全部歌手 001")
        XCTAssertTrue(firstRow.waitForExistence(timeout: 20), "歌手页没有第一行 Demo 歌曲 001")

        // 进度/“显示更多”在列表尾部（50 行之后）：滑到底。
        let progress = findInPage("discover.artist.progress", timeout: 25, maxSwipes: 22)
        XCTAssertTrue(progress.exists, "歌手页列表尾部没有进度提示 discover.artist.progress（50 行没加载完？）")
        XCTAssertTrue(reveal(progress, maxSwipes: 6), "歌手页进度提示滚不到可见区域")
        XCTAssertTrue(waitUntil(timeout: 10) { progress.label.contains("50 / 70") },
                      "初始进度应为「已显示 50 / 70」，实际「\(progress.label)」")
        XCTAssertFalse(hasElement("discover.artist.row", containing: "Demo 歌曲 051"),
                       "点“显示更多”之前不应出现 Demo 歌曲 051")

        let more = findInPage("discover.artist.more", timeout: 15, maxSwipes: 10)
        XCTAssertTrue(more.exists, "歌手页没有“显示更多”按钮 discover.artist.more")
        revealAndTap(more, maxSwipes: 8)

        // 显示更多 → 追加 20 首（共 70）：footer 被新行推到下方，继续滑到底看 70/70 + 全部加载文案 + 第 70 首。
        let allLoaded = findInPage("discover.artist.allLoaded", timeout: 20, maxSwipes: 18)
        XCTAssertTrue(allLoaded.exists, "点显示更多后没有出现「已全部加载」文案（discover.artist.allLoaded）")
        if allLoaded.exists {
            XCTAssertTrue(waitUntil(timeout: 8) { allLoaded.label == "已全部加载 · 70 首" },
                          "全部加载文案应为「已全部加载 · 70 首」，实际：\(allLoaded.label)")
        }
        let progress70 = element("discover.artist.progress")
        XCTAssertTrue(progress70.waitForExistence(timeout: 8), "全部加载后没有进度提示")
        XCTAssertTrue(progress70.label.contains("70 / 70"),
                      "全部加载后进度应为「已显示 70 / 70」，实际「\(progress70.label)」")
        XCTAssertTrue(waitUntil(timeout: 6) { !self.element("discover.artist.more").exists },
                      "全部加载后仍显示“显示更多”")
        let lastRow = scrollToHittable("discover.artist.row", containing: "Demo 歌曲 070",
                                       maxSwipes: 8, timeout: 12)
        XCTAssertTrue(lastRow.exists && lastRow.isHittable, "加载更多后没有可点的第 70 首 Demo 歌曲 070")
        attachScreen("发现-歌手页-全部加载")

        // 点第 70 行 → 播放页当前 Demo 歌曲 070；队列 = 可见列 70 首（首行 001、末行 070、当前 index 69、来源“来自歌手”）。
        revealAndTap(lastRow, maxSwipes: 8)
        openPlayerAndAssertTitle("Demo 歌曲 070")
        openQueueFromPlayer()
        assertQueueCount(expected: 70,
                         firstTitle: "Demo 歌曲 001",
                         lastTitle: "Demo 歌曲 070",
                         currentIndex: 69,
                         currentTitle: "Demo 歌曲 070",
                         origin: "来自歌手")
        attachScreen("发现-歌手页-队列70")
    }

    // MARK: - 11. 歌手大全滚动加载到底 + 进歌手页（S1-11；FR-HOME-011）

    func testArtistDirectoryLoadsMoreAndOpensArtist() {
        launch()
        let viewAll = element("discover.viewAll.artists")
        XCTAssertTrue(viewAll.waitForExistence(timeout: 20), "发现页没有歌手大全查看全部入口")
        revealAndTap(viewAll, maxSwipes: 8)
        XCTAssertTrue(element("screen.artists").waitForExistence(timeout: 15), "歌手大全整页没打开")
        let firstCard = hittableElement("discover.artists.card", containing: "Demo 全部歌手 001", timeout: 20)
        XCTAssertTrue(firstCard.exists && firstCard.isHittable,
                      "歌手大全默认分类没有可点的 Demo 全部歌手 001")

        // 滚到底：第 1 页 30 位 → 自动加载第 2 页 15 位（共 45）→ 到底文案“没有更多了” + 最后一位 045。
        let end = element("discover.artists.end")
        var swipes = 0
        while !end.exists && swipes < 28 {
            app.swipeUp()
            settle(0.35)
            swipes += 1
        }
        XCTAssertTrue(end.waitForExistence(timeout: 12),
                      "歌手大全滚到底没有出现 discover.artists.end（共上滑 \(swipes) 次；30/页分页可能没自动加载）")
        if end.exists {
            XCTAssertTrue(end.label.contains("没有更多了"),
                          "歌手大全到底文案应为「没有更多了」，实际：\(end.label)")
        }
        let lastCard = scrollToHittable("discover.artists.card", containing: "Demo 全部歌手 045",
                                        maxSwipes: 8, timeout: 12)
        XCTAssertTrue(lastCard.exists && lastCard.isHittable,
                      "歌手大全到底后没有可点的最后一位 Demo 全部歌手 045（45 位没加载完）")
        XCTAssertFalse(element(identifier: "discover.artists.card", containing: "Demo 全部歌手 046").exists,
                       "歌手大全出现了不存在的 Demo 全部歌手 046")

        // 点最后一位歌手 → 歌手页，标题/进度/播放全部可用。
        revealAndTap(lastCard, maxSwipes: 8)
        XCTAssertTrue(element("screen.artist").waitForExistence(timeout: 20), "点歌手卡片没进歌手页")
        XCTAssertTrue(waitUntil(timeout: 10) { self.element("screen.artist").label == "Demo 全部歌手 045" },
                      "歌手页标题应为「Demo 全部歌手 045」，实际「\(element("screen.artist").label)」")
        XCTAssertTrue(app.buttons["discover.list.playAll"].waitForExistence(timeout: 10),
                      "歌手页没有播放全部按钮")
        attachScreen("发现-歌手大全-到底")
    }

    // MARK: - 12. 最近播放：出现 + 清空后消失（S1-13；FR-HOME-013/FAV-004）

    func testRecentModuleAppearsAfterPlayAndHidesAfterClear() {
        launch()

        // JZ_DEMO 预置队列（晴天）→ RecentPlayRecorder 写入 → 最近播放模块出现（兼容 FavoritesUITests）。
        let entry = element("recent.entry")
        if !entry.waitForExistence(timeout: 20) {
            app.buttons["tab.favorites"].tap()
            settle(0.6)
            app.buttons["tab.discover"].tap()
        }
        XCTAssertTrue(entry.waitForExistence(timeout: 20), "发现页没有 recent.entry（最近播放模块没出现）")
        XCTAssertTrue(element("discover.section.recentPlays").exists,
                      "最近播放非空时应出现 discover.section.recentPlays")
        XCTAssertTrue(hasText(containing: "最近播放"), "发现页没有最近播放模块标题")
        attachScreen("发现-最近播放模块")

        // 点进最近页：有演示歌曲行（晴天）。
        revealAndTap(entry, maxSwipes: 8)
        XCTAssertTrue(element("screen.recent").waitForExistence(timeout: 12)
                      || element("recent.row").waitForExistence(timeout: 12),
                      "最近播放页没打开")
        XCTAssertTrue(element(identifier: "recent.row", containing: "晴天").waitForExistence(timeout: 20),
                      "最近播放页没有演示歌曲行（晴天）")

        // 清空（二次确认）：行消失、空态出现。
        let clear = app.buttons["recent.clear"]
        XCTAssertTrue(clear.waitForExistence(timeout: 8), "最近页没有清空按钮 recent.clear")
        clear.tap()
        confirmClearRecentAlert()
        XCTAssertTrue(waitUntil(timeout: 12) { !self.hasElement("recent.row", containing: "晴天") },
                      "清空后最近页还有演示歌曲行")
        XCTAssertTrue(element("recent.empty").waitForExistence(timeout: 10), "清空后最近页没有空态文案")

        // 返回发现页：最近模块整块消失（无 section、无 recent.entry、无标题/占位）。
        goBack()
        XCTAssertTrue(element("discover.section.recentPlays").waitForNonExistence(timeout: 20),
                      "清空返回后发现页仍有最近播放 section")
        XCTAssertTrue(entry.waitForNonExistence(timeout: 10),
                      "清空返回后发现页仍有 recent.entry")
        XCTAssertTrue(waitUntil(timeout: 10) { !self.hasText(containing: "最近播放") },
                      "清空返回后发现页仍显示“最近播放”标题/占位")
        attachScreen("发现-最近播放已清空")
    }

    // MARK: - 12b. 最近播放：点卡 = 整份最近队列（S1-8/D13；FR-HOME-007/013）

    func testTappingRecentCardQueuesAllRecent() {
        launch()

        // 先播一首酷我热歌（Demo 热歌 005）→ 最近播放至少 = [Demo 热歌 005, 晴天]（JZ_DEMO 预置队列）。
        let rows = waitForHomeRows("discover.kuwoHot.row", expected: 21, timeout: 30)
        XCTAssertEqual(rows.count, 21, "酷我热歌模块应有 21 行，实际 \(rows.count)")
        let fifth = element(identifier: "discover.kuwoHot.row",
                            containing: "第 5 名 Demo 热歌 005 Demo 歌手 5")
        XCTAssertTrue(fifth.waitForExistence(timeout: 8), "找不到官方第 5 名行")
        revealAndTap(fifth, maxSwipes: 12)
        openPlayerAndAssertTitle("Demo 热歌 005")
        closePlayer()

        // 回发现页顶部：最近播放模块第一张卡 = 刚播的 Demo 热歌 005。
        let recentCard = element(identifier: "discover.recent.card", containing: "Demo 热歌 005")
        for _ in 0..<10 where !recentCard.exists {
            app.swipeDown()
            settle(0.4)
        }
        XCTAssertTrue(recentCard.waitForExistence(timeout: 20),
                      "最近播放模块没有刚播的 Demo 热歌 005 卡片")
        XCTAssertTrue(reveal(recentCard, maxSwipes: 8), "最近播放卡片滚不到可见区域")

        // 条数 N 从最近整页读（不硬编码历史条数；清空用例可能跑过，但本次启动会重新记录晴天）。
        let entry = element("recent.entry")
        XCTAssertTrue(entry.waitForExistence(timeout: 15), "最近播放模块没有 recent.entry")
        revealAndTap(entry, maxSwipes: 6)
        let recentCount = element("recent.count")
        XCTAssertTrue(recentCount.waitForExistence(timeout: 12), "最近播放页没有条数 recent.count")
        var expected = 0
        XCTAssertTrue(waitUntil(timeout: 8) {
            expected = self.parseCount(recentCount.label)
            return expected >= 2
        }, "最近播放条数应 ≥2（晴天 + Demo 热歌 005），实际「\(recentCount.label)」")
        XCTAssertTrue(element(identifier: "recent.row", containing: "Demo 热歌 005").waitForExistence(timeout: 12),
                      "最近播放页第一行不是 Demo 热歌 005")
        goBack()
        XCTAssertTrue(element("discover.section.recentPlays").waitForExistence(timeout: 15),
                      "返回发现页后没有最近播放 section")

        // 点第一张最近卡 → 播放页当前 = 该卡；队列 = 整份最近（N 首，不是 8 张卡/单曲），来源“来自最近播放”。
        let firstCard = hittableElement("discover.recent.card", containing: "Demo 热歌 005", timeout: 15)
        XCTAssertTrue(firstCard.exists && firstCard.isHittable, "最近播放第一张卡不可点")
        revealAndTap(firstCard, maxSwipes: 8)
        openPlayerAndAssertTitle("Demo 热歌 005")
        openQueueFromPlayer()
        assertQueueCount(expected: expected,
                         firstTitle: "Demo 热歌 005",
                         lastTitle: "",
                         currentIndex: 0,
                         currentTitle: "Demo 热歌 005",
                         origin: "来自最近播放")
        attachScreen("发现-最近播放-队列\(expected)")
    }

    // MARK: - 13. 酷我热歌整页：官方名次/顺序（S1-6；FR-HOME-006）

    func testChartShowsOfficialRankAndOrder() {
        launch()
        openChartPage()

        // 官方名次 1..100 原序：前两行精确匹配 chartRowLabel；不重排、不删行。
        let row1 = element(identifier: "discover.chart.row",
                           containing: "第 1 名 Demo 热歌 001 Demo 歌手 1")
        XCTAssertTrue(row1.waitForExistence(timeout: 20), "热歌榜第一行不是官方第 1 名 Demo 热歌 001")
        XCTAssertEqual(row1.label, "第 1 名 Demo 热歌 001 Demo 歌手 1",
                       "热歌榜第一行 label 应等于 DiscoverCopy.chartRowLabel")
        let row2 = element(identifier: "discover.chart.row",
                           containing: "第 2 名 Demo 热歌 002 Demo 歌手 2")
        XCTAssertTrue(row2.waitForExistence(timeout: 10), "热歌榜第二行不是官方第 2 名 Demo 热歌 002")
        XCTAssertEqual(row2.label, "第 2 名 Demo 热歌 002 Demo 歌手 2",
                       "热歌榜第二行 label 应等于 DiscoverCopy.chartRowLabel")
        let row3 = element(identifier: "discover.chart.row",
                           containing: "第 3 名 Demo 热歌 003 Demo 歌手 3")
        if row3.waitForExistence(timeout: 5) {
            XCTAssertLessThan(row1.frame.minY, row2.frame.minY, "第 1 名应在第 2 名上方")
            XCTAssertLessThan(row2.frame.minY, row3.frame.minY, "第 2 名应在第 3 名上方")
        }
        let count = element("discover.list.count")
        XCTAssertTrue(count.waitForExistence(timeout: 10), "热歌榜整页没有计数行")
        XCTAssertTrue(waitUntil(timeout: 8) { count.label == "共 100 首" },
                      "热歌榜整页计数应为「共 100 首」，实际「\(count.label)」")
        attachScreen("发现-酷我热歌榜整页")
    }

    // MARK: - 14. 酷我热歌整页：本页搜索保留官方名次（S1-6；FR-HOME-006）

    func testChartSearchKeepsOfficialRank() {
        launch()
        openChartPage()
        XCTAssertTrue(element("discover.chart.row").waitForExistence(timeout: 20), "热歌榜整页没有行")

        // 本页搜索 "005"：即打即筛只剩 1 行，官方 rank 仍显示第 5 名。
        let field = app.textFields["discover.list.search"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "热歌榜整页没有本页搜索框")
        field.tap()
        field.typeText("005")
        let filtered = element(identifier: "discover.chart.row",
                               containing: "第 5 名 Demo 热歌 005 Demo 歌手 5")
        XCTAssertTrue(filtered.waitForExistence(timeout: 12), "搜索 005 后没有官方第 5 名行")
        XCTAssertEqual(filtered.label, "第 5 名 Demo 热歌 005 Demo 歌手 5",
                       "搜索后 rank 不是官方第 5 名：\(filtered.label)")
        XCTAssertTrue(waitUntil(timeout: 8) { self.elements("discover.chart.row").count == 1 },
                      "搜索 005 后应只剩 1 行，实际 \(elements("discover.chart.row").count) 行")
        let count = element("discover.list.count")
        XCTAssertTrue(waitUntil(timeout: 8) { count.label == "共 1 首（筛选后 · 全部 100 首）" },
                      "搜索后计数应为「共 1 首（筛选后 · 全部 100 首）」，实际「\(count.label)」")
        XCTAssertFalse(element("discover.list.noMatch").exists, "搜索 005 不应出现无匹配提示")
        attachScreen("发现-酷我热歌榜-搜索005")
    }

    // MARK: - 15. 歌单详情：本页搜索 + 队列=可见列（S1-10/S1-8；D-22）

    func testPlaylistDetailSearchAndQueue() {
        launch()
        let viewAll = element("discover.viewAll.playlistSquare")
        if !viewAll.exists {
            _ = scrollToHomeElement("discover.viewAll.playlistSquare", maxSwipes: 18)
        }
        XCTAssertTrue(viewAll.exists, "发现页没有歌单广场查看全部入口")
        revealAndTap(viewAll, maxSwipes: 14)
        XCTAssertTrue(element("screen.square").waitForExistence(timeout: 15), "歌单广场整页没打开")

        let firstCard = hittableElement("discover.square.card", containing: "Demo 热门歌单 001", timeout: 20)
        XCTAssertTrue(firstCard.exists && firstCard.isHittable, "歌单广场没有可点的 Demo 热门歌单 001")
        revealAndTap(firstCard, maxSwipes: 8)
        XCTAssertTrue(element("screen.playlist").waitForExistence(timeout: 20), "歌单详情页没打开")
        let count = element("discover.list.count")
        XCTAssertTrue(count.waitForExistence(timeout: 15), "歌单详情没有计数行")
        XCTAssertTrue(waitUntil(timeout: 10) { count.label == "共 100 首" },
                      "歌单详情初始计数应为「共 100 首」，实际「\(count.label)」")

        // 本页搜索 "050" → 仅 1 行（Demo 歌单曲 050），计数“共 1 首（筛选后 · 全部 100 首）”。
        let field = app.textFields["discover.list.search"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "歌单详情没有本页搜索框")
        field.tap()
        field.typeText("050")
        let row = element(identifier: "discover.playlist.row",
                          containing: "Demo 歌单曲 050 Demo 歌手 50")
        XCTAssertTrue(row.waitForExistence(timeout: 12), "搜索 050 后没有 Demo 歌单曲 050")
        XCTAssertTrue(waitUntil(timeout: 8) { count.label == "共 1 首（筛选后 · 全部 100 首）" },
                      "搜索后计数应为「共 1 首（筛选后 · 全部 100 首）」，实际「\(count.label)」")
        XCTAssertTrue(waitUntil(timeout: 8) { self.elements("discover.playlist.row").count == 1 },
                      "搜索 050 后应只剩 1 行，实际 \(elements("discover.playlist.row").count) 行")

        // 点筛选后的唯一行 → 队列 = 当前可见列（1 首），当前 = Demo 歌单曲 050。
        revealAndTap(row, maxSwipes: 6)
        openPlayerAndAssertTitle("Demo 歌单曲 050")
        openQueueFromPlayer()
        assertQueueCount(expected: 1,
                         firstTitle: "Demo 歌单曲 050",
                         lastTitle: "Demo 歌单曲 050",
                         currentIndex: 0,
                         currentTitle: "Demo 歌单曲 050",
                         origin: "来自歌单")
        attachScreen("发现-歌单详情-搜索050-队列1")
    }

    // MARK: - 启动

    private func launch(_ extra: [String: String] = [:]) {
        for (key, value) in extra {
            app.launchEnvironment[key] = value
        }
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "App 没在前台启动")
    }

    // MARK: - 元素 / 文本

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func elements(_ identifier: String) -> [XCUIElement] {
        app.descendants(matching: .any).matching(identifier: identifier)
            .allElementsBoundByIndex.filter { $0.exists }
    }

    private func elements(prefix: String) -> [XCUIElement] {
        app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix))
            .allElementsBoundByIndex.filter { $0.exists }
    }

    private func element(identifier: String, containing text: String) -> XCUIElement {
        let predicate = NSPredicate(format: "identifier == %@ AND label CONTAINS %@", identifier, text)
        return app.descendants(matching: .any).matching(predicate).firstMatch
    }

    private func hasElement(_ identifier: String, containing text: String) -> Bool {
        element(identifier: identifier, containing: text).exists
    }

    /// 页面侧卡片查询：只认可点（当前页可见）的匹配。
    /// Home 与歌单广场/歌手大全整页共用 `discover.square.card` / `discover.artists.card` 标识；
    /// 若推入后根页元素仍在 AX 树里，按 isHittable 过滤可避免命中被盖住的 Home 卡。
    private func hittableElement(_ identifier: String, containing text: String,
                                 timeout: TimeInterval = 15) -> XCUIElement {
        let predicate = NSPredicate(format: "identifier == %@ AND label CONTAINS %@", identifier, text)
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let matches = app.descendants(matching: .any).matching(predicate)
                .allElementsBoundByIndex.filter { $0.exists && $0.isHittable }
            if let first = matches.first { return first }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        let fallback = app.descendants(matching: .any).matching(predicate)
            .allElementsBoundByIndex.first { $0.exists && $0.isHittable }
        return fallback ?? app.descendants(matching: .any).matching(predicate).firstMatch
    }

    private func hasHittableElement(_ identifier: String, containing text: String) -> Bool {
        let predicate = NSPredicate(format: "identifier == %@ AND label CONTAINS %@", identifier, text)
        return app.descendants(matching: .any).matching(predicate)
            .allElementsBoundByIndex.contains { $0.exists && $0.isHittable }
    }

    /// 向下滚到目标可点（网格/列表底部卡片：存在但被页脚挡住/在屏外时继续上滑）。
    private func scrollToHittable(_ identifier: String, containing text: String,
                                  maxSwipes: Int = 8, timeout: TimeInterval = 15) -> XCUIElement {
        let predicate = NSPredicate(format: "identifier == %@ AND label CONTAINS %@", identifier, text)
        let deadline = Date().addingTimeInterval(timeout)
        var swipes = 0
        while Date() < deadline {
            let matches = app.descendants(matching: .any).matching(predicate)
                .allElementsBoundByIndex.filter { $0.exists && $0.isHittable }
            if let first = matches.first { return first }
            if swipes < maxSwipes {
                app.swipeUp()
                swipes += 1
            }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        }
        return app.descendants(matching: .any).matching(predicate).firstMatch
    }

    /// `ignoringRecent`：本地最近播放（D-15 允许离线显示，来自本机播放记录）里的歌名不算「假数据」。
    /// 同一模拟器里前面用例播过的夹具歌会留在最近播放里（如 Demo 新歌 001），且卡片内部还会暴露
    /// 无 identifier 的 StaticText；所以按「全屏命中数 − 最近播放 section 子树命中数」判，而不是看 identifier。
    private func hasText(containing text: String, ignoringRecent: Bool = false) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        let all = app.descendants(matching: .any).matching(predicate)
        let total = all.count
        if !ignoringRecent || total == 0 {
            return total > 0
        }
        let recentSection = element("discover.section.recentPlays")
        guard recentSection.exists else { return true }
        let recentMatches = recentSection.descendants(matching: .any).matching(predicate).count
        return total > recentMatches
    }

    private func waitForText(containing text: String, timeout: TimeInterval = 8) -> Bool {
        waitUntil(timeout: timeout) { self.hasText(containing: text) }
    }

    /// 卡片/行按视觉位置排序（先 minY 再 minX）；优先用 button 元素（NavigationLink/Button），否则退回任意元素。
    private func sortedElements(_ identifier: String) -> [XCUIElement] {
        let buttons = app.buttons.matching(identifier: identifier)
            .allElementsBoundByIndex.filter { $0.exists && $0.frame.width > 0 }
        let all = buttons.isEmpty ? elements(identifier) : buttons
        return all.sorted { lhs, rhs in
            if abs(lhs.frame.minY - rhs.frame.minY) > 1 {
                return lhs.frame.minY < rhs.frame.minY
            }
            return lhs.frame.minX < rhs.frame.minX
        }
    }

    // MARK: - 滚动 / 可见区域

    private var visibleTop: CGFloat { app.frame.minY + 80 }
    private var visibleBottom: CGFloat { app.frame.maxY - 150 }

    private func settle(_ seconds: TimeInterval = 0.4) {
        _ = RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return condition()
    }

    private func attachScreen(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// 发现页模块按 D-09 从上到下：目标不存在时持续上滑直到进入可访问性树（懒加载 section 滚到附近才实例化）。
    @discardableResult
    private func scrollToHomeElement(_ identifier: String, maxSwipes: Int = 16) -> XCUIElement {
        let target = element(identifier)
        if target.exists { return target }
        for _ in 0..<maxSwipes {
            app.swipeUp()
            settle(0.4)
            if target.exists { return target }
        }
        return target
    }

    /// 把目标滚进可见区域（不要求可点；用于断言/取 label）。
    @discardableResult
    private func reveal(_ target: XCUIElement, maxSwipes: Int = 16) -> Bool {
        for _ in 0..<maxSwipes {
            if target.exists {
                let frame = target.frame
                if frame.width > 0, frame.height > 0 {
                    if frame.midY >= visibleTop && frame.midY <= visibleBottom {
                        return true
                    }
                    if frame.midY < visibleTop {
                        app.swipeDown()
                        settle(0.35)
                        continue
                    }
                }
            }
            app.swipeUp()
            settle(0.35)
        }
        return target.exists
    }

    /// 把目标滚进可点区域并点击；不存在时按页面从上到下继续上滑（模块/列表顺序）。
    private func revealAndTap(_ target: XCUIElement, maxSwipes: Int = 16,
                              file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<maxSwipes {
            if target.exists && target.isHittable
                && target.frame.midY >= visibleTop && target.frame.midY <= visibleBottom {
                target.tap()
                settle(0.4)
                return
            }
            if target.exists, target.frame.width > 0, target.frame.midY < visibleTop {
                app.swipeDown()
            } else {
                app.swipeUp()
            }
            settle(0.4)
        }
        if target.exists {
            target.tap()
            settle(0.4)
            return
        }
        XCTFail("找不到可点击元素（\(maxSwipes) 次滚动内未出现）", file: file, line: line)
    }

    /// 在纵向列表/滚动页里找元素（如列表尾部 footer）：不存在就持续上滑直到出现或超时。
    @discardableResult
    private func findInPage(_ identifier: String, timeout: TimeInterval = 25,
                            maxSwipes: Int = 20) -> XCUIElement {
        let target = element(identifier)
        let deadline = Date().addingTimeInterval(timeout)
        var swipes = 0
        while Date() < deadline {
            if target.exists { return target }
            if swipes < maxSwipes {
                app.swipeUp()
                swipes += 1
            }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        }
        return target
    }

    /// 发现页上按 D-09 顺序的 section 容器（只含当前在树里的），按 frame.minY 排序。
    private func frameOrderedSections() -> [String] {
        let present = d09Order.filter { element("discover.section.\($0)").exists }
        return present.sorted { lhs, rhs in
            element("discover.section.\(lhs)").frame.minY < element("discover.section.\(rhs)").frame.minY
        }
    }

    /// 酷我热歌行：等到 `expected` 行都在树里；不足时处理懒加载/重试。
    private func waitForHomeRows(_ identifier: String, expected: Int,
                                 timeout: TimeInterval = 30) -> [XCUIElement] {
        let deadline = Date().addingTimeInterval(timeout)
        var swipes = 0
        while Date() < deadline {
            let rows = sortedElements(identifier)
            if rows.count >= expected { return rows }
            if rows.isEmpty || swipes < 12 {
                app.swipeUp()
                swipes += 1
            }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        }
        return sortedElements(identifier)
    }

    // MARK: - 导航 / 播放页 / 队列

    private func goBack(file: StaticString = #filePath, line: UInt = #line) {
        settle(0.4)
        let back = app.navigationBars.buttons.firstMatch
        if back.waitForExistence(timeout: 8) {
            back.tap()
            settle(0.6)
            return
        }
        // 兜底：最近播放页未设 navigationTitle 时若系统没显示导航栏，用 Tab 往返回发现页根（等价返回）。
        let favorites = app.buttons["tab.favorites"]
        let discover = app.buttons["tab.discover"]
        if favorites.exists && discover.exists {
            favorites.tap()
            settle(0.6)
            discover.tap()
            settle(0.6)
            return
        }
        XCTFail("没有返回按钮", file: file, line: line)
    }

    /// 点行/播放全部/随机不会自动弹播放页（与收藏/详情页一致）：经 MiniPlayer 打开；若已自动弹出也兼容。
    private func openPlayerAndAssertTitle(_ expected: String, timeout: TimeInterval = 20,
                                          file: StaticString = #filePath, line: UInt = #line) {
        let close = app.buttons["player.close"]
        if !close.waitForExistence(timeout: 3) {
            let mini = app.buttons["player.mini"]
            XCTAssertTrue(mini.waitForExistence(timeout: 12), "没有 MiniPlayer，无法打开播放页",
                          file: file, line: line)
            mini.tap()
            if !close.waitForExistence(timeout: 6) {
                mini.tap()
            }
        }
        XCTAssertTrue(close.waitForExistence(timeout: 8), "播放页没打开", file: file, line: line)
        let title = element("player.title")
        XCTAssertTrue(title.waitForExistence(timeout: 8), "播放页没有标题 player.title", file: file, line: line)
        let matched = waitUntil(timeout: timeout) { title.exists && title.label == expected }
        XCTAssertTrue(matched, "播放页当前曲应为「\(expected)」，实际「\(title.label)」",
                      file: file, line: line)
    }

    private func closePlayer() {
        let close = app.buttons["player.close"]
        if close.exists {
            close.tap()
            _ = waitUntil(timeout: 8) { !close.exists }
        }
    }

    private func openQueueFromPlayer(file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons["player.showQueue"]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "播放页没有播放列表按钮 player.showQueue",
                      file: file, line: line)
        button.tap()
        XCTAssertTrue(element("sheet.queue").waitForExistence(timeout: 12), "队列弹层没打开",
                      file: file, line: line)
    }

    private func closeQueueSheet() {
        let close = app.buttons["sheet.queue.close"]
        if close.exists {
            close.tap()
            _ = waitUntil(timeout: 8) { !self.element("sheet.queue").exists }
        }
    }

    /// 队列行数断言：`sheet.queue.row.0..<expected` 都在（滚到底确认末行）、`row.expected` 不存在；
    /// 第 1 行/当前行/末行/来源标签均核对（防单曲队列/漏行/多行）。
    private func assertQueueCount(expected: Int, firstTitle: String, lastTitle: String,
                                  currentIndex: Int, currentTitle: String, origin: String,
                                  file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element("sheet.queue").waitForExistence(timeout: 12), "队列弹层没打开",
                      file: file, line: line)
        XCTAssertTrue(waitForText(containing: origin, timeout: 6),
                      "队列弹层没有来源标签「\(origin)」", file: file, line: line)

        let row0 = element("sheet.queue.row.0")
        XCTAssertTrue(row0.waitForExistence(timeout: 10), "队列没有第 1 行", file: file, line: line)
        XCTAssertTrue(row0.label.contains(firstTitle),
                      "队列第 1 行应为「\(firstTitle)」，实际「\(row0.label)」",
                      file: file, line: line)

        let current = element("sheet.queue.row.\(currentIndex)")
        if currentIndex <= 6 {
            XCTAssertTrue(current.exists, "队列里没有当前行 index \(currentIndex)", file: file, line: line)
            if current.exists {
                XCTAssertTrue(current.label.contains(currentTitle),
                              "队列当前行 index \(currentIndex) 应为「\(currentTitle)」，实际「\(current.label)」",
                              file: file, line: line)
            }
        }

        let lastIndex = expected - 1
        let last = element("sheet.queue.row.\(lastIndex)")
        var swipes = 0
        let maxSwipes = max(18, expected)
        while !last.exists && swipes < maxSwipes {
            app.swipeUp()
            swipes += 1
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        XCTAssertTrue(last.exists,
                      "队列滚到底（\(swipes) 次）也没有第 \(expected) 行（期望共 \(expected) 行）",
                      file: file, line: line)
        if last.exists, !lastTitle.isEmpty {
            XCTAssertTrue(last.label.contains(lastTitle),
                          "队列最后一行应为「\(lastTitle)」，实际「\(last.label)」",
                          file: file, line: line)
        }
        if currentIndex > 6 {
            XCTAssertTrue(current.exists, "队列滚到底也没有当前行 index \(currentIndex)", file: file, line: line)
            if current.exists {
                XCTAssertTrue(current.label.contains(currentTitle),
                              "队列当前行 index \(currentIndex) 应为「\(currentTitle)」，实际「\(current.label)」",
                              file: file, line: line)
            }
        }
        let beyond = element("sheet.queue.row.\(expected)")
        XCTAssertFalse(beyond.exists,
                       "队列出现了第 \(expected + 1) 行，实际多于 \(expected) 行（疑似单曲/多播）",
                       file: file, line: line)
    }

    // MARK: - 发现页专用

    private func openChartPage() {
        let viewAll = element("discover.viewAll.kuwoHot")
        if !viewAll.exists {
            _ = scrollToHomeElement("discover.viewAll.kuwoHot", maxSwipes: 16)
        }
        XCTAssertTrue(viewAll.exists, "发现页没有酷我热歌榜查看全部入口")
        revealAndTap(viewAll, maxSwipes: 12)
        XCTAssertTrue(element("screen.chart").waitForExistence(timeout: 15), "酷我热歌榜整页没打开")
    }

    private func assertNoSkeletonOrFailure(file: StaticString = #filePath, line: UInt = #line) {
        let skeletons = elements(prefix: "discover.skeleton.").map(\.identifier)
        XCTAssertTrue(skeletons.isEmpty, "缓存命中不应出现骨架：\(skeletons)", file: file, line: line)
        let failures = elements(prefix: "discover.failure.").map(\.identifier)
        XCTAssertTrue(failures.isEmpty, "缓存命中不应出现失败行：\(failures)", file: file, line: line)
    }

    private func assertNoLegacyOrUnimplementedModules(file: StaticString = #filePath, line: UInt = #line) {
        for forbidden in ["猜你喜欢", "编辑精选", "Bilibili全站音乐榜", "网易热歌榜", "我的歌单"] {
            XCTAssertFalse(hasText(containing: forbidden),
                           "发现页出现了已下线/本片未实现模块的文案：\(forbidden)", file: file, line: line)
        }
    }

    private func assertNoFixtureFakeRows(file: StaticString = #filePath, line: UInt = #line) {
        for fake in ["Demo 热歌", "Demo 新歌", "Demo 全部歌手", "Demo 华语歌手",
                     "Demo 热门歌单", "Demo 最新歌单", "Demo 歌单曲", "Demo 歌曲"] {
            XCTAssertFalse(hasText(containing: fake, ignoringRecent: true),
                           "离线场景出现了夹具假数据：\(fake)（仅排除本地最近播放）", file: file, line: line)
        }
    }

    /// 点歌手大全里的横向滚动 chip（分类 / 字母）：优先用横向 ScrollView 的 id 左滑到可点；退化用锚点横拖。
    private func tapArtistsChip(_ identifier: String, rowIdentifier: String, label: String,
                                maxSwipes: Int = 12,
                                file: StaticString = #filePath, line: UInt = #line) {
        let target = app.buttons[identifier]
        for _ in 0..<maxSwipes {
            if target.exists && target.isHittable
                && target.frame.midY >= visibleTop && target.frame.midY <= visibleBottom {
                target.tap()
                settle(0.5)
                return
            }
            // 字母条/分类条是横向 ScrollView（F 线给了容器 id）：在其上左滑直到目标 chip 可点。
            let byQuery = app.scrollViews.matching(identifier: rowIdentifier).firstMatch
            let row = byQuery.exists ? byQuery : element(rowIdentifier)
            if row.exists && row.frame.width > 0 && row.isHittable {
                row.swipeLeft()
                settle(0.5)
                continue
            }
            // 退路：容器 id 查不到时，以同组任一可见 chip 的纵坐标为锚点向左拖。
            let prefix = identifier.hasPrefix("discover.artists.category.")
                ? "discover.artists.category." : "discover.artists.letter."
            let anchors = elements(prefix: prefix).filter {
                $0.isHittable && $0.frame.midY >= visibleTop && $0.frame.midY <= visibleBottom
            }
            if let anchor = anchors.first {
                let y = anchor.frame.midY
                let origin = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
                let start = origin.withOffset(CGVector(dx: app.frame.maxX - 28, dy: y))
                let end = origin.withOffset(CGVector(dx: app.frame.minX + 28, dy: y))
                start.press(forDuration: 0.05, thenDragTo: end)
                settle(0.5)
            } else {
                app.swipeDown()
                settle(0.4)
            }
        }
        if target.exists && target.isHittable {
            target.tap()
            settle(0.5)
            return
        }
        XCTFail("找不到可点的歌手大全 chip：\(label)（\(identifier)）", file: file, line: line)
    }

    /// 清空最近播放的系统二次确认（SwiftUI alert：「清空最近播放？」→ 清空 / 取消）。
    private func confirmClearRecentAlert(file: StaticString = #filePath, line: UInt = #line) {
        let alert = app.alerts.firstMatch
        if alert.waitForExistence(timeout: 8) {
            let confirm = alert.buttons["清空"]
            if confirm.waitForExistence(timeout: 4) {
                confirm.tap()
                return
            }
            let fallback = alert.descendants(matching: .button)
                .matching(NSPredicate(format: "label == %@", "清空")).firstMatch
            if fallback.exists {
                fallback.tap()
                return
            }
        }
        // 兜底：非系统 alert 形态下，点页面上除 recent.clear 之外的「清空」按钮。
        let candidates = app.buttons
            .matching(NSPredicate(format: "label == %@ AND identifier != %@", "清空", "recent.clear"))
            .allElementsBoundByIndex
        if let button = candidates.last, button.isHittable {
            button.tap()
            return
        }
        XCTFail("点清空最近播放后没有出现二次确认", file: file, line: line)
    }

    private func pad3(_ number: Int) -> String {
        String(format: "%03d", number)
    }

    /// 从 "N 首" 这类计数文案里取前导数字（最近播放条数等；不硬编码历史条数）。
    private func parseCount(_ label: String) -> Int {
        let digits = label.prefix { $0.isNumber }
        return Int(String(digits)) ?? 0
    }
}

private extension XCUIElement {
    func waitForNonExistence(timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if !exists {
                return true
            }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return !exists
    }
}
