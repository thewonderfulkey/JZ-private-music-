import XCTest

final class SearchFocusUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["JZ_SKIP_SPLASH"] = "1"
        app.launch()
    }

    func testKeyboardSurvivesEveryCharacter() {
        openSearch()
        let field = searchField()
        XCTAssertTrue(field.waitForExistence(timeout: 10), "没有搜索框")
        field.tap()

        var typed = ""
        for (index, character) in Array("xyz").enumerated() {
            field.typeText(String(character))
            typed.append(character)
            XCTAssertEqual(field.value as? String, typed, "第 \(index + 1) 个字符后文本不对")
            XCTAssertTrue(app.keyboards.element.exists,
                          "第 \(index + 1) 个字符后键盘消失（焦点丢了）")
        }
    }

    func testSubmitShowsStatusOrFailure() {
        openSearch()
        let field = searchField()
        XCTAssertTrue(field.waitForExistence(timeout: 10), "没有搜索框")
        field.tap()
        field.typeText("love")
        app.buttons["search.submit"].tap()

        let status = app.staticTexts["search.status"]
        let failed = app.staticTexts["search.failed"]
        let appeared = status.waitForExistence(timeout: 25) || failed.waitForExistence(timeout: 10)
        XCTAssertTrue(appeared, "提交后既没有状态行也没有失败提示")
    }

    func testClearReturnsToPlaceholder() {
        openSearch()
        let field = searchField()
        XCTAssertTrue(field.waitForExistence(timeout: 10), "没有搜索框")
        field.tap()
        field.typeText("x")
        XCTAssertEqual(field.value as? String, "x")
        app.buttons["search.clear"].tap()
        let cleared = field.value as? String ?? ""
        XCTAssertTrue(cleared.isEmpty || cleared == "搜歌名、歌手、专辑",
                      "清空后应为空或占位文案，实际：\(cleared)")
    }

    private func searchField() -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "search.field").firstMatch
    }

    private func openSearch() {
        let tab = app.buttons["tab.discover"]
        XCTAssertTrue(tab.waitForExistence(timeout: 15), "没有发现 Tab")
        tab.tap()
        let entry = app.buttons["search.entry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "发现页没有搜索入口")
        entry.tap()
        XCTAssertTrue(app.navigationBars["搜索"].waitForExistence(timeout: 10), "没有进入搜索页")
    }
}
