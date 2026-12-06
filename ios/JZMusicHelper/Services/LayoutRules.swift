import Foundation

// MARK: - 版式规则（纯函数）
//
// 与 SwiftUI 无关，CI 的 logic-tests 可以直接断言。视图侧只负责把它们套到布局上
// （见 Views/ReadableWidth.swift）。
enum LayoutRules {

    /// iPad / 横屏下的内容最大宽度：单列 700 居中（设计口径见 IOS-IA-SCREENS §4.1）
    static let maxContentWidth: Double = 700

    /// 给定可用宽度，返回内容应占的宽度：
    ///   · 已知且比上限窄 → 原样（iPhone 竖屏 393 就是 393）
    ///   · 比上限宽 → 截到 700（iPad 1024 / 横屏 852）
    ///   · 未知（0 / 负数 / NaN）→ 直接给上限，让调用方按 700 布局
    static func contentWidth(available: Double, max: Double = maxContentWidth) -> Double {
        guard available.isFinite, available > 0 else { return max }
        return min(available, max)
    }

    /// 是否属于"宽屏"（需要居中限宽）：≥ 768 视为 iPad 竖屏起步宽度
    static func isWide(_ available: Double) -> Bool {
        available.isFinite && available >= 768
    }

    /// 播放页内容宽度：**必须钉在屏幕上，钉死。**
    ///
    /// 为什么单独抽出来当一个纯函数：第四轮老板录屏里播放页是"整页横向溢出"——
    /// 顶部收起/更多、歌名歌手、模式与下载、进度两端时间全被推到屏幕外，只剩居中那三个键。
    /// 起因是外层给到播放页的宽度比屏幕还宽（全屏 cover + 模糊背景这类组合会偶发），
    /// 而旧版式全靠 `Spacer` 把元素顶到两头，一宽就顶出屏幕。
    ///
    /// 口径：
    ///   · 可用宽度有效且不超过屏幕 → 原样用（iPhone 竖屏 393 就是 393）
    ///   · 可用宽度无效（0 / 负数 / NaN / ∞）或比屏幕还宽 → 退回屏幕宽
    ///   · iPad 之类宽屏再限 700（与其它页面的 `readableWidth` 同口径）
    static func playerWidth(available: Double, screen: Double) -> Double {
        let cap = (screen.isFinite && screen > 0) ? min(screen, maxContentWidth) : maxContentWidth
        guard available.isFinite, available > 0 else { return cap }
        return min(available, cap)
    }

    /// 播放页里相邻两块之间的**最小**间距（r63「封面撑满型」）。
    ///
    /// 第六轮老板截屏：封面到功能键那块留白被压到 64pt 之后，富余高度全堆到了播放键下面
    /// ——"进度条下方还有一大段空着的"。根因是整列**顶端对齐**：富余空间不会自己消失。
    /// 现在改成整列铺满（外层 VStack 高度 = 屏高，各段之间用等权 `Spacer`），
    /// 这个值只作为 `Spacer(minLength:)` 的下限：小屏上别挤成一团，大屏上富余由 Spacer 均分。
    static func playerGap(availableHeight: Double) -> Double {
        guard availableHeight.isFinite, availableHeight > 0 else { return 16 }
        return min(max(availableHeight * 0.02, 12), 24)
    }

    /// 播放页封面边长（r63「封面撑满型」）：让封面吃掉富余高度，其余元素铺满整屏。
    ///
    /// 口径：先把「除封面以外那些块的固定高度」估成 `chromeHeight`（顶栏 48 + 标题/标签 95 +
    /// 功能键 52 + 进度 40 + 播放键 72 + 底部呼吸 ≈ 380），剩下的高度 72% 给封面、28% 留给间距。
    /// 再限制「不超过屏宽 − 左右各 28pt」，夹在 140…380。
    /// 为什么不用"扣到精确"的算法：字体/动态字号一变，固定高度就变，估一个小常数比逐块测量稳，
    /// 而且间距是 `Spacer`，估偏了也会被它吸收。
    static func playerCoverSide(width: Double, height: Double) -> Double {
        let w = (width.isFinite && width > 0) ? width : 393
        let h = (height.isFinite && height > 0) ? height : 852
        let byWidth = w - 56
        let byHeight = (h - chromeHeight) * 0.72
        return max(140, min(min(byWidth, byHeight), 380))
    }

    /// 播放页除封面以外的块大致占掉的高度（估出来的常数，见 `playerCoverSide`）
    static let chromeHeight: Double = 380
}

// MARK: - 迷你播放条占位（纯函数）
//
// 第六轮老板反馈 ⑦："悬浮条和底层栏最后一条记录之间空隙太大，要严丝合缝。"
// 根因：条子本体 56 + 上下各 4 内边距 = 64，而列表末尾让了 `56 + 16` 的占位、又额外
// padding 了 32 —— 于是最后一条和条子之间空出 40pt。这里把"该让多少"钉成一个数。
enum MiniPlayerMetrics {

