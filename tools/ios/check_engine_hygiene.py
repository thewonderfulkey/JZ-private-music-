"""一套引擎 · 静态闸（2026-12-10 老板立的原则）

老板原话：「无论何时，我们的搜索，取流，播放等公用可以通用的引擎就用一套，
这样不乱且不会反复出现错误，代码也更简单，这是原则。」

光靠"记得"是不行的——2026-12-10 这两个 bug 都证明了这一点：
  · `cadac57` 那次"播放范围统一"是**逐个手改 8 个页面**，识曲不在名单里，
    于是它的播放列表至今只有一首，三个月内报了 3 次；
  · B站模块在自己文件里另写了一套 `same()`（歌名互相包含就算同一首），
    绕过了 v2.4.117 为《众》放成《侧脸》立的全局身份引擎，于是播成了 DJ 版。

这个脚本只查四件**能静态判定、而且一旦违反就一定出问题**的事：

R1 播放范围：`playSingle(` 只许出现在 `Services/AudioPlayer.swift`（定义处）。
   任何"点列表里的一行"都必须走 `QueueScope`（或 `play(queue:startAt:)`）——
   写 `playSingle` 就等于把"点中的那一首"当成整份播放列表。
   兜底确实需要单曲的（例如筛着歌手时行不在当前范围内）在行尾加注释
   `// queue-fallback-ok`，并在旁边写一句为什么这里只能是单曲。
   2026-12-11：`playSingle` 本体已删除（最后一个调用点是下载页的兜底，已改成报错），
   这条规则从此是绊线——谁再引出这个名字，闸就红。

R1b 同一类的另一种写法：`play(queue: [` （传一个只有一首的字面量队列）。
   唯一合法的用法是"先播点中的那首、其余后台解析后 append"（榜单类），
   这种要标 `// queue-first-then-append-ok`；漏了 append 就等于又只有一首。

R2 身份判定：`SearchService.searchRanked(` 只许出现在白名单文件里。
   这个搜索的返回是"一堆候选"，**从里面挑一条歌**必须走 `TrackSeedResolver`
   （Services/TrackSeed.swift），它才是全局唯一那套身份口径。
   只把结果**原样展示**（搜索页、发现页热歌池、心动打分池）属于白名单，
   因为那里不做"这是不是同一首歌"的判断。

R3 归一化底座：不许再新增一套"歌名归一化 / 相似度"函数。
   2026-12-10 盘点时全仓库有 5 处（`NameMatch` 是基准，另有 `MetadataMatcher` /
   `SearchRanker` / `StudioPick` / `LddcMatch`）。它们**回答的是不同问题**（见
   `docs/ios/ONE-ENGINE.md` 的对照表），所以没有强行合并；但每多一套，以后调
   "什么算同一首"就要多改一处、漏一处就长出一个 bug。新增必须进白名单并写清
   它回答的是哪个问题。

R4 超时/阈值常量：同一个超时数值不许在 2 个以上文件里各写一遍。
    2026-12-10 盘点：25 处写死的网络超时里，8 秒被抄了 7 遍（6 个文件），
    20 秒 3 遍、15 秒 3 遍、4 秒 2 遍、3 秒 2 遍。同一个数出现在两个文件，
    说明"这件事"没有唯一入口——调一处忘一处，行为就会悄悄漂。
    统一放 `Services/APIClient.swift` 顶部的 `NetTimeouts`，各处引用名字（值一个字都不许变）。

    2026-12-11 补三种漏网的写法（当时本机判据只跑了 17% 的断言，这些一律看不见）：
      · 默认参数：`timeout: TimeInterval = 15`（APIClient 自己抄了 6 份 15）
      · 实例常量：`private let timeout: TimeInterval = 5`（CoverResolver 抄了 5 份）
      · 定义文件不再整文件跳过：`APIClient.swift` 自己的字面量也要参与统计，
        否则"唯一入口"自己就有 7 个第二真值源。
    仍然不查的一种：调用处直接写 `timeout: 12`（没有类型标注）。它不产生新常量，
    但会绕开唯一入口；这一种由 R22 单独管（见下）。

R22 内联超时（2026-12-12 加，接 R4 的漏网写法）：调用处直接写 `timeout: 12` 的，
    只许出现在「每个源自己的等待预算」这 10 个适配器里，总数不许超过 38。
    2026-12-12 盘点：10 个文件、38 处、12 种取值（2/3/4/5/6/8/10/12/15/18/20/25）。
    弱网与起播时长实际由这 38 个数字各自决定，改一处不会全局生效。
    这轮**不动数值**（统一要单独一包、验弱网起播时长），只把口子收紧：
    新文件想写内联超时，先改 INLINE_TIMEOUT_OK_FILES 并写清为什么；总数只许降。

R5 入口画面（2026-12-11 加）：启动图和开屏必须是**同一个固定颜色**。
    老板当天报障："浅色主题打开先黑再白"——启动图用的是会变色的 `Paper`（有深色版），
    系统按"手机是深色"画了黑启动图；界面却被 `.preferredColorScheme` 强制成浅色。
    启动图由系统画、读不到 App 里选的主题，所以它只能固定一种颜色；
    规矩：storyboard 的背景色名 == `Tokens.Palette.splashPaper` 的颜色名，
    且该 colorset 不许有 appearance 变体。

R6 搜索联想面板（2026-12-11 加）：进场不许 `.move(edge: .top)`。
    那会先把面板往上挪"它自己的高度"，于是它从屏幕最上面滑下来、盖住搜索框；
    参照系是搜索框，不是屏幕——用 `.scale(scale:anchor: .top)` 或纯 `.opacity`。

R7 启动图上的图（2026-12-11 加）：必须是 `Assets.xcassets` 里的**单变体**图。
    老板这轮报"开屏白色耳机变黑色耳机"——启动图阶段的图如果带深/浅两套，
    系统按手机深浅取图，就会和 App 里选的主题各走各的。启动图只能用一套颜色的图。

R8 首屏数据（2026-12-11 加）：`BiliChartView` 的 `load()` 里不许 `withAnimation`。
    首屏数据套动画，老板的观感是"点查看全部后列表往下滑一下"，他要直接显示。
    「热歌榜/二创榜」切换的动画（`apply` / `select`）不动，那是他认可的。

R9 榜单行展示（2026-12-11 加）：行的封面/歌名/歌手不许用"解析结果"覆盖。
    老板报「二创榜《雨爱》点击后封面变了」——因为行先用榜单那份信息，等解析落地又换成
    匹配到的歌（`resolved[...]`）。他要"加载出来显示后始终如一"，所以展示只认榜单那份；
    解析结果只用于播放。

R10 诊断不许决定产品行为（2026-12-11 加）：`hadLongGap` 全仓禁用。
    `DownloadsTabView.fillStep` 曾经写成「卡顿过就不铺行」：主线程只要卡过一次 >150ms，
    下载列表的预铺就从 80 行掉回 8 行（`DownloadListPaging.fillTarget` / `firstFrame`）。
    用户看到的是「同一次启动，列表有时铺满、有时只有前几行」，而且取决于刚才卡不卡，
    没法复现。诊断只能写日志、只能在调试界面里显示，不能参与 `guard` / `if`。

R11 启动顺序不许用固定延时排序（2026-12-11 加）：`JZMusicHelperApp.swift` 里禁用
    `Task.sleep` / `asyncAfter`。收藏指纹回填曾经写成「启动后 sleep 3 秒 → 服务里再
    sleep 5 秒 → 每次启动只补 3 首」：300 首没指纹的收藏要 100 次启动才补齐，中间
    用户一直看到重复的收藏，而且没人知道它补到哪了。启动顺序必须等真事件
    （`await LaunchGate.shared.waitForSplash()`），迁移自己要有完成状态，不靠秒数猜。

R1c 队列口径的根（2026-12-11 加）：`QueueScope.pair(` 只许出现在
    `Services/SongListPlay.swift`。`pair` 以前在「点中的歌不在列表里」时**安静地返回
    单曲队列** `([tapped], 0)`——闸只认 `playSingle(` 这个名字，于是用完全合规的写法
    就能让「点一行 = 只播一首」。现在 `pair` 返回可选值，`nil` 必须被处理；
    而处理它的唯一地方就是 `SongListPlay`。

R1d 「点一行 = 这一列当队列」只许有一个入口（2026-12-11 加）：`play(queue:`
    全仓只许出现在 4 个文件——播放引擎定义（`AudioPlayer`）、唯一入口
    （`SongListPlay`）、B 站列表的「先播已解析的、其余陆续 append」（`BiliChart`，
    R1b 白名单同一条）、车载续播/热歌（`CarAudioAutoPlay`）。审计那天 16 个列表页里
    15 个在各自手写这段队列逻辑：同一个动作在不同页播的列表不一样（搜索页用筛后的、
    歌手页用未筛的），下一个人复制哪个模板就继承哪个口径。
    页面里要播一列歌，只有一个写法：`SongListPlay.play(list, tapped:on:)` /
    `SongListPlay.playAll(list, on:)`。

R12 起播状态重置只许有一份（2026-12-11 加）：`AudioPlayer` 的两条公开入口
    （从头播 / 带进度续播）只许转调到唯一的私有实现（`resumeAt:`）。审计那天这段
    20 行状态重置抄了两遍，只差一行 `pendingRestoreSeconds`——下次给播放器加一个
    「必须重置」的状态，改了一处忘一处，车载续播（走带进度那条）就带着上一首的脏
    状态起播，表现为「跳到别处 / 刚播就切」，极难复现。

R13 滚动/键盘的 UIKit 策略只有一个入口（2026-12-11 加）：`delaysContentTouches`
    和 `keyboardDismissMode` 只许在 `Services/ScrollTouchPolicy.swift` 里设置。
    以前为了让按下立刻高亮，每个 `SongRow` 都挂了一个 1×1 的 `UIViewRepresentable`，
    在 `updateUIView` 里往上遍历父链改 `delaysContentTouches`（长列表里每行一次）；
    为了键盘拖动收起，又在每次键盘弹出时 DFS 整棵视图树改 `keyboardDismissMode`。
    现在改为：前者在 `UIScrollView.didMoveToWindow` 装一次全局策略，后者用原生
    `.scrollDismissesKeyboard(.interactively)`。页面里再出现这两个属性就是又开了一套。

R14 Tab 页面只许被「真的点开」时才建（2026-12-11 加）：`RootTabView.swift` 里
    `visited.insert(` 只许 2 处（首次挂载 + `reveal`），且不许再用 `Task.sleep` 串预热。
    v2.4.223 为修「切 Tab 卡 1.36 秒」加过一段「等 2.5 秒后每 600ms 把一个 Tab 塞进
    visited」的预热：效果是 5 个页面的 `.task` / `.onAppear` 在冷启动 2.5 秒后一起
    触发（一波并发请求），而 `FirstVisitReveal` 的淡入在页面还藏着的时候就已经放完
    ——「首次进入有淡入」这个设计从此失效。切 Tab 卡的真根因是页面视图描述整棵重建，
    已经用 `TabPagesContainer: Equatable` 修掉了，不需要假造访问。

用法（仓库根目录）：python tools/ios/check_engine_hygiene.py
退出码 0 = 通过。
"""
from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path("ios/JZMusicHelper")
SRC_DIRS = [ROOT / "Services", ROOT / "Views", ROOT / "Models", Path("ios/JZWidgets")]

