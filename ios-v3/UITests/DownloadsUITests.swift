import XCTest

/// M5 片 2（下载域）UI 判据：三组/筛选/范围/左滑/编辑多选/未解决/播放页入口。
final class DownloadsUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["JZ_DEMO"] = "1"
        app.launchEnvironment["JZ_SKIP_SPLASH"] = "1"
        app.launch()
    }

    // MARK: - 三组与头图

    func testGroupsCountSizeAndRowsAppear() {
        openDownloads()
        let count = element("downloads.count")
        XCTAssertTrue(count.waitForExistence(timeout: 10), "下载页没有首数")
        XCTAssertFalse(count.label.isEmpty, "首数文本为空")
        let size = element("downloads.size")
        XCTAssertTrue(size.waitForExistence(timeout: 5), "下载页没有体积")
        XCTAssertFalse(size.label.isEmpty, "体积文本为空")
        XCTAssertTrue(element("downloads.row").waitForExistence(timeout: 10), "下载页没有行")

        let groups = [("downloads.group.active", "进行中"),
                      ("downloads.group.completed", "已完成"),
                      ("downloads.group.failed", "失败")]
        for (identifier, title) in groups {
            let header = revealElement(identifier)
            XCTAssertTrue(header.waitForExistence(timeout: 10), "下载页缺少分组：\(title)")
            XCTAssertTrue(header.label.contains(title), "分组标题不是「\(title)」：\(header.label)")
        }
    }

    // MARK: - 系统大标题「下载」+ 96 渐变头图「我的下载」+ 摘要 + 歌手胶囊

    func testHeaderShowsMyDownloadsBanner() {
        openDownloads()
        // 大标题由系统 `.navigationTitle("下载")` 承担；`screen.downloads` 挂在可见的头图标题上。
        let navBar = app.navigationBars["下载"]
        let navTitle = app.staticTexts["下载"]
        XCTAssertTrue(navBar.waitForExistence(timeout: 6) || navTitle.waitForExistence(timeout: 6),
                      "下载页缺少系统大标题「下载」")
        let title = app.staticTexts["screen.downloads"]
        XCTAssertTrue(title.waitForExistence(timeout: 10), "下载页没有头图标题 screen.downloads")
        XCTAssertEqual(title.label, "我的下载", "头图标题应为「我的下载」")
        XCTAssertTrue(element("downloads.count").waitForExistence(timeout: 8), "头图没有首数")
        XCTAssertTrue(element("downloads.size").exists, "头图没有体积")
        XCTAssertTrue(app.buttons["downloads.playAll"].exists, "头图缺「播放全部」")
        XCTAssertTrue(app.buttons["downloads.shuffle"].exists, "头图缺「随机」")
        XCTAssertTrue(app.buttons["downloads.saveLocation"].exists, "头图缺保存位置")
        XCTAssertTrue(element("downloads.path").exists, "头图缺路径")
        // G-4：保存位置只有一条 breadcrumb（不再 `displayName › path` 重复）。
        XCTAssertEqual(element("downloads.path").label, "JZ 音乐 › Download/Music",
                       "保存位置 breadcrumb 应统一为 JZ 音乐 › Download/Music")
        // G-3：非空态也要有可见导入入口（不再只藏在右上角「⋯」）。
        XCTAssertTrue(app.buttons["downloads.importEntry"].exists, "非空态缺可见「导入」入口")
        XCTAssertTrue(app.buttons["downloads.artistChip.all"].exists, "缺「全部」歌手胶囊")
    }

    // MARK: - 页头随列表滚走（大标题自动折叠，页头不再固定占上半屏）

    func testHeaderScrollsAwayWithList() {
        openDownloads()
        let playAll = app.buttons["downloads.playAll"]
        XCTAssertTrue(playAll.waitForExistence(timeout: 10), "头图缺「播放全部」")
        for _ in 0..<3 { dragList(up: true, distance: 260) }
        // 页头滚出 List 后可能已被回收（不在 AX 树）；先查 exists 再查 isHittable，避免读已消失元素的属性。
        XCTAssertTrue(waitUntil(timeout: 6) { !playAll.exists || !playAll.isHittable },
                      "上滑后页头（我的下载 / 播放全部 / 歌手条）没有随列表滚走")
        XCTAssertTrue(element("downloads.row").waitForExistence(timeout: 5),
                      "页头滚走后列表行不可见")
    }

    // MARK: - G-3：空态「导入本地音乐」主按钮 → ImportSheet

    func testEmptyDownloadsShowsImportCallToAction() {
        // 空下载列表是独立 demo 场景（不删除任何真实/已迁移数据）：仅 DEBUG + `JZ_DEMO_EMPTY_DOWNLOADS=1`。
        app.terminate()
        let emptyApp = XCUIApplication()
        emptyApp.launchEnvironment["JZ_DEMO"] = "1"
        emptyApp.launchEnvironment["JZ_SKIP_SPLASH"] = "1"
        emptyApp.launchEnvironment["JZ_DEMO_EMPTY_DOWNLOADS"] = "1"
        emptyApp.launch()
        let tab = emptyApp.buttons["tab.downloads"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10), "空态用例没有下载 Tab")
        tab.tap()
        XCTAssertTrue(emptyApp.staticTexts["downloads.empty"].waitForExistence(timeout: 10),
                      "空下载页没有「还没有下载的歌」")
        XCTAssertTrue(emptyApp.staticTexts["screen.downloads"].waitForExistence(timeout: 8),
                      "空下载页没有头图标题 screen.downloads（r116 行为：空库也保留 List 头）")
        let cta = emptyApp.buttons["downloads.empty.import"]
        XCTAssertTrue(cta.waitForExistence(timeout: 8), "空下载页缺「导入本地音乐」主按钮（G-3）")
        cta.tap()
        XCTAssertTrue(emptyApp.buttons["import.pickFile"].waitForExistence(timeout: 10),
                      "点空态 CTA 没有打开导入弹层")
        emptyApp.buttons["import.close"].tap()
        XCTAssertTrue(emptyApp.buttons["downloads.empty.import"].waitForExistence(timeout: 8),
                      "关闭导入弹层后没有回到空态")
    }

    // MARK: - G-3：非空态可见导入入口 → ImportSheet

    func testImportEntryOpensImportSheetFromNonEmptyDownloads() {
        openDownloads()
        let entry = app.buttons["downloads.importEntry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "非空下载页没有可见「导入」入口")
        entry.tap()
        XCTAssertTrue(element("import.section.files").waitForExistence(timeout: 10),
                      "点「导入」没有打开导入弹层")
        XCTAssertTrue(app.buttons["import.pickFile"].waitForExistence(timeout: 5),
                      "导入弹层没有「选择文件」")
        XCTAssertFalse(app.buttons["import.folder.import"].exists,
                       "未勾选时不应出现「认领所选」按钮")
        app.buttons["import.close"].tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !element("import.close").exists },
                      "导入弹层没有关闭")
        XCTAssertTrue(element("screen.downloads").waitForExistence(timeout: 10),
                      "关闭后没回下载页")
    }

    // MARK: - G-7：下载行回旧版右列两行（状态点+时长 / 音质·体积）+ 状态行只留「下载完成」

    func testCompletedRowRightColumnUsesTwoLineLayout() {
        openDownloads()
        let target = revealRow("晴天")
        XCTAssertTrue(target.waitForExistence(timeout: 10), "没有晴天行")

        // 右列（状态点+时长 / 音质·体积）画在主行按钮内；按钮朗读标签包含右列信息（T4 行标签口径）。
        XCTAssertTrue(target.label.contains("04:00"),
                      "右列上行缺时长 04:00；行标签：\(target.label)")
        XCTAssertTrue(target.label.contains("高品 · 3.2 MB"),
                      "右列下行缺「高品 · 3.2 MB」（音质·体积）；行标签：\(target.label)")

        // 状态行是主行按钮的兄弟元素：已完成只留「下载完成」，不再拼「下载完成 · 音质 · 体积」。
        let done = app.staticTexts.matching(
            NSPredicate(format: "identifier == %@ AND label == %@",
                        "downloads.row.status", "下载完成")).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 8),
                      "已完成行状态行应只留「下载完成」（不再拼 下载完成 · 音质 · 体积）")
        let oldStyle = app.staticTexts.matching(
            NSPredicate(format: "identifier == %@ AND label CONTAINS %@",
                        "downloads.row.status", "下载完成 ·")).firstMatch
        XCTAssertFalse(oldStyle.exists, "已完成状态行仍有旧的「下载完成 · …」")
    }

    func testArtistChipsFilterAndAllRestores() {
        openDownloads()
        let all = app.buttons["downloads.artistChip.all"]
        XCTAssertTrue(all.waitForExistence(timeout: 8), "歌手胶囊条没有「全部」")
        let jay = app.buttons["downloads.artistChip.周杰伦"]
        var attempts = 0
        while !(jay.exists && jay.isHittable) && attempts < 6 {
            all.swipeLeft()
            attempts += 1
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        XCTAssertTrue(jay.exists && jay.isHittable, "歌手胶囊条里找不到「周杰伦」")
        jay.tap()
        // U55 头图更高后，筛选结果的「晴天」在首屏外（按 createdAt 倒序是周杰伦的最后一条已完成）→ 滚到它。
        let sunny = revealRow("晴天")
        XCTAssertTrue(sunny.waitForExistence(timeout: 10), "选周杰伦后没有晴天")
        XCTAssertTrue(rowGone("downloads.row", containing: "Yesterday"),
                      "选周杰伦后不该还有 The Beatles 的 Yesterday")
        XCTAssertTrue(waitUntil(timeout: 6) { jay.isSelected }, "歌手胶囊选中后没有选中态")

        // 页头（歌手胶囊条）已随列表滚走：先回顶再改筛选。
        for _ in 0..<8 { dragList(up: false, distance: 240) }
        attempts = 0
        while !(all.exists && all.isHittable) && attempts < 6 {
            jay.swipeRight()
            attempts += 1
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        XCTAssertTrue(all.exists && all.isHittable, "滑不回「全部」")
        all.tap()
        XCTAssertTrue(revealRow("Yesterday").waitForExistence(timeout: 10),
                      "点全部后 Yesterday 没回来")
    }

    // MARK: - 本页搜索 + 歌手筛选 = 并且

    func testSearchAndArtistFilterAreBothRequired() {
        openDownloads()
        let field = app.textFields["downloads.search"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "下载页没有本页搜索框")
        field.tap()
        field.typeText("yest")

        XCTAssertTrue(row("downloads.row", containing: "Yesterday").waitForExistence(timeout: 10),
                      "搜 yest 后没有 Yesterday")
        for other in ["晴天", "稻香", "温柔", "七里香", "简单爱", "夜曲"] {
            XCTAssertTrue(rowGone("downloads.row", containing: other),
                          "搜 yest 后不该出现：\(other)")
        }

        // 搜索聚焦时页头（含歌手胶囊/全部歌手）折叠，键盘不挡结果（需求 §1.1）。
        XCTAssertTrue(waitUntil(timeout: 6) { !app.buttons["downloads.artistChip.all"].exists },
                      "搜索聚焦时下载页头没有折叠")
        // 与旧版 `.searchable` 一致：回车提交收起键盘，页头恢复，再做「搜索 + 歌手筛选」组合。
        field.typeText("\n")
        XCTAssertTrue(waitUntil(timeout: 8) { !app.keyboards.element.exists },
                      "搜索提交后键盘没有收起")
        XCTAssertTrue(app.buttons["downloads.artistChip.all"].waitForExistence(timeout: 8),
                      "键盘收起后歌手胶囊条没有恢复")

        // 旧版排布：歌手胶囊之后才是「全部歌手」菜单，横向滑到它再点。
        let filter = app.buttons["downloads.artistFilter"]
        var filterAttempts = 0
        while !(filter.exists && filter.isHittable) && filterAttempts < 6 {
            app.buttons["downloads.artistChip.all"].swipeLeft()
            filterAttempts += 1
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.3))
        }
        XCTAssertTrue(filter.exists && filter.isHittable, "没有歌手筛选")
        filter.tap()
        let jay = app.buttons["downloads.artist.周杰伦"].firstMatch
        XCTAssertTrue(jay.waitForExistence(timeout: 5), "歌手筛选里没有周杰伦")
        jay.tap()

        XCTAssertTrue(element("downloads.search.empty").waitForExistence(timeout: 10),
                      "搜索 + 歌手筛选无结果时没有空态文案")
        XCTAssertTrue(rowGone("downloads.row", containing: "Yesterday"),
                      "搜索与歌手筛选应是并且关系，Yesterday 不该还在")
    }

    // MARK: - 进度指示只在下载中行

    func testProgressOnlyOnDownloadingRow() {
        openDownloads()
        XCTAssertTrue(row("downloads.row", containing: "简单爱").waitForExistence(timeout: 15),
                      "没有下载中行")
        let progress = app.descendants(matching: .any)
            .matching(identifier: "downloads.row.progress")
        XCTAssertTrue(waitUntil(timeout: 10) { progress.count == 1 },
                      "进度指示应只出现在下载中的那一行，实际 \(progress.count) 个")
        // 状态行是行按钮的兄弟元素（SongRow 只给标题/副标题），不在行 label 里，要按标识符查。
        let downloadingStatus = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == %@ AND label CONTAINS %@",
                        "downloads.row.status", "下载中")).firstMatch
        XCTAssertTrue(downloadingStatus.waitForExistence(timeout: 10),
                      "没有「下载中」状态行")
    }

    // MARK: - R4：整行命中区（状态条 / 编辑勾选圈也能点；旧版整行可点/可选）

    func testStatusLineAndSelectionCircleAreTappable() {
        openDownloads()
        // 1) 点已完成行的状态文字（「已完成 · …」）→ 与主行同一动作：起播并自动开播放页。
        let target = revealRow("温柔")
        XCTAssertTrue(target.waitForExistence(timeout: 10), "没有温柔行")
        // 状态行文案是 FailureCopy.downloadDone =「下载完成」（分组标题才叫「已完成」）；run89 红在这条断言写错文案。
        let status = app.staticTexts.matching(
            NSPredicate(format: "identifier == %@ AND label CONTAINS %@",
                        "downloads.row.status", "下载完成")).firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 8), "找不到「下载完成」状态条")
        status.tap()
        XCTAssertTrue(app.buttons["player.close"].waitForExistence(timeout: 12),
                      "点已完成行状态条应自动打开播放页（R4/P6）")
        let title = element("player.title")
        XCTAssertTrue(title.waitForExistence(timeout: 8), "播放页没有标题 player.title")
        XCTAssertTrue(waitUntil(timeout: 8) { title.label == "温柔" },
                      "状态条点播当前曲应为「温柔」，实际：\(title.label)")
        app.buttons["player.close"].tap()
        XCTAssertTrue(waitUntil(timeout: 8) { !app.buttons["player.close"].exists }, "播放页没关掉")

        // 2) 编辑态点左侧勾选圈 → 选中；再点取消（旧版整行可选；现在圆圈是 44pt 按钮）。
        let edit = app.buttons["downloads.edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 8), "没有编辑入口")
        edit.tap()
        let circles = app.buttons.matching(identifier: "downloads.row.select")
        var circle: XCUIElement?
        let deadline = Date().addingTimeInterval(8)
        while Date() < deadline, circle == nil {
            circle = circles.allElementsBoundByIndex.first { $0.exists && $0.isHittable }
            if circle == nil {
                _ = RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            }
        }
        XCTAssertNotNil(circle, "编辑态没有可点的勾选圈（downloads.row.select）")
        circle?.tap()
        XCTAssertTrue(app.staticTexts["已选 1 首"].waitForExistence(timeout: 6),
                      "点勾选圈未选中（没有「已选 1 首」）")
        circle?.tap()
        XCTAssertTrue(waitUntil(timeout: 6) { !app.staticTexts["已选 1 首"].exists },
                      "再点勾选圈未取消选择")
        edit.tap()
    }

    // MARK: - P6：点已完成行 = 起播 + 自动打开播放页（旧版 DownloadsTabView 同款；编辑/失败/重下不自动开）

    func testTappingCompletedRowAutoOpensPlayer() {
        openDownloads()
        let target = revealRow("晴天")
        XCTAssertTrue(target.waitForExistence(timeout: 10), "没有晴天行")
        target.tap()
        XCTAssertTrue(app.buttons["player.close"].waitForExistence(timeout: 12),
                      "点已完成下载行应自动打开播放页（P6）")
        let title = element("player.title")
        XCTAssertTrue(title.waitForExistence(timeout: 8), "播放页没有标题 player.title")
        XCTAssertTrue(waitUntil(timeout: 8) { title.label == "晴天" },
                      "播放页当前曲应为「晴天」，实际：\(title.label)")
        app.buttons["player.close"].tap()
        XCTAssertTrue(waitUntil(timeout: 8) { !app.buttons["player.close"].exists }, "播放页没关掉")
    }

    // MARK: - 左滑重试

    func testRetryFailedRowLeavesFailedGroup() {
        openDownloads()
        let failed = revealRow("七里香")
        XCTAssertTrue(failed.waitForExistence(timeout: 10), "没有失败行")
        XCTAssertTrue(element("downloads.group.failed").exists, "失败组不在")
        failed.swipeLeft()
        let retry = app.buttons["downloads.row.retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5), "左滑没有重试按钮")
        retry.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !element("downloads.group.failed").exists },
                      "重试后失败组还在")
        // 重试后「七里香」移到最上面的进行中组：当前位置在底部，要滚回顶部找它。
        XCTAssertTrue(revealRow("七里香").waitForExistence(timeout: 10),
                      "重试后行不见了")
    }

    // MARK: - 左滑删除

    func testSwipeDeleteCompletedRow() {
        openDownloads()
        let target = revealRow("温柔")
        XCTAssertTrue(target.waitForExistence(timeout: 10), "没有温柔行")
        target.swipeLeft()
        let delete = app.buttons["downloads.row.delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "左滑没有删除按钮")
        delete.tap()
        XCTAssertTrue(rowGone("downloads.row", containing: "温柔"), "删除后温柔还在")
    }

    // MARK: - 编辑态多选删除（二次确认）

    func testEditModeMultiDeleteNeedsConfirm() {
        openDownloads()
        let edit = app.buttons["downloads.edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 10), "没有编辑入口")
        edit.tap()

        let first = revealRow("晴天")
        let second = revealRow("稻香")
        XCTAssertTrue(first.waitForExistence(timeout: 10), "编辑态没有晴天行")
        XCTAssertTrue(second.waitForExistence(timeout: 10), "编辑态没有稻香行")
        first.tap()
        second.tap()

        let deleteSelected = element("downloads.deleteSelected")
        XCTAssertTrue(deleteSelected.waitForExistence(timeout: 5), "编辑态没有删除按钮")
        deleteSelected.tap()
        let confirm = element("downloads.deleteConfirm")
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "没有二次确认按钮")
        confirm.tap()

        XCTAssertTrue(rowGone("downloads.row", containing: "晴天"), "晴天没删掉")
        XCTAssertTrue(rowGone("downloads.row", containing: "稻香"), "稻香没删掉")
    }

    // MARK: - 未解决清单

    func testUnresolvedSheetListsFailedAndFileMissing() {
        openDownloads()
        let unresolved = app.buttons["downloads.unresolved"]
        XCTAssertTrue(unresolved.waitForExistence(timeout: 10), "没有未解决清单入口")
        unresolved.tap()
        let text = element("downloads.unresolved.text")
        XCTAssertTrue(text.waitForExistence(timeout: 10), "未解决清单没有内容")
        XCTAssertTrue(text.label.contains("七里香"), "未解决清单缺失败的七里香：\(text.label)")
        XCTAssertTrue(text.label.contains("夜曲"), "未解决清单缺文件丢失的夜曲：\(text.label)")
    }

    // MARK: - 播放页下载入口 = 同一面板

    func testPlayerDownloadEntryOpensUnifiedPanel() {
        openPlayer()
        let entry = app.buttons["player.download"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "播放页没有下载入口")
        entry.tap()
        XCTAssertTrue(element("sheet.download").waitForExistence(timeout: 10), "下载面板没打开")
        for tier in ["standard", "high", "lossless"] {
            XCTAssertTrue(app.buttons["sheet.download.tier.\(tier)"].waitForExistence(timeout: 5),
                          "下载面板缺少档位：\(tier)")
        }
    }

    // MARK: - 拖动指示条 = 可下拉关闭（独立裁判 R11：不再只是装饰）

    func testDownloadPanelDragHandleDismisses() {
        openPlayer()
        let entry = app.buttons["player.download"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10), "播放页没有下载入口")
        entry.tap()
        XCTAssertTrue(element("sheet.download").waitForExistence(timeout: 10), "下载面板没打开")

        let handle = element("sheet.download.handle")
        XCTAssertTrue(handle.waitForExistence(timeout: 5), "下载面板没有拖动指示条")
        let start = handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = start.withOffset(CGVector(dx: 0, dy: 140))
        start.press(forDuration: 0.05, thenDragTo: end)
        XCTAssertTrue(waitUntil(timeout: 8) { !element("sheet.download").exists },
                      "向下拖动指示条后面板没关闭")

        // 既有「关闭」路径仍通：重新打开再点「关闭」。
        XCTAssertTrue(waitUntil(timeout: 6) { entry.exists && entry.isHittable },
                      "面板关闭后播放页下载入口不可点")
        entry.tap()
        XCTAssertTrue(element("sheet.download").waitForExistence(timeout: 10), "重新打开下载面板失败")
        let close = app.buttons["sheet.download.close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5), "下载面板没有「关闭」按钮")
        close.tap()
        XCTAssertTrue(waitUntil(timeout: 8) { !element("sheet.download").exists },
                      "点「关闭」后面板没关闭")
    }

    // MARK: - 帮助方法

    private func openDownloads() {
        let tab = app.buttons["tab.downloads"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10), "没有下载 Tab")
        tab.tap()
    }

    private func openPlayer() {
        let mini = app.buttons["player.mini"]
        XCTAssertTrue(mini.waitForExistence(timeout: 20), "演示迷你播放条没出现")
        mini.tap()
        if !app.buttons["player.close"].waitForExistence(timeout: 6) {
            mini.tap()
        }
        XCTAssertTrue(app.buttons["player.close"].waitForExistence(timeout: 8), "播放页没打开")
    }

    /// 列表可见带：搜索框下沿 → 底栏上方（r110 误删，r111 恢复；revealRow/dragList 依赖）。
    private func listBand() -> ClosedRange<CGFloat> {
        let footer = app.textFields["downloads.search"]
        let top = footer.exists ? footer.frame.maxY + 8 : app.frame.height * 0.55
        let bottom = max(top + 80, app.frame.height - 170)
        return top...bottom
    }

    /// 在列表可见区内纵向小步拖动（不从头图/底栏起手；r110 误删，r111 恢复）。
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

    /// 把目标行滚进**可点/可左滑的可见带**。
    /// U55 的 96 头图 + 歌手条 + 搜索行约 380pt：`app.swipeUp()` 从屏幕中心起手会落在固定的头图区（不滚列表），
    /// 且快速整屏甩动会越过目标行。改为在**列表可见区**内小步拖动（约 150pt/步），先回顶再向下找；
    /// 行已存在但偏上/偏下时按方向小步纠偏。只改测试滚动辅助，业务断言不变。
    private func revealRow(_ text: String, swipes: Int = 14) -> XCUIElement {
        // r109/r111 慢 runner 两次红「没有温柔行」：根因是旧逻辑要求行落在 210pt 窄带内，拖一下滚动可能
        // 越过整条带（行在带上方/下方来回跳）→ 循环永不返回；改为只要求「可点（isHittable）」，方向按
        // 行中心相对屏心中点判断；不可点/不在 AX 时继续小步拖。等布局与稳定 frame 仍保留。
        _ = app.textFields["downloads.search"].waitForExistence(timeout: 10)
        _ = element("downloads.row").waitForExistence(timeout: 12)
        _ = RunLoop.current.run(until: Date().addingTimeInterval(0.4))
        let midScreen = app.frame.midY
        // 先回顶（重试用例：七里香从失败组移到最上面进行中组；不回顶时目标在上方且不在 AX 树，
        // 旧逻辑会一路向下滚越滚越远——r112 实红「重试后行不见了」）。
        for _ in 0..<8 { dragList(up: false, distance: 240) }
        var target = row("downloads.row", containing: text)
        for _ in 0..<(swipes + 10) {
            target = row("downloads.row", containing: text)
            if isHittableSafely(target) { return target }
            if let f = stableFrame(target) {
                dragList(up: f.midY > midScreen)
            } else {
                dragList(up: true)
            }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return row("downloads.row", containing: text)
    }

    /// 安全版 frame：懒加载/滚动中元素可能 exists=true 但快照已消失或 frame 无效；无效返回 nil（继续滚）。
    private func stableFrame(_ target: XCUIElement) -> CGRect? {
        guard target.exists else { return nil }
        _ = RunLoop.current.run(until: Date().addingTimeInterval(0.35))
        guard target.exists else { return nil }
        let f = target.frame
        guard f.width > 0, f.height > 0,
              f.minX.isFinite, f.minY.isFinite, f.maxX.isFinite, f.maxY.isFinite,
              f.midX.isFinite, f.midY.isFinite else { return nil }
        return f
    }

    private func isHittableSafely(_ target: XCUIElement) -> Bool {
        guard stableFrame(target) != nil else { return false }
        return target.isHittable
    }

    private func revealElement(_ identifier: String, swipes: Int = 6) -> XCUIElement {
        var target = element(identifier)
        var attempts = 0
        while !target.exists && attempts < swipes {
            app.swipeUp()
            attempts += 1
            target = element(identifier)
        }
        return target
    }

    private func row(_ identifier: String, containing text: String) -> XCUIElement {
        let predicate = NSPredicate(format: "identifier == %@ AND label CONTAINS %@",
                                    identifier, text)
        return app.buttons.matching(predicate).firstMatch
    }

    private func rowGone(_ identifier: String, containing text: String,
                         timeout: TimeInterval = 10) -> Bool {
        waitUntil(timeout: timeout) { !row(identifier, containing: text).exists }
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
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