    /// 列表末尾该让出的高度：条子本体 56 + 8 的呼吸。
    ///
    /// v2.4.85 起迷你条的底衬高度正好等于卡片（56，见 `barCardTop`），底衬上不再多垫 4pt；
    /// 这里的 8pt 纯粹是「最后一条不要贴着条子」的呼吸，不再和底衬高度绑在一起。
    static let barHeight: Double = 56 + 4 + 4

    /// 没在播歌时的页面底部呼吸（列表最后一条不要贴着屏幕边缘）
    static let idleBottomInset: Double = 24

    /// 列表末尾应该让出的高度：在播歌时**正好等于条子高度**（最后一条紧贴条子上沿）
    static func listBottomInset(playing: Bool) -> Double {
        playing ? barHeight : idleBottomInset
    }

    // MARK: 批量处理栏的接缝（2026-11-23 老板口径）

    /// 迷你条**卡片本体**的高度 = 卡片上沿距容器底边的高度。
    ///
    /// 老板（2026-11-23）："处理栏我希望跟播放悬浮栏严丝合缝（如果播放栏显示的话/如果正在播放歌曲的话），
    /// 当没有播放歌曲的时候我希望处理栏和底层栏严丝合缝。"
    ///
    /// r78 时迷你条上面还垫着 4pt 的页面底色（底衬比卡片高 4），处理栏贴上 56 会被那 4pt
    /// 盖住/隔开；现在 `MiniPlayerOverlay` 里卡片**贴顶**、底衬高度正好等于卡片，
    /// 于是「56」就是那条接缝本身。改了 `Tokens.Size.miniPlayerHeight` 这里也要跟着改
    /// （`ios/SelfTest` 有断言钉住两者相等）。
    static let barCardTop: Double = 56

    /// 「批量处理栏」该贴在哪儿：在播歌时贴迷你条卡片上沿，没播歌时贴底层 Tab 栏上沿（0）。
    static func batchBarBottomInset(playing: Bool) -> Double {
        playing ? barCardTop : 0
    }

    /// 处理栏本体高度：44 的可点高度 + 上下各 4。
    /// 视图（固定高度）与「列表该让多少」共用这一个数，别再各写一套。
    static let batchBarHeight: Double = 52
}

// MARK: - 歌词浏览手感（纯函数）
//
// 第五轮老板反馈 ⑤⑥⑦，全是**手感**问题，改坏了界面不会崩，只会表现为"还没看清就弹回去"
// "没点歌词却跳了""在歌词页一划就把播放页关了"。抽成纯函数，CI 能钉住这些阈值。
enum LyricsUXRules {

    /// 用户滑过歌词后，停留这么多秒没有新操作，就自动回到当前唱的那一句。
    ///
    /// 为什么是 4 秒：旧版一停手就立刻 `scrollTo` 回当前行，老板"还没来得及点就弹回去了"；
    /// 4 秒够看清两三行、也够点中想跳的那句，又不会让人以为自动跟随坏了。
    static let dwellSeconds: Double = 4

    /// 一次点击允许的最大位移（pt）：超过就按"滑动"处理，不跳歌。
    /// 之前整行铺满宽度、还带 4pt 上下留白，手指扫过就算点了；现在只认字上的一小块。
    static let tapMaxMovement: Double = 8

    /// 一次点击允许的最长按压（秒）：长按、拖拽都不算。
    static let tapMaxDuration: Double = 0.5

    /// 滑动结束后这段时间内的"触摸"只当刹车，不当点击（`ScrollView` 惯性滚动时点一下会停住，
    /// 这一下不能顺带跳歌）。
    static let tapCooldownAfterScroll: Double = 0.35

    /// 是不是一次有效点击（没怎么动、也没按太久）
    static func isTap(moved: Double, duration: Double) -> Bool {
        guard moved.isFinite, duration.isFinite else { return false }
        return abs(moved) <= tapMaxMovement && duration >= 0 && duration <= tapMaxDuration
    }

    /// 停留够了没有（`secondsSinceInteraction` = 距上次滑动/点击的秒数）
    static func shouldResumeFollowing(secondsSinceInteraction: Double) -> Bool {
        guard secondsSinceInteraction.isFinite else { return true }
        return secondsSinceInteraction >= dwellSeconds
    }

    /// 滑动结束后多久内的触摸要当成"刹车"
    static func isTapCoolingDown(secondsSinceScrollEnd: Double) -> Bool {
        guard secondsSinceScrollEnd.isFinite else { return false }
        return secondsSinceScrollEnd < tapCooldownAfterScroll
    }