# R1：允许定义/使用 playSingle 的文件（只有播放引擎自己）
PLAY_SINGLE_OK_FILES = {
    "Services/AudioPlayer.swift",
}
PLAY_SINGLE_ESCAPE = "queue-fallback-ok"
# R1b：`play(queue: [` 的合法用法只有"先播这一首、其余 append"，必须显式标注
FIRST_THEN_APPEND_ESCAPE = "queue-first-then-append-ok"

# R2：允许直接调 searchRanked 的文件
#   · SearchService.swift —— 定义
#   · TrackSeed.swift     —— 全局唯一的「关键词 → 一条歌」解析器
#   · 其余都是"结果原样展示/进池"，不做身份判断
SEARCH_RANKED_OK_FILES = {
    "Services/SearchService.swift",
    "Services/TrackSeed.swift",
    "Services/DiscoverFeed.swift",      # 热歌池：从候选池里挑，选出的是 Song 本身
    "Services/HeartbeatEngine.swift",   # 心动候选池：同理，打分后进池
    "Views/SearchTabView.swift",        # 搜索页：结果原样展示
    "Views/RecognizeView.swift",        # 识曲：候选由指纹通道给出，另有 RecognizeResolveRules
}

# 白名单里的行也要显式标一下，方便下一个人（以及评审）知道这是"故意的"
SEARCH_RANKED_ESCAPE = "search-pool-ok"

