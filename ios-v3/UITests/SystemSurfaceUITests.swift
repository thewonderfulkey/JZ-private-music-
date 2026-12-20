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
        // Tab 保活（U21）：发现页是启动初始 Tab，切到识曲后仍留在视图树里（隐藏）。XCUITest 对 SwiftUI
        // 隐藏树不敏感（`accessibilityHidden` / `children: .ignore` 后仍可能被 `exists` 查到；同开屏 AX 折叠
        // 的已知限制），所以「不应停在发现页」改为验发现页搜索入口不可点（隐藏页 `.allowsHitTesting(false)`）。
        XCTAssertFalse(app.buttons["search.entry"].isHittable,
                       "识曲 Intent 不应停在发现页（发现页搜索入口仍可点）")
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

    func testUnknownDeepLinkShowsNoticeAndStaysDiscover() {
        app = launchApp(deepLink: "jzmusic://unknown-target")
        let notice = element("deeplink.notice")
        XCTAssertTrue(notice.waitForExistence(timeout: 15), "未知深链没有显示提示条 deeplink.notice")
        XCTAssertTrue(notice.label.contains("没有对应页面"), "未知深链提示文案不对：\(notice.label)")
        XCTAssertTrue(app.staticTexts["screen.discover"].waitForExistence(timeout: 10),
                      "未知深链没有回到发现页（screen.discover 不存在）")
        XCTAssertFalse(app.buttons["player.close"].exists, "未知深链不应打开播放页")
        attachScreen("系统面-深链未知")

        let close = app.buttons["deeplink.notice.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 8), "未知深链提示没有关闭按钮 deeplink.notice.close")
        close.tap()
        XCTAssertTrue(waitUntil(timeout: 8) { !notice.exists }, "点关闭后提示条没有消失")
        XCTAssertTrue(app.staticTexts["screen.discover"].exists, "关闭提示后应仍在发现页")
    }

    // MARK: - 7. 分享收口：播放页更多菜单分享入口存在且不崩（K13 / S1-6）

    func testShareEntryExistsInMoreMenu() {
        app = launchApp()
        openPlayer()
        let more = app.buttons["player.more"]
        XCTAssertTrue(more.waitForExistence(timeout: 10), "播放页没有更多按钮 player.more")
        more.tap()
        XCTAssertTrue(element("sheet.more").waitForExistence(timeout: 10), "更多弹层没打开（sheet.more）")
        let share = element("sheet.more.share")
        XCTAssertTrue(share.waitForExistence(timeout: 8), "更多弹层没有分享入口 sheet.more.share")
        XCTAssertTrue(share.isHittable, "分享入口不可点（sheet.more.share）")
        attachScreen("系统面-分享入口")

        let close = app.buttons["sheet.more.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5), "更多弹层没有关闭按钮 sheet.more.close")
        close.tap()
        XCTAssertTrue(waitUntil(timeout: 8) { !element("sheet.more").exists }, "更多弹层没关掉")
        XCTAssertTrue(app.buttons["player.close"].exists, "关闭更多弹层后应仍在播放页")
    }

    // MARK: - 8. 播放页「查看歌手」→ 搜索页已填词并出结果（FR-SRCH-014 / K15 / S1-11）

    func testOpenArtistOpensSearchWithResults() {
        app = launchApp()
        openPlayer(expectedTitle: "晴天")
        let more = app.buttons["player.more"]
        XCTAssertTrue(more.waitForExistence(timeout: 10), "播放页没有更多按钮 player.more")
        more.tap()
        XCTAssertTrue(element("sheet.more").waitForExistence(timeout: 10), "更多弹层没打开（sheet.more）")
        let artist = element("sheet.more.artist")
        XCTAssertTrue(artist.waitForExistence(timeout: 8), "更多弹层没有查看歌手入口 sheet.more.artist")
        XCTAssertTrue(artist.isEnabled, "演示当前曲「晴天」应有歌手可查（sheet.more.artist 被禁用）")
        artist.tap()

        // 点「查看歌手」→ 关播放页 → 切发现 Tab → 搜索页已填歌手词并出结果（与 Intent 共用 openSearch）。
        let field = app.textFields["search.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 15),
                      "点查看歌手后没有进搜索页（search.field 不存在）")
        XCTAssertTrue(waitUntil(timeout: 8) { (field.value as? String) == "周杰伦" },
                      "搜索页没有填入歌手关键词「周杰伦」，实际：\(String(describing: field.value))")
        XCTAssertTrue(app.buttons["search.result.row"].firstMatch.waitForExistence(timeout: 15),
                      "歌手搜索没有出结果行")
        XCTAssertTrue(waitUntil(timeout: 10) { !app.buttons["player.close"].exists },
                      "点查看歌手后应关掉播放页（player.close 仍存在）")
        XCTAssertTrue(waitUntil(timeout: 10) { scopeSelected("歌手") },
                      "搜索范围没有选中「歌手」（search.scope）")
        XCTAssertFalse(element("screen.favorites").exists, "查看歌手不应停在收藏页")
        attachScreen("系统面-歌手搜索")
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
