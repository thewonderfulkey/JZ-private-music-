#!/usr/bin/env python3
"""G23 B站展示身份（FR-HOME-009 / FR-HOME-007；NFR-ARCH-001 / NFR-ARCH-004；v3-M6 S2；计划 E5；BILI-REQ §5）。

抓什么：B 站榜「展示身份」被解析结果回写/冒名、取流种子绕过唯一通道、Feature 自持解析结果 ——
旧版 `BiliChartResolveCache` 只按 music_id 缓存展示字段、`displayIdentity(resolved, for: item)`
覆盖行、播放页显示解析后的歌名/封面（历史 R9/R17、「雨爱」样例）的病根。

为什么编译器管不了：`platform: .kuwo`、`DisplayedTrack(title: resolved.title, ...)`、
`TrackSeed(...)`、`PlaybackTarget(display:)`、`resolvedRows.filter`、`title.lowercased().contains(...)`
全是合法 Swift，编译结果与正确写法一模一样；编译器不问「B 站行的展示身份从哪来、取流种子经谁解析、
播放/队列/下载的 display 是不是行快照、Feature 有没有拿到解析结果」。

S2 的结构解（计划 E5，2026-12-15 定稿）：
  - 不新增 `MusicPlatform.bilibili`（枚举固定 5 个 case）；B 站行 = 合成行身份
    `DisplayedTrack`：`id = TrackID(platform: "bilibili", raw: music_id)`、`platform = .local`
    （`isBilibiliChartRow` 判来源）、`artists = [singer 原串]`、`duration = 0`、`title/album/coverURL` 原样；
  - B 站行唯一映射：`JZDomain/Discover/BiliSeedRules.swift` 的 `BiliRowRules.track(from:)` /
    `BiliChartItem.displayedTrack`；
  - 解析只用于取流：`TrackSeedProviding.seed(for:before:)`（实际 `BilibiliSeedResolver`；旧文档/计划
    也写作 `BiliSeedResolver`，闸对两种名字都兼容）→ `PlaybackTarget(display: seed:)`；
    展示字段永不从解析结果回写；
  - 队列 = 当前可见整列（Feature 拿不到解析结果 → 天然只能传展示行）；
  - 下载走同一 seed；B 站行歌词不做（缺口登记，不接 PlayerModel）；
  - 一套身份引擎：B 站 seed 的文件用 `IdentityEngine`/`IdentityPolicies`，不自造归一化/相似度/包含判定。

可执行口径（R1–R5 判去注释、去字符串后的代码；R2 需要读参数/字符串 → 用只去注释的代码定位并解析
`DisplayedTrack(` / `PlaybackTarget(` 参数；R1–R5 的范围见下）：
  R1 `MusicPlatform` 保持封闭：
     R1a `JZCore/Platform.swift` 的 `enum MusicPlatform` 的 `case` 名单必须恰为
         `{netease, qq, kuwo, kugou, local}`；多/少/改名/新增（含 `bilibili`/`bili`/`bstation`）→ 红；
     R1b `Platform.swift` 代码里（enum 体之外）任何含 `bili` 的标识符 → 红（防
         `extension MusicPlatform { static let bilibili ... }` 绕过）；
     R1c 全产品源码（含 `ios-v3/App`）出现整词 `case bilibili` / `case bili` 或
         `MusicPlatform.bilibili` / `MusicPlatform.bili` → 红（`case bilibiliChart` 不匹配）。
  R2 B 站行展示身份 = 榜单行快照（识别「B 站行构造」：`DisplayedTrack(` 参数含 `bili*`/`musicID`/
     `isBilibiliChartRow`/`BiliChartItem`，或文件路径含 `bili`）：
     R2a B 站行构造的 `platform:` 实参必须是 `.local` 或 `MusicPlatform.local`；缺失/其它（`.kuwo`/
         `.netease`/`.qq`/`.kugou`/`resolved.platform`…）→ 红（「B 站行用 `.kuwo` 冒充」）；
     R2b B 站行构造的展示字段 `title/artists/album/coverURL/duration` 实参不得取解析结果
         （`resolved*`/`seed*`/`candidate*`/`matched*`/`SearchCandidate`/`TrackSeed`/`searchResult*`）；
         `id:` 实参不得取解析结果或四平台在线字面量（`kuwo`/`netease`/`qq`/`kugou`）——
         B 站行 id 只能是合成身份 `TrackID(platform: "bilibili"|bilibiliTrackPlatform, raw: music_id)`；
     R2c 产品源码出现回写助手标识符 `displayIdentity` / `overwriteDisplay*` / `applyDisplay*` /
         `withDisplay*` / `copyDisplay*` / `displayOverride*` / `resolvedDisplay*` → 红
         （旧版 R9/R17 的写法；新版结构上不应存在）；
     R2d 含 `TrackSeedProviding` 的 provider 实现文件出现 `DisplayedTrack(` 构造 → 红
         （解析器只返回 `TrackSeed`，拿不到展示字段的写入口）；
     R2e `JZDomain/Playback/**`、`JZFeatures/Player/**` 出现 `DisplayedTrack(` 构造 → 红
         （播放页/队列/MiniPlayer 展示只能来自 `queue.items[index]` / `PlaybackState.currentItem`）；
     R2f `JZFeatures/**` 与 `ios-v3/App/**` 不得自造 B 站行 `DisplayedTrack(`（必须调
         `BiliRowRules.track(from:)` / `BiliChartItem.displayedTrack` 唯一映射，FR-HOME-009 / 计划 E5）。
  R3 取流种子只走 `TrackSeedProviding` / `PlaybackTarget(display:seed:)`：
     R3a `JZFeatures/**` 不得构造 `TrackSeed(` / `PlaybackTarget(` / `BiliSeedResolver(` /
         `BilibiliSeedResolver(` / `IdentityTrackSeedProvider(` → 红（UI 只传 `[DisplayedTrack]` 给
         `QueueStarting`/`DownloadServing`）；
     R3b `JZNetwork/**` 同样四类构造 → 红（适配器只取数/解析）；
     R3c 产品包 Sources：`TrackSeed(` 只允许在 `JZCore/Stream.swift` 或含 `TrackSeedProviding` 的文件
         （如 `BiliSeedResolver.swift`）；`PlaybackTarget(` 只允许在 `JZCore/Stream.swift`、
         `JZDomain/Playback/**`、`JZDomain/Download/**`、`JZDomain/Stream/**` 或含 `TrackSeedProviding`
         的文件；其它位置 → 红（`JZFeatures/**`/`JZNetwork/**` 由 R3a/R3b 报，不重复）；
     R3d `JZDomain/Playback/PlaybackEngine.swift`、`JZDomain/Download/DownloadEngine.swift` 的代码必须
         含 `TrackSeedProviding`（注入依赖）→ 缺失红；
     R3e `JZDomain/Playback/**`、`JZDomain/Download/**` 的每个 `PlaybackTarget(` 必须带 `seed:` 实参且
         不得为 `nil`（`seed: nil`/缺 `seed:` → 红）；`SearchRescue` 在 `JZDomain/Stream/**` 不受此限。
  R4 `JZFeatures/Discover/**` 不得持有/读取解析结果或取流种子：出现标识符
     `resolved*`/`unresolved*`/`seed*`，或 `resolvedRows|resolvedSongs|resolvedItems|resolvedMap|
     visibleSongs|playableRows|playableItems|playableTracks` → 红（Feature 拿不到解析结果 ⇒ 队列只能
     是展示整列；解析状态/失败只在播放侧呈现）。
  R5 B 站 seed 文件（路径含 `bili`+`seed`，或含 `TrackSeedProviding` 且定义 `func seed(for`）不得自造
     身份判定：`.lowercased(` / `.folding(`、`levenshtein|jaroWinkler|jaro|editDistance|diceCoefficient|
     tokenSimilarity|stringSimilarity`、元数据字段上的 `.contains(`（`title/name/singer/artist/album/
     track` 点调用；同行有 `IdentityEngine`/`IdentityPolicies` 放行）→ 红。其它归一化/相似度函数定义由
     G09 自动覆盖（G09 扫全产品包；白名单不含 Bili 文件）。

允许（不红）：
  - `DiscoverSourceIDs.bilibiliTrackPlatform = "bilibili"`（字符串，不是 `MusicPlatform` case）、
    `TrackID(platform: "bilibili", raw:)` 合成行身份、`DiscoverSectionID.bilibiliChart`、
    `DiscoverSectionContent.bilibiliChart`、`isBilibiliChartRow`、`DiscoverCopy.bili*`、`BiliChartKind`
    的 `hot/creation`；
  - `JZDomain/Discover/BiliSeedRules.swift` 里 `BiliRowRules.track(from:)` / `BiliChartItem.displayedTrack`
    的合规构造（`platform: .local`、字段取 `BiliChartItem`、`id` 用 `bilibiliTrackPlatform`）；
  - `JZCore/Stream.swift` 的 `TrackSeedProviding`/`IdentityTrackSeedProvider`/`TrackSeed(display:)`/
    `PlaybackTarget(display:seed:)`；
  - `JZDomain/Discover/BiliSeedResolver.swift`（`BilibiliSeedResolver`）内 `TrackSeed(`（含
    `TrackSeedProviding`）与 `IdentityEngine`/`IdentityPolicies` 调用；
  - `JZDomain/Playback/**`、`JZDomain/Download/**` 的 `PlaybackTarget(display: ..., seed: ...)`；
  - `JZDomain/Stream/SearchRescue.swift` 的 `PlaybackTarget(display: song)`（跨平台补源，不在 R3e 范围）；
  - `JZDomain/Download/DownloadModels.swift` 由持久化记录重建 `DisplayedTrack`（不在 R2e 范围）；
  - `ios-v3/App/DemoDiscover.swift` / `DemoDiscoverS2.swift` 的 `DemoBiliSeedProvider` 构造 `TrackSeed`
    （App 不在 R3c 范围），但 Demo 的 B 站行也必须走 `BiliRowRules.track(from:)`（R2f 仍管 App；
    `DemoDiscover.swift` 用 `makeTrack(...)` 统一构造、S2 文件不写 `DisplayedTrack(`，避免与 provider 同文件触发 R2d）；
  - `JZFeatures/Player/**` 读 `state.currentItem`/`queue`、`ShareText`/`SongRow` 用
    `isBilibiliChartRow` 显示来源「B站」；`JZFeatures/Discover/**` 的合法变量名 `visible`/`rows`/
    `filtered`/`matches`；
  - 注释、块注释、字符串、多行字符串里的同形文本（R1–R5 判去注释/去字符串后的代码）。

逃逸：违规同一行写 `// gate-g23-ok`，标记后**必须写理由**（如 `// gate-g23-ok 验收探针，S2 收口删除`）；
必须与违规同一行（写上一行不算），只写标记不写理由不算，写在字符串/多行字符串/块注释里的同形文本不算
注释逃逸，其它闸的逃逸标记（`gate-g02-ok` 等）不放行 G23。

不查什么（已知限制）：
  - 文本级，不是语义：`typealias DT = DisplayedTrack; DT(...)`、`let make = DisplayedTrack.init; make(...)`、
    `let p = PlaybackTarget.self` 等别名/反射绕过抓不到；raw string（`#"..."#`）与正则字面量不做完整
    Swift 词法（同 `gate_util` 口径）；
  - R2 的「B 站行构造」按参数标记或文件名含 `bili` 识别：把 B 站行映射放进非 Bili 命名文件且参数不带
    `bili*`/`musicID`/`isBilibiliChartRow`/`BiliChartItem` 的通用 helper 抓不到（结构解 + 单测 +
    `BiliRowRules.track(from:)` / `BiliChartItem.displayedTrack` 唯一入口兜底）；
  - R2a 只认 `.local` / `MusicPlatform.local` 字面量：若改用常量（如 `DiscoverSourceIDs.bilibiliDisplayPlatform`）
    需同行逃逸或同步改闸；R2c 只认列出的旧版回写助手名，换新名字（如 `applyRowIdentity`）抓不到
    （结构解：`DisplayedTrack` 全 `let` + 解析器只返回 `TrackSeed` + R2d/R2e）；
  - R3d 只查 `PlaybackEngine.swift` / `DownloadEngine.swift` 代码里是否出现 `TrackSeedProviding`：
    保留依赖却绕过（`PlaybackTarget(display: display, seed: nil)` 由 R3e 抓；`TrackSeed(display:)` 由 R3c 抓）；
    两个文件改名/挪位置需同步改 `PLAYBACK_ENGINE_FILE`/`DOWNLOAD_ENGINE_FILE`（否则本闸会漏 R3d）；
  - R4 只扫 `JZFeatures/Discover/**`：`JZFeatures/Player/**` 允许歌词用 seed（若未来接，按计划 E5⑥ 登记）；
    `playableRows` 等显式 token 是启发式，合法命名可同行逃逸并写理由；
  - R5 只扫 B 站 seed 文件（`bili`+`seed` 路径或 provider+`func seed(for`）：把身份逻辑拆到别处的文件
    由 G09 兜底；只认列出的归一化/相似度/元数据 `.contains(` 写法，`matches`/`fuzzy` 等自造名字抓不到；
  - 闸只认文本，不区分 `#if DEBUG` / Release 分支（与 G22 同口径）。

用法：python tools/gates/g23_bili_identity.py --root <repo>
退出码 0 = 绿，1 = 红，2 = 闸无法执行（`--root` 不存在等）。
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

from gate_util import (
    ScanResult,
    Violation,
    comment_tails,
    iter_swift_files,
    line_of,
    main_gate,
    read_text,
    relative,
    strip_comments_and_strings,
    strip_comments_only,
)

GATE_ID = "G23"
TITLE = "B站展示身份"
# 逃逸标记必须与违规同一行，且标记后要写理由（空理由不算逃逸）。
ESCAPE = re.compile(r"//\s*gate-g23-ok(?![A-Za-z0-9_-])(.*)$")

SCOPE_GLOBS = ("ios-v3/Packages/*/Sources", "ios-v3/App")

PLATFORM_FILE = "ios-v3/Packages/JZCoreKit/Sources/JZCore/Platform.swift"
STREAM_FILE = "ios-v3/Packages/JZCoreKit/Sources/JZCore/Stream.swift"
PLAYBACK_ENGINE_FILE = "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Playback/PlaybackEngine.swift"
DOWNLOAD_ENGINE_FILE = "ios-v3/Packages/JZCoreKit/Sources/JZDomain/Download/DownloadEngine.swift"

ALLOWED_PLATFORM_CASES = ("netease", "qq", "kuwo", "kugou", "local")

PACKAGES_SOURCES_PREFIX = "ios-v3/Packages/"
FEATURES_MARK = "/Sources/JZFeatures/"
FEATURES_DISCOVER_MARK = "/Sources/JZFeatures/Discover/"
FEATURES_PLAYER_MARK = "/Sources/JZFeatures/Player/"
NETWORK_MARK = "/Sources/JZNetwork/"
PLAYBACK_DOMAIN_MARK = "/Sources/JZDomain/Playback/"
DOWNLOAD_DOMAIN_MARK = "/Sources/JZDomain/Download/"
STREAM_DOMAIN_MARK = "/Sources/JZDomain/Stream/"

# ── R1 ────────────────────────────────────────────────────────────────────────
_ENUM_MP = re.compile(r"\benum\s+MusicPlatform\b")
_CASE_DECL = re.compile(r"\bcase\s+([A-Za-z_][A-Za-z0-9_]*)")
_BILI_TOKEN = re.compile(r"(?i)\b[A-Za-z_][A-Za-z0-9_]*bili[A-Za-z0-9_]*\b")
_REPO_CASE_BILI = re.compile(r"\bcase\s+(?:bilibili|bili)\b")
_MP_QUALIFIED_BILI = re.compile(r"\bMusicPlatform\s*\.\s*(?:bilibili|bili)\b")

# ── R2 ────────────────────────────────────────────────────────────────────────
_DISPLAYED_TRACK_CTOR = re.compile(r"\bDisplayedTrack\s*\(")
_DISPLAY_OVERRIDE = re.compile(
    r"\b(?:displayIdentity|overwriteDisplay[A-Za-z0-9_]*|applyDisplay[A-Za-z0-9_]*"
    r"|withDisplay[A-Za-z0-9_]*|copyDisplay[A-Za-z0-9_]*|displayOverride[A-Za-z0-9_]*"
    r"|resolvedDisplay[A-Za-z0-9_]*)\b")
_BILI_CALL_MARK = re.compile(
    r"(?i)\bbili[A-Za-z0-9_]*\b|\bmusicID\b|\bBiliChartItem\b|\bisBilibiliChartRow\b")
_BILI_PATH = re.compile(r"bili", re.IGNORECASE)
_RESOLVED_SOURCE = re.compile(
    r"\b(?:resolved|unresolved|seed|candidate|matched|searchResult|TrackSeed|SearchCandidate)"
    r"[A-Za-z0-9_]*\b", re.IGNORECASE)
_ID_UNSAFE = re.compile(
    r"\b(?:resolved|unresolved|seed|candidate|matched|searchResult|TrackSeed|SearchCandidate"
    r"|kuwo|netease|qq|kugou)\b", re.IGNORECASE)
_PLATFORM_LOCAL = re.compile(r"^(?:\.|MusicPlatform\s*\.\s*)local$")
_DISPLAY_FIELDS = ("title", "artists", "album", "coverURL", "duration")

# ── R3 ────────────────────────────────────────────────────────────────────────
_TRACK_SEED_CTOR = re.compile(r"\bTrackSeed\s*\(")
_PLAYBACK_TARGET_CTOR = re.compile(r"\bPlaybackTarget\s*\(")
_BILI_SEED_RESOLVER_CTOR = re.compile(r"\bBili(?:bili)?SeedResolver\s*\(")
_IDENTITY_PROVIDER_CTOR = re.compile(r"\bIdentityTrackSeedProvider\s*\(")
_TS_PROVIDER = re.compile(r"\bTrackSeedProviding\b")
# 「provider 实现文件」= 声明了 TrackSeedProviding conformance 的类型/扩展（不是组合根里
# `let seeds: any TrackSeedProviding` 这种引用；AppContainer 里的 Demo `DisplayedTrack(` 不归 R2d）。
_PROVIDER_CONFORMANCE = re.compile(
    r"\b(?:struct|class|actor|enum|extension)\s+[A-Za-z_][A-Za-z0-9_]*"
    r"(?:\s*<[^>{}]*>)?\s*:\s*[^{}]*\bTrackSeedProviding\b")

# ── R4 ────────────────────────────────────────────────────────────────────────
_R4_TOKENS = re.compile(
    r"(?i)\b(?:resolved|unresolved|seed)[A-Za-z0-9_]*\b"
    r"|\b(?:resolvedRows|resolvedSongs|resolvedItems|resolvedMap|visibleSongs"
    r"|playableRows|playableItems|playableTracks)\b")

# ── R5 ────────────────────────────────────────────────────────────────────────
_LOWER_FOLD = re.compile(r"\.(?:lowercased|folding)\s*\(")
_IDENTITY_ALGO = re.compile(
    r"\b(?:levenshtein|jaroWinkler|jaro|editDistance|diceCoefficient"
    r"|tokenSimilarity|stringSimilarity)\b", re.IGNORECASE)
_META_CONTAINS = re.compile(
    r"\b(?:title|name|singer|singerLine|artist|artistLine|album|track)\w*"
    r"\s*\.\s*(?:lowercased\s*\(\s*\)\s*\.\s*)?contains\s*\(")


# ---------------------------------------------------------------------------
# 公共：逃逸、括号/参数解析
# ---------------------------------------------------------------------------

def _escaped(tails: list[str], line: int) -> bool:
    """同行 `// gate-g23-ok` 且后面有理由才算逃逸；只写标记不写理由、字符串里的同形文本都不算。"""
    tail = tails[line - 1] if 0 <= line - 1 < len(tails) else ""
    match = ESCAPE.search(tail)
    return match is not None and bool(match.group(1).strip())


def _report(violations: list[Violation], tails: list[str], rel: str, code: str,
            index: int, message: str) -> None:
    line = line_of(code, index)
    if _escaped(tails, line):
        return
    violations.append(Violation(path=rel, line=line, rule=GATE_ID, message=message))


def _block_extent(code: str, start: int) -> tuple[int, int] | None:
    """从 start 找到第一个 `{` 的配对 `}`，返回 (begin, end)；找不到返回 None。"""
    begin = code.find("{", start)
    if begin < 0:
        return None
    depth = 0
    for index in range(begin, len(code)):
        char = code[index]
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return begin, index
    return None


def _matching_paren(code: str, open_index: int) -> int:
    """在已去注释/去字符串的 code 上找配对 `)`（字符串已被抹空，不会被括号干扰）。"""
    depth = 0
    for index in range(open_index, len(code)):
        char = code[index]
        if char == "(":
            depth += 1
        elif char == ")":
            depth -= 1
            if depth == 0:
                return index
    return -1


def _split_args(text: str, offset_base: int) -> list[tuple[str | None, str, int]]:
    """把调用参数文本按顶层逗号拆开，返回 (label, expr, 在全文中的偏移)。

    text 来自「只去注释」的代码（保留字符串字面量），因此 comma 在字符串里不会被误拆。
    """
    segments: list[tuple[str, int]] = []
    depth = 0
    segment_start = 0
    state = "code"  # code / string / multiline
    index = 0
    length = len(text)
    while index < length:
        char = text[index]
        if state == "code":
            if char == '"':
                if text.startswith('"""', index):
                    state = "multiline"
                    index += 3
                    continue
                state = "string"
                index += 1
                continue
            if char in "([{":
                depth += 1
            elif char in ")]}":
                depth -= 1
            elif char == "," and depth == 0:
                segments.append((text[segment_start:index], offset_base + segment_start))
                segment_start = index + 1
            index += 1
            continue
        if state == "string":
            if char == "\\" and index + 1 < length:
                index += 2
                continue
            if char == '"':
                state = "code"
            index += 1
            continue
        # multiline
        if char == "\\" and index + 1 < length:
            index += 2
            continue
        if text.startswith('"""', index):
            state = "code"
            index += 3
            continue
        index += 1
    segments.append((text[segment_start:], offset_base + segment_start))

    out: list[tuple[str | None, str, int]] = []
    for raw_segment, offset in segments:
        match = re.match(r"\s*([A-Za-z_][A-Za-z0-9_]*)\s*:\s*", raw_segment)
        if match:
            # 偏移指向实参表达式起始（换行对齐时，行号 = 字段所在行；逃逸标记也要写在这一行）。
            out.append((match.group(1), raw_segment[match.end():].strip(), offset + match.end()))
        else:
            out.append((None, raw_segment.strip(), offset))
    return out


