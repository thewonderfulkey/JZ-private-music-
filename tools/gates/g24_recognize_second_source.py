#!/usr/bin/env python3
"""G24 识曲第二源与隐私（FR-REC-003/004/005/006/007/010/011；NFR-PRIV-002；NFR-ARCH-001/002/005；v3-M7 S1；计划 S1-11）。

抓什么：识曲链上「第二套选序/打分、UI 自己搜索/解析/造引擎、引擎造展示行、单元素队列、
采集/指纹/去设置使用点出圈、录音落盘/第二份历史、视图 sleep/引擎吞错、原唱字面量散落、
demo 夹具渗进产品包」—— 旧版识曲的历史病根：
  - 8 因子打分（`RecognizeScore` / `memberScore` / `fuse`）把正确答案排走（《谁》/曲肖冰）；
  - 主结果与卡面不同源（v2.4.140：卡面用候选、播放用 resolved）；
  - 「只播一首」3 次（`playSingle` / 单元素队列，绕过整列队列）；
  - 「原唱」凭同歌手乱标（v2.4.143；字面量与标签判定散落）；
  - 录音隐私承诺「不保存、也不上传」：音频只内存、历史唯一源 `LibraryStore`；
  - demo 夹具/调试环境变量（`DemoRecognize` / `JZ_RECOGNIZE_*`）渗进产品包；
  - 视图倒计时 `Task.sleep`（G04 缺位）、Domain/Adapter 用 `try?`/空 `catch` 吞错。

为什么编译器管不了：`memberScore`、`SearchServing`、`SearchRequest(recordHistory: true)`、
`play(from: [main])`、`AVAudioEngine()`、`FileManager`、`try?`、`"原唱"`、`DemoRecognize`
全是合法 Swift，编译结果与正确写法一模一样；编译器不问「选序有没有打分、UI 有没有自己搜、
展示行谁造、队列是不是整列、音频有没有落盘、字面量从哪来、demo 有没有进 Release」。

结构解（M7-S1，2026-12-16 计划 S1-11 + rec-research §4.7-2 校准）：
  - 双通道结果只按官方序：`RecognizeRules.orderedCandidates`（酷狗非空用酷狗，否则网易；不重排/不打分）；
  - 过闸只经 `RecognizeRules.resolve` / `fallbackOriginal`（`IdentityEngine.verdict` +
    `DurationTolerance.recognizePrimary` + 歌手硬闸）；`JZDomain/Recognize/**` 不得直接调
    `IdentityEngine.*`（`baseTitle` 除外，用于 title-only 宽搜词）或旧版 `RecognizeRules.pick`；
  - 解析只经注入的 `SearchServing`（`SearchEngine` 只在 App 组合根构造；所有 `SearchRequest`
    必须显式 `recordHistory: false`，E7）；Domain 不得造 `DisplayedTrack` / `PlayQueue` / `QueueFactory`；
  - Features 只拿 `RecognizeControlling` / `QueueStarting` / `SettingsStore` / `SystemSettingsOpening`；
    结果卡/其它版本/历史全部读 `RecognizeResult` / `history`；点主结果 `play(from: [main] + others)`、
    点其它版本 `play(from: others)`、点历史 `play(from: history)`，禁单元素数组起播；
  - 麦克风采集（`AVAudioApplication` / `requestRecordPermission` / `AVAudioEngine(` / `installTap(`）
    只许 `JZMusicAdapters/Sources/JZAudio/**`；`import WebKit` / `WKWebView(` / `WKUserContentController`
    只许 `JZMusicAdapters/Sources/JZPlatform/**`；`openSettingsURLString` / `UIApplication.shared.open`
    只许 `JZPlatform/**`（不碰 `AudioSessionLive.swift` 的 `AVAudioSession`：会话唯一配置点仍在 JZAudio）；
  - 录音只内存：识曲采集/指纹/引擎/UI 不得写文件、开 `FileManager`/`FileStore`/`UserDefaults`/`@AppStorage`；
    识曲历史唯一源 `LibraryStore`（不得出现 `Data/RecognizeHistory.json` 字符串）；
  - 倒计时/早问在引擎（经注入 `RecognizeTicking`）；Features 不 sleep/Timer；Domain/Audio/Platform
    识曲文件禁 `try?` 与空 `catch`（`JZPlatform/Recognize` 的 ticker/指纹桥允许 `Task.sleep`，只禁吞错）；
  - 「原唱」等徽标字面量只在 JZCore（`RecognizeCopy` / `RecognizeRules`）；Domain/Features/Adapter 只引用；
  - `DemoRecognize` / `JZ_RECOGNIZE_` 只在 `ios-v3/App`、`ios-v3/UITests`、`Tests`；产品包 Sources 一律禁。

可执行口径（扫描 `ios-v3/Packages/*/Sources/**/*.swift` + `ios-v3/App/**/*.swift`；Tests/UITests 不扫；
R1–R5 判去注释、去字符串后的代码；R2 的 `SearchRequest(` 用只去注释代码解析实参；R4 历史路径与 R6
读字符串字面量；R7 判去注释代码 + 字符串）。下列任一命中即红：
  R1 免打分/官方序：识曲源码（`JZCore/**/Recognize*`、`JZDomain/Recognize/**`、`JZFeatures/Recognize/**`、
     适配器 `JZAudio|JZPlatform|JZNetwork` 的 `*/Recognize/**` 或 `Recognize*` 文件）出现
     `memberScore|RecognizeScore|fuseCandidates|fuse|candidateScore|scoreWeight|rankingScore|reRank|rerank|rescore|score|scores`
     整词 → 红（官方顺序由 `RecognizeRules.orderedCandidates` 守；不要求闸证明排序，靠规则+单测）。
     注意：`rank` 字段（候选官方序）不红；`RecognizePolicies` 里的 `durationTolerance` 等不红。
  R2 主结果同源 / 不重搜 / 整列队列：
     R2a `JZFeatures/Recognize/**` 出现 `SearchServing|SearchEngine|SearchRequest|IdentityEngine|QueueFactory|
         PlayQueue(|RecognizeEngine|AudioCaptureLive|NeteaseFingerprintLive|RecognizeRules.` → 红；
     R2b `JZDomain/Recognize/**` 出现 `SearchEngine`（具体实现，只在 App 组合根构造）、
         `RecognizeRules.pick`（旧版选序入口）、`IdentityEngine.<非 baseTitle>`（身份判定只许在
         `RecognizeRules.resolve/fallbackOriginal`）、`PlayQueue(`、`QueueFactory.`、`DisplayedTrack(`
         → 红（`SearchServing`、`SearchRequest(recordHistory: false)`、其它 `RecognizeRules.*`、
         `IdentityEngine.baseTitle` 允许）；
     R2c `JZDomain/Recognize/**` 的每个 `SearchRequest(` 必须带 `recordHistory: false`（缺省/`true`/
         非字面量 `false` → 红；E7 不写搜索历史）；
     R2d `JZFeatures/Recognize/**` 与 `JZDomain/Recognize/**` 出现单元素数组起播
         `play(from: [标识符])`（`[` 后单个表达式、无逗号、闭 `]` 后紧跟 `,` 或 `)`，如 `play(from: [main], ...)`）
         → 红（`[main] + others`、`others.map(\\.track)`、`history`、`[a, b]` 不匹配）；
     R2e 识曲规则文件（JZCore 内文件名以 `Recognize` 开头且含 `func resolve(` / `func fallbackOriginal(`
         的文件，优先含 `func resolve(` 者；没有则退回 `RecognizeRules.swift`）必须同时含
         `IdentityEngine` 与 5s 时长闸 `DurationTolerance.recognizePrimary`——实际实现经策略别名
         `RecognizePolicies.durationTolerance` 引用时，要求 `JZCore/Policies/RecognizePolicies.swift`
         把 `durationTolerance` 绑定为 `DurationTolerance.recognizePrimary`（否则同样红）；
         `JZCore` 有识曲文件却找不到规则文件 → 红；注释里的字样不算，按去注释去字符串的代码判。
  R3 采集/指纹/开设置使用点唯一（全产品源码 + App）：
     R3a `AVAudioApplication|requestRecordPermission|AVAudioEngine(|installTap(` 只许 `JZAudio/**`；
     R3b `import WebKit|WKWebView(|WKUserContentController` 只许 `JZPlatform/**`；
     R3c `openSettingsURLString|UIApplication.shared.open` 只许 `JZPlatform/**`；出圈 → 红。
  R4 录音只内存 / 唯一历史：
     R4a 识曲相关文件（`JZAudio/**/Recognize*`、`JZPlatform/Recognize/**`、`JZDomain/Recognize/**`、
         `JZFeatures/Recognize/**`）出现 `AVAudioFile(|AVAudioRecorder|FileManager|FileStore|writeAtomically|
         Data(contentsOf:|.write(to:|UserDefaults|@AppStorage` → 红（内存 `Data()` 缓冲允许）；
     R4b 任何识曲文件（R1 范围）字符串字面量出现 `Data/RecognizeHistory.json` → 红（唯一源=LibraryStore）。
  R5 禁延时 / 禁吞错（识曲范围）：
     R5a `JZFeatures/Recognize/**` 出现 `Task.sleep|asyncAfter|Timer|ContinuousClock` → 红；
     R5b `JZDomain/Recognize/**`、`JZAudio/**/Recognize*`、`JZPlatform/Recognize/**` 出现 `try?` 或
         空 `catch {}` → 红（`try await` 不算；`JZPlatform/Recognize` 的 `Task.sleep` 允许）。
  R6 原唱字面量只在 JZCore：`JZDomain/Recognize/**`、`JZFeatures/Recognize/**`、适配器识曲文件出现
     字符串字面量含 `原唱` → 红（徽标/文案只来自 JZCore `RecognizeCopy`/`FailureCopy`/`RecognizeRules`）。
  R7 demo 隔离：`ios-v3/Packages/*/Sources/**` 代码或字符串出现 `DemoRecognize|JZ_RECOGNIZE_` → 红
     （App / UITests / Tests 允许；`#if DEBUG` 也不放行产品层）。

允许（不红）：
  - 注释、块注释、字符串、多行字符串里的同形文本（R1–R5 判去注释/去字符串后的代码；R6/R4b 只读
    字符串字面量本身；R7 判去注释后的代码+字符串，注释不算）；
  - `JZAudio/Recognize/RecognizeAudioCaptureLive.swift` 的 `AVAudioApplication.requestRecordPermission`、
    `AVAudioEngine()`、`installTap(...)`、内存 `Data()` 缓冲；`JZAudio/AudioSessionLive.swift` 的
    `AVAudioSession`（不在 R3 禁表，仍是会话唯一配置点）；`JZAudio/DemoPorts.swift` 等非识曲文件；
  - `JZPlatform/Recognize/NeteaseFingerprintLive.swift` 的 `import WebKit` / `WKWebView(` /
    `WKUserContentController` 与 `Task.sleep`（截止等待）、`SystemSettingsOpeningLive.swift` 的
    `UIApplication.openSettingsURLString` / `UIApplication.shared.open`、`RecognizeTickerLive.swift` 的
    `Task.sleep` + 非空 `catch`；
  - `JZDomain/Recognize/RecognizeEngine.swift` 注入 `any SearchServing`、构造
    `SearchRequest(..., recordHistory: false)`、调用 `RecognizeRules.orderedCandidates/resolve/
    fallbackOriginal/otherVersions/mainBadge/evidence`、`IdentityEngine.baseTitle(...)`、无 `try?`/空 catch、
    不造 `DisplayedTrack`/`PlayQueue`/`QueueFactory`；
  - `JZCore/RecognizeRules.swift`（含 `IdentityEngine` + `DurationTolerance.recognizePrimary`、可写 `"原唱"`
    或引用 `RecognizeCopy.badgeOriginal`）、`RecognizeCopy.swift`、`RecognizePolicies.swift`；
  - `JZFeatures/Recognize/**` 只调 `RecognizeControlling` / `QueueStarting` / `SettingsStore` /
    `SystemSettingsOpening`，`play(from: [main] + others, ...)`、`play(from: others.map(\\.track), ...)`、
    `play(from: history, ...)`，读 `RecognizeResult` / `history` / `RecognizeCopy` / `FailureCopy`；
  - `ios-v3/App` 的 `DemoRecognize.swift`、`AppContainerRecognize.swift`（`DemoRecognize` / `JZ_RECOGNIZE_*`、
    `SearchEngine(`/`RecognizeEngine(`/`RecognizeAudioCaptureLive(`/`NeteaseFingerprintLive(` 构造都在组合根 App）；
  - `ios-v3/UITests/**`、`**/Tests/**` 不扫描（其中 `try?`/`"原唱"`/`DemoRecognize` 不红）；
  - `LibraryStore.swift` / `MigrationModels.swift` 里的 `"Data/RecognizeHistory.json"`（历史唯一源的实现，
    不是识曲文件，不归 R4b）。

逃逸：违规同一行写 `// gate-g24-ok`，标记后**必须写理由**（如 `// gate-g24-ok 验收探针，M7 收口删除`）；
必须与违规同一行（写上一行不算），只写标记不写理由不算，写在字符串/多行字符串/块注释里的同形文本不算
注释逃逸，其它闸的逃逸标记（`gate-g23-ok` 等）不放行 G24。多行字符串里的违规按 `原唱`/路径实际所在行报，
逃逸标记写在该行；R2e 的文件级缺失报在文件第 1 行。

不查什么（已知限制）：
  - 文本级，不是语义：`typealias SE = SearchEngine; SE(...)`、`let f = RecognizeRules.pick`、间接调用、
    动态拼接、`registerDefaults` 代替 `UserDefaults.standard` 等别名/绕过抓不到；
  - 不能证明官方顺序真的没重排、队列真的是整列、卡面字段真的取 `main`（R1/R2 只抓文本级残余：
    官方序由 `RecognizeRulesTests` + `RecognizeEngineTests` 单测、队列与卡面同源由单测 + UI + 真机 D-REC 钉住）；
  - 不能证明录音真的没上传第三方：R4 只证「无文件写入 + 采集/指纹使用点唯一」；上传协议由网络层评审/真机
    抓包（预算）核对；
  - R4a 只扫列出的四个识曲目录：`JZNetwork/Recognize/**` 适配器写文件抓不到（适配器只解析 HTTP，
    仍然靠评审/测试）；`JZAudio/AudioSessionLive.swift` 不在 R4a（它不碰音频数据，只配会话）；
  - R5a 只禁 `JZFeatures/Recognize/**` 的 sleep：平台层 `RecognizeTickerLive`/`NeteaseFingerprintLive`
    的 `Task.sleep` 是允许的（ticker 与桥等待），`RecognizeEngine` 自己也不直接 `Task.sleep` 由 R5b 只抓
    吞错不抓 sleep（引擎倒计时经注入 ticker；`App` 启动路径不归 G24，G04 缺位仍在 infra 记录）；
  - R5b 空 `catch` 只认 `catch {}` / `catch { }`（含换行）：`catch let e { }`、`catch where ... { }`、
    `do { } catch {}` 变体或 `defer` 等抓不到；`try?` 只认 `try ?`（`try!` 不归本闸，G03 精神）；
  - R6 只认字符串字面量里的 `原唱`：`"原" + "唱"`、变量/常量拼接、raw string 里插值表达式抓不到；
    注释里的「原唱」不算；App 的 demo/UI 文案不在 R6 范围（只 JZCore/Domain/Features/Adapter）；
  - R7 按词根前缀/子串判 `DemoRecognize` / `JZ_RECOGNIZE_`：改名的 demo 开关（如 `isDemoMode`）抓不到；
    不区分 `#if DEBUG` / Release（产品包内即使 `#if DEBUG` 也判红，需证明不含 demo 或同行逃逸）；
  - R2e 规则文件按 JZCore 内 `func resolve(` 优先、其次 `func fallbackOriginal(`、再次 `RecognizeRules.swift`；
    若把 `resolve` 定义在别处且 `RecognizeRules.swift` 只是空壳，需同步改闸（README「真实边界」写清）；
  - R2 对 `SearchRequest(` 实参只认 `recordHistory: false` 字面量：先建变量再传 `SearchRequest(text:...)` 用默认
    `true` 会红；若用常量 `RecognizePolicies.searchRecordHistory` 等非 `false` 字面量写法，需同行逃逸并写理由；
  - raw string（`#"..."#`）与正则字面量不做完整 Swift 词法（同 `gate_util` 口径）；
  - 闸只认文本，不区分 `#if DEBUG` / Release 分支（与 G22/G23 同口径）。

用法：python tools/gates/g24_recognize_second_source.py --root <repo>
退出码 0 = 绿，1 = 红，2 = 闸无法执行（`--root` 不存在等）。
"""
from __future__ import annotations

