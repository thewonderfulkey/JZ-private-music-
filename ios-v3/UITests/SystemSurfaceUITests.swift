import XCTest

/// M8-S1 系统面 UI 判据（K4/K5/K15/K16）：Intent 路由、Widget 深链、未知深链提示、分享入口、播放页歌手搜索。
///
/// Demo 注入（App 侧仅 DEBUG + `JZ_DEMO=1` 读取，走真实 `IntentInbox` / `AppIntentRouter`）：
/// - `JZ_DEMO_INTENT=playFavorites|startRecognition|search:<kw>|openDownloads`：启动后向 `IntentInbox` post；
/// - `JZ_DEMO_DEEPLINK=<url>`：作为 `RootShellView` 的 `initialDeepLink`，与 `onOpenURL` 同一处理器。
///
/// 约定：
/// - 每个用例自己 `launchApp(...)`（独立 `XCUIApplication`、独立环境变量），不依赖其它用例残留；
/// - 等待一律 `waitForExistence` / 轮询 `waitUntil`，不硬等；
/// - 搜索/识曲/收藏/下载路由都会 `closePlayer()`，不要假设播放页开着；`JZ_DEMO=1` 启动会先起播演示队列（`player.mini`）。
final class SystemSurfaceUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        super.setUp()
    }

    override func tearDown() {
        app = nil
        super.tearDown()
    }

    // MARK: - 1. 搜索 Intent：搜索页已填词并出结果（K5 / S1-3）

    func testSearchIntentOpensSearchWithKeywordAndResults() {
        app = launchApp(intent: "search:晴天")

        let field = app.textFields["search.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 15),
                      "搜索 Intent 没有打开搜索页（search.field 不存在）")
        XCTAssertTrue(waitUntil(timeout: 8) { (field.value as? String) == "晴天" },
                      "搜索页没有填入关键词「晴天」，实际：\(String(describing: field.value))")
        XCTAssertTrue(app.navigationBars["搜索"].waitForExistence(timeout: 10), "没有进入搜索页导航栏")

        let row = app.buttons["search.result.row"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15), "搜索 Intent 没有出结果行（search.result.row）")
        XCTAssertTrue(row.label.contains("晴天"), "首条结果应含「晴天」，实际：\(row.label)")
        XCTAssertTrue(element("search.status").waitForExistence(timeout: 8), "搜索结果没有状态行 search.status")
        // 落点在发现/搜索页，不是识曲/收藏/下载页。
        XCTAssertFalse(element("screen.recognize").exists, "搜索 Intent 不应停在识曲页")
        XCTAssertFalse(element("screen.favorites").exists, "搜索 Intent 不应停在收藏页")
        XCTAssertFalse(element("screen.downloads").exists, "搜索 Intent 不应停在下载页")
        XCTAssertFalse(app.buttons["player.close"].exists, "搜索 Intent 不应打开播放页")
        XCTAssertTrue(app.buttons["tab.discover"].exists, "搜索 Intent 后底栏应仍在发现 Tab 栈内")
        attachScreen("系统面-搜索Intent")
    }

    // MARK: - 2. 识曲 Intent：打开识曲页并自动开始聆听（K5 / S1-3）

    func testRecognizeIntentStartsListening() {
        // tick 放慢到 8s：聆听窗口足够长，稳定读到「正在聆听…」与倒计时；收尾点舞台取消回 idle。
        app = launchApp(intent: "startRecognition", extra: ["JZ_RECOGNIZE_TICK_MS": "8000"])

        XCTAssertTrue(app.staticTexts["screen.recognize"].waitForExistence(timeout: 15),
                      "识曲 Intent 没有落到识曲页（screen.recognize 不存在）")
        let title = element("recognize.status.title")
        XCTAssertTrue(title.waitForExistence(timeout: 10), "识曲页没有状态标题 recognize.status.title")
        XCTAssertTrue(waitUntil(timeout: 10) { title.exists && title.label == "正在聆听…" },
                      "识曲 Intent 没有自动进入聆听态，实际：\(title.exists ? title.label : "不存在")")
        XCTAssertNotEqual(title.label, "点一下麦克风，开始听", "识曲 Intent 后仍是 idle（没有自动开录）")
        XCTAssertTrue(element("recognize.countdown").waitForExistence(timeout: 5),
                      "聆听态没有倒计时 recognize.countdown")
        // Tab 保活（U21）：发现页是启动初始 Tab，切到识曲后仍留在视图树里（隐藏）。
        // 「不该停在发现页」按用户可观察的选中态断言：底栏选中识曲 Tab（tab.recognize 带 .isSelected）。
        // 不再依赖隐藏页搜索入口的 AX isHittable——慢 runner 上隐藏 Tab 的 AX 命中测试有延迟
        // （2027-01-01 ui-targeted 52993537166 红在此，实际页面已落识曲页，KB-0057 时序纪律）。
        let recognizeTab = app.buttons["tab.recognize"]
        XCTAssertTrue(recognizeTab.waitForExistence(timeout: 5), "找不到识曲 Tab")
        XCTAssertTrue(waitUntil(timeout: 5) { recognizeTab.isSelected },
                      "识曲 Intent 后底栏应选中听歌识曲（实际 isSelected=\(recognizeTab.isSelected)）")
        XCTAssertFalse(app.buttons["tab.discover"].isSelected, "识曲 Intent 后底栏不应仍选中发现")
        XCTAssertFalse(app.buttons["player.close"].exists, "识曲 Intent 应先关掉播放页")
        attachScreen("系统面-识曲Intent")

        // 收尾：点舞台取消（不残留聆听）；断言回到 idle。
        let mic = element("recognize.mic")
        XCTAssertTrue(mic.waitForExistence(timeout: 5), "找不到舞台按钮 recognize.mic")
        mic.tap()
        XCTAssertTrue(waitUntil(timeout: 8) { title.exists && title.label == "点一下麦克风，开始听" },
                      "取消后没有回到 idle，实际：\(title.exists ? title.label : "不存在")")
        XCTAssertFalse(element("recognize.countdown").exists, "取消后倒计时不应残留")
    }

    // MARK: - 3. 播放我的收藏：落收藏页 + 整列随机起播（K5 / S1-3）

    func testPlayFavoritesIntentPlaysFavorites() {
        // 1) 用真实 UI 流程造一条收藏：打开播放页 → 收藏「晴天」→ 关闭播放页。
        app = launchApp()
        openPlayer(expectedTitle: "晴天")
        let heart = app.buttons["player.favorite"]
        XCTAssertTrue(heart.waitForExistence(timeout: 10), "播放页没有收藏心形 player.favorite")
        setFavorite(heart, on: true)
        closePlayer()
        app.terminate()

        // 2) 重启并投递 playFavorites：落收藏页 + 起播收藏整列，不自动弹播放页。
        app = launchApp(intent: "playFavorites")
        XCTAssertTrue(app.staticTexts["screen.favorites"].waitForExistence(timeout: 15),
                      "playFavorites 没有落到收藏页（screen.favorites 不存在）")
        XCTAssertTrue(row("favorites.row", containing: "晴天").waitForExistence(timeout: 10),
                      "收藏页没有「晴天」")
        XCTAssertFalse(app.buttons["player.close"].exists, "playFavorites 不应自动打开播放页")
        let mini = app.buttons["player.mini"]
        XCTAssertTrue(mini.waitForExistence(timeout: 15), "playFavorites 后没有 MiniPlayer（收藏没有起播）")
        let toggle = app.buttons["player.mini.toggle"]
        XCTAssertTrue(waitUntil(timeout: 15) { toggle.exists && toggle.label == "暂停" },
                      "收藏起播后不在播放态，player.mini.toggle 实际：\(toggle.exists ? toggle.label : "不存在")")
        attachScreen("系统面-收藏Intent")

        // 3) 队列来源 = 收藏（证明走唯一队列入口 shuffleAll(origin: .favorites) 且队列是收藏整列）。
        mini.tap()
        let queueButton = app.buttons["player.showQueue"]
        XCTAssertTrue(queueButton.waitForExistence(timeout: 10), "播放页没有播放列表按钮 player.showQueue")
        queueButton.tap()
        XCTAssertTrue(element("sheet.queue").waitForExistence(timeout: 12), "队列弹层没打开")
        XCTAssertTrue(waitForText(containing: "来自收藏", timeout: 8),
                      "收藏起播的队列来源不是「来自收藏」（疑似走了别的队列入口）")
        XCTAssertTrue(element("sheet.queue.row.0").waitForExistence(timeout: 8), "收藏队列没有第 1 行")
        let closeQueue = app.buttons["sheet.queue.close"]
        XCTAssertTrue(closeQueue.waitForExistence(timeout: 5), "队列弹层没有关闭按钮 sheet.queue.close")
        closeQueue.tap()
        XCTAssertTrue(waitUntil(timeout: 8) { !element("sheet.queue").exists }, "队列弹层没关掉")
    }

    // MARK: - 4. 通知/测试用 openDownloads：落下载页（K5 / S1-5）

    func testOpenDownloadsIntentLandsOnDownloads() {
        app = launchApp(intent: "openDownloads")
        XCTAssertTrue(app.staticTexts["screen.downloads"].waitForExistence(timeout: 15),
                      "openDownloads 没有落到下载页（screen.downloads 不存在）")
        XCTAssertFalse(app.buttons["player.close"].exists, "openDownloads 应先关掉播放页")
        XCTAssertFalse(element("screen.recognize").exists, "openDownloads 不应停在识曲页")
        XCTAssertFalse(element("screen.favorites").exists, "openDownloads 不应停在收藏页")
        attachScreen("系统面-下载Intent")
    }

    // MARK: - 5. Widget 深链：jzmusic://discover → 发现页根部（K2/K4 / S1-2）

    func testWidgetDeepLinkOpensDiscover() {
        app = launchApp(deepLink: "jzmusic://discover")
        XCTAssertTrue(app.staticTexts["screen.discover"].waitForExistence(timeout: 15),
                      "jzmusic://discover 没有落到发现页（screen.discover 不存在）")
        XCTAssertFalse(app.buttons["player.close"].exists, "深链落发现页不应自动打开播放页")
        XCTAssertFalse(element("deeplink.notice").exists, "已知深链不应显示未知链接提示")
        XCTAssertTrue(app.buttons["search.entry"].waitForExistence(timeout: 10),
                      "发现页根部缺少搜索入口 search.entry")
        attachScreen("系统面-深链发现")
    }

    // MARK: - 6. 未知深链：回发现页 + 提示条；可关闭（K4 / S1-2）


    // MARK: - 7. 分享收口：播放页更多菜单分享入口存在并打开分享面板（T105/T106；K13 / S1-6）

    func testMoreMenuShareOpensShareSheet() {
        app = launchApp()
        openPlayer(expectedTitle: "晴天")
        let more = app.buttons["player.more"]
        XCTAssertTrue(more.waitForExistence(timeout: 10), "播放页没有更多按钮 player.more")
        more.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let byIdentifier = app.buttons["menu.share"]
        let byLabel = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "分享")).firstMatch
        XCTAssertTrue(waitUntil(timeout: 8) {
            byIdentifier.exists || byLabel.exists
        }, "更多小菜单没有分享入口 menu.share")
        XCTAssertFalse(element("sheet.more").exists, "更多不再是大 sheet（sheet.more 不应存在）")
        XCTAssertFalse(element("sheet.more.artist").exists, "查看歌手不再在更多菜单里")
        let share = byIdentifier.exists ? byIdentifier : byLabel
        share.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(element("sheet.share").waitForExistence(timeout: 10), "分享入口没有打开分享面板")
        XCTAssertTrue(element("share.mode.card").waitForExistence(timeout: 5), "分享面板缺卡片模式")
        XCTAssertTrue(element("share.mode.song").waitForExistence(timeout: 5), "分享面板缺歌曲模式")
        attachScreen("系统面-分享面板")
        let close = app.buttons["sheet.share.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5), "分享面板没有关闭按钮 sheet.share.close")
        close.tap()
        XCTAssertTrue(waitUntil(timeout: 8) { !self.element("sheet.share").exists }, "分享面板没关掉")
    }

    // MARK: - 8. 播放页「查看歌手」→ 底部歌手歌曲弹层（M8-10 T4；查不到才回搜索）

    func testOpenArtistOpensArtistSongSheet() {
        app = launchApp()
        openPlayer(expectedTitle: "晴天")
        // T105：查看歌手从「点播放页歌手名」直达（不再经过更多菜单）。
        let artist = app.buttons["player.artist"]
        XCTAssertTrue(artist.waitForExistence(timeout: 10), "播放页没有歌手入口 player.artist")
        artist.tap()

        let sheet = element("player.artist.sheet")
        XCTAssertTrue(sheet.waitForExistence(timeout: 15),
                      "点查看歌手后没有弹出底部歌手弹层（player.artist.sheet）")
        let title = element("player.artist.title")
        XCTAssertTrue(title.waitForExistence(timeout: 10), "歌手弹层没有显示歌手名")
        XCTAssertTrue(waitUntil(timeout: 10) { title.label == "周杰伦" },
                      "歌手弹层标题应为周杰伦，实际：\(title.label)")
        XCTAssertTrue(app.buttons["player.artist.row"].firstMatch.waitForExistence(timeout: 15),
                      "歌手弹层没有歌曲行")
        XCTAssertFalse(app.textFields["search.field"].exists, "已收录歌手应走底部弹层，不应直接跳搜索页")
        attachScreen("播放页-歌手歌曲弹层")
    }

    func testMultiArtistChooserMissingFallsBackToSearch() {
        app = launchApp(extra: ["JZ_DEMO_MULTI_ARTIST": "1"])
        openPlayer(expectedTitle: "晴天")
        let artist = app.buttons["player.artist"]
        XCTAssertTrue(artist.waitForExistence(timeout: 10), "播放页没有歌手按钮 player.artist")
        artist.tap()
        let chooserTitle = element("player.artist.chooser.title")
        XCTAssertTrue(chooserTitle.waitForExistence(timeout: 15), "多歌手没有弹出选择页 player.artist.chooser.title")
        let second = app.buttons["player.artist.choice.1"]
        XCTAssertTrue(second.waitForExistence(timeout: 10), "选择页没有第二位歌手行")
        XCTAssertTrue(waitUntil(timeout: 10) { second.label.contains("未收录") },
                      "第二位歌手解析完成后应标未收录，实际：\(second.label)")
        second.tap()

        // 方文山不在演示歌手库里 → 关闭弹层/播放页，走现有搜索兜底（范围歌手）。
        let field = app.textFields["search.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 15), "未收录歌手应回退搜索页")
        XCTAssertTrue(waitUntil(timeout: 8) { (field.value as? String) == "方文山" },
                      "搜索页应填入方文山，实际：\(String(describing: field.value))")
        XCTAssertTrue(waitUntil(timeout: 10) { scopeSelected("歌手") },
                      "搜索范围没有选中「歌手」（search.scope）")
        XCTAssertTrue(waitUntil(timeout: 10) { !app.buttons["player.close"].exists },
                      "搜索兜底时应关掉播放页")
        attachScreen("播放页-多歌手选择-未收录搜索兜底")
    }

    func testMultiArtistChooserPicksFoundArtistAndOpensDetail() {
        app = launchApp(extra: ["JZ_DEMO_MULTI_ARTIST": "1"])
        openPlayer(expectedTitle: "晴天")
        let artist = app.buttons["player.artist"]
        XCTAssertTrue(artist.waitForExistence(timeout: 10), "播放页没有歌手按钮 player.artist")
        artist.tap()
        let chooserTitle = element("player.artist.chooser.title")
        XCTAssertTrue(chooserTitle.waitForExistence(timeout: 15), "多歌手没有弹出选择页 player.artist.chooser.title")
        let first = app.buttons["player.artist.choice.0"]
        XCTAssertTrue(first.waitForExistence(timeout: 10), "选择页没有第一位歌手行")
        XCTAssertTrue(waitUntil(timeout: 10) { first.label.contains("周杰伦") && first.label.contains("首") },
                      "第一位歌手解析完成后应显示周杰伦与曲数，实际：\(first.label)")
        first.tap()

        // 已收录歌手：选择卡关闭后直接弹完整歌手页（不是搜索兜底）。
        let sheet = element("player.artist.sheet")
        XCTAssertTrue(sheet.waitForExistence(timeout: 15),
                      "选已收录歌手后没有弹出完整歌手页（player.artist.sheet）")
        let title = element("player.artist.title")
        XCTAssertTrue(title.waitForExistence(timeout: 10), "歌手页没有显示歌手名")
        XCTAssertTrue(waitUntil(timeout: 10) { title.label == "周杰伦" },
                      "歌手页标题应为周杰伦，实际：\(title.label)")
        XCTAssertTrue(app.buttons["player.artist.row"].firstMatch.waitForExistence(timeout: 15),
                      "歌手页没有歌曲行")
        XCTAssertTrue(app.buttons["player.artist.close"].exists, "歌手页没有关闭按钮 player.artist.close")
        XCTAssertFalse(app.textFields["search.field"].exists, "已收录歌手应走歌手页，不应跳搜索页")
        attachScreen("播放页-多歌手选择-已收录进详情")
    }

    // MARK: - 启动 / 元素 / 等待

    /// 每个用例独立启动：`JZ_DEMO=1` + 可选 `JZ_DEMO_INTENT` / `JZ_DEMO_DEEPLINK` + 其它场景变量。
    @discardableResult
    private func launchApp(intent: String? = nil, deepLink: String? = nil,
                           extra: [String: String] = [:]) -> XCUIApplication {
        let running = XCUIApplication()
        running.launchEnvironment["JZ_DEMO"] = "1"
        running.launchEnvironment["JZ_SKIP_SPLASH"] = "1"
        if let intent { running.launchEnvironment["JZ_DEMO_INTENT"] = intent }
        if let deepLink { running.launchEnvironment["JZ_DEMO_DEEPLINK"] = deepLink }
        for (key, value) in extra { running.launchEnvironment[key] = value }
        running.launch()
        XCTAssertTrue(running.wait(for: .runningForeground, timeout: 20), "App 没在前台启动")
        return running
    }

    private func openPlayer(expectedTitle: String? = nil) {
        let close = app.buttons["player.close"]
        if close.exists { return }
        let mini = app.buttons["player.mini"]
        XCTAssertTrue(mini.waitForExistence(timeout: 20), "演示迷你播放条没出现（player.mini）")
        mini.tap()
        if !close.waitForExistence(timeout: 6) {
            mini.tap()
        }
        XCTAssertTrue(close.waitForExistence(timeout: 8), "播放页没打开（player.close）")
        guard let expectedTitle else { return }
        let title = element("player.title")
        XCTAssertTrue(waitUntil(timeout: 12) { title.exists && title.label == expectedTitle },
                      "播放页当前曲应为「\(expectedTitle)」，实际：\(title.exists ? title.label : "不存在")")
    }

    private func closePlayer() {
        let close = app.buttons["player.close"]
        guard close.exists else { return }
        close.tap()
        XCTAssertTrue(waitUntil(timeout: 8) { !close.exists }, "播放页没关掉")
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

    /// 搜索范围是否选中指定项：U32 起为自绘范围胶囊（`search.scope.<raw>` + `isSelected`），
    /// 旧系统分段 Picker 的判定保留作兼容回退。
    private func scopeSelected(_ label: String) -> Bool {
        let pill = app.buttons.matching(
            NSPredicate(format: "identifier BEGINSWITH %@ AND label == %@", "search.scope.", label)
        ).firstMatch
        if pill.exists {
            return pill.isSelected
        }
        let control = scopeControl()
        if control.exists {
            if let value = control.value as? String, value == label { return true }
            let segment = control.buttons[label].firstMatch
            if segment.exists, isSelectedSegment(segment, label: label) { return true }
            let descendant = control.descendants(matching: .any)
                .matching(NSPredicate(format: "label == %@", label)).firstMatch
            if descendant.exists, isSelectedSegment(descendant, label: label) { return true }
        }
        let anySegment = app.segmentedControls.buttons[label].firstMatch
        return anySegment.exists && isSelectedSegment(anySegment, label: label)
    }

    private func scopeControl() -> XCUIElement {
        let byIdentifier = app.segmentedControls["search.scope"]
        if byIdentifier.exists { return byIdentifier }
        return app.segmentedControls.matching(NSPredicate(format: "label == %@", "范围")).firstMatch
    }

    private func isSelectedSegment(_ target: XCUIElement, label: String) -> Bool {
        if target.isSelected { return true }
        if let value = target.value as? String {
            return value == "1" || value == label || value.lowercased() == "selected"
        }
        return false
    }

    private func row(_ identifier: String, containing text: String) -> XCUIElement {
        let predicate = NSPredicate(format: "identifier == %@ AND label CONTAINS %@",
                                    identifier, text)
        return app.descendants(matching: .any).matching(predicate).firstMatch
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func hasText(containing text: String) -> Bool {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", text)).count > 0
    }

    private func waitForText(containing text: String, timeout: TimeInterval = 8) -> Bool {
        waitUntil(timeout: timeout) { hasText(containing: text) }
    }

    private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return condition()
    }

    /// M8 证据：截图附件名与 CI 导出白名单一致（`evidence-v3-shots/system/`）。
    private func attachScreen(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
