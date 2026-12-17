#!/usr/bin/env python3
"""G25 心动第二源（FR-HB-001~008；FR-SET-008；NFR-ARCH-001/002/004/005；v3-M7 S2；计划 §8.4 / S2-9）。

抓什么：心动链上「第二套引擎/第二份信号源/第二套打分、Feature 自己读信号或算推荐、理由/降级/
设置/队列文案字面量散落、第二存储/缓存（UserDefaults/@AppStorage/旧版 heartbeat_* 文件/缓存目录）、
心动 Domain/Stream 桥直接取流落盘或升档（QualityStreamServing）、JZCore 纯逻辑里 Date()/sleep/I/O、
心动 Domain 吞错（try?/空 catch）或自己造队列（startQueue/PlayQueue/QueueStarter）、Feature 直接
发 .heartbeatAdvance 事件、Demo 夹具/调试环境变量（DemoHeartbeat/JZ_HEARTBEAT_*）渗进产品包」——
旧版心动「画像/打分/惩罚各算各、设置/理由/提示文案各写各、视图自己拉信号、播放事件另写
UserDefaults/旧文件」的病根（FR-HB-001/003/004/005/006/008；D-05；D-06；T1/T4/T7/T10/T11）。

为什么编译器管不了：`HeartbeatEngine(...)`、`UserDefaults.standard`、`SearchServing`、`DownloadServing`、
`QualityStreamServing`、`try await Task.sleep(...)`、`try?`、`"暂无新歌"`、`DemoHeartbeat`、`JZ_HEARTBEAT_*`
全是合法 Swift，编译结果与正确写法一模一样；编译器不问「引擎/存储/采集有几份、Feature 有没有自己读
信号或算推荐、文案从哪来、状态谁落盘、取流有没有升档、纯逻辑有没有偷读时钟、队列谁构造、demo 有没有
进 Release」。

结构解（M7-S2 计划 §8.1 / §8.3 / §0.2）：
  - 一套引擎：`HeartbeatEngine: HeartbeatServing, HeartbeatAdmin, HeartbeatNextProviding`
    只由 App 组合根（`App/AppContainer+Heartbeat.swift`）装配；Feature 只拿 `HeartbeatServing` /
    `HeartbeatAdmin` / `HeartbeatSnapshot` / `HeartbeatPick` / `HeartbeatCopy`；
  - 一套信号/存储：`HeartbeatSignalStore` 是 `Data/HeartbeatState.json` 唯一写者（路径唯一定义在
    `HeartbeatPolicies.stateFilePath`）；`HeartbeatSignalCollector` 只读既有端口（收藏/下载/搜索日期/
    导入只读/播放事件）；不另建 UserDefaults/缓存/旧版 heartbeat_* 文件；
  - 一套规则：画像/打分/惩罚/MMR/理由/冷启动只经 JZCore 纯逻辑（`HeartbeatProfileRules` /
    `HeartbeatRanker` / `HeartbeatMix` / `HeartbeatColdStart`），无 `Date()` 默认值/无 sleep/无 I/O；
  - 一套文案：理由/降级/设置/队列文案只在 `HeartbeatCopy`（错误词仍归 G15 `FailureCopy`），
    Features/Domain/桥只引用；
  - 一套取流：候选只经 `HeartbeatStreamResolving` → `StreamServing.resolve(..., intent: .heartbeat,
    before:)` 试流/预取（`HeartbeatStreamResolver` 是唯一桥；不 `QualityStreamServing`、不升档 D-06、
    不直接 URLSession/FileManager/MediaCache/AVAudio）；
  - 队列只追加：`JZDomain/Heartbeat/**` 只经 `PlaybackControlling.send(PlaybackEvent.heartbeatAdvance)`；
    Feature 不直接碰 `heartbeatAdvance` 事件（走 `HeartbeatServing` / `PlayerModel`）；
  - Demo 只换外部端口（`DemoHeartbeat*` / `JZ_HEARTBEAT_*` 只在 `ios-v3/App`、`ios-v3/UITests`、
    `**/Tests/**`；真实 `HeartbeatEngine` / `HeartbeatRankRules` / `PlaybackEngine` / `PlayerModel`
    不换）。

可执行口径（扫描 `ios-v3/Packages/*/Sources/**/*.swift` + `ios-v3/App/**/*.swift`；Tests/UITests 不扫；
R1/R2/R5/R6/R7 判去注释、去字符串后的代码；R3/R4b 读字符串字面量；R4a/R8 判去注释代码+字符串；
R5 的升档实参用只去注释代码解析 `resolve(...)` 实参）。下列任一命中即红：
  R1 第二引擎/第二存储：全产品源码 + App 出现
     `HeartbeatEngine(` / `HeartbeatSignalStore(` / `HeartbeatSignalCollector(` /
     `HeartbeatPlayRecorder(` / `HeartbeatStreamResolver(`（含 `.init(`）、
     `HeartbeatProfileRules.buildProfile(`、`HeartbeatRanker.` / `HeartbeatMix.` /
     `HeartbeatColdStart.` → 只许出现在 `JZCore/Heartbeat*`（含 `Policies/Heartbeat*`）、
     `JZDomain/Heartbeat/**`、`JZDomain/Stream/HeartbeatStreamResolver.swift`、`ios-v3/App/**`；
     出圈红。
  R2 Feature 不读信号/不自算：`JZFeatures/Player/**`、`JZFeatures/Settings/**` 出现
     `HeartbeatEngine` / `HeartbeatSignalStore` / `HeartbeatSignalCollector` / `HeartbeatPlayRecorder` /
     `HeartbeatStreamResolver`（整词，含 `(` 构造）、`HeartbeatProfileRules.` / `HeartbeatRanker.` /
     `HeartbeatMix.` / `HeartbeatColdStart.`、`SearchServing` / `SearchEngine` / `DiscoverRepository` /
     `DownloadServing` / `LibraryStore`，以及信号/取流/下一首端口与内部模型
     （`HeartbeatSignalReading` / `HeartbeatPlaylistReading` / `HeartbeatHotChartReading` /
     `HeartbeatSignalStoring` / `HeartbeatSettingsReading` / `HeartbeatStreamResolving` /
     `HeartbeatNextProviding` / `HeartbeatProfile` / `HeartbeatSignals` / `HeartbeatScored` /
     `HeartbeatRankContext` / `HeartbeatHotEntry` / `HeartbeatSearchHint`）→ 红；
     只许 `HeartbeatServing` / `HeartbeatAdmin` / `HeartbeatSnapshot` / `HeartbeatPick` /
     `HeartbeatCopy` / `SettingsStore` / `LibraryDataAdmin` 等。
     注意：在 Player/Settings 里构造 `HeartbeatEngine(` 等同时命中 R1 与 R2（两条都报）。
  R3 文案只在 JZCore：`JZFeatures/Player/**`、`JZFeatures/Settings/**`、`JZDomain/Heartbeat/**`、
     `JZDomain/Stream/HeartbeatStreamResolver.swift` 的字符串字面量含以下任一关键词 → 红：
     `你下载过` / `你收藏过` / `来自你导入的` / `搜过「` / `因为你常听` / `你常听的歌手` / `和《` /
     `同风格` / `为你探索` / `热歌榜第` / `大家都在听` / `暂无新歌` / `正在按你的口味` /
     `已停在最后一首` / `选不出下一首` / `已减少《` / `恢复被减少` / `向左更多没听过`；
     文案只许引用 `HeartbeatCopy.*`（错误词走 `FailureCopy.*`）；每个关键词命中报一条，多行字符串按
     关键词实际所在行报。
  R4 无第二存储/缓存：
     R4a 心动相关文件（`JZCore/Heartbeat*`、`Policies/Heartbeat*`、`JZDomain/Heartbeat/**`、
         `JZDomain/Stream/HeartbeatStreamResolver.swift`、`JZFeatures/Player/**`、
         `JZFeatures/Settings/**`）出现 `UserDefaults` / `@AppStorage` / `heartbeat_disliked` /
         `heartbeat_events` / `Caches/Heartbeat` / `hb_` 缓存前缀（去注释代码+字符串）→ 红；
     R4b 任何被扫描文件（产品包 + App）的字符串字面量出现 `Data/HeartbeatState.json`，只许出现在
         `JZCore/Policies/HeartbeatPolicies.swift` 与 `JZDomain/Heartbeat/HeartbeatSignalStore.swift`
         （唯一状态文件；App/其它文件要用 `HeartbeatPolicies.stateFilePath`）→ 其余红。
  R5 取流/落盘/升档：`JZDomain/Heartbeat/**` + `JZDomain/Stream/HeartbeatStreamResolver.swift` 出现
     `URLSession` / `FileManager` / `MediaCache` / `cache.store` / `QualityStreamServing` /
     `DownloadEngine` / `DownloadResolver` / `AVAudio` / `StreamEngine`（具体取流引擎），或
     `resolve(...)` 调用带 `quality:` 实参 / 位置实参为 `quality…` → 红（候选只经
     `HeartbeatStreamResolving` → `StreamServing.resolve`，intent `.heartbeat`，不升档 D-06；
     状态只经 `JSONFileStore`；`PlaybackTarget(` 允许）。
  R6 纯逻辑/不睡：
     R6a `JZCore/Heartbeat*.swift`（含 `Policies/Heartbeat*`）出现无参 `Date()`（含 `Date.now` /
         `Date.init()`）、`Task.sleep`、`URLSession`、`FileManager`、`JSONFileStore` → 红；
     R6b `JZDomain/Heartbeat/**` 出现 `Task.sleep`、`try?`、空 `catch {}`（含换行）→ 红
         （等待用 `ContinuousClock().sleep(until:)` / Deadline；`try await` 与有语句的 `catch` 不算）。
  R7 队列入口：
     R7a `JZDomain/Heartbeat/**` 出现 `.startQueue(` / `QueueFactory.` / `PlayQueue(` / `QueueStarter`
         → 红（只许 `PlaybackEvent.heartbeatAdvance` 经 `PlaybackControlling.send`）；
     R7b `JZFeatures/**` 出现 `heartbeatAdvance` 整词（含 `send(.heartbeatAdvance` /
         `send(PlaybackEvent.heartbeatAdvance` / 先建变量再 send）→ 红（走 `HeartbeatServing` /
         `PlayerModel`）。
  R8 Demo 隔离：`ios-v3/Packages/*/Sources/**` 出现 `DemoHeartbeat` / `JZ_HEARTBEAT_`（去注释代码+
     字符串）→ 红（App / UITests / Tests 允许；`#if DEBUG` 也不放行产品层）。

允许（不红）：
  - 注释、块注释、多行字符串里的同形文本：R1/R2/R5/R6/R7 判去注释去字符串代码；R4a/R8 判去注释但保留
    字符串；R3/R4b 只读字符串字面量本身（注释不算）；注释里写 `// gate-g25-ok 理由` 不算逃逸；
  - R1/R2 的合法位置：`JZCore/Heartbeat*`（`Heartbeat.swift`、`HeartbeatProfileRules.swift`、
    `HeartbeatRankRules.swift`、`Policies/HeartbeatPolicies.swift`、`Policies/HeartbeatCopy.swift`）内
    `HeartbeatProfileRules.*`/`HeartbeatRanker.*`/`HeartbeatMix.*`/`HeartbeatColdStart.*`；
    `JZDomain/Heartbeat/**` 内 `HeartbeatEngine(...)`/`HeartbeatSignalStore(...)`/
    `HeartbeatSignalCollector(...)`/`HeartbeatPlayRecorder(...)`、`PlaybackControlling`、
    `JSONFileStore`、`SearchServing`、`DownloadServing`、`LibraryStore`、`MigrationPaths`；
    `JZDomain/Stream/HeartbeatStreamResolver.swift` 的 `PlaybackTarget(display:)`、
    `StreamServing.resolve(..., intent: .heartbeat, before:)`；
    `HeartbeatPorts.swift` 的 `extension DiscoverRepository: HeartbeatHotChartReading` 与各端口协议；
    `ios-v3/App/**`（组合根）构造 `HeartbeatEngine(` / `HeartbeatSignalStore(` /
    `HeartbeatSignalCollector(` / `HeartbeatPlayRecorder(` / `HeartbeatStreamResolver(`、
    `HeartbeatRanker.` / `HeartbeatMix.` / `HeartbeatColdStart.`、`DemoHeartbeat` / `JZ_HEARTBEAT_*`、
    `SearchEngine(` 等；
  - R2：`JZFeatures/Player/**` / `JZFeatures/Settings/**` 的 `HeartbeatServing` / `HeartbeatAdmin` /
    `HeartbeatSnapshot` / `HeartbeatPick` / `HeartbeatCopy` / `SettingsStore` / `LibraryDataAdmin` /
    `PlaybackControlling` / `QueueStarting` / `LyricsServing` 等正常出现；
    `JZFeatures/FeatureFactory.swift`、`JZFeatures/Search/**`、`JZFeatures/Discover/**` 不在 R2 范围
    （`SearchModel` 合法用 `SearchServing`）；
  - R3：`HeartbeatCopy.swift` 的全部文案字面量（JZCore 唯一源）、`FailureCopy`；`Player`/`Settings`
    的其它 UI 文案（如「心动模式」「不感兴趣」「熟悉度」「来自心动」「高品 320k」等）不在关键词表内，
    不红；`HeartbeatCopy.*` 引用不红；
  - R4：`HeartbeatPolicies.stateFilePath = "Data/HeartbeatState.json"`（策略表）与
    `HeartbeatSignalStore` 内的该字符串；`HeartbeatSignalStore`/`HeartbeatSignalCollector` 的
    `JSONFileStore`、`Data/ImportedPlaylists.json`、`Data/HeartbeatState.json`（属主文件）；
    `ios-v3/App` 不在 R4a 范围；
  - R5：心动 Domain 的 `JSONFileStore`、`HeartbeatPolicies.stateFilePath`、`DownloadServing`（信号采集
    只读）、`SearchServing`、`PlaybackControlling`、`HeartbeatStreamResolving`；桥的 `PlaybackTarget(`、
    `StreamServing`、`StreamResolution`、`Deadline`；`JZDomain/Download/**` 的 `DownloadEngine` /
    `resolve(..., quality:)` 与 `JZDomain/Stream/StreamEngine.swift` 不在 R5 范围（取流引擎自身是
    `QualityStreamServing` 实现，不归心动桥/Domain）；
  - R6：`JZCore/Heartbeat*` 的 `Date` 类型、`Date(timeIntervalSince1970:)`、`now: Date` 入参不红
    （只禁无参 `Date()`/`Date.now`/`Date.init()`）；`JZCore/Heartbeat*` 之外的 JZCore 文件
    （如 `Playback*.swift`）不归 R6a；`JZDomain/Heartbeat/**` 的 `try await`、有语句的 `catch`、
    `ContinuousClock().sleep(until:)`、`Task { ... }` 不红（只禁 `Task.sleep`）；
  - R7：`JZDomain/Heartbeat/**` 的 `PlaybackEvent.heartbeatAdvance` + `PlaybackControlling.send`、
    `PlaybackEvent`、`PlaybackState` 合法；`JZFeatures/Player/**` 的 `send(.command(.next))` /
    `send(.userTappedRow(...))` 合法（只禁 `heartbeatAdvance`）；
  - R8：`ios-v3/App`（`AppContainer+Heartbeat.swift`、`DemoHeartbeat.swift`、`JZMusicApp.swift`）、
    `ios-v3/UITests/**`、`**/Tests/**` 不扫；产品包注释里提到 `JZ_HEARTBEAT_FAST` 不红（R8 只判
    去注释代码+字符串，如 `HeartbeatPolicies.demo` 的文档注释）。

逃逸：违规同一行写 `// gate-g25-ok`，标记后**必须写理由**（如 `// gate-g25-ok 验收探针，M7 收口删除`）；
必须与违规同一行（写上一行不算），只写标记不写理由不算，写在字符串/多行字符串/块注释里的同形文本不算
注释逃逸，其它闸的逃逸标记（`gate-g24-ok` / `gate-g16-ok` / `gate-g22-ok` 等）不放行 G25。多行字符串
与 `Data/HeartbeatState.json` 按实际所在行报，逃逸标记写在该行；R3 同一行多个关键词需该行有逃逸标记
（整行豁免）。

不查什么（已知限制）：
  - 文本级，不是语义：`typealias HE = HeartbeatEngine; HE(...)`、`let make = HeartbeatEngine.init;
    make(...)`、`typealias HR = HeartbeatRanker; HR.score(...)`、`let f = HeartbeatProfileRules.buildProfile;
    f(...)`、动态拼接、把策略/端口改名换壳等别名/绕过抓不到；
  - R1 只认构造/调用形态（含 `.init(`）与 `HeartbeatRanker.` / `HeartbeatMix.` / `HeartbeatColdStart.`：
    非白名单位置仅做类型标注/持有（如 `let e: HeartbeatEngine`）不在 R1 射程（Player/Settings 由 R2
    整词覆盖；其它层靠 G19 依赖方向/评审/单测）；
  - R2 是「禁表」而非真正白名单：新造一个不在表内的信号/自算助手（如 `HeartbeatSignalReader`）或把
    信号端口改名，抓不到；结构解仍是 Feature 只注入 `HeartbeatServing` / `HeartbeatAdmin`；
    `HeartbeatPolicies` / `HeartbeatTiming` 未禁（UI 可读策略常量，不是信号/自算）；
  - R3 只认 18 个关键词的原文：改写措辞（「你曾下载过」/ 把「热歌榜第 N 名」换成「榜单第 N 名」）抓不到；
    拆成 `"热歌榜第" + ...` 时关键词仍在字符串里，仍会红；`"心动模式"` / `"不感兴趣"` /
    `"正在选下一首"` 等不在关键词表内（按计划 §8.4 口径）；raw string（`#"..."#`）不做完整 Swift
    词法，遇到时按普通字符串粗判；
  - R4a 的 `hb_` 只认小写前缀（`HB_` / `hb-` 抓不到）；`UserDefaults` 在字符串里也红（判 commentless，
    属有意从严）；R4b 只认整串 `Data/HeartbeatState.json`（拆成 `"Data/" + "HeartbeatState.json"`、
    只写 `HeartbeatState.json` 抓不到；`HeartbeatStateStore.swift` 改名需同步改闸）；
  - R5 只扫 `JZDomain/Heartbeat/**` 与桥：`JZDomain/Stream/StreamEngine.swift` / `JZDomain/Download/**`
    的 `MediaCache` / `quality:` 是合法实现，不红；若桥或 Domain 直接注入具体 `StreamEngine` 会被抓；
    直接 `URLSession` 之外的网络封装（自造 `HTTPClient`）抓不到，靠评审/G19；
  - R6a 只抓 `Date()` / `Date.now` / `Date.init()`：`Calendar.current` / `TimeZone.current` /
    `ProcessInfo.processInfo` 等非确定性来源抓不到；`Date.now` 之类若在 JZCore 非 Heartbeat 文件不归
    R6a；R6b 只扫 `JZDomain/Heartbeat/**`：桥的 `try?`/空 `catch` 不在 R6b（G03 已扫 JZDomain 全量），
    桥的 `Task.sleep` 也不归 R6b（桥应只做取流转发）；
  - R7b 按整词 `heartbeatAdvance` 判：把事件先赋给不含该名的变量再 `send`（`let ev = ...; send(ev)`）
    中 `let ev = PlaybackEvent.heartbeatAdvance(...)` 仍含整词会红；若经 `HeartbeatServing` 正常
    `playNowUpcoming` 不红；`PlaybackEvent` 其它事件（`.command` / `.userTappedRow`）不红；
  - R8 按词根判 `DemoHeartbeat` / `JZ_HEARTBEAT_`：改名的 demo 开关（`isDemoMode`、`JZ_HB_FAST`）抓不到；
    不区分 `#if DEBUG` / Release（产品包内即使 `#if DEBUG` 也判红，需证明不含 demo 或同行逃逸）；
  - raw string（`#"..."#`）与正则字面量不做完整 Swift 词法（同 `gate_util` 口径）；闸只认文本，不区分
    `#if DEBUG` / Release 分支（与 G22/G23/G24 同口径）。

用法：python tools/gates/g25_heartbeat_second_source.py --root <repo>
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

GATE_ID = "G25"
TITLE = "心动第二源"
# 逃逸标记必须与违规同一行，且标记后要写理由（空理由不算逃逸）。
ESCAPE = re.compile(r"//\s*gate-g25-ok(?![A-Za-z0-9_-])(.*)$")

SCOPE_GLOBS = ("ios-v3/Packages/*/Sources", "ios-v3/App")

PACKAGES_SOURCES_PREFIX = "ios-v3/Packages/"
APP_PREFIX = "ios-v3/App/"
JZ_CORE_MARK = "/Sources/JZCore/"
JZ_DOMAIN_MARK = "/Sources/JZDomain/"
JZ_FEATURES_MARK = "/Sources/JZFeatures/"

# ── R1：第二引擎 / 第二存储 / 第二信号源 ─────────────────────────────────────
# 构造形态（含 `.init(`）：只许 JZCore/Heartbeat*、JZDomain/Heartbeat/**、桥、App 组合根。
_R1_ENGINE_CTOR = re.compile(
    r"\b(?:HeartbeatEngine|HeartbeatSignalStore|HeartbeatSignalCollector"
    r"|HeartbeatPlayRecorder|HeartbeatStreamResolver)\s*(?:\.\s*init\s*)?\(")
# 规则/画像/冷启动入口：同样只许上面四个合法位置（防第二处自算）。
_R1_RULES_USE = re.compile(
    r"\bHeartbeatProfileRules\s*\.\s*buildProfile\s*\("
    r"|\b(?:HeartbeatRanker|HeartbeatMix|HeartbeatColdStart)\s*\.")

# ── R2：Feature 不读信号 / 不自算 ───────────────────────────────────────────
_R2_CONCRETE = re.compile(
    r"\b(?:HeartbeatEngine|HeartbeatSignalStore|HeartbeatSignalCollector"
    r"|HeartbeatPlayRecorder|HeartbeatStreamResolver)\b")
_R2_RULES_USE = re.compile(
    r"\bHeartbeatProfileRules\s*\."
    r"|\b(?:HeartbeatRanker|HeartbeatMix|HeartbeatColdStart)\s*\.")
_R2_SIGNAL_SOURCES = re.compile(
    r"\b(?:SearchServing|SearchEngine|DiscoverRepository|DownloadServing|LibraryStore)\b")
_R2_INTERNAL_PORTS = re.compile(
    r"\b(?:HeartbeatSignalReading|HeartbeatPlaylistReading|HeartbeatHotChartReading"
    r"|HeartbeatSignalStoring|HeartbeatSettingsReading|HeartbeatStreamResolving"
    r"|HeartbeatNextProviding)\b")
_R2_INTERNAL_MODELS = re.compile(
    r"\b(?:HeartbeatProfile|HeartbeatSignals|HeartbeatScored|HeartbeatRankContext"
    r"|HeartbeatHotEntry|HeartbeatSearchHint)\b")

# ── R3：理由/降级/设置/队列文案字面量只在 JZCore ────────────────────────────
_R3_COPY_KEYWORDS = (
    "你下载过", "你收藏过", "来自你导入的", "搜过「", "因为你常听", "你常听的歌手",
    "和《", "同风格", "为你探索", "热歌榜第", "大家都在听", "暂无新歌",
    "正在按你的口味", "已停在最后一首", "选不出下一首", "已减少《", "恢复被减少",
    "向左更多没听过",
)

# ── R4：无第二存储 / 缓存 ────────────────────────────────────────────────────
_R4A_STORAGE = re.compile(
    r"\bUserDefaults\b|@AppStorage|(?<![A-Za-z0-9_])hb_"
    r"|heartbeat_disliked|heartbeat_events|Caches/Heartbeat")
_HB_STATE_PATH = "Data/HeartbeatState.json"

# ── R5：取流 / 落盘 / 升档 ───────────────────────────────────────────────────
_R5_FORBIDDEN = re.compile(
    r"\bURLSession|\bFileManager\b|\bMediaCache|\bQualityStreamServing\b"
    r"|\bDownloadEngine\b|\bDownloadResolver\b|\bAVAudio|\bStreamEngine\b"
    r"|\bcache\s*\.\s*store\b")
_R5_RESOLVE_CALL = re.compile(r"\bresolve\s*\(")
# 位置实参：`quality` / `qualityTier`；声明里可能写成 `_ quality: QualityTier`，同样认。
_QUALITY_ARG = re.compile(r"^(?:_\s+)?quality\b")

# ── R6：纯逻辑 / 不睡 ────────────────────────────────────────────────────────
_R6_CORE = re.compile(
    r"\bDate\s*\(\s*\)|\bDate\s*\.\s*now\b|\bDate\s*\.\s*init\s*\(\s*\)"
    r"|\bTask\s*\.\s*sleep\b|\bURLSession\b|\bFileManager\b|\bJSONFileStore\b")
_R6_DOMAIN = re.compile(r"\bTask\s*\.\s*sleep\b|\btry\s*\?|\bcatch\s*\{\s*\}")

# ── R7：队列入口 ─────────────────────────────────────────────────────────────
_R7_DOMAIN_QUEUE = re.compile(
    r"\.\s*startQueue\s*\(|\bQueueFactory\s*\.|\bPlayQueue\s*\(|\bQueueStarter\b")
_R7_FEATURES_ADVANCE = re.compile(r"\bheartbeatAdvance\b")

# ── R8：Demo 隔离 ────────────────────────────────────────────────────────────
_R8_DEMO = re.compile(r"DemoHeartbeat|JZ_HEARTBEAT_")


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
    in_features: bool
    is_core_heartbeat: bool
    in_domain_heartbeat: bool
    is_stream_bridge: bool
    in_features_player: bool
    in_features_settings: bool
    is_state_policy: bool
    is_state_store: bool

    @property
    def is_hb_feature_ui(self) -> bool:
        return self.in_features_player or self.in_features_settings

    @property
    def is_hb_related(self) -> bool:
        """R4a 射程：HB 相关文件（核心/规则/域/桥 + Player/Settings 全目录）。"""
        return (self.is_core_heartbeat or self.in_domain_heartbeat
                or self.is_stream_bridge or self.in_features_player
                or self.in_features_settings)


# ---------------------------------------------------------------------------
# 公共：逃逸、参数解析
# ---------------------------------------------------------------------------

def _escaped(tails: list[str], line: int) -> bool:
    """同行 `// gate-g25-ok` 且后面有理由才算逃逸；裸标记、上一行、字符串里的同形文本都不算。"""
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
    if (src.is_core_heartbeat or src.in_domain_heartbeat
            or src.is_stream_bridge or src.in_app):
        return
    for pattern, label in ((_R1_ENGINE_CTOR, "构造/持有引擎或存储"),
                           (_R1_RULES_USE, "调用规则/画像/冷启动")):
        for match in pattern.finditer(src.code):
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    f"心动非合法位置出现 `{match.group(0).strip()}`（{label}）—— 一套引擎/存储/信号源："
                    "`HeartbeatEngine(`/`HeartbeatSignalStore(`/`HeartbeatSignalCollector(`/"
                    "`HeartbeatPlayRecorder(`/`HeartbeatStreamResolver(`、`HeartbeatProfileRules.buildProfile(`、"
                    "`HeartbeatRanker.`/`HeartbeatMix.`/`HeartbeatColdStart.` 只许在 `JZCore/Heartbeat*`、"
                    "`JZDomain/Heartbeat/**`、`JZDomain/Stream/HeartbeatStreamResolver.swift` 与 `ios-v3/App/**`"
                    "（组合根）；不得另造第二引擎/第二存储/第二信号源（FR-HB-001/002/006 / NFR-ARCH-001 / "
                    "G25 R1）；确需特例请在同一行标 // gate-g25-ok 并写理由")


def _scan_r2(src: _Source, violations: list[Violation]) -> None:
    checks = (
        (_R2_CONCRETE, "具体引擎/存储/采集/播放记录器/取流桥类型"),
        (_R2_RULES_USE, "画像/打分/惩罚/理由/冷启动规则"),
        (_R2_SIGNAL_SOURCES, "信号源/搜索/发现/下载/资料库实现或端口"),
        (_R2_INTERNAL_PORTS, "心动内部信号/取流/下一首端口"),
        (_R2_INTERNAL_MODELS, "心动内部画像/信号/打分模型"),
    )
    for pattern, label in checks:
        for match in pattern.finditer(src.code):
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    f"JZFeatures Player/Settings 出现 `{match.group(0).strip()}`（{label}）—— Feature 只经 "
                    "`HeartbeatServing`/`HeartbeatAdmin`/`HeartbeatSnapshot`/`HeartbeatPick`/`HeartbeatCopy` "
                    "与 `SettingsStore`/`LibraryDataAdmin` 交互；不得读信号源（搜索/发现/下载/资料库/信号端口）、"
                    "构造引擎/存储/采集/记录器/取流桥，或自算画像/打分/理由/冷启动（FR-HB-001/003/004/008 / "
                    "NFR-ARCH-005 / G25 R2）；确需特例请在同一行标 // gate-g25-ok 并写理由")


def _scan_r3(src: _Source, violations: list[Violation]) -> None:
    for start_line, content in string_literals(src.raw):
        for keyword in _R3_COPY_KEYWORDS:
            position = content.find(keyword)
            if position < 0:
                continue
            line = start_line + content[:position].count("\n")
            _report_line(violations, src.tails, src.rel, line,
                         f"心动文案字面量「{keyword}」出现在 Player/Settings/Domain/桥 —— 推荐理由/降级/"
                         "设置/队列文案只许来自 JZCore 的 `HeartbeatCopy`（错误词走 `FailureCopy`）；界面与"
                         "引擎只引用 `HeartbeatCopy.*`，不得写第二份字面量（FR-HB-003/005/006 / FR-SET-008 / "
                         "G25 R3）；确需特例请在同一行标 // gate-g25-ok 并写理由")


def _scan_r4a(src: _Source, violations: list[Violation]) -> None:
    for match in _R4A_STORAGE.finditer(src.commentless):
        _report(violations, src.tails, src.rel, src.commentless, match.start(),
                f"心动相关文件出现第二存储/缓存写法 `{match.group(0)}` —— 播放事件/不感兴趣唯一落盘是 "
                "`HeartbeatSignalStore`（`Data/HeartbeatState.json`，经 `JSONFileStore`）；旧版 "
                "`heartbeat_disliked`/`heartbeat_events`/`Caches/Heartbeat`/`hb_*` 缓存与 "
                "`UserDefaults`/`@AppStorage` 一律不得复用或另建（FR-HB-002/005 / T7 / NFR-ARCH-001 / "
                "G25 R4）；确需特例请在同一行标 // gate-g25-ok 并写理由")


def _scan_r4b(src: _Source, violations: list[Violation]) -> None:
    if src.is_state_policy or src.is_state_store:
        return
    for start_line, content in string_literals(src.raw):
        if _HB_STATE_PATH not in content:
            continue
        line = _literal_line(start_line, content, _HB_STATE_PATH)
        _report_line(violations, src.tails, src.rel, line,
                     f"出现字符串 `{_HB_STATE_PATH}` —— 心动状态文件唯一属主是 `HeartbeatSignalStore`，"
                     "路径只在 `HeartbeatPolicies.stateFilePath` 定义；其它文件（含 App 组合根）一律引用 "
                     "`HeartbeatPolicies.stateFilePath` 或由 store 默认，不得复制路径字面量（T7 / FR-HB-005 / "
                     "NFR-ARCH-001 / G25 R4）；确需特例请在同一行标 // gate-g25-ok 并写理由")


def _scan_r5(src: _Source, violations: list[Violation]) -> None:
    for match in _R5_FORBIDDEN.finditer(src.code):
        _report(violations, src.tails, src.rel, src.code, match.start(),
                f"心动 Domain/Stream 桥出现取流/落盘/升档写法 `{match.group(0).strip()}` —— 候选只经 "
                "`HeartbeatStreamResolving` → 注入的 `StreamServing.resolve(..., intent: .heartbeat, before:)` "
                "（`HeartbeatStreamResolver` 唯一桥；不升档 D-06）；状态只经 `JSONFileStore`/`HeartbeatSignalStore`；"
                "不得直接 URLSession/FileManager/MediaCache/cache.store/QualityStreamServing/DownloadEngine/"
                "DownloadResolver/AVAudio/StreamEngine（FR-HB-006 / D-06 / NFR-ARCH-004 / G25 R5）；"
                "确需特例请在同一行标 // gate-g25-ok 并写理由")
    for match_start, _open_index, _close_index, args in _calls(
            _R5_RESOLVE_CALL, src.code, src.commentless):
        escalates = False
        for label, expr, _offset in args:
            if label == "quality":
                escalates = True
                break
            if label is None and _QUALITY_ARG.match(expr.strip()):
                escalates = True
                break
        if not escalates:
            continue
        _report(violations, src.tails, src.rel, src.code, match_start,
                "心动 Domain/Stream 桥出现带 `quality` 的 `resolve(...)` —— 取流只调 `StreamServing.resolve`"
                "（intent `.heartbeat`，不传 quality、不升档 D-06）；`QualityStreamServing.resolve(..., quality:)` "
                "只归播放/下载的显式音质路径（FR-HB-006 / D-06 / G25 R5）；"
                "确需特例请在同一行标 // gate-g25-ok 并写理由")


def _scan_r6_core(src: _Source, violations: list[Violation]) -> None:
    for match in _R6_CORE.finditer(src.code):
        _report(violations, src.tails, src.rel, src.code, match.start(),
                f"JZCore 心动纯逻辑出现 `{match.group(0).strip()}` —— 画像/打分/惩罚/理由/策略必须纯函数："
                "不构造 `Date()`/`Date.now`/`Date.init()`（`now` 由调用方传入）、不 `Task.sleep`、不做 I/O"
                "（URLSession/FileManager/JSONFileStore）；时间只来自入参 `HeartbeatSignals.now`/`now`"
                "（FR-HB-002 / NFR-ARCH-005 / G25 R6）；确需特例请在同一行标 // gate-g25-ok 并写理由")


def _scan_r6_domain(src: _Source, violations: list[Violation]) -> None:
    for match in _R6_DOMAIN.finditer(src.code):
        _report(violations, src.tails, src.rel, src.code, match.start(),
                f"心动 Domain 出现 `{match.group(0).strip()}` —— 等待用 `ContinuousClock().sleep(until:)`/"
                "Deadline 事件驱动（不 `Task.sleep` 轮询）；失败必须映射成诊断/提示，不得 `try?` 或空 `catch {}` "
                "吞错（FR-HB-006 / NFR-REL-001 / G03 / G25 R6）；确需特例请在同一行标 // gate-g25-ok 并写理由")


def _scan_r7_domain(src: _Source, violations: list[Violation]) -> None:
    for match in _R7_DOMAIN_QUEUE.finditer(src.code):
        _report(violations, src.tails, src.rel, src.code, match.start(),
                f"心动 Domain 出现 `{match.group(0).strip()}` —— 心动队列只追加：只许经 "
                "`PlaybackControlling.send(PlaybackEvent.heartbeatAdvance)`（reducer 负责 append 去重+跳新尾）；"
                "不得 `.startQueue(`/`QueueFactory.`/`PlayQueue(`/`QueueStarter` 自造队列或绕过唯一队列入口"
                "（FR-HB-007 / FR-PLAY-003 / G16 / G25 R7）；确需特例请在同一行标 // gate-g25-ok 并写理由")


def _scan_r7_features(src: _Source, violations: list[Violation]) -> None:
    for match in _R7_FEATURES_ADVANCE.finditer(src.code):
        _report(violations, src.tails, src.rel, src.code, match.start(),
                "JZFeatures 出现 `heartbeatAdvance` —— Feature 不直接发 `.heartbeatAdvance` 事件：点播 upcoming/"
                "不感兴趣走 `HeartbeatServing`（`playNowUpcoming`/`dislikeCurrent`），由引擎经 "
                "`PlaybackControlling.send` 发事件（FR-HB-005/007 / T11 / G25 R7）；"
                "确需特例请在同一行标 // gate-g25-ok 并写理由")


def _scan_r8(src: _Source, violations: list[Violation]) -> None:
    for match in _R8_DEMO.finditer(src.commentless):
        _report(violations, src.tails, src.rel, src.commentless, match.start(),
                f"产品包内出现 demo/调试词根 `{match.group(0)}` —— 心动测试夹具与调试环境变量"
                "（`DemoHeartbeat*` / `JZ_HEARTBEAT_*`）只许放 `ios-v3/App`、`ios-v3/UITests`、"
                "`**/Tests/**`；即使 `#if DEBUG` 也不许渗进产品层（计划 §8.4 / G25 R8）；"
                "确需特例请在同一行标 // gate-g25-ok 并写理由")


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
    in_features = JZ_FEATURES_MARK in posix
    is_core_heartbeat = in_core and base.startswith("Heartbeat")
    in_domain_heartbeat = in_domain and "/Heartbeat/" in posix
    is_stream_bridge = in_domain and posix.endswith("/Stream/HeartbeatStreamResolver.swift")
    in_features_player = in_features and "/Player/" in posix
    in_features_settings = in_features and "/Settings/" in posix
    is_state_policy = (in_core and "/Policies/" in posix
                       and base == "HeartbeatPolicies.swift")
    is_state_store = in_domain_heartbeat and base == "HeartbeatSignalStore.swift"
    return _Source(
        rel=rel, posix=posix, base=base, raw=raw, tails=tails, code=code,
        commentless=commentless, in_app=in_app, in_packages=in_packages,
        in_core=in_core, in_domain=in_domain, in_features=in_features,
        is_core_heartbeat=is_core_heartbeat,
        in_domain_heartbeat=in_domain_heartbeat,
        is_stream_bridge=is_stream_bridge,
        in_features_player=in_features_player,
        in_features_settings=in_features_settings,
        is_state_policy=is_state_policy,
        is_state_store=is_state_store,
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

        # R1：第二引擎/第二存储（全产品源码 + App；白名单外红）
        _scan_r1(src, violations)

        # R2：Feature 不读信号/不自算（仅 Player / Settings）
        if src.is_hb_feature_ui:
            _scan_r2(src, violations)

        # R3：文案字面量只在 JZCore（Player/Settings + 心动 Domain + 桥）
        if src.is_hb_feature_ui or src.in_domain_heartbeat or src.is_stream_bridge:
            _scan_r3(src, violations)

        # R4a：第二存储/缓存（HB 相关文件）
        if src.is_hb_related:
            _scan_r4a(src, violations)

        # R5：取流/落盘/升档（心动 Domain + 桥）
        if src.in_domain_heartbeat or src.is_stream_bridge:
            _scan_r5(src, violations)

        # R6a：JZCore 心动纯逻辑；R6b：心动 Domain 不睡不吞错
        if src.is_core_heartbeat:
            _scan_r6_core(src, violations)
        if src.in_domain_heartbeat:
            _scan_r6_domain(src, violations)

        # R7a：心动 Domain 队列入口；R7b：Features 不直接发 heartbeatAdvance
        if src.in_domain_heartbeat:
            _scan_r7_domain(src, violations)
        if src.in_features:
            _scan_r7_features(src, violations)

        # R8：Demo 隔离（产品包 Sources；App/UITests/Tests 不扫）
        if src.in_packages:
            _scan_r8(src, violations)

    # R4b：状态文件路径字面量只许策略表 + SignalStore（全被扫描范围）
    for src in sources:
        _scan_r4b(src, violations)

    violations.sort(key=lambda item: (item.path, item.line))
    return ScanResult(violations, f"扫描 {len(files)} 个 Swift 文件")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