import re
import sys
from dataclasses import dataclass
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
    string_literals,
    strip_comments_and_strings,
    strip_comments_only,
)

GATE_ID = "G24"
TITLE = "识曲第二源与隐私"
# 逃逸标记必须与违规同一行，且标记后要写理由（空理由不算逃逸）。
ESCAPE = re.compile(r"//\s*gate-g24-ok(?![A-Za-z0-9_-])(.*)$")

SCOPE_GLOBS = ("ios-v3/Packages/*/Sources", "ios-v3/App")

CORE_RULES_FILE = "ios-v3/Packages/JZCoreKit/Sources/JZCore/RecognizeRules.swift"
PACKAGES_SOURCES_PREFIX = "ios-v3/Packages/"
APP_PREFIX = "ios-v3/App/"

JZ_CORE_MARK = "/Sources/JZCore/"
JZ_DOMAIN_MARK = "/Sources/JZDomain/"
JZ_NETWORK_MARK = "/Sources/JZNetwork/"
JZ_PLATFORM_MARK = "/Sources/JZPlatform/"
JZ_AUDIO_MARK = "/Sources/JZAudio/"
JZ_FEATURES_MARK = "/Sources/JZFeatures/"

# ── R1：免打分 / 官方序 ──────────────────────────────────────────────────────
# 只禁打分/重排标识符（`rank` 是候选官方序字段，不能禁；`orderedCandidates` 里的排序不算）。
_R1_SCORE = re.compile(
    r"\b(?:memberScore|RecognizeScore|fuseCandidates|fuse|candidateScore|scoreWeight"
    r"|rankingScore|reRank|rerank|rescore|score|scores)\b")

