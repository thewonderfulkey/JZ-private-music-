import XCTest

final class PlayerUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["JZ_DEMO"] = "1"
        app.launch()
    }

    func testEveryPanelOpens() {
        openPlayer()
        attachScreen("player-cover")

        let queueButton = app.buttons["player.showQueue"]
        XCTAssertTrue(queueButton.waitForExistence(timeout: 5), "没有播放列表按钮")
        queueButton.tap()
        XCTAssertTrue(element("sheet.queue").waitForExistence(timeout: 10), "队列弹层没打开")
        closeSheet("sheet.queue.close")
        XCTAssertTrue(waitForDisappear("sheet.queue"), "队列弹层没关掉")

        openMore()
        tapMoreRow("sheet.more.source")
        XCTAssertTrue(element("sheet.source").waitForExistence(timeout: 10), "音源弹层没打开")
        closeSheet("sheet.source.close")
        XCTAssertTrue(waitForDisappear("sheet.source"), "音源弹层没关掉")

        openMore()
        tapMoreRow("sheet.more.download")
        XCTAssertTrue(element("sheet.download").waitForExistence(timeout: 10), "下载弹层没打开")
        closeSheet("sheet.download.close")
        XCTAssertTrue(waitForDisappear("sheet.download"), "下载弹层没关掉")

        openMore()
        closeSheet("sheet.more.close")
        XCTAssertTrue(waitForDisappear("sheet.more"), "更多弹层没关掉")
    }

    func testLyricsLineSeekAndBackToCurrent() {
        openPlayer()
        enterLyrics()
        attachScreen("player-lyrics")

        let position = app.staticTexts["player.position"]
        XCTAssertTrue(position.waitForExistence(timeout: 5), "没有位置文本")
        let before = position.label

        let line = element("player.lyricLine.2")
        XCTAssertTrue(line.waitForExistence(timeout: 10), "演示歌词不足 3 行")
        if line.isHittable {
            line.tap()
        } else {
            app.swipeUp()
            line.tap()
        }
        XCTAssertTrue(waitForLabelChange(position, from: before, timeout: 10),
                      "点第 3 行后位置文本没变化")

        app.swipeUp()
        XCTAssertTrue(element("player.lyrics.back").waitForExistence(timeout: 5),
                      "滚开后没有「回到当前」")
    }

    func testOffsetButtonsChangeOffset() {
        openPlayer()
        enterLyrics()

        let offset = app.staticTexts["player.lyrics.offset"]
        XCTAssertTrue(offset.waitForExistence(timeout: 5), "没有偏移文本")

        let before = offset.label
        tap("player.lyrics.offsetPlus")
        XCTAssertTrue(waitForLabelChange(offset, from: before, timeout: 5), "偏移 + 后没变化")

        tap("player.lyrics.offsetMinus")
        tap("player.lyrics.offsetReset")
        XCTAssertTrue(waitForLabel(offset, equalTo: "偏移 0ms", timeout: 5), "归零后偏移不是 0")
        XCTAssertTrue(element("player.lyrics").exists, "点完偏移后歌词面板不见了")
    }

    func testDownloadSheetShowsThreeTiers() {
        openPlayer()
        openMore()
        tapMoreRow("sheet.more.download")
        XCTAssertTrue(element("sheet.download").waitForExistence(timeout: 10), "下载弹层没打开")
        for tier in ["standard", "high", "lossless"] {
            XCTAssertTrue(app.buttons["sheet.download.tier.\(tier)"].waitForExistence(timeout: 5),
                          "下载弹层缺少档位：\(tier)")
        }
    }

    private func openPlayer() {
        if playerIsOpen() {
            return
        }
        let mini = app.buttons["player.mini"]
        XCTAssertTrue(mini.waitForExistence(timeout: 20), "演示迷你播放条没出现")
        mini.tap()
        if !playerIsOpen(timeout: 6) {
            mini.tap()
        }
        if !playerIsOpen(timeout: 8) {
            print("APP TREE AFTER TAPPING MINI:\n\(app.debugDescription)")
        }
        XCTAssertTrue(playerIsOpen(timeout: 2), "播放页没打开")
    }

    private func playerIsOpen(timeout: TimeInterval = 0) -> Bool {
        if app.buttons["player.close"].waitForExistence(timeout: timeout) {
            return true
        }
        return element("player.title").exists
    }

    private func enterLyrics() {
        let cover = element("player.cover")
        XCTAssertTrue(cover.waitForExistence(timeout: 5), "没有封面")
        cover.tap()
        XCTAssertTrue(element("player.lyrics").waitForExistence(timeout: 10), "点封面后没有歌词面板")
    }

    private func openMore() {
        let button = app.buttons["player.more"]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "没有更多按钮")
        button.tap()
        XCTAssertTrue(element("sheet.more").waitForExistence(timeout: 10), "更多弹层没打开")
    }

    private func tapMoreRow(_ identifier: String) {
        let row = element(identifier)
        XCTAssertTrue(row.waitForExistence(timeout: 5), "更多弹层缺少：\(identifier)")
        row.tap()
    }

    private func closeSheet(_ identifier: String) {
        let button = app.buttons[identifier]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "没有关闭按钮：\(identifier)")
        button.tap()
        settle()
    }

    private func settle() {
        _ = RunLoop.current.run(until: Date().addingTimeInterval(0.5))
    }

    /// M4 证据：把当前屏幕作为附件留在 xcresult 里，CI 用 xcresulttool 导出成 PNG。
    private func attachScreen(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func tap(_ identifier: String) {
        let button = element(identifier)
        XCTAssertTrue(button.waitForExistence(timeout: 5), "找不到按钮：\(identifier)")
        button.tap()
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func waitForDisappear(_ identifier: String) -> Bool {
        waitUntil { !element(identifier).exists }
    }

    private func waitForLabelChange(_ element: XCUIElement, from old: String,
                                    timeout: TimeInterval) -> Bool {
        waitUntil(timeout: timeout) { element.exists && element.label != old }
    }

    private func waitForLabel(_ element: XCUIElement, equalTo expected: String,
                              timeout: TimeInterval) -> Bool {
        waitUntil(timeout: timeout) { element.exists && element.label == expected }
    }

    private func waitUntil(timeout: TimeInterval = 5,
                           _ condition: () -> Bool) -> Bool {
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
