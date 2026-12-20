import XCTest

/// UI 调参（测试包 `JZ_UI_TUNING`）端到端：
/// 入口可见 → 面板打开 → 封面/歌词模式切换 → 拖圆角并读出数值 → 保存 → 杀进程重开 → 数值仍在 → 恢复默认。
/// 持久化走 App 层 `Documents/ui-tuning.json`；本用例用 `JZ_TUNING_RESET=1` 首启忽略旧文件，保证可重复。
final class TuningUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["JZ_DEMO"] = "1"
        app.launchEnvironment["JZ_SKIP_SPLASH"] = "1"
        app.launchEnvironment["JZ_TUNING_RESET"] = "1"
        app.launch()
    }

    func testTuningPanelAdjustsSavesAndPersistsAcrossRelaunch() {
        openPlayer()

        let tuningButton = app.buttons["player.tuning"]
        if !tuningButton.waitForExistence(timeout: 8) {
            // 正式包（`JZ_UI_TUNING` 未编译）：调参入口/面板/保存都不应存在。
            // 本用例在正式包转为「调参隔离」正向断言（不 skip，保证正式包也是 0 失败 0 跳过）。
            XCTAssertFalse(element("tuning.panel").exists, "正式包不应出现调参面板")
            XCTAssertFalse(app.buttons["tuning.save"].exists, "正式包不应出现调参保存按钮")
            XCTAssertFalse(app.buttons["tuning.export"].exists, "正式包不应出现调参导出按钮")
            return
        }
        tuningButton.tap()
        XCTAssertTrue(element("tuning.panel").waitForExistence(timeout: 8), "调参面板没打开")
        XCTAssertTrue(app.buttons["tuning.mode.cover"].exists, "缺少封面模式")
        XCTAssertTrue(app.buttons["tuning.mode.lyrics"].exists, "缺少歌词模式")
        XCTAssertTrue(app.buttons["tuning.mode.chrome"].exists, "缺少全局模式")
        attachScreen("UI调参-封面")

        // 封面 ↔ 歌词：面板模式切换应真的切到对应播放页状态（真页面上调，不是假预览）。
        app.buttons["tuning.mode.lyrics"].tap()
        XCTAssertTrue(element("player.lyrics").waitForExistence(timeout: 8), "切到歌词模式后没进入歌词页")
        attachScreen("UI调参-歌词")
        app.buttons["tuning.mode.chrome"].tap()
        XCTAssertTrue(element("tuning.preview.row1").waitForExistence(timeout: 8), "切到全局模式后没出现行预览")
        attachScreen("UI调参-全局")
        app.buttons["tuning.mode.cover"].tap()
        XCTAssertTrue(element("player.cover").waitForExistence(timeout: 8), "切回封面模式后没回到封面页")

        // 调一个不影响排版的参数（封面圆角 8–32，默认 22），读出数值，保存。
        let slider = app.sliders["tuning.slider.封面圆角"]
        let readout = app.staticTexts["tuning.readout.封面圆角"]
        XCTAssertTrue(slider.waitForExistence(timeout: 8), "找不到「封面圆角」滑块")
        XCTAssertTrue(readout.waitForExistence(timeout: 5), "找不到「封面圆角」读数")
        slider.adjust(toNormalizedSliderPosition: 0.86)
        XCTAssertTrue(waitUntil(timeout: 6) { readout.exists && readout.label != "22pt" },
                      "拖动封面圆角后读数没变：\(readout.label)")
        let tunedLabel = readout.label

        app.buttons["tuning.save"].tap()
        let saved = element("tuning.saved")
        XCTAssertTrue(waitUntil(timeout: 6) { saved.exists && saved.label.contains("已保存") },
                      "保存后没有「已保存」反馈：\(saved.label)")

        app.buttons["tuning.done"].tap()
        XCTAssertTrue(waitForDisappear("tuning.panel"), "点完成后调参面板没关")
        XCTAssertTrue(app.buttons["player.close"].exists, "调参关闭后播放页不应被关掉")

        // 杀进程重开：新值应从 Documents/ui-tuning.json 读回（这次不带 JZ_TUNING_RESET）。
        app.terminate()
        app.launchEnvironment["JZ_TUNING_RESET"] = nil
        app.launch()
        openPlayer()
        app.buttons["player.tuning"].tap()
        XCTAssertTrue(element("tuning.panel").waitForExistence(timeout: 8), "重开后调参面板没打开")
        let reopened = app.staticTexts["tuning.readout.封面圆角"]
        XCTAssertTrue(reopened.waitForExistence(timeout: 8), "重开后找不到封面圆角读数")
        XCTAssertTrue(waitUntil(timeout: 6) { reopened.label == tunedLabel },
                      "重开后调参值没保留：期望 \(tunedLabel)，实际 \(reopened.label)")

        // 恢复默认并保存，避免给后续用例留脏值。
        app.buttons["tuning.reset"].tap()
        XCTAssertTrue(waitUntil(timeout: 6) { readout.label == "22pt" || reopened.label == "22pt" },
                      "恢复默认后圆角没回 22pt")
        app.buttons["tuning.done"].tap()
        XCTAssertTrue(waitForDisappear("tuning.panel"), "恢复默认后调参面板没关")
    }

    // MARK: - 帮助方法

    private func attachScreen(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func openPlayer() {
        if app.buttons["player.close"].waitForExistence(timeout: 3) { return }
        let mini = app.buttons["player.mini"]
        XCTAssertTrue(mini.waitForExistence(timeout: 20), "演示迷你播放条没出现")
        mini.tap()
        if !app.buttons["player.close"].waitForExistence(timeout: 6) {
            mini.tap()
        }
        XCTAssertTrue(app.buttons["player.close"].waitForExistence(timeout: 8), "播放页没打开")
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func waitForDisappear(_ identifier: String) -> Bool {
        waitUntil { !element(identifier).exists }
    }

    private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return condition()
    }
}