    /// 滚动的**提前量**（毫秒）。**r74 起为 0**。
    ///
    /// r65 老板说"歌词统一都是滚动晚了一些"，当时给滚动加了 220ms 提前量去抵消动画时长。
    /// 但 r74 老板把口径定死了：「LRC 每句前的中括号时间戳就是该句出现的时刻，除非 LRC 文件
    /// 本身错，否则滚动必须与时间戳严格对应」。提前量等于**故意让滚动比时间戳早 220ms**，
    /// 与这条口径冲突，所以归零：滚动与高亮用同一个下标（同一时刻）。
    /// 动画时长也压到 0.18s，尽量做到"时间戳一到就在中间"（见 `NowPlayingView.scroll`）。
    static let scrollLeadMs: Int = 0

    // MARK: seek 之后的歌词时钟（第二十二轮重做）

    /// 播放头报回来的位置与 seek 目标相差多少毫秒以内，算"已经落地"。
    /// 真机远端流落地后仍可能有几十到几百毫秒的偏差，1.2 秒足够宽松；
    /// 超过它说明播放头还停在旧位置（seek 没走完）。
    static let seekLandToleranceMs: Int = 1200

    /// seek 之后**最多**按"目标位置"显示多久（乐观窗口）。
    ///
    /// 旧实现（r77）是"等播放头追上目标才解保护，兜底 10 秒"，而且中途会**直接 return 冻住**
    /// 高亮（老板 r85："一跳就瞬间对不上、滚动时间也不对"）。
    /// r86 改成 1.5 秒乐观窗口后仍有残留：真机上 seek 落地常要 2~4 秒（FLAC/远端流），
    /// 窗口一到就切回**旧位置** → 高亮先跳到错误的一行、落地后再弹回来（录屏 04:23 里
    /// 拖到 3:21 显示 3:15 那一行就是这么来的）。
    ///
    /// 现在的口径：窗口放宽到 8 秒，期间**一直用目标位置**（不冻住、也不回退成旧位置）；
    /// 播放头落到目标 ±`seekLandToleranceMs` 内立刻切回真实位置。8 秒足够任何真机 seek 落地；
    /// 万一真没落地（极罕见），到期后也只能用真实位置——但那时界面早就该跟音频走了。
    static let seekOptimisticMaxSeconds: Double = 8.0

    /// 跳转后这一拍该用哪个位置推歌词（纯函数，CI 有断言）。
    /// **没有 `.wait`**：任何时刻都必须给出一个位置，否则就是"冻住"。
    enum SeekClockSource: Equatable {
        /// 用播放头真实位置（已经落地，或乐观窗口到期）
        case usePosition
        /// 用 seek 目标位置（播放头还报旧值，但窗口还没到期）
        case useTarget
    }

    /// - Parameters:
    ///   - positionMs: 播放头当前报的位置（毫秒，**不含**用户偏移）
    ///   - targetMs: 这次 seek 的目标（毫秒，不含偏移）
    ///   - optimisticExpired: 乐观窗口到期了没有
    static func seekClockSource(positionMs: Int, targetMs: Int,
                                optimisticExpired: Bool) -> SeekClockSource {
        if abs(positionMs - targetMs) <= seekLandToleranceMs { return .usePosition }
        return optimisticExpired ? .usePosition : .useTarget
    }

    // MARK: 点歌词跳转的"等它唱到"钉子

    /// 点歌词跳转后允许"提前多少毫秒仍算落在这一行"。
    ///
    /// 真机上 seek 常落到目标前 200~600ms（关键帧对齐），2.5 秒足够覆盖这种情况；
    /// 再远就不是"落点误差"而是用户改了意图（拖进度条 / 换歌），此时不该继续钉住旧行。
    static let lyricSeekHoldToleranceMs: Int = 2500
}

// MARK: - 播放页下拽收起（纯函数）
//
// r65 老板："播放页手指下滑关闭播放页有点太不灵敏了，可以再灵敏一点，但不要影响歌词逻辑，
// 歌词上下滑动还是不能退出播放页。"
//
// 旧口径：位移 > 110pt，或预测位移 > 280pt → 关。实测手感很钝：手指要划掉四分之一屏才关得掉。
// 现在的口径（都调小，但保留"必须确实在往下拽"的约束，避免横滑/轻点误关）：
//   · 位移 ≥ 56pt 就关（约一个半指节的行程）
//   · 或者预测位移 ≥ 170pt（快速轻扫那一下）
// 歌词页压根不挂这个手势（见 NowPlayingView.page），所以调灵敏不会影响歌词上下滑。
enum PlayerDismissRules {

    /// 手指移动超过这个距离才算"在拽"（低于它当成轻点，交给按钮/双击）
    static let minDragDistance: Double = 8

    /// 松手时位移达到这个值就关（旧版 110，太钝）
    static let dismissDistance: Double = 56

    /// 或者"再滑一点点就到位"的预测位移达到这个值（快速轻扫）
    static let dismissPredictedDistance: Double = 170

