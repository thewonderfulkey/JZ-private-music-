import SwiftUI
import JZCore
import JZUI
import JZFeatures

@main
struct JZMusicApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var container = AppContainer()
    @Environment(\.scenePhase) private var scenePhase
    private let demoHooks = DemoLaunchHooks.current
    /// 冷启动开屏是否还在：只在冷启动为 true；自然结束 / 点击跳过后置 false（回前台不重播）。
    @State private var showSplash: Bool
    /// 开屏已进入退场（圆孔开始揭开 / 点击跳过）：整窗外观从「强制浅色」交还用户设置，
    /// 圆孔里直接露出用户自己的浅色/深色首页，避免暗色用户先看到浅色再跳深色。
    @State private var splashRevealing = false
    /// `JZ_SPLASH_HOLD=1`（仅 DEBUG UI 用例）：开屏停在完整图标、不自动结束，等点击跳过。
    private let splashHolds: Bool

    init() {
        let policy = Self.launchSplashPolicy
        _showSplash = State(initialValue: policy.show)
        splashHolds = policy.holds
    }

    /// 开屏测试缝（仅 DEBUG；Release 恒播开屏、不读环境变量）：
    /// - `JZ_SKIP_SPLASH=1`：不出现开屏、直接进首页（其余 UI 用例的 setUp 统一带）；
    /// - `JZ_SPLASH_HOLD=1`：三拍播完后停住、只能点击跳过（`SplashUITests.testSplashHoldsUntilTapped`）。
    private static var launchSplashPolicy: (show: Bool, holds: Bool) {
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        return (show: env["JZ_SKIP_SPLASH"] != "1", holds: env["JZ_SPLASH_HOLD"] == "1")
        #else
        return (show: true, holds: false)
        #endif
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                RootShellView(model: container.rootViewModel,
                              searchModel: container.searchModel,
                              player: container.playerModel,
                              favorites: container.favorites,
                              recent: container.library,
                              downloads: container.downloads,
                              genre: container.genre.model,
                              localLibrary: container.localLibrary,
                              engine: container.playback,
                              settingsModel: container.settingsModel,
                              diagnosticsModel: container.diagnosticsModel,
                              discoverModel: container.discoverModel,
                              discoverRepository: container.discoverRepository,
                              artistCover: container.artistCover,
                              recognizeModel: container.recognizeModel,
                              sleepModel: container.sleep.model,
                              playlistImport: container.playlistImportModel,
                              shareModel: container.shareModel,
                              initialDeepLink: demoHooks.deepLink,
                              launchGate: container.launchGate,
                              forceLight: showSplash && !splashRevealing)
                .remoteImageLoader(container.imageLoader)
                .coverResolver(container.coverResolver)
                .uiTuning(container.tuning)
                // 开屏期间首页在下层但不可点、不可读（Splash 整层拦截触摸；VoiceOver 也读不到）。
                // 注意：XCUITest 对 SwiftUI 容器上的 `accessibilityHidden` 不可靠（仍会列出子节点）；
                // 开屏期间把整棵首页树折叠成一个（再隐藏的）元素，`tab.*` 等子节点才真正从 AX 树消失；
                // 开屏结束后恢复 `.contain`（子节点照常可查）。
                .allowsHitTesting(!showSplash)
                .accessibilityElement(children: showSplash ? .ignore : .contain)
                .accessibilityHidden(showSplash)
                .task {
                    // M7-S3：owner 让位回调必须在任何 acquire 之前注册（纯内存、无 I/O）。
                    await container.wireAudioOwners()
                    await container.prepareSleepForLaunch()
                    await container.launchState.begin()
                    await container.settings.load()
                    await container.syncPlayerSettings()
                    await container.settingsModel.start()
                    await container.launchState.record(.settingsLoaded)
                    await container.playback.start()
                    // M8-S1：车载自动播放监听（只响应「新设备接入」事件；不主动读启动路由，避免蓝牙耳机误触发）。
                    await container.startCarAudio()
                    await container.launchState.record(.playbackStarted)
                    await container.startLibraryTasks()
                    await container.launchState.record(.libraryStarted)
                    // M8-6 IMP：歌单导入模型幂等启动（读盘 + 订阅；发现页 loader 自己也会 `start()`，不依赖此顺序）。
                    await container.playlistImportModel.start()
                    await container.startDownloadTasks()
                    await container.launchState.record(.downloadsStarted)
                    await container.startHeartbeatTasks()
                    await container.seedDemoQueueIfNeeded()
                    // M8-S1：测试缝（仅 DEBUG + JZ_DEMO=1）把 Intent 走真实 Inbox/路由；Release 恒 nil。
                    // 放在 playback.start()/seedDemoQueueIfNeeded() 之后：否则 playFavorites 的 shuffleAll
                    // 会被随后的快照 restore 或 demo 种子队列覆盖（RootShellView 先订阅 wakeup，晚到也会 drain）。
                    if let request = demoHooks.intent {
                        await IntentInbox.shared.post(request)
                    }
                    // M8-S1：就绪闸 —— 此前投递的冷启动 Intent/深链在 `AppIntentRouter.drain()/handle()`
                    // 里等此闸（保证在 playback.start 的恢复与 demo 种子之后执行，不丢队列/不打架）。
                    // UI 对齐片：还要等开屏结束（旧版 waitForSplash 同款），否则冷启动 `/player` 会盖在开屏上；
                    // `JZ_SKIP_SPLASH=1` 时没有开屏，这里立即记「开屏已完成」。
                    if !showSplash {
                        await container.noteSplashFinished()
                    }
                    await container.noteLaunchTasksFinished()
                    await container.launchState.record(.ready)
                }
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .background:
                        Task { await container.launchState.markCleanExit() }
                    case .active:
                        Task { await container.launchState.markForeground() }
                    default:
                        break
                    }
                }
                // 开屏覆盖层：盖在首页之上（`zIndex(1)`），整层拦截触摸/无障碍；结束后只置一次 false（回前台不重播）。
                // `forceLight: showSplash` 让开屏期间整窗固定浅色；开屏结束立刻回用户设置的外观。
                if showSplash {
                    SplashView(holdsForTest: splashHolds,
                               onRevealStart: { splashRevealing = true }) {
                        splashRevealing = false
                        showSplash = false
                        // 开屏结束 → 冷启动 Intent/深链才放行（与启动任务完成二选一先后皆可）。
                        Task { await container.noteSplashFinished() }
                    }
                    .zIndex(1)
                    .transition(.opacity)
                }
            }
        }
    }
}

