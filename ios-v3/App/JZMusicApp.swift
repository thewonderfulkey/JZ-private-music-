import SwiftUI
import JZFeatures

@main
struct JZMusicApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var container = AppContainer()

    var body: some Scene {
        WindowGroup {
            RootShellView(model: container.rootViewModel)
                .task { await container.settings.load() }
        }
    }
}
