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

    var body: some Scene {
        WindowGroup {
            RootShellView(model: container.rootViewModel,
                          searchModel: container.searchModel,
                          player: container.playerModel,
                          favorites: container.favorites,
                          recent: container.library,
                          downloads: container.downloads,
                          localLibrary: container.localLibrary,
                          engine: container.playback,
                          settingsModel: container.settingsModel,
                          diagnosticsModel: container.diagnosticsModel,
                          discoverModel: container.discoverModel,
                          discoverRepository: container.discoverRepository,
                          recognizeModel: container.recognizeModel,
                          sleepModel: container.sleep.model,
                          initialDeepLink: demoHooks.deepLink,
                          launchGate: container.launchGate)
                .remoteImageLoader(container.imageLoader)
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
                    // M8-S1：就绪闸打开 —— 此前投递的冷启动 Intent/深链在 `AppIntentRouter.drain()/handle()`
                    // 里等此闸（保证在 playback.start 的恢复与 demo 种子之后执行，不丢队列/不打架）。
                    await container.markLaunchReady()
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