# ── R2：主结果同源 / 不重搜 / 整列队列 ───────────────────────────────────────
_R2_FEATURES_FORBIDDEN = re.compile(
    r"\b(?:SearchServing|SearchEngine|SearchRequest|IdentityEngine|QueueFactory|RecognizeEngine)\b"
    r"|\bPlayQueue\s*\(|AudioCaptureLive\b|NeteaseFingerprintLive\b|RecognizeRules\s*\.")
_R2_DOMAIN_SEARCH_ENGINE = re.compile(r"\bSearchEngine\b")
_R2_DOMAIN_OLD_PICK = re.compile(r"\bRecognizeRules\s*\.\s*pick\b")
# 只允许 IdentityEngine.baseTitle（title-only 宽搜词）；其它成员（verdict/singerMatches/identityKey…）→ 红。
_R2_DOMAIN_IDENTITY = re.compile(
    r"\bIdentityEngine\s*\.\s*(?!baseTitle\b)[A-Za-z_][A-Za-z0-9_]*")
_R2_DOMAIN_QUEUE = re.compile(r"\bPlayQueue\s*\(|\bQueueFactory\s*\.")
_R2_DOMAIN_DISPLAYED_ROW = re.compile(r"\bDisplayedTrack\s*\(")
_SEARCH_REQUEST_CTOR = re.compile(r"\bSearchRequest\s*\(")
# 单元素数组起播：`play(from: [x], ...)` / `play(from: [x])`；`[x] + others`、`[a, b]`、
# `others.map(\.track)`、`history` 都不匹配（闭 `]` 后必须是 `,` 或 `)`）。
_SINGLE_ELEMENT_PLAY = re.compile(
    r"\.play\s*\(\s*from:\s*\[\s*[^,\]\[]+\s*\]\s*(?=[,)])")