/// 仅 `#if DEBUG` + `JZ_DEMO=1` 的 UI 测试缝（M8 计划 K16；Release 不读取、不参与产品判断）。
///
/// - `JZ_DEMO_INTENT=playFavorites|startRecognition|search:<kw>|openDownloads`：向真实 `IntentInbox` 投递一次；
/// - `JZ_DEMO_DEEPLINK=<url>`：把 URL 交给 `RootShellView` 的同一个 `onOpenURL` 处理器（`AppIntentRouter.handle`）。
/// 两者都走产品路径（同一 Inbox / 同一路由器），仅替代外部触发者（Shortcuts / Widget 点击）。
private struct DemoLaunchHooks {
    let intent: AppIntentRequest?
    let deepLink: URL?

    static var current: DemoLaunchHooks {
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        guard env["JZ_DEMO"] == "1" else { return DemoLaunchHooks(intent: nil, deepLink: nil) }
        let deepLink = env["JZ_DEMO_DEEPLINK"].flatMap { URL(string: $0) }
        let intent: AppIntentRequest?
        switch env["JZ_DEMO_INTENT"] ?? "" {
        case "playFavorites":
            intent = .playFavorites
        case "startRecognition":
            intent = .startRecognition
        case "openDownloads":
            intent = .openDownloads
        case let raw where raw.hasPrefix("search:"):
            intent = .search(String(raw.dropFirst("search:".count)))
        default:
            intent = nil
        }
        return DemoLaunchHooks(intent: intent, deepLink: deepLink)
        #else
        return DemoLaunchHooks(intent: nil, deepLink: nil)
        #endif
    }
}
