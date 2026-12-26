import XCTest
import CoreGraphics

/// M5 片 4（设置页 11 组）UI 判据：分组/无下线开关、外观重启保留与深色下五 Tab、
/// 歌词字号与两处缓存清空二次确认、数据清理、iCloud 读回与导出提示、关于页、播放诊断、
/// 保存位置复用弹层、下载/识曲/下载完成通知开关重启保留（demo 权限恒授权，不弹系统权限窗）。
final class SettingsUITests: XCTestCase {
    private var app: XCUIApplication!
    private var cachedTop: CGFloat?

    private let groups: [(id: String, title: String)] = [
        ("settings.section.appearance", "外观"),
        ("settings.section.play", "播放"),
        ("settings.section.storage", "存储"),
        ("settings.section.heartbeat", "心动模式"),
        ("settings.section.lyrics", "歌词"),
        ("settings.section.playbackCache", "播放缓存"),
        ("settings.section.recognize", "识曲"),
        ("settings.section.downloads", "下载"),
        ("settings.section.data", "数据"),
        ("settings.section.about", "关于")
    ]

    private let retiredPhrases = [
        "音质偏好", "无源自动换源", "跨平台补源", "无源自动跳过", "连续跳过上限",
        "逐字动画", "QQ 歌词源", "默认偏移", "清空所有偏移"
    ]

    private let switchIdentifiers = [
        "settings.carAutoPlay", "settings.icloudBackup",
        "settings.wifiOnlyDownload", "settings.backgroundDownload",
        "settings.downloadNotifications"
    ]

    override func setUp() {
        continueAfterFailure = false
        cachedTop = nil
        app = XCUIApplication()
        app.launchEnvironment["JZ_DEMO"] = "1"
        app.launchEnvironment["JZ_SKIP_SPLASH"] = "1"
        // M7-S2：心跳演示状态复位（清空不感兴趣 + 播放模式回列表循环），避免前置套件残留影响「0 首」断言。
        app.launchEnvironment["JZ_HEARTBEAT_RESET"] = "1"
        app.launch()
    }

    override func tearDown() {
        app = nil
        super.tearDown()
    }

    // MARK: - 1. 11 组 + 歌单说明 + 心动滑杆 + 无下线项


    // MARK: - 2. 外观三档：深色重启保留 + 深色下五 Tab

    func testAppearancePersistsAcrossRelaunchAndDarkKeepsTabsReachable() {
        openSettings()
        selectSegment(picker: "settings.appearance",
                      option: "settings.appearance.dark",
                      label: "深色",
                      anchor: "settings.section.appearance")
        XCTAssertTrue(waitUntil(timeout: 5) {
            self.segmentSelected(picker: "settings.appearance",
                                 option: "settings.appearance.dark",
                                 label: "深色",
                                 anchor: "settings.section.appearance")
        }, "切「深色」后外观没有选中深色")
        attachScreen("设置-深色")

        relaunch()
        openSettings()
        XCTAssertTrue(waitUntil(timeout: 8) {
            self.segmentSelected(picker: "settings.appearance",
                                 option: "settings.appearance.dark",
                                 label: "深色",
                                 anchor: "settings.section.appearance")
        }, "重启后外观没有保留「深色」")

        let tabs: [(tab: String, screen: String)] = [
            ("discover", "screen.discover"),
            ("favorites", "screen.favorites"),
            ("recognize", "screen.recognize"),
            ("downloads", "screen.downloads"),
            ("settings", "screen.settings")
        ]
        for item in tabs {
            let button = app.buttons["tab.\(item.tab)"]
            XCTAssertTrue(button.waitForExistence(timeout: 10), "缺少 Tab：\(item.tab)")
            button.tap()
            XCTAssertTrue(element(item.screen).waitForExistence(timeout: 10),
                          "深色下切到 \(item.tab) 后没有 \(item.screen)")
        }
        attachScreen("深色-设置")

        selectSegment(picker: "settings.appearance",
                      option: "settings.appearance.system",
                      label: "跟随系统",
                      anchor: "settings.section.appearance")
        XCTAssertTrue(waitUntil(timeout: 5) {
            self.segmentSelected(picker: "settings.appearance",
                                 option: "settings.appearance.system",
                                 label: "跟随系统",
                                 anchor: "settings.section.appearance")
        }, "恢复「跟随系统」后外观没有选中跟随系统")
    }