def _calls(pattern: re.Pattern[str], code: str, commentless: str):
    """产出 (match_start, open_index, close_index, args)；args 取自保留字符串的 commentless。"""
    for match in pattern.finditer(code):
        open_index = match.end() - 1
        close_index = _matching_paren(code, open_index)
        if close_index < 0:
            continue
        args = _split_args(commentless[open_index + 1:close_index], open_index + 1)
        yield match.start(), open_index, close_index, args


def _arg_map(args: list[tuple[str | None, str, int]]) -> dict[str, tuple[str, int]]:
    return {label: (expr, offset) for label, expr, offset in args if label}


# ---------------------------------------------------------------------------
# R1：MusicPlatform 封闭
# ---------------------------------------------------------------------------

def _scan_platform(violations: list[Violation], tails: list[str], rel: str,
                   code: str) -> None:
    enum_match = _ENUM_MP.search(code)
    body_range: tuple[int, int] | None = None
    if enum_match is None:
        _report(violations, tails, rel, code, 0,
                "Platform.swift 里找不到 `enum MusicPlatform` —— 平台枚举是 B 站合成身份的边界"
                "（FR-HOME-009 / 计划 E5）；若改名/挪文件请同步改 G23")
    else:
        extent = _block_extent(code, enum_match.end())
        if extent is None:
            _report(violations, tails, rel, code, enum_match.start(),
                    "`enum MusicPlatform` 找不到配对的花括号，无法核对 case 名单（G23）")
        else:
            begin, end = extent
            body_range = (begin, end + 1)
            body = code[begin:end + 1]
            seen: list[str] = []
            for match in _CASE_DECL.finditer(body):
                name = match.group(1)
                seen.append(name)
                if name not in ALLOWED_PLATFORM_CASES:
                    _report(violations, tails, rel, code, begin + match.start(),
                            f"MusicPlatform 不得新增 case `{name}` —— 枚举固定为 "
                            f"{'/'.join(ALLOWED_PLATFORM_CASES)}；B 站榜是搜索种子、不是播放源，"
                            "不新增 `MusicPlatform.bilibili`（FR-HOME-009 / 计划 E5 / BILI-REQ §5）；"
                            "确需特例请在同一行标 // gate-g23-ok 并写理由")
            missing = [name for name in ALLOWED_PLATFORM_CASES if name not in seen]
            if missing:
                _report(violations, tails, rel, code, enum_match.start(),
                        f"MusicPlatform 少了 case {'/'.join(missing)} —— 5 个 case 固定 "
                        f"{'/'.join(ALLOWED_PLATFORM_CASES)}（FR-HOME-009 / 计划 E5）")

    # R1b：enum 体之外（如 extension MusicPlatform { static let bilibili ... }）任何 bili* 标识符。
    for match in _BILI_TOKEN.finditer(code):
        if body_range is not None and body_range[0] <= match.start() < body_range[1]:
            continue
        _report(violations, tails, rel, code, match.start(),
                f"Platform.swift 出现含 bili 的标识符 `{match.group(0)}` —— 不得用静态属性/扩展"
                "伪装出 `MusicPlatform.bilibili`（FR-HOME-009 / 计划 E5）；确需特例请在同一行标 "
                "// gate-g23-ok 并写理由")


