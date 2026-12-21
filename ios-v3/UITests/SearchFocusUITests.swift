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

    func testSingleLatinCharacterDoesNotShowSuggestions() {
        openSearch()
        let field = searchField()
        XCTAssertTrue(field.waitForExistence(timeout: 10), "没有搜索框")
        field.tap()
        field.typeText("x")
        XCTAssertTrue(waitUntil(timeout: 3) { (field.value as? String) == "x" }, "输入没落到框里")
        XCTAssertFalse(element("search.suggestions").exists,
                       "单拉丁字符不应出现联想浮层（旧版门槛：拉丁≥2）")
        XCTAssertTrue(app.keyboards.element.exists, "输入中键盘应保持")
        XCTAssertFalse(app.buttons["search.result.row"].firstMatch.exists, "未提交不应出结果")
    }

    func testEditingAfterResultsKeepsResultsBehindAndResubmitDismissesKeyboard() {
        openSearch()
        let field = searchField()
        XCTAssertTrue(field.waitForExistence(timeout: 10), "没有搜索框")
        field.tap()
        field.typeText("love")
        app.buttons["search.submit"].tap()
        XCTAssertTrue(app.buttons["search.result.row"].firstMatch.waitForExistence(timeout: 15),
                      "离线演示搜索没有结果")
        XCTAssertTrue(waitUntil(timeout: 6) { !app.keyboards.element.exists }, "首次提交后键盘应收起")

        // 继续编辑：键盘回来、结果仍留在底层（浮层只覆盖、不替换内容）；演示无匹配联想，故不弹浮层。
        field.tap()
        field.typeText("x")
        XCTAssertTrue(waitUntil(timeout: 4) { app.keyboards.element.exists }, "再次编辑时键盘应出现")
        XCTAssertTrue(app.buttons["search.result.row"].firstMatch.exists, "编辑时不应抹掉上一次结果")
        XCTAssertFalse(element("search.suggestions").exists, "演示数据无匹配联想，不应弹浮层")

        // 再次提交：键盘再次收起、结果仍在。
        app.buttons["search.submit"].tap()
        XCTAssertTrue(waitUntil(timeout: 6) { !app.keyboards.element.exists }, "再次提交后键盘应收起")
        XCTAssertTrue(app.buttons["search.result.row"].firstMatch.waitForExistence(timeout: 10),
                      "再次提交后应仍有结果")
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
        XCTAssertTrue(waitUntil(timeout: 4) { app.keyboards.element.exists },
                      "清空后应回到可继续输入态（键盘在）")
    }

    // MARK: - U32：4 个范围胶囊（替代系统分段 Picker；选中态 = isSelected）

    func testScopePillsSwitchResultsAndEmpty() {
        openSearch()
        let field = searchField()
        XCTAssertTrue(field.waitForExistence(timeout: 10), "没有搜索框")
        field.tap()
        field.typeText("love")
        app.buttons["search.submit"].tap()
        XCTAssertTrue(app.buttons["search.result.row"].firstMatch.waitForExistence(timeout: 10),
                      "综合范围应返回演示结果")
        let allPill = app.buttons["search.scope.all"]
        XCTAssertTrue(allPill.waitForExistence(timeout: 5), "没有「综合」范围胶囊")
        XCTAssertTrue(waitUntil(timeout: 4) { allPill.isSelected }, "默认应选中「综合」")
        let artistPill = app.buttons["search.scope.artist"]
        XCTAssertTrue(artistPill.exists, "没有「歌手」范围胶囊")
        artistPill.tap()
        XCTAssertTrue(element("search.empty").waitForExistence(timeout: 10),
                      "「歌手」范围 + love 应无结果（演示歌手都不含 love）")
        XCTAssertTrue(waitUntil(timeout: 4) { artistPill.isSelected }, "「歌手」胶囊没有选中态")
        XCTAssertTrue(waitUntil(timeout: 4) { !allPill.isSelected }, "切到「歌手」后「综合」不应仍选中")
    }

    // MARK: - U34：结果态定位按钮（当前曲在结果里 → 不高亮失败 Toast、列表不丢）

    func testLocateButtonInResults() {
        openSearch()
        let field = searchField()
        XCTAssertTrue(field.waitForExistence(timeout: 10), "没有搜索框")
        field.tap()
        field.typeText("love")
        app.buttons["search.submit"].tap()
        XCTAssertTrue(app.buttons["search.result.row"].firstMatch.waitForExistence(timeout: 10),
                      "综合范围应返回演示结果")
        let locate = app.buttons["search.locate"]
        XCTAssertTrue(locate.waitForExistence(timeout: 6), "结果态没有定位按钮")
        locate.tap()
        let toast = app.descendants(matching: .any).matching(identifier: "toast").firstMatch
        XCTAssertFalse(toast.waitForExistence(timeout: 2), "当前曲在结果里时定位不应报错 Toast")
        XCTAssertTrue(app.buttons["search.result.row"].firstMatch.exists, "定位后结果列表丢了")
    }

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