    /// 松手判定：位移够远，或者预测位移够远
    static func shouldDismiss(translation: Double, predicted: Double) -> Bool {
        guard translation.isFinite, predicted.isFinite else { return false }
        guard translation > 0 else { return false }
        return translation >= dismissDistance || predicted >= dismissPredictedDistance
    }
}

// MARK: - 歌词偏移：**按单曲**记（纯函数）
//
// r71 老板："其他歌曲的歌词滚动原来还是准的、现在又不准了。"
//
// 根因不是渲染，是**偏移是全局的**：播放页那三个「慢一点 / 归零 / 快一点」以前直接改
// `SettingsStore.lyricOffsetMs`（UserDefaults 里一个数），于是为了对齐某一首（尤其《发如雪》
// 这种取不到词、只能反复按按钮的歌）调出来的偏移，会同时把**其它所有歌**一起推走。
// 老板看到的"别的歌本来准、现在不准"，就是这条全局量被改过之后的样子。
//
// 现在的口径：
//   · 播放页的微调只作用于**当前这首**（按 `Song.id` = 平台_ID 存一条绝对值，0 也存）；
//   · 设置页那个滑杆是**默认值**（没被单独调过的歌都用它）；
//   · 「归零」把这一首写成 0，设置页另有一个"清空所有单曲偏移"。
enum LyricOffsetRules {

    /// 偏移上下限（毫秒）：±2000 是第四轮定的，真机上前奏差几秒也调得动
    static let limitMs: Int = 2000

    /// 一次微调的步进（播放页三个胶囊每点一下）
    static let stepMs: Int = 200

    static func clamp(_ value: Int) -> Int {
        min(max(value, -limitMs), limitMs)
    }

    /// 这首实际生效的偏移：单曲绝对值优先（含 0），没有就用默认值
    static func effective(global: Int, perSong: [String: Int], songID: String?) -> Int {
        if let songID, let own = perSong[songID] { return clamp(own) }
        return clamp(global)
    }

    /// 微调之后这首的值（`byMs` 可正可负；结果照样夹在 ±2000）。
    /// 起点是**当前生效值**，不是默认值——否则在"默认值非 0 + 已单独调过"时会跳一下。
    static func adjusted(global: Int, perSong: [String: Int], songID: String?, byMs: Int) -> Int {
        clamp(effective(global: global, perSong: perSong, songID: songID) + byMs)
    }
}

// MARK: - 歌词缓存上限（纯函数）
//
// 第四十轮：老板要"可缓存歌曲数量"能在设置页里改。以前它是 `LyricsService` 里写死的
// `cacheLimit = 200`，用户既看不见也改不了——缓存多了占内存，少了又反复重下。
//
// 为什么单独抽出来：这个数既要被设置页（Stepper 的上下界）、SettingsStore（初始化夹紧）、
// `LyricsService`（裁剪时机）三处读，还要能被 CI 断言住"脏数据不会把缓存卡到 0 首"。
enum LyricsCacheRules {

    /// UserDefaults 键。`LyricsService` 直接读这个键（它是 actor，不依赖 SettingsStore）
    static let key = "lyrics_cache_limit"

    /// 默认 200 首：与写死那版一致，升级后行为不变
    static let defaultLimit = 200

    /// 下限 50：少于这个数，正常听歌都会反复重下同一批词
    static let minLimit = 50

    /// 上限 1000：一首词几十 KB，1000 首也就几十 MB，再多没有意义
    static let maxLimit = 1000

    /// 设置页 Stepper 的步进
    static let step = 50

    /// 把任意输入夹进合法区间；`nil` / 0 / 负数一律回默认值
    static func clamp(_ value: Int) -> Int {
        guard value > 0 else { return defaultLimit }
        return min(max(value, minLimit), maxLimit)
    }
}

// MARK: - 下载保存位置的路径文案（纯函数）
//
// 老板真机反馈（第四十轮补丁）："设置页面显示的只有一个 Music，我要把完整的路径显示出来，
// 像之前版本一样"。路径本身来自系统（App 容器 / iCloud Drive / 别的 App 容器），
// 但"怎么显示成人能读的面包屑"是纯字符串规则，抽出来让 CI 钉住——
// 这条文案错了不会崩，只会让老板在「文件」App 里找不到自己的歌。
enum DownloadPathRules {

    /// 默认根目录名。老板口径（第四十轮补丁 3）：
    /// `文件 › JZ 音乐 › Download › Music`，所以根是 `Download`，音频再进一层的 `Music`。
    static let defaultFolderName = "Download"

    /// 根目录下的三个子目录（老板："歌曲 / 歌词 / 封面各放一个文件夹"）
    static let musicSubfolder = "Music"
    static let lyricsSubfolder = "Lyrics"
    static let coverSubfolder = "Cover"

    /// 三个子目录的说明（设置页一行小字）
    static var foldersSummary: String {
        "\(musicSubfolder) · \(lyricsSubfolder) · \(coverSubfolder)"
    }

