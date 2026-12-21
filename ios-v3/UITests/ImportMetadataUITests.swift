import XCTest

/// M5 片 3 / M8-6 T4（导入 / 编辑 / 写回）UI 判据：
/// 下载页「⋯」与空态/非空态导入入口、弹层结构、App 内已有音乐认领区、关闭回下载页。
///
/// 系统文件选择器（UIKit `UIDocumentPicker`）由真机判据覆盖，XCUITest 不点它；
/// 这里只断言入口/弹层/空胶囊不出现/空态文案，不依赖模拟器 Documents 里有没有歌。
final class ImportMetadataUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["JZ_DEMO"] = "1"
        app.launchEnvironment["JZ_SKIP_SPLASH"] = "1"
        app.launch()
    }

    // MARK: - a. 导入入口 → 导入弹层

    func testDownloadMoreMenuShowsImportEntryAndOpensSheet() {
        openDownloads()
        openMoreMenu()
        tapMenuEntry(identifier: "downloads.import", label: "导入本地音乐")

        XCTAssertTrue(element("import.section.files").waitForExistence(timeout: 10),
                      "导入弹层没有「选择文件导入」")
        XCTAssertTrue(element("import.pickFile").waitForExistence(timeout: 5),
                      "导入弹层没有选择文件按钮")
        XCTAssertTrue(element("import.section.folder").waitForExistence(timeout: 5),
                      "导入弹层没有「App 内已有音乐」")
        // T4：未选歌时不出现「空胶囊」认领按钮；App 内区域要么空态、要么有候选行。
        XCTAssertFalse(app.buttons["import.folder.import"].exists,
                       "未勾选时不应出现空的「认领所选」按钮")
        let emptyHint = element("import.folder.empty")
        let rowCount = app.buttons.matching(identifier: "import.folder.row").count
        XCTAssertTrue(emptyHint.waitForExistence(timeout: 5) || rowCount > 0,
                      "App 内已有音乐区既没有空态提示也没有候选行")
        attachScreen("导入弹层")
    }

    // MARK: - b. 取消/关闭导入弹层 → 回到下载页

    func testClosingImportSheetReturnsToDownloadsPage() {
        openDownloads()
        openMoreMenu()
        tapMenuEntry(identifier: "downloads.import", label: "导入本地音乐")

        let close = app.buttons["import.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 10), "导入弹层没有关闭按钮")
        attachScreen("导入弹层-关闭前")
        close.tap()
        settle()

        XCTAssertTrue(waitUntil(timeout: 10) { !element("import.close").exists },
                      "关闭后导入弹层还留在页面上")
        XCTAssertTrue(element("screen.downloads").waitForExistence(timeout: 10),
                      "关闭导入弹层后没回到下载页")
        attachScreen("回到下载页")
    }

    // MARK: - c. 存储自检：目录占用 + 四类垃圾 + 关闭

    func testStorageAuditSheetShowsDirectoriesAndCloses() {
        openDownloads()
        openMoreMenu()
        tapMenuEntry(identifier: "downloads.storageAudit", label: "存储自检")

        XCTAssertTrue(element("audit.section.directories").waitForExistence(timeout: 10),
                      "存储自检没有目录占用区")
        XCTAssertTrue(element("audit.section.garbage").waitForExistence(timeout: 5),
                      "存储自检没有垃圾区")
        let directoryRows = app.descendants(matching: .any).matching(identifier: "audit.directory")
        XCTAssertGreaterThan(directoryRows.count, 0, "存储自检没有目录占用行")
        for category in ["orphans", "trash", "staging", "tmp"] {
            XCTAssertTrue(element("audit.category." + category).waitForExistence(timeout: 5),
                          "存储自检缺少垃圾类别行：\(category)")
        }
        attachScreen("存储自检")

        let close = app.buttons["audit.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5), "存储自检没有关闭按钮")
        close.tap()
        settle()
        XCTAssertTrue(waitUntil(timeout: 10) { !element("audit.close").exists },
                      "关闭后存储自检还留在页面上")
    }

    // MARK: - d. 批量写回：入口 → 进度/报告弹层

    func testBatchWritebackEntryOpensSheetAndShowsReport() {
        openDownloads()

        let edit = app.buttons["downloads.edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 10), "下载页没有编辑入口")
        edit.tap()

        // 模拟器上编辑态首行会落在视口外：和 DownloadsUITests 一样先上滑再找行。
        for title in ["晴天", "稻香"] {
            let row = revealRow(title)
            XCTAssertTrue(row.waitForExistence(timeout: 10), "编辑态没有 \(title) 行")
            row.tap()
        }

        let more = element("downloads.more")
        XCTAssertTrue(more.waitForExistence(timeout: 5), "下载页没有「⋯」入口")
        more.tap()
        let batch = app.buttons["downloads.writebackSelected"].firstMatch
        XCTAssertTrue(batch.waitForExistence(timeout: 5), "选中两首后菜单里没有「写回所选」")
        batch.tap()

        XCTAssertTrue(element("batchWriteback.close").waitForExistence(timeout: 10),
                      "批量写回弹层没有打开")
        let report = element("batchWriteback.report")
        XCTAssertTrue(report.waitForExistence(timeout: 15), "批量写回没有出结果")
        XCTAssertFalse(report.label.isEmpty, "批量写回报告为空")
        attachScreen("批量写回-报告")
        element("batchWriteback.close").tap()
    }

    // MARK: - e. 空数据：页面上没有「编辑信息」入口、也不崩

    func testEditEntryAbsentWithoutOpenRowAndPageDoesNotCrash() {
        openDownloads()
        XCTAssertTrue(element("screen.downloads").waitForExistence(timeout: 10), "下载页没打开")

        // 行菜单里的入口必须点开才能用：没长按行时不该出现在页面上（数据为空更不该出现）。
        XCTAssertFalse(app.buttons["downloads.row.edit"].exists,
                       "没打开行菜单时页面上不该有「编辑信息」入口")
        XCTAssertFalse(app.buttons["downloads.row.alignment"].exists,
                       "没打开行菜单时页面上不该有「对齐检查」入口")

        // 数据为空时页面要么是空态、要么是列表；只要求两者之一存在（不按数据条数断言）。
        let emptyState = element("downloads.empty")
        let searchField = app.textFields["downloads.search"]
        XCTAssertTrue(emptyState.exists || searchField.exists,
                      "下载页既没有空态也没有搜索框（页面可能已经崩了）")
        attachScreen("下载页-无行菜单入口")
    }

    // MARK: - 帮助方法

    private func openDownloads() {
        let tab = app.buttons["tab.downloads"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10), "没有下载 Tab")
        tab.tap()
    }

    /// 打开右上角「⋯」菜单，并等到「导入本地音乐」真的可点（`isHittable`）。
    /// 不能只看 `exists`：iOS 27 的 Menu 项在弹出动画完成前就会出现在 AX 树里（屏外/不可点），
    /// 直接 `tap()` 会触发 `Failed to scroll to visible`（run85 的 `testClosingImportSheet...` 即此）。
    private func openMoreMenu() {
        let more = element("downloads.more")
        if more.waitForExistence(timeout: 10) {
            // 工具栏「⋯」是 Other（34×34）：直接 tap 会走 AX scroll-to-visible，在跑慢/正在刷新时
            // 会抛 `Failed to scroll to visible`（probe run7）；按坐标点点它，不走滚动动作。
            _ = waitUntil(timeout: 5) { more.exists && more.isHittable }
            for _ in 0..<3 {
                more.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
                if waitForImportMenuReady() { return }
                _ = RunLoop.current.run(until: Date().addingTimeInterval(0.3))
            }
            return
        }
        let fallback = app.buttons["更多"].firstMatch
        XCTAssertTrue(fallback.waitForExistence(timeout: 5),
                      "下载页没有「⋯」入口（集成时需把 LocalLibraryModel 传进 DownloadsScreen）")
        fallback.tap()
        _ = waitForImportMenuReady()
    }

    private func waitForImportMenuReady() -> Bool {
        let item = app.buttons["downloads.import"]
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline {
            if item.exists, item.isHittable { return true }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return item.exists && item.isHittable
    }

    private func tapMenuEntry(identifier: String, label: String) {
        let byID = app.buttons[identifier].firstMatch
        if waitUntil(timeout: 4, { byID.exists && byID.isHittable }) {
            byID.tap()
            settle()
            return
        }
        let byLabel = app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
        if byLabel.waitForExistence(timeout: 5), byLabel.isHittable {
            byLabel.tap()
            settle()
            return
        }
        let anyByLabel = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", label)).firstMatch
        XCTAssertTrue(anyByLabel.waitForExistence(timeout: 5), "更多菜单里没有「\(label)」")
        anyByLabel.tap()
        settle()
    }

    private func attachScreen(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func row(containing text: String) -> XCUIElement {
        let predicate = NSPredicate(format: "identifier == %@ AND label CONTAINS %@",
                                    "downloads.row", text)
        return app.buttons.matching(predicate).firstMatch
    }

    /// 与 DownloadsUITests 同一套列表滚动口径（U55 头图变高后 `app.swipeUp()` 会从头图区起手不滚列表）：
    /// 在列表可见带内小步拖动，先回顶再向下找。只改测试滚动辅助，断言不变。
    private func revealRow(_ text: String, swipes: Int = 14) -> XCUIElement {
        let band = listBand()
        var target = row(containing: text)
        if target.exists, target.isHittable,
           target.frame.midY >= band.lowerBound, target.frame.midY <= band.upperBound {
            return target
        }
        for _ in 0..<6 { dragList(up: false, distance: 220) }
        for _ in 0..<swipes {
            target = row(containing: text)
            if target.exists {
                let midY = target.frame.midY
                if target.isHittable, midY >= band.lowerBound, midY <= band.upperBound {
                    return target
                }
                dragList(up: midY > band.upperBound)
            } else {
                dragList(up: true)
            }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        return row(containing: text)
    }

    private func listBand() -> ClosedRange<CGFloat> {
        let footer = app.textFields["downloads.search"]
        let top = footer.exists ? footer.frame.maxY + 8 : app.frame.height * 0.55
        let bottom = max(top + 80, app.frame.height - 170)
        return top...bottom
    }

    private func dragList(up: Bool, distance: CGFloat = 150) {
        let band = listBand()
        let x = app.frame.midX
        let startY = up ? min(band.upperBound - 12, band.lowerBound + distance + 12)
                        : max(band.lowerBound + 12, band.upperBound - distance - 12)
        let endY = up ? max(band.lowerBound + 12, startY - distance)
                      : min(band.upperBound - 12, startY + distance)
        let origin = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        let start = origin.withOffset(CGVector(dx: x, dy: startY))
        let end = origin.withOffset(CGVector(dx: x, dy: endY))
        start.press(forDuration: 0.05, thenDragTo: end)
        _ = RunLoop.current.run(until: Date().addingTimeInterval(0.25))
    }

    private func settle() {
        _ = RunLoop.current.run(until: Date().addingTimeInterval(0.5))
    }

    private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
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