# R3：允许定义"歌名归一化 / 相似度 / 身份键"的文件。
# 新增一个 = 给"什么算同一首歌"再加一个说法，必须说明它回答的是哪个问题。
NORMALIZER_OK_FILES = {
    "Services/NameMatch.swift",      # 基准：同一条录音（布尔 + 证据等级）、身份键、相似度
    "Services/MetadataMatcher.swift",  # 导入歌元数据：候选有多像（0-1 加权分，写回用）
    "Services/SearchRanker.swift",     # 搜索结果去重键（同平台多条只留一条）
    "Services/StudioPick.swift",       # 同一首歌的不同版本归并键（Live/伴奏归组）
    "Services/LddcMatch.swift",        # 网易云歌词候选与歌名的匹配分（0-100，另一套算法）
    # 下面两个只是**拿 NameMatch 的原语拼 key**，自己不算一套口径：
    "Services/DiscoverMergeRules.swift",  # 发现页跨源去重键（normTitle + 歌手 token + 版本类）
    "Services/SearchSuggestRules.swift",  # 搜索联想去重键（identityKey + 歌手 token + 版本类）
}
NORMALIZER_RE = re.compile(
    r"static func (normalize|normTitle|normalizedKey|normalizedCoreName|titleScore"
    r"|titleSimilarity|identityKey|dedupeKey|recordingKey|titleKey)\s*\("
)

# R4：唯一允许定义"网络超时数值"的文件。
# 只认三种写法——`xxx.timeoutInterval = 数字`、`let xxxTimeout: TimeInterval = 数字`
# （static 也算）和默认参数 `timeout: TimeInterval = 数字`。
# `window` / `deadline` / `ttl` 是别的语义（等待窗口、链路截止、缓存寿命），只有带
# `: TimeInterval = 数字` 的默认参数才收（那是"这个函数的超时默认值"）。
TIMEOUT_DEF_FILE = "Services/APIClient.swift"
TIMEOUT_PATTERNS = (
    re.compile(r"timeoutInterval(?:ForRequest)?\s*=\s*([0-9]+(?:\.[0-9]+)?)"),
    re.compile(r"\blet\s+\w*[Tt]imeout\w*\s*(?::\s*TimeInterval)?\s*=\s*([0-9]+(?:\.[0-9]+)?)"),
    re.compile(r"\b(?:timeout|deadline|window|budget)\s*:\s*TimeInterval\s*=\s*"
               r"([0-9]+(?:\.[0-9]+)?)"),
)
# 确实必须单独一个值的（第三方接口限定、探测 vs 抓取），在行尾或上一行标一句
TIMEOUT_DUP_ESCAPE = "timeout-dup-ok"

# R22：内联超时（调用处直接写 `timeout: 12`，没有类型标注）——R4 看不见的那一种。
# 这 10 个文件是"每个源自己的等待预算"，按现状冻结；新增文件要先进这张表。
INLINE_TIMEOUT_OK_FILES = {
    "Services/AudioPlayer.swift",
    "Services/KuwoArtist.swift",
    "Services/KuwoChart.swift",
    "Services/KuwoPlaylist.swift",
    "Services/LyricsService.swift",
    "Services/NeteaseDiscover.swift",
    "Services/PlaylistImport.swift",
    "Services/SearchAdapters.swift",
    "Services/SourceAdapters.swift",
    "Services/URLResolver.swift",
}
INLINE_TIMEOUT_RE = re.compile(r"\btimeout:\s*([0-9]+(?:\.[0-9]+)?)")
INLINE_TIMEOUT_MAX = 38

# R5：启动图 + 开屏必须同一套固定颜色（见文件头）
LAUNCH_STORYBOARD = Path("ios/JZMusicHelper/LaunchScreen.storyboard")
ASSETS_DIR = Path("ios/JZMusicHelper/Assets.xcassets")
TOKENS_FILE = ROOT / "Views/Tokens.swift"
SPLASH_VIEW_FILE = ROOT / "Views/SplashView.swift"
SPLASH_TOKEN = "splashPaper"

# R6：联想面板的进场参照系是搜索框，不是屏幕顶
SUGGEST_VIEW_FILE = ROOT / "Views/SearchTabView.swift"
SUGGEST_MOVE_ESCAPE = "entry-from-screen-top-ok"

