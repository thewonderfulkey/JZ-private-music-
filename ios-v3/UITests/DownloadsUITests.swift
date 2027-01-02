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
        // M8-12：体积按最大适用单位换算（不再是固定的「xxxx MB」）。
        XCTAssertTrue(waitUntil(timeout: 5) {
            let label = size.label
            return label.range(of: "^[0-9]+(\\.[0-9]+)? (B|KB|MB|GB|TB)$",
                               options: .regularExpression) != nil
        }, "体积文案不是最大适用单位格式：\(size.label)")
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

    // MARK: - M8-11 T3：下载页定位当前播放

    func testLocateButtonIsAvailableAndFindsCurrentDownload() {
        openDownloads()
        let locate = app.buttons["downloads.locate"]
        XCTAssertTrue(locate.waitForExistence(timeout: 10), "下载页没有定位按钮 downloads.locate")
        locate.tap()
        XCTAssertTrue(waitUntil(timeout: 8) { self.app.buttons["downloads.row"].firstMatch.exists },
                      "点定位后下载歌曲行消失")
    }

    // MARK: - M8-12（2026-12-26）：搜索框替代歌手筛选；旧入口（歌手筛选/保存位置/左侧导入）必须消失

    func testSearchFiltersByArtistAndRemovedDownloadEntriesAreAbsent() {
        openDownloads()
        XCTAssertFalse(app.buttons["downloads.artistFilter"].exists,
                       "下载页不应再有按歌手筛选按钮（搜索框替代）")
        XCTAssertFalse(app.buttons["downloads.importEntry"].exists,
                       "下载页不应再有左侧导入按钮（改走三点菜单）")
        XCTAssertFalse(element("downloads.saveLocation").exists,
                       "下载页不应再显示保存位置（只在设置页保留）")
        XCTAssertFalse(element("downloads.path").exists,
                       "下载页不应再显示保存路径")
        let search = app.textFields["downloads.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 10), "下载页没有搜索框")
        // T60：搜索聚焦时头部保留（与收藏页一致），键盘+头部会把结果挤出可视区；
        // 用坐标点搜索（避免 AX scroll-to-visible 环境超时），输入后点键盘外收键盘再看过滤结果。
        search.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        search.typeText("beat")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).tap()
        XCTAssertTrue(waitUntil(timeout: 6) { !app.keyboards.element.exists },
                      "点键盘外收起键盘失败（T60 搜索后看结果的前置）")
        XCTAssertTrue(waitUntil(timeout: 8) {
            self.row("downloads.row", containing: "Yesterday").exists
        }, "搜索 beat 没有筛出 The Beatles 的 Yesterday")
        XCTAssertFalse(row("downloads.row", containing: "周杰伦").exists,
                       "搜索 beat 不应残留周杰伦")
        XCTAssertFalse(element("downloads.search.empty").exists,
                       "搜索 beat 不应显示空态")
    }

    // MARK: - 系统大标题「下载」+ 96 渐变头图「我的下载」+ 摘要 + 歌手胶囊


    // MARK: - 页头随列表滚走（大标题自动折叠，页头不再固定占上半屏）


    // MARK: - T49/T51：头图、收藏页同款胶囊操作行、搜索框顺序；多选与三点同在导航栏一行

    func testHeaderActionsAndSearchSitBelowBanner() {
        openDownloads()
        let banner = app.staticTexts["screen.downloads"]
        XCTAssertTrue(banner.waitForExistence(timeout: 10), "下载页没有头图标题 screen.downloads")
        let more = app.buttons["downloads.more"]
        let edit = app.buttons["downloads.edit"]
        let playAll = app.buttons["downloads.playAll"]
        let shuffle = app.buttons["downloads.shuffle"]
        let locate = app.buttons["downloads.locate"]
        let search = app.textFields["downloads.search"]
        XCTAssertTrue(more.waitForExistence(timeout: 10), "下载页没有三点菜单")
        XCTAssertTrue(edit.waitForExistence(timeout: 8), "导航栏右上没有多选按钮 downloads.edit")
        XCTAssertTrue(playAll.waitForExistence(timeout: 8), "下载页没有播放全部按钮 downloads.playAll")
        XCTAssertTrue(shuffle.waitForExistence(timeout: 8), "下载页没有随机按钮 downloads.shuffle")
        XCTAssertTrue(locate.waitForExistence(timeout: 8), "下载页没有定位按钮 downloads.locate")
        XCTAssertTrue(search.waitForExistence(timeout: 8), "下载页没有搜索框 downloads.search")
        // T50：展开/紧凑两套文字同时渲染做交叉淡变，AX 里正式标识只能各出现一次（UI #56 曾因重复实红）。
        XCTAssertEqual(app.staticTexts.matching(identifier: "screen.downloads").count, 1,
                       "screen.downloads 在 AX 中应唯一（展开/紧凑只暴露激活那份）")
        XCTAssertEqual(app.staticTexts.matching(identifier: "downloads.count").count, 1,
                       "downloads.count 在 AX 中应唯一（展开/紧凑只暴露激活那份）")
        // T51：多选移到导航栏右上角，与左上三点同一行（都在头图卡片上方），不再是操作行的一员。
        XCTAssertLessThan(more.frame.maxY, banner.frame.minY,
                          "三点菜单应留在顶部导航栏（在头图上方）")
        XCTAssertLessThan(edit.frame.maxY, banner.frame.minY,
                          "多选应在顶部导航栏右上（在头图上方）")
        XCTAssertEqual(more.frame.midY, edit.frame.midY, accuracy: 8,
                       "多选应与三点保持在同一行")
        // T51：播放全部/随机/定位为收藏页同款胶囊行：头图下方同一行，定位靠右。
        for (title, button) in [("播放全部", playAll), ("随机", shuffle), ("定位", locate)] {
            XCTAssertGreaterThan(button.frame.minY, banner.frame.maxY,
                                 "\(title)应在「我的下载」头图卡片下方")
        }
        XCTAssertEqual(playAll.frame.midY, shuffle.frame.midY, accuracy: 2,
                       "播放全部/随机应在同一行")
        XCTAssertEqual(shuffle.frame.midY, locate.frame.midY, accuracy: 2,
                       "播放全部/随机/定位应在同一行")
        XCTAssertLessThan(playAll.frame.midX, shuffle.frame.midX, "播放全部应在随机左侧")
        XCTAssertGreaterThan(locate.frame.midX, shuffle.frame.midX, "定位应靠右")
        XCTAssertGreaterThan(search.frame.minY, locate.frame.maxY - 1,
                             "搜索框应在操作行下方")
    }

    // MARK: - T60（2026-12-28）：搜索聚焦时头图/图标与操作行保留（对齐收藏页，不再折叠隐藏）

    func testSearchKeepsHeaderBannerAndActionBarLikeFavorites() {
        openDownloads()
        let banner = app.staticTexts["screen.downloads"]
        let title = app.staticTexts["downloads.title"]
        let playAll = app.buttons["downloads.playAll"]
        let shuffle = app.buttons["downloads.shuffle"]
        let locate = app.buttons["downloads.locate"]
        let search = app.textFields["downloads.search"]
        XCTAssertTrue(banner.waitForExistence(timeout: 10), "下载页没有头图标题 screen.downloads")
        XCTAssertTrue(search.waitForExistence(timeout: 8), "下载页没有搜索框 downloads.search")
        // 等列表数据行就绪（避免初始加载中 AX 动作超时）：有已完成分组即说明列表已渲染。
        XCTAssertTrue(element("downloads.group.completed").waitForExistence(timeout: 10),
                      "下载页没有已完成分组")
        // T60：用坐标点搜索（避免 AX scroll-to-visible 在键盘/头部布局切换时偶发 kAXErrorCannotComplete）。
        search.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.keyboards.element.waitForExistence(timeout: 5), "点搜索框后键盘没有弹出")
        // T60：搜索聚焦后头部（大标题/头图卡/操作行）必须仍在，不能只剩搜索框。
        XCTAssertTrue(title.exists, "搜索聚焦后大标题 downloads.title 不应消失（T60）")
        XCTAssertTrue(banner.exists, "搜索聚焦后头图标题 screen.downloads 不应消失（T60）")
        XCTAssertTrue(playAll.exists, "搜索聚焦后播放全部不应消失（T60）")
        XCTAssertTrue(shuffle.exists, "搜索聚焦后随机不应消失（T60）")
        XCTAssertTrue(locate.exists, "搜索聚焦后定位不应消失（T60）")
        XCTAssertEqual(app.staticTexts.matching(identifier: "screen.downloads").count, 1,
                       "搜索聚焦后 screen.downloads 仍应唯一（T60）")
        search.typeText("beat")
        // 新口径头部保留，键盘弹起时结果区在下方；点键盘外收键盘（既有全局手势）后看过滤结果。
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).tap()
        XCTAssertTrue(waitUntil(timeout: 6) { !app.keyboards.element.exists },
                      "点键盘外收起键盘失败（T60）")
        XCTAssertTrue(waitUntil(timeout: 8) {
            self.row("downloads.row", containing: "Yesterday").exists
        }, "搜索聚焦并保持头部时仍应筛出 Yesterday（T60）")
        XCTAssertTrue(banner.exists, "输入关键词筛选后头图仍应保留（T60）")
        XCTAssertTrue(playAll.exists, "输入关键词筛选后操作行仍应保留（T60）")
    }

    // MARK: - T49/T50：头部随列表滚动逐帧收缩（先渐进、后并入紧凑条），操作行/搜索框仍可用；回顶恢复

    func testHeaderCollapsesWhileScrollingAndKeepsControls() {
        openDownloads()
        let title = app.staticTexts["downloads.title"]
        XCTAssertTrue(title.waitForExistence(timeout: 10), "下载页没有大标题 downloads.title")
        let search = app.textFields["downloads.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 8), "下载页没有搜索框")
        let expandedSearchY = search.frame.minY
        // T50：小幅慢滚（未到收起距离）→ 大标题仍在、搜索框已经上移：
        // 证明收缩是随滚动逐帧连续进行的，而不是“超过阈值瞬间切换”。
        dragListSteady(up: true, distance: 40)
        XCTAssertTrue(title.exists, "小幅滚动时大标题不应瞬间消失（T50 连续收缩）")
        XCTAssertLessThan(search.frame.minY, expandedSearchY - 5,
                          "小幅滚动后头部应已开始缩小（搜索框上移）")
        // 继续滚到紧凑摘要条。
        dragList(up: true, distance: 240)
        dragList(up: true, distance: 240)
        XCTAssertTrue(waitUntil(timeout: 6) { !title.exists },
                      "列表向下滚动后头部应收缩（大标题隐藏）")
        let banner = app.staticTexts["screen.downloads"]
        let locate = app.buttons["downloads.locate"]
        let edit = app.buttons["downloads.edit"]
        XCTAssertTrue(banner.waitForExistence(timeout: 5), "收缩后仍应显示「我的下载」摘要条")
        XCTAssertTrue(locate.waitForExistence(timeout: 5), "收缩后定位按钮仍在")
        XCTAssertTrue(edit.waitForExistence(timeout: 5), "收缩后导航栏多选按钮仍在")
        XCTAssertTrue(search.waitForExistence(timeout: 5), "收缩后搜索框仍在")
        XCTAssertTrue(locate.isHittable, "收缩后定位按钮仍可点")
        XCTAssertTrue(edit.isHittable, "收缩后导航栏多选按钮仍可点")
        XCTAssertTrue(search.isHittable, "收缩后搜索框仍可输入")
        XCTAssertLessThan(search.frame.minY, expandedSearchY - 40,
                          "收缩后搜索框应明显上移，给列表让出空间")
        for _ in 0..<8 { dragList(up: false, distance: 240) }
        XCTAssertTrue(title.waitForExistence(timeout: 8), "滚回顶部后头部应恢复展开")
    }

    // MARK: - T49：空态「导入本地音乐」主按钮 → 导入页 → 关闭回空态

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
        XCTAssertFalse(emptyApp.buttons["downloads.empty.importAppFolder"].exists,
                       "空态不应再有「从 JZ 音乐文件夹导入」第二个入口（T49）")
        cta.tap()
        XCTAssertTrue(emptyApp.buttons["import.pickFiles"].waitForExistence(timeout: 10),
                      "点空态 CTA 没有打开导入页（T49 恢复 T31 前口径）")
        XCTAssertTrue(emptyApp.buttons["import.close"].exists,
                      "导入页应有「关闭」；点导入入口应先开导入页，不直达系统选择器（T49）")
        emptyApp.buttons["import.close"].tap()
        XCTAssertTrue(emptyApp.buttons["downloads.empty.import"].waitForExistence(timeout: 8),
                      "关闭导入页后没有回到空态")
    }

    // MARK: - T49：非空态导入入口 = 三点菜单（只有导入本地音乐；入口先开导入页）

    // 测试名被 G36 的 TEST_NAMES 钉住，保留原名；T49 行为：入口先开导入页，页内再点「选择文件」。
    func testMoreMenuImportOpensImportSheetAndLegacyEntriesAreAbsent() {
        openDownloads()
        let more = app.buttons["downloads.more"]
        XCTAssertTrue(more.waitForExistence(timeout: 10), "下载页没有三点菜单")
        more.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let importItem = app.buttons["downloads.import"]
        XCTAssertTrue(importItem.waitForExistence(timeout: 8), "三点菜单里没有「导入本地音乐」")
        XCTAssertFalse(app.buttons["downloads.importAppFolder"].exists,
                       "三点菜单不应再有「从 JZ 音乐文件夹导入」（重复设计，T49）")
        XCTAssertFalse(element("downloads.storageAudit").exists,
                       "三点菜单不应再有存储自检")
        XCTAssertFalse(element("downloads.completion").exists,
                       "三点菜单不应再有补全进度")
        importItem.tap()
        XCTAssertTrue(element("import.section.files").waitForExistence(timeout: 10),
                      "点「导入本地音乐」没有打开导入页（T49）")
        XCTAssertTrue(app.buttons["import.pickFiles"].waitForExistence(timeout: 5),
                      "导入页没有「选择文件」")
        XCTAssertTrue(app.buttons["import.close"].exists, "导入页没有关闭按钮")
        XCTAssertFalse(element("folderImport.row").exists,
                       "导入页不得再显示 App 内歌曲列表")
        app.buttons["import.close"].tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !element("import.close").exists },
                      "导入页没有关闭")
        XCTAssertTrue(element("screen.downloads").waitForExistence(timeout: 10),
                      "关闭后没回下载页")
    }

    // MARK: - T49：导入页点「选择文件」才弹系统多选文件选择器

    func testImportSheetChooseFileOpensSystemPicker() {
        openDownloads()
        let more = app.buttons["downloads.more"]
        XCTAssertTrue(more.waitForExistence(timeout: 10), "下载页没有三点菜单")
        more.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let importItem = app.buttons["downloads.import"]
        XCTAssertTrue(importItem.waitForExistence(timeout: 8), "三点菜单里没有「导入本地音乐」")
        importItem.tap()
        let chooseFile = app.buttons["import.pickFiles"]
        XCTAssertTrue(chooseFile.waitForExistence(timeout: 10), "导入页没有「选择文件」按钮")
        chooseFile.tap()
        XCTAssertTrue(systemFilePickerAppears(in: app),
                      "点导入页「选择文件」没有弹系统文件选择器")
    }

    // MARK: - G-7：下载行回旧版右列两行（状态点+时长 / 音质·体积）+ 状态行只留「下载完成」



    // MARK: - 本页搜索 + 歌手筛选 = 并且


    // MARK: - 进度指示只在下载中行


    // MARK: - R4：整行命中区（状态条 / 编辑勾选圈也能点；旧版整行可点/可选）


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

        // 逐行 reveal + tap（不要先 reveal 两行再一起点）：第二次 reveal 会滚动列表，
        // 第一次 reveal 出来的行可能已经被滚出屏幕，XCUITest 对不可点元素 synthesize 的点击会落偏，
        // 结果选中的是别的行 → 删除后目标行仍在（Intel 慢 runner 2026-12-26 实红「晴天没删掉」）。
        let first = revealRow("晴天")
        XCTAssertTrue(first.waitForExistence(timeout: 10), "编辑态没有晴天行")
        first.tap()
        let second = revealRow("稻香")
        XCTAssertTrue(second.waitForExistence(timeout: 10), "编辑态没有稻香行")
        second.tap()
        let selectedCount = element("downloads.selectedCount")
        XCTAssertTrue(selectedCount.waitForExistence(timeout: 8), "编辑态没有已选计数")
        XCTAssertTrue(waitUntil(timeout: 8) { selectedCount.label == "已选 2 首" },
                      "两行点选后已选计数应为 2，实际：\(selectedCount.label)")

        let deleteSelected = element("downloads.deleteSelected")
        XCTAssertTrue(deleteSelected.waitForExistence(timeout: 5), "编辑态没有删除按钮")
        deleteSelected.tap()
        let confirm = element("downloads.deleteConfirm")
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "没有二次确认按钮")
        confirm.tap()

        XCTAssertTrue(waitUntil(timeout: 5) { !self.element("downloads.deleteConfirm").exists },
                      "点确认后删除确认弹层没有立刻关闭")
        XCTAssertTrue(rowGone("downloads.row", containing: "晴天"), "晴天没删掉")
        XCTAssertTrue(rowGone("downloads.row", containing: "稻香"), "稻香没删掉")
        XCTAssertTrue(waitUntil(timeout: 10) {
            !self.element("downloads.deleteProgress").exists
                && !self.element("downloads.deleteProgress.text").exists
                && !self.element("downloads.deleteSelected").exists
                && !self.element("downloads.selectAll").exists
        }, "删除完成后没有收起进度并退出批量态")
        XCTAssertEqual(app.buttons["downloads.edit"].label, "多选",
                       "删除完成后多选按钮应回到「多选」")
    }

    // MARK: - 未解决清单（仅后端；前端不再显示入口）

    func testDownloadsHasNoUnresolvedEntry() {
        openDownloads()
        XCTAssertTrue(element("downloads.search").waitForExistence(timeout: 10), "下载页没有搜索框")
        XCTAssertFalse(element("downloads.unresolved").exists,
                       "未解决清单入口只留给后端，前端不应显示")
    }

    // MARK: - 批量编辑：全选当前可见行（可全选删除）

    func testEditModeSelectAllSelectsVisibleRows() {
        openDownloads()
        XCTAssertFalse(element("downloads.selectAll").exists, "非编辑态不应出现全选按钮")
        let edit = app.buttons["downloads.edit"]
        XCTAssertTrue(edit.waitForExistence(timeout: 10), "没有编辑入口")
        edit.tap()
        let target = revealRow("晴天")
        XCTAssertTrue(target.waitForExistence(timeout: 10), "编辑态没有晴天行")

        let selectAll = element("downloads.selectAll")
        XCTAssertTrue(selectAll.waitForExistence(timeout: 5), "编辑态没有全选按钮")
        XCTAssertTrue(app.buttons["downloads.locate"].waitForExistence(timeout: 5),
                      "编辑态头部应保留定位按钮")
        let deleteSelected = element("downloads.deleteSelected")
        XCTAssertTrue(deleteSelected.waitForExistence(timeout: 5), "编辑态没有删除按钮")
        XCTAssertFalse(deleteSelected.isEnabled, "未选择时删除所选应禁用")
        XCTAssertEqual(selectAll.label, "全选", "未全选时按钮文案应为全选")
        XCTAssertLessThan(selectAll.frame.midX, deleteSelected.frame.midX,
                          "全选按钮应在「删除所选」左边")
        XCTAssertGreaterThan(selectAll.frame.minY, app.frame.midY,
                             "全选按钮应在底部编辑栏，不在右上 toolbar")
        XCTAssertGreaterThanOrEqual(selectAll.frame.height, 44,
                                    "全选按钮命中高度应不少于 44pt")
        selectAll.tap()

        let count = element("downloads.selectedCount")
        XCTAssertTrue(count.waitForExistence(timeout: 5), "没有已选计数")
        XCTAssertTrue(waitUntil(timeout: 5) { count.label != "已选 0 首" },
                      "点全选后已选计数仍为 0：\(count.label)")
        XCTAssertTrue(deleteSelected.isEnabled, "全选后删除按钮不可用")
        XCTAssertTrue(waitUntil(timeout: 5) { selectAll.label == "取消全选" },
                      "全选后按钮文案应变为取消全选")

        selectAll.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { count.label == "已选 0 首" },
                      "取消全选后仍有选中：\(count.label)")
        XCTAssertTrue(waitUntil(timeout: 5) { selectAll.label == "全选" },
                      "取消全选后按钮文案应回到全选")
        edit.tap()
        XCTAssertTrue(waitUntil(timeout: 5) { !element("downloads.selectAll").exists },
                      "退出编辑态后全选按钮仍在")
    }

    // MARK: - 左滑：编辑在删除左边

    func testSwipeEditSitsLeftOfDelete() {
        openDownloads()
        let target = revealRow("温柔")
        XCTAssertTrue(target.waitForExistence(timeout: 10), "没有温柔行")
        target.swipeLeft()
        let edit = element("downloads.row.edit")
        let delete = element("downloads.row.delete")
        XCTAssertTrue(edit.waitForExistence(timeout: 5), "左滑没有歌曲信息按钮")
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "左滑没有删除按钮")
        XCTAssertLessThan(edit.frame.midX, delete.frame.midX,
                          "歌曲信息应在删除按钮左边")
        XCTAssertGreaterThan(delete.frame.midX, app.frame.midX,
                             "删除按钮必须在右侧")
    }

    // MARK: - 播放页下载入口 = 同一面板


    // MARK: - 拖动指示条 = 可下拉关闭（独立裁判 R11：不再只是装饰）


    // MARK: - 帮助方法

    // MARK: - M8-26 T123：681 首大库首屏窗口 + 触底继续加载

    func testLargeLibraryPagingFirstFrameAndLoadMore() {
        let big = XCUIApplication()
        big.launchEnvironment["JZ_DEMO"] = "1"
        big.launchEnvironment["JZ_SKIP_SPLASH"] = "1"
        big.launchEnvironment["JZ_DEMO_DOWNLOAD_COUNT"] = "681"
        big.launch()

        func any(_ id: String) -> XCUIElement {
            big.descendants(matching: .any).matching(identifier: id).firstMatch
        }
        func row(_ text: String) -> XCUIElement {
            big.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@",
                                             "downloads.row", text)).firstMatch
        }
        func shown(from label: String) -> Int? {
            guard let range = label.range(of: "已显示 "),
                  let slash = label[range.upperBound...].range(of: " /") else { return nil }
            return Int(label[range.upperBound..<slash.lowerBound])
        }
        func wait(_ timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
            let deadline = Date().addingTimeInterval(timeout)
            while Date() < deadline {
                if condition() { return true }
                _ = RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            }
            return condition()
        }

        let tab = big.buttons["tab.downloads"]
        XCTAssertTrue(tab.waitForExistence(timeout: 20), "没有下载 Tab")
        let t0 = Date()
        tab.tap()
        XCTAssertTrue(big.buttons["downloads.row"].firstMatch.waitForExistence(timeout: 10),
                      "切到下载 Tab 后 10s 内没有出现第一行")
        let elapsed = Date().timeIntervalSince(t0)
        // 只打印、不当阈值：#117 实测 13.416s 里 XCUITest 自己的 tap 开销≈6.2s（find/interrupt/synthesize）
        // + wait-for-idle≈4.1s，测的是测试框架而不是 App；T126 的可证伪时间阈值由
        // evidence/v3-M8-26/t126/tab-switch-framediff.py 在真机录屏上量（叠加帧 ≤0.10s）。
        print("T123_TAB_SWITCH_SECONDS=\(String(format: "%.3f", elapsed))")

        // 头部首数仍是完整筛选结果 681（窗口只影响渲染行数，不影响统计/全选/播放范围）
        let count = any("downloads.count")
        XCTAssertTrue(count.waitForExistence(timeout: 10), "下载页没有首数")
        XCTAssertTrue(count.label.contains("681"), "首数应仍为完整库 681 首：\(count.label)")

        // 滚到底：footer（已显示 X / 681 首）与继续加载行；断言「自动补到 80」「每次 +24」。
        // 注意：app.swipeUp() 从屏幕中心起手会落在固定头部（U55 教训），必须从列表可见带内拖动。
        let searchField = big.textFields["downloads.search"]
        let bandTop = searchField.exists ? searchField.frame.maxY + 8 : big.frame.height * 0.55
        let bandBottom = max(bandTop + 80, big.frame.height - 170)
        func dragList(up: Bool, distance: CGFloat = 350) {
            let x = big.frame.midX
            let startY = up ? min(bandBottom - 12, bandTop + distance + 12)
                            : max(bandTop + 12, bandBottom - distance - 12)
            let endY = up ? max(bandTop + 12, startY - distance)
                          : min(bandBottom - 12, startY + distance)
            let origin = big.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
            origin.withOffset(CGVector(dx: x, dy: startY))
                .press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: x, dy: endY)))
        }
        // footer 两种入口都记：Text `downloads.paging`（已显示 X / 681 首）与按钮
        // `downloads.loadMore`（继续加载 N 首（还有 H 首没显示）→ shown = 681 - H）。
        // ui #118 教训：不能在看到第 102 行时就 break —— 底部行会触发自动 +24 把 footer 推走，
        // 先滚到 footer 再继续滚，才能依次记录 80 → 104 → 128…（仍断言 farRow 最终出现）。
        let paging = any("downloads.paging")
        let loadMore = big.buttons["downloads.loadMore"]
        let farRow = row("演示歌曲 580")
        var footerShown: [Int] = []
        var footerTotal: Int?
        func recordFooter() {
            if paging.exists {
                let label = paging.label
                if let value = shown(from: label) {
                    if footerTotal == nil, let range = label.range(of: " / ") {
                        footerTotal = Int(label[range.upperBound...].prefix { $0.isNumber })
                    }
                    if footerShown.last != value { footerShown.append(value) }
                    return
                }
            }
            if loadMore.exists {
                let label = loadMore.label
                if let range = label.range(of: "还有 "),
                   let value = Int(label[range.upperBound...].prefix { $0.isNumber }) {
                    // 按钮只说「还有 H 首没显示」；681 是本次 demo 夹具总数（同 downloads.count 断言）。
                    let shown = 681 - value
                    footerTotal = 681
                    if footerShown.last != shown { footerShown.append(shown) }
                }
            }
        }
        var sawFarRow = false
        for _ in 0..<48 {
            recordFooter()
            if farRow.exists && farRow.isHittable { sawFarRow = true }
            if sawFarRow && footerShown.count >= 3 { break }
            dragList(up: true)
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        print("T123_FOOTER_SHOWN=\(footerShown) far=\(sawFarRow)")
        XCTAssertFalse(footerShown.isEmpty, "滚到底没有分页 footer（downloads.paging/loadMore）")
        if let first = footerShown.first {
            print("T123_FOOTER_FIRST=\(first)")
            // 首屏 8 → 每拍 +4 自动补到 80 之后才可能滚到底看到 footer；停在 8/32 之类会在这里被抓到。
            XCTAssertGreaterThanOrEqual(first, 80, "首屏应自动补到 80 行后才触底（footer 首见=\(first)）：T123 补行回退")
            XCTAssertEqual((first - 80) % 24, 0, "footer 已显示数应为 80 + 24k：\(first)")
        }
        XCTAssertEqual(footerTotal, 681, "footer 总数应为 681")
        XCTAssertTrue(sawFarRow, "触底继续加载后第 102 行（演示歌曲 580）仍未出现：分页继续加载未生效")
        // 继续滚到底再观察 footer：每次触底自动/手动加载应再 +24（旧版口径 pageStep=24）。
        XCTAssertGreaterThanOrEqual(footerShown.count, 2,
                                    "只观察到一次 footer 计数，无法验证每次 +24：\(footerShown)")
        if footerShown.count >= 2 {
            var sawStep24 = false
            for i in 1..<footerShown.count {
                let delta = footerShown[i] - footerShown[i - 1]
                XCTAssertGreaterThan(delta, 0, "footer 计数应递增：\(footerShown)")
                XCTAssertEqual(delta % 24, 0, "分页每次应按 +24 步进：\(footerShown)")
                if delta == 24 { sawStep24 = true }
            }
            XCTAssertTrue(sawStep24, "没有观察到一次 +24 步进：\(footerShown)")
        }

        // 搜索：窗口重置到首屏，远行（第 681 首附近的 001）也能被筛出来并渲染
        let search = big.textFields["downloads.search"]
        XCTAssertTrue(search.waitForExistence(timeout: 10), "下载页没有搜索框")
        search.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        search.typeText("演示歌曲 001")
        big.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)).tap()
        XCTAssertTrue(wait(10) { row("演示歌曲 001").exists }, "搜索后第 681 行没有渲染（窗口未重置）")
    }

    /// 等系统文件选择器（UIDocumentPicker）出现：以系统「取消/Cancel」键为可见信号，**不点它**。
    /// 模拟器首次冷启动 Files 服务较慢（实测 ~47s），给 90s；中/英系统语言都兼容。
    private func systemFilePickerAppears(in target: XCUIApplication,
                                         timeout: TimeInterval = 90) -> Bool {
        let cancel = target.buttons.matching(
            NSPredicate(format: "label == %@ OR label == %@", "Cancel", "取消")
        ).firstMatch
        if cancel.waitForExistence(timeout: timeout) { return true }
        print("FILE_PICKER_NOT_FOUND_DUMP_BEGIN\n\(target.debugDescription)\nFILE_PICKER_NOT_FOUND_DUMP_END")
        return false
    }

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

    /// T50：慢速拖动并在终点按住，避免惯性把滚动量放大；用于验证头部“逐帧连续收缩”的中间态。
    private func dragListSteady(up: Bool, distance: CGFloat) {
        let band = listBand()
        let x = app.frame.midX
        let startY = up ? min(band.upperBound - 12, band.lowerBound + distance + 12)
                        : max(band.lowerBound + 12, band.upperBound - distance - 12)
        let endY = up ? max(band.lowerBound + 12, startY - distance)
                      : min(band.upperBound - 12, startY + distance)
        let origin = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        let start = origin.withOffset(CGVector(dx: x, dy: startY))
        let end = origin.withOffset(CGVector(dx: x, dy: endY))
        start.press(forDuration: 0.1, thenDragTo: end,
                    withVelocity: XCUIGestureVelocity(200), thenHoldForDuration: 0.35)
        _ = RunLoop.current.run(until: Date().addingTimeInterval(0.4))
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
        var target = row("downloads.row", containing: text)
        // 目标已在可点区就直接用：每次回顶 8×240pt 在 Intel 模拟器上要 ~90s；
        // 编辑多选用例连做两次 reveal 会拖到 ~300s，慢 runner 上把点击拖到滚走之后（2026-12-26 实红）。
        if isHittableSafely(target) { return target }
        // 回顶（重试用例：七里香从失败组移到最上面进行中组；不回顶时目标在上方且不在 AX 树，
        // 旧逻辑会一路向下滚越滚越远——r112 实红「重试后行不见了」）。
        for _ in 0..<8 { dragList(up: false, distance: 240) }
        target = row("downloads.row", containing: text)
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
