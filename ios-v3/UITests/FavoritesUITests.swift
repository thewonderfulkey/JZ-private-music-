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


    // MARK: - 杀进程保留（FR-FAV-008）


    // MARK: - U53：定位（旧版 SongLocator：不在可见列 → 底部 Toast 1.8s）


    // MARK: - 最近播放（FR-FAV-004）


    // MARK: - U29：最近播放行心形常显 + 与收藏态一致


    // MARK: - 空态（FR-FAV-002）


    // MARK: - T54/R5：收藏页头部收起后仍保留唯一的页面标识 screen.favorites

    func testFavoritesHeaderKeepsPageIdentifierWhenCollapsed() {
        app.terminate()
        app.launchEnvironment["JZ_DEMO"] = "1"
        app.launchEnvironment["JZ_SKIP_SPLASH"] = "1"
        app.launchEnvironment["JZ_DEMO_FAVORITES_RESET"] = "1"
        app.launchEnvironment["JZ_DEMO_FAVORITES_SEED"] = "30"
        app.launch()
        openFavorites()

        XCTAssertTrue(app.staticTexts["screen.favorites"].waitForExistence(timeout: 15),
                      "展开态没有 screen.favorites")
        XCTAssertTrue(app.staticTexts["favorites.banner.title"].waitForExistence(timeout: 10),
                      "展开态没有 favorites.banner.title")
        XCTAssertTrue(element("favorites.row").waitForExistence(timeout: 15),
                      "演示收藏行未加载")

        let frame = app.frame
        let start = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.midX, dy: frame.height * 0.72))
        let end = start.withOffset(CGVector(dx: 0, dy: -260))
        for _ in 0..<3 {
            start.press(forDuration: 0.1, thenDragTo: end,
                        withVelocity: XCUIGestureVelocity(180), thenHoldForDuration: 0.2)
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        }

        XCTAssertTrue(waitUntil(timeout: 6) { self.element("screen.favorites").exists },
                      "收缩后 screen.favorites 仍应存在")
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "screen.favorites").count, 1,
                       "收缩后 screen.favorites 应唯一")
        XCTAssertTrue(element("favorites.banner.title").exists,
                      "收缩后 favorites.banner.title 仍应存在")
        XCTAssertTrue(element("favorites.count").exists,
                      "收缩后 favorites.count 仍应存在")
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