# R7：启动图上的图必须是资产目录里的单变体图
SPLASH_IMAGESET_DIR = ASSETS_DIR
# R8：首屏数据不许套入场动画
BILI_VIEW_FILE = ROOT / "Views/BiliChartView.swift"
BILI_LOAD_ESCAPE = "first-load-animated-ok"
# R9：榜单行的展示字段只认榜单那一份，不许被解析结果覆盖
BILI_DISPLAY_BAD = ("resolved[item.id]?.picURL", "resolved[item.id]?.name")
# R10：诊断不许决定产品行为。`hadLongGap` 曾经直接写在铺行的 guard 里（见文件头）。
DIAG_LEAK_BAD = "hadLongGap"
# R11：启动顺序只许等事件（LaunchGate），不许用秒数猜（见文件头）。
APP_ENTRY_FILE = ROOT / "JZMusicHelperApp.swift"
STARTUP_DELAY_BAD = ("Task.sleep", "asyncAfter")
# R1c：`QueueScope.pair` 只有唯一入口自己可以调（它负责处理 nil）。
QUEUE_PAIR_OK_FILES = {"Services/SongListPlay.swift"}
# R1d：`play(queue:` 只许出现在这几个文件（见文件头）。
QUEUE_PLAY_OK_FILES = {
    "Services/AudioPlayer.swift",
    "Services/SongListPlay.swift",
    "Services/BiliChart.swift",
    "Services/CarAudioAutoPlay.swift",
}
# R12：起播状态重置只许有一份（见文件头）。
PLAYER_FILE = ROOT / "Services/AudioPlayer.swift"
PLAYER_PLAIN_ENTRY = "func play(queue songs: [Song], startAt start: Int) {"
PLAYER_RESUME_ENTRY = ("func play(queue songs: [Song], startAt start: Int, "
                       "positionSeconds: Double) {")
PLAYER_SINGLE_IMPL = ("private func play(queue songs: [Song], startAt start: Int, "
                      "resumeAt: Double?)")
# R13：滚动/键盘的 UIKit 策略只许在唯一入口里设置（见文件头）。
SCROLL_POLICY_OK_FILES = {"Services/ScrollTouchPolicy.swift"}
SCROLL_POLICY_BAD = ("delaysContentTouches", "keyboardDismissMode")
# R14：Tab 页面不许假造访问来预热（见文件头）。
ROOT_TAB_FILE = ROOT / "Views/RootTabView.swift"
ROOT_TAB_MAX_VISITS = 2


def swift_files() -> list[Path]:
    out: list[Path] = []
    for d in SRC_DIRS:
        if d.exists():
            out.extend(sorted(d.rglob("*.swift")))
    return out


def rel(p: Path) -> str:
    """统一成 `Services/Xxx.swift` / `Views/Xxx.swift` 这种不带根的短名。"""
    text = p.as_posix()
    for anchor in ("ios/JZMusicHelper/", "ios/JZWidgets/"):
        if anchor in text:
            return text.split(anchor, 1)[1]
    return text


def strip_comment_hash(line: str) -> str:
    """去掉行尾 `//` 之后的注释（只用于"这行是否真的在调用"，不做完整词法分析）。"""
    idx = line.find("//")
    return line if idx < 0 else line[:idx]


def read_text(path: Path) -> str:
    try:
        return path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return ""


def entry_screen_problems() -> list[str]:
    """R5：启动图（系统画）和开屏（App 画）必须是同一套固定颜色。"""
    out: list[str] = []
    if not LAUNCH_STORYBOARD.exists():
        return out
    storyboard = read_text(LAUNCH_STORYBOARD)
    m = re.search(r'key="backgroundColor"[^>]*\bname="([^"]+)"', storyboard)
    if not m:
        out.append(
            "ios/JZMusicHelper/LaunchScreen.storyboard  R5 没有固定背景色 —— "
            "系统会按手机深浅画启动图，浅色主题打开又会先黑再白"
        )
        return out
    color = m.group(1)

    tokens = read_text(TOKENS_FILE)
    tm = re.search(r'static let ' + SPLASH_TOKEN + r'\s*=\s*Color\("([^"]+)"\)', tokens)
    if not tm:
        out.append(
            f"Views/Tokens.swift  R5 缺少 `{SPLASH_TOKEN}` —— 开屏必须和启动图用同一个颜色名"
        )
    elif tm.group(1) != color:
        out.append(
            f"Views/Tokens.swift  R5 开屏用 {tm.group(1)}、启动图用 {color} —— "
            f"必须是同一个颜色源，否则切主题时两张画面对不上"
        )

    colorset = ASSETS_DIR / f"{color}.colorset" / "Contents.json"
    if not colorset.exists():
        out.append(
            f"ios/JZMusicHelper/Assets.xcassets  R5 找不到 {color}.colorset —— "
            f"启动图颜色必须能在 Assets 里核到（否则判断不了它会不会跟着系统变）"
        )
    else:
        try:
            data = json.loads(read_text(colorset) or "{}")
        except json.JSONDecodeError:
            data = {}
        if any(c.get("appearances") for c in data.get("colors", [])):
            out.append(
                f"{color}.colorset  R5 有 appearance 变体 —— 启动图会跟手机深/浅走；"
                f"浅色主题打开又会先黑再白（启动图只能固定一种颜色）"
            )

    splash = read_text(SPLASH_VIEW_FILE)
    if splash and "Palette.paper" in splash:
        out.append(
            "Views/SplashView.swift  R5 用了会变色的 Palette.paper —— "
            "开屏必须用 splashPaper，否则它和启动图会分成两套颜色"
        )
    return out


