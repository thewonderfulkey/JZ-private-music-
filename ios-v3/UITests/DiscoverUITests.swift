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
/// - **P6：点行 / 播放全部起播成功后自动打开播放页**；随机不自动开（只起播，留在列表看 MiniPlayer）→ 断言 `player.title`；
/// - 队列行数：`sheet.queue.row.N` 从 0 数到 N-1，滚到底确认末行存在、下一行不存在（防单曲/漏行）。
final class DiscoverUITests: XCTestCase {
    private var app: XCUIApplication!

    /// D-09 数据 section 顺序（搜索入口是 UI 固定第一块，不在数据 section 内；我的歌单无 IMP → 恒隐藏、不出现）。
    /// S2：Banner / 网易热歌 / B 站榜已实现；10 模块 = 搜索 + 以下 8 个可见数据 section（我的歌单隐藏）。
    private let d09Order = ["banner", "artists", "recentPlays", "newReleases",
                            "kuwoHot", "neteaseHot", "bilibiliChart", "playlistSquare"]
    /// M8-6 IMP：注入歌单 demo（`JZ_DEMO_PLAYLIST_IMPORT`）时，我的歌单位于最近播放后 / 最新单曲前（D-09）。
    private let d09OrderWithMyPlaylists = ["banner", "artists", "recentPlays", "myPlaylists",
                                           "newReleases", "kuwoHot", "neteaseHot",
                                           "bilibiliChart", "playlistSquare"]

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["JZ_DEMO"] = "1"
        app.launchEnvironment["JZ_SKIP_SPLASH"] = "1"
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

        // S2：Banner 真实卡（首屏，S1 的“未实现不出现”断言已按 10 模块口径反转）。
        XCTAssertTrue(element("discover.banner.card").waitForExistence(timeout: 15),
                      "发现页没有 Banner 卡（S2 已实现，不应再隐藏）")
        assertNoForbiddenModules()

        // 从顶到底滚动：记录各 section 首次出现顺序；同屏时按 frame.minY 断言 D-09 顺序。
        // U25 榜单分页后页面变短（热歌/B 站各约 3 行高）：用小步拖动（约 1/8 屏）避免快速 swipeUp 跨过整个模块。
        var appearance: [String] = []
        for _ in 0..<44 {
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
            smallDrag(up: true)
        }
        XCTAssertEqual(appearance, d09Order,
                       "发现页数据 section 首次出现顺序应为 D-09（Banner → 歌手大全 → 最近播放 → 最新单曲 → 酷我热歌 → 网易热歌 → B 站榜 → 歌单广场），实际：\(appearance)")

