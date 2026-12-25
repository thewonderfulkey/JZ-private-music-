import XCTest
import CoreGraphics

/// M7-S3 助眠 UI 判据（离线 demo：`JZ_DEMO=1`；场景开关 `JZ_SLEEP_OFFLINE/SOURCE_FAIL/DOWNLOAD_FAIL`）。
///
/// 夹具与契约见 `docs/dev/v3-M7-plan.md` §9.3 / `ios-v3/App/DemoSleep.swift`：
/// - 目录/规则/引擎/仲裁/播放链都是真实实现；demo 只替换混音/资产/源：
///   - 每条下载成功记 1 MiB（`已下载 N 个 · 本地 X · 缓存 Y` 用稳定串断言）；
///   - 在线取流成功记 1 MiB 缓存（下载项不算缓存）；
///   - `JZ_SLEEP_OFFLINE=1` 预置 `rain-on-window` 已下载；未下载播放报离线提示；
///   - `JZ_SLEEP_SOURCE_FAIL=1` 未下载取流失败；`JZ_SLEEP_DOWNLOAD_FAIL=1` 下载失败；
///   - `JZ_SLEEP_RESET=1` 只在启动时清自定义组合（setUp/tearDown 都清；持久化用例重启时置 0）。
///   - `JZ_SLEEP_PREFETCH=1`（仅 demo 夹具，默认 no-op）：预热映射到 Demo cache，供验 Z-4 预热命中/不标下载；
///   - `JZ_SLEEP_DELAY_MS=<n>`（仅 demo 夹具，默认 0）：延迟点播取流，供验 Z-3 preparing 加载文案/a11y。
/// - 断言全部走 identifier / 可见标签；坐标只用于「元素相对」拖拽（遮罩关闭、横滑兜底），不写死屏幕坐标。
/// - 每个用例独立 launch；不依赖真实网络/真实音频文件；出声/淡出/锁屏留给真机 D 轮。
final class SleepUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment = ["JZ_DEMO": "1", "JZ_SKIP_SPLASH": "1", "JZ_SLEEP_RESET": "1"]
    }

    override func tearDown() {
        if let running = app, running.state == .runningForeground {
            // 清理演示状态：不带场景变量、带 RESET=1 重启一次（清自定义组合），再退出，避免影响后续套件。
            running.terminate()
            running.launchEnvironment = ["JZ_DEMO": "1", "JZ_SKIP_SPLASH": "1", "JZ_SLEEP_RESET": "1"]
            running.launch()
            _ = running.buttons["tab.discover"].waitForExistence(timeout: 15)
            running.terminate()
        }
        app = nil
        super.tearDown()
    }

    // MARK: - 1. 侧栏入口（M8-10 T10：导入歌单 + 助眠）+ 无占位

    func testSidebarImportEntryOpensImportPlaylistScreen() {
        launch()
        let sidebarButton = app.buttons["discover.sidebar.button"]
        XCTAssertTrue(sidebarButton.waitForExistence(timeout: 12), "发现页没有侧栏按钮")
        sidebarButton.tap()
        let importEntry = app.buttons["sidebar.playlistImport.entry"]
        XCTAssertTrue(importEntry.waitForExistence(timeout: 8), "侧栏没有导入歌单入口")
        importEntry.tap()
        XCTAssertTrue(element("screen.playlistImport").waitForExistence(timeout: 12),
                      "侧栏导入歌单入口没有打开导入页 screen.playlistImport")
        XCTAssertFalse(element("sidebar.panel").exists, "点导入歌单后侧栏应收起")
        attachScreen("发现-侧栏导入歌单")
    }

    // MARK: - 1. 侧栏唯一入口 + 无占位（S3-1；FR-SLEEP-001 / FR-APP-010；12-21 口径）

    func testSidebarEntryOpensSleepWithoutPlaceholder() {
        launch()
        XCTAssertTrue(element("screen.discover").waitForExistence(timeout: 12), "发现页没出现 screen.discover")

        // 12-21 老板口径：只保留侧栏入口；发现页右上角不得再有月亮/助眠按钮（旧标识也一并移除）。
        XCTAssertFalse(app.buttons["discover.sleep.button"].exists, "发现页不应再有月亮入口 discover.sleep.button")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label == %@", "助眠")).firstMatch.exists,
                       "发现页不应再有 a11y「助眠」入口按钮")

        // ☰ 打开侧栏：品牌 + 副题 + 唯一入口；无任何占位/第二入口。
        let sidebarButton = app.buttons["discover.sidebar.button"]
        XCTAssertTrue(sidebarButton.waitForExistence(timeout: 8), "发现页没有 ☰ discover.sidebar.button")
        XCTAssertEqual(sidebarButton.label, "打开侧边栏", "☰ 无障碍标签不对：\(sidebarButton.label)")
        sidebarButton.tap()
        XCTAssertTrue(element("sidebar.panel").waitForExistence(timeout: 8), "侧栏没打开 sidebar.panel")
        XCTAssertTrue(element("sidebar.brand").waitForExistence(timeout: 6), "侧栏没有品牌 sidebar.brand")
        XCTAssertEqual(label(of: "sidebar.brand"), "JZ 音乐助手", "侧栏品牌文案不对：\(label(of: "sidebar.brand"))")
        XCTAssertTrue(hasText(containing: "把夜里的声音调好"), "侧栏没有副题「把夜里的声音调好」")

        let entry = app.buttons["sidebar.sleep.entry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 6), "侧栏没有唯一入口 sidebar.sleep.entry")
        XCTAssertTrue(entry.label.contains("助眠模式"), "入口标题不对：\(entry.label)")
        XCTAssertTrue(entry.label.contains("84 种环境音"), "入口副题不对：\(entry.label)")
        for forbidden in ["更多入口", "敬请期待", "即将上线", "陆续搬进来"] {
            XCTAssertFalse(hasText(containing: forbidden), "侧栏出现占位文案「\(forbidden)」")
        }
        // M8-10 T10：侧栏新增「导入歌单」入口（与助眠并列；设置页不再提供导入）。
        let importEntry = app.buttons["sidebar.playlistImport.entry"]
        XCTAssertTrue(importEntry.waitForExistence(timeout: 6), "侧栏没有导入歌单入口 sidebar.playlistImport.entry")
        XCTAssertTrue(importEntry.label.contains("导入歌单"), "导入入口标题不对：\(importEntry.label)")
        let entries = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND identifier ENDSWITH %@", "sidebar.", ".entry"))
        XCTAssertEqual(entries.count, 2, "侧栏应有 2 个入口（导入歌单/助眠），实际 \(entries.count)")
        attachScreen("助眠-侧栏")

        // 点遮罩右侧关闭（元素相对坐标，落在面板 300pt 之外）。
        let scrim = app.buttons["sidebar.scrim"]
        XCTAssertTrue(scrim.exists, "侧栏没有遮罩 sidebar.scrim")
        scrim.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        XCTAssertTrue(element("sidebar.sleep.entry").waitForNonExistence(timeout: 8), "点遮罩后侧栏没关")

        // 重新打开 → 点唯一入口进助眠页。
        sidebarButton.tap()
        XCTAssertTrue(app.buttons["sidebar.sleep.entry"].waitForExistence(timeout: 8), "侧栏没重新打开")
        app.buttons["sidebar.sleep.entry"].tap()
        XCTAssertTrue(element("screen.sleep").waitForExistence(timeout: 12), "侧栏入口没进助眠页 screen.sleep")
        XCTAssertTrue(waitUntil(timeout: 12) { self.app.buttons["sleep.category.rain"].exists },
                      "助眠页没加载出分类胶囊")
        XCTAssertTrue(element("sidebar.sleep.entry").waitForNonExistence(timeout: 6), "进助眠页后侧栏应已收起")
        attachScreen("助眠-入口")

        // 系统返回 → 回发现页；顶栏仍不得出现月亮/第二入口。
        goBack()
        XCTAssertTrue(element("screen.discover").waitForExistence(timeout: 10), "助眠页返回后没回发现页")
        XCTAssertTrue(element("screen.sleep").waitForNonExistence(timeout: 6), "返回后仍停在助眠页")
        XCTAssertFalse(app.buttons["discover.sleep.button"].exists, "返回发现页后不应出现月亮入口 discover.sleep.button")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label == %@", "助眠")).firstMatch.exists,
                       "返回发现页后不应有 a11y「助眠」入口按钮")
    }

    // MARK: - 1b. 加载态如实（Z-3：preparing 不得说“正在播放”；卡片 a11y 加载中）


    // MARK: - 1c. 预热（Z-4；12-21 拍板：当前分类 + 6 套内置组合层；demo 开关可观测）


    // MARK: - 2. 三层混音 + 混音条 + 单层音量（S3-3；FR-SLEEP-002）

    func testThreeLayersMixBarAndPerLayerVolume() {
        launch()
        openSleepViaSidebar()
        selectCategory("rain")

        // 未开层也能先拖卡内滑杆（不自动开层）。
        XCTAssertEqual(toggleLabel("light-rain"), "打开 细雨", "light-rain 初始应未开：\(toggleLabel("light-rain"))")
        moveSlider("sleep.tile.light-rain.level", toNormalized: 0.9, viaAXAdjust: false)
        settle(0.8)
        XCTAssertEqual(toggleLabel("light-rain"), "打开 细雨", "调未开层音量不应自动打开该层")

        // 开三层（细雨 / 大雨 / 雷声）。
        tapToggle("heavy-rain")
        tapToggle("light-rain")
        tapToggle("thunder")
        XCTAssertTrue(waitForMixBarTitle("正在播放（3）", timeout: 12),
                      "开 3 层后底栏应为「正在播放（3）」，实际：\(mixBarTitle())")
        XCTAssertTrue(waitForLabel("sleep.mixbar.summary", equalTo: "细雨 + 大雨 + 雷声", timeout: 8),
                      "混音条摘要不对：\(label(of: "sleep.mixbar.summary"))")
        XCTAssertTrue(waitForToggle("heavy-rain", isOn: true), "大雨卡应选中")
        XCTAssertTrue(waitForToggle("light-rain", isOn: true), "细雨卡应选中")
        XCTAssertTrue(waitForToggle("thunder", isOn: true), "雷声卡应选中")
        XCTAssertEqual(app.buttons["sleep.mixbar.toggle"].label, "暂停", "播放中混音条按钮应为暂停")
        attachScreen("助眠-三层")

        // 点名字开弹层（不直接下载）；拖弹层滑杆改大雨音量 → 读数变。
        openVolumeSheet("heavy-rain")
        XCTAssertEqual(label(of: "sleep.volume.sheet"), "大雨", "弹层标题应为大雨：\(label(of: "sleep.volume.sheet"))")
        XCTAssertTrue(waitForLabel("sleep.volume.level", equalTo: "音量 70%", timeout: 6),
                      "初始音量读数应为「音量 70%」，实际：\(label(of: "sleep.volume.level"))")
        XCTAssertTrue(app.sliders.matching(identifier: "sleep.volume.slider").firstMatch.waitForExistence(timeout: 6),
                      "弹层没有音量滑杆 sleep.volume.slider")
        moveSlider("sleep.volume.slider", toNormalized: 0.3)
        XCTAssertTrue(waitUntil(timeout: 8) {
            guard let p = self.percent(in: self.label(of: "sleep.volume.level")) else { return false }
            return p >= 15 && p <= 45
        }, "弹层滑杆调整后读数应在 15–45%，实际：\(label(of: "sleep.volume.level"))")
        closeVolumeSheet()

        // 之前卡内先调到约 90% 的细雨：开层后读数应接近 90%。
        openVolumeSheet("light-rain")
        XCTAssertEqual(label(of: "sleep.volume.sheet"), "细雨", "弹层标题应为细雨：\(label(of: "sleep.volume.sheet"))")
        XCTAssertTrue(waitUntil(timeout: 8) {
            guard let p = self.percent(in: self.label(of: "sleep.volume.level")) else { return false }
            return p >= 75 && p <= 100
        }, "卡内滑杆未开层先调的音量没生效：\(label(of: "sleep.volume.level"))")
        closeVolumeSheet()

        // 关 1 层 → 正在播放（2），摘要只剩两层。
        tapToggle("thunder")
        XCTAssertTrue(waitForMixBarTitle("正在播放（2）", timeout: 10),
                      "关 1 层后应为「正在播放（2）」，实际：\(mixBarTitle())")
        XCTAssertTrue(waitForLabel("sleep.mixbar.summary", equalTo: "细雨 + 大雨", timeout: 8),
                      "关 1 层后摘要不对：\(label(of: "sleep.mixbar.summary"))")
        XCTAssertTrue(waitForToggle("thunder", isOn: false), "雷声卡应已关闭")

        // 全关 → 混音条消失。
        tapToggle("light-rain")
        tapToggle("heavy-rain")
        XCTAssertTrue(waitUntil(timeout: 10) { !self.element("sleep.mixbar").exists },
                      "全关后混音条应消失")
        XCTAssertTrue(waitForToggle("heavy-rain", isOn: false), "全关后大雨卡应关闭")
        XCTAssertTrue(waitForToggle("light-rain", isOn: false), "全关后细雨卡应关闭")
    }

    // MARK: - 3. 内置组合应用 + 自定义保存（命名/空名）+ 应用 + 删除（S3-4；FR-SLEEP-003）


    // MARK: - 4. 自定义组合跨重启保留（S3-4；FR-SLEEP-003）


    // MARK: - 5. 定时菜单四档 + 自定义校验/倒计时/关闭（S3-5；FR-SLEEP-004）


    // MARK: - 6. 整类下载 + 缓存清理 + 删除全部 + 占用/菜单项（S3-6；FR-SLEEP-005）


    // MARK: - 7. 弹层里单条下载/删除 + 绿勾（S3-6；FR-SLEEP-005）


    // MARK: - 8. 离线：已下载可播 + 未下载提示/不选中/持续/可关（S3-6/S3-9；FR-SLEEP-005/008）


    // MARK: - 9. 源取流失败 + 下载失败：提示且不选中/不绿勾（S3-9；FR-SLEEP-008）


    // MARK: - 10. 离页/返回保留混音；暂停/恢复；重置清空（S3-8；FR-SLEEP-007）


    // MARK: - 11. 助眠页隐藏迷你条、离开恢复（S3-1；FR-SLEEP-001 / FR-APP-010）


    // MARK: - 12. 与音乐互斥：开层暂停音乐、音乐起播让位保留层（S3-7；FR-SLEEP-006/007）


    // MARK: - 启动 / 导航

    private func launch(extra: [String: String] = [:]) {
        app.launchEnvironment = ["JZ_DEMO": "1", "JZ_SKIP_SPLASH": "1", "JZ_SLEEP_RESET": "1"]
        for (key, value) in extra {
            app.launchEnvironment[key] = value
        }
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "App 没在前台启动")
        XCTAssertTrue(app.buttons["tab.discover"].waitForExistence(timeout: 15), "五 Tab 没出现")
    }

    /// 杀进程重启且不清自定义组合（`JZ_SLEEP_RESET=0`）；其余场景变量清空。
    private func relaunchKeepingPresets(extra: [String: String] = [:]) {
        app.terminate()
        app.launchEnvironment = ["JZ_DEMO": "1", "JZ_SKIP_SPLASH": "1", "JZ_SLEEP_RESET": "0"]
        for (key, value) in extra {
            app.launchEnvironment[key] = value
        }
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "重启后 App 没在前台")
        XCTAssertTrue(app.buttons["tab.discover"].waitForExistence(timeout: 15), "重启后五 Tab 没出现")
    }

    /// 12-21 口径：侧栏是唯一入口（☰ → sidebar.sleep.entry → screen.sleep）。
    private func openSleepViaSidebar(file: StaticString = #filePath, line: UInt = #line) {
        let sidebarButton = app.buttons["discover.sidebar.button"]
        XCTAssertTrue(sidebarButton.waitForExistence(timeout: 12), "发现页没有 ☰ discover.sidebar.button",
                      file: file, line: line)
        sidebarButton.tap()
        let entry = app.buttons["sidebar.sleep.entry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 8), "侧栏没有唯一入口 sidebar.sleep.entry",
                      file: file, line: line)
        entry.tap()
        XCTAssertTrue(element("screen.sleep").waitForExistence(timeout: 12), "侧栏入口没进助眠页 screen.sleep",
                      file: file, line: line)
        XCTAssertTrue(waitUntil(timeout: 12) { self.app.buttons["sleep.category.rain"].exists },
                      "助眠页没加载出分类胶囊", file: file, line: line)
    }

    /// 系统返回：导航栏最左侧按钮（返回在 leading；右侧还有定时/下载菜单）。
    private func goBack() {
        settle(0.4)
        let buttons = app.navigationBars.buttons.allElementsBoundByIndex.filter { $0.exists }
        if let back = buttons.min(by: { $0.frame.minX < $1.frame.minX }) {
            back.tap()
            settle(0.6)
            return
        }
        let fallback = app.navigationBars.buttons.firstMatch
        if fallback.waitForExistence(timeout: 6) {
            fallback.tap()
            settle(0.6)
        }
    }

    // MARK: - 分类 / 卡片 / 音量弹层

    private func selectCategory(_ id: String) {
        let chip = app.buttons["sleep.category.\(id)"]
        XCTAssertTrue(chip.waitForExistence(timeout: 10), "找不到分类胶囊 sleep.category.\(id)")
        if !chip.isHittable {
            let strip = app.scrollViews.matching(identifier: "sleep.category.strip").firstMatch
            for _ in 0..<6 where !chip.isHittable {
                if strip.exists { strip.swipeLeft() } else { app.swipeUp() }
                settle(0.35)
            }
        }
        chip.tap()
        settle(0.5)
    }

    private func toggleButton(_ soundID: String) -> XCUIElement {
        app.buttons["sleep.tile.\(soundID).toggle"]
    }

    private func toggleLabel(_ soundID: String) -> String {
        let button = toggleButton(soundID)
        return button.exists ? button.label : ""
    }

    /// 卡片开关的 a11y value（加载中/音量等）。
    private func toggleValue(_ soundID: String) -> String {
        let button = toggleButton(soundID)
        return (button.exists ? (button.value as? String) : nil) ?? ""
    }

    private func waitForToggle(_ soundID: String, isOn: Bool, timeout: TimeInterval = 10) -> Bool {
        let prefix = isOn ? "关掉 " : "打开 "
        return waitUntil(timeout: timeout) {
            let label = self.toggleLabel(soundID)
            return label.hasPrefix(prefix) && label.count > prefix.count
        }
    }

    private func tapToggle(_ soundID: String) {
        let button = toggleButton(soundID)
        XCTAssertTrue(button.waitForExistence(timeout: 10), "找不到声音卡开关 sleep.tile.\(soundID).toggle")
        if !button.isHittable { revealTile(soundID) }
        button.tap()
        settle(0.45)
    }

    /// 卡片不在可视区时上下滑到可点（雨分类 8 张卡默认全部可见；这是兜底）。
    private func revealTile(_ soundID: String, maxSwipes: Int = 8) {
        let button = toggleButton(soundID)
        for _ in 0..<maxSwipes {
            if button.exists, button.isHittable { return }
            if button.exists, button.frame.width > 0, button.frame.midY > visibleBottom {
                app.swipeUp()
            } else if button.exists, button.frame.width > 0, button.frame.midY < visibleTop {
                app.swipeDown()
            } else {
                app.swipeUp()
            }
            settle(0.4)
        }
    }

    private func downloadedBadge(_ soundID: String) -> XCUIElement {
        let id = "sleep.tile.\(soundID).downloaded"
        let image = app.images[id]
        if image.exists { return image }
        return element(id)
    }

    private func waitForDownloaded(_ soundID: String, exists: Bool, timeout: TimeInterval = 10) -> Bool {
        waitUntil(timeout: timeout) { self.downloadedBadge(soundID).exists == exists }
    }

    private func openVolumeSheet(_ soundID: String) {
        let name = app.buttons["sleep.tile.\(soundID).name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10), "找不到名字按钮 sleep.tile.\(soundID).name")
        if !name.isHittable { revealTile(soundID) }
        name.tap()
        XCTAssertTrue(element("sleep.volume.sheet").waitForExistence(timeout: 10),
                      "点名字没打开音量弹层 sleep.volume.sheet")
    }

    private func closeVolumeSheet() {
        let done = app.buttons["sleep.volume.done"]
        XCTAssertTrue(done.waitForExistence(timeout: 8), "弹层没有完成按钮 sleep.volume.done")
        done.tap()
        XCTAssertTrue(element("sleep.volume.sheet").waitForNonExistence(timeout: 10), "点完成后弹层没关")
        settle(0.4)
    }

    /// 把滑杆移到归一化位置（0=最左，1=最右）：AX `adjust` + 轨道拖动兜底
    /// （SwiftUI Slider 两种事件路径都覆盖；与 SettingsUITests 同一做法；拖动按元素相对坐标，不写死屏幕坐标）。
    /// 卡内迷你滑杆（`sleep.tile.<id>.level`，旧版 11pt `MiniSlider`）是自绘拖动 + 原生 `Slider` 无障碍表示：
    /// XCUITest 的 `adjust(toNormalizedSliderPosition:)` 对无障碍表示的滑杆会因缺少 scrubber 位置属性失败
    /// （Apple 开发者论坛实测），所以卡内滑杆只走真实拖动（`viaAXAdjust: false`）；弹层原生
    /// `sleep.volume.slider` 仍走 adjust。业务断言不变。
    private func moveSlider(_ identifier: String, toNormalized fraction: CGFloat, viaAXAdjust: Bool = true) {
        let slider = app.sliders.matching(identifier: identifier).firstMatch
        XCTAssertTrue(slider.waitForExistence(timeout: 10), "找不到滑杆：\(identifier)")
        if viaAXAdjust {
            slider.adjust(toNormalizedSliderPosition: fraction)
            settle(0.35)
        }
        let start = slider.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = slider.coordinate(withNormalizedOffset: CGVector(dx: fraction, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: end)
        settle(0.5)
    }

    // MARK: - 混音条

    private func mixBarTitle() -> String { label(of: "sleep.mixbar.title") }

    private func waitForMixBarTitle(_ expected: String, timeout: TimeInterval = 10) -> Bool {
        waitForLabel("sleep.mixbar.title", equalTo: expected, timeout: timeout)
    }

    // MARK: - 下载菜单（系统 UIMenu；item 可能不暴露 identifier，同时按可见文案匹配）

    private func libraryMenuButton() -> XCUIElement {
        let byID = app.buttons["sleep.library.menu"]
        if byID.exists { return byID }
        let byLabel = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "下载与存储")).firstMatch
        if byLabel.exists { return byLabel }
        return element("sleep.library.menu")
    }

    private func openLibraryMenu() {
        let menu = libraryMenuButton()
        XCTAssertTrue(menu.waitForExistence(timeout: 10), "没有「下载与存储」菜单 sleep.library.menu")
        // SwiftUI 工具栏 Menu 的 AX 元素在 `tap()` 时会被 XCUITest 先做 AXScrollToVisible，
        // 实测报 kAXErrorCannotComplete（run #75 两条用例因此红）；按钮就在工具栏可见区，
        // 按可见中心点按，避免对工具栏元素做 AX 滚动。
        tapVisibleCenter(menu)
        XCTAssertTrue(waitUntil(timeout: 8) {
            self.dialogOrMenuItem(containing: "清理播放缓存").exists
        }, "下载菜单没弹出（找不到「清理播放缓存」）")
    }

    /// 点可见元素中心：用于工具栏 `Menu` 与系统菜单项（`tap()` 会触发无效的 AX 滚动）。
    private func tapVisibleCenter(_ target: XCUIElement) {
        target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    /// 菜单/对话框里的条目：先在按钮里按文案找，找不到再放宽到任意元素。
    private func dialogOrMenuItem(containing text: String) -> XCUIElement {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        let button = app.buttons.matching(predicate).firstMatch
        if button.exists { return button }
        return app.descendants(matching: .any).matching(predicate).firstMatch
    }

    private func tapLibraryItem(identifier: String, labelContaining text: String) {
        let byID = app.buttons[identifier]
        if byID.waitForExistence(timeout: 1.5) {
            tapVisibleCenter(byID)
            settle(0.6)
            return
        }
        let item = dialogOrMenuItem(containing: text)
        XCTAssertTrue(item.waitForExistence(timeout: 6), "下载菜单里找不到「\(text)」")
        tapVisibleCenter(item)
        settle(0.6)
    }

    // MARK: - 定时

    private func timerButton() -> XCUIElement {
        let byID = app.buttons["sleep.timer.button"]
        if byID.exists { return byID }
        // 兜底：identifier 若落在 TimelineView 包装层而非按钮上，按 label 找真实按钮（文案来自 SleepCopy）。
        let byLabel = app.buttons.matching(NSPredicate(
            format: "label == %@ OR label == %@ OR label MATCHES %@",
            "定时", "淡出中", "^[0-9]+:[0-9]{2}$")).firstMatch
        if byLabel.exists { return byLabel }
        return element("sleep.timer.button")
    }

    private func timerLabel() -> String {
        let button = timerButton()
        return button.exists ? button.label : ""
    }

    private func isCountdownLabel(_ text: String) -> Bool {
        let parts = text.split(separator: ":")
        guard parts.count == 2, let minutes = Int(parts[0]), parts[1].count == 2,
              Int(parts[1]) != nil else { return false }
        return minutes >= 0
    }

    private func waitForTimerCountdown(timeout: TimeInterval = 10) -> Bool {
        waitUntil(timeout: timeout) { self.isCountdownLabel(self.timerLabel()) }
    }

    private func waitForTimerIdle(timeout: TimeInterval = 10) -> Bool {
        waitUntil(timeout: timeout) { self.timerLabel() == "定时" }
    }

    private func openTimerDialog() {
        let button = timerButton()
        XCTAssertTrue(button.waitForExistence(timeout: 10), "没有定时按钮 sleep.timer.button")
        button.tap()
        XCTAssertTrue(dialogButton(containing: "15 分钟").waitForExistence(timeout: 8),
                      "定时菜单没弹出（找不到「15 分钟」）")
    }

    private func dialogButton(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    // MARK: - 组合条

    /// 组合卡按名字定位：label 形如「名字，副行」；名字比较用 `[c]` 大小写不敏感（防系统键盘首字母自动大写）。
    private func presetButton(named name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND label BEGINSWITH[c] %@",
                                         "sleep.preset.", name)).firstMatch
    }

    private func deletePresetButton(named name: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label ==[c] %@", "删除组合「\(name)」")).firstMatch
    }

    /// 元素整个落在屏内（横向）+ 纵向在可交互区域内；仅用于组合卡（横向条）。
    private func isFullyVisible(_ target: XCUIElement) -> Bool {
        guard target.exists else { return false }
        let frame = target.frame
        guard frame.width > 1, frame.height > 1 else { return false }
        let insideX = frame.minX >= app.frame.minX + 2 && frame.maxX <= app.frame.maxX - 2
        let insideY = frame.midY > app.frame.minY + 40 && frame.midY < app.frame.maxY - 100
        return insideX && insideY
    }

    private func swipePresetStrip(toLeft: Bool) {
        let byQuery = app.scrollViews.matching(identifier: "sleep.preset.strip").firstMatch
        let row = byQuery.exists ? byQuery : element("sleep.preset.strip")
        if row.exists, row.frame.width > 0, row.isHittable {
            if toLeft { row.swipeLeft() } else { row.swipeRight() }
            settle(0.45)
            return
        }
        // 兜底：以同组任一可见卡的纵坐标为锚点横向拖（元素相对，不写死坐标）。
        let anchors = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "sleep.preset."))
            .allElementsBoundByIndex.filter { $0.exists && $0.isHittable }
        let y = anchors.first?.frame.midY ?? (visibleTop + 80)
        let origin = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        let start = origin.withOffset(CGVector(dx: toLeft ? app.frame.maxX - 24 : app.frame.minX + 24, dy: y))
        let end = origin.withOffset(CGVector(dx: toLeft ? app.frame.minX + 24 : app.frame.maxX - 24, dy: y))
        start.press(forDuration: 0.05, thenDragTo: end)
        settle(0.45)
    }

    /// 保存卡在组合条末尾：向左滑到可见（卡片可能因新建/异步尚未出现，滑到底等它出现）。
    private func revealSaveCard(maxSwipes: Int = 10) -> XCUIElement {
        let save = app.buttons["sleep.preset.save"]
        for _ in 0..<maxSwipes {
            if isFullyVisible(save) { return save }
            swipePresetStrip(toLeft: true)
        }
        return save
    }

    /// 自定义组合卡在条首：向右滑回开头直到可见（新存/重启后卡在条首；离屏时 `exists` 可能为假，照样滑）。
    private func revealCustomPreset(named name: String, maxSwipes: Int = 10) -> XCUIElement {
        let card = presetButton(named: name)
        for _ in 0..<maxSwipes {
            if isFullyVisible(card) { return card }
            if card.exists, card.frame.width > 1, card.frame.midX > app.frame.midX {
                // 卡还在屏幕右侧：向左滑把它带进可视区（例如自定义卡刚插入条首但视图停在末尾）。
                swipePresetStrip(toLeft: true)
            } else {
                swipePresetStrip(toLeft: false)
            }
        }
        return card
    }

    // MARK: - 通用

    private var visibleTop: CGFloat { app.frame.minY + 100 }
    private var visibleBottom: CGFloat { app.frame.maxY - 150 }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// 读文本类标识（`sleep.mixbar.title` / `sleep.notice` / 计数行等）：staticText 快路径 + 任意元素兜底。
    private func label(of identifier: String) -> String {
        let text = app.staticTexts[identifier]
        if text.exists { return text.label }
        let any = element(identifier)
        return any.exists ? any.label : ""
    }

    private func waitForLabel(_ identifier: String, equalTo expected: String,
                              timeout: TimeInterval = 10) -> Bool {
        waitUntil(timeout: timeout) { self.label(of: identifier) == expected }
    }

    private func waitForLabelContaining(_ identifier: String, _ text: String,
                                        timeout: TimeInterval = 10) -> Bool {
        waitUntil(timeout: timeout) { self.label(of: identifier).contains(text) }
    }

    private func percent(in text: String) -> Int? {
        guard let range = text.range(of: "音量 ") else { return nil }
        let digits = text[range.upperBound...].prefix { $0.isNumber }
        return Int(String(digits))
    }

    private func hasText(containing text: String) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        return app.descendants(matching: .any).matching(predicate).count > 0
    }

    private func waitForDisappear(_ identifier: String, timeout: TimeInterval = 8) -> Bool {
        waitUntil(timeout: timeout) { !self.element(identifier).exists }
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

private extension XCUIElement {
    /// 等元素消失（`waitForNonExistence` 在其它 UITests 文件里是 fileprivate；本文件自带同款）。
    func waitForNonExistence(timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if !exists {
                return true
            }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return !exists
    }
}
