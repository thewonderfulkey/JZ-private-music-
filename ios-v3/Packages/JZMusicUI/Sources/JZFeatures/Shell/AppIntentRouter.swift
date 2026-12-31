import Foundation
import JZCore

/// 系统面统一路由（K4/K5）：App Intent 与深链都收敛到这里。
///
/// - 意图只从 `IntentInbox` 取：`drain()` 是唯一消费点（启动、回前台、wakeup 循环都走它，`isDraining` 防重入）；
/// - 动作只调既有模型入口：`player.shuffleAll`（唯一队列入口）、`recognize.requestAutoStart()`、
///   `root.openSearch(keyword:scope:)`（搜索页自己提交）；不在这里另写搜索/队列/识别逻辑（G16/G24）；
/// - 深链 URL 解析只在 JZCore `AppLinkPolicy`（G02/G28 R5）；这里只接 `AppLinkRequest`。
@MainActor
final class AppIntentRouter {
    private let root: RootViewModel
    private let recognize: RecognizeModel
    private let player: PlayerModel
    private let favorites: FavoriteModel
    /// 启动就绪闸（FR-SYS-004/FR-APP-012 冷启动）：冷启动时 Intent 可能早于 `playback.start()` 到达；
    /// 所有 drain / 深链执行都必须等 App 启动任务打开此闸，避免 `playFavorites` 被快照 restore 覆盖、
    /// 或识曲自动开始被 restore 的音乐打断（`LaunchGate` 唯一实现，见 JZCore）。
    private let launchGate: LaunchGate?
    private var isDraining = false

    /// `search` 在 `init` 里绑给 `root`（`openSearch` 落 scope/input 的唯一接线）：搜索模型在 App 组合根里
    /// 晚于 `RootViewModel` 构造，`FeatureFactory` 保持无参；`RootShellView` 每个实例构造一次路由器（幂等）。
    /// `launchGate` 传 nil 表示不等待（仅预览/旧调用；App 组合根必须传 `AppContainer.launchGate`）。
    init(root: RootViewModel, search: SearchModel, recognize: RecognizeModel,
         player: PlayerModel, favorites: FavoriteModel,
         launchGate: LaunchGate? = nil) {
        self.root = root
        self.recognize = recognize
        self.player = player
        self.favorites = favorites
        self.launchGate = launchGate
        root.attachSearchModel(search)
    }

    // MARK: - 消费信箱

    /// 订阅「有新请求」唤醒信号（`IntentInbox` 只在本文件出现：G28 R2；`RootShellView` 只拿这个流）。
    /// 先订阅再 `drain()`：订阅前投递的请求由首轮 `drain()` 的 `takeAll()` 取走（先 post 后订阅不丢）。
    func wakeups() async -> AsyncStream<Void> {
        await IntentInbox.shared.wakeups()
    }

    /// 取空信箱并逐个路由（启动 / 回前台 / wakeup 循环的唯一入口）。
    /// 路由期间若又有新请求进信箱（wakeup 信号会被合并），循环再取一次，避免把后到请求留在信箱里。
    func drain() async {
        // 冷启动：等 App 启动任务（playback.start + demo 种子）完成后再消费；已就绪时立即返回。
        if let launchGate { await launchGate.waitUntilReady() }
        guard !isDraining else { return }
        isDraining = true
        defer { isDraining = false }
        while true {
            let requests = await IntentInbox.shared.takeAll()
            guard !requests.isEmpty else { return }
            for request in requests {
                await route(request)
                // 唤醒等「处理完」的后台小卡 Intent（postAndWaitForHandling）：
                // 处理完才让 perform 返回，系统才保持 App 运行到动作真正开始/结束（T109/T110）。
                await IntentInbox.shared.acknowledge(request)
            }
        }
    }

    // MARK: - Intent（K5）

