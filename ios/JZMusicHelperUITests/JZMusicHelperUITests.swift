import XCTest

/// 模拟器上的「用户完整走一遍」：启动、五个 Tab、滚动、搜索（联想/空态/结果）、
/// 播放/暂停/下一首/队列/歌词、收藏往返、设置主题与开关、快速切 Tab、侧边栏、
/// 迷你播放条、后台恢复。每步截图；网络类步骤拿不到数据时记 skip，
/// 不把「接口慢」误判成 App bug。
///
/// 定位优先用 accessibilityIdentifier，文案兜底——改文案不该把走查弄挂。
final class JZMusicHelperUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    // MARK: - 01 启动 + 五 Tab

    func test01LaunchAndAllTabs() throws {
        let app = launchApp()
        guard tab(app, "tab-discover", "发现").waitForExistence(timeout: 25) else {
            XCTFail("启动后没看到 TabBar")
            shot(app, "01-launch-missing-tabbar")
            return
        }
        shot(app, "01-launch")

        for (name, id) in [("收藏", "tab-favorites"), ("识曲", "tab-recognize"),
                           ("下载", "tab-downloads"), ("设置", "tab-settings"),
                           ("发现", "tab-discover")] {
            let button = tab(app, id, name)
            guard button.waitForExistence(timeout: 8) else {
                XCTFail("找不到 Tab \(name)")
                continue
            }
            tapElement(button)
            sleep(2)
            shot(app, "02-tab-\(id)")
        }
        XCTAssertEqual(app.state, .runningForeground, "切完五个 Tab 后 App 没在前台")
    }

    // MARK: - 02 每个 Tab 滚动

    func test02ScrollEveryTab() throws {
        let app = launchApp()
        guard tab(app, "tab-discover", "发现").waitForExistence(timeout: 25) else {
            XCTFail("启动后没看到 TabBar")
            return
        }
        for (name, id) in [("发现", "tab-discover"), ("收藏", "tab-favorites"),
                           ("识曲", "tab-recognize"), ("下载", "tab-downloads"),
                           ("设置", "tab-settings")] {
            let button = tab(app, id, name)
            guard button.waitForExistence(timeout: 8) else { continue }
            tapElement(button)
            sleep(2)
            app.swipeUp()
            app.swipeUp()
            sleep(1)
            shot(app, "03-scroll-\(id)")
        }
        XCTAssertEqual(app.state, .runningForeground, "滚动后 App 没在前台")
    }

    // MARK: - 03 空搜索

    func test03EmptySearch() throws {
        let app = launchApp()
        guard focusSearch(app) else { throw XCTSkip("找不到搜索框") }
        app.typeText("zzzzzzzz")
        submitSearch(app)
        sleep(6)
        shot(app, "04-empty-search")
        XCTAssertEqual(app.state, .runningForeground, "空搜索结果把 App 弄没了")
    }

    // MARK: - 04 搜索 → 播放 → 暂停 → 下一首 → 队列 → 歌词 → 关闭

    func test04SearchPlayPauseNext() throws {
        let app = launchApp()
        guard focusSearch(app) else { throw XCTSkip("找不到搜索框") }
        app.typeText("晴")
        sleep(2)
        shot(app, "04b-suggest")
        app.typeText("天")
        submitSearch(app)
        sleep(4)
        shot(app, "05-search-results")

        let row = firstRow(app, contains: "晴天")
        if let row {
            XCTAssertTrue(row.label.range(of: "\\d+:\\d{2}", options: .regularExpression) != nil,
                          "结果行没有时长：\(row.label)")
        }
        guard let row else { throw XCTSkip("搜索没有返回结果（模拟器网络 / 曲库接口）") }
        row.tap()
        sleep(4)
        shot(app, "06-player")

        let pause = playerToggle(app)
        if pause.waitForExistence(timeout: 15) {
            tapElement(pause)
            sleep(1)
            shot(app, "07-paused")
            tapElement(pause)
            sleep(1)
        } else {
            shot(app, "07-player-not-opened")
        }

        let next = tab(app, "player-next", "下一首")
        if next.exists {
            tapElement(next)
            sleep(3)
            shot(app, "08-next")
        }

        if app.buttons["播放列表"].exists {
            tapElement(app.buttons["播放列表"])
            sleep(2)
            shot(app, "08b-queue")
            app.swipeDown()
            sleep(1)
        }

        if app.buttons["看歌词"].exists {
            tapElement(app.buttons["看歌词"])
            sleep(2)
            shot(app, "08c-lyrics")
            if app.buttons["回到封面"].exists {
                tapElement(app.buttons["回到封面"])
                sleep(1)
            }
        }

        let close = app.buttons["收起播放页"]
        if close.exists {
            tapElement(close)
        } else {
            app.swipeDown()
            app.swipeDown()
        }
        sleep(2)
        shot(app, "09-player-closed")
        XCTAssertEqual(app.state, .runningForeground, "播放页关闭后 App 没在前台")
    }

    // MARK: - 05 收藏往返（点收藏 → 收藏页 → 取消收藏）

    func test05FavoriteRoundTrip() throws {
        let app = launchApp()
        guard focusSearch(app) else { throw XCTSkip("找不到搜索框") }
        app.typeText("晴天")
        submitSearch(app)
        sleep(4)

        let fav = app.buttons["favorite-toggle"].firstMatch
        guard fav.waitForExistence(timeout: 15) else { throw XCTSkip("没有可收藏的行（搜索结果为空）") }
        fav.tap()
        sleep(2)
        shot(app, "10-favorited")

        let favoritesTab = tab(app, "tab-favorites", "收藏")
        guard favoritesTab.waitForExistence(timeout: 8) else {
            XCTFail("找不到收藏 Tab")
            return
        }
        tapElement(favoritesTab)
        sleep(2)
        shot(app, "11-favorites-tab")

        let unfav = app.buttons["favorite-toggle"].firstMatch
        if unfav.waitForExistence(timeout: 5) {
            unfav.tap()
            sleep(1)
            shot(app, "12-unfavorited")
        }
    }

    // MARK: - 06 设置：外观三种模式 + 车载开关

    func test06SettingsAppearance() throws {
        let app = launchApp()
        let settingsTab = tab(app, "tab-settings", "设置")
        guard settingsTab.waitForExistence(timeout: 25) else {
            XCTFail("找不到设置 Tab")
            return
        }
        tapElement(settingsTab)
        sleep(2)
        shot(app, "13-settings")

        let picker = app.segmentedControls["appearance-picker"].exists
            ? app.segmentedControls["appearance-picker"]
            : app.segmentedControls.firstMatch
        guard picker.waitForExistence(timeout: 8) else { throw XCTSkip("找不到外观选择器") }

        if picker.buttons["深色"].exists {
            picker.buttons["深色"].tap()
            sleep(2)
            shot(app, "14-dark")
        }
        if picker.buttons["浅色"].exists {
            picker.buttons["浅色"].tap()
            sleep(2)
            shot(app, "15-light")
        }
        if picker.buttons["跟随系统"].exists {
            picker.buttons["跟随系统"].tap()
            sleep(1)
        }

        let carToggle = app.switches["车载自动播放"]
        if carToggle.exists {
            carToggle.tap()
            sleep(1)
            shot(app, "15b-toggle-off")
            carToggle.tap()
            sleep(1)
        }
        XCTAssertEqual(app.state, .runningForeground, "切主题后 App 没在前台")
    }

    // MARK: - 07 快速切 Tab（压测转场 + 按需构建）

    func test07RapidTabSwitches() throws {
        let app = launchApp()
        guard tab(app, "tab-discover", "发现").waitForExistence(timeout: 25) else {
            XCTFail("TabBar 没出现")
            shot(app, "16-rapid-tabs-missing")
            return
        }
        let tabs = [("收藏", "tab-favorites"), ("识曲", "tab-recognize"),
                    ("下载", "tab-downloads"), ("设置", "tab-settings"),
                    ("发现", "tab-discover")]
        for _ in 0..<3 {
            for (name, id) in tabs {
                let button = tab(app, id, name)
                if button.exists { tapElement(button) }
            }
        }
        sleep(3)
        shot(app, "16-rapid-tabs")
        XCTAssertEqual(app.state, .runningForeground, "快速切 Tab 后 App 没在前台")
    }

    // MARK: - 08 后台恢复

    func test08BackgroundResume() throws {
        let app = launchApp()
        guard tab(app, "tab-discover", "发现").waitForExistence(timeout: 25) else {
            XCTFail("启动后没看到 TabBar")
            return
        }
        XCUIDevice.shared.press(.home)
        sleep(3)
        app.activate()
        sleep(3)
        shot(app, "17-resume")
        XCTAssertEqual(app.state, .runningForeground, "回前台失败")
    }

    // MARK: - 09 侧边栏

    func test09Sidebar() throws {
        let app = launchApp()
        let menu = app.buttons["打开侧边栏"]
        guard menu.waitForExistence(timeout: 15) else { throw XCTSkip("找不到侧边栏入口") }
        tapElement(menu)
        sleep(2)
        shot(app, "18-sidebar")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        sleep(1)
        shot(app, "18b-sidebar-closed")
        XCTAssertEqual(app.state, .runningForeground, "侧边栏开关后 App 没在前台")
    }

    // MARK: - 10 迷你播放条

    func test10MiniPlayer() throws {
        let app = launchApp()
        guard focusSearch(app) else { throw XCTSkip("找不到搜索框") }
        app.typeText("晴天")
        submitSearch(app)
        sleep(4)
        guard let row = firstRow(app, contains: "晴天") else {
            throw XCTSkip("搜索没有返回结果（模拟器网络 / 曲库接口）")
        }
        row.tap()
        sleep(4)
        let close = app.buttons["收起播放页"]
        if close.exists {
            tapElement(close)
        } else {
            app.swipeDown()
            app.swipeDown()
        }
        sleep(2)

        let mini = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH '正在播放'")
        ).firstMatch
        guard mini.waitForExistence(timeout: 12) else {
            XCTFail("播放后没有迷你播放条")
            shot(app, "19-mini-player-missing")
            return
        }
        shot(app, "19-mini-player")
        mini.tap()
        sleep(2)
        shot(app, "20-player-from-mini")
    }

    // MARK: - helpers

    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launch()
        if !app.wait(for: .runningForeground, timeout: 25) {
            app.activate()
            _ = app.wait(for: .runningForeground, timeout: 15)
        }
        sleep(2)
        // App 会记住上次的 Tab；每个用例先回发现页，保证从同一入口开始（否则搜索/侧边栏找不到）。
        let discover = tab(app, "tab-discover", "发现")
        if discover.exists { tapElement(discover) }
        sleep(2)
        return app
    }

    /// 自定义 TabBar 的按钮常报 AXScrollToVisible 失败；坐标点击绕过它（手指点击本来就不需要滚动）。
    private func tapElement(_ element: XCUIElement) {
        guard element.exists else { return }
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    /// Tab 按钮：identifier 优先，找不到退回中文 label（自定义 TabBar 的两个入口）。
    private func tab(_ app: XCUIApplication, _ id: String, _ label: String) -> XCUIElement {
        let byId = app.buttons[id]
        if byId.waitForExistence(timeout: 3) { return byId }
        return app.buttons[label].firstMatch
    }

    /// 播放页的播放/暂停按钮：identifier 优先，label 兜底（初始状态可能是「播放」）。
    private func playerToggle(_ app: XCUIApplication) -> XCUIElement {
        let byId = app.buttons["player-playpause"]
        if byId.waitForExistence(timeout: 3) { return byId }
        if app.buttons["暂停"].exists { return app.buttons["暂停"] }
        return app.buttons["播放"]
    }

    @discardableResult
    private func focusSearch(_ app: XCUIApplication) -> Bool {
        if let field = visibleSearchField(app) {
            field.tap()
            return true
        }
        // 发现页的搜索入口是 NavigationLink（label 与搜索框同名），点进去才有 TextField。
        let entry = app.buttons["搜索歌曲、歌手、专辑"].firstMatch
        if entry.waitForExistence(timeout: 8) {
            entry.tap()
            sleep(2)
        }
        if let field = visibleSearchField(app) {
            field.tap()
            return true
        }
        return false
    }

    private func visibleSearchField(_ app: XCUIApplication) -> XCUIElement? {
        for element in [app.textFields["search-field"],
                        app.textFields["搜索歌曲、歌手、专辑"],
                        app.textFields["搜索关键词"]] {
            if element.exists { return element }
        }
        return nil
    }

    private func submitSearch(_ app: XCUIApplication) {
        // 键盘上的 Search / return 按钮在模拟器上会报 AXScrollToVisible 失败，直接敲回车最稳。
        app.typeText("\n")
    }

    /// 结果行：SongRow 合并成一个可访问元素，label 形如「晴天，周杰伦，4:29」
    private func firstRow(_ app: XCUIApplication, contains text: String) -> XCUIElement? {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        for type in [XCUIElement.ElementType.button, .cell, .other, .staticText] {
            let match = app.descendants(matching: type).matching(predicate).firstMatch
            if match.waitForExistence(timeout: 8) { return match }
        }
        return nil
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let att = XCTAttachment(screenshot: app.screenshot())
        att.name = name
        att.lifetime = .keepAlways
        add(att)
    }
}

