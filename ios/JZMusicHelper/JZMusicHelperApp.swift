import SwiftUI
import UserNotifications

@main
struct JZMusicHelperApp: App {

    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate


    @StateObject private var downloads = DownloadManager.shared
    @State private var player = MainActor.assumeIsolated { PlayerEngine() }
    @State private var library = LibraryStore.shared
    @State private var settings = SettingsStore.shared

    @State private var myPlaylists = MyPlaylistStore.shared
    @State private var downloadFlow = MainActor.assumeIsolated { DownloadFlow() }
    @State private var discoverFeed = MainActor.assumeIsolated { DiscoverFeed() }
    @State private var squareFeed = MainActor.assumeIsolated { SquareFeed() }
    @State private var artistFeed = MainActor.assumeIsolated { ArtistFeed() }

    @State private var biliFeed = MainActor.assumeIsolated { BiliChartFeed() }
    @State private var router = AppRouter()




    @State private var showSplash = true

    @State private var splashExiting = false
    @Environment(\.scenePhase) private var scenePhase

    init() {



        LaunchBreadcrumbs.mark("app-init")


        let excludeFromBackup = !SettingsStore.shared.iCloudBackup
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            FavoriteDedupeService.shared.scheduleLaunchPass()
        }




        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            DispatchQueue.global(qos: .utility).async {
                DownloadLocation.applyBackupExclusion(excludeFromBackup)
            }
        }



        Task.detached(priority: .utility) {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            try? FileManager.default.removeItem(at: docs.appendingPathComponent("DurationTruth.json"))
            try? FileManager.default.removeItem(at: docs.appendingPathComponent("DurationBackup",
                                                                               isDirectory: true))
        }
    }

    var body: some Scene {
        WindowGroup {
            ZStack {


                RootTabView()
                    .environment(player)
                    .environment(library)
                    .environment(settings)
                    .environment(myPlaylists)
                    .environment(downloadFlow)
                    .environment(discoverFeed)
                    .environment(squareFeed)
                    .environment(artistFeed)
                    .environment(biliFeed)
                    .environment(router)
                    .environmentObject(downloads)

                    .allowsHitTesting(!showSplash)
                    .accessibilityHidden(showSplash)

                if showSplash {
                    SplashView(onExitStart: {
                        splashExiting = true
                    }, onFinished: {
                        LaunchBreadcrumbs.mark("splash-done")









                        showSplash = false

                        LaunchGate.shared.markSplashFinished()
                    })
                    .zIndex(1)
                }


                if let notice = library.favoriteNotice {
                    VStack {
                        Spacer()
                        ToastView(text: notice)
                    }
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                    .zIndex(2)
                }
            }
            .animation(.easeOut(duration: 0.2), value: library.favoriteNotice)



            .onAppear { KeyboardDismiss.install() }

            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .background: LaunchBreadcrumbs.markCleanExit()
                case .active: LaunchBreadcrumbs.markForeground()
                default: break
                }
            }

            .confirmationDialog(
                downloadFlow.duplicatePrompt.map { "本地已有《\($0.song.name)》" } ?? "",
                isPresented: Binding(
                    get: { downloadFlow.duplicatePrompt != nil },
                    set: { if !$0 { downloadFlow.resolveDuplicate(.cancel) } }),
                titleVisibility: .visible) {
                Button("仍然下载（两份并存）") { downloadFlow.resolveDuplicate(.keepBoth) }
                Button("覆盖本地（删旧再下）", role: .destructive) {
                    downloadFlow.resolveDuplicate(.replace)
                }
                Button("取消", role: .cancel) { downloadFlow.resolveDuplicate(.cancel) }
            } message: {
                if let local = downloadFlow.duplicatePrompt {
                    Text("已有：\(local.song.name) · \(local.song.singer)"
                         + "（\(local.quality.displayName) · \(local.sizeText)）。")
                }
            }
            .preferredColorScheme(showSplash && !splashExiting
                                  ? ColorScheme.light
                                  : settings.appearance.colorScheme)
            .tint(Tokens.Palette.vermilion)



            .onOpenURL { url in
                guard url.isFileURL else { return }
                DownloadManager.enqueueOpenIn([url])
            }
        }
    }
}
