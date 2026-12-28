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


    // MARK: - 3. 离线全失败：失败行 + 重试 + 无假数据（S1-2/S1-3；FR-HOME-002/003）


    // MARK: - 4. 单块失败 + 重试恢复（S1-4；FR-HOME-002/014）


    // MARK: - 5. 点第 5 行：整列 21 首队列（S1-6/S1-8；FR-HOME-006/007）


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

    // MARK: - T54：发现榜单头部随滚动逐帧收缩（240pt + ease-out；标题/头图缩、操作行/搜索框保留）

    func testChartHeaderCollapsesWithScroll() {
        launch()
        openChartPage()
        let title = element("screen.chart")
        XCTAssertTrue(title.waitForExistence(timeout: 15), "酷我热歌榜整页没打开")
        let search = app.textFields["discover.list.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 10), "榜单页没有本页搜索框")
        // 先等真实行出现再滚动：骨架/加载态列表不可滚，拖拽不会产生有效滚动偏移。
        XCTAssertTrue(element(identifier: "discover.chart.row", containing: "Demo 热歌 001")
            .waitForExistence(timeout: 15), "酷我热歌榜数据行未加载")
        let expandedSearchY = search.frame.minY

        // 小幅慢滚（80pt，仍在 240pt 行程内）：标题仍在、搜索框已上移（连续收缩，不是阈值切换）。
        dragHeaderList(up: true, distance: 80)
        XCTAssertTrue(waitUntil(timeout: 4) {
            self.element("discover.list.search").frame.minY < expandedSearchY - 5
        }, "小幅滚动后头部应已开始缩小（搜索框上移）")
        XCTAssertTrue(title.exists, "小幅滚动时标题不应瞬间消失（连续收缩）")

        // 滚到 240pt 行程之外：标题并入紧凑单行（标识仍在），搜索框明显上移且可用。
        dragHeaderList(up: true, distance: 240)
        dragHeaderList(up: true, distance: 240)
        XCTAssertTrue(waitUntil(timeout: 4) {
            self.element("discover.list.search").frame.minY < expandedSearchY - 10
        }, "继续滚动后头部应明显收缩")
        XCTAssertTrue(title.waitForExistence(timeout: 4), "收缩后仍应显示紧凑标题")
        XCTAssertTrue(search.isHittable, "收缩后搜索框仍应可输入")

        // 滚回顶部：头部恢复展开（搜索框回到原位置）。
        for _ in 0..<4 { dragHeaderList(up: false, distance: 200) }
        XCTAssertTrue(waitUntil(timeout: 6) {
            self.element("discover.list.search").frame.minY >= expandedSearchY - 4
        }, "滚回顶部后头部应恢复展开")
    }

    // MARK: - 6. 最新单曲：排序 + 点卡 12 首队列（S1-7/S1-8；FR-HOME-008/007）


    // MARK: - 7. 歌单广场：切排序 + 滚到底自动加载（S1-9；FR-HOME-010）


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


    // MARK: - 10. 歌手页：显示更多 → 70 首 + 全部加载 + 点行整列（S1-12；FR-HOME-011/007）


    // MARK: - 11. 歌手大全滚动加载到底 + 进歌手页（S1-11；FR-HOME-011）


    // MARK: - 12. 最近播放：出现 + 清空后消失（S1-13；FR-HOME-013/FAV-004）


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


    // MARK: - 13. 酷我热歌整页：官方名次/顺序（S1-6；FR-HOME-006）


    // MARK: - U53：定位当前播放（旧版 SongLocator：不在列 → 底部 Toast 1.8s）


    // MARK: - 14. 酷我热歌整页：本页搜索保留官方名次（S1-6；FR-HOME-006）


    // MARK: - 15. 歌单详情：本页搜索 + 队列=可见列（S1-10/S1-8；D-22）


    // MARK: - 16. Banner：多张 4s 自动轮播 + 单张不轮播（S2-1；FR-HOME-001/002）


    // MARK: - 17. Banner 点卡 → 网易歌单详情（S2-1/S2-3；FR-HOME-001/003/010）

    /// T21：网易详情 `tracks` 可能只回前几首，必须按 `trackIds` 补歌到全部。
    /// Demo 夹具 120/120：不应再出现「已载入 X 首 / 共 120 首」；搜第 120 首能出现 = 全部已载入。
    func testBannerPlaylistDetailLoadsAllSongs() {
        launch(["JZ_DISCOVER_BANNER_SINGLE": "1"])
        let card = element("discover.banner.card")
        XCTAssertTrue(card.waitForExistence(timeout: 20), "发现页没有 Banner 卡")
        revealAndTap(card, maxSwipes: 8)
        XCTAssertTrue(element("screen.neteasePlaylist").waitForExistence(timeout: 20),
                      "Banner 点卡没有进入网易歌单详情")
        XCTAssertTrue(waitUntil(timeout: 10) {
            self.element("screen.neteasePlaylist").label == "Demo 网易歌单 001"
        }, "网易歌单详情名称应为「Demo 网易歌单 001」，实际「\(element("screen.neteasePlaylist").label)」")

        // 等曲目加载完成（有行且 meta 显示 120 首）后再断言“没有已载入说明”。
        XCTAssertTrue(waitUntil(timeout: 15) {
            self.hasText(containing: "120 首 · 网易歌单 · Demo 网易用户")
        }, "网易歌单详情 meta 应显示 120 首")
        XCTAssertTrue(waitUntil(timeout: 15) {
            self.elements("discover.neteasePlaylist.row").count > 0
        }, "网易歌单详情没有曲目行")
        XCTAssertFalse(element("discover.neteasePlaylist.loaded").exists,
                       "120/120 全部载入后不应出现「已载入 X 首 / 共 120 首」")
        XCTAssertFalse(hasText(containing: "已载入"), "120 首全部载入，页面不应出现已载入提示")

        // 页面搜索能搜到第 120 首（证明 120 首都在列表里，不是只载入前 10/100 首）。
        let search = app.textFields["discover.list.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 10), "网易歌单详情没有本页搜索框")
        search.tap()
        search.typeText("120")
        XCTAssertTrue(waitUntil(timeout: 12) {
            self.element(identifier: "discover.neteasePlaylist.row",
                         containing: "Demo 网易歌单曲 120").exists
        }, "搜索 120 没有出现第 120 首（说明歌曲没有全部载入）")
        XCTAssertTrue(waitUntil(timeout: 8) {
            self.element("discover.list.count").label.contains("全部 120 首")
        }, "筛选计数应显示全部 120 首，实际「\(element("discover.list.count").label)」")
        attachScreen("发现-Banner网易歌单-120首全载入")
    }

    // MARK: - 18. Banner 无缓存失败整块隐藏（S2-1；FR-HOME-002/003/014；D-15）


    // MARK: - 19. 网易热歌模块：3 行/页 × 7 页官方序 + 点行整列队列（S2-2；FR-HOME-006/007/003）


    // MARK: - 20. 网易热歌整页：100 首官方 rank + 本页搜索 + 心形（S2-2；FR-HOME-006/003/005）


    // MARK: - 21. 网易热歌失败行 + 重试恢复（S2-2；FR-HOME-002/014）


    // MARK: - 22. B 站模块：展示身份=榜单行 + 整列 20 队列 + 非候选（S2-4/S2-6；FR-HOME-009/007）


    // MARK: - 23. B 站无缓存失败整块隐藏（S2-4；FR-HOME-014/D-14）


    // MARK: - 24. 有旧内容刷新失败：旧块保留 + notice（S2-4/S2-3/S2-1；FR-HOME-004；D6）


    // MARK: - 25. B 站解析失败：保留行 + 提示 + 展示身份不变（S2-6；FR-HOME-009）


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


    // MARK: - 29. B 站整页：本页搜索无匹配（`discover.bili.noMatch`；S2-5）


    // MARK: - 30. B 站往期 sheet：按年分组 + 当前打勾 + 切期（S2-5；BILI 设计）

    func testBilibiliPeriodSheetSwitchesPeriod() {
        launch()
        openBilibiliPage()
        let pill = element("discover.bili.period.pill")
        XCTAssertTrue(pill.waitForExistence(timeout: 15), "B 站整页没有期数 pill")
        XCTAssertTrue(waitUntil(timeout: 12) { pill.label == "第234期 · 12月4日更新" },
                      "默认 pill 应为「第234期 · 12月4日更新」，实际「\(pill.label)」")
        // 期数 pill 是往期 sheet 的唯一入口（原「往期」按钮已并入 pill）。
        pill.tap()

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
        pill.tap()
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


    // MARK: - 33. 网易子行失败行 + 重试恢复（S2-3；FR-HOME-010/014；A.2 失败重试）


    // MARK: - 34. 网易子行关闭（仅会话/不影响酷我与广场网易来源）+ 广场网易 30 卡（S2-3；A.2 关闭网易行）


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
        XCTAssertTrue(waitUntil(timeout: 10) { self.element("discover.list.count").label == "115 张 · 网易歌单" },
                      "网易来源 meta 应为「115 张 · 网易歌单」（演示库 115 张，不再写死 30）")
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

    /// 首次切网易（网易 lane 仍在加载）：请求态（chip 选中、排序 pill 隐藏）立即变，
    /// 已呈现的酷我热门卡与 meta 不动；网易落地后只提交一次并切到网易卡；切回酷我立即有预加载卡。
    func testSquareFirstSourceSwitchKeepsPresentedContentWhileNeteaseLoads() {
        launch(["JZ_DISCOVER_CACHED": "1", "JZ_DISCOVER_SLOW_SQUARE_LANES": "netease"])
        let viewAll = homeElement("discover.viewAll.playlistSquare", maxSwipes: 30)
        XCTAssertTrue(viewAll.waitForExistence(timeout: 10), "发现页没有歌单广场查看全部入口")
        revealAndTap(viewAll, maxSwipes: 20)
        XCTAssertTrue(element("screen.square").waitForExistence(timeout: 15), "歌单广场整页没打开")

        let hotCard = hittableElement("discover.square.card", containing: "Demo 热门歌单 001", timeout: 20)
        XCTAssertTrue(hotCard.exists && hotCard.isHittable, "酷我热门首屏未就绪")
        XCTAssertTrue(waitUntil(timeout: 8) { self.element("discover.list.count").label == "75 张 · 酷我歌单" },
                      "酷我热门 meta 应为「75 张 · 酷我歌单」")

        let kuwoChip = app.buttons["discover.square.source.kuwo"]
        let neteaseChip = app.buttons["discover.square.source.netease"]
        XCTAssertTrue(neteaseChip.waitForExistence(timeout: 8), "没有网易来源 chip")
        neteaseChip.tap()

        // 网易还在延迟加载：请求目的地立即变，已呈现目的地（内容/meta）保持酷我热门。
        XCTAssertTrue(waitUntil(timeout: 3) { self.isChosen(neteaseChip) }, "请求网易后来源 chip 应选中网易")
        XCTAssertTrue(waitUntil(timeout: 3) {
            !self.element("discover.square.sort.hot").exists && !self.element("discover.square.sort.new").exists
        }, "请求网易后排序 pill 应立即隐藏")
        let stillHot = hittableElement("discover.square.card", containing: "Demo 热门歌单 001", timeout: 3)
        XCTAssertTrue(stillHot.exists && stillHot.isHittable,
                      "网易加载中不应撤掉已呈现的酷我热门卡（会闪一下骨架）")
        XCTAssertEqual(element("discover.list.count").label, "75 张 · 酷我歌单",
                       "网易加载中 meta 必须仍跟随已呈现的酷我 lane")
        XCTAssertFalse(element("discover.square.netease.card").exists, "网易加载中不应提前出现网易卡")

        let firstNetease = hittableElement("discover.square.netease.card", containing: "Demo 网易歌单 001", timeout: 90)
        XCTAssertTrue(firstNetease.exists && firstNetease.isHittable, "网易加载完成后应切到网易卡")
        XCTAssertTrue(waitUntil(timeout: 60) { self.element("discover.list.count").label == "115 张 · 网易歌单" },
                      "网易 meta 应为「115 张 · 网易歌单」")

        // 切回酷我：热门已预加载，立即有卡；排序 pill 恢复。
        kuwoChip.tap()
        let backHot = hittableElement("discover.square.card", containing: "Demo 热门歌单 001", timeout: 10)
        XCTAssertTrue(backHot.exists && backHot.isHittable, "切回酷我后应立即显示已预加载的热门卡")
        XCTAssertTrue(waitUntil(timeout: 5) { self.element("discover.square.sort.hot").exists },
                      "切回酷我后排序 pill 应恢复")
        attachScreen("发现-广场首次切网易-加载中保留酷我")
    }

    /// 首次切排序（酷我最新 lane 仍在加载）：最新 pill 立即选中，已呈现的热门卡与 meta 不动；
    /// 最新落地后只提交一次并切到最新卡；排序 pill 始终保留。
    func testSquareFirstSortSwitchKeepsPresentedContentWhileNewLoads() {
        launch(["JZ_DISCOVER_CACHED": "1", "JZ_DISCOVER_SLOW_SQUARE_LANES": "new"])
        let viewAll = homeElement("discover.viewAll.playlistSquare", maxSwipes: 30)
        XCTAssertTrue(viewAll.waitForExistence(timeout: 10), "发现页没有歌单广场查看全部入口")
        revealAndTap(viewAll, maxSwipes: 20)
        XCTAssertTrue(element("screen.square").waitForExistence(timeout: 15), "歌单广场整页没打开")

        let hotCard = hittableElement("discover.square.card", containing: "Demo 热门歌单 001", timeout: 20)
        XCTAssertTrue(hotCard.exists && hotCard.isHittable, "酷我热门首屏未就绪")
        let sortHot = app.buttons["discover.square.sort.hot"]
        let sortNew = app.buttons["discover.square.sort.new"]
        XCTAssertTrue(sortNew.waitForExistence(timeout: 8), "没有最新排序 pill")
        sortNew.tap()

        XCTAssertTrue(waitUntil(timeout: 3) { self.isChosen(sortNew) }, "请求最新后最新 pill 应选中")
        XCTAssertFalse(isChosen(sortHot), "请求最新后热门 pill 不应仍选中")
        let stillHot = hittableElement("discover.square.card", containing: "Demo 热门歌单 001", timeout: 3)
        XCTAssertTrue(stillHot.exists && stillHot.isHittable,
                      "最新加载中不应撤掉已呈现的热门卡（会闪一下骨架）")
        XCTAssertEqual(element("discover.list.count").label, "75 张 · 酷我歌单",
                       "最新加载中 meta 必须仍跟随已呈现的热门 lane")
        XCTAssertFalse(hasHittableElement("discover.square.card", containing: "Demo 最新歌单 001"),
                       "最新加载中不应提前出现最新卡")

        let newCard = hittableElement("discover.square.card", containing: "Demo 最新歌单 001", timeout: 90)
        XCTAssertTrue(newCard.exists && newCard.isHittable, "最新加载完成后应切到最新歌单")
        XCTAssertTrue(isChosen(sortNew), "切到最新后最新 pill 应保持选中")
        XCTAssertTrue(element("discover.square.sort.hot").exists, "切到最新后排序 pill 仍应存在")
        attachScreen("发现-广场首次切排序-加载中保留热门")
    }

    // MARK: - 36. 深色外观下 S2 模块可读/可点（S2-9；NFR-UI）


    // MARK: - 51. 我的歌单模块（M8-6 IMP）：demo 注入出现 + D-09 位置 + 300×100 卡（FR-HOME-012）


    // MARK: - 52. 我的歌单详情：hero/名次/播放全部/点行整列/搜索重排/定位/心形/删除后模块消失


    // MARK: - 53. 我的歌单整页：查看全部 → 工具栏导入 → 返回整页/发现模块刷新（最新在前 + 计数 2 个）


    // MARK: - 54. 我的歌单整页：清空确认 → 空态（去导入按钮）→ 返回发现模块隐藏


    // MARK: - M8-10 T6：歌手大全模糊搜索（别名 jay → 周杰伦）

    func testArtistDirectoryFuzzySearchByAlias() {
        launch()
        let viewAll = homeElement("discover.viewAll.artists", maxSwipes: 30)
        XCTAssertTrue(viewAll.waitForExistence(timeout: 10), "发现页没有歌手大全查看全部入口")
        revealAndTap(viewAll, maxSwipes: 20)
        XCTAssertTrue(element("screen.artists").waitForExistence(timeout: 15), "歌手大全没打开")
        let search = app.textFields["discover.artists.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 8), "歌手大全没有搜索框")
        // 先把歌手墙数据等到（JZ_DEMO 异步 primed）；否则慢 runner 上输入 jay 时索引还没就绪。
        XCTAssertTrue(app.buttons["discover.artists.card"].firstMatch.waitForExistence(timeout: 30),
                      "歌手大全数据未加载")
        search.tap()
        search.typeText("jay")
        let card = app.buttons["discover.artists.search.card"]
        XCTAssertTrue(card.waitForExistence(timeout: 20), "搜 jay 没有结果卡")
        XCTAssertTrue(waitUntil(timeout: 8) { card.label.contains("周杰伦") },
                      "别名搜索 jay 应命中周杰伦，实际：\(card.label)")
        XCTAssertEqual(element("discover.list.count").label, "找到 1 位歌手")
        let clear = app.buttons["discover.artists.search.clear"]
        XCTAssertTrue(clear.waitForExistence(timeout: 5), "搜索态没有清空按钮")
        clear.tap()
        XCTAssertTrue(app.buttons["discover.artists.card"].waitForExistence(timeout: 10),
                      "清空搜索后没有恢复分类/字母歌手墙")
    }

    // MARK: - M8-10 T3：网易歌单分页自动加载到全部 115 张（演示库）

    func testNeteaseSquareLoadsAllPages() {
        launch()
        let viewAll = homeElement("discover.viewAll.playlistSquare", maxSwipes: 30)
        XCTAssertTrue(viewAll.waitForExistence(timeout: 10), "发现页没有歌单广场查看全部入口")
        revealAndTap(viewAll, maxSwipes: 20)
        XCTAssertTrue(element("screen.square").waitForExistence(timeout: 15), "歌单广场没打开")
        let netease = app.buttons["discover.square.source.netease"]
        XCTAssertTrue(netease.waitForExistence(timeout: 10), "没有网易来源 tab")
        netease.tap()
        XCTAssertTrue(waitUntil(timeout: 10) {
            self.element("discover.list.count").label == "115 张 · 网易歌单"
        }, "网易来源 meta 应为 115 张")
        // 滚到底触发第 2 页（100/页）：页尾应把 115 张全部显示完。
        for _ in 0..<45 {
            if element("discover.square.netease.end").exists { break }
            smallDrag(up: true)
        }
        let end = element("discover.square.netease.end")
        XCTAssertTrue(end.waitForExistence(timeout: 20), "网易歌单页尾没有出现「已显示全部」")
        XCTAssertTrue(waitUntil(timeout: 10) { end.label == "已显示全部 115 张 · 网易歌单" },
                      "网易歌单没有加载完全部 115 张，页尾：\(end.label)")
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

    /// T54：慢速定距拖动（终点按住，避免惯性把滚动量放大），用于验证榜单头部逐帧收缩的中间态。
    private func dragHeaderList(up: Bool, distance: CGFloat) {
        let x = app.frame.midX
        let origin = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        let startY = app.frame.height * (up ? 0.72 : 0.5)
        let endY = up ? startY - distance : startY + distance
        let start = origin.withOffset(CGVector(dx: x, dy: startY))
        let end = origin.withOffset(CGVector(dx: x, dy: endY))
        start.press(forDuration: 0.1, thenDragTo: end,
                    withVelocity: XCUIGestureVelocity(180), thenHoldForDuration: 0.3)
        settle(0.4)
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