# ---------------------------------------------------------------------------
# R2：B 站展示身份
# ---------------------------------------------------------------------------

def _scan_bili_rows(violations: list[Violation], tails: list[str], rel: str,
                    code: str, commentless: str, in_features: bool, in_app: bool,
                    in_playback: bool, in_player: bool, is_provider: bool) -> None:
    path_is_bili = bool(_BILI_PATH.search(rel))
    for start, open_index, close_index, args in _calls(_DISPLAYED_TRACK_CTOR, code, commentless):
        call_text = commentless[open_index:close_index + 1]
        is_bili = path_is_bili or bool(_BILI_CALL_MARK.search(call_text))
        if is_bili:
            amap = _arg_map(args)
            platform = amap.get("platform")
            if platform is None:
                _report(violations, tails, rel, code, start,
                        "B 站榜行 DisplayedTrack 必须显式写 `platform: .local` —— 合成行身份只表示"
                        "「非四平台直连」，用 `.kuwo`/`.netease` 等冒充会让来源标签/取流/搜索误判"
                        "（FR-HOME-009 / 计划 E5）；确需特例请在同一行标 // gate-g23-ok 并写理由")
            elif not _PLATFORM_LOCAL.match(platform[0].strip()):
                _report(violations, tails, rel, code, platform[1],
                        f"B 站榜行 `platform` 必须是 `.local`，实际是 `{platform[0]}` —— 不得用 "
                        "`.kuwo`/`.netease` 等在线平台冒充（FR-HOME-009 / 计划 E5）；确需特例请在同一行标 "
                        "// gate-g23-ok 并写理由")
            for field in _DISPLAY_FIELDS:
                if field in amap and _RESOLVED_SOURCE.search(amap[field][0]):
                    _report(violations, tails, rel, code, amap[field][1],
                            f"B 站榜行的展示字段 `{field}` 取了 `{amap[field][0]}` —— 展示身份只取榜单行"
                            "（item.title/singer/album/coverURL，duration=0），解析结果只进 TrackSeed、"
                            "永不回写（FR-HOME-009 / 计划 E5）；确需特例请在同一行标 // gate-g23-ok 并写理由")
            if "id" in amap and _ID_UNSAFE.search(amap["id"][0]):
                _report(violations, tails, rel, code, amap["id"][1],
                        f"B 站榜行的 `id` 取了 `{amap['id'][0]}` —— 行身份必须是合成身份 "
                        "`TrackID(platform: \"bilibili\"|bilibiliTrackPlatform, raw: music_id)`，"
                        "不得用解析候选的 id/四平台在线身份（FR-HOME-009 / 计划 E5）；确需特例请在同一行标 "
                        "// gate-g23-ok 并写理由")
            if in_features or in_app:
                _report(violations, tails, rel, code, start,
                        "Feature/Demo 不得自造 B 站行 `DisplayedTrack(...)` —— B 站行唯一映射是 "
                        "JZDomain 的 `BiliSeedRules`（`BiliRowRules.track(from:)` / "
                        "`BiliChartItem.displayedTrack`）（FR-HOME-009 / 计划 E5）；"
                        "确需特例请在同一行标 // gate-g23-ok 并写理由")
        if is_provider:
            _report(violations, tails, rel, code, start,
                    "TrackSeedProviding 实现文件不得构造 `DisplayedTrack(...)` —— 解析器只返回 "
                    "TrackSeed、拿不到展示字段的写入口（FR-HOME-009 / 计划 E5）；确需特例请在同一行标 "
                    "// gate-g23-ok 并写理由")
        if in_playback or in_player:
            _report(violations, tails, rel, code, start,
                    "播放/播放器层不得构造 `DisplayedTrack(...)` —— 播放页/队列/MiniPlayer 的展示身份"
                    "只能来自 `queue.items[index]` / `PlaybackState.currentItem`，解析结果只进 seed"
                    "（FR-HOME-009 / 计划 E5）；确需特例请在同一行标 // gate-g23-ok 并写理由")


