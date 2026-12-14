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
                          downloads: container.downloads,
                          localLibrary: container.localLibrary,
                          engine: container.playback)
                // 外观口径：S1 只有浅色令牌，强制浅色以免系统深色模式把 List/弹层的底色
                // 变成黑色（M5 真机走查发现）。S4 外观三档会把这里换成设置驱动。
                .preferredColorScheme(.light)
                .task {
                    // 顺序不能换：播放引擎启动时要读回上次的播放模式
                    await container.settings.load()
                    await container.playback.start()
                    await container.startLibraryTasks()
                    await container.startDownloadTasks()
                    await container.seedDemoQueueIfNeeded()
                }
        }
    }
}