    /// 默认位置的面包屑
    static var defaultPathText: String {
        "文件 › JZ 音乐 › \(defaultFolderName)"
    }

    /// 把磁盘路径翻成「文件」App 里那种面包屑
    ///
    /// - Parameters:
    ///   - path: 目录的绝对路径（`url.standardizedFileURL.path`）
    ///   - home: App 容器根（真机 `NSHomeDirectory()`；CI 上也可以传任意值做断言）
    static func breadcrumb(path: String, home: String = NSHomeDirectory()) -> String {
        if let range = path.range(of: "/com~apple~CloudDocs") {
            return "iCloud Drive" + suffix(path, from: range.upperBound)
        }
        let documents = home + "/Documents"
        if path == documents { return defaultPathText }
        if documents == home { return defaultPathText }
        if path.hasPrefix(documents + "/") {
            return "文件 › JZ 音乐" + suffix(path, from: path.index(path.startIndex, offsetBy: documents.count))
        }
        if path.hasPrefix(home + "/") {
            return "文件" + suffix(path, from: path.index(path.startIndex, offsetBy: home.count))
        }
        // 别的 App 的容器 / 外置盘：给末两级（调用方还会另给绝对路径）
        let parts = path.split(separator: "/").map(String.init)
        guard let last = parts.last else { return "文件" }
        if parts.count >= 2 { return "文件 › " + parts[parts.count - 2] + " › " + last }
        return "文件 › " + last
    }

    /// 用户在「新建文件夹」里输入的名字 → 真正可用的文件夹名
    ///
    /// 空 / 只有空格 / `.` / `..` → nil（调用方给一句人话）；
    /// 带 `/` 一律换成 `_`（多层路径不是这里支持的输入，也不该让用户写出子目录）。
    static func sanitizedFolderName(_ raw: String) -> String? {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "_")
        guard !cleaned.isEmpty, cleaned != ".", cleaned != ".." else { return nil }
        return cleaned
    }

    /// `/a/b` → ` › a › b`（空串 → ""）
    private static func suffix(_ path: String, from index: String.Index) -> String {
        let parts = path[index...].split(separator: "/").map(String.init)
        guard !parts.isEmpty else { return "" }
        return " › " + parts.joined(separator: " › ")
    }
}