_RESOLVE_DEF = re.compile(r"\bfunc\s+resolve\s*\(")
_FALLBACK_DEF = re.compile(r"\bfunc\s+fallbackOriginal\s*\(")
_CORE_GUARD_IDENTITY = "IdentityEngine"
_CORE_GUARD_TOLERANCE = "DurationTolerance.recognizePrimary"
_CORE_GUARD_TOLERANCE_ALIAS = "RecognizePolicies.durationTolerance"
# 策略别名合法，但唯一源必须仍绑定到 recognizePrimary（防把 durationTolerance 改成 15s 绕过 5s 时长闸）。
_TOLERANCE_BINDING = re.compile(
    r"\bdurationTolerance\s*(?::[^=\n]+)?=\s*DurationTolerance\s*\.\s*recognizePrimary\b")

# ── R3：采集 / 指纹 / 开设置使用点唯一 ──────────────────────────────────────
_R3_AUDIO_USE = re.compile(
    r"AVAudioApplication(?:\s*\.\s*requestRecordPermission)?|requestRecordPermission"
    r"|AVAudioEngine\s*\(|installTap\s*\(")
_R3_WEBKIT_USE = re.compile(r"\bimport\s+WebKit\b|WKWebView\s*\(|WKUserContentController")
_R3_SETTINGS_USE = re.compile(
    r"openSettingsURLString|UIApplication\s*\.\s*shared\s*\.\s*open")

