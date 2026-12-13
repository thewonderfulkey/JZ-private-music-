import SwiftUI
import JZFeatures

@main
struct JZMusicApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var container = AppContainer()

    var body: some Scene {
        WindowGroup {
            RootShellView(model: container.rootViewModel,
                          searchModel: container.searchModel,
                          player: container.playerModel,
                          favorites: container.favorites,
                          recent: container.library,
                          engine: container.playback)
                .task {
                    // 顺序不能换：播放引擎启动时要读回上次的播放模式
                    await container.settings.load()
                    await container.playback.start()
                    await container.startLibraryTasks()
                    await container.seedDemoQueueIfNeeded()
                }
        }
    }
}