def suggest_entry_problems() -> list[str]:
    """R6：联想面板进场不许从屏幕顶上滑下来（参照系是搜索框）。"""
    out: list[str] = []
    if not SUGGEST_VIEW_FILE.exists():
        return out
    prev = ""
    for lineno, line in enumerate(read_text(SUGGEST_VIEW_FILE).splitlines(), 1):
        code = strip_comment_hash(line)
        if ".move(edge: .top)" in code and SUGGEST_MOVE_ESCAPE not in (line + "\n" + prev):
            out.append(
                f"Views/SearchTabView.swift:{lineno}  R6 联想面板用了 .move(edge: .top) —— "
                f"它先把面板往上挪自己的高度，于是从屏幕顶往下滑、盖住搜索框；"
                f"改成 .scale(scale:anchor: .top) 或纯 .opacity"
            )
        prev = line
    return out


def balanced_block(text: str, start: int) -> str:
    i = text.find("{", start)
    if i < 0:
        return ""
    depth = 0
    j = i
    while j < len(text):
        if text[j] == "{":
            depth += 1
        elif text[j] == "}":
            depth -= 1
            if depth == 0:
                return text[i:j + 1]
        j += 1
    return text[i:]


def launch_image_problems() -> list[str]:
    """R7：启动图上的图必须是资产目录里的单变体图（不跟系统深浅走）。"""
    out: list[str] = []
    if not LAUNCH_STORYBOARD.exists():
        return out
    storyboard = read_text(LAUNCH_STORYBOARD)
    for name in sorted(set(re.findall(r'image="([^"]+)"', storyboard))):
        imageset = ASSETS_DIR / f"{name}.imageset" / "Contents.json"
        if not imageset.exists():
            out.append(
                f"LaunchScreen.storyboard  R7 引用的 {name} 不在 Assets 里 —— "
                f"启动图的图必须进资产目录，且只做一套颜色（否则系统按手机深浅取图）"
            )
            continue
        try:
            data = json.loads(read_text(imageset) or "{}")
        except json.JSONDecodeError:
            data = {}
        if any(img.get("appearances") for img in data.get("images", [])):
            out.append(
                f"{name}.imageset  R7 有 appearance 变体 —— 启动图会按手机深浅取图，"
                f"和 App 里选的主题各走各的（白 logo / 黑 logo 两套）"
            )
    return out


def bili_first_load_problems() -> list[str]:
    """R8：首屏数据不许套 withAnimation（会被看成"列表往下滑一下"）。"""
    out: list[str] = []
    if not BILI_VIEW_FILE.exists():
        return out
    text = read_text(BILI_VIEW_FILE)
    idx = text.find("func load(")
    if idx < 0:
        return out
    body = balanced_block(text, idx)
    if "withAnimation" in body and BILI_LOAD_ESCAPE not in text:
        out.append(
            "Views/BiliChartView.swift  R8 `load()` 里用了 withAnimation —— "
            "首屏数据套入场动画，观感是「点查看全部后列表往下滑一下」；"
            "首屏直接赋值，切换动画留给 apply / select"
        )
    return out


def bili_display_problems() -> list[str]:
    """R9：榜单行的封面/歌名/歌手只认榜单那一份，不许被解析结果覆盖。"""
    out: list[str] = []
    if not BILI_VIEW_FILE.exists():
        return out
    text = read_text(BILI_VIEW_FILE)
    for bad in BILI_DISPLAY_BAD:
        if bad in text:
            out.append(
                f"Views/BiliChartView.swift  R9 榜单行用了解析结果覆盖展示（{bad}）—— "
                f"行先用榜单那份、等解析落地再换，就是老板看到的「点一下封面变了」；"
                f"展示只认 item，解析结果只用于播放"
            )
    return out


def local_search_focus_problems() -> list[str]:
    """R19：本页搜索框的清除按钮必须常驻——首个字符时不许插入/移除视图。

    条件插入会让 HStack 层级在第一次输入时变化，TextField 被重建 → 真机表现为
    「敲一个字母键盘就没了、后面的字全丢」。清除按钮只许用 opacity/disabled 表达。
    """
    path = ROOT / "Views/SongListHeader.swift"
    if not path.exists():
        return []
    text = read_text(path)
    start = text.find("struct ListSearchField")
    if start < 0:
        return ["Views/SongListHeader.swift  R19 找不到 ListSearchField —— 闸的锚点失效"]
    end = text.find("\nstruct ", start + 10)
    block = text[start:end if end > 0 else len(text)]
    out: list[str] = []
    if "if !state.typed.isEmpty" in block or "if !state.isFiltering" in block:
        out.append(
            "Views/SongListHeader.swift  R19 清除按钮又被条件插入了 —— "
            "首个字符时视图层级变化会重建 TextField，键盘/焦点直接丢；"
            "按钮必须常驻，只用 .opacity/.disabled 表达可见与可点"
        )
    if ".opacity(state.typed.isEmpty ? 0 : 1)" not in block:
        out.append(
            "Views/SongListHeader.swift  R19 清除按钮没有常驻的透明度开关 —— "
            "找不到「.opacity(state.typed.isEmpty ? 0 : 1)」，这道闸的写法被绕开了"
        )
    if ".transition(" in block:
        out.append(
            "Views/SongListHeader.swift  R19 清除按钮用了 .transition —— "
            "插入/移除动画同样会改变层级；只许透明度变化"
        )
    return out


