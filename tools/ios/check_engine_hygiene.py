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
# 只认两种写法——`xxx.timeoutInterval = 数字` 和 `static let xxxTimeout[: TimeInterval] = 数字`。
# `window` / `deadline` / `ttl` 是别的语义（等待窗口、链路截止、缓存寿命），不在此列。
TIMEOUT_DEF_FILE = "Services/APIClient.swift"
TIMEOUT_PATTERNS = (
    re.compile(r"timeoutInterval(?:ForRequest)?\s*=\s*([0-9]+(?:\.[0-9]+)?)"),
    re.compile(r"static let \w*[Tt]imeout\w*\s*(?::\s*TimeInterval)?\s*=\s*([0-9]+(?:\.[0-9]+)?)"),
)
# 确实必须单独一个值的（第三方接口限定、探测 vs 抓取），在行尾或上一行标一句
TIMEOUT_DUP_ESCAPE = "timeout-dup-ok"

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


def main() -> int:
    problems: list[str] = []
    timeout_hits: dict[str, list[str]] = {}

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
            if name != TIMEOUT_DEF_FILE and TIMEOUT_DUP_ESCAPE not in nearby:
                for pat in TIMEOUT_PATTERNS:
                    m = pat.search(code)
                    if m:
                        timeout_hits.setdefault(m.group(1), []).append(f"{name}:{lineno}")
                        break

            prev = line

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

    if problems:
        print("❌ 一套引擎闸门未通过：")
        for p in problems:
            print("   · " + p)
        return 1

    print(f"✅ 一套引擎闸门通过（扫描 {len(swift_files())} 个 Swift 文件）")
    return 0


if __name__ == "__main__":
    sys.exit(main())