// MARK: - 按压反馈的时间轴（纯函数）
//
// 第三十七轮：老板真机反馈"长按 OK、短按几乎没反馈"。根因是快速点按时 `isPressed`
// 可能在**同一帧内** true→false，SwiftUI 没有保证中间态一定渲染；0.14s 的下压动画
// 还没来得及起帧就被回弹覆盖。修法是本地维护一个 `shown`，按下立刻为 true，
// 松手时若按下时长不足最小值就补齐再回落——短按也一定亮够几帧。
//
// 第四十五~四十八轮（2026-12-04，老板对着 12-04 的录屏逐帧拆解）留下的三条经验：
//   · 起手那 2 帧必须肉眼可见（半径 15px、12% 白的小圆在深色列表上等于没变化，
//     **这才是"延迟感"的真凶**，不是填充时长）；
//   · 铺满后不要留 6~7 帧"满亮静止"（约 200ms 等于没动），恢复要在页面盖住之前开始；
//   · 按下那一帧不要同时出现"45% 整行灰块 + 更亮的核心"——**两种灰 + 一道硬边**就是
//     老板说的"杂乱、不简约"；也不要把唯一的扩散圆改成宽羽化柔边（会像整片糊上去）。
//
// 第四十九~五十四轮走过的路（保留结论，避免有人再把"径向核心"加回来）：
//   · 径向扩散圆 + 宽羽化：看起来像整片糊上去，老板说"没有扩散的视觉效果"；
//   · 单层均匀 18%：老板说"不光是亮度的问题"；
//   · 底层 18% + 核心 15%（v2.4.177）：老板明确否掉——**LP 不是两层**。
//
// 第五十五轮（2026-12-06，老板："LP 的点击反馈不是两层，是 1 层：没有点击高亮后再次扩散，
// 就是直接 1 层高亮扩散；而且是从中间向两边扩散，不是我们现在中间向上下扩散"）。
// 把 12-04 的 LP 参考片按 30fps 重新逐帧量了一遍（tools/probes/lp_*_2026_12_06.py）：
//   · **只有一层**：整块高亮是同一个灰度——短按 45/255 ≈ 18%，按住后 79/255 ≈ 31%，
//     没有"底 + 更亮的核心"两级，也没有中心热斑（行左/中/右灰度差 ≤ 1）。
//   · **只往左右长**：高亮高度从第一帧就是整行（59px，全程不变），宽度从 52% 铺到 100%：
//     左边缘 79px → 0、右边缘 362px → 539px，同时向两边走。
//   · 短按：0.73s 起手 → 0.87s 铺满（约 0.14s）→ 0.90s 开始淡 → 1.07s 归零（约 0.17s）。
//   · 长按：按住约 0.25s 后同一层从 18% 提到 31%（45→79），松手后 0.30s 淡掉。
// 所以这一轮把 v2.4.177 的"底层 18% + 径向核心 15%（scaleEffect 双向放大）"整段删掉，
// 换成一条**整行高、只横向铺开**的单层亮带。径向核、羽化、两层叠加都不再存在。
//
// 第五十六轮（2026-12-06，老板："肉眼上看起码不是圆角；动画略显死板"）：
// 把 v2.4.178 的录屏（23:22）和 LP 的参考片放同一把尺子上量：
//   · 圆角：LP 慢速铺开时前缘几乎竖直（68px 高只差 5px），是**直角**；
//     我们是 RoundedRectangle(8) + scaleEffect，移动的边带圆角、还被缩放压扁 → 看着"圆"。
//   · 死板：归一化同一条时间轴——LP 宽度 53%/65%/89%/97%/100%，我们 66%/80%/91%/97%/100%。
//     LP 是**慢起步**（easeInOut），我们是**猛地弹到 66% 再匀速爬**（easeOut）；
//     而且 LP 的亮度首帧就到 69%、第 3 帧 100%，比宽度先到位——两条曲线是分开的，
//     我们绑成一条，看起来像"一块板被拉出来"，不像"光铺开"。
//
// 第五十七轮（2026-12-06，老板："短按已经可以了，但长按还没优化好；
// LP 的方式应该就是长按的方式加快了速度"）——把 LP 的长按（12-04 参考片 6.05~8.35s）
// 按 0.1s 粒度重新剖开，发现它是**两层在动**，但看起来是"一个亮区在长大"：
//   · 底层：整行 18%（灰 45）在 0.2s 内铺满，之后一直不动；
//   · 亮区：31%（灰 79）从按压点往外长，宽度 33% → 57% → 77% → 93% → 100%，
//     从按下算约 0.13s 起、0.77s 满（约 0.55~0.64s），**按住的那一秒一直在动**。
// 我们 v2.4.179 的长按是：0.16s 铺满 18% → 原地跳到 31%，**按住时画面没有任何位移**，
// 所以显得"死"。这一轮把长按改成"亮区持续长大"：
//   · 前 0.16s = 短按那一层（18% 铺满）——**短按就是这套动画只跑前半段**；
//   · 之后亮区（再叠 0.159，合起来 31%）从中间长满整行，0.50s easeOut；
//   · 松手按短/长各自的时长淡出。
//
// 第五十八轮（2026-12-06，老板："这个长按和 LP 相差还挺大"）——把两边都按 0.1s 粒度对齐量，
// 差的是三个量，不是亮度、也不是总时长：
//   · **亮区出现太晚**：LP 按下 0.10s 亮区就已经 33% 宽；我们 0.18s 才从 0 宽开始冒头。
//   · **亮区起点错**：LP 五次按压首帧亮区中心在 200~235px（行宽 540 → 37%~44%），
//     我们长在正中 270 → 前半秒"左边亮"和"中间亮"完全两个观感。
//   · **初宽错**：LP 一出现就是 33% 宽（不是从点长起来），我们是从 1px 开始长。
// LP 的起点会跟着手指走（每次按压中心略有不同），我们拿不到触摸点，用 0.41 近似。
enum PressTiming {

    /// 普通按钮（播放/暂停、工具按钮）：最短可见 160ms
    static let minVisible: Double = 0.16

    // MARK: 行的单层亮带（第五十五轮，逐帧量 LP）

    /// 起手宽度占整行的比例。LP 首帧 283/540 ≈ 0.52。
    static let washStartWidth: Double = 0.52

    /// 从 52% 铺到 100% 的时长（easeInOut：慢起步、中段快、末尾收）。
    /// 第五十六轮：0.15 → **0.16**。LP 实测 0.73s→0.87s（约 0.14s）铺满，
    /// 但它的第 1 帧只有 53%、第 3 帧才 89% —— 是一条"先慢后快再收"的曲线，
    /// 不是 easeOut。我们原来用 easeOut，第一帧就跳到 66%，看着像"一块板弹出来"。
    static let washExpand: Double = 0.16

    /// 亮度的淡入时长（和宽度**分开**）。
    /// LP 首帧亮度已到 69%、第 3 帧就 100%，而宽度那时候才 89% —— 亮度是抢先到位的。
    /// 所以这里给 0.10s 的 easeOut，不能和宽度的曲线绑在一起。
    static let washAlphaIn: Double = 0.10

    /// 底色（短按那一层）的亮度：LP 高亮灰度 45/255 ≈ 0.18。
    static let washAlphaTap: Double = 0.18