# ── R4：录音只内存 / 唯一历史 ────────────────────────────────────────────────
_R4_FILE_IO = re.compile(
    r"AVAudioFile\s*\(|AVAudioRecorder|\bFileManager\b|FileStore|writeAtomically"
    r"|Data\s*\(\s*contentsOf:|\.write\s*\(\s*to:|\bUserDefaults\b|@AppStorage")
_RECOGNIZE_HISTORY_PATH = "Data/RecognizeHistory.json"

# ── R5：禁延时 / 禁吞错（识曲范围） ──────────────────────────────────────────
_R5_DELAY = re.compile(r"\bTask\s*\.\s*sleep\b|asyncAfter|\bTimer\b|ContinuousClock")
_R5_SWALLOW = re.compile(r"\btry\s*\?|\bcatch\s*\{\s*\}")

# ── R6 / R7 ──────────────────────────────────────────────────────────────────
_R6_ORIGINAL = "原唱"
_R7_DEMO = re.compile(r"DemoRecognize|JZ_RECOGNIZE_")


@dataclass
class _Source:
    """一个被扫描的 Swift 文件及其分层归类。"""

    rel: str
    posix: str
    base: str
    raw: str
    tails: list[str]
    code: str
    commentless: str
    in_app: bool
    in_packages: bool
    in_core: bool
    in_domain: bool
    in_network: bool
    in_platform: bool
    in_audio: bool
    in_features: bool
    is_core_recognize: bool
    in_domain_recognize: bool
    in_features_recognize: bool
    in_audio_recognize: bool
    in_platform_recognize: bool
    in_network_recognize: bool
    is_recognize: bool
    is_adapter_recognize: bool


# ---------------------------------------------------------------------------
# 公共：逃逸、参数解析
# ---------------------------------------------------------------------------

def _escaped(tails: list[str], line: int) -> bool:
    """同行 `// gate-g24-ok` 且后面有理由才算逃逸；裸标记、上一行、字符串里的同形文本都不算。"""
    tail = tails[line - 1] if 0 <= line - 1 < len(tails) else ""
    match = ESCAPE.search(tail)
    return match is not None and bool(match.group(1).strip())


def _report(violations: list[Violation], tails: list[str], rel: str, code: str,
            index: int, message: str) -> None:
    line = line_of(code, index)
    if _escaped(tails, line):
        return
    violations.append(Violation(path=rel, line=line, rule=GATE_ID, message=message))


def _report_line(violations: list[Violation], tails: list[str], rel: str,
                 line: int, message: str) -> None:
    if _escaped(tails, line):
        return
    violations.append(Violation(path=rel, line=line, rule=GATE_ID, message=message))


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


def _literal_line(start_line: int, content: str, needle: str) -> int:
    """字符串字面量里 needle 实际所在行（多行字符串按内容换行推进）。"""
    position = content.find(needle)
    if position < 0:
        return start_line
    return start_line + content[:position].count("\n")


# ---------------------------------------------------------------------------
# 各规则扫描
# ---------------------------------------------------------------------------

def _scan_r1(src: _Source, violations: list[Violation]) -> None:
    for match in _R1_SCORE.finditer(src.code):
        _report(violations, src.tails, src.rel, src.code, match.start(),
                f"识曲源码出现打分/重排标识符 `{match.group(0)}` —— 双通道结果只按官方序"
                "（酷狗非空用酷狗顺序、否则网易顺序）；不重排、不打分、不聚类（FR-REC-003 / D-04 / "
                "G24 R1；官方顺序由 RecognizeRules.orderedCandidates 守）；"
                "确需特例请在同一行标 // gate-g24-ok 并写理由")


def _scan_r2_features(src: _Source, violations: list[Violation]) -> None:
    for match in _R2_FEATURES_FORBIDDEN.finditer(src.code):
        _report(violations, src.tails, src.rel, src.code, match.start(),
                f"JZFeatures 识曲层出现 `{match.group(0)}` —— UI 只读 RecognizeResult / 调 "
                "RecognizeControlling、QueueStarting、SettingsStore、SystemSettingsOpening；不得自己搜索、"
                "解析、造识别引擎/采集/指纹实现或手造队列（FR-REC-006/008/011 / FR-PLAY-003 / G16 / "
                "NFR-ARCH-005 / G24 R2）；确需特例请在同一行标 // gate-g24-ok 并写理由")


