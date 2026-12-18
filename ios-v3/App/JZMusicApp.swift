import SwiftUI
import JZCore
import JZUI
import JZFeatures

@main
struct JZMusicApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var container = AppContainer()
    @Environment(\.scenePhase) private var scenePhase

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
                          sleepModel: container.sleep.model)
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
                    await container.launchState.record(.playbackStarted)
                    await container.startLibraryTasks()
                    await container.launchState.record(.libraryStarted)
                    await container.startDownloadTasks()
                    await container.launchState.record(.downloadsStarted)
                    await container.startHeartbeatTasks()
                    await container.seedDemoQueueIfNeeded()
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