    // MARK: - 3. 歌词字号重启保留 + 缓存上限步进 + 清空二次确认归零

    func testLyricsFontPersistsAndCacheClearNeedsConfirm() {
        openSettings()
        selectSegment(picker: "settings.lyricFont",
                      option: "settings.lyricFont.extraLarge",
                      label: "特大",
                      anchor: "settings.section.lyrics")
        XCTAssertTrue(waitUntil(timeout: 5) {
            self.segmentSelected(picker: "settings.lyricFont",
                                 option: "settings.lyricFont.extraLarge",
                                 label: "特大",
                                 anchor: "settings.section.lyrics")
        }, "选「特大」后歌词字号没有选中")

        relaunch()
        openSettings()
        ensureSegmentVisible(picker: "settings.lyricFont",
                             option: "settings.lyricFont.extraLarge",
                             label: "特大",
                             anchor: "settings.section.lyrics")
        XCTAssertTrue(waitUntil(timeout: 8) {
            self.segmentSelected(picker: "settings.lyricFont",
                                 option: "settings.lyricFont.extraLarge",
                                 label: "特大",
                                 anchor: "settings.section.lyrics")
        }, "重启后歌词字号没有保留「特大」")

        let limit = reveal("settings.lyrics.limit")
        XCTAssertTrue(limit.exists, "歌词组没有缓存上限 Stepper")
        let limitValue = reveal("settings.lyrics.limitValue")
        XCTAssertTrue(limitValue.exists && limitValue.label.contains("首"),
                      "歌词上限当前值文案不对：\(limitValue.label)")
        stepLimitOnce(stepper: "settings.lyrics.limit", value: "settings.lyrics.limitValue")

        let count = reveal("settings.lyrics.count")
        XCTAssertTrue(count.exists, "歌词组没有已缓存首数")
        XCTAssertTrue(count.label.contains("已缓存") && count.label.contains("首"),
                      "已缓存首数文案不对：\(count.label)")
        let before = count.label

        let clear = reveal("settings.lyrics.clear")
        XCTAssertTrue(clear.exists, "歌词组没有清空按钮")
        clear.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 6), "清空歌词缓存没有系统确认弹窗")
        attachScreen("设置-清空歌词缓存确认")
        answerClearAlert(containing: "歌词缓存", confirm: false)
        XCTAssertEqual(element("settings.lyrics.count").label, before, "取消清空后已缓存首数变了")

        _ = reveal("settings.lyrics.clear")
        element("settings.lyrics.clear").tap()
        answerClearAlert(containing: "歌词缓存", confirm: true)
        XCTAssertTrue(waitUntil(timeout: 10) {
            self.element("settings.lyrics.count").label == "已缓存 0 首"
        }, "清空后已缓存首数没归零：\(element("settings.lyrics.count").label)")

        scrollToTop()
        selectSegment(picker: "settings.lyricFont",
                      option: "settings.lyricFont.system",
                      label: "跟随系统",
                      anchor: "settings.section.lyrics")
        XCTAssertTrue(waitUntil(timeout: 5) {
            self.segmentSelected(picker: "settings.lyricFont",
                                 option: "settings.lyricFont.system",
                                 label: "跟随系统",
                                 anchor: "settings.section.lyrics")
        }, "恢复「跟随系统」后歌词字号没有选中")
    }

    // MARK: - 4. 播放缓存清空二次确认 + 归零

    func testPlaybackCacheClearNeedsConfirmAndZeroesUsage() {
        openSettings()
        let limit = reveal("settings.playbackCache.limit")
        XCTAssertTrue(limit.exists, "播放缓存组没有上限 Stepper")
        let usage = reveal("settings.playbackCache.usage")
        XCTAssertTrue(usage.exists, "播放缓存组没有已缓存首数/体积")
        XCTAssertTrue(usage.label.contains("已缓存") && usage.label.contains("首")
                      && usage.label.range(of: " · [0-9]+(\\.[0-9]+)? (B|KB|MB|GB|TB)$",
                                           options: .regularExpression) != nil,
                      "播放缓存已缓存文案不对：\(usage.label)")
        let before = usage.label

        let clear = reveal("settings.playbackCache.clear")
        XCTAssertTrue(clear.exists, "播放缓存组没有清空按钮")
        clear.tap()
        answerClearAlert(containing: "播放缓存", confirm: false)
        XCTAssertEqual(element("settings.playbackCache.usage").label, before, "取消清空后播放缓存文案变了")

        _ = reveal("settings.playbackCache.clear")
        element("settings.playbackCache.clear").tap()
        answerClearAlert(containing: "播放缓存", confirm: true)
        XCTAssertTrue(waitUntil(timeout: 10) {
            self.element("settings.playbackCache.usage").label == "已缓存 0 首 · 0 B"
        }, "清空后播放缓存没归零：\(element("settings.playbackCache.usage").label)")
    }

    // MARK: - 5. 数据清理：二次确认 + 三行归零


    // MARK: - 6. iCloud 备份开关 + 读回状态 + 导出收藏提示

    func testStorageBackupReadbackAndExportNote() {
        openSettings()
        let toggle = reveal("settings.icloudBackup")
        XCTAssertTrue(toggle.exists, "存储组没有 iCloud 备份开关")
        let note = reveal("settings.icloudBackup.note")
        XCTAssertTrue(note.exists, "存储组没有 iCloud 备份后果文案")
        let readback = reveal("settings.backupReadback")
        XCTAssertTrue(readback.exists, "存储组没有读回状态行")

        let offReadback = "当前状态：下载与导入的音乐不随 iCloud 备份"
        let onReadback = "当前状态：下载与导入的音乐随 iCloud 备份"
        XCTAssertTrue([offReadback, onReadback, "当前状态：尚未生效"].contains(readback.label),
                      "读回状态文案不在约定集合：\(readback.label)")

        setSwitch("settings.icloudBackup", on: true)
        _ = reveal("settings.backupReadback")
        XCTAssertTrue(waitUntil(timeout: 10) {
            self.element("settings.backupReadback").label == onReadback
        }, "开启 iCloud 备份后读回状态没变成随 iCloud 备份：\(element("settings.backupReadback").label)")
        let noteOn = reveal("settings.icloudBackup.note")
        XCTAssertTrue(noteOn.label.contains("已开启"), "开启后后果文案不对：\(noteOn.label)")

        setSwitch("settings.icloudBackup", on: false)
        _ = reveal("settings.backupReadback")
        XCTAssertTrue(waitUntil(timeout: 10) {
            self.element("settings.backupReadback").label == offReadback
        }, "关闭 iCloud 备份后读回状态没变成不随 iCloud 备份：\(element("settings.backupReadback").label)")
        let noteOff = reveal("settings.icloudBackup.note")
        XCTAssertTrue(noteOff.label.contains("已关闭"), "关闭后后果文案不对：\(noteOff.label)")

        _ = reveal("settings.exportFavorites")
        element("settings.exportFavorites").tap()
        let exportNote = reveal("settings.exportNote")
        XCTAssertTrue(exportNote.exists, "点导出收藏数据后没有导出提示")
        XCTAssertFalse(exportNote.label.isEmpty, "导出提示为空")
        attachScreen("设置-导出收藏数据")
    }

    // MARK: - 7. 关于页


    // MARK: - 8. 播放诊断页


    // MARK: - 9. 保存位置复用下载页同一弹层


    // MARK: - 10. 车载/下载开关 + 识曲聆听时长重启保留并恢复默认


    // MARK: - 11. 心动：熟悉度滑杆两端 + 不感兴趣计数/恢复入口（M7-S2 T10；S2-2/S2-5）


    // MARK: - 12. 歌单导入入口 + 导入页（M8-6 IMP）



    // MARK: - 滚动与元素

    private var visibleTop: CGFloat {
        if let cachedTop = cachedTop { return cachedTop }
        var top = app.frame.minY + 70
        let statusBar = app.statusBars.firstMatch
        if statusBar.exists {
            let frame = statusBar.frame
            if frame.height >= 10, frame.height <= 120 {
                top = frame.maxY + 8
            }
        }
        cachedTop = top
        return top
    }

    private var visibleBottom: CGFloat { app.frame.maxY - 170 }

    private func openSettings() {
        let tab = app.buttons["tab.settings"]
        XCTAssertTrue(tab.waitForExistence(timeout: 15), "没有设置 Tab")
        tab.tap()
        XCTAssertTrue(element("screen.settings").waitForExistence(timeout: 10), "设置页没打开")
    }

    private func relaunch() {
        settle(0.8)
        app.terminate()
        app.launch()
    }

    /// 以指定歌单 demo 场景（`JZ_DEMO_PLAYLIST_IMPORT`）重启 App：
    /// `1` = 预置 1 个歌单；`empty` = 空列表；仅 DEBUG + `JZ_DEMO=1` 生效（App 层 `DemoPlaylistImport`）。
    private func relaunchWithPlaylistImport(_ scenario: String) {
        settle(0.6)
        app.terminate()
        app.launchEnvironment["JZ_DEMO_PLAYLIST_IMPORT"] = scenario
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "App 没在前台启动")
    }

    private func goBack() {
        let back = app.navigationBars.buttons.firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5), "没有返回按钮")
        back.tap()
        settle()
    }

    private func reveal(_ identifier: String, maxScrolls: Int = 16) -> XCUIElement {
        let target = element(identifier)
        var scrolls = 0
        while scrolls < maxScrolls {
            if target.exists {
                let frame = target.frame
                if frame.width > 0, frame.height > 0 {
                    if frame.midY >= visibleTop && frame.midY <= visibleBottom {
                        return target
                    }
                    if frame.midY < visibleTop {
                        scrollDown()
                    } else {
                        scrollUp()
                    }
                    scrolls += 1
                    continue
                }
            }
            scrollUp()
            scrolls += 1
        }
        return target
    }

    private func isInViewport(_ target: XCUIElement) -> Bool {
        guard target.exists else { return false }
        let frame = target.frame
        guard frame.width > 0, frame.height > 0 else { return false }
        return frame.midY >= visibleTop && frame.midY <= visibleBottom
    }

    private func scrollUp() {
        drag(fromY: 0.70, toY: 0.28)
    }

    private func scrollDown() {
        drag(fromY: 0.30, toY: 0.72)
    }

    private func scrollToTop(steps: Int = 6) {
        for _ in 0..<steps {
            scrollDown()
        }
    }

    private func drag(fromY: CGFloat, toY: CGFloat) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: fromY))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: toY))
        start.press(forDuration: 0.05, thenDragTo: end)
        settle()
    }

    // MARK: - 分段 Picker

    private func selectSegment(picker: String, option: String, label: String, anchor: String,
                               file: StaticString = #filePath, line: UInt = #line) {
        ensureSegmentVisible(picker: picker, option: option, label: label, anchor: anchor)
        guard let target = visibleSegmentTarget(picker: picker, option: option,
                                                label: label, anchor: anchor) else {
            XCTFail("找不到分段选项「\(label)」（\(option)）", file: file, line: line)
            return
        }
        target.tap()
        settle()
    }

    private func ensureSegmentVisible(picker: String, option: String, label: String, anchor: String) {
        let section = reveal(anchor)
        XCTAssertTrue(section.exists, "找不到设置分组：\(anchor)")
        if visibleSegmentTarget(picker: picker, option: option, label: label, anchor: anchor) != nil {
            return
        }
        scrollUp()
        if visibleSegmentTarget(picker: picker, option: option, label: label, anchor: anchor) != nil {
            return
        }
        scrollDown()
    }

    private func assertSegmentPresent(picker: String, option: String, label: String, anchor: String,
                                      file: StaticString = #filePath, line: UInt = #line) {
        ensureSegmentVisible(picker: picker, option: option, label: label, anchor: anchor)
        let control = app.segmentedControls[picker]
        let byOption = element(option)
        let anchored = anchoredButton(label: label, anchor: anchor)
        XCTAssertTrue(control.exists || byOption.exists || (anchored?.exists ?? false),
                      "找不到分段控件：\(picker)（\(label)）", file: file, line: line)
    }

    private func visibleSegmentTarget(picker: String, option: String, label: String,
                                      anchor: String) -> XCUIElement? {
        segmentCandidates(picker: picker, option: option, label: label, anchor: anchor)
            .first(where: { isInViewport($0) })
    }

    private func segmentCandidates(picker: String, option: String, label: String,
                                   anchor: String) -> [XCUIElement] {
        let predicate = NSPredicate(format: "label == %@", label)
        let control = app.segmentedControls[picker]
        var candidates: [XCUIElement] = []
        if control.exists {
            candidates.append(control.buttons[label].firstMatch)
            candidates.append(control.descendants(matching: .any).matching(predicate).firstMatch)
        }
        candidates.append(element(option))
        if let byAnchor = anchoredButton(label: label, anchor: anchor) {
            candidates.append(byAnchor)
        }
        candidates.append(app.buttons.matching(predicate).firstMatch)
        return candidates
    }

    private func anchoredButton(label: String, anchor: String) -> XCUIElement? {
        let anchorElement = element(anchor)
        guard anchorElement.exists, anchorElement.frame.height > 0 else { return nil }
        let predicate = NSPredicate(format: "label == %@", label)
        let matches = app.buttons.matching(predicate).allElementsBoundByIndex
            .filter { $0.exists }
            .sorted { $0.frame.minY < $1.frame.minY }
        let anchorY = anchorElement.frame.minY
        return matches.first { $0.frame.minY >= anchorY - 4 }
    }

    private func segmentSelected(picker: String, option: String, label: String, anchor: String) -> Bool {
        let control = app.segmentedControls[picker]
        if control.exists {
            if let value = control.value as? String, value == label { return true }
            let segment = control.buttons[label].firstMatch
            if segment.exists, isSelectedSegment(segment, label: label) { return true }
        }
        let byOption = element(option)
        if byOption.exists, isSelectedSegment(byOption, label: label) { return true }
        if let byAnchor = anchoredButton(label: label, anchor: anchor), byAnchor.exists,
           isSelectedSegment(byAnchor, label: label) {
            return true
        }
        return false
    }

    private func isSelectedSegment(_ target: XCUIElement, label: String) -> Bool {
        if target.isSelected { return true }
        if let value = target.value as? String {
            return value == "1" || value == label || value.lowercased() == "selected"
        }
        return false
    }

    // MARK: - 开关 / 步进

    private func switchElement(_ identifier: String) -> XCUIElement {
        let sw = app.switches[identifier].firstMatch
        return sw.exists ? sw : element(identifier)
    }

    private func switchState(_ identifier: String) -> Bool? {
        let sw = switchElement(identifier)
        guard sw.exists else { return nil }
        if let raw = sw.value as? String {
            if raw == "1" { return true }
            if raw == "0" { return false }
        }
        if let number = sw.value as? NSNumber { return number.boolValue }
        return nil
    }

    private func setSwitch(_ identifier: String, on: Bool,
                           file: StaticString = #filePath, line: UInt = #line) {
        let sw = reveal(identifier)
        XCTAssertTrue(sw.exists, "找不到开关：\(identifier)", file: file, line: line)
        for _ in 0..<4 {
            if switchState(identifier) == on { return }
            switchElement(identifier)
                .coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
                .tap()
            settle(0.5)
        }
        XCTAssertEqual(switchState(identifier), on,
                       "开关 \(identifier) 没切到 \(on ? "开" : "关")", file: file, line: line)
    }

    private func stepLimitOnce(stepper stepperID: String, value valueID: String) {
        let stepper = reveal(stepperID)
        XCTAssertTrue(stepper.exists, "找不到步进控件：\(stepperID)")
        let valueLabel = element(valueID)
        XCTAssertTrue(valueLabel.exists, "找不到步进当前值：\(valueID)")
        let buttonCount = stepper.buttons.count
        guard buttonCount >= 2 else { return }
        let before = valueLabel.label
        stepper.buttons.element(boundBy: buttonCount - 1).tap()
        XCTAssertTrue(waitUntil(timeout: 3) { valueLabel.label != before },
                      "点步进 + 后当前值没变（点前 \(before)，点后 \(valueLabel.label)）")
        stepper.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(waitUntil(timeout: 3) { valueLabel.label == before },
                      "点步进 - 后当前值没回到 \(before)（当前 \(valueLabel.label)）")
    }

    private func collectSwitches(into set: inout Set<String>) {
        for sw in app.switches.allElementsBoundByIndex {
            let identifier = sw.identifier
            if !identifier.isEmpty { set.insert(identifier) }
        }
    }

    // MARK: - 心动滑杆 / 恢复按钮（M7-S2）

    private func restoreButtonEnabled() -> Bool {
        let button = app.buttons.matching(identifier: "settings.heartbeat.restore").firstMatch
        if button.exists { return button.isEnabled }
        return element("settings.heartbeat.restore").isEnabled
    }

    /// 把滑杆移到归一化位置（0=最左，1=最右）：AX 为 slider 时先 `adjust`，再补一次轨迹拖动兜底
    /// （SwiftUI Slider 两种事件路径都覆盖；拖动起点在中部，UIKit 滑杆会把拇指跳到触点再跟随）。
    private func moveSlider(_ identifier: String, toNormalized fraction: CGFloat) {
        let target = reveal(identifier)
        XCTAssertTrue(target.exists, "找不到滑杆：\(identifier)")
        let slider = app.sliders.matching(identifier: identifier).firstMatch
        if slider.exists {
            slider.adjust(toNormalizedSliderPosition: fraction)
            settle(0.3)
        }
        let start = target.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = target.coordinate(withNormalizedOffset: CGVector(dx: fraction, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: end)
        settle(0.5)
    }

    // MARK: - 文案检查

    private func hasText(containing text: String) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        return app.descendants(matching: .any).matching(predicate).count > 0
    }

    /// 打开「下载完成通知」不应弹系统通知权限窗（demo 注入恒授权权限；真实路径只在用户打开开关时请求）。
    private func assertNoSystemPermissionAlert(file: StaticString = #filePath, line: UInt = #line) {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCTAssertFalse(springboard.alerts.firstMatch.waitForExistence(timeout: 1.2),
                       "打开下载完成通知开关时弹出了系统权限窗", file: file, line: line)
        XCTAssertFalse(app.alerts.firstMatch.exists,
                       "打开下载完成通知开关时弹出了应用内告警窗", file: file, line: line)
    }

    private func assertNoRetiredEntries(file: StaticString = #filePath, line: UInt = #line) {
        let predicate = NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@ OR label CONTAINS %@ OR label CONTAINS %@ OR label CONTAINS %@ OR label CONTAINS %@ OR label CONTAINS %@ OR label CONTAINS %@ OR label CONTAINS %@",
                                    argumentArray: retiredPhrases)
        let hits = app.descendants(matching: .any).matching(predicate)
        XCTAssertEqual(hits.count, 0,
                       "设置页出现了已下线项：\(hits.allElementsBoundByIndex.map(\.label))",
                       file: file, line: line)
    }

    // MARK: - 通用

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func elements(_ identifier: String) -> [XCUIElement] {
        app.descendants(matching: .any).matching(identifier: identifier)
            .allElementsBoundByIndex.filter { $0.exists }
    }

    private func element(identifier: String, containing text: String) -> XCUIElement {
        let predicate = NSPredicate(format: "identifier == %@ AND label CONTAINS %@", identifier, text)
        return app.descendants(matching: .any).matching(predicate).firstMatch
    }

    private func settle(_ seconds: TimeInterval = 0.4) {
        _ = RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    /// U70：清空类危险动作现在是系统 `.alert`（标题写清对象；确认键 role .destructive 自动红字）。
    private func answerClearAlert(containing keyword: String, confirm: Bool,
                                  file: StaticString = #filePath, line: UInt = #line) {
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 6),
                      "清空 \(keyword) 没有系统确认弹窗", file: file, line: line)
        XCTAssertTrue(alert.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "清空")).firstMatch.exists,
            "系统确认标题不是清空类文案", file: file, line: line)
        XCTAssertTrue(alert.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", keyword)).firstMatch.exists,
            "系统确认标题没写清对象（缺「\(keyword)」）", file: file, line: line)
        let label = confirm ? "确认清空" : "取消"
        let button = alert.buttons[label].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 4),
                      "系统确认缺少「\(label)」按钮", file: file, line: line)
        button.tap()
        XCTAssertTrue(waitUntil(timeout: 6) { !self.app.alerts.firstMatch.exists },
                      "确认弹窗没消失", file: file, line: line)
    }

    private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.2))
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
