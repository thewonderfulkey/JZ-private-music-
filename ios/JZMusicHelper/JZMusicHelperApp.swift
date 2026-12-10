import SwiftUI
import UserNotifications

@main
struct JZMusicHelperApp: App {

    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    // 下载是 ObservableObject（内部要跑 URLSession delegate），其余是 iOS 17 的 @Observable
    @StateObject private var downloads = DownloadManager.shared
    @State private var player = MainActor.assumeIsolated { PlayerEngine() }
    @State private var library = LibraryStore.shared
    @State private var settings = SettingsStore.shared
    /// 导入进来的歌单（本地快照；发现页「我的歌单」与设置页「导入歌单」共用）
    @State private var myPlaylists = MyPlaylistStore.shared
    @State private var downloadFlow = MainActor.assumeIsolated { DownloadFlow() }
    @State private var discoverFeed = MainActor.assumeIsolated { DiscoverFeed() }
    @State private var squareFeed = MainActor.assumeIsolated { SquareFeed() }
    @State private var artistFeed = MainActor.assumeIsolated { ArtistFeed() }
    /// B站「全站音乐榜」模块（发现页；接口失效整块隐藏）
    @State private var biliFeed = MainActor.assumeIsolated { BiliChartFeed() }
    @State private var router = AppRouter()

    /// 开屏：只在**这次进程的第一次**显示（App 的 @State 一个进程只初始化一次，
    /// 所以从后台回来不会重播）。静态展示的时长见 `SplashTimeline.stillTotal`，
    /// 退场（耳机放大 + 洞顶开）由 `SplashView` 自己按时间驱动。
    @State private var showSplash = true
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // 2026-11-27（老板）：**开屏就是开屏**——启动阶段只记面包屑，不请求任何权限/网络。
        // 通知权限挪到「第一次真的开始下载」时再问（下载完成提醒是它唯一的用途），
        // 以前在 init 第一行就弹，首次装包正好弹在开屏动画上。
        LaunchBreadcrumbs.mark("app-init")
        // 收藏的文件级去重：收藏那一刻只做元数据级，指纹由后台补（延迟几秒，不和首屏抢网络）
        // 2026-11-22：再往后推一点 —— 它要读文件指针，开屏动画期间不该跟主线程抢 I/O。
        let excludeFromBackup = !SettingsStore.shared.iCloudBackup
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            FavoriteDedupeService.shared.scheduleLaunchPass()
        }
        // 2026-11-22（老板："开屏动画总是卡一下，新包第一次更严重"）：
        // `applyBackupExclusion` 会枚举 Documents 下最多 5000 个文件、**逐个** `setResourceValues`。
        // 以前它在 `init` 里同步跑 —— 也就是第一帧之前，开屏动画还没开始就被它拖住了。
        // 现在等开屏动画走完（1.7s）+ 几秒缓冲，再丢到后台队列慢慢设。
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
            DispatchQueue.global(qos: .utility).async {
                DownloadLocation.applyBackupExclusion(excludeFromBackup)
            }
        }
        // 2026-11-24：清掉以前那套"自造时长"留下的后台文件（它们记的就是错数，留着没意义）
        //   · DurationTruth.json —— v2.4.92 的"实测时长"账本
        //   · DurationBackup/   —— v2.4.89 修 FLAC 头的备份（那套已整体删除）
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
                // 首页在开屏底下**照常挂载**：启动时它自己的首帧数据/布局跟动画同时跑，
                // 动画一退场就是现成的界面，不用再等一次白屏。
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
                    // 开屏期间首页既点不到，VoiceOver 也读不到（否则读屏会把底下整页念一遍）
                    .allowsHitTesting(!showSplash)
                    .accessibilityHidden(showSplash)

                if showSplash {
                    SplashView(onFinished: {
                        LaunchBreadcrumbs.mark("splash-done")
                        // 2026-12-10（18:10 录屏「没有最后耳机放大的过渡」）：
                        // 退场动画现在**完全在 SplashView 内部**由 `TimelineView` 逐帧驱动，
                        // 这里只负责把开屏摘掉。
                        //
                        // 原来这里还有两句，一起删了：
                        // ① `withAnimation { splashReveal = 1 }` —— 它每帧要重算整棵 RootTabView，
                        //    实测中间帧全被丢掉，动画从来没被看见过（见 SplashView 顶部说明）；
                        // ② `RootTabView().scaleEffect(0.94 + 0.06 * splashReveal)` —— 那个"首页放大"
                        //    正是拖垮退场的那一笔；"从耳机中间撑开"由洞本身表达，不需要缩放整页。
                        showSplash = false
                        // 2026-11-27：放行发现页的网络加载（原来它和开屏动画抢主线程）
                        LaunchGate.shared.markSplashFinished()
                    })
                    .zIndex(1)
                }

                // 收藏去重的提示：老板要"自动化"，但必须让人看见发生了什么（不弹窗、不打断）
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
            // 2026-11-30（老板，v2.4.142）：根视图的 TapGesture 会跟 Form / NavigationLink 抢 tap，
            // 设置页「导入歌单」「播放诊断」等变成要长按才进。撤掉；键盘仍由
            // KeyboardDismiss.install() 的 keyboardDismissMode = .onDrag 在滚动时收。
            .onAppear { KeyboardDismiss.install() }
            // 2026-11-27：闪退定位用的"这次是不是正常退到后台"
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .background: LaunchBreadcrumbs.markCleanExit()
                case .active: LaunchBreadcrumbs.markForeground()
                default: break
                }
            }
            // 下载前发现本地已有同一首：问一句（并存 / 覆盖 / 取消）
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
            .preferredColorScheme(settings.appearance.colorScheme)
            .tint(Tokens.Palette.vermilion)
            // 「用 JZ 音乐打开」/ 共享进来的音频（第三条导入入口，不经过系统选择器）。
            // SwiftUI 是 scene-based：系统多半走场景回调而不是 AppDelegate 的 `application(_:open:)`，
            // 所以这里必须也接一份；两条路都汇到 `enqueueOpenIn`（0.4s 去重合并）。
            .onOpenURL { url in
                guard url.isFileURL else { return }
                DownloadManager.enqueueOpenIn([url])
            }
        }
    }
}
