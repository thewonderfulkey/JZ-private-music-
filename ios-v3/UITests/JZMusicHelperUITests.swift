import XCTest

final class JZMusicHelperUITests: XCTestCase {
    func testAllFiveTabsAreReachable() {
        let app = XCUIApplication()
        app.launchEnvironment["JZ_SKIP_SPLASH"] = "1"
        app.launch()

        for tab in ["discover", "favorites", "recognize", "downloads", "settings"] {
            let button = app.buttons["tab.\(tab)"]
            XCTAssertTrue(button.waitForExistence(timeout: 10), "缺少 Tab: \(tab)")
            button.tap()
            let screen = app.staticTexts["screen.\(tab)"]
            XCTAssertTrue(screen.waitForExistence(timeout: 5), "切到 \(tab) 后没有对应画面")
        }
    }
}
