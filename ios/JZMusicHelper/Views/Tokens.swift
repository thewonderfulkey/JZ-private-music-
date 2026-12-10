import SwiftUI

// MARK: - 设计令牌
//
// 全 App **唯一**允许出现颜色/字号/间距数值的地方。设计依据：docs/ios/IOS-UI-DESIGN.md §3–§5。
//
// 约定（评审时按这条查）：
//   · 自定义颜色只有三个：`Color.paper` / `Color.paperElevated` / `Color.vermilion`（= AccentColor）
//   · 其余一律走语义色：`.label` / `.secondary` / `.tertiary` / `.separator`
//   · 字号一律用语义字体（`.title2` / `.body` …），不写 `Font.system(size:)`
//   · 圆角与间距只从这里取，不就地写字面量
enum Tokens {

    // MARK: 颜色

    enum Palette {
        /// 纸底（浅色 #FAF8F3 / 暗色 #0E0D0B）——页面与弹层背景
        static let paper = Color("Paper")
        /// 纸·浮（浅色 #FFFDF8 / 暗色 #1B1916）——卡片、分组行底
        static let paperElevated = Color("PaperElevated")
        /// 朱砂（浅色 #B03A2E / 暗色 #FF8A76）——一屏只允许一处实心使用
        static let vermilion = Color("AccentColor")
    }

    // MARK: 间距（4pt 基数）

    enum Spacing {
        static let xxs: CGFloat = 4
        static let xs: CGFloat = 8
        static let s: CGFloat = 12
        static let m: CGFloat = 16
        static let l: CGFloat = 24
        static let xl: CGFloat = 28
        static let xxl: CGFloat = 32
        /// 页面左右边距（iPhone）
        static let pageMargin: CGFloat = 16
        /// 可点元素最小边长（HIG 44pt 硬指标）
        static let minTapTarget: CGFloat = 44
    }

    // MARK: 圆角（连续圆角）

    enum Radius {
        static let artworkSmall: CGFloat = 8
        static let card: CGFloat = 12
        static let artworkLarge: CGFloat = 16
        static let playerArtwork: CGFloat = 20
        static let sheet: CGFloat = 20
    }

    // MARK: 尺寸

    enum Size {
        static let songRowArtwork: CGFloat = 52
        static let songRowHeight: CGFloat = 72
        static let miniPlayerHeight: CGFloat = 56
        static let playButton: CGFloat = 56
        static let transportButton: CGFloat = 52
    }

    // MARK: 动效

    enum Motion {
        /// 封面 ↔ 歌词
        static let coverToggle = Animation.spring(response: 0.42, dampingFraction: 0.86)
        /// 播放页里整块面板互换（封面 ↔ 歌词、更多菜单回封面）：比封面缩放快半档
        static let panelSwap = Animation.spring(response: 0.34, dampingFraction: 0.90)
        /// 歌词行推进
        static let lyricAdvance = Animation.spring(response: 0.28, dampingFraction: 1.0)
        /// 收藏心跳
        static let favorite = Animation.bouncy(duration: 0.26)
        /// 列表状态切换
        static let stateChange = Animation.snappy(duration: 0.26)
        /// 「定位到正在播放」最后一段滑行（第 84 轮）：不急不弹，落点要稳。
        /// 用 `smooth` 而不是 spring：滚动位置过冲会让人以为"又滚过头了"。
        static let listLocate = Animation.smooth(duration: LocateGlide.durationSeconds)
        /// 逐字染色单字时长（秒）
        static let perCharacterSeconds: Double = 0.14

        // MARK: 第三十二轮（2026-11-18，参照 Light Player 录屏）