def _scan_r2_domain(src: _Source, violations: list[Violation]) -> None:
    for match in _R2_DOMAIN_SEARCH_ENGINE.finditer(src.code):
        _report(violations, src.tails, src.rel, src.code, match.start(),
                "Domain 识曲层出现 `SearchEngine` —— SearchEngine 只在 App 组合根构造，经 `SearchServing` "
                "端口注入（唯一搜索入口）；引擎不得自造第二套搜索（NFR-ARCH-001 / G24 R2）；"
                "确需特例请在同一行标 // gate-g24-ok 并写理由")
    for match in _R2_DOMAIN_OLD_PICK.finditer(src.code):
        _report(violations, src.tails, src.rel, src.code, match.start(),
                "Domain 识曲层出现旧版 `RecognizeRules.pick` —— 结果选择只经 "
                "`RecognizeRules.resolve` / `fallbackOriginal`（JZCore 唯一规则源，含身份/5s 时长/歌手闸），"
                "不得回退旧 pick 选序（FR-REC-004/005 / D-04 / G24 R2）；"
                "确需特例请在同一行标 // gate-g24-ok 并写理由")
    for match in _R2_DOMAIN_IDENTITY.finditer(src.code):
        _report(violations, src.tails, src.rel, src.code, match.start(),
                f"Domain 识曲层直接调 `{match.group(0)}` —— 身份/时长/版本/歌手判定只许在 JZCore 的 "
                "`RecognizeRules.resolve` / `fallbackOriginal` 内（一套身份引擎）；Domain 只允许 "
                "`IdentityEngine.baseTitle` 用于 title-only 宽搜词（FR-REC-004/005 / NFR-ARCH-001 / G24 R2）；"
                "确需特例请在同一行标 // gate-g24-ok 并写理由")
    for match in _R2_DOMAIN_QUEUE.finditer(src.code):
        _report(violations, src.tails, src.rel, src.code, match.start(),
                f"Domain 识曲层出现 `{match.group(0)}` —— 起播只由 Feature 经 QueueStarting 走唯一队列入口"
                "（整列队列）；引擎不造 PlayQueue/QueueFactory（FR-REC-011 / FR-PLAY-003 / G16 / G24 R2）；"
                "确需特例请在同一行标 // gate-g24-ok 并写理由")
    for match in _R2_DOMAIN_DISPLAYED_ROW.finditer(src.code):
        _report(violations, src.tails, src.rel, src.code, match.start(),
                "Domain 识曲层不得构造 `DisplayedTrack(...)` —— 展示行只来自搜索结果/队列；候选→展示行"
                "唯一映射是 JZCore 的 `RecognizeRules.resolve`/`fallbackOriginal`（FR-REC-006 / G24 R2）；"
                "确需特例请在同一行标 // gate-g24-ok 并写理由")
    # R2c：SearchRequest 必须显式 recordHistory: false（E7 不写搜索历史）
    for start, open_index, close_index, args in _calls(_SEARCH_REQUEST_CTOR, src.code, src.commentless):
        amap = _arg_map(args)
        record = amap.get("recordHistory")
        if record is None:
            _report(violations, src.tails, src.rel, src.code, start,
                    "Domain 识曲层构造 `SearchRequest(...)` 必须显式传 `recordHistory: false` —— 识曲的"
                    "候选解析/title-only 宽搜都不得写入用户搜索历史（E7 / FR-REC / G24 R2）；"
                    "确需特例请在同一行标 // gate-g24-ok 并写理由")
        elif record[0].strip() != "false":
            _report(violations, src.tails, src.rel, src.code, record[1],
                    f"Domain 识曲层 `SearchRequest(recordHistory:)` 必须是字面量 `false`，实际是 "
                    f"`{record[0]}` —— 识曲搜索不得写入用户搜索历史（E7 / FR-REC / G24 R2）；"
                    "确需特例请在同一行标 // gate-g24-ok 并写理由")
    _scan_single_element_play(src, violations)


def _scan_single_element_play(src: _Source, violations: list[Violation]) -> None:
    for match in _SINGLE_ELEMENT_PLAY.finditer(src.code):
        _report(violations, src.tails, src.rel, src.code, match.start(),
                f"识曲代码出现单元素数组起播 `{match.group(0).strip()}` —— 点主结果=队列 "
                "`[main] + others`、点其它版本行=`others` 整列、点历史行=历史整列；不得用 "
                "`play(from: [main])` 这类硬编码单曲队列（FR-PLAY-003 / FR-REC-011 / G16 / G24 R2）；"
                "确需特例请在同一行标 // gate-g24-ok 并写理由")


def _scan_r3(src: _Source, violations: list[Violation]) -> None:
    audio_allowed = src.in_audio
    platform_allowed = src.in_platform
    for match in _R3_AUDIO_USE.finditer(src.code):
        if audio_allowed:
            continue
        _report(violations, src.tails, src.rel, src.code, match.start(),
                f"`{match.group(0)}` 只许在 `JZMusicAdapters/Sources/JZAudio/**`（麦克风采集/权限唯一使用点）；"
                "其它层不得直接碰音频采集（FR-REC-002 / NFR-ARCH-005 / G24 R3）；"
                "确需特例请在同一行标 // gate-g24-ok 并写理由")
    for match in _R3_WEBKIT_USE.finditer(src.code):
        if platform_allowed:
            continue
        _report(violations, src.tails, src.rel, src.code, match.start(),
                f"`{match.group(0)}` 只许在 `JZMusicAdapters/Sources/JZPlatform/**`（网易指纹桥只在 "
                "NeteaseFingerprintLive）；其它层不得内嵌 WebKit（D-16 / NFR-ARCH-005 / G24 R3）；"
                "确需特例请在同一行标 // gate-g24-ok 并写理由")
    for match in _R3_SETTINGS_USE.finditer(src.code):
        if platform_allowed:
            continue
        _report(violations, src.tails, src.rel, src.code, match.start(),
                f"`{match.group(0)}` 只许在 `JZMusicAdapters/Sources/JZPlatform/**`（去设置只经 "
                "SystemSettingsOpening 端口由 JZPlatform 打开）；其它层不得直接调 UIKit 开设置"
                "（FR-REC-009 / G02 / G24 R3）；确需特例请在同一行标 // gate-g24-ok 并写理由")


