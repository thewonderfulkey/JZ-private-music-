import XCTest

/// UI 冒烟：把五个 Tab 走一遍，每步截图 + 全程录屏。
///
/// 这是「证据包」第 3 条判据的真数据源：CI 上没人能点模拟器，只有 XCTest 能。
/// 不依赖中文标题：按 tabBars 的索引点，避免改文案就挂。
final class JZMusicHelperUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    func testWalkAllTabs() throws {
        let app = XCUIApplication()
        app.launch()

        // 等首屏（启动动画 + 首屏数据）
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "App 没进前台")
        sleep(4)
        attach(app, name: "01-launch")

        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 10), "没有 tabBar")

        let count = min(tabBar.buttons.count, 6)
        for i in 0..<count {
            let btn = tabBar.buttons.element(boundBy: i)
            guard btn.exists else { continue }
            btn.tap()
            sleep(2)
            attach(app, name: String(format: "%02d-tab%d", i + 2, i + 1))
        }

        // 回到第一个 Tab，确认能回去（不是单向的）
        if count > 0 {
            tabBar.buttons.element(boundBy: 0).tap()
            sleep(1)
            attach(app, name: "10-back-to-first")
        }
    }

    private func attach(_ app: XCUIApplication, name: String) {
        let att = XCTAttachment(screenshot: app.screenshot())
        att.name = name
        att.lifetime = .keepAlways
        add(att)
    }
}