def _scan_display_overrides(violations: list[Violation], tails: list[str], rel: str,
                            code: str) -> None:
    for match in _DISPLAY_OVERRIDE.finditer(code):
        _report(violations, tails, rel, code, match.start(),
                f"出现回写助手 `{match.group(0)}` —— 展示字段不得从解析结果回写/复制（旧版 R9/R17 的 "
                "displayIdentity 病根）；B 站行只取榜单行、解析只进 TrackSeed（FR-HOME-009 / 计划 E5）；"
                "确需特例请在同一行标 // gate-g23-ok 并写理由")


# ---------------------------------------------------------------------------
# R3：取流种子唯一入口
# ---------------------------------------------------------------------------

def _scan_seed_entry(violations: list[Violation], tails: list[str], rel: str,
                     code: str, commentless: str, in_features: bool, in_network: bool,
                     in_packages: bool, in_playback: bool, in_download: bool,
                     in_stream: bool, is_provider: bool) -> None:
    def forbidden_in_layer(scope: str) -> None:
        for pattern, label in (
            (_TRACK_SEED_CTOR, "TrackSeed("),
            (_PLAYBACK_TARGET_CTOR, "PlaybackTarget("),
            (_BILI_SEED_RESOLVER_CTOR, "BiliSeedResolver(/BilibiliSeedResolver("),
            (_IDENTITY_PROVIDER_CTOR, "IdentityTrackSeedProvider("),
        ):
            for match in pattern.finditer(code):
                _report(violations, tails, rel, code, match.start(),
                        f"{scope} 不得构造 `{label}` —— 取流种子只经 `TrackSeedProviding` / "
                        "`PlaybackTarget(display:seed:)`，由 AppContainer 组合根注入、Domain 解析；"
                        "Feature 只传 `[DisplayedTrack]` 给 QueueStarting/DownloadServing"
                        "（FR-HOME-009 / 计划 E5）；确需特例请在同一行标 // gate-g23-ok 并写理由")

    if in_features:
        forbidden_in_layer("JZFeatures")
    if in_network:
        forbidden_in_layer("JZNetwork")

    if in_packages and not in_features and not in_network:
        for match in _TRACK_SEED_CTOR.finditer(code):
            if rel == STREAM_FILE or is_provider:
                continue
            _report(violations, tails, rel, code, match.start(),
                    "`TrackSeed(` 只允许在 `JZCore/Stream.swift` 或 `TrackSeedProviding` 实现文件"
                    "（如 `BiliSeedResolver.swift`）；其它位置请经 `TrackSeedProviding` 拿 seed"
                    "（FR-HOME-009 / 计划 E5）；确需特例请在同一行标 // gate-g23-ok 并写理由")
        for match in _PLAYBACK_TARGET_CTOR.finditer(code):
            if rel == STREAM_FILE or in_playback or in_download or in_stream or is_provider:
                continue
            _report(violations, tails, rel, code, match.start(),
                    "`PlaybackTarget(` 只允许在 `JZCore/Stream.swift`、`JZDomain/Playback/**`、"
                    "`JZDomain/Download/**`、`JZDomain/Stream/**` 或 `TrackSeedProviding` 实现文件；"
                    "其它位置不得自造取流目标（FR-HOME-009 / 计划 E5）；确需特例请在同一行标 "
                    "// gate-g23-ok 并写理由")

    if rel in (PLAYBACK_ENGINE_FILE, DOWNLOAD_ENGINE_FILE) and not _TS_PROVIDER.search(code):
        _report(violations, tails, rel, code, 0,
                f"`{rel.rsplit('/', 1)[-1]}` 必须注入并引用 `TrackSeedProviding` —— 播放/下载的取流"
                "seed 统一由 provider 解析（B 站行走 `BiliSeedResolver`，普通记录走默认实现）"
                "（FR-HOME-009 / 计划 E5）；确需特例请在同一行标 // gate-g23-ok 并写理由")

    if in_playback or in_download:
        for start, open_index, close_index, args in _calls(_PLAYBACK_TARGET_CTOR, code, commentless):
            amap = _arg_map(args)
            if "seed" not in amap:
                _report(violations, tails, rel, code, start,
                        "Playback/Download 构造 `PlaybackTarget(` 必须带 `seed:` —— 不得退回 "
                        "`TrackSeed(display:)` 绕过 `TrackSeedProviding`（B 站行会取流失败/身份错位）"
                        "（FR-HOME-009 / 计划 E5）；确需特例请在同一行标 // gate-g23-ok 并写理由")
            elif re.fullmatch(r"nil", amap["seed"][0].strip()):
                _report(violations, tails, rel, code, amap["seed"][1],
                        "`PlaybackTarget(display: ..., seed: nil)` 会回退 `TrackSeed(display:)`，"
                        "绕过 `TrackSeedProviding`（FR-HOME-009 / 计划 E5）；确需特例请在同一行标 "
                        "// gate-g23-ok 并写理由")