def _scan_r4(src: _Source, violations: list[Violation]) -> None:
    in_r4_file_io = (src.in_audio_recognize or src.in_platform_recognize
                     or src.in_domain_recognize or src.in_features_recognize)
    if in_r4_file_io:
        for match in _R4_FILE_IO.finditer(src.code):
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    f"识曲文件出现文件/持久化调用 `{match.group(0)}` —— 录音 PCM 只许在内存（`Data` 缓冲），"
                    "不写文件；历史唯一源是 LibraryStore（recordRecognized/recognizeHistory），"
                    "设置走 SettingsStore，不得自建存储/UserDefaults（NFR-PRIV-002 / FR-REC-010 / G24 R4）；"
                    "确需特例请在同一行标 // gate-g24-ok 并写理由")
    if src.is_recognize:
        for start_line, content in string_literals(src.raw):
            if _RECOGNIZE_HISTORY_PATH not in content:
                continue
            line = _literal_line(start_line, content, _RECOGNIZE_HISTORY_PATH)
            _report_line(violations, src.tails, src.rel, line,
                         f"识曲文件出现字符串 `{_RECOGNIZE_HISTORY_PATH}` —— 识曲历史唯一源是 "
                         "LibraryStore（recordRecognized/recognizeHistory/clearRecognizeHistory），"
                         "不得自建/直写历史文件（FR-REC-010 / NFR-ARCH-001 / G24 R4）；"
                         "确需特例请在同一行标 // gate-g24-ok 并写理由")


def _scan_r5(src: _Source, violations: list[Violation]) -> None:
    if src.in_features_recognize:
        for match in _R5_DELAY.finditer(src.code):
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    f"JZFeatures 识曲层出现延时 `{match.group(0)}` —— 倒计时/早问/通道预算都在 "
                    "RecognizeEngine（经注入 RecognizeTicking），视图不 sleep、不排定时器"
                    "（FR-REC-001/003 / NFR-REL-005 / G24 R5）；"
                    "确需特例请在同一行标 // gate-g24-ok 并写理由")
    in_r5_swallow = (src.in_domain_recognize or src.in_audio_recognize
                     or src.in_platform_recognize)
    if in_r5_swallow:
        for match in _R5_SWALLOW.finditer(src.code):
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    f"识曲 Domain/Adapter 出现吞错写法 `{match.group(0)}` —— 失败必须映射成 "
                    "AppFailure/RecognizeFailure 并由 FailureCopy 给出可看原因，不得 try?/空 catch 静默"
                    "（FR-REC-009 / NFR-REL-001 / G24 R5）；"
                    "确需特例请在同一行标 // gate-g24-ok 并写理由")


def _scan_r6(src: _Source, violations: list[Violation]) -> None:
    for start_line, content in string_literals(src.raw):
        if _R6_ORIGINAL not in content:
            continue
        line = _literal_line(start_line, content, _R6_ORIGINAL)
        _report_line(violations, src.tails, src.rel, line,
                     f"识曲 Domain/Features/Adapter 出现字符串字面量「{_R6_ORIGINAL}」—— 徽标/文案只许来自 "
                     "JZCore 的 RecognizeCopy / FailureCopy / RecognizeRules（只认平台证据；无 mark 不出原唱）；"
                     "其它层只能引用 `RecognizeCopy.badge*`（FR-REC-007 / G24 R6）；"
                     "确需特例请在同一行标 // gate-g24-ok 并写理由")


def _scan_r7(src: _Source, violations: list[Violation]) -> None:
    for match in _R7_DEMO.finditer(src.commentless):
        _report(violations, src.tails, src.rel, src.commentless, match.start(),
                f"产品包内出现 demo/调试词根 `{match.group(0)}` —— 识曲测试夹具与调试环境变量只许放 "
                "`ios-v3/App`、`ios-v3/UITests`、`**/Tests/**`（`DemoRecognize` / `JZ_RECOGNIZE_*`）；"
                "即使 `#if DEBUG` 也不许渗进产品层（计划 S1-11 / G24 R7）；"
                "确需特例请在同一行标 // gate-g24-ok 并写理由")


def _check_core_resolver(sources: list[_Source], violations: list[Violation]) -> None:
    """R2e：JZCore 有识曲模块时，规则文件必须同时含 IdentityEngine 与 recognizePrimary 时长闸。"""
    core_recognize = [src for src in sources if src.in_core and src.base.startswith("Recognize")]
    if not core_recognize:
        return
    # 只在 JZCore 的识曲文件里找规则文件（`Stream.swift` 也有 `func resolve(`，不能误认）。
    resolvers = [src for src in core_recognize if _RESOLVE_DEF.search(src.code)]
    if not resolvers:
        resolvers = [src for src in core_recognize if _FALLBACK_DEF.search(src.code)]
    if not resolvers:
        resolvers = [src for src in core_recognize if src.rel == CORE_RULES_FILE]
    if not resolvers:
        violations.append(Violation(
            path=CORE_RULES_FILE, line=1, rule=GATE_ID,
            message="找不到识曲规则文件 —— JZCore 已有识曲模块，但既没有 `RecognizeRules.swift`，"
                    "也没有含 `func resolve(` / `func fallbackOriginal(` 的规则文件；结果选择/兜底/其它版本"
                    "必须集中在 JZCore 的 RecognizeRules（FR-REC-004/005 / G24 R2）；"
                    "确需特例请在该文件第 1 行标 // gate-g24-ok 并写理由"))
        return
    for src in resolvers:
        if _CORE_GUARD_IDENTITY not in src.code:
            _report_line(violations, src.tails, src.rel, 1,
                         "识曲规则文件缺少 `IdentityEngine` —— `resolve`/`fallbackOriginal` 必须经唯一身份引擎 "
                         "`IdentityEngine.verdict`（5s 时长 + 版本/歌手硬闸）选主结果，不得裸按官方序选"
                         "（FR-REC-004/005 / D-01 / NFR-ARCH-001 / G24 R2e）；"
                         "确需特例请在第 1 行标 // gate-g24-ok 并写理由")
        tolerance_ok = _CORE_GUARD_TOLERANCE in src.code
        if not tolerance_ok and _CORE_GUARD_TOLERANCE_ALIAS in src.code:
            # 策略别名合法：前提是 RecognizePolicies.swift 把 durationTolerance 唯一定义为 recognizePrimary。
            tolerance_ok = any(
                policy.in_core and policy.base == "RecognizePolicies.swift"
                and bool(_TOLERANCE_BINDING.search(policy.code))
                for policy in sources)
        if not tolerance_ok:
            _report_line(violations, src.tails, src.rel, 1,
                         "识曲规则文件缺少 5s 时长闸 —— 必须含 `DurationTolerance.recognizePrimary`，"
                         "或经 `RecognizePolicies.durationTolerance` 引用且该策略在 "
                         "`JZCore/Policies/RecognizePolicies.swift` 中绑定为 "
                         "`DurationTolerance.recognizePrimary`；不得放宽或绕过时长闸"
                         "（FR-REC-004 / D-01 / G24 R2e）；确需特例请在第 1 行标 // gate-g24-ok 并写理由")


