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
        // 歌词手动浏览默认 4s 自动回位；慢 runner 上 XCUITest 一次查询就可能超过 4s（KB-0057），
        // 「回到当前」按钮会被自动回位收走 → demo 时序缝延长窗口（同 JZ_RECOGNIZE_TICK_MS 先例）。
        app.launchEnvironment["JZ_LYRIC_AUTO_RETURN_SECONDS"] = "30"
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

        // T105：音源/下载从快捷按钮直达（不再在更多菜单里）。
        let sourceButton = app.buttons["player.source"]
        XCTAssertTrue(sourceButton.waitForExistence(timeout: 5), "播放页没有音源快捷按钮")
        sourceButton.tap()
        XCTAssertTrue(element("sheet.source").waitForExistence(timeout: 10), "音源弹层没打开")
        closeSheet("sheet.source.close")
        XCTAssertTrue(waitForDisappear("sheet.source"), "音源弹层没关掉")

        let downloadButton = app.buttons["player.download"]
        XCTAssertTrue(downloadButton.waitForExistence(timeout: 5), "播放页没有下载快捷按钮")
        downloadButton.tap()
        XCTAssertTrue(element("sheet.download").waitForExistence(timeout: 10), "下载弹层没打开")
        closeSheet("sheet.download.close")
        XCTAssertTrue(waitForDisappear("sheet.download"), "下载弹层没关掉")

        // T105：更多改为原生小菜单，只剩分享；分享入口打开新面板。
        openMoreMenu()
        XCTAssertTrue(shareMenuItem().exists, "原生小菜单没有分享入口 menu.share")
        XCTAssertFalse(element("sheet.more").exists, "更多不再是大 sheet")
        tapCenter(shareMenuItem())
        XCTAssertTrue(element("sheet.share").waitForExistence(timeout: 10), "分享面板没打开")
        closeSheet("sheet.share.close")
        XCTAssertTrue(waitForDisappear("sheet.share"), "分享面板没关掉")
    }

    // MARK: - T105/T106 更多菜单小菜单 + 分享面板

    func testMoreMenuOnlyShareAndSharePanelHasBothModes() {
        openPlayer()
        openMoreMenu()
        XCTAssertTrue(shareMenuItem().waitForExistence(timeout: 5),
                      "更多小菜单缺少分享入口 menu.share")
        XCTAssertFalse(element("menu.dislike").exists,
                       "非心动模式更多菜单不应出现不感兴趣")
        for old in ["sheet.more.download", "sheet.more.source", "sheet.more.artist",
                    "sheet.more.retry", "sheet.more"] {
            XCTAssertFalse(element(old).exists, "更多菜单不应再有旧入口：\(old)")
        }

        tapCenter(shareMenuItem())
        XCTAssertTrue(element("sheet.share").waitForExistence(timeout: 10), "分享面板没打开")
        XCTAssertTrue(element("share.mode.card").waitForExistence(timeout: 5), "分享面板缺卡片模式")
        XCTAssertTrue(element("share.mode.song").waitForExistence(timeout: 5), "分享面板缺歌曲模式")
        XCTAssertTrue(element("share.track.title").waitForExistence(timeout: 5), "分享面板缺歌曲信息")
        XCTAssertTrue(element("share.card.preview").waitForExistence(timeout: 5), "卡片模式缺预览")
        attachScreen("分享面板-卡片模式")

        element("share.mode.song").tap()
        XCTAssertTrue(element("share.song.send").waitForExistence(timeout: 5),
                      "歌曲模式缺「分享歌曲」按钮")
        XCTAssertTrue(element("share.song.existing").waitForExistence(timeout: 5),
                      "歌曲模式应标明已下载、直接分享")
        for tier in ["standard", "high", "lossless"] {
            XCTAssertFalse(element("share.song.tier.\(tier)").exists,
                           "T108：歌曲模式不再有手动音质档位 \(tier)")
        }
        XCTAssertFalse(element("share.song.confirm").exists, "T108：不再有低档确认")
        attachScreen("分享面板-歌曲模式")

        element("share.mode.card").tap()
        XCTAssertTrue(element("share.card.preview").waitForExistence(timeout: 5),
                      "切回卡片模式应重新显示预览")
    }

    func testShareCardPreviewGeneratesAndSends() {
        openPlayer()
        openSharePanel()
        XCTAssertTrue(element("share.card.preview").waitForExistence(timeout: 5), "卡片模式缺预览")
        // T114 视觉走查：等预览稳定后把卡片预览截图落到 UI 测试 runner 的 Documents，CI 取回成 artifact
        // （真机 App 真实渲染 ShareCardView + 内置霞鹜文楷；正式包无此 UI 用例，不影响产品行为）。
        settle(1.5)
        savePreviewScreenshot(named: "t114-share-card-preview")
        let send = element("share.card.send")
        XCTAssertTrue(send.waitForExistence(timeout: 5), "卡片模式缺分享按钮")
        send.tap()
        // 同分享歌曲两条：慢 runner 上 AX 查询 1–2s/次，渲染+分享+回调完成 10s 会紧（KB-0057）。
        XCTAssertTrue(waitForLabel(element("share.status"), equalTo: "已分享", timeout: 30),
                      "卡片分享完成后应显示已分享，实际：\(element("share.status").label)")
        attachScreen("分享卡片-已发送")
    }

    func testShareSongDownloadedUsesExistingDirectly() {
        openPlayer()
        openSharePanel()
        element("share.mode.song").tap()
        XCTAssertTrue(element("share.song.existing").waitForExistence(timeout: 5),
                      "演示「晴天」应标明已下载、直接分享")
        let send = element("share.song.send")
        XCTAssertTrue(send.waitForExistence(timeout: 5), "歌曲模式缺「分享歌曲」按钮")
        for tier in ["standard", "high", "lossless"] {
            XCTAssertFalse(element("share.song.tier.\(tier)").exists,
                           "T108：不再有手动音质档位 \(tier)")
        }
        send.tap()
        XCTAssertTrue(waitForLabel(element("share.status"), equalTo: "已分享", timeout: 10),
                      "已下载应直接分享，实际：\(element("share.status").label)")
        attachScreen("分享歌曲-已下载直发")
    }

    func testShareSongFreshAutoResolvesAndSends() {
        relaunch(extra: ["JZ_DEMO_SHARE_SCENARIO": "fresh"])
        openPlayer()
        openSharePanel()
        element("share.mode.song").tap()
        let send = element("share.song.send")
        XCTAssertTrue(send.waitForExistence(timeout: 5), "歌曲模式缺「分享歌曲」按钮")
        XCTAssertFalse(element("share.song.existing").exists, "fresh 场景未下载，不应显示已下载")
        send.tap()
        // T109 慢 runner 复盘（2027-01-01）：取流→下载→内嵌→系统分享→回调完成这条链在慢 runner 上
        // 每次 AX 查询要 1–2s，12s 只够走到「正在打开系统分享…」；放宽到 30s，最终态仍必须是「已分享」。
        XCTAssertTrue(waitForLabel(element("share.status"), equalTo: "已分享", timeout: 30),
                      "未下载应自动取最高可用音质并分享，实际：\(element("share.status").label)")
        attachScreen("分享歌曲-未下载自动分享")
    }

    func testShareSongLowQualityAutoDowngradesWithoutPrompt() {
        relaunch(extra: ["JZ_DEMO_SHARE_SCENARIO": "low"])
        openPlayer()
        openSharePanel()
        element("share.mode.song").tap()
        let send = element("share.song.send")
        XCTAssertTrue(send.waitForExistence(timeout: 5), "歌曲模式缺「分享歌曲」按钮")
        send.tap()
        // 同 testShareSongFreshAutoResolvesAndSends：慢 runner 上完整分享链需要 >12s（KB-0057 时序纪律）。
        XCTAssertTrue(waitForLabel(element("share.status"), equalTo: "已分享", timeout: 30),
                      "来源只有标准时应自动降档直接分享，实际：\(element("share.status").label)")
        XCTAssertFalse(element("share.song.confirm").exists, "T108：低档不再弹确认")
        XCTAssertFalse(element("share.song.decline").exists, "T108：低档不再让用户拒绝")
    }

    func testShareSongMetadataFailureShowsMessageAndAllowsRetry() {
        relaunch(extra: ["JZ_DEMO_SHARE_SCENARIO": "missing-cover"])
        openPlayer()
        openSharePanel()
        element("share.mode.song").tap()
        let send = element("share.song.send")
        XCTAssertTrue(send.waitForExistence(timeout: 5), "歌曲模式缺「分享歌曲」按钮")
        send.tap()
        let expected = "这首歌没有封面，分享不了带信息的歌曲文件"
        XCTAssertTrue(waitForLabel(element("share.status"), equalTo: expected, timeout: 12),
                      "缺封面应明确提示，实际：\(element("share.status").label)")
        XCTAssertTrue(send.exists, "失败后保留「分享歌曲」按钮，可重试")
        for tier in ["standard", "high", "lossless"] {
            XCTAssertFalse(element("share.song.tier.\(tier)").exists,
                           "T108：失败后也没有手动档位")
        }
    }

    /// T89：曲风标签只读（点按不再弹编辑）；音源详情展示曲风/来源，但无「编辑曲风」入口。
    func testGenreChipAndSourceDetails() {
        openPlayer()
        let genre = element("player.genre")
        XCTAssertTrue(genre.waitForExistence(timeout: 8), "播放页缺曲风胶囊")
        XCTAssertTrue(genre.label.hasPrefix("曲风："), "曲风胶囊缺无障碍标签：\(genre.label)")
        XCTAssertFalse(app.buttons["player.genre"].exists, "T89：曲风标签应只读，不得是按钮")
        genre.tap()
        settle()
        XCTAssertFalse(element("sheet.genre").exists, "T89：点曲风标签不得再打开编辑弹层")

        let sourceButton = app.buttons["player.source"]
        XCTAssertTrue(sourceButton.waitForExistence(timeout: 5), "播放页没有音源快捷按钮")
        sourceButton.tap()
        XCTAssertTrue(element("sheet.source").waitForExistence(timeout: 10), "音源弹层没打开")
        XCTAssertTrue(element("sheet.source.platform").waitForExistence(timeout: 5), "音源详情缺来源平台")
        XCTAssertTrue(element("sheet.source.quality").waitForExistence(timeout: 5), "音源详情缺品质")
        XCTAssertTrue(element("sheet.source.downloaded").waitForExistence(timeout: 5), "音源详情缺下载状态")
        XCTAssertTrue(element("sheet.source.genre").waitForExistence(timeout: 5), "音源详情缺曲风")
        XCTAssertTrue(element("sheet.source.genre.source").waitForExistence(timeout: 5), "音源详情缺曲风来源")
        XCTAssertFalse(element("sheet.source.genre.edit").exists, "T89：音源详情不得再有编辑曲风入口")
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

        // seek 后播放页会动画滚回当前行（onChange(seekRevision) → scrollToCurrent(animated: true)）；
        // 慢 runner 上紧跟着的 swipe 可能在这次滚动动画/重排期间被吞（2027-01-01 ui-targeted
        // 52993537166 红在此）。先等动画落定再滑；一次没出现再滑一次（仍必须真出现「回到当前」）。
        // 手动浏览的 4s 自动回位在慢 runner 上比一次查询还短 → setUp 已用
        // JZ_LYRIC_AUTO_RETURN_SECONDS=30 延长窗口（demo 时序缝，KB-0057）。
        settle()
        app.swipeUp()
        if !element("player.lyrics.back").waitForExistence(timeout: 5) {
            settle()
            app.swipeUp()
        }
        XCTAssertTrue(element("player.lyrics.back").waitForExistence(timeout: 10),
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

    /// 系统 UIMenu 里的菜单项可能不暴露 identifier（同 SleepLibraryMenu 注释）：优先按 id，其次按可见文案「分享」。
    private func shareMenuItem() -> XCUIElement {
        let byIdentifier = app.buttons["menu.share"]
        if byIdentifier.exists { return byIdentifier }
        let label = NSPredicate(format: "label CONTAINS %@", "分享")
        let byButton = app.buttons.matching(label).firstMatch
        if byButton.exists { return byButton }
        return app.descendants(matching: .any).matching(label).firstMatch
    }

    private func openMoreMenu() {
        let button = app.buttons["player.more"]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "没有更多按钮")
        tapCenter(button)
        // KB-0057（慢 runner 2027-01-02 复现）：一次 AX 查询可达 1–2s，小菜单出现窗口从 8s 放宽到 15s。
        XCTAssertTrue(waitUntil(timeout: 15) {
            self.element("menu.share").exists
                || self.app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "分享")).firstMatch.exists
        }, "更多小菜单没打开（menu.share）")
    }

    /// 系统菜单项点击统一按可见中心点，避免 XCUITest 对 Menu 元素做 AX 滚动报错（SleepUITests 同教训）。
    private func tapCenter(_ target: XCUIElement) {
        target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    /// 打开分享面板（慢 runner 口径同 KB-0057）：等不到就重新打开菜单再点一次，最终态仍必须是 sheet.share。
    private func openSharePanel() {
        for attempt in 0..<2 {
            openMoreMenu()
            let share = shareMenuItem()
            XCTAssertTrue(share.waitForExistence(timeout: 10), "更多小菜单缺少分享入口")
            tapCenter(share)
            if element("sheet.share").waitForExistence(timeout: 20) { return }
            if attempt == 0 { settle() }
        }
        XCTFail("分享面板没打开")
    }

    /// 需要特定 demo 场景变量时重启 App（每个用例独立环境）。
    private func relaunch(extra: [String: String]) {
        app.terminate()
        app = XCUIApplication()
        app.launchEnvironment["JZ_DEMO"] = "1"
        app.launchEnvironment["JZ_SKIP_SPLASH"] = "1"
        for (key, value) in extra {
            app.launchEnvironment[key] = value
        }
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "App 没在前台启动")
    }

    /// T114：把当前分享面板预览截图写到 UI 测试 runner 的 Documents（CI 步骤从模拟器容器取回）。
    private func savePreviewScreenshot(named name: String) {
        let targets: [(String, Data?)] = [
            ("\(name)-preview", element("share.card.preview").screenshot().pngRepresentation),
            ("\(name)-full", XCUIScreen.main.screenshot().pngRepresentation),
        ]
        guard let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else {
            return
        }
        for (fileName, data) in targets {
            guard let data else { continue }
            let url = dir.appendingPathComponent("\(fileName).png")
            try? data.write(to: url, options: .atomic)
        }
    }

    private func closeSheet(_ identifier: String) {
        let button = app.buttons[identifier]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "没有关闭按钮：\(identifier)")
        button.tap()
        settle()
    }

    private func settle(_ seconds: TimeInterval = 0.5) {
        _ = RunLoop.current.run(until: Date().addingTimeInterval(seconds))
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
