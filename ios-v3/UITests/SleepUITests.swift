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
        let entries = app.buttons.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ AND identifier ENDSWITH %@", "sidebar.", ".entry"))
        XCTAssertEqual(entries.count, 1, "侧栏应只有 1 个入口（sidebar.*.entry），实际 \(entries.count)")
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

    func testPreparingShowsLoadingCopyAndAccessibilityThenPlaying() {
        launch(extra: ["JZ_SLEEP_DELAY_MS": "1200"])
        openSleepViaSidebar()
        selectCategory("rain")

        tapToggle("heavy-rain")
        XCTAssertTrue(waitForMixBarTitle("正在加载（1）", timeout: 4),
                      "preparing 期间混音条应为「正在加载（1）」，实际：\(mixBarTitle())")
        XCTAssertTrue(waitUntil(timeout: 3) { self.toggleValue("heavy-rain").contains("加载中") },
                      "preparing 期间卡片 a11y 值应含「加载中」，实际：\(toggleValue("heavy-rain"))")
        XCTAssertFalse(mixBarTitle().contains("正在播放"),
                       "preparing 期间绝不能显示「正在播放」：\(mixBarTitle())")
        attachScreen("助眠-加载中")

        XCTAssertTrue(waitForMixBarTitle("正在播放（1）", timeout: 8),
                      "加载完成后应变为「正在播放（1）」，实际：\(mixBarTitle())")
        XCTAssertFalse(toggleValue("heavy-rain").contains("加载中"),
                       "加载完成后卡片 a11y 不应再是加载中：\(toggleValue("heavy-rain"))")
        XCTAssertTrue(toggleLabel("heavy-rain").hasPrefix("关掉 "), "加载完成后卡片应为开")
    }

    // MARK: - 1c. 预热（Z-4；12-21 拍板：当前分类 + 6 套内置组合层；demo 开关可观测）

    func testPrefetchOnEntryAndCategorySwitchWarmsCacheWithoutDownloads() {
        launch(extra: ["JZ_SLEEP_PREFETCH": "1"])
        openSleepViaSidebar()

        // 进页：自然 12 + 6 套内置组合去重 9 = 21 条（Demo 每条记 1 MiB cache；不标下载）。
        // ByteText.megabytes 整数值不带小数（实测「21 MB」，真机 r103 亦为「缓存 35 MB」），断言按实际格式。
        XCTAssertTrue(waitForLabelContaining("sleep.footer.downloaded", "缓存 21 MB", timeout: 15),
                      "进页预热后应缓存 21 MB，实际：\(label(of: "sleep.footer.downloaded"))")
        XCTAssertTrue(label(of: "sleep.footer.downloaded").contains("已下载 0 个"),
                      "预热不得标已下载：\(label(of: "sleep.footer.downloaded"))")
        XCTAssertFalse(downloadedBadge("heavy-rain").exists, "预热不得亮下载徽标")
        attachScreen("助眠-进页预热")

        // 切雨分类：新增 light-rain / rain-on-car-roof / rain-on-umbrella / rain-on-leaves 4 条 → 25.0 MB。
        selectCategory("rain")
        XCTAssertTrue(waitForLabelContaining("sleep.footer.downloaded", "缓存 25 MB", timeout: 15),
                      "切分类预热后应缓存 25 MB，实际：\(label(of: "sleep.footer.downloaded"))")
        XCTAssertTrue(label(of: "sleep.footer.downloaded").contains("已下载 0 个"),
                      "切分类预热也不得标已下载")

        // 点已预热层：命中缓存，不再增加缓存字节，直接进入播放。
        tapToggle("heavy-rain")
        XCTAssertTrue(waitForMixBarTitle("正在播放（1）", timeout: 12),
                      "预热后点播应直接播放，实际：\(mixBarTitle())")
        XCTAssertTrue(waitForLabelContaining("sleep.footer.downloaded", "缓存 25.0 MB", timeout: 6),
                      "命中缓存不应再增加缓存，实际：\(label(of: "sleep.footer.downloaded"))")
        XCTAssertFalse(downloadedBadge("heavy-rain").exists, "点播缓存不标已下载")
        attachScreen("助眠-预热命中")
    }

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

    func testBuiltInPresetApplyCustomSaveDelete() {
        launch()
        openSleepViaSidebar()

        // 内置「雨夜」= 大雨 0.70 + 雷声 0.25 + 雨打窗 0.45。
        let rainy = app.buttons["sleep.preset.rainy-night"]
        XCTAssertTrue(rainy.waitForExistence(timeout: 10), "没有内置组合卡 sleep.preset.rainy-night")
        rainy.tap()
        XCTAssertTrue(waitForMixBarTitle("正在播放（3）", timeout: 12),
                      "套雨夜后应为「正在播放（3）」，实际：\(mixBarTitle())")
        // 雨夜的三层都在「雨」分类：切到雨分类再断言卡片选中态（分类只影响展示，不影响混音）。
        selectCategory("rain")
        XCTAssertTrue(waitForToggle("heavy-rain", isOn: true), "雨夜未打开大雨")
        XCTAssertTrue(waitForToggle("thunder", isOn: true), "雨夜未打开雷声")
        XCTAssertTrue(waitForToggle("rain-on-window", isOn: true), "雨夜未打开雨打窗")
        attachScreen("助眠-组合")

        // 存命名自定义：滚到「存下当前混音」→ 弹窗输入名字 → 保存。
        let save = revealSaveCard()
        XCTAssertTrue(save.exists && save.isHittable, "找不到保存当前混音的卡 sleep.preset.save")
        save.tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 8), "点保存卡没弹出命名弹窗")
        let field = alert.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 6), "命名弹窗没有输入框")
        field.tap()
        field.typeText("mix2026")
        let confirm = alert.buttons["保存"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 6), "命名弹窗没有「保存」")
        confirm.tap()

        let custom = revealCustomPreset(named: "mix2026")
        XCTAssertTrue(custom.waitForExistence(timeout: 12), "保存后组合条没出现自定义卡「mix2026」")
        XCTAssertTrue(waitUntil(timeout: 8) { self.isFullyVisible(self.presetButton(named: "mix2026")) },
                      "自定义卡「mix2026」没滚到可见位置")

        // 重置清空 → 点自定义卡恢复三层（应用）。
        let reset = app.buttons["sleep.mixbar.reset"]
        XCTAssertTrue(reset.waitForExistence(timeout: 8), "没有混音条重置按钮 sleep.mixbar.reset")
        reset.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !self.element("sleep.mixbar").exists }, "重置后混音条应消失")
        XCTAssertTrue(waitForToggle("heavy-rain", isOn: false), "重置后大雨应关闭")
        let customToApply = revealCustomPreset(named: "mix2026")
        XCTAssertTrue(customToApply.exists && customToApply.isHittable, "自定义卡「mix2026」不可点")
        customToApply.tap()
        XCTAssertTrue(waitForMixBarTitle("正在播放（3）", timeout: 12),
                      "应用自定义组合后应为「正在播放（3）」，实际：\(mixBarTitle())")
        XCTAssertTrue(waitForToggle("rain-on-window", isOn: true), "应用自定义组合后雨打窗应打开")

        // 删除 ✕：只删卡，不弹确认；卡消失。
        let deleteButton = deletePresetButton(named: "mix2026")
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 8), "自定义卡没有删除按钮「删除组合「mix2026」」")
        deleteButton.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !self.presetButton(named: "mix2026").exists },
                      "点删除后自定义卡「mix2026」应消失")

        // 空名保存 → 规则落到默认名「我的组合」。
        let saveAgain = revealSaveCard()
        XCTAssertTrue(saveAgain.exists && saveAgain.isHittable, "删除后找不到保存当前混音的卡")
        saveAgain.tap()
        let alert2 = app.alerts.firstMatch
        XCTAssertTrue(alert2.waitForExistence(timeout: 8), "第二次保存没弹命名弹窗")
        let confirm2 = alert2.buttons["保存"]
        XCTAssertTrue(confirm2.waitForExistence(timeout: 6), "命名弹窗没有「保存」")
        confirm2.tap()
        let defaultCard = revealCustomPreset(named: "我的组合")
        XCTAssertTrue(defaultCard.waitForExistence(timeout: 12), "空名保存后没出现默认名组合卡「我的组合」")
        XCTAssertTrue(isFullyVisible(defaultCard), "默认名组合卡「我的组合」没滚到可见位置")
    }

    // MARK: - 4. 自定义组合跨重启保留（S3-4；FR-SLEEP-003）

    func testCustomPresetPersistsAcrossRelaunch() {
        launch()
        openSleepViaSidebar()

        let rainy = app.buttons["sleep.preset.rainy-night"]
        XCTAssertTrue(rainy.waitForExistence(timeout: 10), "没有内置组合卡 sleep.preset.rainy-night")
        rainy.tap()
        XCTAssertTrue(waitForMixBarTitle("正在播放（3）", timeout: 12),
                      "套雨夜后应为「正在播放（3）」，实际：\(mixBarTitle())")
        let save = revealSaveCard()
        XCTAssertTrue(save.exists && save.isHittable, "找不到保存当前混音的卡")
        save.tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 8), "点保存卡没弹出命名弹窗")
        let field = alert.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 6), "命名弹窗没有输入框")
        field.tap()
        field.typeText("keep2026")
        let confirm = alert.buttons["保存"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 6), "命名弹窗没有「保存」")
        confirm.tap()
        let saved = revealCustomPreset(named: "keep2026")
        XCTAssertTrue(saved.waitForExistence(timeout: 12), "保存后没出现自定义卡「keep2026」")

        // 杀进程重开（不带 RESET，保留自定义组合）。
        relaunchKeepingPresets()
        openSleepViaSidebar()
        let persisted = revealCustomPreset(named: "keep2026")
        XCTAssertTrue(persisted.waitForExistence(timeout: 15), "重启后自定义组合卡「keep2026」没保留")
        XCTAssertTrue(isFullyVisible(persisted), "重启后「keep2026」卡没在可见位置")
        persisted.tap()
        XCTAssertTrue(waitForMixBarTitle("正在播放（3）", timeout: 12),
                      "重启后应用自定义组合应为「正在播放（3）」，实际：\(mixBarTitle())")
        // 重启后分类回到默认自然；切到雨再断言三层卡片选中态。
        selectCategory("rain")
        XCTAssertTrue(waitForToggle("heavy-rain", isOn: true), "重启后应用组合未打开大雨")
        XCTAssertTrue(waitForToggle("thunder", isOn: true), "重启后应用组合未打开雷声")
        XCTAssertTrue(waitForToggle("rain-on-window", isOn: true), "重启后应用组合未打开雨打窗")
        attachScreen("助眠-组合-重启保留")
    }

    // MARK: - 5. 定时菜单四档 + 自定义校验/倒计时/关闭（S3-5；FR-SLEEP-004）

    func testTimerDialogChoicesCustomValidationAndCancel() {
        launch()
        openSleepViaSidebar()

        // 定时菜单：四档 + 自定义 + 取消；未定时不该有「关闭定时」。
        openTimerDialog()
        for minutes in [15, 30, 60, 90] {
            XCTAssertTrue(dialogButton(containing: "\(minutes) 分钟").exists,
                          "定时菜单缺少「\(minutes) 分钟」")
        }
        XCTAssertTrue(dialogButton(containing: "自定义").exists, "定时菜单缺少「自定义…」")
        XCTAssertTrue(dialogButton(containing: "取消").exists, "定时菜单缺少「取消」")
        XCTAssertFalse(dialogButton(containing: "关闭定时").exists, "未定时不应出现「关闭定时」")

        // 自定义：空输入非法 → 有提示、开始置灰。
        dialogButton(containing: "自定义").tap()
        let field = app.textFields["sleep.timer.custom.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10), "自定义定时弹窗没有输入框 sleep.timer.custom.field")
        let hint = element("sleep.timer.custom.hint")
        XCTAssertTrue(hint.waitForExistence(timeout: 6), "自定义定时弹窗没有提示 sleep.timer.custom.hint")
        let confirm = app.buttons["sleep.timer.custom.confirm"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 6), "自定义定时弹窗没有开始按钮")
        XCTAssertTrue(waitForLabel("sleep.timer.custom.hint", equalTo: "请输入 1–720 分钟", timeout: 6),
                      "空输入提示不对：\(label(of: "sleep.timer.custom.hint"))")
        XCTAssertFalse(confirm.isEnabled, "空输入时「开始」应置灰")

        // 0 非法；在 0 后追加 721 → "0721"=721 仍非法；提示不变、开始仍置灰。
        field.tap()
        field.typeText("0")
        XCTAssertTrue(waitForLabel("sleep.timer.custom.hint", equalTo: "请输入 1–720 分钟", timeout: 5),
                      "输入 0 后提示不对：\(label(of: "sleep.timer.custom.hint"))")
        XCTAssertFalse(confirm.isEnabled, "输入 0 时「开始」应置灰")
        field.typeText("721")
        XCTAssertTrue(waitForLabel("sleep.timer.custom.hint", equalTo: "请输入 1–720 分钟", timeout: 5),
                      "输入 721 后提示不对：\(label(of: "sleep.timer.custom.hint"))")
        XCTAssertFalse(confirm.isEnabled, "输入 721 时「开始」应置灰")

        // 清掉后输入 1 → 合法；提示变说明、开始可用。
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4))
        field.typeText("1")
        XCTAssertTrue(waitForLabel("sleep.timer.custom.hint", equalTo: "到点后先淡出 30 秒再停。", timeout: 6),
                      "输入 1 后提示不对：\(label(of: "sleep.timer.custom.hint"))")
        XCTAssertTrue(waitUntil(timeout: 5) { self.app.buttons["sleep.timer.custom.confirm"].isEnabled },
                      "输入 1 后「开始」应可用")
        confirm.tap()

        // 倒计时出现（1 分钟 → 1:00 / 0:5x）。
        XCTAssertTrue(element("sleep.timer.custom.field").waitForNonExistence(timeout: 8),
                      "点开始后自定义弹窗应关闭")
        XCTAssertTrue(waitForTimerCountdown(timeout: 10),
                      "设定 1 分钟后定时按钮应显示 m:ss 倒计时，实际：\(timerLabel())")
        XCTAssertNotEqual(timerLabel(), "定时", "定时中按钮不应还显示「定时」")
        attachScreen("助眠-定时")

        // 关闭定时 → 恢复「定时」。
        openTimerDialog()
        let closeTimer = dialogButton(containing: "关闭定时")
        XCTAssertTrue(closeTimer.waitForExistence(timeout: 6), "定时中菜单没有「关闭定时」")
        closeTimer.tap()
        XCTAssertTrue(waitForTimerIdle(timeout: 10), "关闭定时后应恢复「定时」，实际：\(timerLabel())")

        // 选 15 分钟档 → 倒计时；再关闭。
        openTimerDialog()
        dialogButton(containing: "15 分钟").tap()
        XCTAssertTrue(waitForTimerCountdown(timeout: 10),
                      "选 15 分钟后应显示倒计时，实际：\(timerLabel())")
        openTimerDialog()
        XCTAssertTrue(dialogButton(containing: "关闭定时").waitForExistence(timeout: 6),
                      "15 分钟定时中菜单没有「关闭定时」")
        dialogButton(containing: "关闭定时").tap()
        XCTAssertTrue(waitForTimerIdle(timeout: 10), "关闭 15 分钟定时后应恢复「定时」，实际：\(timerLabel())")

        // 自定义弹窗取消：不设定时、不静默提交。
        openTimerDialog()
        dialogButton(containing: "自定义").tap()
        XCTAssertTrue(app.textFields["sleep.timer.custom.field"].waitForExistence(timeout: 10),
                      "再次打开自定义定时弹窗失败")
        let field2 = app.textFields["sleep.timer.custom.field"]
        field2.tap()
        field2.typeText("5")
        let cancel = app.buttons["sleep.timer.custom.cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 6), "自定义定时弹窗没有取消按钮 sleep.timer.custom.cancel")
        cancel.tap()
        XCTAssertTrue(element("sleep.timer.custom.field").waitForNonExistence(timeout: 8),
                      "点取消后自定义定时弹窗应关闭")
        settle(0.6)
        XCTAssertEqual(timerLabel(), "定时", "取消自定义定时后不应设定时，实际：\(timerLabel())")
    }

    // MARK: - 6. 整类下载 + 缓存清理 + 删除全部 + 占用/菜单项（S3-6；FR-SLEEP-005）

    func testDownloadCategoryCacheUsageAndRemoveAll() {
        launch()
        openSleepViaSidebar()

        // 先在自然分类在线播一条（river）制造 1 MiB 播放缓存（雨分类 8 张卡时页脚在可视区，到雨分类再读页脚）。
        XCTAssertTrue(element("sleep.tile.river").waitForExistence(timeout: 10), "自然分类没有 river 卡")
        tapToggle("river")
        XCTAssertTrue(waitForMixBarTitle("正在播放（1）", timeout: 12),
                      "在线播放 river 后应为「正在播放（1）」，实际：\(mixBarTitle())")

        // 切到雨分类：页脚可见；缓存 1.0 MB、下载 0 个。
        selectCategory("rain")
        XCTAssertTrue(waitForLabelContaining("sleep.footer.downloaded", "缓存 1.0 MB", timeout: 10),
                      "在线播放后缓存应记 1.0 MB，实际：\(label(of: "sleep.footer.downloaded"))")
        XCTAssertTrue(label(of: "sleep.footer.downloaded").contains("已下载 0 个"),
                      "初始下载数应为 0：\(label(of: "sleep.footer.downloaded"))")

        // 0 下载时菜单没有「删除全部已下载」。
        openLibraryMenu()
        XCTAssertTrue(dialogOrMenuItem(containing: "清理播放缓存").exists, "下载菜单缺少「清理播放缓存」")
        XCTAssertTrue(dialogOrMenuItem(containing: "下载「雨」全部").exists, "下载菜单缺少「下载「雨」全部」")
        XCTAssertFalse(dialogOrMenuItem(containing: "删除全部已下载").exists, "0 下载时不应出现「删除全部已下载」")

        // 整类下载雨（8 条）→ 8 个 green check + 计数。
        tapLibraryItem(identifier: "sleep.library.downloadCategory", labelContaining: "下载「雨」全部")
        XCTAssertTrue(waitForLabelContaining("sleep.footer.downloaded", "已下载 8 个", timeout: 15),
                      "整类下载后应显示「已下载 8 个」，实际：\(label(of: "sleep.footer.downloaded"))")
        XCTAssertTrue(label(of: "sleep.footer.downloaded").contains("本地 8.0 MB"),
                      "整类下载后本地应 8.0 MB：\(label(of: "sleep.footer.downloaded"))")
        XCTAssertTrue(waitForDownloaded("heavy-rain", exists: true, timeout: 10), "下载后大雨卡应有下载徽标")
        XCTAssertTrue(waitForDownloaded("rain-on-leaves", exists: true, timeout: 10), "下载后雨打树叶卡应有下载徽标")
        XCTAssertEqual(toggleLabel("heavy-rain"), "打开 大雨", "下载不应自动开层")

        // 菜单出现「删除全部已下载」→ 清理播放缓存 → 缓存 0.0 MB、下载仍 8 个。
        openLibraryMenu()
        XCTAssertTrue(dialogOrMenuItem(containing: "删除全部已下载").exists, "8 个下载时菜单应出现「删除全部已下载」")
        tapLibraryItem(identifier: "sleep.library.clearCache", labelContaining: "清理播放缓存")
        XCTAssertTrue(waitForLabelContaining("sleep.footer.downloaded", "缓存 0.0 MB", timeout: 10),
                      "清理缓存后应显示「缓存 0.0 MB」，实际：\(label(of: "sleep.footer.downloaded"))")
        XCTAssertTrue(label(of: "sleep.footer.downloaded").contains("已下载 8 个"),
                      "清缓存不应删下载项：\(label(of: "sleep.footer.downloaded"))")

        // 删除全部已下载（无二次确认）→ 0 个、徽标消失。
        openLibraryMenu()
        tapLibraryItem(identifier: "sleep.library.removeAll", labelContaining: "删除全部已下载")
        XCTAssertTrue(waitForLabelContaining("sleep.footer.downloaded", "已下载 0 个", timeout: 12),
                      "删除全部后应显示「已下载 0 个」，实际：\(label(of: "sleep.footer.downloaded"))")
        XCTAssertTrue(label(of: "sleep.footer.downloaded").contains("本地 0.0 MB"),
                      "删除全部后本地应 0.0 MB：\(label(of: "sleep.footer.downloaded"))")
        XCTAssertTrue(waitForDownloaded("heavy-rain", exists: false, timeout: 10), "删除全部后大雨卡下载徽标应消失")
        XCTAssertTrue(waitForDownloaded("rain-on-leaves", exists: false, timeout: 10), "删除全部后雨打树叶卡下载徽标应消失")
        attachScreen("助眠-下载")

        // 菜单项消失（0 下载）。
        openLibraryMenu()
        XCTAssertTrue(dialogOrMenuItem(containing: "清理播放缓存").exists, "下载菜单缺少「清理播放缓存」")
        XCTAssertFalse(dialogOrMenuItem(containing: "删除全部已下载").exists, "删除全部后菜单不应再出现「删除全部已下载」")
    }

    // MARK: - 7. 弹层里单条下载/删除 + 绿勾（S3-6；FR-SLEEP-005）

    func testSingleDownloadDeleteInSheet() {
        launch()
        openSleepViaSidebar()
        selectCategory("rain")
        XCTAssertFalse(downloadedBadge("heavy-rain").exists, "初始大雨不应有下载徽标")

        // 点名字 → 弹层（不直接下载）；未下载只有下载按钮。
        openVolumeSheet("heavy-rain")
        XCTAssertEqual(label(of: "sleep.volume.sheet"), "大雨", "弹层标题应为大雨：\(label(of: "sleep.volume.sheet"))")
        let download = app.buttons["sleep.volume.download"]
        XCTAssertTrue(download.waitForExistence(timeout: 6), "弹层缺少下载按钮 sleep.volume.download")
        XCTAssertFalse(app.buttons["sleep.volume.remove"].exists, "未下载时弹层不应有删除按钮")
        download.tap()
        let remove = app.buttons["sleep.volume.remove"]
        XCTAssertTrue(remove.waitForExistence(timeout: 10), "下载成功后弹层应出现删除按钮 sleep.volume.remove")
        attachScreen("助眠-下载-sheet")
        closeVolumeSheet()
        XCTAssertTrue(waitForDownloaded("heavy-rain", exists: true, timeout: 10), "下载后卡片应出现下载徽标")

        // 再开弹层删除 → 下载徽标消失。
        openVolumeSheet("heavy-rain")
        XCTAssertTrue(app.buttons["sleep.volume.remove"].waitForExistence(timeout: 8), "已下载时弹层缺少删除按钮")
        app.buttons["sleep.volume.remove"].tap()
        XCTAssertTrue(app.buttons["sleep.volume.download"].waitForExistence(timeout: 10),
                      "删除后弹层应恢复下载按钮")
        closeVolumeSheet()
        XCTAssertTrue(waitForDownloaded("heavy-rain", exists: false, timeout: 10), "删除后卡片下载徽标应消失")
    }

    // MARK: - 8. 离线：已下载可播 + 未下载提示/不选中/持续/可关（S3-6/S3-9；FR-SLEEP-005/008）

    func testOfflineUndownloadedNoticeAndDownloadedStillPlays() {
        launch(extra: ["JZ_SLEEP_OFFLINE": "1"])
        openSleepViaSidebar()
        selectCategory("rain")

        // 预置已下载：rain-on-window 可播、无提示。
        XCTAssertTrue(waitForDownloaded("rain-on-window", exists: true, timeout: 10),
                      "离线场景应预置雨打窗为已下载")
        tapToggle("rain-on-window")
        XCTAssertTrue(waitForMixBarTitle("正在播放（1）", timeout: 12),
                      "离线时已下载层应能播放，实际：\(mixBarTitle())")
        XCTAssertTrue(waitForLabel("sleep.mixbar.summary", equalTo: "雨打窗", timeout: 8),
                      "摘要应为雨打窗，实际：\(label(of: "sleep.mixbar.summary"))")
        XCTAssertFalse(element("sleep.notice").exists, "已下载可播时不应有提示")

        // 点未下载层：提示、不选中、不影响已播层、无徽标。
        tapToggle("heavy-rain")
        XCTAssertTrue(element("sleep.notice").waitForExistence(timeout: 12), "离线点未下载层没有提示 sleep.notice")
        XCTAssertTrue(waitForLabel("sleep.notice", equalTo: "现在没有网络，先下载才能听", timeout: 8),
                      "离线提示文案不对：\(label(of: "sleep.notice"))")
        XCTAssertTrue(waitForToggle("heavy-rain", isOn: false),
                      "离线未下载层不应被选中：\(toggleLabel("heavy-rain"))")
        XCTAssertTrue(waitForMixBarTitle("正在播放（1）", timeout: 8),
                      "失败不应影响已在播的层：\(mixBarTitle())")
        XCTAssertFalse(downloadedBadge("heavy-rain").exists, "未下载层不应有下载徽标")
        attachScreen("助眠-离线")

        // 提示持续 >2s（不自动消失），文案不变。
        settle(2.2)
        XCTAssertTrue(element("sleep.notice").exists, "提示不应自动消失（应持续可见直到关闭）")
        XCTAssertEqual(label(of: "sleep.notice"), "现在没有网络，先下载才能听", "提示文案不应变化")

        // 关闭提示：消失，正在播的层不受影响。
        let dismiss = app.buttons["sleep.notice.dismiss"]
        XCTAssertTrue(dismiss.waitForExistence(timeout: 6), "提示行缺少关闭按钮 sleep.notice.dismiss")
        dismiss.tap()
        XCTAssertTrue(element("sleep.notice").waitForNonExistence(timeout: 8), "点知道了后提示应关闭")
        XCTAssertTrue(waitForMixBarTitle("正在播放（1）", timeout: 8),
                      "关闭提示不应打断正在播的层：\(mixBarTitle())")
    }

    // MARK: - 9. 源取流失败 + 下载失败：提示且不选中/不绿勾（S3-9；FR-SLEEP-008）

    func testSourceFailureAndDownloadFailureNotice() {
        // A. JZ_SLEEP_SOURCE_FAIL=1：未下载取流失败 → 提示、不选中、无混音条。
        launch(extra: ["JZ_SLEEP_SOURCE_FAIL": "1"])
        openSleepViaSidebar()
        selectCategory("rain")
        tapToggle("heavy-rain")
        XCTAssertTrue(element("sleep.notice").waitForExistence(timeout: 12), "取流失败没有提示 sleep.notice")
        XCTAssertTrue(waitUntil(timeout: 8) {
            let text = self.label(of: "sleep.notice")
            return text.contains("稍后再试") || text.contains("取不到")
        }, "取流失败提示文案不对：\(label(of: "sleep.notice"))")
        XCTAssertTrue(waitForToggle("heavy-rain", isOn: false),
                      "取流失败后层不应被选中：\(toggleLabel("heavy-rain"))")
        XCTAssertFalse(element("sleep.mixbar").exists, "取流失败后不应出现混音条")
        attachScreen("助眠-源失败")

        // B. 重启切到 JZ_SLEEP_DOWNLOAD_FAIL=1：单条 + 整类下载失败都不冒充成功。
        app.terminate()
        app.launchEnvironment = ["JZ_DEMO": "1", "JZ_SKIP_SPLASH": "1", "JZ_SLEEP_RESET": "1", "JZ_SLEEP_DOWNLOAD_FAIL": "1"]
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "重启后 App 没在前台")
        XCTAssertTrue(app.buttons["tab.discover"].waitForExistence(timeout: 15), "重启后五 Tab 没出现")
        openSleepViaSidebar()
        selectCategory("rain")

        // 单条：弹层里点下载 → 关闭弹层 → 提示（没下载成功）、无绿勾。
        openVolumeSheet("heavy-rain")
        let download = app.buttons["sleep.volume.download"]
        XCTAssertTrue(download.waitForExistence(timeout: 6), "弹层缺少下载按钮")
        download.tap()
        settle(1.0)
        XCTAssertFalse(downloadedBadge("heavy-rain").exists, "下载失败不应出现下载徽标")
        closeVolumeSheet()
        XCTAssertTrue(element("sleep.notice").waitForExistence(timeout: 10), "单条下载失败没有提示 sleep.notice")
        XCTAssertTrue(waitForLabelContaining("sleep.notice", "没下载成功", timeout: 8),
                      "单条下载失败文案不对：\(label(of: "sleep.notice"))")
        XCTAssertFalse(downloadedBadge("heavy-rain").exists, "下载失败不应出现下载徽标")
        app.buttons["sleep.notice.dismiss"].tap()
        XCTAssertTrue(element("sleep.notice").waitForNonExistence(timeout: 8), "点知道了后提示应关闭")

        // 整类：菜单下载雨全部 → 提示（没下载成功）、无绿勾。
        openLibraryMenu()
        tapLibraryItem(identifier: "sleep.library.downloadCategory", labelContaining: "下载「雨」全部")
        XCTAssertTrue(element("sleep.notice").waitForExistence(timeout: 12), "整类下载失败没有提示 sleep.notice")
        XCTAssertTrue(waitForLabelContaining("sleep.notice", "没下载成功", timeout: 8),
                      "整类下载失败文案不对：\(label(of: "sleep.notice"))")
        XCTAssertFalse(downloadedBadge("heavy-rain").exists, "整类下载失败不应出现下载徽标")
        XCTAssertFalse(downloadedBadge("light-rain").exists, "整类下载失败不应出现下载徽标")
        attachScreen("助眠-下载失败")
    }

    // MARK: - 10. 离页/返回保留混音；暂停/恢复；重置清空（S3-8；FR-SLEEP-007）

    func testLeaveReturnRetainsMixAndPauseResume() {
        launch()
        openSleepViaSidebar()
        selectCategory("rain")
        tapToggle("heavy-rain")
        tapToggle("light-rain")
        XCTAssertTrue(waitForMixBarTitle("正在播放（2）", timeout: 12),
                      "开 2 层后应为「正在播放（2）」，实际：\(mixBarTitle())")
        XCTAssertTrue(waitForLabel("sleep.mixbar.summary", equalTo: "细雨 + 大雨", timeout: 8),
                      "摘要不对：\(label(of: "sleep.mixbar.summary"))")

        // 返回发现页 → 再进：仍 2 层 + 混音条。
        goBack()
        XCTAssertTrue(element("screen.discover").waitForExistence(timeout: 10), "返回后没回发现页")
        XCTAssertTrue(element("screen.sleep").waitForNonExistence(timeout: 8), "返回后仍停在助眠页")
        openSleepViaSidebar()
        XCTAssertTrue(waitForMixBarTitle("正在播放（2）", timeout: 12),
                      "再进后应为「正在播放（2）」，实际：\(mixBarTitle())")
        XCTAssertTrue(waitForToggle("heavy-rain", isOn: true), "再进后大雨应仍打开")
        XCTAssertTrue(waitForToggle("light-rain", isOn: true), "再进后细雨应仍打开")

        // 暂停 → 返回 → 再进：已暂停（2）且层/音量保留。
        let barToggle = app.buttons["sleep.mixbar.toggle"]
        XCTAssertTrue(barToggle.waitForExistence(timeout: 8), "没有混音条播放/暂停按钮 sleep.mixbar.toggle")
        XCTAssertEqual(barToggle.label, "暂停", "播放中混音条按钮应为暂停：\(barToggle.label)")
        barToggle.tap()
        XCTAssertTrue(waitForMixBarTitle("已暂停（2）", timeout: 10),
                      "暂停后应为「已暂停（2）」，实际：\(mixBarTitle())")
        XCTAssertEqual(app.buttons["sleep.mixbar.toggle"].label, "播放", "暂停后混音条按钮应为播放")
        attachScreen("助眠-保留")
        goBack()
        XCTAssertTrue(element("screen.discover").waitForExistence(timeout: 10), "暂停后返回没回发现页")
        openSleepViaSidebar()
        XCTAssertTrue(waitForMixBarTitle("已暂停（2）", timeout: 12),
                      "暂停后再进应为「已暂停（2）」，实际：\(mixBarTitle())")
        XCTAssertTrue(waitForToggle("heavy-rain", isOn: true), "暂停后再进大雨层应保留")
        XCTAssertTrue(waitForToggle("light-rain", isOn: true), "暂停后再进细雨层应保留")

        // 点播放 → 恢复；重置 → 清空、混音条消失。
        app.buttons["sleep.mixbar.toggle"].tap()
        XCTAssertTrue(waitForMixBarTitle("正在播放（2）", timeout: 10),
                      "点播放后应恢复「正在播放（2）」，实际：\(mixBarTitle())")
        let reset = app.buttons["sleep.mixbar.reset"]
        XCTAssertTrue(reset.waitForExistence(timeout: 8), "没有混音条重置按钮 sleep.mixbar.reset")
        reset.tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !self.element("sleep.mixbar").exists }, "重置后混音条应消失")
        XCTAssertTrue(waitForToggle("heavy-rain", isOn: false), "重置后大雨应关闭")
        XCTAssertTrue(waitForToggle("light-rain", isOn: false), "重置后细雨应关闭")

        // 再进仍为空（重置不残层）。
        goBack()
        XCTAssertTrue(element("screen.discover").waitForExistence(timeout: 10), "重置后返回没回发现页")
        openSleepViaSidebar()
        XCTAssertFalse(element("sleep.mixbar").exists, "重置后再进不应残留混音条")
        XCTAssertTrue(waitForToggle("heavy-rain", isOn: false), "重置后再进大雨应仍关闭")
    }

    // MARK: - 11. 助眠页隐藏迷你条、离开恢复（S3-1；FR-SLEEP-001 / FR-APP-010）

    func testMiniPlayerHiddenOnSleepAndRestored() {
        launch()
        XCTAssertTrue(app.buttons["player.mini"].waitForExistence(timeout: 20), "演示队列当前曲没出现迷你播放条")
        openSleepViaSidebar()
        XCTAssertTrue(element("screen.sleep").waitForExistence(timeout: 10), "没进助眠页")
        XCTAssertTrue(element("player.mini").waitForNonExistence(timeout: 8),
                      "助眠页内不应显示歌曲迷你条 player.mini")
        attachScreen("助眠-迷你条隐藏")

        // 切 Tab：迷你条恢复（不在发现页）；回发现页仍停在助眠页 → 再次隐藏。
        app.buttons["tab.favorites"].tap()
        XCTAssertTrue(app.buttons["player.mini"].waitForExistence(timeout: 10), "切到其它 Tab 后迷你条应恢复")
        app.buttons["tab.discover"].tap()
        XCTAssertTrue(element("screen.sleep").waitForExistence(timeout: 10),
                      "切回发现页应仍停在助眠页（sleepPresented 保留）")
        XCTAssertTrue(element("player.mini").waitForNonExistence(timeout: 8),
                      "回到助眠页后迷你条应再次隐藏")

        // 返回发现页：迷你条恢复。
        goBack()
        XCTAssertTrue(element("screen.discover").waitForExistence(timeout: 10), "返回后没回发现页")
        XCTAssertTrue(app.buttons["player.mini"].waitForExistence(timeout: 10), "返回发现页后迷你条应恢复")
        attachScreen("助眠-迷你条恢复")
    }

    // MARK: - 12. 与音乐互斥：开层暂停音乐、音乐起播让位保留层（S3-7；FR-SLEEP-006/007）

    func testSleepPausesMusicAndMusicStopsSleep() {
        launch()
        // 启动后音乐在播（demo 队列自动播放）：打开播放页看按钮为「暂停」。
        let mini = app.buttons["player.mini"]
        XCTAssertTrue(mini.waitForExistence(timeout: 20), "演示队列当前曲没出现迷你播放条")
        mini.tap()
        XCTAssertTrue(app.buttons["player.close"].waitForExistence(timeout: 10), "播放页没打开")
        XCTAssertTrue(waitUntil(timeout: 12) { self.app.buttons["player.playpause"].label == "暂停" },
                      "启动后音乐应在播放（按钮应为暂停），实际：\(app.buttons["player.playpause"].label)")
        app.buttons["player.close"].tap()
        XCTAssertTrue(waitForDisappear("player.close"), "播放页没关掉")

        // 进助眠开一层 → 助眠 acquire 让音乐暂停；切收藏 Tab 经迷你条进播放页看已暂停。
        openSleepViaSidebar()
        selectCategory("rain")
        tapToggle("heavy-rain")
        XCTAssertTrue(waitForMixBarTitle("正在播放（1）", timeout: 12),
                      "开 1 层后应为「正在播放（1）」，实际：\(mixBarTitle())")
        app.buttons["tab.favorites"].tap()
        XCTAssertTrue(app.buttons["player.mini"].waitForExistence(timeout: 10), "切到收藏 Tab 后迷你条没出现")
        app.buttons["player.mini"].tap()
        XCTAssertTrue(app.buttons["player.close"].waitForExistence(timeout: 10), "播放页没打开")
        XCTAssertTrue(waitUntil(timeout: 12) { self.app.buttons["player.playpause"].label == "播放" },
                      "助眠开层后音乐应已暂停（按钮应为播放），实际：\(app.buttons["player.playpause"].label)")

        // 点播放：音乐起 → 助眠让位停声、保留层。
        app.buttons["player.playpause"].tap()
        XCTAssertTrue(waitUntil(timeout: 12) { self.app.buttons["player.playpause"].label == "暂停" },
                      "点播放后音乐应恢复（按钮应为暂停），实际：\(app.buttons["player.playpause"].label)")
        app.buttons["player.close"].tap()
        XCTAssertTrue(waitForDisappear("player.close"), "播放页没关掉")

        // 回发现页仍停在助眠页：已暂停/已停止保留、层仍在。
        app.buttons["tab.discover"].tap()
        XCTAssertTrue(element("screen.sleep").waitForExistence(timeout: 10),
                      "从收藏 Tab 回发现页应仍停在助眠页（sleepPresented 保留）")
        XCTAssertTrue(waitUntil(timeout: 12) {
            let title = self.mixBarTitle()
            return title == "已暂停（1）" || title == "已停止 · 1 层保留"
        }, "音乐起播后助眠应让位并保留层（已暂停/已停止保留），实际：\(mixBarTitle())")
        XCTAssertTrue(waitForToggle("heavy-rain", isOn: true), "让位后大雨层应保留为打开")
        attachScreen("助眠-互斥")
    }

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