    func route(_ request: AppIntentRequest) async {
        switch request {
        case .playFavorites:
            // 收藏起播：关播放页/侧栏 → 收藏 Tab → 读收藏 → 空只落收藏页；非空整列随机（唯一队列入口）。
            closeOverlays()
            root.clearLinkNotice()
            root.selectedTab = .favorites
            await favorites.start()
            let tracks = favorites.entries.map(\.track)
            guard !tracks.isEmpty else { return }
            await player.shuffleAll(tracks, origin: .favorites)
        case .startRecognition:
            // 只听歌识曲页：切过去 + 投自动开始请求，由识曲页先 `startObserving` 再消费。
            closeOverlays()
            root.clearLinkNotice()
            root.selectedTab = .recognize
            recognize.requestAutoStart()
        case .retryRecognition:
            // T109/T113：小卡手动「重试 / 继续识别」→ 回 App 识曲页并开始新一轮。
            // iOS 不允许 App 被小卡唤醒后在后台从零启动录音（真机 r65：AVAudioEngine 启动被拒），
            // 老板 2026-12-31 选 A：点小卡重试直接打开 App 并开始。
            closeOverlays()
            root.clearLinkNotice()
            root.selectedTab = .recognize
            await recognize.retryFromSystemAwaitingStart()
        case .cancelRecognition:
            // T110：小卡「取消识别」——后台停止本轮并结束实时活动。
            await recognize.cancel()
        case .playRecognized:
            // T110：小卡结果「播放」——回 App 的唯一播放入口（队列口径不变：点主结果=主+其它版本）。
            closeOverlays()
            root.clearLinkNotice()
            root.selectedTab = .recognize
            if await recognize.playMain() { player.openPlayer() }
        case .toggleRecognizedFavorite:
            // T110：小卡「收藏/已收藏」——回 App 的唯一 FavoriteModel；结果页同源。
            guard let main = recognize.result?.main else { return }
            closeOverlays()
            root.clearLinkNotice()
            root.selectedTab = .recognize
            await favorites.start()
            await favorites.toggle(main)
        case .search(let keyword):
            let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return } // K5：trim 空 → 不动作（保持现状）
            closeOverlays()
            root.clearLinkNotice()
            root.openSearch(keyword: trimmed, scope: .all)
        case .openDownloads:
            closeOverlays()
            root.clearLinkNotice()
            root.selectedTab = .downloads
        }
    }

    // MARK: - 深链（K4）

    /// 交给 `onOpenURL` / 启动深链：只认本 App scheme（`AppLinkPolicy.parse` 非本 scheme → nil 忽略）。
    /// 同样等启动就绪闸：`/player` 需要 `playback.start()` 恢复的当前曲，`/search` 等也都应在就绪后执行。
    func handle(_ url: URL) async {
        if let launchGate { await launchGate.waitUntilReady() }
        guard let link = AppLinkPolicy.parse(url) else { return }
        await route(link)
    }

    func route(_ link: AppLinkRequest) async {
        guard link.isKnown else {
            // 本 scheme 未知/坏目标：回发现页根部 + 顶部提示（K4）。
            closeOverlays()
            root.selectedTab = .discover
            root.discoverPath = []
            root.setLinkNotice(AppLinkPolicy.unknownNotice)
            return
        }
        root.clearLinkNotice() // 已知路由成功即清掉上次的未知提示
        switch link.route {
        case .discover:
            closeOverlays()
            root.selectedTab = .discover
            root.discoverPath = []
        case .favorites:
            closeOverlays()
            root.selectedTab = .favorites
        case .recognize:
            closeOverlays()
            root.selectedTab = .recognize // 打开识曲页；自动开录只属于 Intent（K5）
        case .downloads:
            closeOverlays()
            root.selectedTab = .downloads
        case .settings:
            closeOverlays()
            root.selectedTab = .settings
        case .search(let keyword):
            closeOverlays()
            let trimmed = keyword?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let trimmed, !trimmed.isEmpty {
                root.openSearch(keyword: trimmed, scope: .all)
            } else {
                root.openSearch(keyword: nil, scope: .all) // 空 q → 搜索页初始态（idle）
            }
        case .player:
            // 有当前曲才开播放页；没有就回发现页根部（K4），不白屏。
            guard player.current != nil else {
                closeOverlays()
                root.selectedTab = .discover
                root.discoverPath = []
                return
            }
            root.showsSidebar = false
            player.openPlayer()
        }
    }

    /// 关播放页 + 收侧栏（深链/Intent 的统一前置；播放页开关由 `RootShellView` 的 `.onChange` 同步）。
    private func closeOverlays() {
        player.closePlayer()
        root.showsSidebar = false
    }
}