# ---------------------------------------------------------------------------
# R4：Feature 发现层不得持有解析结果 / 取流种子
# ---------------------------------------------------------------------------

def _scan_features_discover(violations: list[Violation], tails: list[str], rel: str,
                            code: str) -> None:
    for match in _R4_TOKENS.finditer(code):
        _report(violations, tails, rel, code, match.start(),
                f"Feature 发现层出现 `{match.group(0)}` —— UI 不得持有/读取解析结果或取流种子："
                "行/播放页/队列/搜索/定位都只认榜单行 `DisplayedTrack`，解析在 Domain 的 "
                "`TrackSeedProviding` 里完成、失败只在播放侧呈现；队列必须是展示整列"
                "（FR-HOME-009 / FR-HOME-007 / 计划 E5）；确需特例请在同一行标 // gate-g23-ok 并写理由")


# ---------------------------------------------------------------------------
# R5：B 站 seed 文件不得自造身份判定
# ---------------------------------------------------------------------------

def _scan_bili_seed_identity(violations: list[Violation], tails: list[str], rel: str,
                             code: str) -> None:
    for match in _LOWER_FOLD.finditer(code):
        _report(violations, tails, rel, code, match.start(),
                f"B 站 seed 文件出现 `{match.group(0)}` 归一化 —— 身份/版本/歌手匹配必须复用 "
                "`IdentityEngine` / `IdentityPolicies`，不得自造第二套（NFR-ARCH-001/002 / "
                "FR-HOME-009）；确需特例请在同一行标 // gate-g23-ok 并写理由")
    for match in _IDENTITY_ALGO.finditer(code):
        _report(violations, tails, rel, code, match.start(),
                f"B 站 seed 文件出现相似度/距离算法 `{match.group(0)}` —— 一套身份引擎：用 "
                "`IdentityEngine.verdict`/`singerMatches`/`classifyVersion`（NFR-ARCH-001/002 / "
                "FR-HOME-009）；确需特例请在同一行标 // gate-g23-ok 并写理由")
    for number, line_text in enumerate(code.splitlines(), start=1):
        if not _META_CONTAINS.search(line_text):
            continue
        if "IdentityEngine" in line_text or "IdentityPolicies" in line_text:
            continue
        if _escaped(tails, number):
            continue
        violations.append(Violation(
            path=rel, line=number, rule=GATE_ID,
            message="B 站 seed 文件对元数据字段做 `.contains(` 判同曲/歌手 —— 必须走 "
                    "`IdentityEngine`/`IdentityPolicies`（一套身份引擎；NFR-ARCH-001/002 / "
                    "FR-HOME-009）；确需特例请在同一行标 // gate-g23-ok 并写理由"))


