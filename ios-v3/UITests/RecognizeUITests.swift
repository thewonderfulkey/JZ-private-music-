import XCTest
import CoreGraphics

/// M7-S1 识曲 UI 判据（离线 demo：`JZ_DEMO=1` + `JZ_RECOGNIZE_SCENARIO=...`）。
///
/// 场景/夹具表见 `ios-v3/App/DemoRecognize.swift`；标识与文案见 `JZFeatures/Recognize/*`、
/// `work/m7-rec-contracts.md` §1.1 与 `docs/dev/v3-M7-plan.md` §2.3。
///
/// 约定：
/// - 每个用例独立 `launch()`；不碰真实麦克风/网络（demo 场景）；**P6：点结果卡/其它版本/历史行起播成功后
///   自动打开播放页**（旧版 `RecognizeView.play` 也 `showPlayer=true`，无例外）→ 先断言 `player.close` 出现再断言 `player.title`；
/// - 队列行数：`sheet.queue.row.N` 逐行确认、`row.expected` 不存在（防单曲队列/漏行）；
/// - 不依赖固定坐标：滚动用右侧边缘拖动，定位一律按 identifier / label；
/// - 只有 `testRecognizeStartsCountdownAndCancels` 改 `recognizeSeconds`（改 20 后恢复 12），
///   并在 `tearDown` 兜底恢复 12；其余用例不改设置。
/// - T107/T109 口径：一轮进行中切离 Tab / 打开播放页不停止；`noMatch` / failed 停在本轮终态，
///   **不自动续轮**，识曲页与小卡都只手动重试；`channelfail/noperm/quiet` 仍按原样失败停止。
/// - 截图附件名自带中文子串（`识曲-结果卡` / `识曲-其他版本` / `识曲-手动重试` / `识曲-无权限` / `识曲-历史`），
///   CI 按子串导出（`attachScreen`）。
final class RecognizeUITests: XCTestCase {
    private var app: XCUIApplication!
    private var needsSecondsRestore = false