        // 滚到底后再确认一次：已实现的 S2 模块出现；「我的歌单」无 IMP 恒隐藏（无标题/无占位/无 section）；
        // 猜你喜欢/编辑精选等已下线模块不出现。
        assertNoForbiddenModules()
        XCTAssertTrue(appearance.contains("bilibiliChart"), "发现页缺少 B 站榜模块（appearance 未含 bilibiliChart）")
        XCTAssertTrue(appearance.contains("neteaseHot"), "发现页缺少网易热歌模块（appearance 未含 neteaseHot）")
        XCTAssertTrue(appearance.contains("banner"), "发现页缺少 Banner 模块（appearance 未含 banner）")
        // 最近播放里可能有前序「我的歌单」demo 用例播放后落库的 `Demo 我的歌单曲 NNN`（标题含「我的歌单」）；
        // 本断言钉的是「无 IMP 时模块不出现」，故排除最近播放区块再做全局文案断言，并直接查 section/卡。
        XCTAssertFalse(hasText(containing: "我的歌单", ignoringRecent: true),
                       "无 IMP 时不应出现「我的歌单」标题/占位（最近播放里的 Demo 我的歌单曲不算）")
        XCTAssertFalse(element("discover.section.myPlaylists").exists, "无 IMP 时不应出现 myPlaylists section")
        XCTAssertFalse(element("discover.myPlaylists.card").exists, "无 IMP 时不应出现 myPlaylists 卡")
        attachScreen("发现-模块顺序")
    }

    // MARK: - 2. 缓存首帧无骨架（S1-5；FR-HOME-005）

    func testCachedFirstFrameHasContentNoSkeleton() {
        launch(["JZ_DISCOVER_CACHED": "1"])

        // 预置今日缓存（S1 5 个 + S2 Banner/网易热歌/B 站 + 网易子行）+ hold loaders：
        // 首帧直接是 content，不该先闪骨架/失败行。
        XCTAssertTrue(element("discover.section.banner").waitForExistence(timeout: 5),
                      "缓存首帧没有 Banner 内容 section（可能先闪了骨架，或缓存没 prime 到首帧）")
        XCTAssertTrue(element("discover.banner.card").waitForExistence(timeout: 5),
                      "缓存首帧没有 Banner 卡")
        XCTAssertTrue(element("discover.section.artists").waitForExistence(timeout: 5),
                      "缓存首帧没有歌手大全内容 section（可能先闪了骨架，或缓存没 prime 到首帧）")
        assertNoSkeletonOrFailure()
        XCTAssertTrue(waitForText(containing: "Demo 全部歌手 001", timeout: 5),
                      "缓存首帧没有夹具歌手 Demo 全部歌手 001")
        // S2 Banner 把最新单曲下移：首屏未进树时滚到该块再断言（仍不得闪骨架/失败）。
        if !element("discover.section.newReleases").exists {
            _ = scrollToHomeElement("discover.section.newReleases", maxSwipes: 6)
        }
        XCTAssertTrue(element("discover.section.newReleases").exists,
                      "缓存首帧没有最新单曲内容 section")
        XCTAssertTrue(waitForText(containing: "Demo 新歌 001", timeout: 5),
                      "缓存首帧没有夹具新歌 Demo 新歌 001")
        assertNoSkeletonOrFailure()
        attachScreen("发现-缓存首帧")

        // 酷我热歌：缓存里也应是内容（loader 被 hold；无缓存的话会一直是骨架）。
        if !element("discover.section.kuwoHot").exists {
            _ = scrollToHomeElement("discover.section.kuwoHot", maxSwipes: 12)
        }
        XCTAssertTrue(element("discover.section.kuwoHot").exists, "缓存场景滚动后没有酷我热歌内容 section")
        XCTAssertTrue(waitForText(containing: "Demo 热歌 001", timeout: 8),
                      "缓存内容里没有 Demo 热歌 001")
        assertNoSkeletonOrFailure()

        // 网易热歌（S2）：缓存内容，无骨架/失败。
        _ = scrollToHomeElement("discover.section.neteaseHot", maxSwipes: 24)
        XCTAssertTrue(element("discover.section.neteaseHot").exists,
                      "缓存场景滚动后没有网易热歌内容 section")
        XCTAssertTrue(waitForText(containing: "Demo 网易热歌 001", timeout: 8),
                      "缓存内容里没有 Demo 网易热歌 001")
        assertNoSkeletonOrFailure()

        // B 站榜（S2）：缓存内容，无骨架/失败。
        _ = scrollToHomeElement("discover.section.bilibiliChart", maxSwipes: 28)
        XCTAssertTrue(element("discover.section.bilibiliChart").exists,
                      "缓存场景滚动后没有 B 站榜内容 section")
        XCTAssertTrue(waitForText(containing: "Demo B站热歌 001", timeout: 8),
                      "缓存内容里没有 Demo B站热歌 001")
        assertNoSkeletonOrFailure()

        // 歌单广场（酷我）+ 网易子行：同样应是内容，无骨架/失败。
        _ = scrollToHomeElement("discover.section.playlistSquare", maxSwipes: 18)
        XCTAssertTrue(element("discover.section.playlistSquare").exists,
                      "缓存场景滚动后没有歌单广场内容 section")
        XCTAssertTrue(waitForText(containing: "Demo 热门歌单 001", timeout: 8),
                      "缓存内容里没有 Demo 热门歌单 001")
        _ = scrollToHomeElement("discover.neteasePlaylist.card", maxSwipes: 10)
        XCTAssertTrue(element("discover.neteasePlaylist.card").waitForExistence(timeout: 8),
                      "缓存场景没有网易歌单子行卡（primeSubRows 未生效？）")
        XCTAssertTrue(waitForText(containing: "Demo 网易歌单 001", timeout: 8),
                      "缓存内容里没有 Demo 网易歌单 001")
        assertNoSkeletonOrFailure()
        attachScreen("发现-缓存滚动到底")
    }

    // MARK: - 3. 离线全失败：失败行 + 重试 + 无假数据（S1-2/S1-3；FR-HOME-002/003）

    func testOfflineShowsFailureRowsAndNoFakeRows() {
        launch(["JZ_DISCOVER_FAIL": "all"])

        // 顶部两块：失败行 + 重试（文案来自 FailureCopy.message(for: .offline)）。
        for id in ["artists", "newReleases"] {
            let failure = element("discover.failure.\(id)")
            if !failure.waitForExistence(timeout: 12) {
                _ = scrollToHomeElement("discover.failure.\(id)", maxSwipes: 6)
            }
            XCTAssertTrue(failure.exists, "离线场景缺少失败行 discover.failure.\(id)")
            XCTAssertTrue(failure.label.contains("网络不可用"),
                          "离线失败行文案应来自 FailureCopy（网络不可用…），实际：\(failure.label)")
            XCTAssertTrue(element("discover.retry.\(id)").exists, "离线场景缺少重试按钮 discover.retry.\(id)")
            XCTAssertFalse(element("discover.section.\(id)").exists, "离线全失败时不应出现内容 section：\(id)")
        }
        assertNoFixtureFakeRows()
        // Banner：无缓存失败 → 整块隐藏（D-15；无标题/占位/失败行）。
        XCTAssertFalse(element("discover.section.banner").exists, "离线全失败时 Banner 应整块隐藏")
        XCTAssertFalse(element("discover.banner.card").exists, "离线全失败时不应出现 Banner 卡")
        XCTAssertFalse(element("discover.banner.page").exists, "离线全失败时不应出现 Banner 页码")
        XCTAssertFalse(element("discover.failure.banner").exists, "Banner 无缓存失败不应露失败行")
        XCTAssertFalse(hasText(containing: "Demo 网易精选", ignoringRecent: true), "离线不应出现 Banner 假标题")
        XCTAssertFalse(hasText(containing: "推荐歌单"), "离线不应出现 Banner 占位文案")

        // 下方内容型模块（含 S2 网易热歌）：滚到失败行（懒加载 section 滚到附近才实例化）。
        for id in ["kuwoHot", "neteaseHot", "playlistSquare"] {
            let failure = element("discover.failure.\(id)")
            if !failure.exists {
                _ = scrollToHomeElement("discover.failure.\(id)", maxSwipes: 14)
            }
            XCTAssertTrue(failure.exists, "离线场景缺少失败行 discover.failure.\(id)")
            if failure.exists {
                XCTAssertTrue(failure.label.contains("网络不可用"),
                              "离线失败行文案应来自 FailureCopy（网络不可用…），实际：\(failure.label)")
            }
            XCTAssertTrue(element("discover.retry.\(id)").exists, "离线场景缺少重试按钮 discover.retry.\(id)")
            XCTAssertFalse(element("discover.section.\(id)").exists, "离线全失败时不应出现内容 section：\(id)")
        }
        // 网易歌单子行（S2，平行兄弟块）：全失败时也出现失败行（标题+真实原因+重试+关闭）。
        let subFailure = element("discover.failure.neteasePlaylists")
        if !subFailure.exists {
            _ = scrollToHomeElement("discover.failure.neteasePlaylists", maxSwipes: 10)
        }
        XCTAssertTrue(subFailure.waitForExistence(timeout: 10), "离线场景缺少网易子行失败行 discover.failure.neteasePlaylists")
        XCTAssertTrue(subFailure.label.contains("网易歌单暂时取不到"),
                      "子行失败行应含「网易歌单暂时取不到」，实际：\(subFailure.label)")
        XCTAssertTrue(element("discover.neteasePlaylist.retry").exists, "子行失败行缺少重试")
        XCTAssertTrue(element("discover.neteasePlaylist.close").exists, "子行失败行缺少关闭")
        XCTAssertFalse(element("discover.neteasePlaylist.card").exists, "子行失败时不应出现卡")
        XCTAssertTrue(hasText(containing: "重试"), "离线失败行没有重试文案")

        // B 站榜：无缓存失败 → 整块隐藏（D-14：无标题/行/查看全部/失败行/骨架）。
        XCTAssertFalse(element("discover.section.bilibiliChart").exists, "离线全失败时 B 站榜应整块隐藏（D-14）")
        XCTAssertFalse(element("discover.bilibili.row").exists, "离线全失败时不应出现 B 站行")
        XCTAssertFalse(element("discover.viewAll.bilibiliChart").exists, "离线全失败时不应出现 B 站查看全部")
        XCTAssertFalse(element("discover.failure.bilibiliChart").exists, "B 站无缓存失败不应露失败行（D-14）")
        XCTAssertFalse(element("discover.skeleton.bilibiliChart").exists, "B 站无缓存失败不应露骨架")
        XCTAssertFalse(hasText(containing: "Bilibili全站音乐榜"), "离线全失败时不应出现 B 站榜标题")
        // r106 根因：离线重启后 env 已干净（旧进程已 terminate），但前序「我的歌单」demo 用例播放过的
        // `Demo 我的歌单曲 NNN` 留在 RecentPlays（本地磁盘）→ 离线页「最近播放」合法显示它，全局文案断言误命中。
        // 因此排除最近播放区块后断言模块标题/占位；再直接断言 section 与卡不存在（模块显隐的精确判据）。
        XCTAssertFalse(hasText(containing: "我的歌单", ignoringRecent: true),
                       "无 IMP 时不应出现「我的歌单」标题/占位（最近播放里的 Demo 我的歌单曲不算）")
        XCTAssertFalse(element("discover.section.myPlaylists").exists, "无 IMP 时不应出现 myPlaylists section")
        XCTAssertFalse(element("discover.myPlaylists.card").exists, "无 IMP 时不应出现 myPlaylists 卡")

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
            _ = scrollToHomeElement("discover.failure.kuwoHot", maxSwipes: 16)
        }
        XCTAssertTrue(failure.exists, "首次取数失败后没有酷我热歌失败行")
        XCTAssertTrue(element("discover.retry.kuwoHot").waitForExistence(timeout: 8),
                      "酷我热歌失败行没有重试按钮")
        XCTAssertFalse(element("discover.section.kuwoHot").exists,
                       "酷我热歌失败时不应出现内容 section")
        XCTAssertFalse(element("discover.kuwoHot.row").exists, "酷我热歌失败时不应出现行")
        // 单块失败不影响其它内容块：下一块网易热歌（S2 新模块）仍应正常出现内容。
        if !element("discover.section.neteaseHot").exists {
            _ = scrollToHomeElement("discover.section.neteaseHot", maxSwipes: 12)
        }
        XCTAssertTrue(element("discover.section.neteaseHot").exists,
                      "单块失败不应影响网易热歌内容")

        // 回到失败行（可能在当前可视区上方），点重试。
        let retry = element("discover.retry.kuwoHot")
        for _ in 0..<12 where !retry.exists {
            app.swipeDown()
            settle(0.35)
        }
        XCTAssertTrue(reveal(retry, maxSwipes: 18), "重试按钮滚不到可见区域")
        attachScreen("发现-单块失败")
        retry.tap()

        // 重试成功：失败行消失、第 1 页 3 行按官方名次出现；翻到第 2 页出现第 4–6 名（含第 5 名）。
        XCTAssertTrue(failure.waitForNonExistence(timeout: 20), "点重试后失败行没消失")
        let firstPage = waitForHomeRows("discover.kuwoHot.row", expected: 3, timeout: 25)
        XCTAssertEqual(firstPage.count, 3, "重试恢复后酷我热歌第 1 页应有 3 行，实际 \(firstPage.count)")
        XCTAssertEqual(firstPage.map(\.label),
                       ["第 1 名 Demo 热歌 001 Demo 歌手 1",
                        "第 2 名 Demo 热歌 002 Demo 歌手 2",
                        "第 3 名 Demo 热歌 003 Demo 歌手 3"],
                       "重试恢复后酷我热歌第 1 页不是官方第 1–3 名，实际：\(firstPage.map(\.label))")
        goToHomePage(1, rowIdentifier: "discover.kuwoHot.row",
                     pagerIdentifier: "discover.kuwoHot.pager",
                     pageAnchors: chartPageAnchors(prefix: "Demo 热歌", total: 21),
                     maxTurns: 6)
        let secondPage = waitForHomeRows("discover.kuwoHot.row", expected: 3, timeout: 20)
        XCTAssertEqual(secondPage.count, 3, "翻到第 2 页后酷我热歌应有 3 行，实际 \(secondPage.count)")
        let fifth = visibleHomeRow("discover.kuwoHot.row",
                                   containing: "第 5 名 Demo 热歌 005 Demo 歌手 5")
        XCTAssertTrue(fifth.exists, "重试恢复后没有官方第 5 名行")
        XCTAssertTrue(element("discover.section.kuwoHot").waitForExistence(timeout: 10),
                      "重试恢复后没有酷我热歌内容 section")
        XCTAssertTrue(waitUntil(timeout: 6) { !self.element("discover.retry.kuwoHot").exists },
                      "重试恢复后仍残留重试按钮")
        attachScreen("发现-重试恢复")
    }

    // MARK: - 5. 点第 5 行：整列 21 首队列（S1-6/S1-8；FR-HOME-006/007）

    func testTappingKuwoRowQueuesWholeColumn() {
        launch()

        // 首页分页：3 行/页 × 7 页 = 21 行；逐页核对官方名次（按 frame.minY 排，不重排/不漏行）。
        let checked = assertHomeChartPages(
            "discover.kuwoHot.row",
            pagerIdentifier: "discover.kuwoHot.pager",
            moduleName: "酷我热歌",
            total: 21,
            timeout: 30,
            expectedLabel: { index in
                "第 \(index + 1) 名 Demo 热歌 \(pad3(index + 1)) Demo 歌手 \(index + 1)"
            })
        XCTAssertEqual(checked, 21, "酷我热歌 7 页合计应核对到 21 行，实际 \(checked)")

        // 点第 5 行（index 4）：先翻回第 2 页（第 4–6 名），点当前可见的第 5 名。
        goToHomePage(1, rowIdentifier: "discover.kuwoHot.row",
                     pagerIdentifier: "discover.kuwoHot.pager",
                     pageAnchors: chartPageAnchors(prefix: "Demo 热歌", total: 21))
        let fifth = visibleHomeRow("discover.kuwoHot.row",
                                   containing: "第 5 名 Demo 热歌 005 Demo 歌手 5")
        XCTAssertTrue(fifth.exists, "找不到官方第 5 名行")
        revealAndTap(fifth, maxSwipes: 16)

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

    // MARK: - P6 对照：随机只起播、不自动开播放页（旧版 shuffle 只 replaceQueue）

    func testShuffleDoesNotAutoOpenPlayer() {
        launch()
        openChartPage()
        let shuffle = app.buttons["discover.list.shuffle"]
        XCTAssertTrue(shuffle.waitForExistence(timeout: 10), "榜单页没有随机按钮")
        shuffle.tap()
        XCTAssertFalse(app.buttons["player.close"].waitForExistence(timeout: 2),
                       "随机不应自动打开播放页（P6：只起播，留在列表看 MiniPlayer）")
        XCTAssertTrue(app.buttons["player.mini"].waitForExistence(timeout: 10),
                      "随机起播后没有 MiniPlayer（没真正起播？）")
    }

    // MARK: - 6. 最新单曲：排序 + 点卡 12 首队列（S1-7/S1-8；FR-HOME-008/007）

    func testLatestSongsShowDateDescendingOrder() {
        launch()
        if !element("discover.new.card").exists {
            _ = scrollToHomeElement("discover.new.card", maxSwipes: 14)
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
        let viewAll = homeElement("discover.viewAll.playlistSquare", maxSwipes: 30)
        XCTAssertTrue(viewAll.waitForExistence(timeout: 10), "发现页没有歌单广场查看全部入口")
        revealAndTap(viewAll, maxSwipes: 20)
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
        let viewAll = homeElement("discover.viewAll.playlistSquare", maxSwipes: 30)
        XCTAssertTrue(viewAll.waitForExistence(timeout: 10), "发现页没有歌单广场查看全部入口")
        revealAndTap(viewAll, maxSwipes: 20)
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
        if !viewAll.waitForExistence(timeout: 20) {
            // S2 Banner 把歌手大全下移：未进首屏时先滚到入口再断言。
            _ = scrollToHomeElement("discover.viewAll.artists", maxSwipes: 8)
        }
        XCTAssertTrue(viewAll.exists, "发现页没有歌手大全查看全部入口")
        revealAndTap(viewAll, maxSwipes: 12)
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
        if !viewAll.waitForExistence(timeout: 20) {
            // S2 Banner 把歌手大全下移：未进首屏时先滚到入口再断言。
            _ = scrollToHomeElement("discover.viewAll.artists", maxSwipes: 8)
        }
        XCTAssertTrue(viewAll.exists, "发现页没有歌手大全查看全部入口")
        revealAndTap(viewAll, maxSwipes: 12)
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
        // M8-6 T1：标准行总高 80、行距 80；歌手页 header 已有总曲数，未筛选不再显示任何「共 N 首…」计数行
        // （夹具会随已载入/总数变化，用前缀断言，旧码的「共 50 首（筛选后 · 全部 70 首）」也会被抓住）。
        let artistCountRows = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "共 "))
        XCTAssertEqual(artistCountRows.count, 0,
                       "歌手页 header 已有总曲数，不应再显示「共 … 首」计数行：\(artistCountRows.allElementsBoundByIndex.map(\.label))")
        XCTAssertEqual(firstRow.frame.height, 80, accuracy: 1,
                       "歌手页标准行总高应为 80（旧版基准），实际 \(firstRow.frame.height)")
        let secondArtistRow = element(identifier: "discover.artist.row",
                                      containing: "Demo 歌曲 002 Demo 全部歌手 001")
        if secondArtistRow.waitForExistence(timeout: 5) {
            XCTAssertEqual(secondArtistRow.frame.minY - firstRow.frame.minY, 80, accuracy: 1,
                           "歌手页行距应为 80，实际 \(secondArtistRow.frame.minY - firstRow.frame.minY)")
        }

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
        if !viewAll.waitForExistence(timeout: 20) {
            // S2 Banner 把歌手大全下移：未进首屏时先滚到入口再断言。
            _ = scrollToHomeElement("discover.viewAll.artists", maxSwipes: 8)
        }
        XCTAssertTrue(viewAll.exists, "发现页没有歌手大全查看全部入口")
        revealAndTap(viewAll, maxSwipes: 12)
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
        if !entry.exists {
            // S2 Banner 把最近播放模块下移：首屏未进树时滚到入口。
            _ = scrollToHomeElement("recent.entry", maxSwipes: 6)
        }
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "发现页没有 recent.entry（最近播放模块没出现）")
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

    // MARK: - 12a. 最近播放：切 Tab 重入后重读（U21 保活补位；旧版切 Tab 重建页面会重跑 `.task`）

    func testRecentPageRefreshesAfterTabReentry() {
        launch()

        // 进最近页（JZ_DEMO 预置队列会让最近里至少有当前演示曲）。
        let entry = element("recent.entry")
        if !entry.waitForExistence(timeout: 20) {
            app.buttons["tab.favorites"].tap()
            settle(0.6)
            app.buttons["tab.discover"].tap()
        }
        if !entry.exists {
            _ = scrollToHomeElement("recent.entry", maxSwipes: 6)
        }
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "发现页没有 recent.entry")
        revealAndTap(entry, maxSwipes: 8)
        XCTAssertTrue(element("screen.recent").waitForExistence(timeout: 12), "最近播放页没打开")
        XCTAssertTrue(waitUntil(timeout: 15) { self.elements("recent.row").count >= 1 },
                      "最近播放页没有行（应有演示曲记录）")

        // 切到设置 → 数据组清空最近播放（保活的最近页还在发现栈里）。
        app.buttons["tab.settings"].tap()
        XCTAssertTrue(element("screen.settings").waitForExistence(timeout: 10), "设置页没打开")
        _ = scrollToHomeElement("settings.data.clearRecent", maxSwipes: 18)
        let clear = element("settings.data.clearRecent")
        XCTAssertTrue(clear.waitForExistence(timeout: 8), "设置页没有清空最近播放")
        revealAndTap(clear, maxSwipes: 8)
        // 设置的清空确认是系统 alert：「清空 N 首最近播放？」→「确认清空」/「取消」（与最近页自绘 alert 的「清空」不同）。
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 8), "设置里清空最近播放没有系统确认弹窗")
        XCTAssertTrue(alert.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "最近播放")).firstMatch.exists,
            "清空确认标题没写「最近播放」")
        let confirm = alert.buttons["确认清空"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 4), "清空确认弹窗缺少「确认清空」")
        confirm.tap()
        XCTAssertTrue(waitUntil(timeout: 8) { !self.app.alerts.firstMatch.exists }, "清空确认弹窗没消失")
        XCTAssertTrue(waitUntil(timeout: 12) { self.element("settings.data.recentCount").label == "0 首" },
                      "设置里清空最近播放后条数没归零：\(element("settings.data.recentCount").label)")

        // 切回发现：应还停在保活的最近页；且重入信号让它重读数据源 → 旧行消失、空态出现。
        app.buttons["tab.discover"].tap()
        XCTAssertTrue(element("screen.recent").waitForExistence(timeout: 12),
                      "切回发现后没有停在最近播放页（保活/重入异常）")
        XCTAssertTrue(waitUntil(timeout: 15) { self.elements("recent.row").isEmpty && self.element("recent.empty").exists },
                      "切 Tab 重入后最近播放页仍是旧数据（U21 重入未重读）")
        XCTAssertTrue(waitUntil(timeout: 10) { self.element("recent.count").label == "0 首" },
                      "切回后最近播放条数没归零：\(element("recent.count").label)")

        // 返回发现页：最近模块整块消失（与清空用例同口径）。
        goBack()
        XCTAssertTrue(element("discover.section.recentPlays").waitForNonExistence(timeout: 20),
                      "清空后返回发现页仍有最近播放 section")
        XCTAssertTrue(entry.waitForNonExistence(timeout: 10), "清空后返回发现页仍有 recent.entry")
    }

    // MARK: - 12b. 最近播放：点卡 = 整份最近队列（S1-8/D13；FR-HOME-007/013）

    func testTappingRecentCardQueuesAllRecent() {
        launch()

        // 先播一首酷我热歌（Demo 热歌 005）→ 最近播放至少 = [Demo 热歌 005, 晴天]（JZ_DEMO 预置队列）。
        // 首页分页：第 1 页只有 3 行（001–003）；翻到第 2 页（004–006）再点第 5 名。
        let firstPage = waitForHomeRows("discover.kuwoHot.row", expected: 3, timeout: 30)
        XCTAssertEqual(firstPage.count, 3, "酷我热歌第 1 页应有 3 行，实际 \(firstPage.count)")
        goToHomePage(1, rowIdentifier: "discover.kuwoHot.row",
                     pagerIdentifier: "discover.kuwoHot.pager",
                     pageAnchors: chartPageAnchors(prefix: "Demo 热歌", total: 21),
                     maxTurns: 6)
        let secondPage = waitForHomeRows("discover.kuwoHot.row", expected: 3, timeout: 20)
        XCTAssertEqual(secondPage.count, 3, "翻到第 2 页后酷我热歌应有 3 行，实际 \(secondPage.count)")
        let fifth = visibleHomeRow("discover.kuwoHot.row",
                                   containing: "第 5 名 Demo 热歌 005 Demo 歌手 5")
        XCTAssertTrue(fifth.exists, "找不到官方第 5 名行")
        revealAndTap(fifth, maxSwipes: 12)
        openPlayerAndAssertTitle("Demo 热歌 005")
        closePlayer()

        // 回发现页顶部：最近播放模块第一张卡 = 刚播的 Demo 热歌 005。
        let recentCard = element(identifier: "discover.recent.card", containing: "Demo 热歌 005")
        for _ in 0..<14 where !recentCard.exists {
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
        // M8-6 T1：标准行总高/行距 80；榜单 header meta 已含「共 100 首」，未筛选不重复计数行。
        XCTAssertEqual(row1.frame.height, 80, accuracy: 1,
                       "热歌榜整页标准行总高应为 80，实际 \(row1.frame.height)")
        XCTAssertEqual(row2.frame.minY - row1.frame.minY, 80, accuracy: 1,
                       "热歌榜整页行距应为 80，实际 \(row2.frame.minY - row1.frame.minY)")
        XCTAssertFalse(app.staticTexts["共 100 首"].exists,
                       "热歌榜 header meta 已有「共 100 首」，未筛选不应重复计数行")
        XCTAssertTrue(waitForText(containing: "共 100 首 · 酷我官方榜 · 每日更新", timeout: 10),
                      "热歌榜整页 meta 应写真实来源与首数")
        attachScreen("发现-酷我热歌榜整页")
    }

    // MARK: - U53：定位当前播放（旧版 SongLocator：不在列 → 底部 Toast 1.8s）

    func testListLocateShowsToastWhenCurrentNotInList() {
        launch()
        openChartPage()
        let locate = app.buttons["discover.list.locate"]
        XCTAssertTrue(locate.waitForExistence(timeout: 10), "榜单页没有定位按钮")
        locate.tap()
        let toast = element("toast")
        XCTAssertTrue(toast.waitForExistence(timeout: 5), "定位不到当前曲时没有 Toast")
        XCTAssertTrue(toast.label.contains("不在这个列表里"),
                      "定位失败 Toast 文案不对：\(toast.label)")
        XCTAssertTrue(waitUntil(timeout: 5) { !self.element("toast").exists },
                      "Toast 应按 1.8s 自动消失")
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
        let viewAll = homeElement("discover.viewAll.playlistSquare", maxSwipes: 30)
        XCTAssertTrue(viewAll.waitForExistence(timeout: 10), "发现页没有歌单广场查看全部入口")
        revealAndTap(viewAll, maxSwipes: 20)
        XCTAssertTrue(element("screen.square").waitForExistence(timeout: 15), "歌单广场整页没打开")

        let firstCard = hittableElement("discover.square.card", containing: "Demo 热门歌单 001", timeout: 20)
        XCTAssertTrue(firstCard.exists && firstCard.isHittable, "歌单广场没有可点的 Demo 热门歌单 001")
        revealAndTap(firstCard, maxSwipes: 8)
        XCTAssertTrue(element("screen.playlist").waitForExistence(timeout: 20), "歌单详情页没打开")
        let count = element("discover.list.count")
        // M8-6 T1：歌单 hero meta 已含「100 首」，未筛选不再重复计数行；本页搜索时才显示筛选后计数。
        // 用文案精确断言（前一级「歌单广场」也有 `discover.list.count`，避免误命中导航栈里的旧页）。
        XCTAssertFalse(app.staticTexts["共 100 首"].exists,
                       "歌单详情 hero meta 已有「100 首」，未筛选不应重复计数行")
        // 已载入 < 总数（100/120）时仍保留诚实说明「已载入 100 首 / 共 120 首」。
        let loaded = element("discover.playlist.loaded")
        XCTAssertTrue(loaded.waitForExistence(timeout: 15), "歌单 100/120 应保留已载入说明")
        XCTAssertEqual(loaded.label, "已载入 100 首 / 共 120 首",
                       "已载入说明应为「已载入 100 首 / 共 120 首」，实际：\(loaded.label)")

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

    // MARK: - 16. Banner：多张 4s 自动轮播 + 单张不轮播（S2-1；FR-HOME-001/002）

    func testBannerAutoAdvancesAndSingleStays() {
        launch()
        XCTAssertTrue(element("discover.section.banner").waitForExistence(timeout: 15),
                      "发现页没有 Banner 区块")
        let page = element("discover.banner.page")
        XCTAssertTrue(page.waitForExistence(timeout: 10), "多张 Banner 应有页码点 discover.banner.page")
        let first = page.label
        let firstNumber = bannerPageNumber(first)
        XCTAssertNotNil(firstNumber, "Banner 页码 label 格式应含「第 N 张，共 M 张」，实际：\(first)")
        XCTAssertTrue(first.contains("共 3 张"), "多张 Banner 页码应声明共 3 张，实际：\(first)")
        XCTAssertTrue(waitUntil(timeout: 14) { page.exists && page.label != first },
                      "Banner 4s 自动轮播未生效（页码一直停在 \(first)）")
        let nextNumber = bannerPageNumber(page.label)
        XCTAssertNotNil(nextNumber, "轮播后页码 label 格式异常：\(page.label)")
        XCTAssertNotEqual(nextNumber, firstNumber, "自动轮播后页码应变化，实际仍为 \(page.label)")
        XCTAssertTrue(page.label.contains("共 3 张"), "轮播后页码应仍声明共 3 张，实际：\(page.label)")
        XCTAssertTrue(element("discover.banner.card").exists, "Banner 卡不存在")
        attachScreen("发现-Banner轮播")

        // 单张：不显示 page dots、不自动轮播（4s 间隔后仍第 1 张，共 1 张）。
        app.terminate()
        settle(0.6)
        launch(["JZ_DISCOVER_BANNER_SINGLE": "1"])
        let card = element("discover.banner.card")
        XCTAssertTrue(card.waitForExistence(timeout: 15), "单张 Banner 未显示")
        XCTAssertFalse(element("discover.banner.page").exists, "单张 Banner 不应显示页码点")
        let label = card.label
        XCTAssertTrue(label.contains("第 1 张，共 1 张"), "单张 Banner 卡 label 应含「第 1 张，共 1 张」，实际：\(label)")
        settle(5.5)
        XCTAssertTrue(element("discover.banner.card").label.contains("第 1 张，共 1 张"),
                      "单张 Banner 不应自动轮播，实际：\(element("discover.banner.card").label)")
    }

    // MARK: - 17. Banner 点卡 → 网易歌单详情（S2-1/S2-3；FR-HOME-001/003/010）

    func testBannerCardOpensNeteasePlaylist() {
        // 单张模式（`JZ_DISCOVER_BANNER_SINGLE=1`）固定验「点 Banner 卡 → 打开对应网易歌单详情」的映射：
        // 三卡时 4s 自动轮播可能在「读 label → 点按」之间切页（run #80 attempt 1：读到第 1 张、点开 002）；
        // 三卡轮播/页码/单张不轮播由 `testBannerAutoAdvancesAndSingleStays` 覆盖，本用例不再依赖 4s 窗口。
        launch(["JZ_DISCOVER_BANNER_SINGLE": "1"])
        XCTAssertTrue(element("discover.banner.card").waitForExistence(timeout: 15), "发现页没有 Banner 卡")
        let visible = app.descendants(matching: .any).matching(identifier: "discover.banner.card")
            .allElementsBoundByIndex.first { $0.exists && $0.isHittable }
            ?? element("discover.banner.card")
        let label = visible.label
        XCTAssertTrue(label.contains("共 1 张"), "单张 Banner 卡 label 应声明共 1 张，实际：\(label)")
        guard let number = bannerFixtureNumber(label) else {
            XCTFail("Banner 卡 label 不含真实标题编号：\(label)")
            return
        }
        XCTAssertEqual(number, "001", "单张 Banner 应为第 1 张（Demo 网易精选 001），实际：\(label)")
        visible.tap()
        settle(0.8)
        XCTAssertTrue(element("screen.neteasePlaylist").waitForExistence(timeout: 20),
                      "点 Banner 卡没进网易歌单详情")
        let expected = "Demo 网易歌单 \(number)"
        XCTAssertTrue(waitUntil(timeout: 10) { self.element("screen.neteasePlaylist").label == expected },
                      "Banner 卡（\(label)）应打开「\(expected)」，实际「\(element("screen.neteasePlaylist").label)」")
        XCTAssertTrue(element("discover.neteasePlaylist.row").waitForExistence(timeout: 15),
                      "Banner 打开的网易歌单没有行")
        attachScreen("发现-Banner-网易歌单详情")
        goBack()
        XCTAssertTrue(element("discover.section.banner").waitForExistence(timeout: 10),
                      "从网易歌单详情返回后 Banner 不见了")
    }

    // MARK: - 18. Banner 无缓存失败整块隐藏（S2-1；FR-HOME-002/003/014；D-15）

    func testBannerHiddenOnFailure() {
        launch(["JZ_DISCOVER_FAIL": "banner"])
        XCTAssertTrue(element("discover.section.artists").waitForExistence(timeout: 20),
                      "Banner 单源失败不应影响其它块")
        settle(1.0)
        XCTAssertFalse(element("discover.section.banner").exists, "Banner 失败时应整块隐藏（无占位）")
        XCTAssertFalse(element("discover.banner.card").exists, "Banner 失败时不应出现卡")
        XCTAssertFalse(element("discover.banner.page").exists, "Banner 失败时不应出现页码")
        XCTAssertFalse(element("discover.failure.banner").exists, "Banner 无缓存失败不应露失败行")
        XCTAssertFalse(hasText(containing: "Demo 网易精选"), "Banner 失败时不应出现假标题")
        XCTAssertFalse(hasText(containing: "推荐歌单"), "Banner 失败时不应出现占位文案")
        XCTAssertTrue(element("discover.banner.page").waitForNonExistence(timeout: 2))
    }

    // MARK: - 19. 网易热歌模块：3 行/页 × 7 页官方序 + 点行整列队列（S2-2；FR-HOME-006/007/003）

    func testNeteaseHotModuleQueuesWholeColumn() {
        launch()
        _ = scrollToHomeElement("discover.viewAll.neteaseHot", maxSwipes: 28)
        let viewAll = element("discover.viewAll.neteaseHot")
        XCTAssertTrue(viewAll.exists, "发现页没有网易热歌查看全部入口")
        XCTAssertTrue(reveal(viewAll, maxSwipes: 10), "网易热歌查看全部滚不到可见区域")
        XCTAssertTrue(waitForText(containing: "网易热歌榜", timeout: 10), "发现页没有网易热歌模块标题")
        XCTAssertTrue(waitForText(containing: "网易官方榜 · 每日更新", timeout: 10),
                      "网易热歌模块 meta 应写真实来源「网易官方榜 · 每日更新」")

        // 首页分页：3 行/页 × 7 页 = 21 行；逐页核对官方名次（不重排/不漏行）。
        let checked = assertHomeChartPages(
            "discover.neteaseHot.row",
            pagerIdentifier: "discover.neteaseHot.pager",
            moduleName: "网易热歌",
            total: 21,
            timeout: 40,
            expectedLabel: { index in
                "第 \(index + 1) 名 Demo 网易热歌 \(pad3(index + 1)) Demo 网易歌手 \(index + 1)"
            })
        XCTAssertEqual(checked, 21, "网易热歌 7 页合计应核对到 21 行，实际 \(checked)")

        // 点第 5 行（index 4）：先翻回第 2 页（第 4–6 名），点当前可见的第 5 名。
        goToHomePage(1, rowIdentifier: "discover.neteaseHot.row",
                     pagerIdentifier: "discover.neteaseHot.pager",
                     pageAnchors: chartPageAnchors(prefix: "Demo 网易热歌", total: 21))
        let fifth = visibleHomeRow("discover.neteaseHot.row",
                                   containing: "第 5 名 Demo 网易热歌 005 Demo 网易歌手 5")
        XCTAssertTrue(fifth.exists, "找不到网易热歌官方第 5 名行")
        revealAndTap(fifth, maxSwipes: 12)
        openPlayerAndAssertTitle("Demo 网易热歌 005")
        openQueueFromPlayer()
        assertQueueCount(expected: 21,
                         firstTitle: "Demo 网易热歌 001",
                         lastTitle: "Demo 网易热歌 021",
                         currentIndex: 4,
                         currentTitle: "Demo 网易热歌 005",
                         origin: "来自榜单")
        attachScreen("发现-网易热歌-队列21")
    }

    // MARK: - 20. 网易热歌整页：100 首官方 rank + 本页搜索 + 心形（S2-2；FR-HOME-006/003/005）

    func testNeteaseHotPageRankSearchAndHeart() {
        launch()
        _ = scrollToHomeElement("discover.viewAll.neteaseHot", maxSwipes: 28)
        let viewAll = element("discover.viewAll.neteaseHot")
        XCTAssertTrue(viewAll.exists, "发现页没有网易热歌查看全部入口")
        revealAndTap(viewAll, maxSwipes: 16)
        XCTAssertTrue(element("screen.neteaseChart").waitForExistence(timeout: 15), "网易热歌整页没打开")
        XCTAssertTrue(waitUntil(timeout: 10) { self.element("screen.neteaseChart").label == "网易热歌榜" },
                      "网易热歌整页标题应为「网易热歌榜」，实际「\(element("screen.neteaseChart").label)」")

        let row1 = element(identifier: "discover.neteaseChart.row",
                           containing: "第 1 名 Demo 网易热歌 001 Demo 网易歌手 1")
        XCTAssertTrue(row1.waitForExistence(timeout: 20), "网易热歌整页第一行不是官方第 1 名")
        XCTAssertEqual(row1.label, "第 1 名 Demo 网易热歌 001 Demo 网易歌手 1")
        let row2 = element(identifier: "discover.neteaseChart.row",
                           containing: "第 2 名 Demo 网易热歌 002 Demo 网易歌手 2")
        XCTAssertTrue(row2.waitForExistence(timeout: 10), "网易热歌整页第二行不是官方第 2 名")
        let row3 = element(identifier: "discover.neteaseChart.row",
                           containing: "第 3 名 Demo 网易热歌 003 Demo 网易歌手 3")
        if row3.waitForExistence(timeout: 5) {
            XCTAssertLessThan(row1.frame.minY, row2.frame.minY, "第 1 名应在第 2 名上方")
            XCTAssertLessThan(row2.frame.minY, row3.frame.minY, "第 2 名应在第 3 名上方")
        }
        // M8-6 T1：标准行总高/行距 80；header meta 已含「共 100 首」，未筛选不重复计数行。
        XCTAssertEqual(row1.frame.height, 80, accuracy: 1,
                       "网易热歌整页标准行总高应为 80，实际 \(row1.frame.height)")
        XCTAssertEqual(row2.frame.minY - row1.frame.minY, 80, accuracy: 1,
                       "网易热歌整页行距应为 80，实际 \(row2.frame.minY - row1.frame.minY)")
        let count = element("discover.list.count")
        XCTAssertFalse(app.staticTexts["共 100 首"].exists,
                       "网易热歌 header meta 已有「共 100 首」，未筛选不应重复计数行")
        XCTAssertTrue(waitForText(containing: "共 100 首 · 网易官方榜 · 每日更新", timeout: 10),
                      "网易热歌整页 meta 应写真实来源与首数")
        ensureFavorite("discover.neteaseChart.row.favorite")

        // 本页搜索 "005"：只剩 1 行，官方 rank 仍第 5 名。
        let field = app.textFields["discover.list.search"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "网易热歌整页没有本页搜索框")
        field.tap()
        field.typeText("005")
        let filtered = element(identifier: "discover.neteaseChart.row",
                               containing: "第 5 名 Demo 网易热歌 005 Demo 网易歌手 5")
        XCTAssertTrue(filtered.waitForExistence(timeout: 12), "搜索 005 后没有官方第 5 名行")
        XCTAssertEqual(filtered.label, "第 5 名 Demo 网易热歌 005 Demo 网易歌手 5",
                       "搜索后 rank 不是官方第 5 名：\(filtered.label)")
        XCTAssertTrue(waitUntil(timeout: 8) { self.elements("discover.neteaseChart.row").count == 1 },
                      "搜索 005 后应只剩 1 行，实际 \(elements("discover.neteaseChart.row").count) 行")
        XCTAssertTrue(waitUntil(timeout: 8) { count.label == "共 1 首（筛选后 · 全部 100 首）" },
                      "搜索后计数应为「共 1 首（筛选后 · 全部 100 首）」，实际「\(count.label)」")
        XCTAssertFalse(element("discover.list.noMatch").exists, "搜索 005 不应出现无匹配提示")
        attachScreen("发现-网易热歌整页-搜索005")
    }

    // MARK: - 21. 网易热歌失败行 + 重试恢复（S2-2；FR-HOME-002/014）

    func testNeteaseHotFailureRowRetries() {
        launch(["JZ_DISCOVER_FAIL_ONCE": "neteaseHot"])
        XCTAssertTrue(element("discover.section.artists").waitForExistence(timeout: 20),
                      "单块失败不应影响歌手大全")
        if !element("discover.section.newReleases").exists {
            _ = scrollToHomeElement("discover.section.newReleases", maxSwipes: 6)
        }
        XCTAssertTrue(element("discover.section.newReleases").exists,
                      "单块失败不应影响最新单曲")
        let failure = element("discover.failure.neteaseHot")
        if !failure.waitForExistence(timeout: 8) {
            _ = scrollToHomeElement("discover.failure.neteaseHot", maxSwipes: 24)
        }
        XCTAssertTrue(failure.exists, "首次取数失败后没有网易热歌失败行")
        XCTAssertTrue(failure.label.contains("网络不可用"),
                      "网易热歌失败行文案应来自 FailureCopy（网络不可用…），实际：\(failure.label)")
        XCTAssertTrue(element("discover.retry.neteaseHot").waitForExistence(timeout: 8),
                      "网易热歌失败行没有重试按钮")
        XCTAssertFalse(element("discover.neteaseHot.row").exists, "网易热歌失败时不应出现行")
        let retry = element("discover.retry.neteaseHot")
        XCTAssertTrue(reveal(retry, maxSwipes: 16), "网易热歌重试按钮滚不到可见区域")
        retry.tap()
        XCTAssertTrue(failure.waitForNonExistence(timeout: 20), "点重试后网易热歌失败行没消失")
        // 首页分页：恢复后第 1 页 3 行；翻到第 2 页才出现第 4–6 名（含第 5 名）。
        let firstPage = waitForHomeRows("discover.neteaseHot.row", expected: 3, timeout: 40)
        XCTAssertEqual(firstPage.count, 3, "重试恢复后网易热歌第 1 页应有 3 行，实际 \(firstPage.count)")
        XCTAssertTrue(element("discover.section.neteaseHot").waitForExistence(timeout: 10),
                      "重试恢复后没有网易热歌内容 section")
        goToHomePage(1, rowIdentifier: "discover.neteaseHot.row",
                     pagerIdentifier: "discover.neteaseHot.pager",
                     pageAnchors: chartPageAnchors(prefix: "Demo 网易热歌", total: 21),
                     maxTurns: 6)
        let secondPage = waitForHomeRows("discover.neteaseHot.row", expected: 3, timeout: 20)
        XCTAssertEqual(secondPage.count, 3, "翻到第 2 页后网易热歌应有 3 行，实际 \(secondPage.count)")
        let fifth = visibleHomeRow("discover.neteaseHot.row",
                                   containing: "第 5 名 Demo 网易热歌 005 Demo 网易歌手 5")
        XCTAssertTrue(fifth.exists, "重试恢复后没有官方第 5 名行")
        attachScreen("发现-网易热歌-重试恢复")
    }

    // MARK: - 22. B 站模块：展示身份=榜单行 + 整列 20 队列 + 非候选（S2-4/S2-6；FR-HOME-009/007）

    func testBilibiliModuleDisplayIdentityAndQueue() {
        launch()
        // B 站模块在分页后首页最底部：用「固定小步滚到底 → 停稳 → 只读 exists」的结构化辅助；
        // 不再在滚动中逐帧读 frame/isHittable（r106/r107/r112 三次同一底部懒加载竞态）。
        scrollToBilibiliBottom()
        let viewAll = element("discover.viewAll.bilibiliChart")
        XCTAssertTrue(viewAll.waitForExistence(timeout: 8), "发现页没有 B 站榜查看全部入口（或滚不到可见区）")
        XCTAssertTrue(waitForText(containing: "Bilibili全站音乐榜", timeout: 10), "发现页没有 B 站榜标题")
        XCTAssertTrue(waitForText(containing: "第234期 · 每周五更新", timeout: 10),
                      "B 站模块副标题应为「第234期 · 每周五更新」（不写死/不造假）")

        // 首页分页：20 首 → 7 页（前 6 页各 3 行、末页 2 行、第三位空）；逐页核对官方 rank/热度。
        let checked = assertHomeChartPages(
            "discover.bilibili.row",
            pagerIdentifier: "discover.bilibili.pager",
            moduleName: "B 站模块",
            total: 20,
            timeout: 45,
            expectedLabel: { index in
                let number = index + 1
                let heat: Int = number == 20 ? 1234 : 2_155_817 - (number - 1) * 100_000
                let heatText = number == 20 ? "1234热" : String(format: "%.1f万热", Double(heat) / 10_000)
                return "第 \(number) 名 Demo B站热歌 \(pad3(number)) Demo B站歌手 \(number) \(heatText)"
            })
        XCTAssertEqual(checked, 20, "B 站模块 7 页合计应核对到 20 行（6×3 + 末页 2），实际 \(checked)")

        // 点第 5 行（index 4）：先翻回第 2 页（第 4–6 名），点当前可见的第 5 名。
        goToHomePage(1, rowIdentifier: "discover.bilibili.row",
                     pagerIdentifier: "discover.bilibili.pager",
                     pageAnchors: chartPageAnchors(prefix: "Demo B站热歌", total: 20))
        let fifth = visibleHomeRow("discover.bilibili.row",
                                   containing: "第 5 名 Demo B站热歌 005 Demo B站歌手 5")
        XCTAssertTrue(fifth.exists, "找不到 B 站官方第 5 名行")
        revealAndTap(fifth, maxSwipes: 12)
        openPlayerAndAssertTitle("Demo B站热歌 005")
        let artist = element("player.artist")
        XCTAssertTrue(waitUntil(timeout: 8) { artist.exists && artist.label == "Demo B站歌手 5" },
                      "播放页歌手应为榜单行歌手「Demo B站歌手 5」（不是解析候选），实际「\(artist.label)」")
        XCTAssertFalse(hasText(containing: "Demo 候选原曲"), "播放页不应出现解析候选歌名（展示身份=榜单行）")
        XCTAssertFalse(hasText(containing: "Demo 候选歌手"), "播放页不应出现解析候选歌手（展示身份=榜单行）")
        openQueueFromPlayer()
        XCTAssertFalse(hasText(containing: "Demo 候选原曲"), "队列不应出现解析候选歌名")
        assertQueueCount(expected: 20,
                         firstTitle: "Demo B站热歌 001",
                         lastTitle: "Demo B站热歌 020",
                         currentIndex: 4,
                         currentTitle: "Demo B站热歌 005",
                         origin: "来自榜单")
        attachScreen("发现-B站热歌-展示身份-队列20")
    }

    // MARK: - 23. B 站无缓存失败整块隐藏（S2-4；FR-HOME-014/D-14）

    func testBilibiliHiddenOnFailure() {
        launch(["JZ_DISCOVER_FAIL": "bilibiliChart"])
        XCTAssertTrue(element("discover.section.artists").waitForExistence(timeout: 20),
                      "B 站单源失败不应影响其它块")
        _ = scrollToHomeElement("discover.viewAll.neteaseHot", maxSwipes: 24)
        XCTAssertTrue(element("discover.viewAll.neteaseHot").exists, "B 站失败不应影响网易热歌")
        XCTAssertFalse(element("discover.section.bilibiliChart").exists, "B 站无缓存失败应整块隐藏（D-14）")
        XCTAssertFalse(element("discover.bilibili.row").exists, "B 站失败时不应出现行")
        XCTAssertFalse(element("discover.viewAll.bilibiliChart").exists, "B 站失败时不应出现查看全部（无入口）")
        XCTAssertFalse(element("discover.failure.bilibiliChart").exists, "B 站无缓存失败不应露失败行（D-14）")
        XCTAssertFalse(element("discover.skeleton.bilibiliChart").exists, "B 站无缓存失败不应露骨架")
        XCTAssertFalse(hasText(containing: "Bilibili全站音乐榜"), "B 站失败时不应出现标题")
        // 滚过原 B 站位置到歌单广场：仍无 B 站块/行，歌单广场正常出现。
        _ = scrollToHomeElement("discover.viewAll.playlistSquare", maxSwipes: 16)
        XCTAssertTrue(element("discover.viewAll.playlistSquare").exists,
                      "B 站失败不应影响歌单广场（未出现歌单广场查看全部）")
        XCTAssertFalse(element("discover.section.bilibiliChart").exists, "继续滚动后仍不应出现 B 站 section")
        XCTAssertFalse(element("discover.bilibili.row").exists, "继续滚动后仍不应出现 B 站行")
        XCTAssertFalse(hasText(containing: "Bilibili全站音乐榜"), "继续滚动后仍不应出现 B 站标题")
        attachScreen("发现-B站失败隐藏")
    }

    // MARK: - 24. 有旧内容刷新失败：旧块保留 + notice（S2-4/S2-3/S2-1；FR-HOME-004；D6）

    func testStaleContentKeepsBlocksWithNotice() {
        launch(["JZ_DISCOVER_STALE": "1"])
        let stale = "刚才没刷新成功，先显示上次的内容"

        // Banner：旧卡 + notice；不露失败行。
        XCTAssertTrue(element("discover.section.banner").waitForExistence(timeout: 15),
                      "stale 应保留旧 Banner 区块")
        XCTAssertTrue(element("discover.banner.card").exists, "stale 应保留旧 Banner 卡")
        let bannerNotice = element("discover.notice.banner")
        XCTAssertTrue(bannerNotice.waitForExistence(timeout: 15), "stale 应显示 Banner 提示行")
        XCTAssertEqual(bannerNotice.label, stale, "Banner stale 提示文案应来自 FailureCopy")
        XCTAssertFalse(element("discover.failure.banner").exists, "stale 不应露 Banner 失败行")

        // 网易热歌：旧内容（分页第 1 页 3 行）+ notice。
        _ = scrollToHomeElement("discover.notice.neteaseHot", maxSwipes: 32)
        XCTAssertTrue(element("discover.section.neteaseHot").exists, "stale 应保留旧网易热歌块")
        XCTAssertTrue(element("discover.neteaseHot.row").exists, "stale 应保留旧网易热歌行")
        XCTAssertTrue(element("discover.notice.neteaseHot").exists, "stale 应显示网易热歌提示行")
        XCTAssertFalse(element("discover.failure.neteaseHot").exists, "stale 不应露网易热歌失败行")

        // B 站：旧块（分页第 1 页 3 行）+ notice；不露失败行。
        _ = scrollToHomeElement("discover.notice.bilibiliChart", maxSwipes: 30)
        XCTAssertTrue(element("discover.section.bilibiliChart").exists, "stale 应保留旧 B 站块")
        XCTAssertTrue(element("discover.bilibili.row").exists, "stale 应保留旧 B 站行")
        let biliNotice = element("discover.notice.bilibiliChart")
        XCTAssertTrue(biliNotice.waitForExistence(timeout: 10), "stale 应显示 B 站提示行")
        XCTAssertEqual(biliNotice.label, stale, "B 站 stale 提示文案应来自 FailureCopy")
        XCTAssertFalse(element("discover.failure.bilibiliChart").exists, "stale 不应露 B 站失败行")

        // 歌单广场 + 网易子行：旧酷我卡 + 旧 8 卡 + 子行 notice；子行不露失败行。
        _ = scrollToHomeElement("discover.neteasePlaylist.notice", maxSwipes: 28)
        XCTAssertTrue(element("discover.section.playlistSquare").exists, "stale 应保留酷我歌单广场")
        XCTAssertTrue(element("discover.square.card").exists, "stale 应保留酷我首歌单卡")
        XCTAssertTrue(element("discover.neteasePlaylist.card").exists, "stale 应保留子行旧卡")
        let subNotice = element("discover.neteasePlaylist.notice")
        XCTAssertTrue(subNotice.waitForExistence(timeout: 10), "stale 应显示子行提示行")
        XCTAssertEqual(subNotice.label, stale, "子行 stale 提示文案应来自 FailureCopy")
        XCTAssertFalse(element("discover.failure.neteasePlaylists").exists, "stale 不应露子行失败行")
        XCTAssertFalse(element("discover.neteasePlaylist.close").exists, "stale 不应出现子行关闭按钮")

        // 本屏附近无失败行/骨架；刷新期间旧内容不闪骨架。
        let failures = elements(prefix: "discover.failure.").map(\.identifier)
        XCTAssertTrue(failures.isEmpty, "stale 场景不应出现失败行：\(failures)")
        let skeletons = elements(prefix: "discover.skeleton.").map(\.identifier)
        XCTAssertTrue(skeletons.isEmpty, "stale 场景不应闪骨架：\(skeletons)")
        attachScreen("发现-stale旧内容与提示")
    }

    // MARK: - 25. B 站解析失败：保留行 + 提示 + 展示身份不变（S2-6；FR-HOME-009）

    func testBilibiliUnresolvedSeedKeepsRowAndMessage() {
        launch(["JZ_DISCOVER_BILI_UNRESOLVED": "1"])
        openBilibiliPage()
        // 整页行 identifier 是 `discover.bili.row`（`discover.bilibili.row` 是首页模块行，别混）。
        let firstRow = element(identifier: "discover.bili.row",
                               containing: "第 1 名 Demo B站热歌 001 Demo B站歌手 1")
        let firstLoaded = waitUntil(timeout: 30) { firstRow.exists }
        XCTAssertTrue(firstLoaded,
                      "B 站整页第一行未加载（失败行=\(element("discover.bili.failure").exists)，"
                      + "页头=\(element("screen.biliChart").exists)，计数=「\(element("discover.bili.count").label)」）")
        let fifth = element(identifier: "discover.bili.row",
                            containing: "第 5 名 Demo B站热歌 005 Demo B站歌手 5")
        // 行高 72 后第 5 行在首屏外（旧 52 时可见）；小步拖动滚进可见区（快速 swipeUp 会甩过第 5 行）。
        XCTAssertTrue(revealBySmallDrag(fifth, maxSteps: 12), "找不到 B 站第 5 行")
        revealAndTap(fifth, maxSwipes: 6)
        openPlayerAndAssertTitle("Demo B站热歌 005")
        let artist = element("player.artist")
        XCTAssertTrue(waitUntil(timeout: 8) { artist.exists && artist.label == "Demo B站歌手 5" },
                      "解析失败后播放页歌手仍应为榜单行，实际「\(artist.label)」")
        let failure = element("player.failure")
        XCTAssertTrue(failure.waitForExistence(timeout: 12), "解析失败后播放页应显示失败原因")
        XCTAssertEqual(failure.label, "没搜到这首歌的原曲，稍后再试",
                       "解析失败文案应来自 FailureCopy（BiliSeedFailure.unresolved）")
        openQueueFromPlayer()
        assertQueueCount(expected: 20,
                         firstTitle: "Demo B站热歌 001",
                         lastTitle: "Demo B站热歌 020",
                         currentIndex: 4,
                         currentTitle: "Demo B站热歌 005",
                         origin: "来自榜单")
        closeQueueSheet()
        closePlayer()
        XCTAssertTrue(element(identifier: "discover.bili.row",
                              containing: "第 5 名 Demo B站热歌 005 Demo B站歌手 5").waitForExistence(timeout: 10),
                      "解析失败后榜单行应保留（不删行）")
        attachScreen("发现-B站-解析失败保留行")
    }

    // MARK: - 26. B 站整页：切榜 + 播放全部/队列 + 心形（S2-5；FR-HOME-006/007/009）

    func testBilibiliPageKindSwitchPlayAllAndHeart() {
        launch()
        openBilibiliPage()
        XCTAssertTrue(waitUntil(timeout: 10) { self.element("screen.biliChart").label == "Bilibili全站音乐榜" },
                      "B 站整页标题应为「Bilibili全站音乐榜」，实际「\(element("screen.biliChart").label)」")
        let pill = element("discover.bili.period.pill")
        XCTAssertTrue(pill.waitForExistence(timeout: 15), "B 站整页没有期数 pill")
        XCTAssertTrue(waitUntil(timeout: 12) { pill.label == "第234期 · 12月4日更新" },
                      "默认热歌榜 pill 应为「第234期 · 12月4日更新」，实际「\(pill.label)」")
        let hot = app.buttons["discover.bili.kind.hot"]
        let creation = app.buttons["discover.bili.kind.creation"]
        XCTAssertTrue(hot.waitForExistence(timeout: 10), "没有热歌榜按钮")
        XCTAssertTrue(creation.waitForExistence(timeout: 10), "没有二创榜按钮")
        XCTAssertTrue(isChosen(hot), "默认应选中热歌榜")
        let count = element("discover.bili.count")
        XCTAssertTrue(waitUntil(timeout: 12) { count.exists && count.label == "共 20 首" },
                      "热歌榜计数应为「共 20 首」，实际「\(count.label)」")
        let row1 = element(identifier: "discover.bili.row",
                           containing: "第 1 名 Demo B站热歌 001 Demo B站歌手 1 215.6万热")
        XCTAssertTrue(row1.waitForExistence(timeout: 20), "热歌榜第一行不是官方第 1 名（含热度）")
        // M8-6 T1：B 站整页保留心形+热度，去平台胶囊；标准行总高 80。
        XCTAssertEqual(row1.frame.height, 80, accuracy: 1,
                       "B 站整页标准行总高应为 80，实际 \(row1.frame.height)")
        XCTAssertFalse(app.staticTexts["B站"].exists, "B 站整页不应再显示「B站」平台胶囊")

        // 心形（幂等置为已收藏）。
        ensureFavorite("discover.bili.row.favorite")

        // 播放全部 → 整列 20 首、当前第 1 首、来源来自榜单。
        let playAll = app.buttons["discover.bili.playAll"]
        XCTAssertTrue(playAll.waitForExistence(timeout: 10), "B 站整页没有播放全部按钮")
        playAll.tap()
        openPlayerAndAssertTitle("Demo B站热歌 001")
        openQueueFromPlayer()
        assertQueueCount(expected: 20,
                         firstTitle: "Demo B站热歌 001",
                         lastTitle: "Demo B站热歌 020",
                         currentIndex: 0,
                         currentTitle: "Demo B站热歌 001",
                         origin: "来自榜单")
        closeQueueSheet()
        closePlayer()

        // 切二创榜：30 行、pill/计数/内容都换；tab 选中态与行同源。
        XCTAssertTrue(creation.waitForExistence(timeout: 10), "切榜前找不到二创榜按钮")
        creation.tap()
        XCTAssertTrue(waitUntil(timeout: 20) { self.isChosen(self.app.buttons["discover.bili.kind.creation"]) },
                      "切二创榜后 tab 未选中")
        let creationRow1 = element(identifier: "discover.bili.row",
                                   containing: "第 1 名 Demo B站二创 001 Demo B站二创歌手 1 645.4万热")
        XCTAssertTrue(creationRow1.waitForExistence(timeout: 20), "切二创榜后没有官方第 1 名行")
        XCTAssertTrue(waitUntil(timeout: 12) { pill.label == "第56期 · 12月8日更新" },
                      "二创榜 pill 应为「第56期 · 12月8日更新」，实际「\(pill.label)」")
        XCTAssertTrue(waitUntil(timeout: 10) { count.label == "共 30 首" },
                      "二创榜计数应为「共 30 首」，实际「\(count.label)」")
        // List 懒加载：滚到底确认第 30 行存在（共 30 行，不落行）。
        let creationLast = scrollToHittable("discover.bili.row", containing: "第 30 名 Demo B站二创 030",
                                            maxSwipes: 24, timeout: 20)
        XCTAssertTrue(creationLast.exists, "二创榜滚到底应有第 30 名（共 30 行）")
        XCTAssertTrue(waitUntil(timeout: 10) {
            !self.element(identifier: "discover.bili.row", containing: "Demo B站热歌 001").exists
        }, "切二创榜后仍残留热歌行")
        attachScreen("发现-B站整页-二创榜")

        // 切回热歌榜（tabs 固定 header，滚动后仍可点）：第一行热歌、pill 234。
        app.buttons["discover.bili.kind.hot"].tap()
        XCTAssertTrue(waitUntil(timeout: 20) { self.isChosen(self.app.buttons["discover.bili.kind.hot"]) },
                      "切回热歌榜后 tab 未选中")
        XCTAssertTrue(element(identifier: "discover.bili.row",
                              containing: "第 1 名 Demo B站热歌 001 Demo B站歌手 1").waitForExistence(timeout: 20),
                      "切回热歌榜后没有热歌行")
        XCTAssertTrue(waitUntil(timeout: 12) { pill.label == "第234期 · 12月4日更新" },
                      "切回热歌榜 pill 应为第234期，实际「\(pill.label)」")
    }

    // MARK: - 27. B 站切榜失败：保留旧榜 + notice + tab 回退（commit-on-success；S2-5/S2-6）

    func testBilibiliKindSwitchFailureKeepsOldContent() {
        launch(["JZ_DISCOVER_FAIL": "biliCreation"])
        openBilibiliPage()
        let hotRow = element(identifier: "discover.bili.row",
                             containing: "第 1 名 Demo B站热歌 001 Demo B站歌手 1")
        XCTAssertTrue(hotRow.waitForExistence(timeout: 20), "热歌榜首行未加载")
        let creation = app.buttons["discover.bili.kind.creation"]
        XCTAssertTrue(creation.waitForExistence(timeout: 10), "没有二创榜按钮")
        creation.tap()
        let notice = element("discover.bili.notice")
        XCTAssertTrue(notice.waitForExistence(timeout: 20), "切二创失败且已有旧内容时应保留旧榜并提示 stale")
        XCTAssertEqual(notice.label, "刚才没刷新成功，先显示上次的内容",
                       "切榜失败提示文案应来自 FailureCopy")
        XCTAssertTrue(isChosen(app.buttons["discover.bili.kind.hot"]), "切榜失败后 tab 应回退/保持热歌榜")
        XCTAssertFalse(isChosen(app.buttons["discover.bili.kind.creation"]), "切榜失败后二创 tab 不应保持选中")
        XCTAssertTrue(element(identifier: "discover.bili.row",
                              containing: "第 1 名 Demo B站热歌 001 Demo B站歌手 1").exists,
                      "切榜失败后旧热歌行应保留")
        XCTAssertFalse(element("discover.bili.failure").exists, "已有旧内容时切榜失败不应显示整页失败态")
        attachScreen("发现-B站-切榜失败保留旧榜")
    }

    // MARK: - 28. B 站整页：本页搜索保留官方 rank（S2-5；FR-HOME-006）

    func testBilibiliPageSearchKeepsOfficialRank() {
        launch()
        openBilibiliPage()
        XCTAssertTrue(element("discover.bili.row").waitForExistence(timeout: 20), "B 站整页没有行")
        let field = app.textFields["discover.bili.search"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "B 站整页没有本页搜索框")
        field.tap()
        field.typeText("005")
        let filtered = element(identifier: "discover.bili.row",
                               containing: "第 5 名 Demo B站热歌 005 Demo B站歌手 5 175.6万热")
        XCTAssertTrue(filtered.waitForExistence(timeout: 12), "搜索 005 后没有官方第 5 名行")
        XCTAssertEqual(filtered.label, "第 5 名 Demo B站热歌 005 Demo B站歌手 5 175.6万热",
                       "搜索后 rank/热度不是官方第 5 名：\(filtered.label)")
        XCTAssertTrue(waitUntil(timeout: 8) { self.elements("discover.bili.row").count == 1 },
                      "搜索 005 后应只剩 1 行，实际 \(elements("discover.bili.row").count) 行")
        let count = element("discover.bili.count")
        XCTAssertTrue(waitUntil(timeout: 8) { count.label == "共 1 首（筛选后 · 全部 20 首）" },
                      "搜索后计数应为「共 1 首（筛选后 · 全部 20 首）」，实际「\(count.label)」")
        XCTAssertFalse(element("discover.bili.noMatch").exists, "搜索 005 不应出现无匹配提示")

        // 点筛选后的唯一行 → 队列 = 当前可见列（1 首），当前 = 第 5 名。
        revealAndTap(filtered, maxSwipes: 6)
        openPlayerAndAssertTitle("Demo B站热歌 005")
        openQueueFromPlayer()
        assertQueueCount(expected: 1,
                         firstTitle: "Demo B站热歌 005",
                         lastTitle: "Demo B站热歌 005",
                         currentIndex: 0,
                         currentTitle: "Demo B站热歌 005",
                         origin: "来自榜单")
        attachScreen("发现-B站整页-搜索005-队列1")
    }

    // MARK: - 29. B 站整页：本页搜索无匹配（`discover.bili.noMatch`；S2-5）

    func testBilibiliPageSearchNoMatch() {
        launch()
        openBilibiliPage()
        XCTAssertTrue(element("discover.bili.row").waitForExistence(timeout: 20), "B 站整页没有行")
        let field = app.textFields["discover.bili.search"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "B 站整页没有本页搜索框")
        field.tap()
        field.typeText("zzzx")
        let noMatch = element("discover.bili.noMatch")
        XCTAssertTrue(noMatch.waitForExistence(timeout: 12), "无匹配时应出现 discover.bili.noMatch")
        XCTAssertEqual(noMatch.label, "没有匹配「zzzx」的歌", "无匹配文案应来自 DiscoverCopy.noMatch")
        let count = element("discover.bili.count")
        XCTAssertTrue(waitUntil(timeout: 8) { count.label == "共 0 首（筛选后 · 全部 20 首）" },
                      "无匹配计数应为「共 0 首（筛选后 · 全部 20 首）」，实际「\(count.label)」")
        XCTAssertTrue(waitUntil(timeout: 8) { self.elements("discover.bili.row").count == 0 },
                      "无匹配时不应有行")
        XCTAssertTrue(element("discover.bili.clearSearch").exists, "无匹配态应有清除搜索按钮")
        attachScreen("发现-B站整页-无匹配")
    }

    // MARK: - 30. B 站往期 sheet：按年分组 + 当前打勾 + 切期（S2-5；BILI 设计）

    func testBilibiliPeriodSheetSwitchesPeriod() {
        launch()
        openBilibiliPage()
        let pill = element("discover.bili.period.pill")
        XCTAssertTrue(pill.waitForExistence(timeout: 15), "B 站整页没有期数 pill")
        XCTAssertTrue(waitUntil(timeout: 12) { pill.label == "第234期 · 12月4日更新" },
                      "默认 pill 应为「第234期 · 12月4日更新」，实际「\(pill.label)」")
        let periodsButton = app.buttons["discover.bili.periods"]
        XCTAssertTrue(periodsButton.waitForExistence(timeout: 10), "B 站整页没有「往期」按钮")
        periodsButton.tap()

        let row234 = element(identifier: "discover.bili.periods.row", containing: "第234期 · 12月4日")
        XCTAssertTrue(row234.waitForExistence(timeout: 10), "往期 sheet 没打开或缺少第234期")
        XCTAssertTrue(waitUntil(timeout: 8) { self.isChosen(row234) }, "当前期（234）应打勾/选中")
        XCTAssertTrue(hasText(containing: "2026 年"), "往期应按年份分组（缺 2026 年）")
        XCTAssertTrue(hasText(containing: "2025 年"), "往期应按年份分组（缺 2025 年）")
        let row233 = element(identifier: "discover.bili.periods.row", containing: "第233期 · 11月27日")
        XCTAssertTrue(row233.waitForExistence(timeout: 8), "往期 sheet 缺少第233期")
        row233.tap()
        settle(0.8)

        // 切期：sheet 关闭、pill 与行同源更新、旧期行消失。
        XCTAssertTrue(waitUntil(timeout: 10) { !self.element("discover.bili.periods.row").exists },
                      "选期后往期 sheet 没关闭")
        XCTAssertTrue(waitUntil(timeout: 20) { pill.label == "第233期 · 11月27日更新" },
                      "切到第233期后 pill 应为「第233期 · 11月27日更新」，实际「\(pill.label)」")
        let row233Chart = element(identifier: "discover.bili.row",
                                  containing: "第 1 名 Demo B站热歌 233-001 Demo B站歌手 233-1")
        XCTAssertTrue(row233Chart.waitForExistence(timeout: 20), "切到第233期后行没换")
        XCTAssertTrue(waitUntil(timeout: 10) {
            !self.element(identifier: "discover.bili.row", containing: "第 1 名 Demo B站热歌 001 ").exists
        }, "切期后仍残留最新期行")
        XCTAssertTrue(waitUntil(timeout: 10) { self.element("discover.bili.count").label == "共 20 首" },
                      "第233期计数应为「共 20 首」")

        // 再开 sheet：233 选中、234 未选中；选 2025 期（第185期）。
        periodsButton.tap()
        let row233b = element(identifier: "discover.bili.periods.row", containing: "第233期 · 11月27日")
        let row234b = element(identifier: "discover.bili.periods.row", containing: "第234期 · 12月4日")
        XCTAssertTrue(row233b.waitForExistence(timeout: 10), "再开往期 sheet 缺少第233期")
        XCTAssertTrue(waitUntil(timeout: 8) { self.isChosen(row233b) && !self.isChosen(row234b) },
                      "再开 sheet 应只有 233 选中")
        let row185 = element(identifier: "discover.bili.periods.row", containing: "第185期 · 12月26日")
        XCTAssertTrue(row185.waitForExistence(timeout: 8), "往期 sheet 缺少 2025 第185期")
        row185.tap()
        settle(0.8)
        XCTAssertTrue(waitUntil(timeout: 20) { pill.label == "第185期 · 12月26日更新" },
                      "切到第185期后 pill 应为「第185期 · 12月26日更新」，实际「\(pill.label)」")
        XCTAssertTrue(element(identifier: "discover.bili.row",
                              containing: "第 1 名 Demo B站热歌 185-001 Demo B站歌手 185-1")
                        .waitForExistence(timeout: 20), "切到第185期后行没换")
        attachScreen("发现-B站整页-往期185")
    }

    // MARK: - 31. B 站整页失败态 + 重试（S2-5；FR-HOME-002/014；D-14 整页失败+重试）

    func testBilibiliPageFailureRetries() {
        // Home 由缓存渲染（有 B 站查看全部）；整页端点首次 chart 失败 → 失败态+重试 → 重试成功。
        launch(["JZ_DISCOVER_CACHED": "1", "JZ_DISCOVER_FAIL_ONCE": "biliChart"])
        openBilibiliPage()
        let failure = element("discover.bili.failure")
        XCTAssertTrue(failure.waitForExistence(timeout: 20), "B 站整页首次失败应显示失败态")
        XCTAssertTrue(failure.label.contains("网络不可用"),
                      "B 站整页失败文案应来自 FailureCopy（网络不可用…），实际：\(failure.label)")
        let retry = app.buttons["discover.bili.retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 8), "B 站整页失败态没有重试按钮")
        XCTAssertFalse(element("discover.bili.row").exists, "失败态不应出现行")
        retry.tap()
        XCTAssertTrue(failure.waitForNonExistence(timeout: 20), "重试后 B 站整页失败态未消失")
        XCTAssertTrue(element(identifier: "discover.bili.row",
                              containing: "第 1 名 Demo B站热歌 001 Demo B站歌手 1 215.6万热")
                        .waitForExistence(timeout: 20), "重试后没有热歌榜第一行")
        XCTAssertTrue(waitUntil(timeout: 12) { self.element("discover.bili.count").label == "共 20 首" },
                      "重试后计数应为「共 20 首」")
        XCTAssertTrue(waitUntil(timeout: 12) { self.element("discover.bili.period.pill").label == "第234期 · 12月4日更新" },
                      "重试后 pill 应恢复第234期")
        attachScreen("发现-B站整页-重试恢复")
    }

    // MARK: - 32. 网易歌单子行 8 卡 + 点卡进详情 + 详情动作（S2-3；FR-HOME-010）

    func testNeteaseSubRowCardsAndDetailActions() {
        launch()
        // 先到歌单广场（酷我）确认其内容仍在，再继续滚到其后的网易子行（平行兄弟块）。
        _ = homeElement("discover.viewAll.playlistSquare", maxSwipes: 36)
        XCTAssertTrue(element("discover.section.playlistSquare").waitForExistence(timeout: 10),
                      "发现页没有歌单广场")
        XCTAssertTrue(element("discover.square.card").waitForExistence(timeout: 10),
                      "网易子行存在时酷我卡片仍应保留")
        _ = homeElement("discover.neteasePlaylist.card", maxSwipes: 14)
        XCTAssertTrue(element("discover.neteasePlaylist.card").waitForExistence(timeout: 8),
                      "歌单广场后没有网易歌单子行卡")
        let cards = elements("discover.neteasePlaylist.card")
        XCTAssertEqual(cards.count, 8, "首页网易歌单子行应显示 8 张卡，实际 \(cards.count)")
        // 子行紧跟歌单广场之后，可能刚到屏外/被 TabBar 挡住：滚到「可点」再断言（run #59 曾因只等不滚而偶发红）。
        let firstCard = scrollToHittable("discover.neteasePlaylist.card",
                                         containing: "Demo 网易歌单 001",
                                         maxSwipes: 10, timeout: 15)
        XCTAssertTrue(firstCard.exists && firstCard.isHittable, "子行没有可点的第一张卡")
        XCTAssertEqual(firstCard.label, "Demo 网易歌单 001 55 首", "子行卡 label 应为「名称 N 首」")
        XCTAssertTrue(hasText(containing: "55 首"), "子行卡应显示首数「55 首」")
        revealAndTap(firstCard, maxSwipes: 8)

        XCTAssertTrue(element("screen.neteasePlaylist").waitForExistence(timeout: 20), "网易歌单详情没打开")
        XCTAssertTrue(waitUntil(timeout: 10) { self.element("screen.neteasePlaylist").label == "Demo 网易歌单 001" },
                      "网易歌单详情名称应为「Demo 网易歌单 001」，实际「\(element("screen.neteasePlaylist").label)」")
        XCTAssertTrue(waitForText(containing: "120 首 · 网易歌单 · Demo 网易用户", timeout: 10),
                      "网易歌单详情 meta 应含「120 首 · 网易歌单 · Demo 网易用户」")
        let loaded = element("discover.neteasePlaylist.loaded")
        XCTAssertTrue(loaded.waitForExistence(timeout: 20), "网易歌单详情没有「已载入 / 共 N 首」说明")
        XCTAssertTrue(waitUntil(timeout: 8) { loaded.label == "已载入 100 首 / 共 120 首" },
                      "网易歌单已载入说明应为「已载入 100 首 / 共 120 首」，实际：\(loaded.label)")
        let playCount = element("discover.neteasePlaylist.playCount")
        XCTAssertTrue(playCount.waitForExistence(timeout: 10), "网易歌单详情没有播放量（>0 才显示）")
        XCTAssertEqual(playCount.label, "5.4万 次播放", "网易歌单播放量格式应为「5.4万 次播放」")
        // M8-6 T1：hero meta/已载入说明已含数量，未筛选不再重复计数行；本页搜索时 count 行才出现。
        let count = element("discover.list.count")
        XCTAssertFalse(app.staticTexts["共 100 首"].exists,
                       "网易歌单详情 hero meta/已载入说明已含数量，未筛选不应重复计数行")
        XCTAssertTrue(element(identifier: "discover.neteasePlaylist.row",
                              containing: "Demo 网易歌单曲 001 Demo 网易歌手 1")
                        .waitForExistence(timeout: 15), "网易歌单详情没有第一行 Demo 网易歌单曲 001")

        // 心形 + 播放全部 → 当前第 1 首、来源来自歌单。
        ensureFavorite("discover.neteasePlaylist.row.favorite")
        let playAll = app.buttons["discover.list.playAll"]
        XCTAssertTrue(playAll.waitForExistence(timeout: 10), "网易歌单详情没有播放全部按钮")
        playAll.tap()
        openPlayerAndAssertTitle("Demo 网易歌单曲 001")
        openQueueFromPlayer()
        XCTAssertTrue(waitForText(containing: "来自歌单", timeout: 6), "网易歌单详情队列来源应为「来自歌单」")
        closeQueueSheet()
        closePlayer()

        // 本页搜索 "050" → 仅 1 行；点行 → 队列=可见列 1 首、来源来自歌单。
        let field = app.textFields["discover.list.search"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "网易歌单详情没有本页搜索框")
        field.tap()
        field.typeText("050")
        let row = element(identifier: "discover.neteasePlaylist.row",
                          containing: "Demo 网易歌单曲 050 Demo 网易歌手 50")
        XCTAssertTrue(row.waitForExistence(timeout: 12), "搜索 050 后没有 Demo 网易歌单曲 050")
        XCTAssertTrue(waitUntil(timeout: 8) { count.label == "共 1 首（筛选后 · 全部 100 首）" },
                      "搜索后计数应为「共 1 首（筛选后 · 全部 100 首）」，实际「\(count.label)」")
        revealAndTap(row, maxSwipes: 6)
        openPlayerAndAssertTitle("Demo 网易歌单曲 050")
        openQueueFromPlayer()
        assertQueueCount(expected: 1,
                         firstTitle: "Demo 网易歌单曲 050",
                         lastTitle: "Demo 网易歌单曲 050",
                         currentIndex: 0,
                         currentTitle: "Demo 网易歌单曲 050",
                         origin: "来自歌单")
        attachScreen("发现-网易歌单-详情动作与搜索")
    }

    // MARK: - 33. 网易子行失败行 + 重试恢复（S2-3；FR-HOME-010/014；A.2 失败重试）

    func testNeteaseSubRowFailureRetries() {
        launch(["JZ_DISCOVER_FAIL_ONCE": "neteasePlaylists"])
        // 酷我广场内容先正常出现（子行失败不应影响酷我卡片），再去其后的子行失败行。
        let squareCard = homeElement("discover.square.card", maxSwipes: 36)
        XCTAssertTrue(squareCard.waitForExistence(timeout: 10), "子行失败不应影响酷我卡片")
        let failure = homeElement("discover.failure.neteasePlaylists", maxSwipes: 14)
        XCTAssertTrue(failure.waitForExistence(timeout: 10), "网易子行首次失败应显示失败行")
        XCTAssertTrue(failure.label.contains("网易歌单暂时取不到"),
                      "子行失败行应含「网易歌单暂时取不到」，实际：\(failure.label)")
        XCTAssertTrue(failure.label.contains("网络不可用"),
                      "子行失败行应拼真实失败原因（网络不可用…），实际：\(failure.label)")
        XCTAssertTrue(element("discover.neteasePlaylist.retry").exists, "子行失败行缺少重试")
        XCTAssertTrue(element("discover.neteasePlaylist.close").exists, "子行失败行缺少关闭")
        XCTAssertFalse(element("discover.neteasePlaylist.card").exists, "子行失败时不应出现卡")

        let retry = app.buttons["discover.neteasePlaylist.retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 8), "找不到子行重试按钮")
        retry.tap()
        XCTAssertTrue(failure.waitForNonExistence(timeout: 20), "点重试后子行失败行没消失")
        XCTAssertTrue(waitUntil(timeout: 20) { self.elements("discover.neteasePlaylist.card").count == 8 },
                      "重试成功后应显示 8 张子行卡，实际 \(elements("discover.neteasePlaylist.card").count)")
        XCTAssertTrue(element(identifier: "discover.neteasePlaylist.card", containing: "Demo 网易歌单 001")
                        .waitForExistence(timeout: 10), "重试成功后缺少第一张子行卡")
        XCTAssertFalse(element("discover.failure.neteasePlaylists").exists, "重试成功后仍残留失败行")
        attachScreen("发现-网易子行-重试恢复")
    }

    // MARK: - 34. 网易子行关闭（仅会话/不影响酷我与广场网易来源）+ 广场网易 30 卡（S2-3；A.2 关闭网易行）

    func testNeteaseSubRowCloseKeepsSquareNeteaseSource() {
        launch(["JZ_DISCOVER_FAIL_ONCE": "neteasePlaylists"])
        let squareCard = homeElement("discover.square.card", maxSwipes: 36)
        XCTAssertTrue(squareCard.waitForExistence(timeout: 10), "子行失败不应影响酷我卡片")
        let failure = homeElement("discover.failure.neteasePlaylists", maxSwipes: 14)
        XCTAssertTrue(failure.waitForExistence(timeout: 10), "网易子行首次失败应显示失败行")
        let close = app.buttons["discover.neteasePlaylist.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 8), "子行失败行缺少关闭按钮")
        close.tap()
        XCTAssertTrue(failure.waitForNonExistence(timeout: 10), "点关闭后子行失败行没消失")
        XCTAssertFalse(element("discover.neteasePlaylist.card").exists, "关闭后本次会话不应再出现子行卡")

        // 进歌单广场：切网易来源（子行已消费首次失败 → 广场网易第 2 次取数成功 → 30 卡）。
        let viewAll = element("discover.viewAll.playlistSquare")
        for _ in 0..<10 where !(viewAll.exists && element("discover.square.card").exists) {
            app.swipeDown()
            settle(0.35)
        }
        XCTAssertTrue(viewAll.exists, "发现页没有歌单广场查看全部入口")
        XCTAssertTrue(element("discover.square.card").exists, "关闭子行不应影响酷我卡片")
        revealAndTap(viewAll, maxSwipes: 18)
        XCTAssertTrue(element("screen.square").waitForExistence(timeout: 15), "歌单广场整页没打开")
        let neteaseChip = app.buttons["discover.square.source.netease"]
        XCTAssertTrue(neteaseChip.waitForExistence(timeout: 10), "歌单广场没有网易来源 chip")
        neteaseChip.tap()
        let firstCard = hittableElement("discover.square.netease.card", containing: "Demo 网易歌单 001", timeout: 20)
        XCTAssertTrue(firstCard.exists && firstCard.isHittable,
                      "关闭子行后广场网易来源不可用（应独立于子行、30 卡）")
        XCTAssertEqual(firstCard.label, "Demo 网易歌单 001 55 首", "网易广场卡 label 应为「名称 N 首」")
        XCTAssertFalse(element("discover.square.sort.hot").exists, "网易来源应隐藏热门排序 chip")
        XCTAssertFalse(element("discover.square.sort.new").exists, "网易来源应隐藏最新排序 chip")
        XCTAssertFalse(element("discover.square.end").exists, "网易来源不应显示酷我式「没有更多了」")
        XCTAssertTrue(waitUntil(timeout: 10) { self.element("discover.list.count").label == "30 张 · 网易歌单" },
                      "网易来源 meta 应为「30 张 · 网易歌单」，实际「\(element("discover.list.count").label)」")
        attachScreen("发现-广场网易来源")

        // 点第一张卡 → 网易歌单详情；返回后滚到底：诚实汇总「已显示 30 张 · 网易歌单」+ 最后一张 030。
        revealAndTap(firstCard, maxSwipes: 8)
        XCTAssertTrue(element("screen.neteasePlaylist").waitForExistence(timeout: 20), "点网易广场卡没进详情")
        XCTAssertTrue(waitUntil(timeout: 10) { self.element("screen.neteasePlaylist").label == "Demo 网易歌单 001" },
                      "网易广场卡应打开 Demo 网易歌单 001")
        goBack()
        XCTAssertTrue(element("screen.square").waitForExistence(timeout: 10), "返回后没回到歌单广场")
        let end = element("discover.square.netease.end")
        var swipes = 0
        while !end.exists && swipes < 28 {
            app.swipeUp()
            settle(0.35)
            swipes += 1
        }
        XCTAssertTrue(end.waitForExistence(timeout: 12), "网易来源滚到底没有诚实汇总 discover.square.netease.end")
        if end.exists {
            XCTAssertTrue(end.label == "已显示 30 张 · 网易歌单",
                          "网易来源底部应为「已显示 30 张 · 网易歌单」，实际：\(end.label)")
        }
        let lastCard = scrollToHittable("discover.square.netease.card", containing: "Demo 网易歌单 030",
                                        maxSwipes: 8, timeout: 12)
        XCTAssertTrue(lastCard.exists && lastCard.isHittable, "网易来源到底没有最后一张 Demo 网易歌单 030")
        XCTAssertTrue(hasText(containing: "没有更多了") == false, "网易来源不应出现「没有更多了」")
        attachScreen("发现-广场网易到底")
    }

    // MARK: - 35. 歌单广场来源切换（酷我↔网易；状态保持/隐藏排序；S2-3；FR-HOME-010）

    func testSquareSourceSwitchKuwoNetease() {
        launch()
        let viewAll = homeElement("discover.viewAll.playlistSquare", maxSwipes: 30)
        XCTAssertTrue(viewAll.waitForExistence(timeout: 10), "发现页没有歌单广场查看全部入口")
        revealAndTap(viewAll, maxSwipes: 20)
        XCTAssertTrue(element("screen.square").waitForExistence(timeout: 15), "歌单广场整页没打开")

        // 默认酷我：来源 chip 选中 + 排序 chips + 酷我卡。
        let kuwoChip = app.buttons["discover.square.source.kuwo"]
        let neteaseChip = app.buttons["discover.square.source.netease"]
        XCTAssertTrue(kuwoChip.waitForExistence(timeout: 10), "没有酷我来源 chip")
        XCTAssertTrue(neteaseChip.waitForExistence(timeout: 10), "没有网易来源 chip")
        XCTAssertTrue(isChosen(kuwoChip), "默认应选中酷我来源")
        XCTAssertTrue(app.buttons["discover.square.sort.hot"].waitForExistence(timeout: 8), "酷我来源应显示热门排序 chip")
        XCTAssertTrue(app.buttons["discover.square.sort.new"].waitForExistence(timeout: 8), "酷我来源应显示最新排序 chip")
        XCTAssertTrue(element("discover.square.card").waitForExistence(timeout: 20), "酷我来源没有卡片")

        // 切网易：排序 chips 不渲染；30 卡；meta。
        neteaseChip.tap()
        let firstNetease = hittableElement("discover.square.netease.card", containing: "Demo 网易歌单 001", timeout: 20)
        XCTAssertTrue(firstNetease.exists && firstNetease.isHittable, "切网易来源后没有可点的 Demo 网易歌单 001")
        XCTAssertFalse(element("discover.square.sort.hot").exists, "网易来源应隐藏热门排序 chip")
        XCTAssertFalse(element("discover.square.sort.new").exists, "网易来源应隐藏最新排序 chip")
        XCTAssertTrue(waitUntil(timeout: 10) { self.element("discover.list.count").label == "30 张 · 网易歌单" },
                      "网易来源 meta 应为「30 张 · 网易歌单」")
        XCTAssertTrue(waitUntil(timeout: 10) { self.elements("discover.square.netease.card").count > 0 },
                      "网易来源没有卡")

        // 切回酷我：排序 chips 回来、酷我卡仍在（状态保持）。
        kuwoChip.tap()
        XCTAssertTrue(waitUntil(timeout: 12) { self.element("discover.square.sort.hot").exists },
                      "切回酷我后排序 chips 没恢复")
        XCTAssertTrue(element("discover.square.sort.new").exists, "切回酷我后最新排序 chip 没恢复")
        XCTAssertTrue(hittableElement("discover.square.card", containing: "Demo 热门歌单 001", timeout: 15).exists,
                      "切回酷我后酷我卡丢失（状态未保持）")
        XCTAssertFalse(element("discover.square.netease.card").exists, "切回酷我后不应残留网易卡")

        // 再切网易：仍直接有卡（状态保持、不重新变骨架/丢数据）。
        neteaseChip.tap()
        XCTAssertTrue(hittableElement("discover.square.netease.card", containing: "Demo 网易歌单 001", timeout: 15).exists,
                      "再次切网易后卡片丢失")
        XCTAssertFalse(element("discover.square.sort.hot").exists, "再次切网易后排序 chips 仍应隐藏")
        attachScreen("发现-广场来源切换")
    }

    // MARK: - 36. 深色外观下 S2 模块可读/可点（S2-9；NFR-UI）

    func testDarkAppearanceDiscoverS2Readable() {
        launch()
        app.buttons["tab.settings"].tap()
        XCTAssertTrue(element("screen.settings").waitForExistence(timeout: 10), "设置页没打开")
        setAppearance(label: "深色", option: "settings.appearance.dark")
        app.buttons["tab.discover"].tap()
        XCTAssertTrue(element("screen.discover").waitForExistence(timeout: 10), "深色下发现页没打开")

        var bannerOK = false
        var neteaseOK = false
        var biliOK = false
        var subRowOK = false
        bannerOK = element("discover.banner.card").waitForExistence(timeout: 12)
        if !element("discover.neteaseHot.row").exists {
            _ = scrollToHomeElement("discover.neteaseHot.row", maxSwipes: 28)
        }
        neteaseOK = element("discover.neteaseHot.row").exists
        if !element("discover.bilibili.row").exists {
            _ = scrollToHomeElement("discover.bilibili.row", maxSwipes: 28)
        }
        biliOK = element("discover.bilibili.row").exists
        if !element("discover.neteasePlaylist.card").exists {
            _ = scrollToHomeElement("discover.neteasePlaylist.card", maxSwipes: 28)
        }
        subRowOK = element("discover.neteasePlaylist.card").exists
        attachScreen("发现-深色-S2模块")

        // 先复位外观（避免中途断言失败把深色留给后续用例），再断言。
        app.buttons["tab.settings"].tap()
        XCTAssertTrue(element("screen.settings").waitForExistence(timeout: 10), "设置页没打开（复位）")
        setAppearance(label: "跟随系统", option: "settings.appearance.system")
        XCTAssertTrue(bannerOK, "深色下 Banner 卡不可见")
        XCTAssertTrue(neteaseOK, "深色下网易热歌行不可见")
        XCTAssertTrue(biliOK, "深色下 B 站行不可见")
        XCTAssertTrue(subRowOK, "深色下网易歌单子行卡不可见")
    }

    // MARK: - 51. 我的歌单模块（M8-6 IMP）：demo 注入出现 + D-09 位置 + 300×100 卡（FR-HOME-012）

    /// 无导入时模块隐藏由 `testModulesAppearInD09Order` / `testOfflineShowsFailureRowsAndNoFakeRows` 钉住；
    /// 本用例注入 1 个歌单（`JZ_DEMO_PLAYLIST_IMPORT=1`，App 层 `DemoPlaylistImport` 假服务）验证：
    /// 标题「我的歌单」+「1 个」+ 查看全部 + 卡片（300×100，朗读含歌名/首数/平台全名），且位置在
    /// 最近播放后 / 最新单曲前（D-09）。
    func testMyPlaylistsModuleAppearsInD09OrderWithDemoImport() {
        launch(["JZ_DEMO_PLAYLIST_IMPORT": "1"])

        // 最近播放（demo 预置队列落库）先出现；我的歌单（本地 section）由 demo 假服务预置 1 个。
        let recentEntry = element("recent.entry")
        if !recentEntry.waitForExistence(timeout: 20) {
            app.buttons["tab.favorites"].tap()
            settle(0.6)
            app.buttons["tab.discover"].tap()
        }
        XCTAssertTrue(recentEntry.waitForExistence(timeout: 20), "发现页没有 recent.entry（最近播放模块没出现）")
        // 卡片：旧版 300×100 宽卡；朗读标签含歌名/首数/平台全名（与旧版 MyPlaylistCard 对齐）。
        let card = revealMyPlaylistsCard(containing: "Demo 我的歌单 001")
        XCTAssertTrue(element("discover.section.myPlaylists").waitForExistence(timeout: 12),
                      "注入歌单 demo 后应出现 discover.section.myPlaylists")
        XCTAssertTrue(element("discover.viewAll.myPlaylists").waitForExistence(timeout: 10),
                      "我的歌单模块没有查看全部入口 discover.viewAll.myPlaylists")
        XCTAssertTrue(waitUntil(timeout: 8) {
            self.app.staticTexts.matching(NSPredicate(format: "label == %@", "我的歌单")).firstMatch.exists
        }, "发现页没有「我的歌单」模块标题")
        XCTAssertTrue(app.staticTexts["1 个"].waitForExistence(timeout: 8), "我的歌单模块没有「1 个」数量")
        XCTAssertTrue(card.label.contains("Demo 我的歌单 001"), "卡片朗读缺歌名：\(card.label)")
        XCTAssertTrue(card.label.contains("3 首"), "卡片朗读应含首数：\(card.label)")
        XCTAssertTrue(card.label.contains("QQ音乐"), "卡片朗读应含平台全名：\(card.label)")
        XCTAssertEqual(card.frame.width, 300, accuracy: 2, "我的歌单卡片宽应为 300，实际 \(card.frame.width)")
        XCTAssertEqual(card.frame.height, 100, accuracy: 2, "我的歌单卡片高应为 100，实际 \(card.frame.height)")
        attachScreen("发现-我的歌单模块")

        // D-09 位置：最近播放 < 我的歌单 < 最新单曲（同屏 frame.minY 顺序；顺序唯一源是 DiscoverPolicies）。
        var byFrame = frameOrderedSections(expected: d09OrderWithMyPlaylists)
        var steps = 0
        while !(byFrame.contains("recentPlays") && byFrame.contains("myPlaylists")
                && byFrame.contains("newReleases")), steps < 16 {
            if !byFrame.contains("recentPlays") {
                smallDrag(up: false)
            } else {
                smallDrag(up: true)
            }
            byFrame = frameOrderedSections(expected: d09OrderWithMyPlaylists)
            steps += 1
        }
        XCTAssertTrue(byFrame.contains("recentPlays") && byFrame.contains("myPlaylists")
                      && byFrame.contains("newReleases"),
                      "滚到我的歌单附近仍看不到最近播放/我的歌单/最新单曲同屏：\(byFrame)")
        let expectedVisible = d09OrderWithMyPlaylists.filter { byFrame.contains($0) }
        XCTAssertEqual(byFrame, expectedVisible,
                       "同屏 section 的 frame.minY 顺序应为 D-09（最近播放 → 我的歌单 → 最新单曲）：\(byFrame)")
        attachScreen("发现-我的歌单-D09位置")
    }

    // MARK: - 52. 我的歌单详情：hero/名次/播放全部/点行整列/搜索重排/定位/心形/删除后模块消失

    func testMyPlaylistsDetailPlaySearchLocateHeartAndDelete() {
        launch(["JZ_DEMO_PLAYLIST_IMPORT": "1"])

        // 点模块卡片 → 详情（卡片点击可达）。
        let card = revealMyPlaylistsCard(containing: "Demo 我的歌单 001")
        revealAndTap(card, maxSwipes: 8)
        XCTAssertTrue(element("screen.myPlaylistDetail").waitForExistence(timeout: 20),
                      "点卡片后没进我的歌单详情")
        XCTAssertTrue(waitUntil(timeout: 12) { self.element("screen.myPlaylistDetail").label == "Demo 我的歌单 001" },
                      "详情歌名应为「Demo 我的歌单 001」，实际：\(element("screen.myPlaylistDetail").label)")
        XCTAssertTrue(waitUntil(timeout: 10) {
            self.element("myPlaylistDetail.meta").label == "3 首 · QQ音乐 · Demo 用户"
        }, "详情 meta 应为「3 首 · QQ音乐 · Demo 用户」，实际：\(element("myPlaylistDetail.meta").label)")
        XCTAssertFalse(element("myPlaylistDetail.count").exists,
                       "未筛选时详情不应重复显示计数行（hero meta 已有「3 首」）")

        // 行 = 旧版 rank 01/02/03（可见列 index+1）+ 标题/副行 + 平台短胶囊 + 时长 + 心形（SongRow 标准行）。
        XCTAssertTrue(waitUntil(timeout: 12) { self.elements("myPlaylistDetail.row").count == 3 },
                      "详情应有 3 行，实际 \(elements("myPlaylistDetail.row").count)")
        let rows = elements("myPlaylistDetail.row").sorted { $0.frame.minY < $1.frame.minY }
        XCTAssertEqual(rows.map(\.label),
                       ["第 1 名 Demo 我的歌单曲 001 Demo 歌手 1",
                        "第 2 名 Demo 我的歌单曲 002 Demo 歌手 2",
                        "第 3 名 Demo 我的歌单曲 003 Demo 歌手 3"],
                       "详情行应按可见列 01/02/03 名次呈现，实际：\(rows.map(\.label))")

        // 定位：启动时当前曲「晴天」不在歌单 → Toast；不崩。
        let locate = app.buttons["myPlaylistDetail.locate"]
        XCTAssertTrue(locate.waitForExistence(timeout: 10), "详情没有定位按钮 myPlaylistDetail.locate")
        locate.tap()
        let toast = element("toast")
        XCTAssertTrue(toast.waitForExistence(timeout: 5), "定位不到当前曲时没有 Toast")
        XCTAssertTrue(toast.label.contains("不在这个列表里"), "定位失败 Toast 文案不对：\(toast.label)")
        XCTAssertTrue(waitUntil(timeout: 6) { !self.element("toast").exists }, "Toast 应自动消失")

        // 播放全部：从第 1 首起整列 3 首（origin = 我的歌单）；P6 自动开播放页。
        let playAll = app.buttons["myPlaylistDetail.playAll"]
        XCTAssertTrue(playAll.waitForExistence(timeout: 10), "详情没有播放全部按钮")
        playAll.tap()
        openPlayerAndAssertTitle("Demo 我的歌单曲 001")
        openQueueFromPlayer()
        assertQueueCount(expected: 3,
                         firstTitle: "Demo 我的歌单曲 001",
                         lastTitle: "Demo 我的歌单曲 003",
                         currentIndex: 0,
                         currentTitle: "Demo 我的歌单曲 001",
                         origin: "来自我的歌单")
        closeQueueSheet()
        closePlayer()
        XCTAssertTrue(element("screen.myPlaylistDetail").waitForExistence(timeout: 10),
                      "关掉播放页后没回到我的歌单详情")

        // 本页搜索：筛后计数 + 行名次按可见列重排（002 原第 2 名 → 筛后第 1 名）。
        let field = app.textFields["myPlaylistDetail.search"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "详情没有本页搜索框 myPlaylistDetail.search")
        field.tap()
        field.typeText("002")
        let filtered = element(identifier: "myPlaylistDetail.row", containing: "Demo 我的歌单曲 002")
        XCTAssertTrue(filtered.waitForExistence(timeout: 12), "搜索 002 后没有 Demo 我的歌单曲 002 行")
        XCTAssertEqual(filtered.label, "第 1 名 Demo 我的歌单曲 002 Demo 歌手 2",
                       "搜索后行名次应按可见列重排为第 1 名（旧版 index+1），实际：\(filtered.label)")
        XCTAssertTrue(waitUntil(timeout: 8) { self.elements("myPlaylistDetail.row").count == 1 },
                      "搜索 002 后应只剩 1 行，实际 \(elements("myPlaylistDetail.row").count) 行")
        let count = element("myPlaylistDetail.count")
        XCTAssertTrue(waitUntil(timeout: 8) { count.label == "共 1 首（筛选后 · 全部 3 首）" },
                      "筛选后计数应为「共 1 首（筛选后 · 全部 3 首）」，实际：\(count.label)")

        // 清空搜索（删掉 3 个字符）→ 未筛选不再重复计数行（hero meta 已有 N 首），回到整列；
        // 点第 2 行 = 整列队列（当前 index 1，不是单曲）。
        for _ in 0..<3 {
            field.typeText(XCUIKeyboardKey.delete.rawValue)
        }
        XCTAssertTrue(waitUntil(timeout: 10) { !self.element("myPlaylistDetail.count").exists },
                      "未筛选时不应重复显示计数行（hero meta 已有「3 首」）")
        let secondRow = element(identifier: "myPlaylistDetail.row", containing: "Demo 我的歌单曲 002")
        XCTAssertTrue(secondRow.waitForExistence(timeout: 10), "清空搜索后找不到第 2 行")
        revealAndTap(secondRow, maxSwipes: 6)
        openPlayerAndAssertTitle("Demo 我的歌单曲 002")
        openQueueFromPlayer()
        assertQueueCount(expected: 3,
                         firstTitle: "Demo 我的歌单曲 001",
                         lastTitle: "Demo 我的歌单曲 003",
                         currentIndex: 1,
                         currentTitle: "Demo 我的歌单曲 002",
                         origin: "来自我的歌单")
        closeQueueSheet()
        closePlayer()
        XCTAssertTrue(element("screen.myPlaylistDetail").waitForExistence(timeout: 10),
                      "关掉播放页后没回到我的歌单详情")

        // 心形：点行心形只收藏（不播行）→ 变「已收藏」。
        ensureFavorite("myPlaylistDetail.row.favorite")

        // 删除：工具栏垃圾桶 → 二次确认「删除歌单」→ 退出详情 → 发现页模块整块消失（onChanged → retry）。
        let delete = app.buttons["myPlaylistDetail.delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 10), "详情没有删除歌单按钮 myPlaylistDetail.delete")
        delete.tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == %@", "删除歌单")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 8), "删除歌单没有二次确认（找不到「删除歌单」确认键）")
        confirm.tap()
        XCTAssertTrue(element("screen.myPlaylistDetail").waitForNonExistence(timeout: 20),
                      "确认删除后没有退出详情页")
        XCTAssertTrue(element("discover.section.myPlaylists").waitForNonExistence(timeout: 20),
                      "删掉最后一个歌单后返回发现页仍有我的歌单 section")
        XCTAssertTrue(element("discover.viewAll.myPlaylists").waitForNonExistence(timeout: 10),
                      "删掉最后一个歌单后仍残留「查看全部」")
        XCTAssertFalse(hasText(containing: "Demo 我的歌单 001"), "删掉后仍显示旧歌单卡/标题")
        attachScreen("发现-我的歌单已删除")
    }

    // MARK: - 53. 我的歌单整页：查看全部 → 工具栏导入 → 返回整页/发现模块刷新（最新在前 + 计数 2 个）

    func testMyPlaylistsViewAllImportRefreshesPageAndModule() {
        launch(["JZ_DEMO_PLAYLIST_IMPORT": "1"])
        openMyPlaylistsPage()
        XCTAssertTrue(element(identifier: "myPlaylists.row", containing: "Demo 我的歌单 001").waitForExistence(timeout: 12),
                      "我的歌单整页没有 Demo 我的歌单 001")

        // 工具栏「导入」→ 导入页（同一唯一入口页面）→ 输入 QQ 长链 → 导入。
        let importEntry = app.buttons["myPlaylists.import"]
        XCTAssertTrue(importEntry.waitForExistence(timeout: 10), "我的歌单整页没有工具栏导入按钮")
        importEntry.tap()
        XCTAssertTrue(element("screen.playlistImport").waitForExistence(timeout: 12), "从我的歌单进导入页失败")
        let input = element("import.playlist.input")
        XCTAssertTrue(input.waitForExistence(timeout: 6), "导入页没有粘贴框")
        input.tap()
        settle(0.4)
        input.typeText("https://y.qq.com/n/ryqq/playlist/9001")
        settle(0.3)
        app.buttons["import.playlist.submit"].tap()
        let success = element("import.playlist.success")
        XCTAssertTrue(success.waitForExistence(timeout: 15), "导入后没有成功提示")
        XCTAssertTrue(success.label.contains("Demo 导入歌单 002") && success.label.contains("2 首"),
                      "成功文案不对：\(success.label)")
        XCTAssertTrue(waitUntil(timeout: 8) { self.elements("import.playlist.row").count == 2 },
                      "导入后已导入列表应有 2 行，实际 \(elements("import.playlist.row").count)")

        // 返回我的歌单整页：新导入排最前（最新在前；旧歌单在后）。
        goBack()
        XCTAssertTrue(element("screen.myPlaylists").waitForExistence(timeout: 10), "导入页返回后没回到我的歌单整页")
        XCTAssertTrue(waitUntil(timeout: 12) { self.elements("myPlaylists.row").count == 2 },
                      "我的歌单整页应有 2 行，实际 \(elements("myPlaylists.row").count)")
        let rows = elements("myPlaylists.row").sorted { $0.frame.minY < $1.frame.minY }
        XCTAssertTrue(rows[0].label.contains("Demo 导入歌单 002"),
                      "新导入的歌单应排最前，实际顺序：\(rows.map(\.label))")
        XCTAssertTrue(rows[1].label.contains("Demo 我的歌单 001"),
                      "旧歌单应排第二，实际顺序：\(rows.map(\.label))")
        attachScreen("发现-我的歌单整页")

        // 返回发现页：模块刷新为「2 个」且出现新卡（onChanged → retry，不轮询）。
        goBack()
        XCTAssertTrue(element("discover.section.myPlaylists").waitForExistence(timeout: 15),
                      "返回发现后我的歌单 section 不在")
        let importedCard = hittableElement("discover.myPlaylists.card", containing: "Demo 导入歌单 002", timeout: 15)
        XCTAssertTrue(importedCard.exists, "返回发现后没有新导入的 Demo 导入歌单 002 卡片")
        XCTAssertTrue(app.staticTexts["2 个"].waitForExistence(timeout: 8), "我的歌单模块数量应为「2 个」")
        attachScreen("发现-我的歌单-导入后刷新")
    }

    // MARK: - 54. 我的歌单整页：清空确认 → 空态（去导入按钮）→ 返回发现模块隐藏

    func testMyPlaylistsClearShowsEmptyStateAndHidesModule() {
        launch(["JZ_DEMO_PLAYLIST_IMPORT": "1"])
        openMyPlaylistsPage()
        XCTAssertTrue(element(identifier: "myPlaylists.row", containing: "Demo 我的歌单 001").waitForExistence(timeout: 12),
                      "我的歌单整页没有 Demo 我的歌单 001")

        // 工具栏导入 → 清空（二次确认）→ 空态。
        let importEntry = app.buttons["myPlaylists.import"]
        XCTAssertTrue(importEntry.waitForExistence(timeout: 10), "我的歌单整页没有工具栏导入按钮")
        importEntry.tap()
        XCTAssertTrue(element("screen.playlistImport").waitForExistence(timeout: 12), "从我的歌单进导入页失败")
        let clear = app.buttons["import.playlist.clear"]
        XCTAssertTrue(clear.waitForExistence(timeout: 8), "导入页没有清空已导入按钮")
        clear.tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == %@", "清空")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 8), "清空已导入歌单没有二次确认")
        confirm.tap()
        XCTAssertTrue(element("import.playlist.empty").waitForExistence(timeout: 12), "清空后导入页没回到空态")

        // 返回我的歌单整页：空态引导 + 「去导入」按钮；无行。
        goBack()
        XCTAssertTrue(element("screen.myPlaylists").waitForExistence(timeout: 10), "清空后返回没回到我的歌单整页")
        let empty = element("myPlaylists.empty")
        XCTAssertTrue(empty.waitForExistence(timeout: 12), "清空后我的歌单整页没有空态")
        XCTAssertTrue(empty.label.contains("还没有导入歌单"), "我的歌单空态标题不对：\(empty.label)")
        XCTAssertTrue(element("myPlaylists.empty.description").label.contains("设置 → 导入歌单"),
                      "我的歌单空态引导文案不对：\(element("myPlaylists.empty.description").label)")
        XCTAssertTrue(element("myPlaylists.empty.import").exists, "我的歌单空态缺少「去导入」按钮")
        XCTAssertEqual(elements("myPlaylists.row").count, 0, "清空后我的歌单整页不应再有行")
        attachScreen("发现-我的歌单空态")

        // 返回发现页：模块整块隐藏（无 section / 无查看全部 / 无标题）。
        goBack()
        XCTAssertTrue(element("discover.section.myPlaylists").waitForNonExistence(timeout: 20),
                      "清空返回发现页后仍有我的歌单 section")
        XCTAssertTrue(element("discover.viewAll.myPlaylists").waitForNonExistence(timeout: 10),
                      "清空返回发现页后仍残留查看全部入口")
        XCTAssertTrue(waitUntil(timeout: 10) { !self.hasText(containing: "我的歌单") },
                      "清空返回发现页后仍显示「我的歌单」标题/占位")
    }

    // MARK: - 启动

    private func launch(_ extra: [String: String] = [:]) {
        // 每个用例从干净环境启动：同一 `app` 实例上累加场景变量会把上一用例的
        // `JZ_DEMO_PLAYLIST_IMPORT`/`JZ_DISCOVER_*` 带进下一个用例（r105 实测：我的歌单 demo 泄漏进离线用例）。
        app.launchEnvironment = ["JZ_DEMO": "1", "JZ_SKIP_SPLASH": "1"]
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
                .allElementsBoundByIndex.filter { self.isHittableSafely($0) }
            if let first = matches.first { return first }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        let fallback = app.descendants(matching: .any).matching(predicate)
            .allElementsBoundByIndex.first { self.isHittableSafely($0) }
        return fallback ?? app.descendants(matching: .any).matching(predicate).firstMatch
    }

    private func hasHittableElement(_ identifier: String, containing text: String) -> Bool {
        let predicate = NSPredicate(format: "identifier == %@ AND label CONTAINS %@", identifier, text)
        return app.descendants(matching: .any).matching(predicate)
            .allElementsBoundByIndex.contains { self.isHittableSafely($0) }
    }

    /// 向下滚到目标可点（网格/列表底部卡片：存在但被页脚挡住/在屏外时继续上滑）。
    private func scrollToHittable(_ identifier: String, containing text: String,
                                  maxSwipes: Int = 8, timeout: TimeInterval = 15) -> XCUIElement {
        let predicate = NSPredicate(format: "identifier == %@ AND label CONTAINS %@", identifier, text)
        let deadline = Date().addingTimeInterval(timeout)
        var swipes = 0
        while Date() < deadline {
            let matches = app.descendants(matching: .any).matching(predicate)
                .allElementsBoundByIndex.filter { self.isHittableSafely($0) }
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
        if homeStableExists(target) { return target }
        // 全部改为**小步**扫描（约 1/8 屏/步）：分页后首页变短，整屏甩动会把底部懒加载模块
        // 瞬态带过又卸载 → exists/frame 竞态（probe run5/run7、run99 B 站 viewAll、run101 歌单广场）。
        // 小步不会跳过 44pt 目标；每步后等稳定再确认。步数按 maxSwipes×2（原整屏甩动次数换算）。
        let steps = max(8, maxSwipes * 2)
        for _ in 0..<steps {
            smallDrag(up: true)
            if homeStableExists(target), settleHomeTarget(target) { return target }
        }
        // 还没找到：目标可能在当前位置上方（调用前已滚过）→ 小步回顶后再向下扫一遍。
        for _ in 0..<26 { smallDrag(up: false) }
        for _ in 0..<steps {
            if homeStableExists(target) { return target }
            smallDrag(up: true)
            if homeStableExists(target), settleHomeTarget(target) { return target }
        }
        return target
    }

    /// 首次进 AX 树可能只是视口外预取，停稳后会被 LazyVStack 回收（r115 两条 Discover 实红）。
    /// 固定再滚 2 小步 + 停 1.2s 才算真正拿到；仍存在才返回给调用方。
    @discardableResult
    private func settleHomeTarget(_ target: XCUIElement) -> Bool {
        for _ in 0..<2 { smallDrag(up: true) }
        _ = RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        return target.exists
    }

    /// 首页懒加载目标可能瞬态出现又消失：找不到就回顶重扫，最多两轮。
    @discardableResult
    private func homeElement(_ identifier: String, maxSwipes: Int = 30) -> XCUIElement {
        let target = element(identifier)
        for _ in 0..<2 {
            if target.exists {
                if settleHomeTarget(target) { return target }
            } else {
                _ = scrollToHomeElement(identifier, maxSwipes: maxSwipes)
                if target.waitForExistence(timeout: 5) { return target }
            }
            for _ in 0..<26 { smallDrag(up: false) }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.6))
        }
        return target
    }

    /// 懒加载列表里刚进 AX 树的元素可能只是预取（离屏）或随惯性又滚走（probe run7 / run99：B 站 viewAll
    /// 查到一次、测试断言时又没了）。等 0.8s 稳定后再确认还在，才算「找到了」。
    private func homeStableExists(_ target: XCUIElement) -> Bool {
        guard target.exists else { return false }
        _ = RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        return target.exists
    }

    /// 从首页顶部**小步**向下扫到目标可点（只用 `exists && isHittable`，不读 frame、不用整屏甩动）。
    ///
    /// B 站模块在分页后首页最底部：整屏甩动会让懒加载的 `discover.viewAll.bilibiliChart` 瞬态进树又卸载，
    /// 造成「exists 为真 → 读 frame / 再查时已无」的竞态（probe run5 / run7 / run99 两次红都在这里）。
    /// 小步扫描没有惯性：目标一进入可点状态就停下，调用方立刻点它。调用前须在首页顶部（B 站相关用例都在
    /// `launch()` 之后立即调用）。
    /// 安全版 `isHittable`：懒加载滚动中元素可能 `exists=true` 但 frame 尚未布局（0/NaN/∞），
    /// 直接读 `isHittable` 会让 XCTest 抛 `Activation point invalid and no suggested hit points`
    /// 失败（r106 `testBilibiliPeriodSheetSwitchesPeriod` 实红）；frame 无效时当作「还不能点」继续滚。
    private func stableFrame(_ target: XCUIElement) -> CGRect? {
        guard target.exists else { return nil }
        // 懒加载元素会在小步滚动后瞬态进出 AX 树：先等一次稳定，再确认还在，才读 frame。
        _ = RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        guard target.exists else { return nil }
        let f = target.frame
        guard f.width > 0, f.height > 0,
              f.minX.isFinite, f.minY.isFinite, f.maxX.isFinite, f.maxY.isFinite,
              f.midX.isFinite, f.midY.isFinite else { return nil }
        return f
    }

    private func isHittableSafely(_ target: XCUIElement) -> Bool {
        guard stableFrame(target) != nil else { return false }
        return target.isHittable
    }

    /// 滚到首页底部 B 站模块并停稳：滚动过程中**只读 exists**（不读 frame/isHittable），
    /// 停 1.2s 让懒加载/惯性结束后再由调用方 waitForExistence 并按需读一次可点性。
    /// 底部 viewAll 是懒加载元素，滚动中逐帧读 frame/isHittable 已三次命中 XCTest 快照异常
    /// （r106 BilibiliPeriod / r107 BilibiliPageSearch / r112 BilibiliModule），结构性避免。
    private func scrollToBilibiliBottom(maxSteps: Int = 30) {
        let marker = element("discover.viewAll.bilibiliChart")
        for _ in 0..<maxSteps {
            if marker.exists { break }
            smallDrag(up: true)
        }
        _ = RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        if !marker.waitForExistence(timeout: 8) {
            // 可能滚过头或未到：回顶再只读 exists 地滚到底一次。
            for _ in 0..<28 { smallDrag(up: false) }
            for _ in 0..<maxSteps {
                if marker.exists { break }
                smallDrag(up: true)
            }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        }
    }

    /// 小步拖动把目标滚进可见带（每次约 1/8 屏）：`app.swipeUp()` 是快速甩动，一次能越过好几行；
    /// 对「第 5 行」这类离顶部只有几行的目标，`reveal()` 会直接甩过它（run85/run86「找不到 B 站第 5 行」的根因）。
    /// 这里每次只拖一小段，停留后再判断，保证不会跳过目标行。
    @discardableResult
    private func revealBySmallDrag(_ target: XCUIElement, maxSteps: Int = 12) -> Bool {
        for _ in 0..<maxSteps {
            // 用 stableFrame：元素瞬态卸载/未布局时返回 nil，继续拖，避免直接读 frame 抛 XCTest failure。
            if let frame = stableFrame(target) {
                if frame.midY >= visibleTop && frame.midY <= visibleBottom { return true }
                if frame.midY < visibleTop {
                    smallDrag(up: false)
                    continue
                }
            }
            smallDrag(up: true)
        }
        return target.exists
    }

    /// 一次小步拖动（约 1/8 屏）：起点落在列表区（下半屏），不会打到固定 header。
    private func smallDrag(up: Bool) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.66 : 0.54))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.54 : 0.66))
        start.press(forDuration: 0.05, thenDragTo: end)
        settle(0.35)
    }

    /// 把目标滚进可见区域（不要求可点；用于断言/取 label）。
    @discardableResult
    private func reveal(_ target: XCUIElement, maxSwipes: Int = 16) -> Bool {
        for _ in 0..<maxSwipes {
            if let frame = stableFrame(target) {
                if frame.midY >= visibleTop && frame.midY <= visibleBottom {
                    return true
                }
                if frame.midY < visibleTop {
                    app.swipeDown()
                    settle(0.35)
                    continue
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
            // isHittable 已含「可见可点」语义；不再直接读 target.frame/isHittable（懒加载 frame 无效或瞬态消失会抛 XCTest failure：
            // r107 testShuffle 的 discover.viewAll.kuwoHot 即在此红）。
            if isHittableSafely(target) {
                target.tap()
                settle(0.4)
                return
            }
            if let f = stableFrame(target), f.midY < visibleTop {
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
    ///
    /// 用**一次** `app.snapshot()` 取整棵树再遍历 identifier/frame：S2 首跑实测，逐元素
    /// `exists` 后再查 `.frame` 会在 Banner `TabView` 自动轮播/懒加载刷新树时出现
    /// 「exists 为真、紧接着查 frame 却已不在树」的快照竞态（XCTest 直接报 Failed to get matching snapshot）。
    private func frameOrderedSections() -> [String] {
        orderedSections(D09: d09Order)
    }

    /// 同屏 section 的 frame.minY 顺序（按给定 D-09 清单过滤；M8-6 我的歌单注入场景用含 myPlaylists 的清单）。
    private func frameOrderedSections(expected: [String]) -> [String] {
        orderedSections(D09: expected)
    }

    private func orderedSections(D09 order: [String]) -> [String] {
        guard let root = try? app.snapshot() else { return [] }
        var frames: [String: CGFloat] = [:]
        func walk(_ node: any XCUIElementSnapshot) {
            let identifier = node.identifier
            if identifier.hasPrefix("discover.section."), node.frame.height > 0 {
                frames[String(identifier.dropFirst("discover.section.".count))] = node.frame.minY
            }
            for child in node.children { walk(child) }
        }
        walk(root)
        return order.filter { frames[$0] != nil }
            .sorted { (frames[$0] ?? 0) < (frames[$1] ?? 0) }
    }

    // MARK: - 首页榜单分页（U25：3 行/页 + 圆点）

    /// 当前横向可见页的行（过滤掉分页 TabView 预加载的邻页行：横向在屏外）。
    private func homePageRows(_ identifier: String) -> [XCUIElement] {
        let minX = app.frame.minX + 8
        let maxX = app.frame.maxX - 8
        return sortedElements(identifier).filter { row in
            let frame = row.frame
            return frame.width > 0 && frame.midX >= minX && frame.midX <= maxX
        }
    }

    /// 首页榜单/模块行：等到**当前可见页**有 `expected` 行（分页后一次只有 3 行；B 站末页 2 行）。
    /// 模块还在屏外/未实例化（行数为 0）时纵向滚动找它；刚切到内容时先等几拍再滚（分页只有 3 行高，
    /// 立刻上滑可能把正在出现的分页滚过去）；行已出现但数量在变化时只等稳定，避免翻页时误滚。
    private func waitForHomeRows(_ identifier: String, expected: Int,
                                 timeout: TimeInterval = 35) -> [XCUIElement] {
        let deadline = Date().addingTimeInterval(timeout)
        var swipes = 0
        var emptyChecks = 0
        while Date() < deadline {
            let rows = homePageRows(identifier)
            if rows.count == expected { return rows }
            if rows.isEmpty {
                emptyChecks += 1
                if emptyChecks > 3, swipes < 20 {
                    app.swipeUp()
                    swipes += 1
                }
            } else {
                emptyChecks = 0
            }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        }
        return homePageRows(identifier)
    }

    /// 逐页核对首页榜单：第 1 页起每页 3 行（末页可为 2 行），行 label 精确等于 `expectedLabel(index)`；
    /// 翻页后等下一组行出现在当前可见页。返回实际核对到的行数（应等于 `total`）。
    @discardableResult
    private func assertHomeChartPages(_ rowIdentifier: String,
                                      pagerIdentifier: String,
                                      moduleName: String,
                                      total: Int,
                                      timeout: TimeInterval = 45,
                                      expectedLabel: (Int) -> String,
                                      file: StaticString = #filePath,
                                      line: UInt = #line) -> Int {
        let perPage = 3
        let pageCount = (total + perPage - 1) / perPage
        let pageAnchors = (0..<pageCount).map { expectedLabel($0 * perPage) }
        var checked = 0
        for page in 0..<pageCount {
            let first = page * perPage
            let rowsOnPage = min(perPage, total - first)
            if page > 0 {
                goToHomePage(page, rowIdentifier: rowIdentifier,
                             pagerIdentifier: pagerIdentifier,
                             pageAnchors: pageAnchors,
                             maxTurns: 6,
                             file: file, line: line)
            }
            let rows = waitForHomeRows(rowIdentifier, expected: rowsOnPage,
                                       timeout: page == 0 ? timeout : 20)
            XCTAssertEqual(rows.count, rowsOnPage,
                           "\(moduleName) 第 \(page + 1) 页应有 \(rowsOnPage) 行，实际 \(rows.count)",
                           file: file, line: line)
            for (offset, row) in rows.enumerated() {
                let index = first + offset
                XCTAssertEqual(row.label, expectedLabel(index),
                               "\(moduleName) 第 \(index + 1) 行不是官方第 \(index + 1) 名/内容不对（疑似重排/漏行），实际：\(row.label)",
                               file: file, line: line)
            }
            checked += rows.count
        }
        return checked
    }

    /// 当前可见页上包含 `text` 的行；等它出现（先翻页再调用）。避开邻页预加载的 `firstMatch`。
    @discardableResult
    private func visibleHomeRow(_ identifier: String, containing text: String,
                                timeout: TimeInterval = 8,
                                file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let row = homePageRows(identifier).first(where: { $0.label.contains(text) }) {
                return row
            }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTFail("当前可见页找不到行「\(text)」（\(identifier)）", file: file, line: line)
        return element(identifier: identifier, containing: text)
    }

    /// 榜单每页首行锚点（`prefix` 如 "Demo 热歌"；第 N 页首行 = 第 `page*3+1` 名）。
    /// 只用于测试翻页定位，不参与业务判定。
    private func chartPageAnchors(prefix: String, total: Int, rowsPerPage: Int = 3) -> [String] {
        let pageCount = (total + rowsPerPage - 1) / rowsPerPage
        return (0..<pageCount).map { page in
            "第 \(page * rowsPerPage + 1) 名 \(prefix)"
        }
    }

    /// 当前可见页的 0 基页号：当前页行 label 必须**唯一**命中一个页首行锚点（切换中两页都在时返回 nil）。
    private func homePageIndex(_ rowIdentifier: String, pageAnchors: [String]) -> Int? {
        let labels = homePageRows(rowIdentifier).map(\.label)
        let matched = pageAnchors.indices.filter { index in
            labels.contains { $0.contains(pageAnchors[index]) }
        }
        return matched.count == 1 ? matched[0] : nil
    }

    /// 翻到指定页（0 基）：按当前页与目标页的相对位置决定方向，快速甩动多翻一页也能自校正。
    private func goToHomePage(_ page: Int,
                              rowIdentifier: String,
                              pagerIdentifier: String,
                              pageAnchors: [String],
                              maxTurns: Int = 14,
                              file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<maxTurns {
            guard let current = homePageIndex(rowIdentifier, pageAnchors: pageAnchors) else {
                // 当前页行还没出现/正在切换：先等几拍再判页号（不盲目再翻，避免跨页）。
                _ = waitUntil(timeout: 2) {
                    self.homePageIndex(rowIdentifier, pageAnchors: pageAnchors) != nil
                }
                continue
            }
            if current == page { return }
            if !flipHomePage(pagerIdentifier, rowIdentifier: rowIdentifier,
                             forward: current < page, file: file, line: line) {
                return
            }
        }
        XCTFail("翻页 \(maxTurns) 次后仍未到第 \(page + 1) 页（\(rowIdentifier)）", file: file, line: line)
    }

    /// 横向翻一页（forward = 下一页 / false = 上一页）：以「当前可见页行 label 集合变化」为翻页成功判据；
    /// 一次拖不动会重试（最多 `attempts` 次）。用分页容器 frame 中心横拖，不依赖固定坐标。
    @discardableResult
    private func flipHomePage(_ pagerIdentifier: String,
                              rowIdentifier: String,
                              forward: Bool,
                              attempts: Int = 3,
                              file: StaticString = #filePath, line: UInt = #line) -> Bool {
        let pager = element(pagerIdentifier)
        if !pager.exists {
            _ = scrollToHomeElement(pagerIdentifier, maxSwipes: 16)
        }
        guard pager.waitForExistence(timeout: 10) else {
            XCTFail("找不到分页容器 \(pagerIdentifier)", file: file, line: line)
            return false
        }
        for _ in 0..<attempts {
            guard reveal(pager, maxSwipes: 8) else { break }
            let before = Set(homePageRows(rowIdentifier).map(\.label))
            guard !before.isEmpty else {
                _ = waitUntil(timeout: 2) { !self.homePageRows(rowIdentifier).isEmpty }
                continue
            }
            dragPager(pager, forward: forward)
            let changed = waitUntil(timeout: 2.5) {
                let after = Set(self.homePageRows(rowIdentifier).map(\.label))
                return !after.isEmpty && after != before
            }
            if changed { return true }
        }
        XCTFail("翻页失败：\(pagerIdentifier) 上拖了 \(attempts) 次当前页行未变化", file: file, line: line)
        return false
    }

    /// 在分页容器可见区中点横向拖过大半宽（约 0.7 屏宽：越过翻页阈值，又避免快速甩动跨多页）。
    private func dragPager(_ pager: XCUIElement, forward: Bool) {
        let frame = pager.frame
        guard frame.width > 0, frame.height > 0 else { return }
        let y = min(max(frame.midY, visibleTop + 8), visibleBottom - 8)
        let inset = frame.width * 0.15
        let startX = forward ? frame.maxX - inset : frame.minX + inset
        let endX = forward ? frame.minX + inset : frame.maxX - inset
        let origin = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        let start = origin.withOffset(CGVector(dx: startX, dy: y))
        let end = origin.withOffset(CGVector(dx: endX, dy: y))
        start.press(forDuration: 0.05, thenDragTo: end)
        settle(0.6)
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

    /// P6：点行 / 播放全部起播成功后应**自动**打开播放页（旧版 `SongListPlay.play`/playAll 后 `showPlayer=true`）；
    /// 这里不再经 MiniPlayer 兜底——等不到 `player.close` 就是 P6 失败（随机不自动开，不走本方法）。
    private func openPlayerAndAssertTitle(_ expected: String, timeout: TimeInterval = 20,
                                          file: StaticString = #filePath, line: UInt = #line) {
        let close = app.buttons["player.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 12),
                      "点行/播放全部后没有自动打开播放页（P6）", file: file, line: line)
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

    /// 滚到发现页「我的歌单」模块并返回可点的歌单卡（小步扫描：避免整屏甩动把本地 section 瞬态带过）。
    private func revealMyPlaylistsCard(containing text: String,
                                       file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        _ = scrollToHomeElement("discover.viewAll.myPlaylists", maxSwipes: 16)
        var card = hittableElement("discover.myPlaylists.card", containing: text, timeout: 6)
        var steps = 0
        while !isHittableSafely(card) && steps < 10 {
            smallDrag(up: true)
            card = hittableElement("discover.myPlaylists.card", containing: text, timeout: 3)
            steps += 1
        }
        XCTAssertTrue(isHittableSafely(card),
                      "发现页找不到可点的我的歌单卡「\(text)」", file: file, line: line)
        return card
    }

    /// 从发现页「我的歌单」模块点「查看全部」→ 我的歌单整页（M8-6 IMP）。
    private func openMyPlaylistsPage(file: StaticString = #filePath, line: UInt = #line) {
        let viewAll = element("discover.viewAll.myPlaylists")
        if !viewAll.waitForExistence(timeout: 20) {
            _ = scrollToHomeElement("discover.viewAll.myPlaylists", maxSwipes: 16)
        }
        XCTAssertTrue(viewAll.exists, "发现页没有我的歌单查看全部入口", file: file, line: line)
        revealAndTap(viewAll, maxSwipes: 10)
        XCTAssertTrue(element("screen.myPlaylists").waitForExistence(timeout: 15),
                      "我的歌单整页没打开", file: file, line: line)
    }

    private func openChartPage() {
        let viewAll = element("discover.viewAll.kuwoHot")
        if !viewAll.exists {
            _ = scrollToHomeElement("discover.viewAll.kuwoHot", maxSwipes: 20)
        }
        XCTAssertTrue(viewAll.exists, "发现页没有酷我热歌榜查看全部入口")
        revealAndTap(viewAll, maxSwipes: 16)
        XCTAssertTrue(element("screen.chart").waitForExistence(timeout: 15), "酷我热歌榜整页没打开")
    }

    private func assertNoSkeletonOrFailure(file: StaticString = #filePath, line: UInt = #line) {
        let skeletons = elements(prefix: "discover.skeleton.").map(\.identifier)
        XCTAssertTrue(skeletons.isEmpty, "缓存命中不应出现骨架：\(skeletons)", file: file, line: line)
        let failures = elements(prefix: "discover.failure.").map(\.identifier)
        XCTAssertTrue(failures.isEmpty, "缓存命中不应出现失败行：\(failures)", file: file, line: line)
    }

    /// 已下线 / 无 IMP 恒隐藏模块：任何场景都不应出现。
    /// 注意：S2 已实现 Banner / 网易热歌 / B 站榜 / 网易歌单，不再禁用；「我的歌单」无 IMP 时恒隐藏。
    private func assertNoForbiddenModules(file: StaticString = #filePath, line: UInt = #line) {
        for forbidden in ["猜你喜欢", "编辑精选", "我的歌单"] {
            // 「我的歌单」排除最近播放区块：前序 demo 用例播放过的 `Demo 我的歌单曲` 会合法留在最近播放。
            XCTAssertFalse(hasText(containing: forbidden, ignoringRecent: forbidden == "我的歌单"),
                           "发现页出现了已下线/未就绪模块的文案：\(forbidden)", file: file, line: line)
        }
        XCTAssertFalse(element("discover.section.myPlaylists").exists,
                       "无 IMP 时不应出现 myPlaylists section", file: file, line: line)
    }

    private func assertNoFixtureFakeRows(file: StaticString = #filePath, line: UInt = #line) {
        for fake in ["Demo 热歌", "Demo 新歌", "Demo 全部歌手", "Demo 华语歌手",
                     "Demo 热门歌单", "Demo 最新歌单", "Demo 歌单曲", "Demo 歌曲",
                     "Demo 网易", "Demo B站", "Demo 候选"] {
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
            if isHittableSafely(target) {
                target.tap()
                settle(0.5)
                return
            }
            // 字母条/分类条是横向 ScrollView（F 线给了容器 id）：在其上左滑直到目标 chip 可点。
            let byQuery = app.scrollViews.matching(identifier: rowIdentifier).firstMatch
            let row = byQuery.exists ? byQuery : element(rowIdentifier)
            if isHittableSafely(row) {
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

    // MARK: - S2 专用

    /// 从 Banner 卡/页码 label 取页号（如 "Demo 网易精选 001，第 1 张，共 3 张" → 1；"第 2 张，共 3 张" → 2）。
    private func bannerPageNumber(_ label: String) -> Int? {
        guard let first = label.range(of: "第 "), let end = label.range(of: " 张", range: first.upperBound..<label.endIndex) else {
            return nil
        }
        return Int(label[first.upperBound..<end.lowerBound])
    }

    /// 从当前可点的 Banner 卡 label 取夹具编号（"Demo 网易精选 001…" → "001"）。
    private func bannerFixtureNumber(_ label: String) -> String? {
        guard let range = label.range(of: "Demo 网易精选 ") else { return nil }
        let tail = label[range.upperBound...].prefix { $0.isNumber }
        return tail.count == 3 ? String(tail) : nil
    }

    /// 打开 B 站整页：滚到模块「查看全部」→ 点 → 等 `screen.biliChart`。
    private func openBilibiliPage(file: StaticString = #filePath, line: UInt = #line) {
        // 底部 viewAll 是懒加载元素：滚动/停稳期间只读 exists；停稳后再固定多滚 2 小步，
        // 把首次出现时可能压在屏底的模块带进可点区，然后直接 tap（不读 frame/isHittable）。
        scrollToBilibiliBottom()
        for _ in 0..<2 { smallDrag(up: true) }
        _ = RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        let viewAll = element("discover.viewAll.bilibiliChart")
        if !viewAll.waitForExistence(timeout: 8) {
            // 滚过头/瞬态卸载：回顶后用同样的「只读 exists」方式再扫一次。
            for _ in 0..<30 { smallDrag(up: false) }
            scrollToBilibiliBottom()
            for _ in 0..<2 { smallDrag(up: true) }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(1.2))
        }
        XCTAssertTrue(viewAll.waitForExistence(timeout: 8), "发现页没有 B 站榜查看全部入口（或滚不到可见区）",
                      file: file, line: line)
        viewAll.tap()
        XCTAssertTrue(element("screen.biliChart").waitForExistence(timeout: 15),
                      "B 站榜整页没打开", file: file, line: line)
    }

    /// 心形幂等置为「已收藏」：同模拟器先前用例可能已收藏同一首，直接点会反向。
    private func ensureFavorite(_ identifier: String,
                                file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons[identifier].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "找不到心形 \(identifier)",
                      file: file, line: line)
        if button.label != "已收藏" {
            button.tap()
            settle(0.5)
        }
        XCTAssertTrue(waitUntil(timeout: 8) { self.app.buttons[identifier].firstMatch.label == "已收藏" },
                      "心形 \(identifier) 未置为已收藏", file: file, line: line)
    }

    /// 分段/tab/期数行选中判定：兼容 `.isSelected` trait 与 value（"当前"/"1"/"selected"）。
    private func isChosen(_ target: XCUIElement) -> Bool {
        guard target.exists else { return false }
        if target.isSelected { return true }
        if let value = target.value as? String {
            return value == "当前" || value == "1" || value.lowercased() == "selected"
        }
        return false
    }

    /// 设置页 · 外观选择（深色/跟随系统）：分段控件优先；找不到时滚动设置页；兼容 option identifier。
    private func setAppearance(label: String, option: String,
                               file: StaticString = #filePath, line: UInt = #line) {
        let control = app.segmentedControls["settings.appearance"]
        let byLabel = control.buttons[label]
        let byOption = element(option)
        if !byLabel.waitForExistence(timeout: 2) {
            for _ in 0..<8 where !byLabel.exists && !byOption.exists {
                app.swipeUp()
                settle(0.3)
            }
        }
        if byLabel.waitForExistence(timeout: 3) {
            byLabel.tap()
        } else if byOption.waitForExistence(timeout: 3) {
            byOption.tap()
        } else {
            XCTFail("设置页找不到外观选项「\(label)」（\(option)）", file: file, line: line)
            return
        }
        settle(0.8)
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
