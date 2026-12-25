import XCTest

final class SearchFocusUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["JZ_DEMO"] = "1"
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

    // MARK: - M8-10 T13/T14：重进清旧词 + 自动弹键盘

    func testReentryClearsPreviousQueryAndAutoFocusesKeyboard() {
        openSearch()
        let field = searchField()
        XCTAssertTrue(field.waitForExistence(timeout: 10), "没有搜索框")
        XCTAssertTrue(app.keyboards.element.waitForExistence(timeout: 5),
                      "从发现页搜索入口进入后没有自动弹出键盘")
        field.typeText("demo")
        XCTAssertEqual(field.value as? String, "demo")

        // 返回发现页再进搜索：旧词/旧结果清空，且重新自动弹键盘。
        let back = app.navigationBars["搜索"].buttons.element(boundBy: 0)
        XCTAssertTrue(back.waitForExistence(timeout: 5), "搜索页没有返回按钮")
        back.tap()
        let entry = app.buttons["search.entry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "返回发现页后没有搜索入口")
        entry.tap()
        let freshField = searchField()
        XCTAssertTrue(freshField.waitForExistence(timeout: 10), "第二次进入没有搜索框")
        XCTAssertTrue(waitUntil(timeout: 8) {
            let value = freshField.value as? String ?? ""
            return value != "demo" && (value.isEmpty || value == "搜歌名、歌手、专辑")
        }, "重新进入搜索页仍保留上次关键词 demo（当前值：\(String(describing: freshField.value))）")
        XCTAssertTrue(app.keyboards.element.waitForExistence(timeout: 6),
                      "重新进入搜索页没有自动弹出键盘")
    }

    // MARK: - M8-10 T5：点键盘外自动收起

    func testTapOutsideKeyboardDismissesKeyboard() {
        openSearch()
        let field = searchField()
        XCTAssertTrue(field.waitForExistence(timeout: 10), "没有搜索框")
        XCTAssertTrue(app.keyboards.element.waitForExistence(timeout: 5), "搜索页没有自动弹出键盘")
        let scope = app.buttons["search.scope.album"]
        XCTAssertTrue(scope.waitForExistence(timeout: 5), "没有专辑范围胶囊")
        scope.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { !app.keyboards.element.exists },
                      "点击键盘外的范围胶囊后键盘没有自动收起")
    }

    // MARK: - M8-11 T7：键盘外滑动（非点按）也必须收起键盘

    func testDragOutsideKeyboardDismissesKeyboard() {
        openSearch()
        let field = searchField()
        XCTAssertTrue(field.waitForExistence(timeout: 10), "没有搜索框")
        XCTAssertTrue(app.keyboards.element.waitForExistence(timeout: 5), "搜索页没有自动弹出键盘")
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.34))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.52))
        start.press(forDuration: 0.1, thenDragTo: end)
        XCTAssertTrue(waitUntil(timeout: 6) { !app.keyboards.element.exists },
                      "在键盘外滑动后键盘没有自动收起（只挂 Tap 手势时复现）")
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
        // G-1 / 8A：提交即收键盘，结果态不聚焦（旧版点「搜索」先收起键盘再搜）。
        XCTAssertTrue(waitUntil(timeout: 6) { !app.keyboards.element.exists },
                      "提交后键盘没有收起（结果被键盘压住）")
    }

    // MARK: - B-1：输入中不出结果/不替换内容；单拉丁字符不触发联想；继续编辑结果仍在




    // MARK: - U32：4 个范围胶囊（替代系统分段 Picker；选中态 = isSelected）


    // MARK: - U34：结果态定位按钮（当前曲在结果里 → 不高亮失败 Toast、列表不丢）


    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return condition()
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
