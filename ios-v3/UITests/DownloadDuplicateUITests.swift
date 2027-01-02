import XCTest

/// M8-27 T130：下载库里已有同一录音时，先展示已存在歌曲的完整词条并确认是否还要下载
/// （旧版约定：仍然下载（两份并存）/ 覆盖本地（删旧再下）/ 取消）。
/// 夹具：`JZ_DEMO_DOWNLOAD_DUPLICATE=1` 把下载 seed 的第一条改成与播放页演示首曲
/// 同录音（晴天 / 周杰伦 / 叶惠美 / 269s）；默认 seed 不变（其它 UI 用例不受影响）。
final class DownloadDuplicateUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["JZ_DEMO"] = "1"
        app.launchEnvironment["JZ_SKIP_SPLASH"] = "1"
        app.launchEnvironment["JZ_DEMO_DOWNLOAD_DUPLICATE"] = "1"
        app.launch()
    }

    override func tearDown() {
        app = nil
    }

    /// 打开播放页 → 下载面板 → 选「高品」：库里已有同录音 → 出现已存在词条 + 三个动作。
    private func openDuplicatePrompt() {
        openPlayer()
        let download = app.buttons["player.download"]
        XCTAssertTrue(download.waitForExistence(timeout: 10), "播放页没有下载按钮")
        download.tap()
        XCTAssertTrue(element("sheet.download").waitForExistence(timeout: 10), "下载面板没打开")
        let tier = app.buttons["sheet.download.tier.high"]
        XCTAssertTrue(tier.waitForExistence(timeout: 5), "下载面板没有高品档位")
        tier.tap()
    }

    /// 与 PlayerUITests.openPlayer 同款兜底：冷启后第一次点迷你条可能落在转场里（#123 首测实测
    /// 播放页 10s 内没出下载按钮）→ 播放页没开再点一次，等播放页稳定后再查按钮。
    private func openPlayer() {
        let mini = app.buttons["player.mini"]
        XCTAssertTrue(mini.waitForExistence(timeout: 20), "演示迷你播放条没出现")
        mini.tap()
        if !playerIsOpen(timeout: 6) { mini.tap() }
        XCTAssertTrue(playerIsOpen(timeout: 8), "播放页没打开")
    }

    private func playerIsOpen(timeout: TimeInterval = 0) -> Bool {
        if app.buttons["player.close"].waitForExistence(timeout: timeout) { return true }
        return element("player.title").exists
    }

    func testExistingDownloadShowsFullEntryAndCancel() {
        openDuplicatePrompt()
        XCTAssertTrue(element("sheet.download.duplicate.title").waitForExistence(timeout: 10),
                      "已存在同录音时没有弹出已存在提示")
        XCTAssertTrue(element("sheet.download.duplicate.name").exists, "已存在词条缺歌名")
        XCTAssertTrue(element("sheet.download.duplicate.artist").exists, "已存在词条缺歌手")
        XCTAssertTrue(element("sheet.download.duplicate.meta").exists, "已存在词条缺时长/音质/大小")
        XCTAssertTrue(element("sheet.download.duplicate.cover").exists, "已存在词条缺封面（或占位）")
        let keep = app.buttons["sheet.download.duplicate.keepBoth"]
        let replace = app.buttons["sheet.download.duplicate.replace"]
        let cancel = app.buttons["sheet.download.duplicate.cancel"]
        XCTAssertTrue(keep.exists, "缺「仍然下载（两份并存）」")
        XCTAssertTrue(replace.exists, "缺「覆盖本地（删旧再下）」")
        XCTAssertTrue(cancel.exists, "缺「取消」")
        cancel.tap()
        XCTAssertTrue(waitForDisappear("sheet.download"), "取消后下载面板没有收起")
        XCTAssertFalse(element("sheet.download.duplicate.title").exists, "取消后已存在提示仍在")
    }

    func testExistingDownloadKeepBothContinues() {
        openDuplicatePrompt()
        XCTAssertTrue(element("sheet.download.duplicate.title").waitForExistence(timeout: 10),
                      "已存在同录音时没有弹出已存在提示")
        app.buttons["sheet.download.duplicate.keepBoth"].tap()
        XCTAssertTrue(waitForDisappear("sheet.download.duplicate.title", timeout: 10),
                      "点「仍然下载（两份并存）」后已存在提示没有收起（没有继续下载）")
    }

    func testExistingDownloadReplaceContinues() {
        openDuplicatePrompt()
        XCTAssertTrue(element("sheet.download.duplicate.title").waitForExistence(timeout: 10),
                      "已存在同录音时没有弹出已存在提示")
        app.buttons["sheet.download.duplicate.replace"].tap()
        XCTAssertTrue(waitForDisappear("sheet.download.duplicate.title", timeout: 10),
                      "点「覆盖本地（删旧再下）」后已存在提示没有收起（没有继续下载）")
    }

    private func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func waitForDisappear(_ identifier: String, timeout: TimeInterval = 8) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if !element(identifier).exists { return true }
            _ = RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return !element(identifier).exists
    }
}
