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
/// - 截图附件名自带中文子串（`识曲-结果卡` / `识曲-其他版本` / `识曲-无匹配` / `识曲-无权限` / `识曲-历史`），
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

    // MARK: - 1. 倒计时 / 取消 / 切离 Tab 自动停 / 听 N 秒菜单（ok；S1-1、S1-9）

    func testRecognizeStartsCountdownAndCancels() {
        // tick 放慢到 8s：XCUITest 查询/截图有 2–4s 开销，仍能稳定读到「还能听 20 秒」与首值 20；取消发生在早问之前。
        launch(scenario: "ok", extra: ["JZ_RECOGNIZE_TICK_MS": "8000"])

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

        // 再开始 → 切离识曲 Tab（去下载）→ 自动停；回识曲页应回 idle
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
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.idleTitle, timeout: 8),
                      "切离识曲 Tab 后聆听没有自动停，实际：\(element("recognize.status.title").label)")
        XCTAssertFalse(element("recognize.countdown").exists, "切离 Tab 后倒计时不应残留")
        XCTAssertFalse(element("recognize.result.card").exists, "切离 Tab 取消后不应迟到出结果")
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
        // M8-6 T1：其它版本整行 72pt 反馈容器（徽标/时长在亮带范围内；旧版 versionRow 72）。
        let versionRow0 = reveal("recognize.other.row.0")
        XCTAssertEqual(versionRow0.frame.height, 72, accuracy: 1,
                       "其它版本行整行反馈容器高度应为 72，实际 \(versionRow0.frame.height)")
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

    func testOtherVersionRowQueuesOtherVersions() {
        launch(scenario: "ok")
        tapStage()
        XCTAssertTrue(waitForResultCard(), "识曲没有出结果卡")

        let count = reveal("recognize.other.count")
        XCTAssertTrue(count.waitForExistence(timeout: 8), "没有其它版本计数")
        let othersCount = integer(in: count.label)
        XCTAssertGreaterThanOrEqual(othersCount, 2, "ok 场景其它版本应至少 2 条，实际：\(count.label)")
        let rowOne = reveal("recognize.other.row.1")
        XCTAssertTrue(rowOne.waitForExistence(timeout: 8), "没有其它版本第 2 行")
        let expectedTitle = titlePart(of: rowOne.label)
        XCTAssertFalse(expectedTitle.isEmpty, "其它版本行 label 里没有歌名：\(rowOne.label)")
        XCTAssertTrue(expectedTitle.contains("Live"), "第 2 行应是 Live 版本（片段在前），实际：\(expectedTitle)")

        tapElement("recognize.other.row.1")
        settle(0.6)
        XCTAssertTrue(app.buttons["player.close"].waitForExistence(timeout: 8),
                      "点其它版本行应自动打开播放页（P6）")

        openPlayer()
        let playerTitle = element("player.title")
        XCTAssertTrue(playerTitle.waitForExistence(timeout: 8), "播放页没有标题 player.title")
        XCTAssertTrue(waitUntil(timeout: 12) { playerTitle.exists && playerTitle.label == expectedTitle },
                      "播放页当前曲应为所点其它版本「\(expectedTitle)」，实际：\(playerTitle.label)")

        openQueue()
        // 队列 = 其它版本整列（不是单曲）；当前项 = 所点行（index 1）。
        assertQueue(expected: othersCount, origin: "来自识曲", currentIndex: 1,
                    currentTitle: expectedTitle,
                    firstTitle: "Demo 识曲 原唱 (片段)",
                    lastTitle: "Demo 识曲 原唱 (翻唱)")
    }

    // MARK: - 4. 片段不当主结果（clip；S1-4）

    func testClipIsNotChosenAsMain() {
        launch(scenario: "clip")
        tapStage()
        XCTAssertTrue(waitForResultCard(), "clip 场景没有出结果卡")
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.resultTitle),
                      "clip 场景结果态标题不对：\(element("recognize.status.title").label)")

        let title = reveal("recognize.result.title")
        XCTAssertTrue(title.waitForExistence(timeout: 8), "结果卡缺少标题")
        XCTAssertEqual(title.label, "Demo 识曲 原唱", "候选首条是 108s 片段时主结果仍应是 studio")
        XCTAssertFalse(title.label.contains("片段"), "主结果不应是片段：\(title.label)")
        XCTAssertEqual(element("recognize.result.badge").label, "原唱", "主结果徽标应为原唱")

        // 片段行应进「其他版本」，不是主结果
        let clipRow = reveal("recognize.other.row.0")
        XCTAssertTrue(clipRow.waitForExistence(timeout: 8), "其它版本缺少片段行")
        XCTAssertTrue(clipRow.label.contains("片段"), "片段应进其它版本：\(clipRow.label)")

        scrollToTop()
        XCTAssertTrue(element("recognize.result.play").exists, "主结果可播时应有播放键")
        tapElement("recognize.result.play")
        settle(0.6)
        XCTAssertTrue(app.buttons["player.close"].waitForExistence(timeout: 8),
                      "点播放应自动打开播放页（P6）")
        openPlayer()
        let playerTitle = element("player.title")
        XCTAssertTrue(playerTitle.waitForExistence(timeout: 8), "播放页没有标题")
        XCTAssertTrue(waitUntil(timeout: 12) { playerTitle.exists && playerTitle.label == "Demo 识曲 原唱" },
                      "播放页当前曲应是 studio 主结果，实际：\(playerTitle.label)")
        XCTAssertFalse(playerTitle.label.contains("片段"), "播放页不应播片段：\(playerTitle.label)")
    }

    // MARK: - 5. 翻唱不抢主结果；卡面=平台原唱 + 证据含候选（cover；S1-4/S1-5）

    func testCoverFallsBackToPlatformOriginal() {
        launch(scenario: "cover")
        tapStage()
        XCTAssertTrue(waitForResultCard(), "cover 场景没有出结果卡")
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.resultTitle),
                      "cover 场景结果态标题不对：\(element("recognize.status.title").label)")

        let title = reveal("recognize.result.title")
        XCTAssertTrue(title.waitForExistence(timeout: 8), "结果卡缺少标题")
        XCTAssertEqual(title.label, "Demo 识曲 原唱", "翻唱不应抢主结果；卡面应是平台原唱 studio")
        XCTAssertEqual(element("recognize.result.artist").label, "Demo 歌手", "卡面歌手应是原唱歌手")
        let badge = element("recognize.result.badge")
        XCTAssertTrue(badge.exists, "平台原唱结果应有徽标")
        XCTAssertFalse(badge.label.isEmpty, "徽标不应为空")
        XCTAssertEqual(badge.label, "原唱", "徽标应来自平台 mark=original，实际：\(badge.label)")
        XCTAssertFalse(title.label.contains("翻唱"), "卡面不应是翻唱：\(title.label)")

        let evidence = element("recognize.result.evidence").label
        XCTAssertTrue(evidence.contains("识别依据"), "识别依据缺前缀：\(evidence)")
        XCTAssertTrue(evidence.contains("酷狗"), "识别依据缺通道：\(evidence)")
        XCTAssertTrue(evidence.contains("听到"), "识别依据缺候选段：\(evidence)")
        XCTAssertTrue(evidence.contains("Demo 识曲 原唱"), "识别依据缺候选歌名：\(evidence)")

        XCTAssertTrue(element("recognize.result.play").exists, "主结果可播时应有播放键")
        tapElement("recognize.result.play")
        // 和主结果用例一致：P6 起播成功后自动打开播放页；慢机上 0.6s 就 openPlayer() 可能在自动开页前
        // 先点了迷你条（probe run7：标题停在「晴天」）。
        XCTAssertTrue(app.buttons["player.close"].waitForExistence(timeout: 8),
                      "点结果卡播放应自动打开播放页（P6）")
        openPlayer()
        let playerTitle = element("player.title")
        XCTAssertTrue(playerTitle.waitForExistence(timeout: 8), "播放页没有标题")
        XCTAssertTrue(waitUntil(timeout: 12) { playerTitle.exists && playerTitle.label == "Demo 识曲 原唱" },
                      "播放页当前曲应是平台原唱「Demo 识曲 原唱」，实际：\(playerTitle.label)")
    }

    // MARK: - 6. 同名不同歌手不自动播；其它版本可播（singer；S1-4）

    func testSameNameOtherSingerDoesNotAutoplay() {
        launch(scenario: "singer")
        tapStage()
        XCTAssertTrue(waitForResultCard(), "singer 场景没有出结果卡")
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.resultTitle),
                      "singer 场景结果态标题不对：\(element("recognize.status.title").label)")

        let title = reveal("recognize.result.title")
        XCTAssertTrue(title.waitForExistence(timeout: 8), "结果卡缺少标题")
        XCTAssertEqual(title.label, "Demo 同名歌", "没有同歌手同版本时卡面应显示听到的候选")
        XCTAssertEqual(element("recognize.result.artist").label, "Demo 甲", "卡面歌手应显示候选歌手")
        XCTAssertFalse(element("recognize.result.play").exists, "同名不同歌手不应给主结果播放键")
        XCTAssertFalse(app.buttons["recognize.result.play"].exists, "同名不同歌手不应有可点播放键")
        let noPlay = element("recognize.result.noplay")
        XCTAssertTrue(noPlay.exists, "无过闸结果应显示无播放键提示块 recognize.result.noplay")
        let hint = element("recognize.result.hint")
        XCTAssertTrue(hint.exists, "应显示「找不到同一版本」提示 recognize.result.hint")
        XCTAssertEqual(hint.label, "找不到同一版本，试试其他版本", "无播放键提示文案不对：\(hint.label)")
        XCTAssertFalse(element("recognize.result.badge").exists, "无平台证据不应出徽标")

        // 不自动播：播放页当前仍是 demo 种子队列的「晴天」
        openPlayer()
        let playerTitle = element("player.title")
        XCTAssertTrue(playerTitle.waitForExistence(timeout: 8), "播放页没有标题")
        XCTAssertEqual(playerTitle.label, "晴天", "同名不同歌手不应自动播；播放页应还是原来的「晴天」")
        closePlayer()
        XCTAssertTrue(reveal("recognize.result.card").waitForExistence(timeout: 8),
                      "开过播放页后结果卡应保留（leave 只停聆听/辨认）")

        // 其它版本有同名乙版；点行仍可播
        let otherRow = reveal("recognize.other.row.0")
        XCTAssertTrue(otherRow.waitForExistence(timeout: 8), "其它版本应有同名乙版")
        XCTAssertTrue(otherRow.label.contains("Demo 乙"), "其它版本行应是 Demo 乙，实际：\(otherRow.label)")
        XCTAssertFalse(element("recognize.result.play").exists, "仍不应出现主结果播放键")
        tapElement("recognize.other.row.0")
        settle(0.6)
        XCTAssertTrue(app.buttons["player.close"].waitForExistence(timeout: 8),
                      "点其它版本行应自动打开播放页（P6）")
        openPlayer()
        XCTAssertTrue(waitUntil(timeout: 12) { playerTitle.exists && playerTitle.label == "Demo 同名歌" },
                      "点其它版本行后播放页当前曲应为 Demo 同名歌，实际：\(playerTitle.label)")
        openQueue()
        assertQueue(expected: 1, origin: "来自识曲", currentIndex: 0,
                    currentTitle: "Demo 同名歌",
                    firstTitle: "Demo 乙", lastTitle: "Demo 乙")
    }

    // MARK: - 7. 没听出来：独立态 + 再听一次（nomatch；S1-3/S1-10）

    func testNoMatchShowsRetry() {
        // tick 1s：首次 12 拍约 12s 出「没听出来」；重试后留 12s 窗口给「再点舞台取消」（XCUITest 的 tap 等动画收尾约 3–4s）。
        launch(scenario: "nomatch", extra: ["JZ_RECOGNIZE_TICK_MS": "1000"])
        tapStage()
        XCTAssertTrue(waitForStatusTitle("这次没听出来", timeout: 16),
                      "没听出来态标题不对，实际：\(element("recognize.status.title").label)")
        attachScreen("识曲-无匹配")

        let retry = element("recognize.retry")
        XCTAssertTrue(retry.waitForExistence(timeout: 5), "没听出来态应显示重试按钮 recognize.retry")
        XCTAssertEqual(retry.label, "再听一次", "没听出来重试文案不对：\(retry.label)")
        let detail = element("recognize.status.detail")
        XCTAssertTrue(detail.exists, "没听出来态应显示原因提示")
        XCTAssertTrue(detail.label.contains("确认声源还在放"), "没听出来提示应让确认声源/外放：\(detail.label)")
        XCTAssertFalse(element("recognize.failure.text").exists, "没听出来是独立态，不应显示失败说明")
        XCTAssertFalse(element("recognize.result.card").exists, "没听出来不应有结果卡")
        XCTAssertFalse(element("recognize.result.play").exists, "没听出来不应有播放键")

        // 重试可恢复：点「再听一次」→ 回 listening；再点舞台取消回 idle
        tapElement("recognize.retry")
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.listeningTitle, timeout: 8),
                      "点「再听一次」后应重新进入聆听，实际：\(element("recognize.status.title").label)")
        XCTAssertTrue(element("recognize.countdown").waitForExistence(timeout: 5), "重听没有倒计时")
        tapStage()
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.idleTitle, timeout: 8),
                      "取消后应回 idle，实际：\(element("recognize.status.title").label)")
        XCTAssertFalse(element("recognize.retry").exists, "取消后不应残留重试按钮")
    }

    // MARK: - 8. 通道失败：可看原因 + 再试一次（channelfail；S1-3/S1-10）

    func testChannelFailureShowsReason() {
        launch(scenario: "channelfail")
        tapStage()
        XCTAssertTrue(waitForStatusTitle("识别没成功", timeout: 14),
                      "通道失败态标题不对，实际：\(element("recognize.status.title").label)")

        let failureText = element("recognize.failure.text")
        XCTAssertTrue(failureText.waitForExistence(timeout: 5), "通道失败应显示说明 recognize.failure.text")
        let detail = failureText.label
        XCTAssertTrue(detail.contains("酷狗"), "失败说明应带酷狗原因：\(detail)")
        XCTAssertTrue(detail.contains("网易"), "失败说明应带网易原因：\(detail)")
        XCTAssertTrue(detail.contains("网络") || detail.contains("检查网络"), "失败说明应给可看原因/下一步：\(detail)")

        let retry = element("recognize.retry")
        XCTAssertTrue(retry.waitForExistence(timeout: 5), "通道失败应可重试")
        XCTAssertEqual(retry.label, "再试一次", "通道失败重试文案不对：\(retry.label)")
        XCTAssertFalse(element("recognize.result.card").exists, "通道失败不应有结果卡")
        XCTAssertFalse(element("recognize.result.play").exists, "通道失败不应有播放键")
    }

    // MARK: - 9. 无权限：设置引导 + 可见「去设置」+ 再试一次（noperm；S1-2/S1-10）

    func testNoPermissionShowsSettingsGuidance() {
        launch(scenario: "noperm")
        tapStage()
        XCTAssertTrue(waitForStatusTitle("需要麦克风权限", timeout: 8),
                      "无权限态标题不对，实际：\(element("recognize.status.title").label)")
        attachScreen("识曲-无权限")

        let failureText = element("recognize.failure.text")
        XCTAssertTrue(failureText.waitForExistence(timeout: 5), "无权限应显示说明 recognize.failure.text")
        XCTAssertTrue(failureText.label.contains("设置"), "无权限说明应给设置路径：\(failureText.label)")
        XCTAssertTrue(failureText.label.contains("麦克风"), "无权限说明应点明麦克风：\(failureText.label)")

        let openSettings = element("recognize.openSettings")
        XCTAssertTrue(openSettings.waitForExistence(timeout: 5), "无权限态应有可见「去设置」按钮")
        XCTAssertEqual(openSettings.label, "去设置", "「去设置」按钮文案不对：\(openSettings.label)")
        XCTAssertTrue(app.buttons["recognize.openSettings"].exists, "「去设置」应是可点按钮（不是纯图标/纯 a11y）")
        let retry = element("recognize.retry")
        XCTAssertTrue(retry.exists, "无权限态应可重试")
        XCTAssertEqual(retry.label, "再试一次", "无权限重试文案不对：\(retry.label)")
        XCTAssertFalse(element("recognize.result.card").exists, "无权限不应有结果卡")
        XCTAssertFalse(element("recognize.result.play").exists, "无权限不应有播放键")
    }

    // MARK: - 10. 几乎没听到声音（quiet；S1-2/S1-10）

    func testQuietEnvironmentShowsTooQuietCopy() {
        launch(scenario: "quiet")
        tapStage()
        XCTAssertTrue(waitForStatusTitle("几乎没听到声音", timeout: 14),
                      "太小声态标题不对，实际：\(element("recognize.status.title").label)")

        let failureText = element("recognize.failure.text")
        XCTAssertTrue(failureText.waitForExistence(timeout: 5), "太小声应显示说明 recognize.failure.text")
        XCTAssertTrue(failureText.label.contains("确认声源还在放"), "太小声说明应让确认声源/外放：\(failureText.label)")
        let retry = element("recognize.retry")
        XCTAssertTrue(retry.exists, "太小声应可重试")
        XCTAssertEqual(retry.label, "再试一次", "太小声重试文案不对：\(retry.label)")
        XCTAssertFalse(element("recognize.result.card").exists, "太小声不应有结果卡")
        XCTAssertFalse(element("recognize.result.play").exists, "太小声不应有播放键")
    }

    // MARK: - 11. 网易不可用降级为酷狗（single；S1-3/D-16）

    func testNeteaseUnavailableDegradesToKugou() {
        launch(scenario: "single")
        tapStage()
        // 6s 早问酷狗空 → 满 12s 酷狗+网易并行；网易失败、酷狗成功 → 照常出结果。
        XCTAssertTrue(waitForResultCard(timeout: 16), "网易不可用时没有降级出结果")
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.resultTitle),
                      "降级结果态标题不对：\(element("recognize.status.title").label)")

        let title = reveal("recognize.result.title")
        XCTAssertTrue(title.waitForExistence(timeout: 8), "结果卡缺少标题")
        XCTAssertEqual(title.label, "Demo 识曲 原唱", "降级结果应是酷狗主结果")
        let evidence = element("recognize.result.evidence").label
        XCTAssertTrue(evidence.contains("识别依据"), "识别依据缺前缀：\(evidence)")
        XCTAssertTrue(evidence.contains("酷狗"), "网易不可用时结果应来自酷狗：\(evidence)")
        XCTAssertFalse(evidence.contains("早命中"), "满时长轮降级不应标早命中：\(evidence)")
        XCTAssertFalse(element("recognize.failure.text").exists, "降级出结果时不应显示失败态")
        XCTAssertFalse(element("recognize.retry").exists, "降级出结果时不应显示重试")

        XCTAssertTrue(element("recognize.result.play").exists, "降级结果应可播")
        tapElement("recognize.result.play")
        settle(0.6)
        openPlayer()
        let playerTitle = element("player.title")
        XCTAssertTrue(playerTitle.waitForExistence(timeout: 8), "播放页没有标题")
        XCTAssertTrue(waitUntil(timeout: 12) { playerTitle.exists && playerTitle.label == "Demo 识曲 原唱" },
                      "播放页当前曲应是降级结果，实际：\(playerTitle.label)")
    }

    // MARK: - 12. 最近识过：出现 / 点播历史整列 / 设置清空后空态+3 条提示（ok；S1-7）

    func testHistoryAppearsPlaysAndClears() {
        // 启动清一次历史（仍走真实 LibraryStore），让「第 0 行 = 刚识别的主结果」确定。
        launch(scenario: "ok", extra: ["JZ_RECOGNIZE_RESET_HISTORY": "1"])
        tapStage()
        XCTAssertTrue(waitForResultCard(), "识曲没有出结果卡")
        XCTAssertTrue(waitForStatusTitle(RecognizeUITests.resultTitle),
                      "结果态标题不对：\(element("recognize.status.title").label)")

        let historyRow = reveal("recognize.history.row.0")
        XCTAssertTrue(historyRow.waitForExistence(timeout: 10), "结果后「最近识过」没有新记录")
        XCTAssertEqual(titlePart(of: historyRow.label), "Demo 识曲 原唱",
                       "历史第 1 行应是刚识别的主结果，实际：\(historyRow.label)")
        // M8-6 T1：最近识过复用标准 SongRow，总高 80（旧版基准）。
        XCTAssertEqual(historyRow.frame.height, 80, accuracy: 1,
                       "最近识过标准行总高应为 80，实际 \(historyRow.frame.height)")
        XCTAssertFalse(element("recognize.history.empty").exists, "有历史时不应显示空态")
        attachScreen("识曲-历史")

        // 点历史行：P6 起播后自动打开播放页；队列 = 历史整列；当前项 = 所点行
        tapElement("recognize.history.row.0")
        settle(0.6)
        XCTAssertTrue(app.buttons["player.close"].waitForExistence(timeout: 8),
                      "点历史行应自动打开播放页（P6）")
        openPlayer()
        let playerTitle = element("player.title")
        XCTAssertTrue(playerTitle.waitForExistence(timeout: 8), "播放页没有标题")
        XCTAssertTrue(waitUntil(timeout: 12) { playerTitle.exists && playerTitle.label == "Demo 识曲 原唱" },
                      "点历史行后播放页当前曲应为刚识别的主结果，实际：\(playerTitle.label)")
        openQueue()
        assertQueue(expected: 1, origin: "来自识曲", currentIndex: 0,
                    currentTitle: "Demo 识曲 原唱", firstTitle: "Demo 识曲 原唱",
                    lastTitle: "Demo 识曲 原唱")
        closeQueue()
        closePlayer()
        scrollToTop()
        XCTAssertTrue(reveal("recognize.result.card").waitForExistence(timeout: 8),
                      "关闭播放页后结果卡应保留")

        // 设置 → 数据 → 清空识曲历史 → 回识曲页：空态 + 3 条提示；结果卡仍在（leave 只停聆听/辨认）
        let settingsTab = app.buttons["tab.settings"]
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 8), "没有设置 Tab")
        settingsTab.tap()
        XCTAssertTrue(element("screen.settings").waitForExistence(timeout: 10), "设置页没打开")
        let count = reveal("settings.data.recognizeCount", maxSwipes: 18)
        XCTAssertTrue(count.waitForExistence(timeout: 10), "设置页找不到识曲历史条数")
        XCTAssertTrue(waitUntil(timeout: 10) { count.exists && count.label == "1 首" },
                      "识别成功应写 1 条历史到 LibraryStore，实际：\(count.exists ? count.label : "不存在")")
        tapElement("settings.data.clearRecognize", maxSwipes: 18)
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 6), "清空识曲历史没有系统确认弹窗（U70）")
        XCTAssertTrue(alert.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "识曲历史")).firstMatch.exists,
            "系统确认标题没写清对象（识曲历史）")
        let confirmButton = alert.buttons["确认清空"].firstMatch
        XCTAssertTrue(confirmButton.waitForExistence(timeout: 4), "系统确认缺少「确认清空」按钮")
        confirmButton.tap()
        XCTAssertTrue(waitUntil(timeout: 12) { self.element("settings.data.recognizeCount").label == "0 首" },
                      "清空后识曲历史条数没归零：\(element("settings.data.recognizeCount").label)")

        let recognizeTab = app.buttons["tab.recognize"]
        XCTAssertTrue(recognizeTab.waitForExistence(timeout: 8), "没有识别 Tab")
        recognizeTab.tap()
        XCTAssertTrue(app.staticTexts["screen.recognize"].waitForExistence(timeout: 10),
                      "清空后回识曲页没打开")
        XCTAssertTrue(reveal("recognize.result.card").waitForExistence(timeout: 8),
                      "切去设置再回来，结果卡应保留（leave 只停聆听/辨认）")
        let empty = reveal("recognize.history.empty")
        XCTAssertTrue(empty.waitForExistence(timeout: 10), "清空历史后「最近识过」应显示空态")
        XCTAssertTrue(waitForText(containing: "第一次用？", timeout: 6), "空态缺少引导标题")
        XCTAssertTrue(hasText(containing: "外放不用开到最大"), "空态缺少提示 1")
        XCTAssertTrue(hasText(containing: "一米内，别用手挡住麦克风"), "空态缺少提示 2")
        XCTAssertTrue(hasText(containing: "环境太吵就换个地方"), "空态缺少提示 3")
        XCTAssertFalse(element("recognize.history.row.0").exists, "清空后历史行不应存在")
    }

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
