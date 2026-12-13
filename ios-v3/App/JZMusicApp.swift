import SwiftUI
import JZFeatures

@main
struct JZMusicApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var container = AppContainer()

    var body: some Scene {
        WindowGroup {
            RootShellView(model: container.rootViewModel, searchModel: container.searchModel)
                .task { await container.settings.load() }
        }
    }
}