    /// 长按提亮后整块的目标亮度。
    /// LP 实测灰度 79/255 ≈ 0.31，但它的行背景是纯黑（0），我们的行背景是 14，
    /// 同样 0.31 在我们这儿"和背景的差"只有 63（LP 是 79）——老板说"还是没有 LP 亮"。
    /// 所以这里按**对比度**对齐：0.37 在我们行上渲染出来约 89（差 75），和 LP 的 79 同量级。
    static let washAlphaHold: Double = 0.37

    /// 长按「提亮那一层」盖在底色上的额外不透明度。
    /// 两层叠出来的最终亮度才是 0.31：1 − (1−0.18)(1−x) = 0.31 → x ≈ 0.159。
    /// 也就是说长按不是"整块变亮"，而是**亮区从按压点往外长大**（见 washFill）。
    static var washFillAlpha: Double {
        (washAlphaHold - washAlphaTap) / (1 - washAlphaTap)
    }

    /// 长按亮区开始长大的时刻 —— 这同时是**短按 / 长按的分界**。
    ///
    /// 第六十一轮（2026-12-07，老板："判定这是长按还是短按的时间区间太小了，
    /// 有时候明明是短按判定为长按，直接显示长按点击反馈动画"）：
    /// 以前这里是 0.08s（照 LP 的"按下 0.10s 就有 33% 亮区"对齐）。
    /// 但 LP 那一下是它自己的长按手势触发的；我们是**按下就开始铺**，
    /// 而正常人一次轻点就是 80~150ms —— 等于**每一次轻点都会把长按亮区放出来**。
    /// 现在改成 0.30s：轻点（<0.30s）只走短按那一层，长按才出亮区。
    /// 亮区之后那条 0.80s 的生长曲线**一个数都没动**（老板说 182/183 的扩散动画非常好）。
    static let washFillStart: Double = 0.30

    /// 亮区刚出现时的宽度占整行的比例。
    /// LP 实测第一帧（按下 0.10s）亮区已经是 33%（75..255 px），不是从 0 长起来的。
    static let washFillRatio: Double = 0.33

    /// 亮区中心在整行宽度的哪个位置。
    /// LP 五次按压的首帧中心都在 200~235 px（54 0 宽 → 37%~44%），而行中心是 270 ——
    /// 说明它是**从手指按下的地方**往外长的，不是从行正中。我们拿不到触摸点，
    /// 用 0.41 近似（标题一带，也就是最常按的位置）。
    static let washAnchor: Double = 0.41

    /// 长按亮区从 33% 长满整行的时长。
    /// LP 实测：0.10s 起 33% → 0.24s 57% → 0.37s 77% → 0.50s 92% → 0.73s 100%（约 0.63s）。
    /// 第五十九轮：0.60 → **0.80**，曲线也从 easeOut 改成 easeInOut。
    /// 老板说"扩散速度要比现在慢上许多"——实测我们那条 easeOut 前段太冲（0.14s 就跑到 45%），
    /// 而且 v2.4.181 被 0.41 起点的旧 bug 卡在 89% 不动，看着像"冲到一半停了"。
    /// 现在改成"慢起、匀速、缓收"。**第六十一轮没动它**：老板点名 182/183 的扩散动画非常好，
    /// 只把起点门槛从 0.08s 挪到 0.30s，曲线原样保留。
    /// 所以从按下到长满约 1.10s（0.30 + 0.80），长按的观感和以前一致，只是"要按够才算"。
    static let washFill: Double = 0.80

    /// 长按亮区两端的**弧**半径（pt）。
    /// LP 实测：亮区前缘在行的上下两端各内缩约 6px（行高 72px）——不是直角，也不是小圆角，
    /// 是一条半径约 110px（≈77pt）的大弧。我们的行高是 111px，按同比例取 85pt
    /// （弧在上下边缘的内缩 ≈ 13px）。
    static let washArcRadius: CGFloat = 85

    /// 短按松手的淡出。LP 实测 45→0 约 0.17s。
    static let tapFade: Double = 0.17

    /// 长按松手的淡出。LP 实测 79→0 约 0.30~0.37s。
    static let holdFade: Double = 0.30

    /// 铺开最晚多久收工（留 1 帧余量再淡出，避免"还没长满就先退"）。
    static var washSettled: Double { washExpand + 0.02 }

    /// 点歌条后延迟执行**开播放页**（口径不动：0.30s，弹页动画 0.12s 盖住行）。
    /// 注意：起播与「记录最近」**不**跟着延后（老板要"耳朵比眼睛快"）。
    static let rowActionDelay: Double = 0.30

    /// 播放页从弹出到把这一行盖住：录屏实测 3~4 帧（约 0.10~0.12s）
    static let pageCoversRow: Double = 0.12

    /// 播放页把这一行完全盖住要多久（弹页 + 盖住）。
    static var handoffToPage: Double { rowActionDelay + pageCoversRow }

