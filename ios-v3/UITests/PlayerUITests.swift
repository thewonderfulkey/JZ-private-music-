import XCTest
import CoreGraphics

final class PlayerUITests: XCTestCase {
    private var app: XCUIApplication!
    private var needsFontRestore = false

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["JZ_DEMO"] = "1"
        app.launchEnvironment["JZ_SKIP_SPLASH"] = "1"
        app.launch()
    }

    override func tearDown() {
        if needsFontRestore {
            restoreDefaultFont()
        }
        needsFontRestore = false
        app = nil
        super.tearDown()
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

    /// T81：播放页封面下曲风胶囊 → 编辑并锁定；音源详情承接技术事实与曲风编辑入口。
    func testGenreChipAndSourceDetails() {
        openPlayer()
        let genre = app.buttons["player.genre"]
        XCTAssertTrue(genre.waitForExistence(timeout: 8), "播放页缺曲风胶囊")
        XCTAssertTrue(genre.label.hasPrefix("曲风："), "曲风胶囊缺无障碍标签：\(genre.label)")
        genre.tap()
        XCTAssertTrue(element("sheet.genre").waitForExistence(timeout: 10), "曲风编辑没打开")
        let option = app.buttons["sheet.genre.option.流行"]
        XCTAssertTrue(option.waitForExistence(timeout: 5), "曲风受控词表缺「流行」")
        if !option.isSelected { option.tap() }
        XCTAssertTrue(app.buttons["sheet.genre.save"].isEnabled, "选中后保存应可用")
        app.buttons["sheet.genre.save"].tap()
        XCTAssertTrue(waitForDisappear("sheet.genre"), "曲风编辑没关掉")
        let chip = element("player.genre")
        XCTAssertTrue(chip.waitForExistence(timeout: 5))
        XCTAssertTrue(waitUntil(timeout: 10) { chip.label.contains("流行") },
                      "保存后播放页曲风没刷新：\(chip.label)")

        openMore()
        tapMoreRow("sheet.more.source")
        XCTAssertTrue(element("sheet.source").waitForExistence(timeout: 10), "音源弹层没打开")
        XCTAssertTrue(element("sheet.source.platform").waitForExistence(timeout: 5), "音源详情缺来源平台")
        XCTAssertTrue(element("sheet.source.quality").waitForExistence(timeout: 5), "音源详情缺品质")
        XCTAssertTrue(element("sheet.source.downloaded").waitForExistence(timeout: 5), "音源详情缺下载状态")
        XCTAssertTrue(element("sheet.source.genre").waitForExistence(timeout: 5), "音源详情缺曲风")
        element("sheet.source.genre.edit").tap()
        XCTAssertTrue(element("sheet.genre").waitForExistence(timeout: 10), "音源详情里的编辑曲风没打开")
        closeSheet("sheet.genre.close")
        XCTAssertTrue(waitForDisappear("sheet.genre"), "曲风编辑没关掉")
        closeSheet("sheet.source.close")
        XCTAssertTrue(waitForDisappear("sheet.source"), "音源弹层没关掉")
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
        // 滚动后先等过刹车冷却窗口，再走「聚焦 → 再点 seek」两步。
        var swipes = 0
        while !line.isHittable && swipes < 4 {
            app.swipeUp()
            settle()
            swipes += 1
        }
        line.tap() // 第一次：选中该行（高亮 + 时间），不 seek
        settle()
        line.tap() // 第二次：已选中，seek 到该行
        XCTAssertTrue(waitForLabelChange(position, from: before, timeout: 10),
                      "连续两次点第 3 行后位置文本没变化")

        app.swipeUp()
        XCTAssertTrue(element("player.lyrics.back").waitForExistence(timeout: 5),
                      "滚开后没有「回到当前」")
    }

    /// M8-7 补：先手动滑歌词（出现「回到当前」），再拖进度条；seek 必须退出浏览并回到当前。
    func testProgressSeekResetsManualLyricBrowsing() {
        openPlayer()
        enterLyrics()
        let position = app.staticTexts["player.position"]
        XCTAssertTrue(position.waitForExistence(timeout: 5), "没有位置文本")

        app.swipeUp()
        XCTAssertTrue(element("player.lyrics.back").waitForExistence(timeout: 5),
                      "滚开后没有「回到当前」")
        let before = position.label

        let bar = element("player.progress")
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "没有进度条")
        let start = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5))
        let end = bar.coordinate(withNormalizedOffset: CGVector(dx: 0.78, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: end)

        XCTAssertTrue(waitForLabelChange(position, from: before, timeout: 8),
                      "拖进度条后位置文本没变化")
        XCTAssertTrue(waitForDisappear("player.lyrics.back", timeout: 8),
                      "拖进度条后歌词仍停手动浏览（未回到当前）")
    }

    // MARK: - P7 余项：双击歌词头部/空白回封面（旧版 NowPlayingView.lyricsStage）

    /// 歌词空白处单击不退出（不误触）；同一空白点双击才回封面。
    func testLyricsBlankSingleTapStaysAndDoubleTapReturnsToCover() {
        openPlayer()
        enterLyrics()

        // 左侧空白边缘（x=0.05 落在歌词水平内边距 24pt 内）：避开居中的歌词文字/行命中区、
        // 顶部 meta/偏移行与底部进度/控制区。
        let blank = app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.45))
        blank.tap()
        settle()
        XCTAssertTrue(element("player.lyrics").waitForExistence(timeout: 3),
                      "歌词空白单击后不该退出歌词")
        XCTAssertFalse(element("player.cover").exists,
                       "歌词空白单击后不该回封面")

        blank.doubleTap()
        XCTAssertTrue(element("player.cover").waitForExistence(timeout: 8),
                      "歌词空白双击后没有回到封面")
        XCTAssertTrue(waitForDisappear("player.lyrics", timeout: 8),
                      "歌词空白双击后歌词面板没有消失")
    }




    // MARK: - 字号单一真源（设置 ↔ 播放页）

    func testFontSizeSyncsBetweenSettingsAndPlayer() {
        openSettings()
        XCTAssertTrue(revealLyricFont(), "设置页找不到歌词字号控件")
        needsFontRestore = true
        XCTAssertTrue(chooseLyricFont("特大", fallbackIdentifier: "settings.lyricFont.extraLarge"),
                      "设置页找不到「特大」选项")
        XCTAssertTrue(waitForLyricFontSelected("特大", fallbackIdentifier: "settings.lyricFont.extraLarge",
                                               timeout: 5),
                      "设置页没选中「特大」")
        attachScreen("settings-lyric-font-extraLarge")

        app.buttons["tab.discover"].tap()
        openPlayer()
        enterLyrics()
        let fontButton = element("player.lyrics.font")
        XCTAssertTrue(fontButton.waitForExistence(timeout: 5), "歌词面板没有字号按钮")
        XCTAssertTrue(waitForLabel(fontButton, equalTo: "字号 · 特大", timeout: 8),
                      "设置页选「特大」后播放页没同步，实际：\(fontButton.label)")
        attachScreen("player-lyrics-font-extraLarge")

        fontButton.tap()
        XCTAssertTrue(waitForLabel(fontButton, equalTo: "字号 · 跟随系统", timeout: 5),
                      "播放页循环字号没回到「跟随系统」，实际：\(fontButton.label)")

        app.buttons["player.close"].tap()
        XCTAssertTrue(waitForDisappear("player.close"), "播放页没关掉")
        openSettings()
        XCTAssertTrue(revealLyricFont(), "回到设置页后找不到歌词字号控件")
        XCTAssertTrue(waitForLyricFontSelected("跟随系统", fallbackIdentifier: "settings.lyricFont.system",
                                               timeout: 5),
                      "播放页循环回「跟随系统」后设置页选中没同步")
        needsFontRestore = false
        attachScreen("settings-lyric-font-system")
    }

    // MARK: - 设置页字号辅助

    private func openSettings() {
        let tab = app.buttons["tab.settings"]
        XCTAssertTrue(tab.waitForExistence(timeout: 15), "没有设置 Tab")
        tab.tap()
        XCTAssertTrue(element("screen.settings").waitForExistence(timeout: 10), "设置页没打开")
    }

    private var settingsVisibleTop: CGFloat { app.frame.minY + 70 }
    private var settingsVisibleBottom: CGFloat { app.frame.maxY - 170 }

    @discardableResult
    private func revealLyricFont(maxScrolls: Int = 12) -> Bool {
        var scrolls = 0
        while scrolls < maxScrolls {
            if lyricFontInViewport() { return true }
            if let midY = lyricFontMidY(), midY < settingsVisibleTop {
                scrollSettingsDown()
            } else {
                scrollSettingsUp()
            }
            scrolls += 1
        }
        return lyricFontInViewport()
    }

    private func lyricFontMidY() -> CGFloat? {
        let picker = lyricFontPicker()
        if picker.exists {
            let frame = picker.frame
            if frame.width > 0, frame.height > 0 { return frame.midY }
        }
        let option = element("settings.lyricFont.extraLarge")
        if option.exists {
            let frame = option.frame
            if frame.width > 0, frame.height > 0 { return frame.midY }
        }
        let button = app.buttons["特大"]
        if button.exists {
            let frame = button.frame
            if frame.width > 0, frame.height > 0 { return frame.midY }
        }
        return nil
    }

    private func lyricFontInViewport() -> Bool {
        guard let midY = lyricFontMidY() else { return false }
        return midY >= settingsVisibleTop && midY <= settingsVisibleBottom
    }

    private func lyricFontPicker() -> XCUIElement {
        let byIdentifier = app.segmentedControls["settings.lyricFont"]
        if byIdentifier.exists { return byIdentifier }
        return app.segmentedControls.matching(NSPredicate(format: "label == %@", "歌词字号")).firstMatch
    }

    private func scrollSettingsUp() {
        dragSettings(fromY: 0.70, toY: 0.28)
    }

    private func scrollSettingsDown() {
        dragSettings(fromY: 0.30, toY: 0.72)
    }

    private func dragSettings(fromY: CGFloat, toY: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: fromY))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: toY))
        start.press(forDuration: 0.05, thenDragTo: end)
        settle()
    }

    private func chooseLyricFont(_ label: String, fallbackIdentifier: String) -> Bool {
        for candidate in lyricFontOptionCandidates(label, fallbackIdentifier: fallbackIdentifier)
        where candidate.exists {
            candidate.tap()
            return true
        }
        return false
    }

    private func lyricFontOptionCandidates(_ label: String, fallbackIdentifier: String) -> [XCUIElement] {
        let predicate = NSPredicate(format: "label == %@", label)
        let picker = lyricFontPicker()
        var candidates: [XCUIElement] = []
        if picker.exists {
            candidates.append(picker.buttons[label].firstMatch)
            candidates.append(picker.descendants(matching: .any).matching(predicate).firstMatch)
        }
        candidates.append(element(fallbackIdentifier))
        if let anchored = anchoredLyricFontButton(label) {
            candidates.append(anchored)
        }
        if label != "跟随系统" {
            candidates.append(app.buttons.matching(predicate).firstMatch)
        }
        return candidates
    }

    private func anchoredLyricFontButton(_ label: String) -> XCUIElement? {
        let anchor = element("settings.section.lyrics")
        guard anchor.exists, anchor.frame.height > 0 else { return nil }
        let matches = app.buttons.matching(NSPredicate(format: "label == %@", label))
            .allElementsBoundByIndex
            .filter { $0.exists }
            .sorted { $0.frame.minY < $1.frame.minY }
        let anchorY = anchor.frame.minY
        return matches.first { $0.frame.minY >= anchorY - 4 }
    }

    private func waitForLyricFontSelected(_ label: String, fallbackIdentifier: String,
                                          timeout: TimeInterval) -> Bool {
        waitUntil(timeout: timeout) {
            self.lyricFontIsSelected(label, fallbackIdentifier: fallbackIdentifier)
        }
    }

    private func lyricFontIsSelected(_ label: String, fallbackIdentifier: String) -> Bool {
        let picker = lyricFontPicker()
        if picker.exists {
            if let value = picker.value as? String, value == label { return true }
            let segment = picker.buttons[label].firstMatch
            if segment.exists, isSelectedSegment(segment, label: label) { return true }
            let descendant = picker.descendants(matching: .any)
                .matching(NSPredicate(format: "label == %@", label)).firstMatch
            if descendant.exists, isSelectedSegment(descendant, label: label) { return true }
        }
        let byOption = element(fallbackIdentifier)
        if byOption.exists, isSelectedSegment(byOption, label: label) { return true }
        if let anchored = anchoredLyricFontButton(label), anchored.exists,
           isSelectedSegment(anchored, label: label) {
            return true
        }
        if label != "跟随系统" {
            let matches = app.buttons.matching(NSPredicate(format: "label == %@", label))
            let count = matches.count
            if count > 0, isSelectedSegment(matches.element(boundBy: count - 1), label: label) {
                return true
            }
        }
        return false
    }

    private func isSelectedSegment(_ target: XCUIElement, label: String) -> Bool {
        if target.isSelected { return true }
        if let value = target.value as? String {
            return value == "1" || value == label || value.lowercased() == "selected"
        }
        return false
    }

    private func restoreDefaultFont() {
        guard let running = app, running.state == .runningForeground else { return }
        if running.buttons["player.close"].exists {
            running.buttons["player.close"].tap()
            _ = waitForDisappear("player.close")
        }
        let tab = running.buttons["tab.settings"]
        guard tab.waitForExistence(timeout: 5) else { return }
        tab.tap()
        guard element("screen.settings").waitForExistence(timeout: 5) else { return }
        guard revealLyricFont() else { return }
        _ = chooseLyricFont("跟随系统", fallbackIdentifier: "settings.lyricFont.system")
        _ = waitForLyricFontSelected("跟随系统", fallbackIdentifier: "settings.lyricFont.system", timeout: 5)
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
        // P7-A / 旧版：双击封面进歌词（单击不再切换）；也可点快捷行「歌词」。
        let cover = element("player.cover")
        XCTAssertTrue(cover.waitForExistence(timeout: 5), "没有封面")
        cover.doubleTap()
        XCTAssertTrue(element("player.lyrics").waitForExistence(timeout: 10), "双击封面后没有歌词面板")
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

    private func waitForDisappear(_ identifier: String, timeout: TimeInterval = 5) -> Bool {
        waitUntil(timeout: timeout) { !element(identifier).exists }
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