def search_header_shape_problems() -> list[str]:
    """R20：段头里的搜索区，视图树形状不许随搜索状态变化。

    2026-12-12 真机复现：SongHeaderSearch 的「共 N 首」在第一个字符时被 `if let` 插入，
    List 段头随之重建，TextField 立刻丢第一响应者（键盘收起、后面的字打不进去）。
    对照：歌手页在同一个位置放 ListSearchField、但没有这行，首字符焦点保持。
    计数行必须常驻，只用 opacity/frame 控制显示；段头里一律不许条件插入视图。
    """
    path = ROOT / "Views/SongListHeader.swift"
    if not path.exists():
        return []
    text = read_text(path)
    start = text.find("struct SongHeaderSearch")
    if start < 0:
        return ["Views/SongListHeader.swift  R20 找不到 SongHeaderSearch —— 闸的锚点失效"]
    end = text.find("\nstruct ", start + 10)
    block = text[start:end if end > 0 else len(text)]
    out: list[str] = []
    for line in block.splitlines():
        code = strip_comment_hash(line)
        if re.match(r"\s*if\s", code):
            out.append(
                "Views/SongListHeader.swift  R20 SongHeaderSearch 里出现条件视图（if …）—— "
                "搜索状态一变就重建段头，TextField 第一个字符就丢焦点；"
                "计数行要常驻，只用 .opacity/.frame 控制显示"
            )
            break
    if ".opacity(metaText == nil ? 0 : 1)" not in block:
        out.append(
            "Views/SongListHeader.swift  R20 计数行没有常驻的透明度开关 —— "
            "找不到「.opacity(metaText == nil ? 0 : 1)」，这道闸的写法被绕开了"
        )
    if re.search(r"\.frame\(height:\s*metaText == nil \? 0", block):
        out.append(
            "Views/SongListHeader.swift  R20 计数行用了条件高度 —— "
            "段头高度一变，List 会重新配置段头，TextField 照样在第一个字符丢焦点"
            "（2.4.230 真机实测）；高度必须恒定，只许改透明度"
        )
    return out


def playback_resilience_problems() -> list[str]:
    """R16/R17/R18：键盘不被面板收走 + B 站播放身份同源 + 失败不替用户跳歌。"""
    out: list[str] = []

    # R16：联想面板不许在任何布局/内容变化时收键盘
    if SUGGEST_VIEW_FILE.exists():
        text = read_text(SUGGEST_VIEW_FILE)
        if ".scrollDismissesKeyboard(.immediately)" in text:
            out.append(
                "Views/SearchTabView.swift  R16 联想面板用了 "
                ".scrollDismissesKeyboard(.immediately) —— 面板一出现/刷新内容，滚动视图的"
                "偏移调整也会被当成一次滑动，真机上就是「刚敲一个字母键盘没了、像自己开始搜索」；"
                "只允许 .interactively（真的往下拖才收）"
            )

    # R17：B 站播放的展示字段必须由榜单行覆盖，不能把解析到的原曲直接塞进缓存
    bili_service = ROOT / "Services/BiliChart.swift"
    if bili_service.exists():
        text = read_text(bili_service)
        if "displayIdentity(" not in text:
            out.append(
                "Services/BiliChart.swift  R17 缺少 displayIdentity —— B 站播放必须把"
                "歌名/歌手/封面覆盖成榜单行那一份，否则播放页封面和行不一致"
            )
        if "store(resolved," in text:
            out.append(
                "Services/BiliChart.swift  R17 把解析到的原曲直接存进了播放缓存 —— "
                "展示字段会绕开榜单行，播放页封面又变；必须 store(display, ...)"
            )

    # R18：失败后是否换歌必须由唯一策略决定；不许回到"无源就 advance"
    player = ROOT / "Services/AudioPlayer.swift"
    if player.exists():
        text = read_text(player)
        if "func handleNoSource" in text and "shouldAdvanceAfterFailure(" not in text:
            out.append(
                "Services/AudioPlayer.swift  R18 无源处理没有走 "
                "PlaybackRules.shouldAdvanceAfterFailure —— 用户点的那首会被自动跳过，"
                "真机表现为「明明有歌却跳了」"
            )
        if "private func resolveStream" in text and "PlaybackSourceSanity.isPlausible(" not in text:
            out.append(
                "Services/AudioPlayer.swift  R18 起播前没有体积/码率合理性闸 —— "
                "5300kbps 的 MP3 会混进来，播 9 秒卡住再被当成无源"
            )

    return out


def diagnostics_leak_problems() -> list[str]:
    """R10：诊断状态不许参与产品判断（`hadLongGap` 这类"读数改行为"一律禁）。"""
    out: list[str] = []
    for path in swift_files():
        name = rel(path)
        for lineno, line in enumerate(read_text(path).splitlines(), 1):
            if DIAG_LEAK_BAD in strip_comment_hash(line):
                out.append(
                    f"{name}:{lineno}  R10 用 {DIAG_LEAK_BAD} 让诊断决定产品行为 —— "
                    f"诊断只能写日志；铺行/渲染这类判断必须只看数据本身"
                )
    return out


def startup_delay_problems() -> list[str]:
    """R11：启动顺序只许等真事件（LaunchGate），不许用固定延时排序。"""
    out: list[str] = []
    if not APP_ENTRY_FILE.exists():
        return out
    for lineno, line in enumerate(read_text(APP_ENTRY_FILE).splitlines(), 1):
        code = strip_comment_hash(line)
        for bad in STARTUP_DELAY_BAD:
            if bad in code:
                out.append(
                    f"JZMusicHelperApp.swift:{lineno}  R11 启动里用 {bad} 猜等待时间 —— "
                    f"改成 await LaunchGate.shared.waitForSplash()；迁移要有完成状态，"
                    f"不许靠「等几秒 + 每次几首」慢慢磨"
                )
    return out


