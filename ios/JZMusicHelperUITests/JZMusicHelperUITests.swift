import XCTest

/// 模拟器上的「用户完整走一遍」：启动、五个 Tab、滚动、搜索（联想/空态/结果）、
/// 播放/暂停/下一首/队列/歌词、收藏往返、设置主题与开关、快速切 Tab、侧边栏、
/// 迷你播放条、后台恢复。每步截图。
///
/// 判据原则（2026-12-11 补强）：
/// - 每条用例必须断言**用户看得见的结果**，不能只断言「App 没崩」；
/// - 拿不到结果就是失败，不是跳过：`XCTSkip` 只用于「控件根本不存在」这种 App 自身的缺陷，
///   而它同样会被闸判成不过（见 `tools/ios/uitest_gate.py`：0 跳过才放行）。
///
/// 定位优先用 accessibilityIdentifier，文案兜底——改文案不该把走查弄挂。
final class JZMusicHelperUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    // MARK: - 01 启动 + 五 Tab（I01 / I02 / I16）

    func test01LaunchAndAllTabs() throws {
        let app = launchApp()
        let discover = tab(app, "tab-discover", "发现")
        XCTAssertTrue(discover.waitForExistence(timeout: 25), "启动 25 秒内没看到 TabBar")
        XCTAssertTrue(discover.isSelected, "启动后默认 Tab 不是「发现」")
        shot(app, "01-launch")

        for (name, id) in [("收藏", "tab-favorites"), ("识曲", "tab-recognize"),
                           ("下载", "tab-downloads"), ("设置", "tab-settings"),
                           ("发现", "tab-discover")] {
            let button = tab(app, id, name)
            XCTAssertTrue(button.waitForExistence(timeout: 8), "找不到 Tab \(name)")
            tapElement(button)
            sleep(1)
            XCTAssertTrue(button.isSelected, "点了「\(name)」Tab，但选中态没切过去")
            shot(app, "02-tab-\(id)")
        }
        XCTAssertEqual(app.state, .runningForeground, "切完五个 Tab 后 App 没在前台")
    }

    // MARK: - 02 每个 Tab 滚动（I02 / I17）

    func test02ScrollEveryTab() throws {
        let app = launchApp()
        let discover = tab(app, "tab-discover", "发现")
        XCTAssertTrue(discover.waitForExistence(timeout: 25), "启动后没看到 TabBar")

        for (name, id) in [("发现", "tab-discover"), ("收藏", "tab-favorites"),
                           ("识曲", "tab-recognize"), ("下载", "tab-downloads"),
                           ("设置", "tab-settings")] {
            let button = tab(app, id, name)
            XCTAssertTrue(button.waitForExistence(timeout: 8), "找不到 Tab \(name)")
            tapElement(button)
            sleep(2)
            app.swipeUp()
            app.swipeUp()
            sleep(1)
            XCTAssertTrue(button.exists, "「\(name)」滚动后 TabBar 不见了")
            XCTAssertTrue(button.isSelected, "「\(name)」滚动后选中态丢了")
            shot(app, "03-scroll-\(id)")
        }
        XCTAssertEqual(app.state, .runningForeground, "滚动后 App 没在前台")
    }

    // MARK: - 03 空结果提示（I12）

    func test03EmptySearch() throws {
        let app = launchApp()
        guard focusSearch(app) else {
            XCTFail("找不到搜索框（发现页搜索入口 / 搜索页输入框都定位不到）")
            return
        }
        app.typeText("晴天")
        submitSearch(app)
        // 先确认有结果，再切到「歌手」范围：没有歌手叫「晴天」→ 必然 0 条。
        // 不能用「乱敲一个关键词」：网易对无匹配关键词会回一批无关热歌（实测 2026-12-11，run 463 截图）。
        guard firstRow(app, startingWith: "晴天") != nil else {
            XCTFail("搜「晴天」没有返回结果")
            return
        }
        let artistScope = app.buttons["歌手"]
        XCTAssertTrue(artistScope.waitForExistence(timeout: 8), "搜索页没有「歌手」范围")
        artistScope.tap()

        let empty = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "没有找到")
        ).firstMatch
        XCTAssertTrue(empty.waitForExistence(timeout: 30),
                      "切到「歌手」范围后 0 条结果，但没出现「没有找到」提示（白屏）")
        shot(app, "04-empty-search")
        XCTAssertTrue(artistScope.exists, "空结果时范围栏不见了（白屏）")
        XCTAssertEqual(app.state, .runningForeground, "空结果把 App 弄没了")
    }

    // MARK: - 04 搜索 → 播放 → 暂停 → 下一首 → 歌词 → 关闭（I03/I04/I05/I06/I14）

    func test04SearchPlayPauseNext() throws {
        let app = launchApp()
        guard focusSearch(app) else {
            XCTFail("找不到搜索框")
            return
        }
        app.typeText("晴")
        sleep(2)
        shot(app, "04b-suggest")
        app.typeText("天")
        submitSearch(app)

        guard let row = firstRow(app, startingWith: "晴天") else {
            XCTFail("搜「晴天」没有返回结果")
            return
        }
        XCTAssertTrue(row.label.range(of: "\\d+:\\d{2}", options: .regularExpression) != nil,
                      "结果行没有时长：\(row.label)")
        let song = row.label.components(separatedBy: "，").first ?? "晴天"
        shot(app, "05-search-results")

        row.tap()
        let title = app.staticTexts["player-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 20), "点了搜索结果，但播放页没打开")
        XCTAssertTrue(waitUntil(20) { !title.label.isEmpty && title.label != "未在播放" },
                      "播放页 20 秒还没显示歌名")
        XCTAssertTrue(title.label.contains(song) || song.contains(title.label),
                      "播放页歌名「\(title.label)」不是点中的《\(song)》（串歌）")

        let artist = app.buttons["player-artist"]
        XCTAssertTrue(artist.waitForExistence(timeout: 10), "播放页没有歌手")
        XCTAssertFalse(artist.label.isEmpty, "播放页歌手是空的")
        shot(app, "06-player")

        // I05：播放/暂停按钮文案必须真的翻转
        let toggle = app.buttons["player-playpause"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10), "播放页没有播放/暂停按钮")
        XCTAssertTrue(waitUntil(20) { toggle.isEnabled }, "播放按钮一直不可点（一直解析中）")
        let before = toggle.label
        let after = before == "暂停" ? "播放" : "暂停"
        tapElement(toggle)
        XCTAssertTrue(waitLabel(toggle, equals: after, timeout: 12),
                      "点了播放/暂停，按钮文案没从「\(before)」变「\(after)」")
        shot(app, "07-paused")
        tapElement(toggle)
        XCTAssertTrue(waitLabel(toggle, equals: before, timeout: 12), "再点一次没回到「\(before)」")

        // I11 + I06：队列面板能打开、当前项有「正在播放」标记；下一首后当前项必须前进
        let queueBefore = currentQueueRowLabel(app, shotName: "08b-queue")
        XCTAssertNotNil(queueBefore, "播放列表没有打开，或里面没有标着「正在播放」的当前项")

        let nextButton = app.buttons["player-next"]
        XCTAssertTrue(nextButton.waitForExistence(timeout: 10), "播放页没有「下一首」按钮")
        tapElement(nextButton)
        sleep(3)
        let queueAfter = currentQueueRowLabel(app, shotName: "08-next")
        XCTAssertNotNil(queueAfter, "点下一首后播放列表打不开了")
        if let before = queueBefore, let after = queueAfter {
            XCTAssertNotEqual(after, before, "点了「下一首」，队列当前项没变（还是 \(before)）")
            // 队列行 label 形如「2 晴天，周杰伦」：去掉序号，取歌名
            let body = after.split(separator: " ", maxSplits: 1).last.map(String.init) ?? after
            let nextSong = body.components(separatedBy: "，").first ?? ""
            if !nextSong.isEmpty {
                XCTAssertTrue(waitUntil(20) { title.exists && title.label.contains(nextSong) },
                              "队列换到《\(nextSong)》了，播放页还停在《\(title.label)》")
            }
        }

        // I14：歌词要么有词，要么给出原因；不许无限转圈
        let lyricsButton = app.buttons["看歌词"]
        if lyricsButton.waitForExistence(timeout: 8) {
            tapElement(lyricsButton)
            let emptyText = app.staticTexts["这首歌还没取到歌词"]
            let loaded = app.staticTexts.matching(
                NSPredicate(format: "label MATCHES %@", "\\d+ 行 · .*")
            ).firstMatch
            XCTAssertTrue(waitUntil(30) { emptyText.exists || loaded.exists },
                          "歌词页 30 秒内既没有歌词、也没有失败原因")
            XCTAssertTrue(waitUntil(10) { !app.staticTexts["正在取歌词…"].exists },
                          "歌词页卡在「正在取歌词…」")
            // 歌词面板是 withAnimation 换的，文字先出现、转场还没走完；等一拍再截，
            // 否则截到的是转场中间帧（底层播放页控件会透出来，看着像 UI 坏）。
            sleep(2)
            shot(app, "08c-lyrics")
            if app.buttons["回到封面"].exists { tapElement(app.buttons["回到封面"]) }
        } else {
            XCTFail("播放页没有「看歌词」按钮")
        }

        closePlayer(app)
        XCTAssertTrue(waitUntil(10) { !title.exists }, "播放页没收起来")
        XCTAssertTrue(tab(app, "tab-discover", "发现").waitForExistence(timeout: 10), "收起播放页后 TabBar 不见了")
        shot(app, "09-player-closed")
        XCTAssertEqual(app.state, .runningForeground, "播放页关闭后 App 没在前台")
    }

    // MARK: - 05 收藏往返（I07）

    func test05FavoriteRoundTrip() throws {
        let app = launchApp()

        // 先记下收藏数（不假设一定是 0），收藏/取消都拿「N 首 · 收藏即得」这个用户可见数字判。
        let favoritesTab = tab(app, "tab-favorites", "收藏")
        XCTAssertTrue(favoritesTab.waitForExistence(timeout: 8), "找不到收藏 Tab")
        tapElement(favoritesTab)
        sleep(2)
        // 收藏为空时页面是空态、没有「N 首 · 收藏即得」这行；按 0 起算。
        let countBefore = favoriteCount(app) ?? 0

        tapElement(tab(app, "tab-discover", "发现"))
        guard focusSearch(app) else {
            XCTFail("找不到搜索框")
            return
        }
        app.typeText("晴天")
        submitSearch(app)

        guard let row = firstHittableRow(app, startingWith: "晴天") else {
            XCTFail("搜「晴天」没有返回结果")
            return
        }
        let song = row.label.components(separatedBy: "，").first ?? "晴天"
        row.tap()

        let fav = app.buttons["player-favorite"]
        XCTAssertTrue(fav.waitForExistence(timeout: 20), "播放页没有收藏按钮")
        // 归零：已经是收藏态就先取消，保证从「未收藏」开始
        if fav.label == "取消收藏" {
            tapElement(fav)
            XCTAssertTrue(waitLabel(fav, equals: "收藏", timeout: 12), "先取消收藏失败")
        }
        tapElement(fav)
        XCTAssertTrue(waitLabel(fav, equals: "取消收藏", timeout: 12),
                      "点收藏后按钮没变成「取消收藏」")
        shot(app, "10-favorited")

        closePlayer(app)
        tapElement(tab(app, "tab-favorites", "收藏"))
        sleep(2)
        XCTAssertEqual(favoriteCount(app), countBefore + 1, "收藏后收藏页数量没 +1")
        // 只认「当前屏幕上能点的」行：切走的搜索页也有同名行，exists 为真但点不到。
        guard let favoriteRow = firstHittableRow(app, startingWith: song) else {
            XCTFail("收藏页里没有刚收藏的《\(song)》")
            return
        }
        shot(app, "11-favorites-tab")

        // 从收藏页点回播放页取消收藏，数量必须回到原值
        favoriteRow.tap()
        let fav2 = app.buttons["player-favorite"]
        XCTAssertTrue(fav2.waitForExistence(timeout: 20), "收藏页点行没打开播放页")
        let favTitle = app.staticTexts["player-title"]
        XCTAssertTrue(favTitle.waitForExistence(timeout: 10), "收藏页点开的播放页没有标题")
        XCTAssertTrue(favTitle.label.contains(song) || song.contains(favTitle.label),
                      "收藏页点开的播放页串歌了：\(favTitle.label)")
        tapElement(fav2)
        XCTAssertTrue(waitLabel(fav2, equals: "收藏", timeout: 12), "取消收藏没生效")
        closePlayer(app)

        tapElement(tab(app, "tab-favorites", "收藏"))
        XCTAssertTrue(waitUntil(12) { (favoriteCount(app) ?? 0) == countBefore },
                      "取消收藏后收藏数没回到 \(countBefore)")
        if countBefore == 0 {
            // 收藏清空后必须是空态，不能留一行「幽灵」；用正向文案判，比「某个元素不存在」可靠
            // （隐藏的搜索页/迷你条都可能带同名元素，反向断言会误报）。
            XCTAssertTrue(app.staticTexts["还没有收藏的歌"].waitForExistence(timeout: 12),
                          "取消收藏后收藏页没有回到空态")
        }
        shot(app, "12-unfavorited")
    }

    // MARK: - 06 设置：外观三态 + 车载开关（I09）

    func test06SettingsAppearance() throws {
        let app = launchApp()
        let settingsTab = tab(app, "tab-settings", "设置")
        XCTAssertTrue(settingsTab.waitForExistence(timeout: 25), "找不到设置 Tab")
        tapElement(settingsTab)
        sleep(2)
        XCTAssertTrue(settingsTab.isSelected, "点设置 Tab 后没切过去")
        shot(app, "13-settings")

        let picker = app.segmentedControls["appearance-picker"].exists
            ? app.segmentedControls["appearance-picker"]
            : app.segmentedControls.firstMatch
        XCTAssertTrue(picker.waitForExistence(timeout: 8), "找不到外观选择器")

        for (title, name) in [("深色", "14-dark"), ("浅色", "15-light"), ("跟随系统", "15-system")] {
            let button = picker.buttons[title]
            XCTAssertTrue(button.exists, "外观选择器没有「\(title)」")
            button.tap()
            sleep(2)
            XCTAssertTrue(button.isSelected, "点了「\(title)」，但外观没有选中它")
            shot(app, name)
        }

        let carToggle = app.switches["车载自动播放"]
        XCTAssertTrue(carToggle.waitForExistence(timeout: 8), "设置页没有「车载自动播放」开关")
        if !carToggle.isHittable { app.swipeUp() }
        XCTAssertTrue(carToggle.isHittable, "「车载自动播放」不在可点区域")
        let before = switchState(carToggle)
        // Form 里开关的可访问元素覆盖整行，点中心会落在标题文字上（不切换）；点右侧才是开关本体。
        carToggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        XCTAssertTrue(waitUntil(8) { switchState(carToggle) != before },
                      "车载开关点了没变化（当前值 \(before)）")
        shot(app, "15b-toggle")
        carToggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        XCTAssertTrue(waitUntil(8) { switchState(carToggle) == before }, "车载开关没切回去")
        XCTAssertEqual(app.state, .runningForeground, "切主题后 App 没在前台")
    }

    // MARK: - 07 快速切 Tab（I10）

    func test07RapidTabSwitches() throws {
        let app = launchApp()
        let discover = tab(app, "tab-discover", "发现")
        XCTAssertTrue(discover.waitForExistence(timeout: 25), "TabBar 没出现")
        let tabs = [("收藏", "tab-favorites"), ("识曲", "tab-recognize"),
                    ("下载", "tab-downloads"), ("设置", "tab-settings"),
                    ("发现", "tab-discover")]
        for _ in 0..<3 {
            for (name, id) in tabs {
                let button = tab(app, id, name)
                XCTAssertTrue(button.exists, "快速切 Tab 时找不到 \(name)")
                tapElement(button)
            }
        }
        sleep(3)
        XCTAssertTrue(app.state == .runningForeground, "快速切 Tab 后 App 没在前台")
        XCTAssertTrue(discover.isSelected, "快速切 Tab 后没停在「发现」")
        XCTAssertTrue(app.buttons["搜索歌曲、歌手、专辑"].waitForExistence(timeout: 10),
                      "快速切 Tab 后发现页内容没回来（白屏）")
        shot(app, "16-rapid-tabs")
    }

    // MARK: - 08 后台恢复（I11）

    func test08BackgroundResume() throws {
        let app = launchApp()
        let discover = tab(app, "tab-discover", "发现")
        XCTAssertTrue(discover.waitForExistence(timeout: 25), "启动后没看到 TabBar")
        XCUIDevice.shared.press(.home)
        sleep(3)
        app.activate()
        sleep(3)
        XCTAssertTrue(discover.waitForExistence(timeout: 15), "回前台后 TabBar 不见了")
        XCTAssertTrue(discover.isSelected, "回前台后页面不在「发现」")
        shot(app, "17-resume")
        XCTAssertEqual(app.state, .runningForeground, "回前台失败")
    }

    // MARK: - 09 侧边栏（E22）

    func test09Sidebar() throws {
        let app = launchApp()
        let menu = app.buttons["打开侧边栏"]
        XCTAssertTrue(menu.waitForExistence(timeout: 15), "找不到侧边栏入口")
        tapElement(menu)
        let brand = app.staticTexts["JZ 音乐助手"]
        XCTAssertTrue(brand.waitForExistence(timeout: 10), "打开侧边栏后没看到菜单内容")
        shot(app, "18-sidebar")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        // 侧边栏是 offset 移出屏幕的，视图还在层级里（exists 仍为真），只能用「还能不能点」判断。
        XCTAssertTrue(waitUntil(10) { !brand.isHittable }, "侧边栏没有关掉（面板还在可点区域）")
        shot(app, "18b-sidebar-closed")
        XCTAssertEqual(app.state, .runningForeground, "侧边栏开关后 App 没在前台")
    }

    // MARK: - 10 迷你播放条（E26）

    func test10MiniPlayer() throws {
        let app = launchApp()
        guard focusSearch(app) else {
            XCTFail("找不到搜索框")
            return
        }
        app.typeText("晴天")
        submitSearch(app)
        guard let row = firstRow(app, startingWith: "晴天") else {
            XCTFail("搜「晴天」没有返回结果")
            return
        }
        let song = row.label.components(separatedBy: "，").first ?? "晴天"
        row.tap()
        XCTAssertTrue(app.staticTexts["player-title"].waitForExistence(timeout: 20), "点行没打开播放页")
        closePlayer(app)

        let mini = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH '正在播放'")
        ).firstMatch
        XCTAssertTrue(mini.waitForExistence(timeout: 15), "收起播放页后没有迷你播放条")
        XCTAssertTrue(mini.label.contains(song), "迷你播放条显示的不是《\(song)》：\(mini.label)")
        shot(app, "19-mini-player")

        mini.tap()
        let title = app.staticTexts["player-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 15), "点迷你播放条没回到播放页")
        XCTAssertTrue(title.label.contains(song) || song.contains(title.label),
                      "从迷你条回到的播放页串歌了：\(title.label)")
        shot(app, "20-player-from-mini")
    }

    // MARK: - 11 B 站榜单：点行后播放页身份与行同源（I21）

    func test11BiliRowIdentity() throws {
        let app = launchApp()
        let header = app.staticTexts["Bilibili全站音乐榜"]
        for _ in 0..<8 where !header.exists {
            app.swipeUp()
        }
        XCTAssertTrue(header.waitForExistence(timeout: 10), "发现页滚不到 Bilibili 全站音乐榜")
        shot(app, "21-bili-section")

        // 「查看全部」很多个：取和 B 站标题同一行的那个（纵向位置最接近）。
        let headerY = header.frame.midY
        let seeAll = app.buttons.matching(NSPredicate(format: "label == %@", "查看全部"))
            .allElementsBoundByIndex
            .filter { $0.isHittable }
            .min { abs($0.frame.midY - headerY) < abs($1.frame.midY - headerY) }
        guard let seeAll else {
            XCTFail("B 站模块没有「查看全部」")
            return
        }
        tapElement(seeAll)

        let firstBiliRow = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", "第 1 名"))
            .firstMatch
        XCTAssertTrue(firstBiliRow.waitForExistence(timeout: 25), "B 站榜单页没有第 1 名")
        let parts = firstBiliRow.label.components(separatedBy: "，")
        XCTAssertGreaterThanOrEqual(parts.count, 3, "B 站行 label 格式不对：\(firstBiliRow.label)")
        let rowTitle = parts[1]
        let rowSinger = parts[2]
        shot(app, "22-bili-list")

        tapElement(firstBiliRow)
        let title = app.staticTexts["player-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 25), "点了 B 站榜单行，播放页没打开")
        XCTAssertTrue(waitUntil(20) { !title.label.isEmpty },
                      "播放页 20 秒还没显示歌名")
        XCTAssertTrue(title.label == rowTitle || title.label.contains(rowTitle),
                      "播放页歌名「\(title.label)」和榜单行「\(rowTitle)」不一致（串歌/换了身份）")
        let artist = app.buttons["player-artist"]
        XCTAssertTrue(artist.waitForExistence(timeout: 10), "播放页没有歌手")
        XCTAssertTrue(artist.label.contains(rowSinger.split(separator: ",").first.map(String.init) ?? rowSinger),
                      "播放页歌手「\(artist.label)」和榜单行「\(rowSinger)」不一致")
        shot(app, "23-bili-player")
    }

    // MARK: - 12 搜索：没提交前不许先出“没有找到”（I22）

    func test12SearchDoesNotPrefillResult() throws {
        let app = launchApp()
        guard focusSearch(app) else {
            XCTFail("找不到搜索框")
            return
        }
        app.typeText("x")
        sleep(3)
        let notFound = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "没有找到")
        ).firstMatch
        XCTAssertFalse(notFound.exists,
                       "只输入一个字母、还没按搜索，就先出了「\(notFound.label)」——看起来像自己开始搜索了")
        XCTAssertTrue(visibleSearchField(app)?.exists == true,
                      "输入一个字母后搜索框消失了")
        shot(app, "24-typing-not-submitted")

        // 真提交之后，输入态的提示要退场（进入搜索中/结果/空结果之一）。
        let hint = app.staticTexts["输入完按「搜索」"]
        submitSearch(app)
        XCTAssertTrue(waitUntil(30) { !hint.exists },
                      "按了搜索还停在“输入完按「搜索」”")
        shot(app, "25-after-submit")
    }

    // MARK: - 13 本页搜索：第一个字符之后键盘/焦点不能丢（I23）

    func test13LocalSearchKeepsFocus() throws {
        let app = launchApp()
        // 收藏页在全新模拟器上可能是空态（没有本页搜索框），用有数据的榜单页做同一控件。
        let chart = app.staticTexts["酷我热歌榜"]
        for _ in 0..<10 where !chart.exists { app.swipeUp() }
        XCTAssertTrue(chart.waitForExistence(timeout: 10), "发现页滚不到酷我热歌榜")

        let headerY = chart.frame.midY
        let seeAll = app.buttons.matching(NSPredicate(format: "label == %@", "查看全部"))
            .allElementsBoundByIndex
            .filter { $0.isHittable }
            .min { abs($0.frame.midY - headerY) < abs($1.frame.midY - headerY) }
        guard let seeAll else {
            XCTFail("酷我热歌榜没有「查看全部」")
            return
        }
        tapElement(seeAll)

        let field = app.textFields["搜索本页歌曲、歌手、专辑"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 30), "榜单页没有本页搜索框")
        tapElement(field)
        sleep(1)

        app.typeText("x")
        sleep(1)
        let afterFirst = (field.value as? String) ?? ""
        XCTAssertTrue(afterFirst == "x" || afterFirst == "x ",
                      "输入第一个字符后搜索框内容变成了「\(afterFirst)」")

        // 关键：不重新点输入框，直接输入第二个字符。焦点丢了的话这一下会落空。
        app.typeText("y")
        sleep(1)
        let afterSecond = (field.value as? String) ?? ""
        XCTAssertTrue(afterSecond == "xy" || afterSecond == "xy ",
                      "第一次输入后焦点丢了：期望「xy」，实际「\(afterSecond)」")

        let clear = app.buttons["清除搜索"].firstMatch
        XCTAssertTrue(clear.exists && clear.isHittable,
                      "输入后「清除搜索」不可见/不可点")
        shot(app, "26-local-search-focus")
    }

    // MARK: - 14 进歌单加载窗口内点随机：必须有反馈并最终起播（I24）

    func test14PlaylistShuffleWhileLoading() throws {
        let app = launchApp()
        let square = app.staticTexts["歌单广场"]
        for _ in 0..<10 where !square.exists { app.swipeUp() }
        XCTAssertTrue(square.waitForExistence(timeout: 10), "发现页滚不到歌单广场")

        // 卡片在标题下面的横滑区里；把第一张卡滚进视野再点。
        var card = app.descendants(matching: .any)["playlist-card"].firstMatch
        for _ in 0..<4 where !(card.exists && card.isHittable) {
            app.swipeUp()
            sleep(1)
            card = app.descendants(matching: .any)["playlist-card"].firstMatch
        }
        guard card.exists, card.isHittable else {
            XCTFail("歌单广场没有可点的歌单卡片")
            return
        }
        let miniBefore = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "正在播放：")
        ).firstMatch
        XCTAssertFalse(miniBefore.exists, "测试开始前已经有歌在播，无法判断随机是否生效")

        tapElement(card)
        let shuffle = app.buttons["shuffle-button"].firstMatch
        XCTAssertTrue(shuffle.waitForExistence(timeout: 10),
                      "进了歌单但看不到「随机」按钮")
        tapElement(shuffle)
        shot(app, "27-shuffle-tapped")

        let mini = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "正在播放：")
        ).firstMatch
        XCTAssertTrue(mini.waitForExistence(timeout: 30),
                      "进歌单后点「随机」没有起播：按钮把这一下静默吞掉了")
        shot(app, "28-shuffle-playing")
    }

    // MARK: - helpers

    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launch()
        if !app.wait(for: .runningForeground, timeout: 25) {
            app.activate()
            _ = app.wait(for: .runningForeground, timeout: 15)
        }
        sleep(2)
        // App 会记住上次的 Tab；每个用例先回发现页，保证从同一入口开始（否则搜索/侧边栏找不到）。
        let discover = tab(app, "tab-discover", "发现")
        if discover.exists { tapElement(discover) }
        sleep(2)
        return app
    }

    /// 自定义 TabBar 的按钮常报 AXScrollToVisible 失败；坐标点击绕过它（手指点击本来就不需要滚动）。
    private func tapElement(_ element: XCUIElement) {
        guard element.exists else { return }
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    private func closePlayer(_ app: XCUIApplication) {
        let close = app.buttons["收起播放页"]
        if close.exists {
            tapElement(close)
        } else {
            app.swipeDown()
            app.swipeDown()
        }
        _ = waitUntil(10) { !app.staticTexts["player-title"].exists }
    }

    /// 打开播放列表，读出「正在播放/已暂停」那一行的 label（形如「2 晴天，周杰伦」），再关掉面板。
    /// 队列行的 label 带序号，所以「下一首有没有前进」可以确定性判断，不依赖歌名恰好不同（同名翻唱很多）。
    private func currentQueueRowLabel(_ app: XCUIApplication, shotName: String? = nil) -> String? {
        let queueButton = app.buttons["播放列表"]
        guard queueButton.waitForExistence(timeout: 5) else { return nil }
        tapElement(queueButton)
        // 当前行内部有「正在播放」或「已暂停」标记；用 containing 精确取那一行，
        // 不用 staticTexts["正在播放"]（播放页顶栏也有这四个字，会取错）。
        let mark = NSPredicate(format: "label == %@ OR label == %@", "正在播放", "已暂停")
        let row = app.buttons.containing(mark).firstMatch
        guard row.waitForExistence(timeout: 10) else {
            dismissQueue(app)
            return nil
        }
        if let shotName { shot(app, shotName) }
        let label = row.label
        dismissQueue(app)
        return label
    }

    private func dismissQueue(_ app: XCUIApplication) {
        if app.buttons["关闭播放列表"].exists {
            tapElement(app.buttons["关闭播放列表"])
        } else {
            app.swipeDown()
        }
        sleep(1)
    }

    /// Tab 按钮：identifier 优先，找不到退回中文 label（自定义 TabBar 的两个入口）。
    private func tab(_ app: XCUIApplication, _ id: String, _ label: String) -> XCUIElement {
        let byId = app.buttons[id]
        if byId.waitForExistence(timeout: 3) { return byId }
        return app.buttons[label].firstMatch
    }

    @discardableResult
    private func focusSearch(_ app: XCUIApplication) -> Bool {
        if let field = visibleSearchField(app) {
            field.tap()
            return true
        }
        // 发现页的搜索入口是 NavigationLink（label 与搜索框同名），点进去才有 TextField。
        let entry = app.buttons["搜索歌曲、歌手、专辑"].firstMatch
        if entry.waitForExistence(timeout: 8) {
            entry.tap()
            sleep(2)
        }
        if let field = visibleSearchField(app) {
            field.tap()
            return true
        }
        return false
    }

    private func visibleSearchField(_ app: XCUIApplication) -> XCUIElement? {
        for element in [app.textFields["search-field"],
                        app.textFields["搜索歌曲、歌手、专辑"],
                        app.textFields["搜索关键词"]] {
            if element.exists { return element }
        }
        return nil
    }

    private func submitSearch(_ app: XCUIApplication) {
        // 键盘上的 Search / return 按钮在模拟器上会报 AXScrollToVisible 失败，直接敲回车最稳。
        app.typeText("\n")
    }

    /// 结果行：SongRow 合并成一个可访问元素，label 形如「晴天，周杰伦，4:29」。
    /// 用 BEGINSWITH 而不是 CONTAINS：迷你播放条的 label 是「正在播放：晴天，…」，
    /// CONTAINS 会把它误当成列表行（收藏往返时会误判「取消收藏后还在」）。
    private func firstRow(_ app: XCUIApplication, startingWith text: String) -> XCUIElement? {
        let predicate = NSPredicate(format: "label BEGINSWITH %@", text)
        for type in [XCUIElement.ElementType.button, .cell, .other, .staticText] {
            let match = app.descendants(matching: type).matching(predicate).firstMatch
            if match.waitForExistence(timeout: 8) { return match }
        }
        return nil
    }

    private func songRowExists(_ app: XCUIApplication, _ text: String) -> Bool {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", text))
            .firstMatch.exists
    }

    /// 只找「当前屏幕上能点」的行。切走但还在导航栈里的搜索页也有同名行：
    /// exists 为真、isHittable 为假，点它会点空（收藏页点行播放失败就是这么来的）。
    private func firstHittableRow(_ app: XCUIApplication, startingWith text: String) -> XCUIElement? {
        let predicate = NSPredicate(format: "label BEGINSWITH %@", text)
        for type in [XCUIElement.ElementType.button, .cell, .other, .staticText] {
            let query = app.descendants(matching: type).matching(predicate)
            if !query.firstMatch.waitForExistence(timeout: 6) { continue }
            for element in query.allElementsBoundByIndex where element.isHittable && isSongRowLabel(element.label) {
                return element
            }
        }
        return nil
    }

    private func hittableRowExists(_ app: XCUIApplication, _ text: String) -> Bool {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", text))
            .allElementsBoundByIndex
            .contains { $0.isHittable && isSongRowLabel($0.label) }
    }

    /// 列表行的 label 形如「晴天，周杰伦，4:29」；迷你播放条标题只有「晴天」，
    /// 不按这个格式过滤会把它当成列表行（取消收藏后误判「还留着」）。
    private func isSongRowLabel(_ label: String) -> Bool {
        label.contains("，") && label.range(of: "\\d+:\\d{2}", options: .regularExpression) != nil
    }

    /// 开关的值：SwiftUI Toggle 在 XCUITest 里可能是 "1"/"0"，也可能被桥成 NSNumber。
    private func switchState(_ element: XCUIElement) -> String {
        if let text = element.value as? String { return text }
        if let number = element.value as? NSNumber { return number.stringValue }
        return String(describing: element.value)
    }

    /// 收藏页顶部的「N 首 · 收藏即得」。收藏/取消都用这个用户可见数字判，不依赖行还在不在。
    private func favoriteCount(_ app: XCUIApplication) -> Int? {
        let text = app.staticTexts.matching(
            NSPredicate(format: "label MATCHES %@", "\\d+ 首 · 收藏即得")
        ).firstMatch
        guard text.exists else { return nil }
        return Int(text.label.prefix { $0.isNumber })
    }

    /// 轮询等待，直到条件成立或超时（XCUITest 没有「等文案变化」的内建方法）。
    private func waitUntil(_ timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if condition() { return true }
            Thread.sleep(forTimeInterval: 0.3)
        } while Date() < deadline
        return condition()
    }

    private func waitLabel(_ element: XCUIElement, equals expected: String, timeout: TimeInterval) -> Bool {
        waitUntil(timeout) { element.exists && element.label == expected }
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let att = XCTAttachment(screenshot: app.screenshot())
        att.name = name
        att.lifetime = .keepAlways
        add(att)
    }
}