        /// 底部栏选中胶囊滑动。
        ///
        /// 2026-12-10（老板 21:49：「底层栏滑动的问题，向切换到听歌识曲看齐」）：
        /// damping 从 0.80 收到 0.88 —— 阻尼 0.80 会过冲约 1.5%，**跨的格数越多越明显**
        /// （从设置切到发现要走 4 格，尾巴那一下的晃动比从识曲切出来大得多）。
        /// 现在长距离和短距离的观感一致：一口气滑到、只留极轻的收尾，不甩。
        static let tabSwitch = Animation.spring(response: 0.33, dampingFraction: 0.88)
        /// Tab 内容交叉淡变（新页 0.985 → 1，旧页 1 → 0）
        static let tabContent = Animation.spring(response: 0.26, dampingFraction: 0.94)
        /// 按下：一按就有，不拖泥带水
        static let pressDown = Animation.spring(response: 0.14, dampingFraction: 0.86)
        /// 松手：比按下去慢一档，像弹簧把手顶回来
        static let pressUp = Animation.spring(response: 0.30, dampingFraction: 0.70)
        /// 识曲麦克风：按下去"陷"一下
        static let micPress = Animation.spring(response: 0.26, dampingFraction: 0.60)
        /// 识曲结果卡：从下方顶上来
        static let resultIn = Animation.spring(response: 0.42, dampingFraction: 0.86)
        /// 识曲阶段文案的短淡入（只动文字，不动整页）
        static let textSwap = Animation.easeOut(duration: 0.18)
        /// 迷你条出现 / 消失
        static let miniPlayer = Animation.spring(response: 0.34, dampingFraction: 0.86)
        /// 识曲出结果时舞台图标的一次轻顶
        static let stagePop = Animation.spring(response: 0.34, dampingFraction: 0.62)

        // MARK: 整块切页（B站榜热歌/二创、歌单广场酷我/网易/热门/最新）
        //
        // 2026-12-10 两轮：先要"滑动不要渐变"，再要"幅度别太大、上下/左右都得整齐"。
        // 结论：这几处必须是**同一套**"整块 move + 交叉淡变"，时长也只有一份。
        /// 旧内容滑出与新内容滑入是**同时**的（不是先出再进——那样中间会空 0.2s，看着像被扫空）
        static let pageSwap = Animation.easeInOut(duration: SlideSwitchMetrics.duration)
    }
}

/// 「整块切页」的口径（B站榜、歌单广场共用）。
///
/// 2026-12-10 18:10 录屏之后定的两条：
/// 1. **位移交给 `.transition(.move(edge:))`**，不要再手写 `offset` + 等待 —— 上一版广场是先滑出、
///    等 180ms、再滑入，中间那 180ms 内容是全透明的（录屏 71s 那一帧：只剩标签和"1,757 张"，
///    卡片墙整片空白），看起来就是"幅度太大、扫空了"。move 是"旧的滑出与新的滑入同时进行"。
/// 2. **方向必须在移除旧视图之前就定好**：`.transition` 的 removal 读的是旧视图**上一次 body
///    求值时**的配置，所以先改方向、下一拍再换内容（见 `PlaylistSquareView.choose`）。
enum SlideSwitchMetrics {
    /// 一次切页的时长（滑动 + 淡变同步，所以只有一个数）
    static let duration: Double = 0.26
}

// MARK: - 语义字体角色
//
// 只做"角色 → 系统样式"的映射，方便统一改；不要在 View 里直接写字号。

enum FontRole {
    static let pageTitle = Font.largeTitle.weight(.bold)
    static let sectionTitle = Font.title3.weight(.semibold)
    static let songTitle = Font.body
    static let songSubtitle = Font.subheadline
    static let metadata = Font.footnote
    static let navInline = Font.headline
    static let playerTitle = Font.title.weight(.bold)
    static let playerArtist = Font.title3.weight(.medium)
    static let lyricCurrent = Font.title2.weight(.bold)
    static let lyricOther = Font.body
    static let button = Font.body.weight(.semibold)
}

// MARK: - 无障碍小工具

extension View {
    /// 把可点区域补到至少 44×44pt（列表行内的小按钮用）
    func minimumTapTarget() -> some View {
        frame(minWidth: Tokens.Spacing.minTapTarget,
              minHeight: Tokens.Spacing.minTapTarget)
            .contentShape(Rectangle())
    }
}
