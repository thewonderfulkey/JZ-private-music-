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
        XCTAssertTrue(row("favorites.row", containing: "晴天").waitForExistence(timeout: 10),
                      "收藏页没有刚收藏的歌")

        let listHeart = app.buttons.matching(identifier: "favorites.row.favorite").firstMatch
        XCTAssertTrue(listHeart.waitForExistence(timeout: 5), "收藏页行没有心形")
        listHeart.tap()
        XCTAssertTrue(row("favorites.row", containing: "晴天").waitForNonExistence(timeout: 10),
                      "取消收藏后收藏页还有这首")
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

        let heart = app.buttons["search.result.favorite"].firstMatch
        XCTAssertTrue(heart.waitForExistence(timeout: 5), "搜索结果行没有心形")
        setFavorite(heart, on: true)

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
        let toast = element("toast")
        XCTAssertTrue(toast.waitForExistence(timeout: 5), "定位被搜索挡住时没有 Toast")
        XCTAssertTrue(toast.label.contains("不在这个列表里"),
                      "定位失败 Toast 文案不对：\(toast.label)")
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
