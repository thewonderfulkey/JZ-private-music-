import XCTest
import CoreGraphics

/// M7-S2 心动模式 UI 判据（离线 demo：`JZ_DEMO=1` + `JZ_HEARTBEAT_FAST=1`）。
///
/// 场景 / 夹具表见 `ios-v3/App/DemoHeartbeat.swift`；标识与文案见 `docs/dev/v3-M7-plan.md` §8.3。
/// 口径（T1 / T10 / T11）：
/// - 进入心动保留当前曲（demo 队列首曲「晴天」）；首推荐在 next / 点 upcoming 时消费（append 到队尾并跳新尾）；
/// - seeded：首推荐 `Demo 心动 001`（理由「你下载过 Demo 歌手 1 的歌」）、次推荐 `Demo 心动 002`
///   （理由「你收藏过 Demo 歌手 2」）、第 3 首（wantOld）`Demo 心动 003`；
/// - cold：信号全空 → 真实 demo 热榜 → 首推荐 `Demo 热歌 001`（「热歌榜第 1 名」）；
/// - fail：无候选 → 回列表顺序 + `player.heartbeat.notice`，不无限转圈、到队尾不回绕；
/// - 每个用例独立 launch；`JZ_HEARTBEAT_RESET=1`（仅 demo 测试钩子）启动时经真实端口清空不感兴趣
///   并把播放模式复位为列表循环，避免跨用例残留；`tearDown` 再以该开关启动一次后退出，
///   避免影响后续 Player / Recognize / Settings 套件。
final class HeartbeatUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["JZ_DEMO"] = "1"
        app.launchEnvironment["JZ_SKIP_SPLASH"] = "1"
        app.launchEnvironment["JZ_HEARTBEAT_FAST"] = "1"
        app.launchEnvironment["JZ_HEARTBEAT_RESET"] = "1"
    }

    override func tearDown() {
        if let running = app, running.state == .runningForeground {
            // 清理演示状态：不带场景变量重启一次（RESET=1：清不感兴趣 + 模式回列表循环），再退出。
            running.terminate()
            running.launchEnvironment["JZ_DEMO"] = "1"
            running.launchEnvironment["JZ_SKIP_SPLASH"] = "1"
            running.launchEnvironment["JZ_HEARTBEAT_RESET"] = "1"
            running.launchEnvironment["JZ_HEARTBEAT_FAST"] = "1"
            running.launch()
            _ = running.buttons["player.mini"].waitForExistence(timeout: 15)
            running.terminate()
        }
        app = nil
        super.tearDown()
    }

    // MARK: - 1. 切心动：模式 + 理由条 + 不感兴趣；next 出首推荐下载理由（S2-1 / S2-3）

    func testSwitchToHeartbeatShowsReasonAndMode() {
        launch()
        openPlayer()
        cycleMode(to: "心动模式")
        XCTAssertEqual(modeLabel(), "播放模式：心动模式", "顶栏模式未切到心动：\(modeLabel())")

        let strip = element("player.heartbeat.strip")
        XCTAssertTrue(strip.waitForExistence(timeout: 8), "心动模式没有理由条 player.heartbeat.strip")
        let reason = element("player.heartbeat.reason")
        XCTAssertTrue(reason.waitForExistence(timeout: 8), "心动模式没有理由文本 player.heartbeat.reason")
        XCTAssertTrue(waitUntil(timeout: 8) { reason.exists && !reason.label.isEmpty },
                      "理由文本为空")
        let dislike = app.buttons["player.heartbeat.dislike"]
        XCTAssertTrue(dislike.waitForExistence(timeout: 5), "心动模式缺少不感兴趣按钮 player.heartbeat.dislike")
        XCTAssertEqual(dislike.label, "不感兴趣", "不感兴趣按钮无障碍标签不对：\(dislike.label)")
        attachScreen("心动-切入模式")

        // T1：进入心动保留当前曲（不自动切歌）；点一次 next 才消费首推荐（append 到队尾并跳新尾）。
        XCTAssertEqual(currentTitle(), "晴天", "进入心动应保留当前曲，不应自动切歌：\(currentTitle())")
        XCTAssertFalse(app.buttons["player.prev"].isEnabled,
                       "心动模式队列首曲（index 0）无上一首：player.prev 应禁用")
        tapNext()
        XCTAssertTrue(waitForCurrentTitle("Demo 心动 001"),
                      "首推荐应为 Demo 心动 001，实际：\(currentTitle())")
        XCTAssertTrue(waitForLabel(reason, equalTo: "你下载过 Demo 歌手 1 的歌", timeout: 15),
                      "首推荐理由应为下载理由，实际：\(reason.label)")
        XCTAssertEqual(modeLabel(), "播放模式：心动模式", "消费首推荐后模式不应变化")
        attachScreen("心动-首推荐理由")
    }

    // MARK: - 2. next 消费 upcoming + 理由更新 + 队列只追加（S2-3 / S2-6 / S2-7）


    // MARK: - 3. 队列「即将播放」：段/行/理由可查 + 点播切当前曲（S2-7 / T11）


    // MARK: - 4. upcoming ✕：只移出 upcoming，不打断当前曲、不关弹层（S2-5 / T11）


    // MARK: - 5. 更多菜单「不感兴趣」仅心动出现；点击换曲；切回列表循环消失（S2-5 / FR-PLAY-017）


    // MARK: - 6. 冷启动：热榜理由「热歌榜第 1 名」+ upcoming 理由同源（S2-8）


    // MARK: - 7. 规划失败：提示 + 回列表顺序 + 不无限转圈 + 队尾不回绕（S2-6 / T11）


    // MARK: - 8. 不感兴趣计数 → 重启保留 → 设置页计数/恢复 → 0 首（S2-5 / T10 / R13）


    // MARK: - 启动 / 导航

    private func launch(extra: [String: String] = [:]) {
        for (key, value) in extra {
            app.launchEnvironment[key] = value
        }
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "App 没在前台启动")
        XCTAssertTrue(app.buttons["tab.discover"].waitForExistence(timeout: 15), "五 Tab 没出现")
    }

    private func openPlayer() {
        if app.buttons["player.close"].exists { return }
        let mini = app.buttons["player.mini"]
        XCTAssertTrue(mini.waitForExistence(timeout: 20), "演示迷你播放条没出现")
        mini.tap()
        if !app.buttons["player.close"].waitForExistence(timeout: 6) {
            mini.tap()
        }
        XCTAssertTrue(app.buttons["player.close"].waitForExistence(timeout: 8), "播放页没打开")
        XCTAssertTrue(element("player.title").waitForExistence(timeout: 8), "播放页没有标题 player.title")
    }

    private func closePlayer() {
        let close = app.buttons["player.close"]
        if close.exists {
            close.tap()
            _ = waitUntil(timeout: 8) { !close.exists }
            settle(0.3)
        }
    }

    private func openSettings() {
        let tab = app.buttons["tab.settings"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10), "没有设置 Tab")
        tab.tap()
        XCTAssertTrue(element("screen.settings").waitForExistence(timeout: 10), "设置页没打开")
    }

    private func openQueue() {
        let button = app.buttons["player.showQueue"]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "播放页没有播放列表按钮 player.showQueue")
        button.tap()
        XCTAssertTrue(element("sheet.queue").waitForExistence(timeout: 12), "播放列表弹层没打开")
    }

    private func closeQueue() {
        let close = app.buttons["sheet.queue.close"]
        if close.exists {
            close.tap()
            _ = waitUntil(timeout: 8) { !self.element("sheet.queue").exists }
            settle(0.3)
        }
    }

    private func openMore() {
        let button = app.buttons["player.more"]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "播放页没有更多按钮 player.more")
        button.tap()
        XCTAssertTrue(element("sheet.more").waitForExistence(timeout: 10), "更多弹层没打开")
    }

    private func closeMore() {
        let close = app.buttons["sheet.more.close"]
        if close.exists {
            close.tap()
            _ = waitUntil(timeout: 8) { !self.element("sheet.more").exists }
            settle(0.3)
        }
    }

    // MARK: - 播放页断言

    private func modeLabel() -> String {
        let button = app.buttons["player.mode"]
        return button.exists ? button.label : ""
    }

    /// 点 `player.mode` 直到切到目标模式（列表循环 → 随机 → 心动；任意起点最多 4 次）。
    private func cycleMode(to modeName: String) {
        let target = "播放模式：\(modeName)"
        let button = app.buttons["player.mode"]
        XCTAssertTrue(button.waitForExistence(timeout: 8), "播放页没有模式按钮 player.mode")
        for _ in 0..<4 {
            if button.exists, button.label == target { return }
            button.tap()
            _ = waitUntil(timeout: 2.5) { self.app.buttons["player.mode"].label == target }
        }
        XCTAssertEqual(modeLabel(), target, "切不到播放模式「\(modeName)」，当前：\(modeLabel())")
    }

    private func tapNext() {
        let next = app.buttons["player.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 5), "没有下一首按钮 player.next")
        XCTAssertTrue(next.isEnabled, "下一首按钮被禁用，无法触发心动接续")
        next.tap()
        settle(0.2)
    }

    private func currentTitle() -> String {
        let title = element("player.title")
        return title.exists ? title.label : ""
    }

    private func waitForCurrentTitle(_ expected: String, timeout: TimeInterval = 15) -> Bool {
        waitUntil(timeout: timeout) {
            let title = self.element("player.title")
            return title.exists && title.label == expected
        }
    }

    // MARK: - 队列断言

    private func upcomingRowLabels(maxCount: Int = 6) -> [String] {
        var labels: [String] = []
        for index in 0..<maxCount {
            let row = element("sheet.queue.upcoming.row.\(index)")
            if row.exists { labels.append(row.label) }
        }
        return labels
    }

    private func waitForUpcomingRow(_ index: Int, contains text: String,
                                    timeout: TimeInterval = 15) -> Bool {
        waitUntil(timeout: timeout) {
            let row = self.element("sheet.queue.upcoming.row.\(index)")
            return row.exists && row.label.contains(text)
        }
    }

    private func assertQueueRow(_ index: Int, contains text: String,
                                file: StaticString = #filePath, line: UInt = #line) {
        var row = element("sheet.queue.row.\(index)")
        if !row.waitForExistence(timeout: 1.5) {
            for _ in 0..<5 where !row.exists {
                app.swipeUp()
                settle(0.3)
            }
        }
        row = element("sheet.queue.row.\(index)")
        XCTAssertTrue(row.exists, "队列缺少第 \(index) 行（期望含「\(text)」）", file: file, line: line)
        if row.exists {
            XCTAssertTrue(row.label.contains(text),
                          "队列第 \(index) 行应含「\(text)」，实际「\(row.label)」", file: file, line: line)
        }
    }

    // MARK: - 设置页断言

    private func revealSettings(_ identifier: String, maxSwipes: Int = 16) -> XCUIElement {
        let target = element(identifier)
        var swipes = 0
        while swipes < maxSwipes {
            if target.exists {
                let frame = target.frame
                if frame.width > 0, frame.height > 0 {
                    if frame.midY >= app.frame.minY + 96, frame.midY <= app.frame.maxY - 170 {
                        return target
                    }
                    if frame.midY < app.frame.minY + 96 {
                        dragSettings(up: false)
                        swipes += 1
                        continue
                    }
                }
            }
            dragSettings(up: true)
            swipes += 1
        }
        return target
    }

    private func dragSettings(up: Bool) {
        let fromY: CGFloat = up ? 0.68 : 0.32
        let toY: CGFloat = up ? 0.32 : 0.68
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: fromY))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: toY))
        start.press(forDuration: 0.05, thenDragTo: end)
        settle(0.4)
    }

    private func restoreEnabled() -> Bool {
        let button = app.buttons.matching(identifier: "settings.heartbeat.restore").firstMatch
        if button.exists { return button.isEnabled }
        return element("settings.heartbeat.restore").isEnabled
    }

    // MARK: - 通用

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func hasText(containing text: String) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        return app.descendants(matching: .any).matching(predicate).count > 0
    }

    private func waitForDisappear(_ identifier: String, timeout: TimeInterval = 8) -> Bool {
        waitUntil(timeout: timeout) { !self.element(identifier).exists }
    }

    private func waitForLabel(_ target: XCUIElement, equalTo expected: String,
                              timeout: TimeInterval = 10) -> Bool {
        waitUntil(timeout: timeout) { target.exists && target.label == expected }
    }

    private func settle(_ seconds: TimeInterval = 0.35) {
        _ = RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        }
        return condition()
    }

    private func attachScreen(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
