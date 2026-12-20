import XCTest
import CoreGraphics

/// M7-S2 心动模式 UI 判据（离线 demo：`JZ_DEMO=1` + `JZ_HEARTBEAT_FAST=1`）。
///
/// 场景 / 夹具表见 `ios-v3/App/DemoHeartbeat.swift`；标识与文案见 `docs/dev/v3-M7-plan.md` §8.3。
/// 口径（T1 / T10 / T11）：
/// - 进入心动保留当前曲（demo 队列首曲「晴天」）；首推荐在 next / 点 upcoming 时消费（append 到队尾并跳新尾）；
/// - seeded：首推荐 `Demo 心动 001`（理由「你下载过 Demo 歌手 1 的歌」）、次推荐 `Demo 心动 002`
///   （理由「你收藏过 Demo 歌手 2」）、第 3 首（wantOld）`Demo 心动 003`；
/// - cold：信号全空 → 真实 demo 热榜 → 首推荐 `Demo 热歌 001`（「热歌榜第 1 名」）；
/// - fail：无候选 → 回列表顺序 + `player.heartbeat.notice`，不无限转圈、到队尾不回绕；
/// - 每个用例独立 launch；`JZ_HEARTBEAT_RESET=1`（仅 demo 测试钩子）启动时经真实端口清空不感兴趣
///   并把播放模式复位为列表循环，避免跨用例残留；`tearDown` 再以该开关启动一次后退出，
///   避免影响后续 Player / Recognize / Settings 套件。
final class HeartbeatUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["JZ_DEMO"] = "1"
        app.launchEnvironment["JZ_SKIP_SPLASH"] = "1"
        app.launchEnvironment["JZ_HEARTBEAT_FAST"] = "1"
        app.launchEnvironment["JZ_HEARTBEAT_RESET"] = "1"
    }

    override func tearDown() {
        if let running = app, running.state == .runningForeground {
            // 清理演示状态：不带场景变量重启一次（RESET=1：清不感兴趣 + 模式回列表循环），再退出。
            running.terminate()
            running.launchEnvironment["JZ_DEMO"] = "1"
            running.launchEnvironment["JZ_SKIP_SPLASH"] = "1"
            running.launchEnvironment["JZ_HEARTBEAT_RESET"] = "1"
            running.launchEnvironment["JZ_HEARTBEAT_FAST"] = "1"
            running.launch()
            _ = running.buttons["player.mini"].waitForExistence(timeout: 15)
            running.terminate()
        }
        app = nil
        super.tearDown()
    }

    // MARK: - 1. 切心动：模式 + 理由条 + 不感兴趣；next 出首推荐下载理由（S2-1 / S2-3）

    func testSwitchToHeartbeatShowsReasonAndMode() {
        launch()
        openPlayer()
        cycleMode(to: "心动模式")
        XCTAssertEqual(modeLabel(), "播放模式：心动模式", "顶栏模式未切到心动：\(modeLabel())")

        let strip = element("player.heartbeat.strip")
        XCTAssertTrue(strip.waitForExistence(timeout: 8), "心动模式没有理由条 player.heartbeat.strip")
        let reason = element("player.heartbeat.reason")
        XCTAssertTrue(reason.waitForExistence(timeout: 8), "心动模式没有理由文本 player.heartbeat.reason")
        XCTAssertTrue(waitUntil(timeout: 8) { reason.exists && !reason.label.isEmpty },
                      "理由文本为空")
        let dislike = app.buttons["player.heartbeat.dislike"]
        XCTAssertTrue(dislike.waitForExistence(timeout: 5), "心动模式缺少不感兴趣按钮 player.heartbeat.dislike")
        XCTAssertEqual(dislike.label, "不感兴趣", "不感兴趣按钮无障碍标签不对：\(dislike.label)")
        attachScreen("心动-切入模式")

        // T1：进入心动保留当前曲（不自动切歌）；点一次 next 才消费首推荐（append 到队尾并跳新尾）。
        XCTAssertEqual(currentTitle(), "晴天", "进入心动应保留当前曲，不应自动切歌：\(currentTitle())")
        XCTAssertFalse(app.buttons["player.prev"].isEnabled,
                       "心动模式队列首曲（index 0）无上一首：player.prev 应禁用")
        tapNext()
        XCTAssertTrue(waitForCurrentTitle("Demo 心动 001"),
                      "首推荐应为 Demo 心动 001，实际：\(currentTitle())")
        XCTAssertTrue(waitForLabel(reason, equalTo: "你下载过 Demo 歌手 1 的歌", timeout: 15),
                      "首推荐理由应为下载理由，实际：\(reason.label)")
        XCTAssertEqual(modeLabel(), "播放模式：心动模式", "消费首推荐后模式不应变化")
        attachScreen("心动-首推荐理由")
    }

    // MARK: - 2. next 消费 upcoming + 理由更新 + 队列只追加（S2-3 / S2-6 / S2-7）

    func testNextConsumesUpcomingAndReasonChanges() {
        launch()
        openPlayer()
        cycleMode(to: "心动模式")
        tapNext()
        XCTAssertTrue(waitForCurrentTitle("Demo 心动 001"),
                      "首推荐应为 Demo 心动 001，实际：\(currentTitle())")
        let reason = element("player.heartbeat.reason")
        XCTAssertTrue(waitForLabel(reason, equalTo: "你下载过 Demo 歌手 1 的歌", timeout: 15),
                      "首推荐理由应为下载理由，实际：\(reason.label)")
        let firstReason = reason.label

        // 队列：旧前缀 3 首不变 + 队尾追加 001；upcoming 首条 = 002（收藏理由）。
        openQueue()
        XCTAssertTrue(element("sheet.queue.upcoming").waitForExistence(timeout: 10),
                      "心动队列缺少「即将播放」段 sheet.queue.upcoming")
        XCTAssertEqual(element("sheet.queue.upcoming").label, "即将播放 · 心动模式",
                       "upcoming 段标题不对：\(element("sheet.queue.upcoming").label)")
        XCTAssertTrue(waitForUpcomingRow(0, contains: "Demo 心动 002"),
                      "upcoming 首行应为 Demo 心动 002，实际：\(upcomingRowLabels())")
        XCTAssertTrue(element("sheet.queue.upcoming.row.0").label.contains("你收藏过 Demo 歌手 2"),
                      "upcoming 首行理由应为收藏理由，实际：\(element("sheet.queue.upcoming.row.0").label)")
        assertQueueRow(0, contains: "晴天")
        assertQueueRow(1, contains: "稻香")
        assertQueueRow(2, contains: "七里香")
        assertQueueRow(3, contains: "Demo 心动 001")
        closeQueue()

        // next：消费 upcoming 首条 002 → 当前曲/理由更新；队尾追加 002（旧前缀逐项不变）。
        tapNext()
        XCTAssertTrue(waitForCurrentTitle("Demo 心动 002", timeout: 20),
                      "第二次 next 应切到 Demo 心动 002，实际：\(currentTitle())")
        XCTAssertTrue(waitForLabel(reason, equalTo: "你收藏过 Demo 歌手 2", timeout: 15),
                      "第二首理由应为收藏理由，实际：\(reason.label)")
        XCTAssertNotEqual(reason.label, firstReason, "理由未随曲目更新（仍是：\(reason.label)）")
        attachScreen("心动-第二首理由")

        openQueue()
        assertQueueRow(0, contains: "晴天")
        assertQueueRow(1, contains: "稻香")
        assertQueueRow(2, contains: "七里香")
        assertQueueRow(3, contains: "Demo 心动 001")
        assertQueueRow(4, contains: "Demo 心动 002")
        closeQueue()

        // 上一首按列表回退（T1：hasPrevious 保持 index>0；心跳队列回到已播的 001）。
        let prev = app.buttons["player.prev"]
        XCTAssertTrue(prev.waitForExistence(timeout: 5), "没有上一首按钮 player.prev")
        XCTAssertTrue(prev.isEnabled, "当前 index>0 时 player.prev 应可用")
        prev.tap()
        XCTAssertTrue(waitForCurrentTitle("Demo 心动 001", timeout: 20),
                      "上一首应回到队列里的 Demo 心动 001，实际：\(currentTitle())")
        XCTAssertEqual(element("player.title").label, "Demo 心动 001", "上一首后当前曲不对")
    }

    // MARK: - 3. 队列「即将播放」：段/行/理由可查 + 点播切当前曲（S2-7 / T11）

    func testQueueShowsUpcomingAndPlayNow() {
        launch()
        openPlayer()
        cycleMode(to: "心动模式")
        XCTAssertEqual(currentTitle(), "晴天", "进入心动应保留当前曲")

        openQueue()
        XCTAssertTrue(element("sheet.queue.upcoming").waitForExistence(timeout: 10),
                      "心动队列缺少「即将播放」段 sheet.queue.upcoming")
        XCTAssertTrue(waitForUpcomingRow(0, contains: "Demo 心动 001"),
                      "upcoming 首行应为 Demo 心动 001，实际：\(upcomingRowLabels())")
        XCTAssertTrue(element("sheet.queue.upcoming.row.0").label.contains("你下载过 Demo 歌手 1 的歌"),
                      "upcoming 首行理由应为下载理由，实际：\(element("sheet.queue.upcoming.row.0").label)")
        XCTAssertTrue(waitForUpcomingRow(1, contains: "Demo 心动 002"),
                      "upcoming 次行应为 Demo 心动 002，实际：\(upcomingRowLabels())")
        XCTAssertTrue(element("sheet.queue.upcoming.row.1").label.contains("你收藏过 Demo 歌手 2"),
                      "upcoming 次行理由应为收藏理由，实际：\(element("sheet.queue.upcoming.row.1").label)")
        let play = app.buttons["sheet.queue.upcoming.play.0"]
        let dislike = app.buttons["sheet.queue.upcoming.dislike.0"]
        XCTAssertTrue(play.waitForExistence(timeout: 5), "upcoming 行缺少播放按钮 sheet.queue.upcoming.play.0")
        XCTAssertTrue(dislike.waitForExistence(timeout: 5),
                      "upcoming 行缺少不感兴趣按钮 sheet.queue.upcoming.dislike.0")
        XCTAssertEqual(play.label, "播放", "upcoming 播放按钮文案不对：\(play.label)")
        XCTAssertTrue(dislike.label.contains("不感兴趣：Demo 心动 001"),
                      "upcoming ✕ 无障碍标签不对：\(dislike.label)")
        attachScreen("心动-队列即将播放")

        // 点 upcoming 播放：当前曲切到 001（append 到队尾），弹层自动关闭。
        play.tap()
        XCTAssertTrue(waitForDisappear("sheet.queue"), "点 upcoming 播放后队列弹层应关闭")
        XCTAssertTrue(waitForCurrentTitle("Demo 心动 001", timeout: 20),
                      "点 upcoming 播放后当前曲应为 Demo 心动 001，实际：\(currentTitle())")
        XCTAssertTrue(waitForLabel(element("player.heartbeat.reason"),
                                   equalTo: "你下载过 Demo 歌手 1 的歌", timeout: 15),
                      "点播后理由应为下载理由，实际：\(element("player.heartbeat.reason").label)")

        openQueue()
        assertQueueRow(0, contains: "晴天")
        assertQueueRow(1, contains: "稻香")
        assertQueueRow(2, contains: "七里香")
        assertQueueRow(3, contains: "Demo 心动 001")
        XCTAssertTrue(waitForUpcomingRow(0, contains: "Demo 心动 002"),
                      "001 已进队列，upcoming 首行应为 002，实际：\(upcomingRowLabels())")
        closeQueue()
    }

    // MARK: - 4. upcoming ✕：只移出 upcoming，不打断当前曲、不关弹层（S2-5 / T11）

    func testQueueUpcomingDislikeRemovesRowWithoutInterruptingCurrent() {
        launch()
        openPlayer()
        cycleMode(to: "心动模式")
        XCTAssertEqual(currentTitle(), "晴天", "进入心动应保留当前曲")

        openQueue()
        XCTAssertTrue(element("sheet.queue.upcoming").waitForExistence(timeout: 10),
                      "心动队列缺少「即将播放」段 sheet.queue.upcoming")
        XCTAssertTrue(waitForUpcomingRow(0, contains: "Demo 心动 001"),
                      "upcoming 首行应为 Demo 心动 001，实际：\(upcomingRowLabels())")
        let dislike = app.buttons["sheet.queue.upcoming.dislike.0"]
        XCTAssertTrue(dislike.waitForExistence(timeout: 5),
                      "upcoming 行缺少不感兴趣按钮 sheet.queue.upcoming.dislike.0")
        XCTAssertTrue(dislike.label.contains("不感兴趣：Demo 心动 001"),
                      "upcoming ✕ 无障碍标签不对：\(dislike.label)")
        attachScreen("心动-队列upcoming-移出前")
        dislike.tap()

        // 被点的 001 从 upcoming 消失（可能立即补位）；弹层不关。
        XCTAssertTrue(waitUntil(timeout: 15) {
            !self.upcomingRowLabels().contains { $0.contains("Demo 心动 001") }
        }, "点 upcoming ✕ 后 Demo 心动 001 仍在 upcoming：\(upcomingRowLabels())")
        XCTAssertTrue(waitForUpcomingRow(0, contains: "Demo 心动 002"),
                      "移出 001 后 upcoming 首行应补位为 002，实际：\(upcomingRowLabels())")
        XCTAssertTrue(element("sheet.queue").exists, "upcoming ✕ 不应关闭队列弹层")
        attachScreen("心动-队列upcoming-移出后")
        closeQueue()
        // 关弹层后验当前曲未被打断（弹层下方的播放页元素在弹层展示时可能不在 AX 树，故关闭后再断言）。
        XCTAssertEqual(currentTitle(), "晴天", "upcoming ✕ 不应打断当前曲")
        XCTAssertNotEqual(element("player.heartbeat.reason").label, "你下载过 Demo 歌手 1 的歌",
                          "当前曲仍是 晴天，理由不应变成已移出 upcoming 的 001")
    }

    // MARK: - 5. 更多菜单「不感兴趣」仅心动出现；点击换曲；切回列表循环消失（S2-5 / FR-PLAY-017）

    func testMoreMenuDislikeOnlyInHeartbeat() {
        launch()
        openPlayer()
        cycleMode(to: "列表循环")
        openMore()
        XCTAssertFalse(element("sheet.more.dislike").waitForExistence(timeout: 1.5),
                       "非心动模式更多菜单不应出现不感兴趣 sheet.more.dislike")
        closeMore()

        cycleMode(to: "心动模式")
        XCTAssertTrue(element("player.heartbeat.strip").waitForExistence(timeout: 8),
                      "心动模式没有理由条")
        XCTAssertEqual(currentTitle(), "晴天", "进入心动应保留当前曲")
        openMore()
        let moreDislike = app.buttons["sheet.more.dislike"]
        XCTAssertTrue(moreDislike.waitForExistence(timeout: 8),
                      "心动模式更多菜单缺少不感兴趣 sheet.more.dislike")
        XCTAssertEqual(moreDislike.label, "不感兴趣", "更多菜单不感兴趣文案不对：\(moreDislike.label)")
        XCTAssertTrue(hasText(containing: "不感兴趣"), "更多菜单没有可见文案「不感兴趣」")
        attachScreen("心动-更多菜单不感兴趣")
        moreDislike.tap()
        XCTAssertTrue(waitForDisappear("sheet.more"), "点不感兴趣后更多菜单应关闭")
        XCTAssertTrue(waitForCurrentTitle("Demo 心动 001", timeout: 20),
                      "更多菜单不感兴趣后应换到 Demo 心动 001，实际：\(currentTitle())")
        XCTAssertTrue(waitForLabel(element("player.heartbeat.reason"),
                                   equalTo: "你下载过 Demo 歌手 1 的歌", timeout: 15),
                      "更多菜单不感兴趣后理由应为下载理由，实际：\(element("player.heartbeat.reason").label)")

        // 切回列表循环：不感兴趣应从更多菜单消失（仅心动出现）。
        cycleMode(to: "列表循环")
        openMore()
        XCTAssertFalse(element("sheet.more.dislike").waitForExistence(timeout: 1.5),
                       "切回列表循环后更多菜单不应出现不感兴趣 sheet.more.dislike")
        closeMore()
    }

    // MARK: - 6. 冷启动：热榜理由「热歌榜第 1 名」+ upcoming 理由同源（S2-8）

    func testColdStartShowsHotReason() {
        launch(extra: ["JZ_HEARTBEAT_SIGNALS": "cold"])
        openPlayer()
        cycleMode(to: "心动模式")
        XCTAssertEqual(currentTitle(), "晴天", "进入心动应保留当前曲")
        tapNext()
        XCTAssertTrue(waitForCurrentTitle("Demo 热歌 001", timeout: 25),
                      "冷启动首推荐应为热榜第 1 名 Demo 热歌 001，实际：\(currentTitle())")
        let reason = element("player.heartbeat.reason")
        XCTAssertTrue(waitForLabel(reason, equalTo: "热歌榜第 1 名", timeout: 15),
                      "冷启动理由应为「热歌榜第 1 名」，实际：\(reason.label)")
        attachScreen("心动-冷启动热榜理由")

        openQueue()
        XCTAssertTrue(element("sheet.queue.upcoming").waitForExistence(timeout: 10),
                      "冷启动队列缺少「即将播放」段 sheet.queue.upcoming")
        XCTAssertTrue(waitForUpcomingRow(0, contains: "Demo 热歌"),
                      "冷启动 upcoming 首行应为热歌，实际：\(upcomingRowLabels())")
        XCTAssertTrue(element("sheet.queue.upcoming.row.0").label.contains("热歌榜第"),
                      "冷启动 upcoming 理由应含「热歌榜第」，实际：\(element("sheet.queue.upcoming.row.0").label)")
        closeQueue()
    }

    // MARK: - 7. 规划失败：提示 + 回列表顺序 + 不无限转圈 + 队尾不回绕（S2-6 / T11）

    func testPlanFailureShowsNoticeWithoutSpinning() {
        launch(extra: ["JZ_HEARTBEAT_PLAN": "fail"])
        openPlayer()
        cycleMode(to: "心动模式")
        XCTAssertEqual(currentTitle(), "晴天", "进入心动应保留当前曲")

        let notice = element("player.heartbeat.notice")
        let planning = element("player.heartbeat.planning")

        tapNext()
        XCTAssertTrue(waitForCurrentTitle("稻香", timeout: 25),
                      "降级应回列表顺序到下一首（稻香），实际：\(currentTitle())")
        XCTAssertTrue(notice.waitForExistence(timeout: 15), "降级后没有提示 player.heartbeat.notice")
        XCTAssertTrue(waitUntil(timeout: 12) { notice.exists && notice.label == "暂无新歌，先按列表继续" },
                      "降级提示应为「暂无新歌，先按列表继续」，实际：\(notice.exists ? notice.label : "不存在")")
        XCTAssertTrue(waitUntil(timeout: 12) { !planning.exists },
                      "规划中指示应消失（不能无限转圈）")
        settle(0.4)
        XCTAssertFalse(planning.exists, "降级到稻香后不应残留规划中指示")
        attachScreen("心动-规划失败提示")

        // 再点 next：回列表顺序到 七里香（队尾）；提示仍在、最终无 spinner、next 禁用（末尾停住不回绕）。
        tapNext()
        XCTAssertTrue(waitForCurrentTitle("七里香", timeout: 25),
                      "第二次降级应回列表顺序到 七里香，实际：\(currentTitle())")
        settle(0.6) // 让 trackStarted 的延迟规划先启动/收尾
        XCTAssertTrue(waitUntil(timeout: 12) {
            !planning.exists && !self.app.buttons["player.next"].isEnabled
        }, "到队尾后应无规划中指示且 next 禁用（不回绕）；planning=\(planning.exists) nextEnabled=\(app.buttons["player.next"].isEnabled)")
        settle(0.4)
        XCTAssertFalse(planning.exists, "到队尾后规划中指示应消失（不能无限转圈）")
        XCTAssertTrue(notice.exists && !notice.label.isEmpty, "降级提示不应在切歌瞬间消失")
        XCTAssertEqual(currentTitle(), "七里香", "到队尾不得回绕")
        XCTAssertFalse(app.buttons["player.next"].isEnabled,
                       "到队尾且无下一首时 player.next 应禁用（末尾停住、不回绕）")
        attachScreen("心动-队尾停住")
    }

    // MARK: - 8. 不感兴趣计数 → 重启保留 → 设置页计数/恢复 → 0 首（S2-5 / T10 / R13）

    func testDislikeCountRestoreAndModePersistence() {
        launch()
        openPlayer()
        cycleMode(to: "心动模式")

        // 对种子曲（晴天）不感兴趣：计数 +1，并切到首推荐 001（下载理由）。
        let dislike = app.buttons["player.heartbeat.dislike"]
        XCTAssertTrue(dislike.waitForExistence(timeout: 8), "缺少不感兴趣按钮 player.heartbeat.dislike")
        dislike.tap()
        XCTAssertTrue(waitForCurrentTitle("Demo 心动 001", timeout: 20),
                      "对当前曲不感兴趣后应换到 Demo 心动 001，实际：\(currentTitle())")
        XCTAssertTrue(waitForLabel(element("player.heartbeat.reason"),
                                   equalTo: "你下载过 Demo 歌手 1 的歌", timeout: 15),
                      "不感兴趣后理由应为下载理由，实际：\(element("player.heartbeat.reason").label)")

        // 再对 001 不感兴趣：计数 +1，切到 002（收藏理由）。
        dislike.tap()
        XCTAssertTrue(waitForCurrentTitle("Demo 心动 002", timeout: 20),
                      "对 001 不感兴趣后应换到 Demo 心动 002，实际：\(currentTitle())")
        XCTAssertTrue(waitForLabel(element("player.heartbeat.reason"),
                                   equalTo: "你收藏过 Demo 歌手 2", timeout: 15),
                      "第二首理由应为收藏理由，实际：\(element("player.heartbeat.reason").label)")
        attachScreen("心动-两次不感兴趣")

        closePlayer()
        XCTAssertTrue(waitForDisappear("player.close"), "播放页没关掉")

        // 杀进程重开（不带 RESET）：不感兴趣 2 首 + 心动模式均保留。
        app.terminate()
        app.launchEnvironment["JZ_HEARTBEAT_RESET"] = "0"
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "重启后 App 没在前台")
        openPlayer()
        XCTAssertTrue(app.buttons["player.mode"].waitForExistence(timeout: 10), "重启后播放页没有模式按钮")
        XCTAssertEqual(modeLabel(), "播放模式：心动模式", "重启后播放模式应保留心动（R13）：\(modeLabel())")
        XCTAssertTrue(element("player.heartbeat.strip").waitForExistence(timeout: 8),
                      "重启后心动模式没有理由条")
        closePlayer()
        XCTAssertTrue(waitForDisappear("player.close"), "播放页没关掉")

        openSettings()
        let count = revealSettings("settings.heartbeat.dislikedCount")
        XCTAssertTrue(count.waitForExistence(timeout: 8), "设置页缺少不感兴趣计数 settings.heartbeat.dislikedCount")
        XCTAssertTrue(waitUntil(timeout: 8) {
            self.app.staticTexts["settings.heartbeat.dislikedCount"].label == "2 首"
        }, "重启后不感兴趣计数应为「2 首」，实际：\(app.staticTexts["settings.heartbeat.dislikedCount"].label)")
        _ = revealSettings("settings.heartbeat.restore")
        XCTAssertTrue(restoreEnabled(), "计数非 0 时恢复按钮应可用")
        attachScreen("设置-心动-重启后2首")

        // 一键恢复：计数 → 0 首 + 按钮 disabled。
        let restore = app.buttons.matching(identifier: "settings.heartbeat.restore").firstMatch
        XCTAssertTrue(restore.waitForExistence(timeout: 5), "缺少恢复按钮 settings.heartbeat.restore")
        restore.tap()
        XCTAssertTrue(waitUntil(timeout: 8) {
            self.app.staticTexts["settings.heartbeat.dislikedCount"].label == "0 首"
        }, "恢复后不感兴趣计数应为「0 首」，实际：\(app.staticTexts["settings.heartbeat.dislikedCount"].label)")
        XCTAssertTrue(waitUntil(timeout: 5) { !self.restoreEnabled() }, "恢复后恢复按钮应 disabled")
        attachScreen("设置-心动-恢复后0首")
    }

    // MARK: - 启动 / 导航

    private func launch(extra: [String: String] = [:]) {
        for (key, value) in extra {
            app.launchEnvironment[key] = value
        }
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "App 没在前台启动")
        XCTAssertTrue(app.buttons["tab.discover"].waitForExistence(timeout: 15), "五 Tab 没出现")
    }

    private func openPlayer() {
        if app.buttons["player.close"].exists { return }
        let mini = app.buttons["player.mini"]
        XCTAssertTrue(mini.waitForExistence(timeout: 20), "演示迷你播放条没出现")
        mini.tap()
        if !app.buttons["player.close"].waitForExistence(timeout: 6) {
            mini.tap()
        }
        XCTAssertTrue(app.buttons["player.close"].waitForExistence(timeout: 8), "播放页没打开")
        XCTAssertTrue(element("player.title").waitForExistence(timeout: 8), "播放页没有标题 player.title")
    }

    private func closePlayer() {
        let close = app.buttons["player.close"]
        if close.exists {
            close.tap()
            _ = waitUntil(timeout: 8) { !close.exists }
            settle(0.3)
        }
    }

    private func openSettings() {
        let tab = app.buttons["tab.settings"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10), "没有设置 Tab")
        tab.tap()
        XCTAssertTrue(element("screen.settings").waitForExistence(timeout: 10), "设置页没打开")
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

    private func openMore() {
        let button = app.buttons["player.more"]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "播放页没有更多按钮 player.more")
        button.tap()
        XCTAssertTrue(element("sheet.more").waitForExistence(timeout: 10), "更多弹层没打开")
    }

    private func closeMore() {
        let close = app.buttons["sheet.more.close"]
        if close.exists {
            close.tap()
            _ = waitUntil(timeout: 8) { !self.element("sheet.more").exists }
            settle(0.3)
        }
    }

    // MARK: - 播放页断言

    private func modeLabel() -> String {
        let button = app.buttons["player.mode"]
        return button.exists ? button.label : ""
    }

    /// 点 `player.mode` 直到切到目标模式（列表循环 → 随机 → 心动；任意起点最多 4 次）。
    private func cycleMode(to modeName: String) {
        let target = "播放模式：\(modeName)"
        let button = app.buttons["player.mode"]
        XCTAssertTrue(button.waitForExistence(timeout: 8), "播放页没有模式按钮 player.mode")
        for _ in 0..<4 {
            if button.exists, button.label == target { return }
            button.tap()
            _ = waitUntil(timeout: 2.5) { self.app.buttons["player.mode"].label == target }
        }
        XCTAssertEqual(modeLabel(), target, "切不到播放模式「\(modeName)」，当前：\(modeLabel())")
    }

    private func tapNext() {
        let next = app.buttons["player.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 5), "没有下一首按钮 player.next")
        XCTAssertTrue(next.isEnabled, "下一首按钮被禁用，无法触发心动接续")
        next.tap()
        settle(0.2)
    }

    private func currentTitle() -> String {
        let title = element("player.title")
        return title.exists ? title.label : ""
    }

    private func waitForCurrentTitle(_ expected: String, timeout: TimeInterval = 15) -> Bool {
        waitUntil(timeout: timeout) {
            let title = self.element("player.title")
            return title.exists && title.label == expected
        }
    }

    // MARK: - 队列断言

    private func upcomingRowLabels(maxCount: Int = 6) -> [String] {
        var labels: [String] = []
        for index in 0..<maxCount {
            let row = element("sheet.queue.upcoming.row.\(index)")
            if row.exists { labels.append(row.label) }
        }
        return labels
    }

    private func waitForUpcomingRow(_ index: Int, contains text: String,
                                    timeout: TimeInterval = 15) -> Bool {
        waitUntil(timeout: timeout) {
            let row = self.element("sheet.queue.upcoming.row.\(index)")
            return row.exists && row.label.contains(text)
        }
    }

    private func assertQueueRow(_ index: Int, contains text: String,
                                file: StaticString = #filePath, line: UInt = #line) {
        var row = element("sheet.queue.row.\(index)")
        if !row.waitForExistence(timeout: 1.5) {
            for _ in 0..<5 where !row.exists {
                app.swipeUp()
                settle(0.3)
            }
        }
        row = element("sheet.queue.row.\(index)")
        XCTAssertTrue(row.exists, "队列缺少第 \(index) 行（期望含「\(text)」）", file: file, line: line)
        if row.exists {
            XCTAssertTrue(row.label.contains(text),
                          "队列第 \(index) 行应含「\(text)」，实际「\(row.label)」", file: file, line: line)
        }
    }

    // MARK: - 设置页断言

    private func revealSettings(_ identifier: String, maxSwipes: Int = 16) -> XCUIElement {
        let target = element(identifier)
        var swipes = 0
        while swipes < maxSwipes {
            if target.exists {
                let frame = target.frame
                if frame.width > 0, frame.height > 0 {
                    if frame.midY >= app.frame.minY + 96, frame.midY <= app.frame.maxY - 170 {
                        return target
                    }
                    if frame.midY < app.frame.minY + 96 {
                        dragSettings(up: false)
                        swipes += 1
                        continue
                    }
                }
            }
            dragSettings(up: true)
            swipes += 1
        }
        return target
    }

    private func dragSettings(up: Bool) {
        let fromY: CGFloat = up ? 0.68 : 0.32
        let toY: CGFloat = up ? 0.32 : 0.68
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: fromY))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: toY))
        start.press(forDuration: 0.05, thenDragTo: end)
        settle(0.4)
    }

    private func restoreEnabled() -> Bool {
        let button = app.buttons.matching(identifier: "settings.heartbeat.restore").firstMatch
        if button.exists { return button.isEnabled }
        return element("settings.heartbeat.restore").isEnabled
    }

    // MARK: - 通用

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func hasText(containing text: String) -> Bool {
        let predicate = NSPredicate(format: "label CONTAINS %@", text)
        return app.descendants(matching: .any).matching(predicate).count > 0
    }

    private func waitForDisappear(_ identifier: String, timeout: TimeInterval = 8) -> Bool {
        waitUntil(timeout: timeout) { !self.element(identifier).exists }
    }

    private func waitForLabel(_ target: XCUIElement, equalTo expected: String,
                              timeout: TimeInterval = 10) -> Bool {
        waitUntil(timeout: timeout) { target.exists && target.label == expected }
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