    private static let idleTitle = "点一下麦克风，开始听"
    private static let listeningTitle = "正在聆听…"
    private static let resultTitle = "听出来了"

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["JZ_DEMO"] = "1"
        app.launchEnvironment["JZ_SKIP_SPLASH"] = "1"
    }

    override func tearDown() {
        if needsSecondsRestore {
            restoreRecognizeSeconds()
        }
        needsSecondsRestore = false
        app = nil
        super.tearDown()
    }

    // MARK: - 1. 倒计时 / 取消 / 切离 Tab 不停 / 听 N 秒菜单（ok；S1-1、S1-9；T107）

    func testRecognizeStartsCountdownAndCancels() {
        // tick 放慢到 30s：Intel CI 上 XCUITest 查询/截图开销可超过 8s（#20/#22 实测首值被跑到 19）；仍验证首值 20，取消发生在早问之前。
        launch(scenario: "ok", extra: ["JZ_RECOGNIZE_TICK_MS": "30000"])

        // 舞台状态容器 + 单按钮语义（idle：开始）
        XCTAssertTrue(element("recognize.stage.state").waitForExistence(timeout: 8),
                      "舞台缺少状态容器 recognize.stage.state")
        let mic = element("recognize.mic")
        XCTAssertTrue(mic.waitForExistence(timeout: 8), "舞台缺少可点按钮 recognize.mic")
        XCTAssertEqual(mic.label, "开始听歌识曲", "idle 时舞台 aria label 不对：\(mic.label)")

        // 听 N 秒菜单：默认读设置 12；改 20 后菜单/倒计时跟随；最后恢复 12
        XCTAssertTrue(waitForMenuLabel(12), "默认菜单应为「听 12 秒」，实际：\(menuButton().label)")
        needsSecondsRestore = true
        chooseDuration(20)
        XCTAssertTrue(waitForMenuLabel(20), "选「听 20 秒」后菜单没更新：\(menuButton().label)")
        let expectedListening = "还能听 20 秒"

        tapStage()
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.listeningTitle, timeout: 8),
                      "点麦克风后应进入聆听态，实际：\(element("recognize.status.title").label)")
        XCTAssertEqual(element("recognize.mic").label, "取消识曲", "聆听态舞台 aria label 应为取消")
        let countdown = element("recognize.countdown")
        XCTAssertTrue(countdown.waitForExistence(timeout: 5), "聆听态没有倒计时 recognize.countdown")
        XCTAssertEqual(countdown.label, "20", "改成 20 秒后倒计时首值应为 20，实际：\(countdown.label)")
        let detail = element("recognize.status.detail")
        XCTAssertTrue(detail.exists, "聆听态缺少状态说明")
        XCTAssertTrue(detail.label.contains(expectedListening), "聆听说明没带「\(expectedListening)」：\(detail.label)")
        XCTAssertTrue(detail.label.contains("再点一下可取消"), "聆听说明没写可取消：\(detail.label)")
        // 聆听中不可改时长（S1-9）：先看真实按钮的 AX isEnabled（标识可能挂在 wrapper 上），
        // 若 AX 未暴露禁用再验行为——点菜单坐标后不应弹出 12/15 秒选项；且状态仍在聆听。
        XCTAssertTrue(menuIsDisabledWhileListening(),
                      "聆听中「听 N 秒」菜单应禁用：按钮不可点/点菜单不应弹出 12/15 秒选项")
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.listeningTitle, timeout: 5),
                      "点禁用菜单后应仍在聆听")
        attachScreen("识曲-聆听")

        // 再点一下取消 → 回 idle，不出结果
        tapStage()
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.idleTitle, timeout: 8),
                      "再点一下取消后应回 idle，实际：\(element("recognize.status.title").label)")
        XCTAssertFalse(element("recognize.countdown").exists, "取消后倒计时不应残留")
        XCTAssertFalse(element("recognize.result.card").exists, "取消后不应出结果卡")
        XCTAssertEqual(element("recognize.mic").label, "开始听歌识曲", "取消后舞台 aria label 应回到开始")

        // 恢复 12（同一次菜单操作；tearDown 兜底）
        chooseDuration(12)
        XCTAssertTrue(waitForMenuLabel(12), "恢复「听 12 秒」后菜单没更新：\(menuButton().label)")
        needsSecondsRestore = false

        // 再开始 → 切离识曲 Tab（去下载）→ 不自动停（T107）；回识曲页应仍在识别，再取消回 idle
        tapStage()
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.listeningTitle, timeout: 8),
                      "第二次点麦克风后应进入聆听态")
        let downloads = app.buttons["tab.downloads"]
        XCTAssertTrue(downloads.waitForExistence(timeout: 8), "没有下载 Tab")
        downloads.tap()
        XCTAssertTrue(element("screen.downloads").waitForExistence(timeout: 10), "没切到下载页")
        settle(0.8)
        let recognizeTab = app.buttons["tab.recognize"]
        XCTAssertTrue(recognizeTab.waitForExistence(timeout: 8), "没有识别 Tab")
        recognizeTab.tap()
        XCTAssertTrue(app.staticTexts["screen.recognize"].waitForExistence(timeout: 10),
                      "切回识曲页后没有 screen.recognize")
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.listeningTitle, timeout: 8),
                      "切离识曲 Tab 应继续识别（T107 离开不停止），实际：\(element("recognize.status.title").label)")
        XCTAssertTrue(element("recognize.countdown").waitForExistence(timeout: 5),
                      "切回识曲页后聆听倒计时应仍在")
        XCTAssertEqual(element("recognize.mic").label, "取消识曲", "切回后舞台按钮仍应为取消")
        XCTAssertFalse(element("recognize.retry").exists, "识别中不应显示重试按钮")
        // 再点一下取消 → 回 idle，不出结果
        tapStage()
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.idleTitle, timeout: 8),
                      "取消后应回 idle，实际：\(element("recognize.status.title").label)")
        XCTAssertFalse(element("recognize.countdown").exists, "取消后倒计时不应残留")
        XCTAssertFalse(element("recognize.result.card").exists, "取消后不应迟到出结果")
    }

    // MARK: - 1b. 没听出来停止 + 必须手动重试（nomatch；T107/T109）

    func testNoMatchStopsAndManualRetryStartsNextRound() {
        // T109 UI 失败复盘（2027-01-01）：tick 1000ms 一轮只有 12s，慢 runner 上「重试→聆听→点取消」
        // 之间 XCUITest 查询就要十几秒，取消点落在这轮结束后 → 又开新一轮（实际「正在聆听…」）。
        // 改成 tick 2000ms（一轮 24s），给操作留足窗口；等待终态同步放宽。
        launch(scenario: "nomatch", extra: ["JZ_RECOGNIZE_TICK_MS": "2000"])
        tapStage()
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.listeningTitle, timeout: 8),
                      "点麦克风后应进入聆听态，实际：\(element("recognize.status.title").label)")
        XCTAssertEqual(element("recognize.mic").label, "取消识曲", "聆听态舞台 aria label 应为取消")
        settle(26.5)
        XCTAssertTrue(waitForStatusTitle("这次没听出来", timeout: 8),
                      "nomatch 一轮后应停在没听出来，不能自动续轮，实际：\(element("recognize.status.title").label)")
        XCTAssertFalse(element("recognize.countdown").exists, "没听出来后不应仍有倒计时")
        XCTAssertEqual(element("recognize.mic").label, "开始听歌识曲", "本轮结束后舞台按钮应回到开始")
        let retry = element("recognize.retry")
        XCTAssertTrue(retry.waitForExistence(timeout: 5), "没听出来后应显示手动重试按钮")
        XCTAssertEqual(retry.label, "再听一次")
        settle(1.2)
        XCTAssertTrue(waitForStatusTitle("这次没听出来", timeout: 3),
                      "没有用户点重试时不得自动开下一轮，实际：\(element("recognize.status.title").label)")
        attachScreen("识曲-手动重试")

        // 手动点「再听一次」才进入下一轮；取消后回 idle。
        retry.tap()
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.listeningTitle, timeout: 8),
                      "手动重试后应进入新一轮聆听，实际：\(element("recognize.status.title").label)")
        XCTAssertTrue(element("recognize.countdown").waitForExistence(timeout: 5),
                      "手动重试应重新出现聆听倒计时")
        tapStage()
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.idleTitle, timeout: 8),
                      "取消后应回 idle，实际：\(element("recognize.status.title").label)")
        XCTAssertFalse(element("recognize.countdown").exists, "取消后倒计时不应残留")
        XCTAssertFalse(element("recognize.result.card").exists, "取消后不应迟到出结果")
    }

    // MARK: - 1c. 失败仍然停止（channelfail / noperm / quiet；T107 不自动重试）

    func testChannelFailureStopsWithoutAutoRetry() {
        launch(scenario: "channelfail", extra: ["JZ_RECOGNIZE_TICK_MS": "250"])
        tapStage()
        XCTAssertTrue(waitForStatusTitle("识别没成功", timeout: 15),
                      "通道失败应停在失败态，实际：\(element("recognize.status.title").label)")
        let retry = element("recognize.retry")
        XCTAssertTrue(retry.waitForExistence(timeout: 5), "通道失败应显示重试按钮")
        XCTAssertEqual(retry.label, "再试一次")
        XCTAssertEqual(element("recognize.mic").label, "开始听歌识曲", "失败后舞台按钮应回到开始")
        settle(1.2)
        XCTAssertTrue(waitForStatusTitle("识别没成功", timeout: 3),
                      "通道失败不应自动续轮，实际：\(element("recognize.status.title").label)")
        XCTAssertFalse(element("recognize.countdown").exists)
    }

    func testNoPermissionStopsWithSettingsEntry() {
        launch(scenario: "noperm")
        tapStage()
        XCTAssertTrue(waitForStatusTitle("需要麦克风权限", timeout: 8),
                      "无权限应停在权限失败态，实际：\(element("recognize.status.title").label)")
        XCTAssertTrue(element("recognize.openSettings").waitForExistence(timeout: 5),
                      "无权限失败应显示去设置")
        XCTAssertTrue(element("recognize.retry").waitForExistence(timeout: 5), "无权限失败应显示再试一次")
        XCTAssertEqual(element("recognize.retry").label, "再试一次")
        XCTAssertEqual(element("recognize.mic").label, "开始听歌识曲")
        settle(1.0)
        XCTAssertTrue(waitForStatusTitle("需要麦克风权限", timeout: 3),
                      "权限拒绝不应自动续轮，实际：\(element("recognize.status.title").label)")
    }

    func testTooQuietStopsWithoutAutoRetry() {
        launch(scenario: "quiet", extra: ["JZ_RECOGNIZE_TICK_MS": "250"])
        tapStage()
        XCTAssertTrue(waitForStatusTitle("几乎没听到声音", timeout: 15),
                      "几乎无声应停在采集失败态，实际：\(element("recognize.status.title").label)")
        let retry = element("recognize.retry")
        XCTAssertTrue(retry.waitForExistence(timeout: 5), "采集失败应显示重试按钮")
        XCTAssertEqual(retry.label, "再试一次")
        XCTAssertEqual(element("recognize.mic").label, "开始听歌识曲")
        settle(1.2)
        XCTAssertTrue(waitForStatusTitle("几乎没听到声音", timeout: 3),
                      "采集失败不应自动续轮，实际：\(element("recognize.status.title").label)")
    }

    // MARK: - 1d. 打开播放页不停止识别（T107）

    func testOpeningPlayerDoesNotStopRecognition() {
        launch(scenario: "ok", extra: ["JZ_RECOGNIZE_TICK_MS": "30000"])
        tapStage()
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.listeningTitle, timeout: 8),
                      "点麦克风后应进入聆听态")
        XCTAssertEqual(element("recognize.mic").label, "取消识曲")
        openPlayer()
        XCTAssertTrue(app.buttons["player.close"].waitForExistence(timeout: 8), "播放页没打开")
        settle(0.6)
        closePlayer()
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.listeningTitle, timeout: 8),
                      "打开播放页不应停止识别，实际：\(element("recognize.status.title").label)")
        XCTAssertTrue(element("recognize.countdown").waitForExistence(timeout: 5),
                      "回到识曲页后倒计时应仍在")
        XCTAssertEqual(element("recognize.mic").label, "取消识曲", "播放页回来后仍应可取消")
        tapStage()
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.idleTitle, timeout: 8),
                      "取消后应回 idle，实际：\(element("recognize.status.title").label)")
    }

    // MARK: - 2a. T110：后台识别开关 + 结果页收藏心形 + 继续识别（华为录屏功能对齐）

    func testBackgroundToggleAndResultActions() {
        // T109 UI 失败复盘（2027-01-01）：tick 800ms 一轮 9.6s，慢 runner 上「继续识别→聆听→点取消」
        // 查询窗口不足 → 取消点落在本轮结束后又开新一轮（实际「听出来了」）。tick 2000ms（一轮 24s），
        // 结果等待放宽到 35s；取消窗口 24s。
        launch(scenario: "ok", extra: ["JZ_RECOGNIZE_TICK_MS": "2000"])
        XCTAssertTrue(element("recognize.background.toggle").waitForExistence(timeout: 8),
                      "识曲页应有后台识别开关（离开 App 继续听并在灵动岛显示）")
        XCTAssertTrue(element("recognize.background.detail").exists, "开关应有 iOS 能力说明")
        tapStage()
        XCTAssertTrue(waitForResultCard(timeout: 35), "识曲没有出结果卡")
        let favorite = element("recognize.result.favorite")
        XCTAssertTrue(favorite.waitForExistence(timeout: 8), "结果卡应有收藏心形")
        let before = favorite.label
        favorite.tap()
        XCTAssertTrue(waitUntil(timeout: 6) { element("recognize.result.favorite").label != before },
                      "点收藏心形后状态应切换（\(before) → \(element("recognize.result.favorite").label)）")
        let continuation = element("recognize.continue")
        XCTAssertTrue(continuation.waitForExistence(timeout: 5), "结果页应有继续识别按钮")
        continuation.tap()
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.listeningTitle, timeout: 8),
                      "继续识别应手动开新一轮聆听，实际：\(element("recognize.status.title").label)")
        tapStage()
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.idleTitle, timeout: 8),
                      "取消后应回 idle，实际：\(element("recognize.status.title").label)")
    }

    // MARK: - 2. 主结果起播：队列 = 主 + 其它版本（ok；S1-5、S1-6）

    func testMainPlayQueuesMainPlusOtherVersions() {
        launch(scenario: "ok")
        tapStage()
        XCTAssertTrue(waitForResultCard(), "识曲没有出结果卡")
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.resultTitle),
                      "结果态标题应为「听出来了」，实际：\(element("recognize.status.title").label)")

        let title = reveal("recognize.result.title")
        XCTAssertTrue(title.waitForExistence(timeout: 8), "结果卡缺少标题 recognize.result.title")
        XCTAssertEqual(title.label, "Demo 识曲 原唱", "结果卡标题应是主 studio")
        XCTAssertEqual(element("recognize.result.artist").label, "Demo 歌手", "结果卡歌手应取主结果")
        XCTAssertEqual(element("recognize.result.album").label, "Demo 专辑", "结果卡专辑应取主结果")
        let badge = element("recognize.result.badge")
        XCTAssertTrue(badge.exists, "平台标原唱时结果卡应有徽标")
        XCTAssertEqual(badge.label, "原唱", "结果卡徽标不对（应来自平台 mark=original）")
        let evidence = element("recognize.result.evidence").label
        XCTAssertTrue(evidence.contains("识别依据"), "识别依据缺前缀：\(evidence)")
        XCTAssertTrue(evidence.contains("酷狗"), "识别依据缺通道：\(evidence)")
        XCTAssertTrue(evidence.contains("Demo 识曲 原唱"), "识别依据缺听到的候选：\(evidence)")
        XCTAssertTrue(evidence.contains("早命中"), "6s 早命中结果应标早命中：\(evidence)")
        attachScreen("识曲-结果卡")

        // 其它版本：3 条（片段/Live/翻唱版本）；全部有平台形态徽标
        let section = reveal("recognize.other.section")
        XCTAssertTrue(section.waitForExistence(timeout: 8), "结果后没有「其他版本」区")
        XCTAssertEqual(section.label, "其他版本")
        let count = reveal("recognize.other.count")
        XCTAssertTrue(count.exists, "没有其它版本计数")
        XCTAssertEqual(count.label, "3 个", "ok 场景其它版本应为 3 条，实际：\(count.label)")
        for index in 0..<3 {
            XCTAssertTrue(reveal("recognize.other.row.\(index)").waitForExistence(timeout: 8),
                          "其它版本缺少第 \(index + 1) 行")
        }
        // 老板 2026-12-24 拍板：其它版本行统一走标准 SongRow（内容最小高 72 + 上下各 4 = 总高 80；
        // 旧版 versionRow 的 72 已按决定改为 80）。
        let versionRow0 = reveal("recognize.other.row.0")
        XCTAssertEqual(versionRow0.frame.height, 80, accuracy: 1,
                       "其它版本行整行反馈容器高度应为 80，实际 \(versionRow0.frame.height)")
        let firstBadge = reveal("recognize.other.badge.0")
        XCTAssertTrue(firstBadge.exists, "片段行应有形态徽标")
        XCTAssertEqual(firstBadge.label, "片段", "片段行徽标不对：\(firstBadge.label)")
        attachScreen("识曲-其他版本")

        // 点主结果播放键：P6 起播成功后自动打开播放页（旧版 RecognizerView.play 也 showPlayer=true，无例外）；
        // 播放页/MiniPlayer 与结果卡同源；队列=主+其它版本
        scrollToTop()
        tapElement("recognize.result.play")
        settle(0.6)
        XCTAssertTrue(app.buttons["player.close"].waitForExistence(timeout: 8),
                      "点结果卡播放应自动打开播放页（P6）")
        openPlayer()
        let playerTitle = element("player.title")
        XCTAssertTrue(playerTitle.waitForExistence(timeout: 8), "播放页没有标题 player.title")
        XCTAssertTrue(waitUntil(timeout: 12) { playerTitle.exists && playerTitle.label == "Demo 识曲 原唱" },
                      "播放页当前曲应为主结果「Demo 识曲 原唱」，实际：\(playerTitle.label)")
        openQueue()
        assertQueue(expected: 4, origin: "来自识曲", currentIndex: 0,
                    currentTitle: "Demo 识曲 原唱",
                    firstTitle: "Demo 识曲 原唱",
                    lastTitle: "Demo 识曲 原唱 (翻唱)")
    }

    // MARK: - 3. 点其它版本行：队列 = 其它版本整列，当前项 = 所点行（ok；S1-6）


    // MARK: - 4. 片段不当主结果（clip；S1-4）


    // MARK: - 5. 翻唱不抢主结果；卡面=平台原唱 + 证据含候选（cover；S1-4/S1-5）


    // MARK: - 6. 同名不同歌手不自动播；其它版本可播（singer；S1-4）


    // MARK: - 7. 没听出来：独立态 + 再听一次（nomatch；S1-3/S1-10）


    // MARK: - 8. 通道失败：可看原因 + 再试一次（channelfail；S1-3/S1-10）


    // MARK: - 9. 无权限：设置引导 + 可见「去设置」+ 再试一次（noperm；S1-2/S1-10）


    // MARK: - 10. 几乎没听到声音（quiet；S1-2/S1-10）


    // MARK: - 11. 网易不可用降级为酷狗（single；S1-3/D-16）


    // MARK: - 12. 最近识过：出现 / 点播历史整列 / 设置清空后空态+3 条提示（ok；S1-7）


    // MARK: - 启动 / 导航

    private func launch(scenario: String, extra: [String: String] = [:]) {
        app.launchEnvironment["JZ_RECOGNIZE_SCENARIO"] = scenario
        for (key, value) in extra {
            app.launchEnvironment[key] = value
        }
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "App 没在前台启动")
        let tab = app.buttons["tab.recognize"]
        XCTAssertTrue(tab.waitForExistence(timeout: 15), "没有识别 Tab")
        tab.tap()
        XCTAssertTrue(app.staticTexts["screen.recognize"].waitForExistence(timeout: 10),
                      "识曲页没打开（screen.recognize 不是 staticText 或页面没渲染）")
    }

    private func openPlayer() {
        let close = app.buttons["player.close"]
        if close.exists { return }
        let mini = app.buttons["player.mini"]
        XCTAssertTrue(mini.waitForExistence(timeout: 15), "没有 MiniPlayer，无法打开播放页")
        mini.tap()
        if !close.waitForExistence(timeout: 6) {
            mini.tap()
        }
        XCTAssertTrue(close.waitForExistence(timeout: 8), "播放页没打开")
    }

    private func closePlayer() {
        let close = app.buttons["player.close"]
        if close.exists {
            close.tap()
            _ = waitUntil(timeout: 8) { !close.exists }
            settle(0.4)
        }
    }

    private func openQueue() {
        let button = app.buttons["player.showQueue"]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "播放页没有播放列表按钮 player.showQueue")
        button.tap()
        XCTAssertTrue(element("sheet.queue").waitForExistence(timeout: 12), "播放列表弹层没打开")
    }

    private func closeQueue() {
        let close = app.buttons["sheet.queue.close"]
        if close.exists {
            close.tap()
            _ = waitUntil(timeout: 8) { !self.element("sheet.queue").exists }
            settle(0.3)
        }
    }

    // MARK: - 队列断言（行数 / 首行 / 当前行 / 末行 / 来源）

    private func assertQueue(expected: Int, origin: String, currentIndex: Int,
                             currentTitle: String, firstTitle: String, lastTitle: String,
                             file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element("sheet.queue").waitForExistence(timeout: 12), "队列弹层没打开",
                      file: file, line: line)
        XCTAssertTrue(waitForText(containing: origin, timeout: 6),
                      "队列弹层没有来源标签「\(origin)」", file: file, line: line)

        let current = element("sheet.queue.row.\(currentIndex)")
        if currentIndex <= 4 {
            XCTAssertTrue(current.waitForExistence(timeout: 8),
                          "队列里没有当前行 index \(currentIndex)", file: file, line: line)
            if current.exists {
                XCTAssertTrue(current.label.contains(currentTitle),
                              "队列当前行 index \(currentIndex) 应为「\(currentTitle)」，实际「\(current.label)」",
                              file: file, line: line)
            }
        }

        let row0 = element("sheet.queue.row.0")
        XCTAssertTrue(row0.waitForExistence(timeout: 8), "队列没有第 1 行", file: file, line: line)
        XCTAssertTrue(row0.label.contains(firstTitle),
                      "队列第 1 行应为「\(firstTitle)」，实际「\(row0.label)」", file: file, line: line)

        let lastIndex = expected - 1
        let last = element("sheet.queue.row.\(lastIndex)")
        var swipes = 0
        while !last.exists && swipes < max(12, expected) {
            app.swipeUp()
            swipes += 1
            settle(0.3)
        }
        XCTAssertTrue(last.exists,
                      "队列滚到底（\(swipes) 次）也没有第 \(expected) 行（期望共 \(expected) 行）",
                      file: file, line: line)
        if last.exists, !lastTitle.isEmpty {
            XCTAssertTrue(last.label.contains(lastTitle),
                          "队列最后一行应为「\(lastTitle)」，实际「\(last.label)」", file: file, line: line)
        }
        XCTAssertFalse(element("sheet.queue.row.\(expected)").exists,
                       "队列出现了第 \(expected + 1) 行（期望共 \(expected) 行；疑似单曲/多播）",
                       file: file, line: line)
        if currentIndex > 4 {
            let currentAgain = element("sheet.queue.row.\(currentIndex)")
            XCTAssertTrue(currentAgain.exists, "队列滚到底也没有当前行 index \(currentIndex)",
                          file: file, line: line)
            if currentAgain.exists {
                XCTAssertTrue(currentAgain.label.contains(currentTitle),
                              "队列当前行 index \(currentIndex) 应为「\(currentTitle)」，实际「\(currentAgain.label)」",
                              file: file, line: line)
            }
        }
    }

    // MARK: - 舞台 / 状态

    private func tapStage() {
        let mic = reveal("recognize.mic")
        XCTAssertTrue(mic.waitForExistence(timeout: 8), "找不到舞台按钮 recognize.mic")
        mic.tap()
        settle(0.2)
    }

    private func waitForResultCard(timeout: TimeInterval = 12) -> Bool {
        element("recognize.result.card").waitForExistence(timeout: timeout)
    }

    private func waitForStatusTitle(_ expected: String, timeout: TimeInterval = 12) -> Bool {
        waitUntil(timeout: timeout) {
            let title = self.element("recognize.status.title")
            return title.exists && title.label == expected
        }
    }

    // MARK: - 听 N 秒菜单

    private func menuButton() -> XCUIElement {
        let byId = element("recognize.duration.menu")
        if byId.exists { return byId }
        return app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "听 ")).firstMatch
    }

    private func waitForMenuLabel(_ seconds: Int, timeout: TimeInterval = 6) -> Bool {
        waitUntil(timeout: timeout) {
            let menu = self.menuButton()
            return menu.exists && menu.label.contains("听 \(seconds) 秒")
        }
    }

    /// 聆听中菜单应禁用（S1-9）：SwiftUI `Menu` 的 `.disabled` 可能只落在真实按钮上、而 identifier 落在
    /// wrapper（`element()` 的 isEnabled 不一定可靠）。先查真实按钮（`app.buttons`）的 AX `isEnabled`；
    /// 若 AX 仍报可用，再验用户可见行为：点菜单坐标，1.2s 内不应弹出 12/15 秒选项。
    private func menuIsDisabledWhileListening() -> Bool {
        let byIdButton = app.buttons.matching(identifier: "recognize.duration.menu").firstMatch
        if byIdButton.exists, !byIdButton.isEnabled { return true }
        let byLabelButton = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "听 ")).firstMatch
        if byLabelButton.exists, !byLabelButton.isEnabled { return true }

        let menu = menuButton()
        guard menu.waitForExistence(timeout: 8) else { return false }
        menu.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let option12 = app.buttons.matching(NSPredicate(format: "label == %@", "听 12 秒")).firstMatch
        let option15 = app.buttons.matching(NSPredicate(format: "label == %@", "听 15 秒")).firstMatch
        let byId12 = element("recognize.duration.12")
        let deadline = Date().addingTimeInterval(1.2)
        while Date() < deadline {
            if option12.exists || option15.exists || byId12.exists { return false }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        }
        return true
    }

    private func chooseDuration(_ seconds: Int) {
        let menu = menuButton()
        XCTAssertTrue(menu.waitForExistence(timeout: 8), "没有「听 N 秒」菜单 recognize.duration.menu")
        menu.tap()
        let label = "听 \(seconds) 秒"
        let byId = element("recognize.duration.\(seconds)")
        let byLabel = app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
        let deadline = Date().addingTimeInterval(6)
        while Date() < deadline {
            if byId.exists, byId.isHittable {
                byId.tap()
                settle(0.4)
                return
            }
            if byLabel.exists, byLabel.isHittable {
                byLabel.tap()
                settle(0.4)
                return
            }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        }
        XCTFail("时长菜单里找不到「\(label)」")
    }

    /// tearDown 兜底：只改过 `recognizeSeconds` 的用例失败时，经设置页恢复 12 秒。
    private func restoreRecognizeSeconds() {
        guard let running = app, running.state == .runningForeground else { return }
        if running.buttons["player.close"].exists {
            running.buttons["player.close"].tap()
            _ = waitUntil(timeout: 5) { !running.buttons["player.close"].exists }
        }
        if running.buttons["sheet.queue.close"].exists {
            running.buttons["sheet.queue.close"].tap()
            _ = waitUntil(timeout: 5) { !running.buttons["sheet.queue.close"].exists }
        }
        let tab = running.buttons["tab.settings"]
        guard tab.waitForExistence(timeout: 5) else { return }
        tab.tap()
        let screen = running.descendants(matching: .any).matching(identifier: "screen.settings").firstMatch
        guard screen.waitForExistence(timeout: 8) else { return }
        let target = running.buttons["12 秒"].firstMatch
        var swipes = 0
        while swipes < 18 {
            if target.exists, target.frame.width > 0,
               target.frame.midY >= running.frame.minY + 96,
               target.frame.midY <= running.frame.maxY - 178 {
                break
            }
            if target.exists, target.frame.midY <= running.frame.minY + 96 {
                dragScroll(up: false)
            } else {
                dragScroll(up: true)
            }
            swipes += 1
        }
        if target.exists {
            target.tap()
            settle(0.5)
        }
    }

    // MARK: - 元素 / 滚动 / 文本

    private var visibleTop: CGFloat { app.frame.minY + 96 }
    private var visibleBottom: CGFloat { app.frame.maxY - 178 }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// 把目标滚进可见带（不要求可点；用于断言/取 label）。右侧边缘拖动，避免误触控件。
    @discardableResult
    private func reveal(_ identifier: String, maxSwipes: Int = 14) -> XCUIElement {
        let target = element(identifier)
        for _ in 0..<maxSwipes {
            if target.exists {
                let frame = target.frame
                if frame.width > 0, frame.height > 0 {
                    if frame.midY >= visibleTop, frame.midY <= visibleBottom {
                        return target
                    }
                    if frame.midY < visibleTop {
                        dragScroll(up: false)
                        continue
                    }
                }
            }
            dragScroll(up: true)
        }
        return target
    }

    private func tapElement(_ identifier: String, maxSwipes: Int = 14) {
        let target = reveal(identifier, maxSwipes: maxSwipes)
        XCTAssertTrue(target.waitForExistence(timeout: 8), "找不到 \(identifier)")
        target.tap()
        settle(0.25)
    }

    private func dragScroll(up: Bool) {
        let fromY: CGFloat = up ? 0.68 : 0.35
        let toY: CGFloat = up ? 0.32 : 0.70
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: fromY))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: toY))
        start.press(forDuration: 0.05, thenDragTo: end)
        settle(0.35)
    }

    /// 回到内容顶部（用于「先滚下去看其它版本/历史，再回来点结果卡」的用例）。
    private func scrollToTop(steps: Int = 4) {
        for _ in 0..<steps {
            dragScroll(up: false)
        }
    }

    private func hasText(containing text: String) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        return app.descendants(matching: .any).matching(predicate).count > 0
    }

    private func waitForText(containing text: String, timeout: TimeInterval = 8) -> Bool {
        waitUntil(timeout: timeout) { self.hasText(containing: text) }
    }

    private func integer(in label: String) -> Int {
        label.split(whereSeparator: { $0.isWhitespace }).compactMap { Int($0) }.first ?? 0
    }

    /// 行 label 约定为 `"\(title)，\(artistLine)"`（其它版本行 / 历史行），取回歌名。
    private func titlePart(of label: String) -> String {
        label.components(separatedBy: "，").first ?? label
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