# ---------------------------------------------------------------------------
# 扫描入口
# ---------------------------------------------------------------------------

def scan(root: Path, _opts) -> ScanResult:
    files = iter_swift_files(root, SCOPE_GLOBS)
    violations: list[Violation] = []
    for path in files:
        raw = read_text(path)
        if not raw:
            continue
        rel = relative(root, path)
        posix = "/" + rel
        tails = comment_tails(raw)
        code = strip_comments_and_strings(raw)
        commentless = strip_comments_only(raw)

        in_app = rel.startswith("ios-v3/App/")
        in_packages = rel.startswith(PACKAGES_SOURCES_PREFIX)
        in_features = FEATURES_MARK in posix
        in_features_discover = FEATURES_DISCOVER_MARK in posix
        in_player = FEATURES_PLAYER_MARK in posix
        in_network = NETWORK_MARK in posix
        in_playback = PLAYBACK_DOMAIN_MARK in posix
        in_download = DOWNLOAD_DOMAIN_MARK in posix
        in_stream = STREAM_DOMAIN_MARK in posix
        is_provider = bool(_PROVIDER_CONFORMANCE.search(code))

        # R1：Platform.swift（R1a/R1b）或全仓引用（R1c）
        if rel == PLATFORM_FILE:
            _scan_platform(violations, tails, rel, code)
        else:
            for match in _REPO_CASE_BILI.finditer(code):
                _report(violations, tails, rel, code, match.start(),
                        "出现 `case bilibili`/`case bili` —— 不新增 `MusicPlatform.bilibili`；"
                        "B 站榜是搜索种子、不是播放源（FR-HOME-009 / 计划 E5 / BILI-REQ §5）；"
                        "确需特例请在同一行标 // gate-g23-ok 并写理由")
            for match in _MP_QUALIFIED_BILI.finditer(code):
                _report(violations, tails, rel, code, match.start(),
                        "出现 `MusicPlatform.bilibili`/`MusicPlatform.bili` —— 不新增 "
                        "`MusicPlatform.bilibili`（FR-HOME-009 / 计划 E5）；确需特例请在同一行标 "
                        "// gate-g23-ok 并写理由")

        # R2
        _scan_display_overrides(violations, tails, rel, code)
        _scan_bili_rows(violations, tails, rel, code, commentless,
                        in_features, in_app, in_playback, in_player, is_provider)

        # R3
        _scan_seed_entry(violations, tails, rel, code, commentless,
                         in_features, in_network, in_packages, in_playback, in_download,
                         in_stream, is_provider)

        # R4
        if in_features_discover:
            _scan_features_discover(violations, tails, rel, code)

        # R5：产品包内路径含 bili+seed，或 provider 实现且定义了 func seed(for…
        bili_seed_scope = in_packages and (
            ("bili" in rel.lower() and "seed" in rel.lower())
            or (is_provider and "func seed(for" in code)
        )
        if bili_seed_scope:
            _scan_bili_seed_identity(violations, tails, rel, code)

    violations.sort(key=lambda item: (item.path, item.line))
    return ScanResult(violations, f"扫描 {len(files)} 个 Swift 文件")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