def player_play_merge_problems() -> list[str]:
    """R12：从头播 / 带进度续播只许有一个状态重置实现（两个公开入口只许转调）。"""
    out: list[str] = []
    text = read_text(PLAYER_FILE)
    if not text:
        return out
    if PLAYER_SINGLE_IMPL not in text:
        out.append(
            "Services/AudioPlayer.swift  R12 找不到唯一的起播实现 "
            "`private func play(queue:startAt:resumeAt:)` —— 两条入口必须共用它，"
            "否则下次加一个必须重置的状态，只改一处、另一条路径带脏状态"
        )
    for entry, must_call in ((PLAYER_PLAIN_ENTRY, "resumeAt: nil"),
                             (PLAYER_RESUME_ENTRY, "resumeAt: positionSeconds")):
        idx = text.find(entry)
        if idx < 0:
            out.append(
                f"Services/AudioPlayer.swift  R12 找不到入口 `{entry}` —— "
                f"起播入口只剩一个实现也不行（调用方要用）"
            )
            continue
        body = balanced_block(text, idx)
        if must_call not in body:
            out.append(
                f"Services/AudioPlayer.swift  R12 入口 `{entry}` 没有转调唯一实现 —— "
                f"它必须只做 `{must_call}` 的转发；状态重置抄第二份就是审计第 6 条"
            )
        if "heartbeat.trackEnded" in body:
            out.append(
                f"Services/AudioPlayer.swift  R12 入口 `{entry}` 里又写了一遍状态重置 —— "
                f"重置只许在唯一实现里"
            )
    return out


def download_cache_lock_problems() -> list[str]:
    """R15：DownloadManager 的本地文件/封面缓存只许走加锁访问器。

    2026-12-11 模拟器崩溃：后台封面加载（CoverImageCache）走 localCoverURL→localFileURL，
    与主线程的 invalidateCachesForChangedItems 并发写 localFileCache，Swift Dictionary 被写坏
    （SIGABRT / doesNotRecognizeSelector）。缓存必须封在 cachedLocalFile/setLocalFile/
    cachedLocalCover/setLocalCover/remove* 里，裸下标访问一律禁。
    """
    out: list[str] = []
    path = ROOT / "Services/DownloadManager.swift"
    if not path.exists():
        return out
    text = read_text(path)
    n = text.count("localFileCache[") + text.count("localCoverCache[")
    limit = 4
    if n > limit:
        out.append(
            f"Services/DownloadManager.swift  R15 本地文件/封面缓存被裸访问 {n} 处（上限 {limit}）—— "
            "后台封面加载和主线程失效会并发写坏 Swift Dictionary；只许走 cachedLocalFile / "
            "setLocalFile / cachedLocalCover / setLocalCover / remove* 这些加锁访问器"
        )
    lock_ok = (text.count("localCacheLock.lock()") >= 6
               and text.count("localCacheLock.unlock()") >= 6)
    if not lock_ok:
        out.append(
            "Services/DownloadManager.swift  R15 缓存访问器没有成对加锁 —— 6 个访问器每个都要 "
            "localCacheLock.lock() + defer/unlock；只有方法没有锁，等于裸访问"
        )
    return out


def tab_prewarm_problems() -> list[str]:
    """R14：Tab 页面按需构建——不许假造 visited，也不许用睡眠串预热。"""
    out: list[str] = []
    text = read_text(ROOT_TAB_FILE)
    if not text:
        return out
    if "Task.sleep" in text:
        out.append(
            "Views/RootTabView.swift  R14 又用 Task.sleep 串预热 —— Tab 页面要等用户"
            "真的点开才建（`reveal` 已经不慢了：视图描述整棵重建已由 "
            "`TabPagesContainer: Equatable` 修掉）"
        )
    visits = sum(1 for line in text.splitlines() if "visited.insert(" in strip_comment_hash(line))
    if visits > ROOT_TAB_MAX_VISITS:
        out.append(
            f"Views/RootTabView.swift  R14 `visited.insert(` 出现了 {visits} 次（只该 "
            f"{ROOT_TAB_MAX_VISITS} 次：首次挂载 + 切页）—— 多出来的那次就是「假造访问」："
            f"它会把页面的 .task 一起触发、还会把首见淡入提前放完"
        )
    return out