    /// 松手后还要补多久（秒），用于普通按钮的延迟回落；已经按够就返回 0
    static func holdAfterRelease(elapsed: Double, minVisible: Double) -> Double {
        guard elapsed.isFinite, minVisible.isFinite, minVisible > 0 else { return 0 }
        return max(0, minVisible - max(0, elapsed))
    }
}

// MARK: - 按压亮带的几何（纯函数，SelfTest 直接算）
//
// 第六十轮（2026-12-07）：v2.4.183 为了让"长满时四角齐"，把亮带画到行外再 `.clipped()`，
// 当时怀疑它弄坏了下载 tab 的左滑；**第六十一轮查明左滑另有真凶**（根级 `.buttonStyle(.press)`
// 盖到了 List 的 swipeActions，见 `RootTabView` / `DownloadsTabView`），所以这里不必再为
// 左滑牺牲观感。
//
// 第六十一轮（老板："长按曲线扩散到全部词条时后面和 LP 的显示并不一致"）：
// v2.4.184 为了"不越界"，把终点夹在行内、并让**弧半径在最后 12% 收成 0** ——
// 于是扩散到最后会看到"圆头往回收、快到边时再啪一下变齐边"，LP 没有这一拍
// （它的前缘是**跑过屏幕边缘被切掉**的，所以一直贴着边）。
// 现在恢复 182/183 的收尾：两端**始终是满弧**，长满时让弧的"圆头"落到行外
// （`overshoot` = 弧在行上下边缘的内缩 + 8pt），可见部分就是齐边矩形。
// 不再用 `.clipped()`：路径本身可以画到 rect 之外，行外那段在屏幕边缘之外，看不见也点不到。
enum PressWashGeometry {

    /// 亮带的左右边界。
    /// `overshoot` = 终态额外超出行两端的点数（0 = 夹在行内，正是短按那层要的）。
    /// 边界**不做 clamp**：长满时左右各超出 `overshoot`，让弧的圆头落到行外 → 视觉齐边。
    static func span(progress: Double, startHalf: Double, endHalf: Double,
                     anchor: Double, width: Double,
                     overshoot: Double = 0) -> (x0: Double, x1: Double) {
        let p = min(max(progress, 0), 1)
        let startHalfPts = width * startHalf
        let endHalfPts = width * endHalf + max(0, overshoot)
        let half = startHalfPts + (endHalfPts - startHalfPts) * p
        let center = width * anchor
        return (center - half, center + half)
    }

    /// 两端弧的半径：**全程恒定**。
    /// v2.4.184 曾在最后 12% 把它收到 0（为了齐边），结果收尾多了一拍"缩角"；
    /// 现在齐边交给 `overshoot`，半径不再变。
    static func arcRadius(progress: Double, base: Double) -> Double {
        guard base.isFinite, base > 0 else { return 0 }
        return base
    }

    /// 弧在行上下边缘处的内缩（= 视觉上的"曲线"弯下去多少）。
    static func arcInset(radius: Double, halfHeight: Double) -> Double {
        guard radius > 0, halfHeight > 0 else { return 0 }
        let d = radius * radius - halfHeight * halfHeight
        return radius - (d > 0 ? d.squareRoot() : 0)
    }

    /// 长满时两端要超出多少才够"齐边"：至少盖住弧在行上下边缘的内缩，
    /// 再多给 8pt 余量（半径/行高变化时也不会露缺口）。
    static func overshoot(radius: Double, rowHeight: Double) -> Double {
        guard radius > 0.5, rowHeight > 1 else { return 0 }
        return arcInset(radius: radius, halfHeight: rowHeight / 2) + 8
    }
}

// MARK: - 合唱选人小窗（2026-12-05）

/// 播放页点歌手、命中多位时从底部弹的那张小卡。
///
/// 老板第二次反馈："弹出的窗口非常非常大，只不过透明度很高"——上一版只把卡片压低了，
/// 外面还铺着一层跟随 sheet 范围的黑色半透明，看起来就是一扇几乎全屏的窗。
/// 现在外面那层不画了（交给系统自带压暗），窗口只包住卡片；歌手多了在窗内滚动，
/// 不再把卡片撑到半屏。
enum ArtistChooserLayout {

    /// 一行的高度（52 头像 + 上下留白）
    static let rowHeight: Double = 76

    /// 最多露几行，超过就窗内滚动（4 行 ≈ 320pt，一屏不到五分之二）
    static let maxVisibleRows = 4

    /// 卡片上下各 8pt 的内边距
    static let verticalPadding: Double = 16

    /// 内容高度：行数 × 行高，超过上限就封顶
    static func contentHeight(rows: Int) -> Double {
        let visible = min(max(0, rows), maxVisibleRows)
        return Double(visible) * rowHeight + verticalPadding
    }

    /// 要不要窗内滚动
    static func scrolls(rows: Int) -> Bool {
        max(0, rows) > maxVisibleRows
    }
}
