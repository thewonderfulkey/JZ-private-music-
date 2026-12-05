import Foundation
import Observation

// MARK: - 全局导航状态
//
// 为什么要它：App Intents（快捷指令 / Siri）进来时只拿到"要做什么"，拿不到视图层级。
// 把"当前在哪个 Tab""有没有一条待执行的搜索词""播放页要不要弹"放在这里，Intent 侧只投递请求、
// 视图侧读这份状态，两边都不用互相持有。
//
// 2026-11-16 改版（老板反馈 ⑥）：**搜索不再是 Tab**，入口挪到发现页最上方。
// 2026-11-16 第二轮（老板反馈 ⑤）：**资料库 → 我的收藏**，并挪到发现与识曲之间。
// 2026-11-16 第四轮（老板反馈 ③）：**设置从收藏页右上角挪出来，单独一个 Tab**。
// 所以 Tab 是 5 个：发现 / 我的收藏 / 识曲 / 下载 / 设置，搜索变成发现页 push 出来的页面。
@Observable
final class AppRouter {

    enum Tab: String, CaseIterable, Hashable {
        case discover, favorites, recognize, downloads, settings

        /// 底部栏里显示的单字标签（导航标题仍用「我的收藏」全称）
        var barTitle: String {
            switch self {
            case .discover: return "发现"
            case .favorites: return "收藏"
            case .recognize: return "识曲"
            case .downloads: return "下载"
            case .settings: return "设置"
            }
        }

        /// 未选中（线框）符号
        var symbol: String {
            switch self {
            case .discover: return "house"
            case .favorites: return "heart"
            case .recognize: return "waveform"
            case .downloads: return "arrow.down.circle"
            case .settings: return "gearshape"
            }
        }

        /// 选中（实心）符号
        var filledSymbol: String {
            switch self {
            case .discover: return "house.fill"
            case .favorites: return "heart.fill"
            case .recognize: return "waveform"
            case .downloads: return "arrow.down.circle.fill"
            case .settings: return "gearshape.fill"
            }
        }

        /// VoiceOver 用的完整名称（栏里是"收藏"，读屏要读"我的收藏"）
        var accessibilityTitle: String {
            switch self {
            case .discover: return "发现"
            case .favorites: return "我的收藏"
            case .recognize: return "识曲"
            case .downloads: return "下载"
            case .settings: return "设置"
            }
        }
    }

    /// 当前 Tab（TabView 直接绑它）
    var tab: Tab = .discover
    /// 待消费的搜索词（搜索页取走后置 nil）
    var pendingSearch: String?
    /// 2026-12-05（老板）：程序化打开搜索时顺带指定**搜索范围**。
    /// 播放页点"未收录"歌手时传 `.artist` —— 直接进歌手档，不再落到综合档被同名的别人淹没。
    var pendingSearchScope: SearchScope?
    /// 当前**已经挂在导航栈里的搜索页数量**（搜索页 onAppear +1 / onDisappear -1）。
    ///
    /// 2026-12-05（老板录屏「再次跳转却跳出来了」）：发现页和搜索页都在监听 `pendingSearch`。
    /// 点播放页歌手走兜底时两边同时收到——发现页又推了一个**全新的搜索页**（新实例 @State 是空的），
    /// 旧的那个把 pendingSearch 消费掉，于是播放页一收就露出空页面。
    /// 有这个计数，发现页只在"一个搜索页都没有"时才程序化 push。
    var searchPageDepth: Int = 0
    /// 最近一次"从别处跳到搜索"的请求（给兜底用：万一还是被重开了一个新实例，
    /// 它能在几秒内把这次请求还原出来，不再显示空白搜索页）。
    var lastArtistJump: ArtistJump?

    struct ArtistJump {
        let keyword: String
        let scope: SearchScope
        let at: Date
    }
    /// 2026-12-05（老板）：程序化打开搜索时**不要自动弹键盘**（点歌手兜底进搜索的场景）。
    /// 搜索页消费一次后复位；用户自己点输入框时照常弹。
    var suppressSearchFocus = false
    /// 待消费的"立刻开始识曲"标记
    var pendingRecognize = false
    /// 播放页（全屏）是否展示。点歌 / 点迷你条 / 快捷指令都往这里写。
    var showPlayer = false
    /// 发现页左上角 ☰ 拉出的侧边栏（只在发现页有入口）
    var showSidebar = false
    /// 待消费的「进助眠页」请求：侧边栏点完置 true，发现页 push 完置回 false
    var pendingSleep = false
    /// 助眠页当前是否在屏幕上（迷你条据此隐藏，避免两个播放条打架）
    var sleepPageVisible = false
}

// MARK: - 点歌条的延迟执行（第三十九轮 / 第四十五轮 / 第四十七轮改口径）
//
// 第三十九轮：老板真机录屏"点歌条后高亮还没铺满，悬浮栏/全屏播放页就盖上来"，
// 于是把"播放 + 记最近 + 开播放页"整体延后 `PressTiming.rowActionDelay`。
//
// 第四十五轮：试过把起播和记最近提前到点按当帧（"耳朵比眼睛快"，少等 220ms 才出声）。
//
// 第四十七轮（2026-12-04，老板："有些歌快速点击，反馈一闪而过"）——**起播必须放回来**：
// `player` 是全局 EnvironmentObject，`play()` 一执行就发变更通知、整页重算，
// 行里的按压高亮状态（`RipplePressModifier` 的 @State）会被一起清掉。
// 真机录屏逐帧量到的：**迷你条歌名变掉的那一帧 = 高亮归零的那一帧**（+42.22 → −1.06，
// 没有任何过渡帧），而播放页照旧是 220ms 后才弹。
// 所以「起播提前」省的 220ms，代价是整个点击反馈动画演不完，不划算。
//
// 现在这里负责延后**会改动全局对象、会让整页重算**的那一步：`player.play(...)` 和开播放页。
// 只动 `recentSongs` 的 `recordPlayed` 仍可以立刻做。
@MainActor
enum RowTap {

    private static var pending: Task<Void, Never>?

    /// 给「会改动全局对象 / 会盖住行高亮」的那几步用（起播 + 开播放页）。
    /// 只改独立列表的 `recordPlayed` 可以直接调用，不必塞进来。
    static func afterHighlight(_ work: @escaping @MainActor () -> Void) {
        pending?.cancel()
        pending = Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(PressTiming.rowActionDelay * 1_000_000_000))
            guard !Task.isCancelled else { return }
            work()
        }
    }
}
