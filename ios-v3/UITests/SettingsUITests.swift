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
        ("settings.section.playlist", "歌单"),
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

    func testSettingsShowsElevenGroupsAndNoRetiredEntries() {
        openSettings()
        XCTAssertTrue(element("screen.settings").waitForExistence(timeout: 10), "设置页没打开")

        var seenSwitches = Set<String>()
        var sawPlaylistEntry = false
        var sawHeartbeatSlider = false

        for group in groups {
            let header = reveal(group.id)
            XCTAssertTrue(header.exists, "设置页缺少分组：\(group.title)（\(group.id)）")
            XCTAssertTrue(header.label.contains(group.title),
                          "分组标题不对：期望含「\(group.title)」，实际「\(header.label)」")
            switch group.id {
            case "settings.section.appearance":
                assertSegmentPresent(picker: "settings.appearance",
                                     option: "settings.appearance.system",
                                     label: "跟随系统",
                                     anchor: "settings.section.appearance")
            case "settings.section.play":
                XCTAssertTrue(reveal("settings.carAutoPlay").exists, "播放组没有车载自动播放开关")
                collectSwitches(into: &seenSwitches)
                XCTAssertTrue(reveal("settings.diagnostics").exists, "播放组没有播放诊断入口")
                XCTAssertTrue(reveal("settings.carAutoPlay.note").exists, "播放组缺少车载自动播放说明")
                XCTAssertTrue(reveal("settings.play.note").exists, "播放组缺少在线音质固定口径说明")
            case "settings.section.storage":
                XCTAssertTrue(reveal("settings.icloudBackup").exists, "存储组没有 iCloud 备份开关")
                collectSwitches(into: &seenSwitches)
                XCTAssertTrue(reveal("settings.backupReadback").exists, "存储组没有读回状态行")
                XCTAssertTrue(reveal("settings.exportFavorites").exists, "存储组没有导出收藏数据按钮")
            case "settings.section.playlist":
                // M8-6 IMP：设置 → 歌单 → 导入歌单（唯一导入入口；占位说明行已收掉）。
                let entry = reveal("settings.playlist.import")
                XCTAssertTrue(entry.exists, "歌单组没有导入歌单入口 settings.playlist.import")
                XCTAssertTrue(entry.label.contains("导入歌单"), "歌单入口标题不对：\(entry.label)")
                XCTAssertTrue(entry.label.contains("QQ / 网易 / 酷我 / 酷狗"),
                              "未导入时歌单入口副标题应列出支持平台，实际：\(entry.label)")
                XCTAssertFalse(element("settings.playlistNote").exists,
                               "歌单组不应再保留占位说明 settings.playlistNote")
                XCTAssertFalse(hasText(containing: "上线后可用"),
                               "歌单组不应再显示占位文案「上线后可用」")
                sawPlaylistEntry = true
            case "settings.section.heartbeat":
                let familiarity = reveal("settings.heartbeat.familiarity")
                XCTAssertTrue(familiarity.exists, "心动模式组没有熟悉度文案")
                XCTAssertTrue(familiarity.label == "全是新歌" || familiarity.label.contains("首里 1 首旧"),
                              "熟悉度文案不对：\(familiarity.label)")
                let slider = reveal("settings.heartbeat.slider")
                XCTAssertTrue(slider.exists, "心动模式组没有熟悉度滑杆")
                // M7-S2 T10：心动组新增「不感兴趣 N 首」+ 一键恢复（默认 0 首 / disabled）；不再断言「不出现不感兴趣」。
                let disliked = reveal("settings.heartbeat.dislikedCount")
                XCTAssertTrue(disliked.exists, "心动模式组缺少不感兴趣计数 settings.heartbeat.dislikedCount")
                XCTAssertEqual(disliked.label, "0 首",
                               "心动模式不感兴趣计数默认应为「0 首」，实际：\(disliked.label)")
                let restore = reveal("settings.heartbeat.restore")
                XCTAssertTrue(restore.exists, "心动模式组缺少恢复按钮 settings.heartbeat.restore")
                XCTAssertFalse(restoreButtonEnabled(),
                               "不感兴趣为 0 首时「恢复被减少推荐的歌」应 disabled")
                XCTAssertTrue(hasText(containing: "恢复被减少推荐的歌"),
                              "心动模式组缺少可见文案「恢复被减少推荐的歌」")
                let note = reveal("settings.heartbeat.note")
                XCTAssertTrue(note.exists, "心动模式组缺少说明")
                XCTAssertTrue(note.label.contains("也会参考你导入的歌单"),
                              "心动模式说明应包含五通道口径，实际：\(note.label)")
                sawHeartbeatSlider = true
            case "settings.section.lyrics":
                assertSegmentPresent(picker: "settings.lyricFont",
                                     option: "settings.lyricFont.system",
                                     label: "跟随系统",
                                     anchor: "settings.section.lyrics")
                XCTAssertTrue(reveal("settings.lyrics.limit").exists, "歌词组没有缓存上限 Stepper")
                XCTAssertTrue(reveal("settings.lyrics.count").exists, "歌词组没有已缓存首数")
                XCTAssertTrue(reveal("settings.lyrics.clear").exists, "歌词组没有清空按钮")
            case "settings.section.playbackCache":
                XCTAssertTrue(reveal("settings.playbackCache.limit").exists, "播放缓存组没有上限 Stepper")
                XCTAssertTrue(reveal("settings.playbackCache.usage").exists, "播放缓存组没有已缓存首数/体积")
                XCTAssertTrue(reveal("settings.playbackCache.clear").exists, "播放缓存组没有清空按钮")
            case "settings.section.recognize":
                assertSegmentPresent(picker: "settings.recognize",
                                     option: "settings.recognize.12",
                                     label: "12 秒",
                                     anchor: "settings.section.recognize")
            case "settings.section.downloads":
                XCTAssertTrue(reveal("settings.wifiOnlyDownload").exists, "下载组没有仅 Wi-Fi 下载开关")
                XCTAssertTrue(reveal("settings.backgroundDownload").exists, "下载组没有后台下载开关")
                let notifications = reveal("settings.downloadNotifications")
                XCTAssertTrue(notifications.exists, "下载组没有下载完成通知开关")
                let notificationNote = reveal("settings.downloadNotifications.note")
                XCTAssertTrue(notificationNote.exists, "下载组缺少下载完成通知说明")
                XCTAssertTrue(notificationNote.label.contains("系统通知")
                              || notificationNote.label.contains("系统设置"),
                              "下载完成通知说明文案不对：\(notificationNote.label)")
                collectSwitches(into: &seenSwitches)
                let count = reveal("settings.downloadedCount")
                XCTAssertTrue(count.exists, "下载组没有已下载数")
                XCTAssertTrue(count.label.contains("已下载") && count.label.contains("首"),
                              "已下载数文案不对：\(count.label)")
                let location = reveal("settings.saveLocation")
                XCTAssertTrue(location.exists, "下载组没有保存位置入口")
                XCTAssertTrue(location.label.contains("保存位置"), "保存位置行文案不对：\(location.label)")
            case "settings.section.data":
                let search = reveal("settings.data.searchCount")
                XCTAssertTrue(search.exists, "数据组没有搜索历史条数")
                let recent = reveal("settings.data.recentCount")
                XCTAssertTrue(recent.exists, "数据组没有最近播放条数")
                let recognize = reveal("settings.data.recognizeCount")
                XCTAssertTrue(recognize.exists, "数据组没有识曲历史条数")
                XCTAssertTrue(search.label.hasSuffix("条"), "搜索历史条数格式不对：\(search.label)")
                XCTAssertTrue(recent.label.hasSuffix("首"), "最近播放条数格式不对：\(recent.label)")
                XCTAssertTrue(recognize.label.hasSuffix("首"), "识曲历史条数格式不对：\(recognize.label)")
                for clearID in ["settings.data.clearSearch", "settings.data.clearRecent",
                                "settings.data.clearRecognize"] {
                    XCTAssertTrue(reveal(clearID).exists, "数据组缺少清空按钮：\(clearID)")
                }
                let note = reveal("settings.data.note")
                XCTAssertTrue(note.exists && note.label.contains("不可恢复"),
                              "数据组缺少「清空后不可恢复」说明：\(note.label)")
            case "settings.section.about":
                XCTAssertTrue(reveal("settings.about").exists, "关于组没有入口")
            default:
                break
            }
            assertNoRetiredEntries()
            collectSwitches(into: &seenSwitches)
        }
        collectSwitches(into: &seenSwitches)

        XCTAssertTrue(sawPlaylistEntry, "没检查到歌单导入入口")
        XCTAssertTrue(sawHeartbeatSlider, "没检查到心动模式滑杆")
        XCTAssertEqual(seenSwitches, Set(switchIdentifiers),
                       "设置页开关集合不对（只应有车载/iCloud/仅 Wi-Fi/后台下载/下载完成通知）：\(seenSwitches.sorted())")
        attachScreen("设置页-底部")
    }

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
                      && usage.label.contains("MB"),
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
            self.element("settings.playbackCache.usage").label == "已缓存 0 首 · 0.0 MB"
        }, "清空后播放缓存没归零：\(element("settings.playbackCache.usage").label)")
    }

    // MARK: - 5. 数据清理：二次确认 + 三行归零

    func testDataClearActionsZeroCounts() {
        openSettings()
        let search = reveal("settings.data.searchCount")
        XCTAssertTrue(search.exists, "数据组没有搜索历史条数")
        let recent = reveal("settings.data.recentCount")
        XCTAssertTrue(recent.exists, "数据组没有最近播放条数")
        let recognize = reveal("settings.data.recognizeCount")
        XCTAssertTrue(recognize.exists, "数据组没有识曲历史条数")
        XCTAssertTrue(search.label.hasSuffix("条"), "搜索历史条数格式不对：\(search.label)")
        XCTAssertTrue(recent.label.hasSuffix("首"), "最近播放条数格式不对：\(recent.label)")
        XCTAssertTrue(recognize.label.hasSuffix("首"), "识曲历史条数格式不对：\(recognize.label)")
        let recentBefore = recent.label

        _ = reveal("settings.data.clearRecent")
        element("settings.data.clearRecent").tap()
        answerClearAlert(containing: "最近播放", confirm: false)
        XCTAssertEqual(element("settings.data.recentCount").label, recentBefore, "取消清空后最近播放条数变了")

        _ = reveal("settings.data.clearRecent")
        element("settings.data.clearRecent").tap()
        answerClearAlert(containing: "最近播放", confirm: true)
        XCTAssertTrue(waitUntil(timeout: 10) { self.element("settings.data.recentCount").label == "0 首" },
                      "清空后最近播放没归零：\(element("settings.data.recentCount").label)")

        _ = reveal("settings.data.clearSearch")
        element("settings.data.clearSearch").tap()
        answerClearAlert(containing: "搜索历史", confirm: true)
        XCTAssertTrue(waitUntil(timeout: 10) { self.element("settings.data.searchCount").label == "0 条" },
                      "清空后搜索历史没归零：\(element("settings.data.searchCount").label)")

        _ = reveal("settings.data.clearRecognize")
        element("settings.data.clearRecognize").tap()
        answerClearAlert(containing: "识曲历史", confirm: true)
        XCTAssertTrue(waitUntil(timeout: 10) { self.element("settings.data.recognizeCount").label == "0 首" },
                      "清空后识曲历史没归零：\(element("settings.data.recognizeCount").label)")

        let note = reveal("settings.data.note")
        XCTAssertTrue(note.exists && note.label.contains("不可恢复"),
                      "数据组缺少「清空后不可恢复」说明：\(note.label)")
        attachScreen("设置-数据已清空")
    }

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

    func testAboutShowsVersionCopyrightRetentionAndDiagnostics() {
        openSettings()
        let about = reveal("settings.about")
        XCTAssertTrue(about.exists, "设置页没有关于入口")
        about.tap()

        let screen = element("screen.about")
        XCTAssertTrue(screen.waitForExistence(timeout: 10), "关于页没打开")
        XCTAssertTrue(screen.label.contains("JZ 音乐"), "关于页没有应用名：\(screen.label)")

        let version = reveal("about.version")
        XCTAssertTrue(version.exists, "关于页没有版本号")
        // 版本/构建号来自 Version.xcconfig → Info.plist 单一源；用例只守格式「N.N.N (M)」，
        // 具体值由 CI ipa 出包闸（包内版本 == xcconfig）硬判，升版不用再改测试。
        XCTAssertTrue(waitUntil(timeout: 10) {
            version.label.range(of: #"\d+\.\d+\.\d+ \(\d+\)"#, options: .regularExpression) != nil
        }, "关于页版本号不是「N.N.N (M)」格式：\(version.label)")

        // M8-S1：关于页四项之一「数据在哪」（FR-MULTI-006）。文案来自 AboutCopy，用宽关键词避免脆。
        let sectionData = reveal("about.section.data")
        XCTAssertTrue(sectionData.exists, "关于页缺少「数据在哪」分组 about.section.data")
        XCTAssertTrue(sectionData.label.contains("数据"),
                      "「数据在哪」分组标题不对：\(sectionData.label)")
        let dataLocation = reveal("about.data.location")
        XCTAssertTrue(dataLocation.exists, "关于页缺少数据在哪说明 about.data.location")
        XCTAssertTrue(dataLocation.label.contains("本机"),
                      "「数据在哪」应说明数据只在本机：\(dataLocation.label)")
        XCTAssertTrue(dataLocation.label.contains("文件") || dataLocation.label.contains("下载")
                      || dataLocation.label.contains("目录"),
                      "「数据在哪」应说明文件位置：\(dataLocation.label)")

        // M8-S1：关于页四项之一「续签与更新」（FR-MULTI-006）。
        let sectionRenewal = reveal("about.section.renewal")
        XCTAssertTrue(sectionRenewal.exists, "关于页缺少「续签与更新」分组 about.section.renewal")
        XCTAssertTrue(sectionRenewal.label.contains("续签") || sectionRenewal.label.contains("更新"),
                      "「续签与更新」分组标题不对：\(sectionRenewal.label)")
        let renewalExpiry = reveal("about.renewal.expiry")
        XCTAssertTrue(renewalExpiry.exists, "关于页缺少续签到期说明 about.renewal.expiry")
        XCTAssertTrue(renewalExpiry.label.contains("到期") || renewalExpiry.label.contains("7 天"),
                      "续签到期说明应含「到期」或「7 天」：\(renewalExpiry.label)")
        let renewalUpdate = reveal("about.renewal.update")
        XCTAssertTrue(renewalUpdate.exists, "关于页缺少更新方式说明 about.renewal.update")
        XCTAssertTrue(renewalUpdate.label.contains("覆盖安装"),
                      "续签更新方式应说明「覆盖安装」：\(renewalUpdate.label)")

        // 既有断言保留：数据保留规则三句（FR-MULTI-002）。
        let sectionRetention = reveal("about.section.retention")
        XCTAssertTrue(sectionRetention.exists, "关于页缺少数据保留规则分组 about.section.retention")
        let install = reveal("about.retention.install")
        XCTAssertTrue(install.exists && install.label.contains("覆盖安装"), "数据保留规则缺少覆盖安装一句")
        let uninstall = reveal("about.retention.uninstall")
        XCTAssertTrue(uninstall.exists && uninstall.label.contains("换新机"),
                      "数据保留规则缺少卸载/换签名/换新机一句：\(uninstall.label)")
        let local = reveal("about.retention.local")
        XCTAssertTrue(local.exists && local.label.contains("数据只在本机"),
                      "数据保留规则缺少只在本机一句：\(local.label)")

        // 既有断言保留：诊断条数；M8-S1 新增「诊断与反馈」区与导出诊断 CTA（K9/K10）。
        let sectionFeedback = reveal("about.section.feedback")
        XCTAssertTrue(sectionFeedback.exists, "关于页缺少「诊断与反馈」分组 about.section.feedback")
        XCTAssertTrue(sectionFeedback.label.contains("反馈") || sectionFeedback.label.contains("诊断"),
                      "「诊断与反馈」分组标题不对：\(sectionFeedback.label)")
        let sectionDiagnostics = reveal("about.section.diagnostics")
        XCTAssertTrue(sectionDiagnostics.exists, "关于页缺少诊断小标题 about.section.diagnostics")
        XCTAssertTrue(sectionDiagnostics.label.contains("诊断"),
                      "诊断小标题不对：\(sectionDiagnostics.label)")
        let diagnostics = reveal("about.diagnostics")
        XCTAssertTrue(diagnostics.exists, "关于页没有诊断条数")
        XCTAssertTrue(diagnostics.label.contains("诊断记录") && diagnostics.label.contains("条"),
                      "诊断条数文案不对：\(diagnostics.label)")
        XCTAssertTrue(hasText(containing: "播放诊断"),
                      "关于页缺少「在「播放 → 播放诊断」里查看和复制最近记录」提示")

        let feedback = reveal("about.feedback")
        XCTAssertTrue(feedback.exists, "关于页缺少怎么反馈说明 about.feedback")
        XCTAssertTrue(feedback.label.contains("导出诊断") || feedback.label.contains("发"),
                      "怎么反馈说明应引导「导出诊断」/发给发包的人：\(feedback.label)")

        let exportHint = reveal("about.exportHint")
        XCTAssertTrue(exportHint.exists, "关于页缺少导出说明 about.exportHint")
        let exportButton = reveal("about.exportDiagnostics")
        XCTAssertTrue(exportButton.exists, "关于页没有导出诊断按钮 about.exportDiagnostics")
        XCTAssertTrue(app.buttons["about.exportDiagnostics"].firstMatch.exists,
                      "about.exportDiagnostics 应挂在按钮上（而非普通文字）")
        XCTAssertTrue(exportButton.label.contains("导出诊断"),
                      "导出按钮标题应含「导出诊断」：\(exportButton.label)")
        XCTAssertTrue(exportButton.isEnabled, "导出诊断按钮应可点")
        exportButton.tap()

        // 真实 DiagnosticsExporter 在 JZ_DEMO 下照常工作（写 Documents/诊断）；断言成功文案。
        let result = element("about.exportDiagnostics.result")
        XCTAssertTrue(waitUntil(timeout: 10) { result.exists && !result.label.isEmpty },
                      "点导出诊断后没有出现结果提示 about.exportDiagnostics.result")
        let shownResult = reveal("about.exportDiagnostics.result")
        XCTAssertTrue(shownResult.exists, "导出诊断结果提示不可见")
        XCTAssertTrue(shownResult.label.contains("已导出") || shownResult.label.contains("诊断"),
                      "导出诊断成功文案应含「已导出」/「诊断」：\(shownResult.label)")
        XCTAssertFalse(shownResult.label.contains("没成功"),
                       "导出诊断应成功，不应出现「没成功」：\(shownResult.label)")
        attachScreen("关于-导出诊断")

        // 既有断言保留：版权声明 + 返回设置页。
        let copyright = reveal("about.copyright")
        XCTAssertTrue(copyright.exists, "关于页没有版权声明")
        XCTAssertTrue(copyright.label.contains("第三方公开接口")
                      && copyright.label.contains("版权归各平台所有"),
                      "版权声明文案不对：\(copyright.label)")
        attachScreen("关于页")

        goBack()
        XCTAssertTrue(waitUntil(timeout: 10) { !self.element("screen.about").exists }, "返回后关于页还在")
        XCTAssertTrue(element("settings.about").waitForExistence(timeout: 10), "返回后没回到设置页")
    }

    // MARK: - 8. 播放诊断页

    func testPlaybackDiagnosticsPageShowsCountLastLaunchAndCopy() {
        openSettings()
        let entry = reveal("settings.diagnostics")
        XCTAssertTrue(entry.exists, "播放组没有播放诊断入口")
        entry.tap()

        let screen = element("screen.playbackDiagnostics")
        XCTAssertTrue(screen.waitForExistence(timeout: 10), "播放诊断页没打开")
        XCTAssertTrue(screen.label.contains("记录最近 200 条"), "播放诊断说明不对：\(screen.label)")
        settle(1.0)

        let count = element("diagnostics.count")
        XCTAssertTrue(count.waitForExistence(timeout: 10), "播放诊断页没有记录条数")
        XCTAssertTrue(count.label.contains("记录条数") && count.label.contains("条"),
                      "记录条数文案不对：\(count.label)")
        let lastLaunch = element("diagnostics.lastLaunch")
        XCTAssertTrue(lastLaunch.waitForExistence(timeout: 5), "播放诊断页没有上次启动")
        XCTAssertTrue(lastLaunch.label.contains("上次启动"), "上次启动文案不对：\(lastLaunch.label)")

        let copy = element("diagnostics.copy")
        XCTAssertTrue(copy.waitForExistence(timeout: 5), "播放诊断页没有复制全部按钮")
        if copy.isEnabled {
            copy.tap()
            XCTAssertTrue(waitUntil(timeout: 5) {
                self.element("diagnostics.copy").label.contains("已复制")
            }, "点了复制全部后没有显示已复制：\(element("diagnostics.copy").label)")
            _ = reveal("diagnostics.section.entries")
            let entries = app.descendants(matching: .any).matching(identifier: "diagnostics.entry")
            XCTAssertGreaterThan(entries.count, 0, "有记录可复制但没有 diagnostics.entry 行")
        } else {
            let empty = element("diagnostics.empty")
            XCTAssertTrue(empty.waitForExistence(timeout: 5), "复制按钮禁用时没有空态文案")
            XCTAssertTrue(empty.label.contains("还没有记录"), "空态文案不对：\(empty.label)")
        }
        attachScreen("播放诊断页")

        goBack()
        XCTAssertTrue(waitUntil(timeout: 10) { !self.element("screen.playbackDiagnostics").exists },
                      "返回后播放诊断页还在")
        XCTAssertTrue(element("settings.diagnostics").waitForExistence(timeout: 10), "返回后没回到设置页")
    }

    // MARK: - 9. 保存位置复用下载页同一弹层

    func testSaveLocationOpensSharedSheetAndCloses() {
        openSettings()
        let count = reveal("settings.downloadedCount")
        XCTAssertTrue(count.exists, "下载组没有已下载数")
        XCTAssertTrue(count.label.contains("已下载") && count.label.contains("首"),
                      "已下载数文案不对：\(count.label)")
        let location = reveal("settings.saveLocation")
        XCTAssertTrue(location.exists, "下载组没有保存位置入口")
        XCTAssertTrue(location.label.contains("保存位置"), "保存位置行文案不对：\(location.label)")
        XCTAssertGreaterThan(location.label.count, "保存位置".count, "保存位置行没有显示当前目录名")

        location.tap()
        XCTAssertTrue(element("downloads.saveLocation.close").waitForExistence(timeout: 10),
                      "保存位置弹层没打开")
        XCTAssertTrue(element("downloads.saveLocation.pick").exists, "保存位置弹层缺少新建文件夹按钮")
        XCTAssertTrue(element("downloads.saveLocation.default").exists, "保存位置弹层缺少恢复默认按钮")
        attachScreen("设置-保存位置弹层")
        element("downloads.saveLocation.close").tap()
        XCTAssertTrue(waitUntil(timeout: 10) { !self.element("downloads.saveLocation.close").exists },
                      "关闭后保存位置弹层还在")
        XCTAssertTrue(element("settings.saveLocation").waitForExistence(timeout: 5), "关闭弹层后没回到设置页")
    }

    // MARK: - 10. 车载/下载开关 + 识曲聆听时长重启保留并恢复默认

    func testDownloadAndRecognizeSettingsPersistAcrossRelaunch() {
        openSettings()
        XCTAssertTrue(reveal("settings.carAutoPlay").exists, "播放组没有车载自动播放开关")
        setSwitch("settings.carAutoPlay", on: false)
        XCTAssertEqual(switchState("settings.carAutoPlay"), false, "车载自动播放没关掉")

        selectSegment(picker: "settings.recognize",
                      option: "settings.recognize.20",
                      label: "20 秒",
                      anchor: "settings.section.recognize")
        XCTAssertTrue(waitUntil(timeout: 5) {
            self.segmentSelected(picker: "settings.recognize",
                                 option: "settings.recognize.20",
                                 label: "20 秒",
                                 anchor: "settings.section.recognize")
        }, "选「20 秒」后没有选中")

        _ = reveal("settings.wifiOnlyDownload")
        setSwitch("settings.wifiOnlyDownload", on: false)
        _ = reveal("settings.backgroundDownload")
        setSwitch("settings.backgroundDownload", on: false)
        XCTAssertEqual(switchState("settings.wifiOnlyDownload"), false, "仅 Wi-Fi 下载没关掉")
        XCTAssertEqual(switchState("settings.backgroundDownload"), false, "后台下载没关掉")

        // 下载完成通知：默认关；打开只写设置（demo 权限恒授权，不弹系统权限窗）。
        _ = reveal("settings.downloadNotifications")
        XCTAssertEqual(switchState("settings.downloadNotifications"), false, "下载完成通知默认应为关")
        setSwitch("settings.downloadNotifications", on: true)
        XCTAssertEqual(switchState("settings.downloadNotifications"), true, "下载完成通知没打开")
        assertNoSystemPermissionAlert()

        relaunch()
        openSettings()
        XCTAssertTrue(reveal("settings.carAutoPlay").exists, "重启后找不到车载自动播放开关")
        XCTAssertEqual(switchState("settings.carAutoPlay"), false, "重启后车载自动播放没有保留关闭")
        ensureSegmentVisible(picker: "settings.recognize",
                             option: "settings.recognize.20",
                             label: "20 秒",
                             anchor: "settings.section.recognize")
        XCTAssertTrue(waitUntil(timeout: 8) {
            self.segmentSelected(picker: "settings.recognize",
                                 option: "settings.recognize.20",
                                 label: "20 秒",
                                 anchor: "settings.section.recognize")
        }, "重启后识曲聆听时长没有保留 20 秒")
        _ = reveal("settings.wifiOnlyDownload")
        XCTAssertEqual(switchState("settings.wifiOnlyDownload"), false, "重启后仅 Wi-Fi 下载没有保留关闭")
        _ = reveal("settings.backgroundDownload")
        XCTAssertEqual(switchState("settings.backgroundDownload"), false, "重启后后台下载没有保留关闭")
        _ = reveal("settings.downloadNotifications")
        XCTAssertEqual(switchState("settings.downloadNotifications"), true,
                       "重启后下载完成通知没有保留打开（demo 权限已授权）")
        assertNoSystemPermissionAlert()

        setSwitch("settings.wifiOnlyDownload", on: true)
        setSwitch("settings.backgroundDownload", on: true)
        setSwitch("settings.downloadNotifications", on: false)
        XCTAssertEqual(switchState("settings.downloadNotifications"), false,
                       "用例收尾应把下载完成通知恢复关闭")
        scrollToTop()
        setSwitch("settings.carAutoPlay", on: true)
        selectSegment(picker: "settings.recognize",
                      option: "settings.recognize.12",
                      label: "12 秒",
                      anchor: "settings.section.recognize")
        XCTAssertTrue(waitUntil(timeout: 5) {
            self.segmentSelected(picker: "settings.recognize",
                                 option: "settings.recognize.12",
                                 label: "12 秒",
                                 anchor: "settings.section.recognize")
        }, "恢复 12 秒后没有选中")
    }

    // MARK: - 11. 心动：熟悉度滑杆两端 + 不感兴趣计数/恢复入口（M7-S2 T10；S2-2/S2-5）

    func testHeartbeatFamiliaritySliderAndDislikeCount() {
        openSettings()
        let familiarity = reveal("settings.heartbeat.familiarity")
        XCTAssertTrue(familiarity.exists, "心动模式组没有熟悉度文案")
        XCTAssertTrue(familiarity.label == "全是新歌" || familiarity.label.contains("首里 1 首旧"),
                      "熟悉度初始文案不对：\(familiarity.label)")

        let slider = reveal("settings.heartbeat.slider")
        XCTAssertTrue(slider.exists, "心动模式组没有熟悉度滑杆")

        // 最左：全是新歌（0 旧）
        moveSlider("settings.heartbeat.slider", toNormalized: 0.0)
        XCTAssertTrue(waitUntil(timeout: 5) {
            self.element("settings.heartbeat.familiarity").label == "全是新歌"
        }, "滑杆拖到最左后熟悉度应为「全是新歌」，实际：\(element("settings.heartbeat.familiarity").label)")
        attachScreen("设置-心动-全是新歌")

        // 最右：约 2 首里 1 首旧（0.6）
        moveSlider("settings.heartbeat.slider", toNormalized: 1.0)
        XCTAssertTrue(waitUntil(timeout: 5) {
            self.element("settings.heartbeat.familiarity").label.contains("2 首里 1 首旧")
        }, "滑杆拖到最右后熟悉度应为「约 2 首里 1 首旧」，实际：\(element("settings.heartbeat.familiarity").label)")
        attachScreen("设置-心动-约2首里1首旧")

        // 还原到默认档（1/3 附近；滑杆值为 0.3~0.4 时均折算为「约 3 首里 1 首旧」）
        moveSlider("settings.heartbeat.slider", toNormalized: 0.55)
        XCTAssertTrue(waitUntil(timeout: 5) {
            self.element("settings.heartbeat.familiarity").label.contains("3 首里 1 首旧")
        }, "滑杆拖回默认档后熟悉度应为「约 3 首里 1 首旧」，实际：\(element("settings.heartbeat.familiarity").label)")

        // 不感兴趣计数默认 0 首 + 恢复按钮 disabled（setUp 已复位演示状态）
        let disliked = reveal("settings.heartbeat.dislikedCount")
        XCTAssertTrue(disliked.exists, "缺少不感兴趣计数 settings.heartbeat.dislikedCount")
        XCTAssertEqual(disliked.label, "0 首", "默认不感兴趣计数应为「0 首」，实际：\(disliked.label)")
        XCTAssertTrue(hasText(containing: "不感兴趣"), "设置页缺少可见文案「不感兴趣」")
        XCTAssertTrue(hasText(containing: "恢复被减少推荐的歌"), "设置页缺少可见文案「恢复被减少推荐的歌」")
        XCTAssertFalse(restoreButtonEnabled(), "0 首时恢复按钮应 disabled")
        attachScreen("设置-心动-计数与恢复")
    }

    // MARK: - 12. 歌单导入入口 + 导入页（M8-6 IMP）

    /// 入口：有导入时副标题「已导入 N 个」；点进导入页；已导入列表/清空入口可见；返回后计数仍在。
    func testPlaylistImportEntryShowsCountAndOpensScreen() {
        relaunchWithPlaylistImport("1")
        openSettings()

        let entry = reveal("settings.playlist.import")
        XCTAssertTrue(entry.exists, "歌单组没有导入歌单入口 settings.playlist.import")
        XCTAssertTrue(waitUntil(timeout: 12) {
            self.element("settings.playlist.import").label.contains("已导入 1 个")
        }, "已导入 1 个时副标题应为「已导入 1 个」，实际：\(element("settings.playlist.import").label)")
        entry.tap()

        XCTAssertTrue(element("screen.playlistImport").waitForExistence(timeout: 10), "导入歌单页没打开")
        XCTAssertTrue(element("import.playlist.input").waitForExistence(timeout: 6), "导入页没有粘贴框")
        XCTAssertTrue(element("import.playlist.paste").exists, "导入页没有从剪贴板粘贴按钮")
        XCTAssertTrue(element("import.playlist.submit").exists, "导入页没有导入按钮")
        XCTAssertTrue(element("import.playlist.support").exists, "导入页没有支持范围说明")
        XCTAssertTrue(element("import.playlist.privacy").exists, "导入页没有公开歌单/不登录说明")
        XCTAssertTrue(element("import.playlist.listTitle").waitForExistence(timeout: 8), "导入页没有已导入区标题")
        XCTAssertTrue(waitUntil(timeout: 8) {
            self.element("import.playlist.listTitle").label.contains("已导入（1 个）")
        }, "已导入区标题不对：\(element("import.playlist.listTitle").label)")
        XCTAssertTrue(element(identifier: "import.playlist.row", containing: "Demo 我的歌单 001").exists,
                      "导入页已导入列表没有 Demo 我的歌单 001")
        XCTAssertTrue(element("import.playlist.row.delete").exists, "导入页已导入行没有删除按钮")
        XCTAssertTrue(element("import.playlist.clear").exists, "导入页没有清空已导入按钮")
        attachScreen("设置-导入歌单-已导入")
        goBack()

        XCTAssertTrue(element("settings.playlist.import").waitForExistence(timeout: 8), "返回后没回到设置页")
        XCTAssertTrue(waitUntil(timeout: 8) {
            self.element("settings.playlist.import").label.contains("已导入 1 个")
        }, "返回设置后歌单入口计数不对：\(element("settings.playlist.import").label)")
    }

    /// 空态 → 输入链接 → 导入成功（截断文案如实）→ 乱文失败不落盘 → 清空二次确认 → 空态 + 设置副标题回平台列表。
    func testPlaylistImportScreenImportsLinkShowsTruncationFailureAndClears() {
        relaunchWithPlaylistImport("empty")
        openSettings()

        let entry = reveal("settings.playlist.import")
        XCTAssertTrue(entry.exists, "歌单组没有导入歌单入口")
        XCTAssertTrue(waitUntil(timeout: 12) {
            self.element("settings.playlist.import").label.contains("QQ / 网易 / 酷我 / 酷狗")
        }, "未导入时副标题应为平台列表，实际：\(element("settings.playlist.import").label)")
        entry.tap()

        XCTAssertTrue(element("screen.playlistImport").waitForExistence(timeout: 10), "导入歌单页没打开")
        XCTAssertTrue(element("import.playlist.empty").waitForExistence(timeout: 8), "空列表应显示「还没有导入过歌单」")
        XCTAssertFalse(element("import.playlist.clear").exists, "空列表不应显示清空按钮")

        // 输入 QQ 截断样例（Demo 假服务：reportedTotal 1200 / 3 首 / truncated）→ 成功文案如实提示。
        let input = element("import.playlist.input")
        XCTAssertTrue(input.waitForExistence(timeout: 6), "导入页没有粘贴框")
        input.tap()
        settle(0.4)
        input.typeText("https://y.qq.com/n/ryqq/playlist/9002")
        settle(0.3)
        let submit = app.buttons["import.playlist.submit"]
        XCTAssertTrue(submit.waitForExistence(timeout: 4), "导入页没有导入按钮")
        XCTAssertTrue(submit.isEnabled, "输入链接后导入按钮应可点")
        submit.tap()

        let success = element("import.playlist.success")
        XCTAssertTrue(success.waitForExistence(timeout: 15), "导入后没有成功提示")
        XCTAssertTrue(success.label.contains("Demo 大歌单 003"), "成功文案没写歌单名：\(success.label)")
        XCTAssertTrue(success.label.contains("歌单共 1200 首"), "截断文案应写平台自报总数：\(success.label)")
        XCTAssertTrue(success.label.contains("只导入前 3 首"), "截断应如实提示只导入前 N 首：\(success.label)")
        XCTAssertTrue(element(identifier: "import.playlist.row", containing: "Demo 大歌单 003").waitForExistence(timeout: 10),
                      "已导入列表没有 Demo 大歌单 003")
        XCTAssertTrue(waitUntil(timeout: 6) {
            self.element("import.playlist.listTitle").label.contains("已导入（1 个）")
        }, "导入后列表标题应为「已导入（1 个）」，实际：\(element("import.playlist.listTitle").label)")
        attachScreen("设置-导入歌单-截断成功")

        // 失败：乱文 → 明确人话；整次失败不落盘（仍 1 个、旧快照不变）；成功提示清掉。
        input.tap()
        settle(0.3)
        input.typeText("随便一段文字")
        settle(0.3)
        submit.tap()
        let error = element("import.playlist.error")
        XCTAssertTrue(error.waitForExistence(timeout: 10), "导入乱文后没有失败提示")
        XCTAssertEqual(error.label, "没认出这是哪家的歌单链接（支持 QQ / 网易云 / 酷我 / 酷狗）",
                       "失败文案应来自 FailureCopy，实际：\(error.label)")
        XCTAssertTrue(waitUntil(timeout: 6) { !self.element("import.playlist.success").exists },
                      "失败后上一次成功提示应清掉")
        XCTAssertEqual(elements("import.playlist.row").count, 1, "失败不应落盘/新增歌单")
        XCTAssertTrue(element(identifier: "import.playlist.row", containing: "Demo 大歌单 003").exists,
                      "失败不应覆盖旧快照")
        attachScreen("设置-导入歌单-失败不落盘")

        // 清空二次确认（confirmationDialog：标题「清空 1 个已导入歌单？」→ 确认键「清空」）→ 空态。
        let clear = app.buttons["import.playlist.clear"]
        XCTAssertTrue(clear.waitForExistence(timeout: 6), "导入页没有清空已导入按钮")
        clear.tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == %@", "清空")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 8), "清空已导入歌单没有二次确认（找不到「清空」确认键）")
        confirm.tap()
        XCTAssertTrue(element("import.playlist.empty").waitForExistence(timeout: 10), "清空后没有回到空态")
        XCTAssertTrue(waitUntil(timeout: 8) {
            self.element("import.playlist.listTitle").label.contains("已导入（0 个）")
        }, "清空后列表标题应为「已导入（0 个）」，实际：\(element("import.playlist.listTitle").label)")
        XCTAssertFalse(element("import.playlist.clear").exists, "清空后不应再显示清空按钮")
        attachScreen("设置-导入歌单-已清空")

        // 返回设置：副标题回到平台列表。
        goBack()
        XCTAssertTrue(element("settings.playlist.import").waitForExistence(timeout: 8), "清空后返回没回到设置页")
        XCTAssertTrue(waitUntil(timeout: 8) {
            self.element("settings.playlist.import").label.contains("QQ / 网易 / 酷我 / 酷狗")
        }, "清空后设置入口副标题应回到平台列表，实际：\(element("settings.playlist.import").label)")
    }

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
