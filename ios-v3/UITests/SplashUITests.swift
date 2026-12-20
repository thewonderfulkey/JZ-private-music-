import XCTest

/// 开屏 UI 判据（v3-UI 阶段 1 · C3）：冷启动可见开屏 → 点跳过 → 进首页；`JZ_SKIP_SPLASH=1` 直接进首页。
///
/// 测试缝（App 侧仅 `#if DEBUG` 读取，Release 恒播开屏、不读环境变量）：
/// - `JZ_SPLASH_HOLD=1`：三拍播完后停在完整图标、不自动结束，只能点击跳过（`testSplashHoldsUntilTapped`）；
/// - `JZ_SKIP_SPLASH=1`：不创建开屏、直接进首页（其余 UI 套件统一带；`testSkipSplashEnvironmentGoesStraightToHome` 守住它）。
/// 开屏元素用 `descendants(matching: .any)["splash.root"]` 找：容器带 `.isButton` trait，不依赖它落在 buttons 还是 otherElements。
/// 开屏期间首页：代码用 `allowsHitTesting(false)` + `accessibilityHidden` + 整树 AX 折叠；**XCUITest 对 SwiftUI 隐藏树不敏感**
/// （仍会列出 `tab.discover`），所以模拟器只验「不可点」（`isHittable == false`）；「不可读」真机 VoiceOver 待走查。
final class SplashUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    override func tearDown() {
        if let running = app, running.state == .runningForeground {
            running.terminate()
        }
        app = nil
        super.tearDown()
    }

    /// 冷启动：开屏出现并停住（`JZ_SPLASH_HOLD=1` 不会自动结束）→ 点一下 → 进首页、开屏消失。
    func testSplashHoldsUntilTapped() {
        app.launchEnvironment = ["JZ_DEMO": "1", "JZ_SPLASH_HOLD": "1"]
        app.launch()

        let splash = app.descendants(matching: .any)["splash.root"]
        XCTAssertTrue(splash.waitForExistence(timeout: 8), "冷启动没有出现开屏 splash.root")

        // 等三拍播完（startDelay 0.08 + 三拍 1.16 = 1.24s）；HOLD 下应停在完整图标、既不自动消失也不放行首页。
        holdFor(1.5)
        XCTAssertTrue(splash.exists, "JZ_SPLASH_HOLD=1 时开屏应停住等点击，不应自动结束")
        // 开屏期间首页：`allowsHitTesting(false)` + `accessibilityHidden(true)` + 整树 AX 折叠（代码保证不可点/不可读）。
        // 注意：XCUITest 对 SwiftUI 的 `accessibilityHidden`/`.accessibilityElement(children: .ignore)` 不可靠
        // （仍会列出子树里的 Button），所以模拟器只能验「不可点」（`isHittable == false`）；
        // 「不可读」由代码保证，真机 VoiceOver 待走查（见 FR-TRACE P3/诚实缺口）。
        XCTAssertFalse(app.buttons["tab.discover"].isHittable,
                       "开屏期间首页应不可点（allowsHitTesting(false)）")
        attachScreen("开屏")

        splash.tap()
        XCTAssertTrue(app.buttons["tab.discover"].waitForExistence(timeout: 8),
                      "点开屏后没进首页（tab.discover 没出现）")
        XCTAssertFalse(splash.waitForExistence(timeout: 2), "点开后开屏应该消失")
    }

    /// 冷启动 `/player` 深链必须等开屏结束才放行（旧版 `waitForSplash` 同款）：不能盖在开屏上弹播放页。
    /// 用 `JZ_SPLASH_HOLD=1` 把开屏停住 → 期间 `player.close` 不应存在；点开后深链才生效。
    func testColdStartPlayerDeepLinkWaitsForSplash() {
        app.launchEnvironment = ["JZ_DEMO": "1", "JZ_SPLASH_HOLD": "1",
                                 "JZ_DEMO_DEEPLINK": "jzmusic://player"]
        app.launch()

        let splash = app.descendants(matching: .any)["splash.root"]
        XCTAssertTrue(splash.waitForExistence(timeout: 8), "冷启动没有出现开屏 splash.root")
        holdFor(1.5)
        XCTAssertFalse(app.buttons["player.close"].exists,
                       "冷启动 /player 深链不应在开屏期间打开播放页（否则会盖住开屏）")

        splash.tap()
        XCTAssertTrue(app.buttons["player.close"].waitForExistence(timeout: 10),
                      "开屏结束后 /player 深链应打开播放页")
    }

    /// 既有 UI 用例的测试缝：`JZ_SKIP_SPLASH=1` 时开屏根本不出现，直接进首页。
    func testSkipSplashEnvironmentGoesStraightToHome() {
        app.launchEnvironment = ["JZ_DEMO": "1", "JZ_SKIP_SPLASH": "1"]
        app.launch()

        XCTAssertTrue(app.buttons["tab.discover"].waitForExistence(timeout: 8),
                      "JZ_SKIP_SPLASH=1 时没直接进首页（tab.discover 没出现）")
        XCTAssertFalse(app.descendants(matching: .any)["splash.root"].exists,
                       "JZ_SKIP_SPLASH=1 时不应出现开屏 splash.root")
    }

    // MARK: - 辅助

    /// 只为「等三拍播完再截图」；断言等待一律走 `waitForExistence`。
    private func holdFor(_ seconds: TimeInterval) {
        _ = RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    private func attachScreen(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