# ---------------------------------------------------------------------------
# 扫描入口
# ---------------------------------------------------------------------------

def _classify(rel: str, raw: str, tails: list[str], code: str,
              commentless: str) -> _Source:
    posix = "/" + rel
    base = rel.rsplit("/", 1)[-1]
    in_app = rel.startswith(APP_PREFIX)
    in_packages = rel.startswith(PACKAGES_SOURCES_PREFIX)
    in_core = JZ_CORE_MARK in posix
    in_domain = JZ_DOMAIN_MARK in posix
    in_network = JZ_NETWORK_MARK in posix
    in_platform = JZ_PLATFORM_MARK in posix
    in_audio = JZ_AUDIO_MARK in posix
    in_features = JZ_FEATURES_MARK in posix
    is_core_recognize = in_core and base.startswith("Recognize")
    in_domain_recognize = in_domain and "/Recognize/" in posix
    in_features_recognize = in_features and "/Recognize/" in posix
    in_audio_recognize = in_audio and ("/Recognize/" in posix or base.startswith("Recognize"))
    in_platform_recognize = in_platform and ("/Recognize/" in posix or base.startswith("Recognize"))
    in_network_recognize = in_network and ("/Recognize/" in posix or base.startswith("Recognize"))
    is_adapter_recognize = (in_audio_recognize or in_platform_recognize
                            or in_network_recognize)
    is_recognize = (is_core_recognize or in_domain_recognize or in_features_recognize
                    or is_adapter_recognize)
    return _Source(
        rel=rel, posix=posix, base=base, raw=raw, tails=tails, code=code,
        commentless=commentless, in_app=in_app, in_packages=in_packages, in_core=in_core,
        in_domain=in_domain, in_network=in_network, in_platform=in_platform,
        in_audio=in_audio, in_features=in_features,
        is_core_recognize=is_core_recognize,
        in_domain_recognize=in_domain_recognize,
        in_features_recognize=in_features_recognize,
        in_audio_recognize=in_audio_recognize,
        in_platform_recognize=in_platform_recognize,
        in_network_recognize=in_network_recognize,
        is_recognize=is_recognize,
        is_adapter_recognize=is_adapter_recognize,
    )


def scan(root: Path, _opts) -> ScanResult:
    files = iter_swift_files(root, SCOPE_GLOBS)
    sources: list[_Source] = []
    violations: list[Violation] = []

    for path in files:
        raw = read_text(path)
        if not raw:
            continue
        rel = relative(root, path)
        tails = comment_tails(raw)
        code = strip_comments_and_strings(raw)
        commentless = strip_comments_only(raw)
        src = _classify(rel, raw, tails, code, commentless)
        sources.append(src)

        # R1：免打分 / 官方序（识曲源码）
        if src.is_recognize:
            _scan_r1(src, violations)

        # R2：主结果同源 / 不重搜 / 整列队列
        if src.in_features_recognize:
            _scan_r2_features(src, violations)
        if src.in_domain_recognize:
            _scan_r2_domain(src, violations)
        if src.in_features_recognize and not src.in_domain_recognize:
            # Features 路径不可能同时在 Domain；这里只对 Features 单独补单元素起播。
            _scan_single_element_play(src, violations)

        # R3：采集 / 指纹 / 开设置使用点唯一（全产品源码 + App）
        _scan_r3(src, violations)

        # R4 / R5：仅识曲相关文件
        if (src.is_recognize or src.in_audio_recognize or src.in_platform_recognize
                or src.in_domain_recognize or src.in_features_recognize):
            _scan_r4(src, violations)
        if (src.in_features_recognize or src.in_domain_recognize
                or src.in_audio_recognize or src.in_platform_recognize):
            _scan_r5(src, violations)

        # R6：原唱字面量只在 JZCore
        if src.in_domain_recognize or src.in_features_recognize or src.is_adapter_recognize:
            _scan_r6(src, violations)

        # R7：demo 隔离（产品包 Sources）
        if src.in_packages:
            _scan_r7(src, violations)

    # R2e：JZCore 规则文件必须同时守身份闸与 5s 时长闸
    _check_core_resolver(sources, violations)

    violations.sort(key=lambda item: (item.path, item.line))
    return ScanResult(violations, f"扫描 {len(files)} 个 Swift 文件")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
