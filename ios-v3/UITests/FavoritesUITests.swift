import XCTest

/// M5 片 1（收藏域）UI 判据：心形四处一致 / 收藏页 / 最近播放 / 杀进程保留。
final class FavoritesUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["JZ_DEMO"] = "1"
        app.launchEnvironment["JZ_SKIP_SPLASH"] = "1"
        app.launch()
    }

    // MARK: - 心形四处一致

    func testHeartSyncsAcrossPlayerMiniAndFavoritesPage() {
        openPlayer()
        let heart = app.buttons["player.favorite"]
        XCTAssertTrue(heart.waitForExistence(timeout: 10), "播放页没有收藏心形")
        setFavorite(heart, on: true)
        XCTAssertEqual(heart.label, "已收藏", "播放页心形没变成已收藏")

        closePlayer()
        let miniHeart = app.buttons["player.mini.favorite"]
        XCTAssertTrue(miniHeart.waitForExistence(timeout: 5), "MiniPlayer 没有收藏心形")
        XCTAssertEqual(miniHeart.label, "已收藏", "MiniPlayer 心形与播放页不一致")

        openFavorites()
        let favRow = row("favorites.row", containing: "晴天")
        XCTAssertTrue(favRow.waitForExistence(timeout: 10),
                      "收藏页没有刚收藏的歌")
        // M8-6 T1：标准行总高 80（旧版基准）；行自己清零 List inset，不再出现 72/94 两套。
        XCTAssertEqual(favRow.frame.height, 80, accuracy: 1,
                       "收藏页标准行总高应为 80，实际 \(favRow.frame.height)")

        let listHeart = app.buttons.matching(identifier: "favorites.row.favorite").firstMatch
        XCTAssertTrue(listHeart.waitForExistence(timeout: 5), "收藏页行没有心形")
        listHeart.tap()
        XCTAssertTrue(row("favorites.row", containing: "晴天").waitForNonExistence(timeout: 10),
                      "取消收藏后收藏页还有这首")
        // 点心形只取消收藏，不应触发整行/打开播放页（M8-6 T1 JZRowShell 语义）。
        _ = RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        XCTAssertFalse(app.buttons["player.close"].exists, "点收藏心形不应触发行播放/打开播放页")
        XCTAssertEqual(miniHeart.label, "收藏", "收藏页取消后 MiniPlayer 没同步")
    }

    // MARK: - 搜索结果心形

    func testSearchResultHeartLandsInFavoritesPage() {
        app.buttons["tab.discover"].tap()
        let entry = app.buttons["search.entry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "发现页没有搜索入口")
        entry.tap()

        let field = app.textFields["search.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "搜索页没有输入框")
        field.tap()
        // 只输入 ASCII：XCUITest 的 typeText 对中文不可靠；演示搜索在「综合」范围下任意关键词都返回演示队列。
        field.typeText("demo")
        app.buttons["search.submit"].tap()

        let searchRow = app.buttons["search.result.row"].firstMatch
        XCTAssertTrue(searchRow.waitForExistence(timeout: 15), "离线演示搜索没有结果")
        // M8-6 T1：搜索结果 List 行也归一到 80（SongRow 自己清零 List inset/隐藏分隔线）。
        XCTAssertEqual(searchRow.frame.height, 80, accuracy: 1,
                       "搜索结果行总高应为 80，实际 \(searchRow.frame.height)")

        let heart = app.buttons["search.result.favorite"].firstMatch
        XCTAssertTrue(heart.waitForExistence(timeout: 5), "搜索结果行没有心形")
        setFavorite(heart, on: true)
        // 点心形只切换收藏，不应触发搜索结果行播放/打开播放页。
        _ = RunLoop.current.run(until: Date().addingTimeInterval(0.8))
        XCTAssertFalse(app.buttons["player.close"].exists, "点搜索结果心形不应触发行播放/打开播放页")

        openFavorites()
        XCTAssertTrue(row("favorites.row", containing: "晴天").waitForExistence(timeout: 10),
                      "搜索结果收藏后没进收藏页")
    }

    // MARK: - U51：大标题「我的收藏」+ 96 渐变头图内「我喜欢的音乐」+ 首数

    func testHeaderShowsMyFavoritesBanner() {
        openFavorites()
        let title = app.staticTexts["screen.favorites"]
        XCTAssertTrue(title.waitForExistence(timeout: 10), "收藏页没有标题 screen.favorites")
        XCTAssertEqual(title.label, "我的收藏", "大标题应为「我的收藏」")
        XCTAssertTrue(app.staticTexts["favorites.banner.title"].waitForExistence(timeout: 8),
                      "头图内没有「我喜欢的音乐」")
        XCTAssertEqual(app.staticTexts["favorites.banner.title"].label, "我喜欢的音乐")
        let count = app.staticTexts["favorites.count"]
        XCTAssertTrue(count.waitForExistence(timeout: 8), "头图没有首数 favorites.count")
        XCTAssertTrue(count.label.contains("首"), "首数文案不对：\(count.label)")
        XCTAssertTrue(app.buttons["favorites.playAll"].exists, "头图缺「播放全部」")
        XCTAssertTrue(app.buttons["favorites.shuffle"].exists, "头图缺「随机」")
        XCTAssertTrue(app.buttons["favorites.locate"].exists, "头图缺「定位」")
        XCTAssertTrue(app.textFields["favorites.search"].exists || element("favorites.search").exists,
                      "头图缺本页搜索")
    }

    // MARK: - P6：点行自动开播放页（收藏 / 搜索；旧版 LibraryView/SearchTabView 同款）

    func testTappingFavoriteRowAutoOpensPlayer() {
        openPlayer()
        let heart = app.buttons["player.favorite"]
        XCTAssertTrue(heart.waitForExistence(timeout: 10), "播放页没有收藏心形")
        setFavorite(heart, on: true)
        closePlayer()
        openFavorites()
        let favRow = row("favorites.row", containing: "晴天")
        XCTAssertTrue(favRow.waitForExistence(timeout: 10), "收藏页没有晴天行")
        favRow.tap()
        XCTAssertTrue(app.buttons["player.close"].waitForExistence(timeout: 12),
                      "点收藏行应自动打开播放页（P6）")
        let title = element("player.title")
        XCTAssertTrue(title.waitForExistence(timeout: 8), "播放页没有标题 player.title")
        XCTAssertTrue(waitUntil(timeout: 8) { title.label == "晴天" },
                      "播放页当前曲应为「晴天」，实际：\(title.label)")
        closePlayer()
    }

    func testTappingSearchResultRowAutoOpensPlayer() {
        app.buttons["tab.discover"].tap()
        let entry = app.buttons["search.entry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "发现页没有搜索入口")
        entry.tap()
        let field = app.textFields["search.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "搜索页没有输入框")
        field.tap()
        field.typeText("demo")
        app.buttons["search.submit"].tap()
        let searchRow = app.buttons["search.result.row"].firstMatch
        XCTAssertTrue(searchRow.waitForExistence(timeout: 15), "离线演示搜索没有结果")
        searchRow.tap()
        XCTAssertTrue(app.buttons["player.close"].waitForExistence(timeout: 12),
                      "点搜索结果行应自动打开播放页（P6）")
        let title = element("player.title")
        XCTAssertTrue(title.waitForExistence(timeout: 8), "播放页没有标题 player.title")
        XCTAssertTrue(waitUntil(timeout: 8) { title.label == "晴天" },
                      "播放页当前曲应为所点搜索结果「晴天」，实际：\(title.label)")
        closePlayer()
    }

    // MARK: - 杀进程保留（FR-FAV-008）

    func testFavoritesSurviveRelaunch() {
        openPlayer()
        let heart = app.buttons["player.favorite"]
        XCTAssertTrue(heart.waitForExistence(timeout: 10), "播放页没有收藏心形")
        setFavorite(heart, on: true)

        app.terminate()
        app.launch()

        openFavorites()
        XCTAssertTrue(row("favorites.row", containing: "晴天").waitForExistence(timeout: 10),
                      "杀进程重开后收藏丢了")
    }

    // MARK: - U53：定位（旧版 SongLocator：不在可见列 → 底部 Toast 1.8s）

    func testLocateToastWhenFilteredOut() {
        openPlayer()
        let heart = app.buttons["player.favorite"]
        XCTAssertTrue(heart.waitForExistence(timeout: 10), "播放页没有收藏心形")
        setFavorite(heart, on: true)
        closePlayer()
        openFavorites()
        let field = app.textFields["favorites.search"]
        XCTAssertTrue(field.waitForExistence(timeout: 8), "收藏页没有本页搜索")
        field.tap()
        field.typeText("zzzz")
        let locate = app.buttons["favorites.locate"]
        XCTAssertTrue(locate.waitForExistence(timeout: 5), "收藏页没有定位按钮")
        locate.tap()
        // Toast 只停 1.8s：不要先 waitForExistence 再读 label（慢机上两次快照间隔跨过消失点会抛
        // No matches found）；用一条谓词查询「存在且文案对」在同一个快照里判定。
        let toast = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == %@ AND label CONTAINS %@",
                        "toast", "不在这个列表里")).firstMatch
        XCTAssertTrue(toast.waitForExistence(timeout: 5),
                      "定位被搜索挡住时没有 Toast（或文案不含「不在这个列表里」）")
    }

    // MARK: - 最近播放（FR-FAV-004）

    func testRecentPlaysRecordsCurrentSong() {
        app.buttons["tab.discover"].tap()
        let entry = app.buttons["recent.entry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "发现页没有最近播放入口")
        entry.tap()
        XCTAssertTrue(row("recent.row", containing: "晴天").waitForExistence(timeout: 20),
                      "最近播放没有记录刚起播的歌")
    }

    // MARK: - U29：最近播放行心形常显 + 与收藏态一致

    func testRecentRowHeartsShowFavoriteState() {
        openPlayer()
        let heart = app.buttons["player.favorite"]
        XCTAssertTrue(heart.waitForExistence(timeout: 10), "播放页没有收藏心形")
        setFavorite(heart, on: true)
        closePlayer()
        app.buttons["tab.discover"].tap()
        let entry = app.buttons["recent.entry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "发现页没有最近播放入口")
        entry.tap()
        let recentHeart = app.buttons.matching(identifier: "recent.row.favorite").firstMatch
        XCTAssertTrue(recentHeart.waitForExistence(timeout: 10), "最近播放行没有心形（U29）")
        XCTAssertEqual(recentHeart.label, "已收藏", "最近播放行心形应与收藏态一致")
    }

    // MARK: - 空态（FR-FAV-002）

    func testEmptyFavoritesShowsGuidance() {
        openFavorites()
        var guardCount = 0
        while app.buttons.matching(identifier: "favorites.row.favorite").firstMatch.exists,
              guardCount < 12 {
            let heart = app.buttons.matching(identifier: "favorites.row.favorite").firstMatch
            if heart.isHittable {
                heart.tap()
            } else {
                break
            }
            guardCount += 1
            _ = waitUntil(timeout: 3) {
                !app.buttons.matching(identifier: "favorites.row.favorite").firstMatch.exists
            }
        }
        XCTAssertTrue(element("favorites.empty").waitForExistence(timeout: 5),
                      "收藏为空时没有引导文案")
    }

    // MARK: - 帮助方法

    private func openPlayer() {
        let mini = app.buttons["player.mini"]
        XCTAssertTrue(mini.waitForExistence(timeout: 20), "演示迷你播放条没出现")
        mini.tap()
        if !app.buttons["player.close"].waitForExistence(timeout: 6) {
            mini.tap()
        }
        XCTAssertTrue(app.buttons["player.close"].waitForExistence(timeout: 8), "播放页没打开")
    }

    private func closePlayer() {
        let close = app.buttons["player.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5), "没有收起按钮")
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout: 8), "播放页没关掉")
    }

    private func openFavorites() {
        let tab = app.buttons["tab.favorites"]
        XCTAssertTrue(tab.waitForExistence(timeout: 5), "没有收藏 Tab")
        tab.tap()
    }

    private func setFavorite(_ heart: XCUIElement, on: Bool) {
        let target = on ? "已收藏" : "收藏"
        var attempts = 0
        while heart.label != target, attempts < 4 {
            heart.tap()
            _ = waitUntil(timeout: 5) { heart.label == target }
            attempts += 1
        }
        XCTAssertEqual(heart.label, target, "心形没有切到期望状态")
    }

    private func row(_ identifier: String, containing text: String) -> XCUIElement {
        let predicate = NSPredicate(format: "identifier == %@ AND label CONTAINS %@",
                                    identifier, text)
        return app.descendants(matching: .any).matching(predicate).firstMatch
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() {
                return true
            }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return condition()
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

/// U52：收藏页滚动位置记忆（旧版 `LibraryView` 的 `favorites.scroll.anchor`）。
/// 用 DEBUG + JZ_DEMO 测试缝（`JZ_DEMO_FAVORITES_RESET/SEED`）铺 30 首演示收藏，页面结构/滚动行为都走产品路径；
/// tearDown 用 RESET 把演示收藏清掉，避免污染其它用例。
final class FavoritesScrollMemoryUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        super.setUp()
        app = launch(reset: true, seed: 30)
    }

    override func tearDown() {
        app?.terminate()
        app = nil
        // 清掉本用例的 30 首种子收藏（失败也要清，避免后续用例看到 30 条收藏）。
        let cleanup = launch(reset: true, seed: nil)
        cleanup.buttons["tab.favorites"].tap()
        let count = cleanup.staticTexts["favorites.count"]
        _ = count.waitForExistence(timeout: 15)
        _ = waitUntil(timeout: 15) { count.exists && count.label.contains("0 首") }
        cleanup.terminate()
        super.tearDown()
    }

    func testFavoritesRestoresScrollAnchorAfterTabSwitch() {
        app.buttons["tab.favorites"].tap()
        let count = app.staticTexts["favorites.count"]
        XCTAssertTrue(count.waitForExistence(timeout: 15), "收藏页没有首数")
        XCTAssertTrue(waitUntil(timeout: 15) { count.exists && count.label.contains("30 首") },
                      "演示收藏未就绪（应 30 首），实际：\(count.exists ? count.label : "不存在")")
        XCTAssertTrue(app.buttons["favorites.row"].firstMatch.waitForExistence(timeout: 10),
                      "收藏行没渲染")

        // M8-6 T1：30 首种子行 → 行总高/行距都是 80（收藏页 ScrollView 不再 72、List 不再 94）。
        let favRows = app.buttons.matching(identifier: "favorites.row")
        let firstFav = favRows.element(boundBy: 0)
        let secondFav = favRows.element(boundBy: 1)
        XCTAssertTrue(secondFav.waitForExistence(timeout: 8), "收藏页种子行不足 2 行")
        XCTAssertEqual(firstFav.frame.height, 80, accuracy: 1,
                       "收藏页标准行总高应为 80，实际 \(firstFav.frame.height)")
        XCTAssertEqual(secondFav.frame.minY - firstFav.frame.minY, 80, accuracy: 1,
                       "收藏页行距应为 80，实际 \(secondFav.frame.minY - firstFav.frame.minY)")

        guard let initialTop = topVisibleRowLabel() else {
            XCTFail("找不到可见收藏行")
            return
        }
        // 多划几屏，让最上面那首彻底离开视野。
        for _ in 0..<3 {
            app.swipeUp()
        }
        XCTAssertTrue(waitUntil(timeout: 6) {
            guard let current = self.topVisibleRowLabel() else { return false }
            return current != initialTop
        }, "上滑后顶部收藏行没有变化（列表未滚动）")
        guard let scrolledTop = topVisibleRowLabel() else {
            XCTFail("上滑后找不到可见收藏行")
            return
        }
        XCTAssertFalse(row(containing: initialTop).isHittable,
                       "上滑后第一首仍在可点区域（滚动距离不足）")

        app.buttons["tab.discover"].tap()
        XCTAssertTrue(app.staticTexts["screen.discover"].waitForExistence(timeout: 10), "没切到发现页")
        app.buttons["tab.favorites"].tap()
        XCTAssertTrue(count.waitForExistence(timeout: 10), "切回收藏页失败")
        XCTAssertTrue(waitUntil(timeout: 10) {
            self.row(containing: scrolledTop).exists && self.row(containing: scrolledTop).isHittable
        }, "切回收藏页后没有恢复滚动位置（应能看到「\(scrolledTop)」）")
        XCTAssertFalse(row(containing: initialTop).isHittable,
                       "切回收藏页后滚回了顶部（第一首又出现在可点区域）")
        XCTAssertEqual(topVisibleRowLabel(), scrolledTop,
                       "切回收藏页后的顶部行不是上次停留的位置")
    }

    // MARK: - 帮助方法

    private func launch(reset: Bool, seed: Int?) -> XCUIApplication {
        let running = XCUIApplication()
        running.launchEnvironment["JZ_DEMO"] = "1"
        running.launchEnvironment["JZ_SKIP_SPLASH"] = "1"
        if reset { running.launchEnvironment["JZ_DEMO_FAVORITES_RESET"] = "1" }
        if let seed { running.launchEnvironment["JZ_DEMO_FAVORITES_SEED"] = String(seed) }
        running.launch()
        XCTAssertTrue(running.wait(for: .runningForeground, timeout: 20), "App 没在前台启动")
        return running
    }

    private func row(containing text: String) -> XCUIElement {
        let predicate = NSPredicate(format: "identifier == %@ AND label CONTAINS %@",
                                    "favorites.row", text)
        return app.descendants(matching: .any).matching(predicate).firstMatch
    }

    /// 列表可见区最上面那一行：以搜索框底边为列表顶边，取可点且整行未越过顶边的最上面一行。
    private func topVisibleRowLabel() -> String? {
        let search = app.textFields["favorites.search"]
        let listTop = search.exists ? search.frame.maxY : CGFloat(0)
        let rows = app.buttons.matching(identifier: "favorites.row").allElementsBoundByIndex
            .filter { $0.exists && $0.isHittable && $0.frame.minY >= listTop - 1 }
            .sorted { $0.frame.minY < $1.frame.minY }
        return rows.first?.label
    }

    private func waitUntil(timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return condition()
    }
}