def main() -> int:
    problems: list[str] = []
    timeout_hits: dict[str, list[str]] = {}
    inline_timeout_hits: list[str] = []

    for path in swift_files():
        name = rel(path)
        text = path.read_text(encoding="utf-8", errors="replace")
        prev = ""
        for lineno, line in enumerate(text.splitlines(), 1):
            code = strip_comment_hash(line)
            # 标注可以写在同一行，也可以写在上一行（读起来更清楚）
            nearby = line + "\n" + prev

            # R1 playSingle
            if "playSingle(" in code and name not in PLAY_SINGLE_OK_FILES:
                if PLAY_SINGLE_ESCAPE not in nearby:
                    problems.append(
                        f"{name}:{lineno}  R1 用了 playSingle —— 点列表一行必须整列当队列"
                        f"（走 QueueScope）；确实只能单曲就加 // {PLAY_SINGLE_ESCAPE} 并说明原因"
                    )

            # R1b play(queue: [ ... ])（播放引擎自己的定义处除外）
            if ("play(queue: [" in code and FIRST_THEN_APPEND_ESCAPE not in nearby
                    and name not in PLAY_SINGLE_OK_FILES):
                problems.append(
                    f"{name}:{lineno}  R1b 用了一个只有一首的字面量队列 —— 点列表一行要整列当队列"
                    f"（QueueScope）；确实要「先播它、其余以后 append」，就标 "
                    f"// {FIRST_THEN_APPEND_ESCAPE}"
                )

            # R1c QueueScope.pair（唯一入口自己处理 nil）
            if "QueueScope.pair(" in code and name not in QUEUE_PAIR_OK_FILES:
                problems.append(
                    f"{name}:{lineno}  R1c 直接调了 QueueScope.pair —— 它只该由 "
                    f"Services/SongListPlay.swift 调用；页面里请用 "
                    f"SongListPlay.play(list, tapped:on:)"
                )

            # R1d player.play(queue:)（点一列歌只有 SongListPlay 一个入口）
            if "play(queue:" in code and name not in QUEUE_PLAY_OK_FILES:
                problems.append(
                    f"{name}:{lineno}  R1d 自己拼了播放队列 —— 「点一行 = 这一列当队列」只有 "
                    f"SongListPlay.play / playAll 一个入口（Services/SongListPlay.swift）；"
                    f"确实要特殊队列，先加进 QUEUE_PLAY_OK_FILES 并写清为什么"
                )

            # R13 滚动/键盘的 UIKit 策略（只许在 ScrollTouchPolicy 里设）
            for bad in SCROLL_POLICY_BAD:
                if bad in code and name not in SCROLL_POLICY_OK_FILES:
                    problems.append(
                        f"{name}:{lineno}  R13 在页面里改 UIKit 滚动/键盘策略（{bad}）—— "
                        f"整个 App 只在 Services/ScrollTouchPolicy.swift 设一次；"
                        f"键盘收起用原生 .scrollDismissesKeyboard(.interactively)"
                    )

            # R2 searchRanked
            if "searchRanked(" in code and name not in SEARCH_RANKED_OK_FILES:
                problems.append(
                    f"{name}:{lineno}  R2 直接调了 searchRanked —— 从候选里挑歌必须走 "
                    f"TrackSeedResolver（Services/TrackSeed.swift），除非这里只是原样展示"
                )

            # R3 归一化底座
            if NORMALIZER_RE.search(code) and name not in NORMALIZER_OK_FILES:
                problems.append(
                    f"{name}:{lineno}  R3 又定义了一套歌名归一化/相似度 —— 先用 NameMatch 的"
                    f"（Services/NameMatch.swift）；确实回答的是另一个问题，就加进 "
                    f"NORMALIZER_OK_FILES 并写清是哪个问题"
                )

            # R4 先收集超时字面量（跨文件的统计放到文件循环之后）
            if TIMEOUT_DUP_ESCAPE not in nearby:
                for pat in TIMEOUT_PATTERNS:
                    m = pat.search(code)
                    if m:
                        timeout_hits.setdefault(m.group(1), []).append(f"{name}:{lineno}")
                        break

            # R22 内联超时：白名单外的文件一律不许写 `timeout: 12`
            if TIMEOUT_DUP_ESCAPE not in nearby:
                m22 = INLINE_TIMEOUT_RE.search(code)
                if m22:
                    inline_timeout_hits.append(f"{name}:{lineno}")
                    if name not in INLINE_TIMEOUT_OK_FILES:
                        problems.append(
                            f"{name}:{lineno}  R22 调用处直接写 timeout: {m22.group(1)} —— "
                            f"R4 看不见这种写法（不产生常量），但它同样绕开唯一入口；"
                            f"要单独一个等待预算就进 INLINE_TIMEOUT_OK_FILES 并写清为什么，"
                            f"否则引用 {TIMEOUT_DEF_FILE} 里的 NetTimeouts"
                        )

            prev = line

    # R22：内联超时总数只许降——涨了就是又开了一个口子
    if len(inline_timeout_hits) > INLINE_TIMEOUT_MAX:
        by_file: dict[str, int] = {}
        for hit in inline_timeout_hits:
            key = hit.split(":", 1)[0]
            by_file[key] = by_file.get(key, 0) + 1
        detail = "、".join(f"{k}×{v}" for k, v in sorted(by_file.items()))
        problems.append(
            f"R22 内联超时从 {INLINE_TIMEOUT_MAX} 处涨到 {len(inline_timeout_hits)} 处 —— "
            f"总数只许降；分布：{detail}"
        )

    # R4：同一个超时数值出现在 >=2 个文件 —— 同一个数抄了不止一份
    for value, hits in sorted(timeout_hits.items(), key=lambda kv: float(kv[0])):
        files = sorted({h.split(":", 1)[0] for h in hits})
        if len(files) < 2:
            continue
        problems.append(
            f"R4 超时 {value} 秒被写死在 {len(files)} 个文件（{len(hits)} 处）："
            + "、".join(hits)
            + f" —— 同一件事要有唯一入口，改成引用 {TIMEOUT_DEF_FILE} 里的常量"
        )

    # R2 附带：白名单里的文件也要求至少标一次 search-pool-ok / 或本身是引擎
    for allowed in sorted(SEARCH_RANKED_OK_FILES):
        p = ROOT / allowed
        if not p.exists():
            continue
        text = p.read_text(encoding="utf-8", errors="replace")
        if "searchRanked(" not in text:
            continue
        if allowed in ("Services/SearchService.swift", "Services/TrackSeed.swift"):
            continue
        if SEARCH_RANKED_ESCAPE not in text:
            problems.append(
                f"{allowed}  在白名单里但没有任何 // {SEARCH_RANKED_ESCAPE} 说明；"
                f"请在该调用处标一句为什么这里只展示、不挑身份"
            )

    # R5 / R6 / R7 / R8：入口画面 + 联想面板 + 启动图单变体 + 首屏不带动画
    problems.extend(entry_screen_problems())
    problems.extend(suggest_entry_problems())
    problems.extend(launch_image_problems())
    problems.extend(bili_first_load_problems())
    problems.extend(bili_display_problems())
    problems.extend(playback_resilience_problems())
    problems.extend(local_search_focus_problems())
    problems.extend(search_header_shape_problems())
    problems.extend(diagnostics_leak_problems())
    problems.extend(startup_delay_problems())
    problems.extend(player_play_merge_problems())
    problems.extend(tab_prewarm_problems())
    problems.extend(download_cache_lock_problems())

    if problems:
        print("❌ 一套引擎闸门未通过：")
        for p in problems:
            print("   · " + p)
        return 1

    print(f"✅ 一套引擎闸门通过（扫描 {len(swift_files())} 个 Swift 文件）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
