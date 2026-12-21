#!/usr/bin/env python3
"""G26 助眠第二源/占位/源隔离/资产落点/Demo（FR-SLEEP-001~008；NFR-ARCH-001/002/004/005；v3-M7 S3；计划 §9.4 / S3-10）。

抓什么：助眠链上「第二份目录/第二套声音数据、第二个源地址/URL 拼接、混音/调度落点出圈、
侧栏占位或第二入口、旧自定义组合 key / 第二份预设路径、资产直连 FileManager/URLSession/音乐下载
与第二份资产存储、运行时不打包音频资源、关键文案字面量散落、DemoSleep/JZ_SLEEP_ 渗进产品包」——
旧版助眠/资源相关的历史病根：
  - 84 条目录/6 套内置组合散落成第二份静态表（Features/Domain 各列一份 soundID 数组）；
  - 音源地址（`moodist.mvze.net`）与 `/sounds/` 拼接出圈（换源 U13 要能只改 adapter）；
  - 混音（AVAudioEngine/AVAudioPlayerNode/AVAudioFile）或调度（Timer/Task.sleep/ContinuousClock）
    写进 Domain/Features；Domain/Features 直接碰 FileManager/URLSession/UserDefaults/@AppStorage；
  - 侧栏占位「更多入口陆续搬进来」或第二个 `sidebar.*.entry`；
  - 旧自定义组合 key `sleep.customPresets.v1` 复活、预设路径 `Data/SleepPresets.json` 复制到
    Store/App/迁移之外的第二处；
  - 资产绕过 `SleepAssetStore`/`SleepAssetFileLive` 直连 FileManager/URLSession/DownloadEngine/
    MediaCacheLive/DownloadFileWriter/DownloadRecordStore，或把助眠文件写进音乐下载目录；
  - 把环境音 `.mp3/.wav/...` 打进 App/Packages 的 Resources（D-20「自带离线音频包」被否）；
  - 关键文案（正在播放/已暂停/已停止/搭配组合/定时关闭/下载与存储/已下载/助眠模式/...）在
    Features/Shell 侧栏/Domain/Sleep/Domain/Audio 写第二份字面量；
  - `DemoSleep` / `JZ_SLEEP_*` 夹具与调试环境变量渗进产品包（`#if DEBUG` 也不放行）。

为什么编译器管不了：`SleepSound(...)`、`SleepCatalog.lookup`、`SleepPreset(...)`、
`URL(string: "https://moodist.mvze.net/...")`、`AVAudioEngine()`、`Timer`、`FileManager.default`、
`UserDefaults.standard`、`DownloadEngine(...)`、`try?`、`"正在播放"`、`"moodist.mvze.net"`、`DemoSleep`、
`JZ_SLEEP_OFFLINE` 全是合法 Swift，编译结果与正确写法一模一样；编译器不问「目录/组合有几份、源地址
从哪来、混音/调度写在哪一层、侧栏有没有占位、预设路径谁定义、资产落点/存储是否唯一、资源包里有没有
音频、文案从哪来、demo 有没有进 Release」。

结构解（M7-S3 计划 §9.1–§9.4 / §0.3 D1–D12）：
  - 一套目录/组合：84 条 + 8 分类 + 6 内置只在 `JZDomain/Sleep/SleepCatalog*.swift`；`SleepCatalog`
    只在 `JZDomain/Sleep/**` + `ios-v3/App/**`（Feature 只读 `SleepSnapshot`，不读静态目录；App 的
    `DemoSleep` 按 §9.3 使用真实目录）；`SleepPreset(` 构造只在 JZCore 规则 / JZDomain / App（Feature 不造）；
  - 一套源地址：`moodist.mvze.net` 只在 `JZNetwork/Sleep/SleepSourceAdapter.swift`；`/sounds/` 相对
    path 只在 `SleepCatalog*.swift` 与 adapter；`URL(string:` 在 Domain/Sleep 与 Features/Sleep 一律禁；
    `SleepSourceAdapter(` 只在 App 或 adapter 自身；
  - 一套混音/调度落点：`AVAudioEngine(`/`AVAudioPlayerNode(`/`AVAudioFile(` 只在 `JZAudio/**`；
    Domain/Sleep 与 Features/Sleep 不碰 Task.sleep/asyncAfter/Timer/ContinuousClock/AVFoundation/
    AVAudio/FileManager/URLSession/UserDefaults/@AppStorage；真实调度只在 `JZPlatform/Sleep/**` 或
    `JZAudio/SleepScheduler*`（core/audio/network/platform 的 sleep 文件里出现调度 token 即红）；
  - 侧栏只有「助眠模式」一个入口：`JZFeatures/**` 字符串无占位词；全 `JZFeatures` 只许
    `sidebar.sleep.entry` 一个 `sidebar.*.entry`；`SidebarOverlay.swift` 必须存在且含
    `sidebar.panel`/`sidebar.scrim`/`sidebar.sleep.entry`；
  - 一套组合/路径：产品源码禁旧 key `sleep.customPresets.v1`；`Data/SleepPresets.json` 字符串只在
    `JZCore/Policies/SleepPolicies.swift`（Store 用 `SleepPolicies.presetsPath`）；`SleepPresetStore(`
    只在 App/Store；`JZDomain/Sleep/**` 禁 `UserDefaults`；
  - 一套资产：Domain/Sleep 与 Features/Sleep 禁 FileManager/URLSession/DownloadEngine(/MediaCacheLive(/
    DownloadFileWriter(/DownloadRecordStore(；`SleepAssetStore(` 只在 App/Store；`SleepAssetFileLive(`
    只在 App/JZAudio；Sleep 文件字符串禁 `Documents/Download/Music`、`Data/Downloads.json`；
  - 运行时不打包音频：`ios-v3/App/Resources` 与 `ios-v3/Packages/**/Resources` 下不得出现
    `.mp3/.wav/.m4a/.aac/.flac/.ogg/.ape`；
  - 一套文案：`JZFeatures/Sleep/**`、`JZFeatures/Shell/SidebarOverlay.swift`、`JZDomain/Sleep/**`、
    `JZDomain/Audio/**` 的字符串禁 15 个关键文案（只引 `SleepCopy.*` / `FailureCopy.*`）；
  - Demo 隔离：`ios-v3/Packages/*/Sources/**` 禁 `DemoSleep` / `JZ_SLEEP_`（只在 App/UITests/Tests）。

可执行口径（扫描 `ios-v3/Packages/*/Sources/**/*.swift` + `ios-v3/App/**/*.swift`；Tests/UITests 不扫；
R7 另扫 Resources 目录下的音频文件）。下列任一命中即红：
  R1 目录唯一：`SleepSound(`（含 `.init(`）只许 `JZDomain/Sleep/SleepCatalog*.swift`；`SleepCatalog`
     只许 `JZDomain/Sleep/**` + `ios-v3/App/**`（§9.3 Demo 使用真实目录；Features 与其它 Domain/适配器
     读静态目录仍红）；`SleepPreset(`（含 `.init(`）构造只许 JZCore / JZDomain / App（Features 不得造）。
  R2 源地址唯一：`moodist.mvze.net` 只在 `JZNetwork/Sleep/SleepSourceAdapter.swift`；`/sounds/` 只在
     `SleepCatalog*.swift` 与 `SleepSourceAdapter.swift`；`URL(string:` 在 `JZDomain/Sleep/**`、
     `JZFeatures/Sleep/**` 禁；`SleepSourceAdapter(` 只在 App 或 `SleepSourceAdapter.swift`。
  R3 混音/调度落点：`AVAudioEngine(|AVAudioPlayerNode(|AVAudioFile(` 只许 `JZAudio/**`；
     `JZDomain/Sleep/**`、`JZFeatures/Sleep/**` 禁 `Task.sleep|asyncAfter|Timer|ContinuousClock|
     AVFoundation|AVAudio|FileManager|URLSession|UserDefaults|@AppStorage`；Sleep 调度 token
     (`Task.sleep|asyncAfter|Timer|ContinuousClock`) 在 JZCore/Sleep*、JZAudio/Sleep*、
     JZNetwork/Sleep*、JZPlatform/Sleep* 只许出现在 `JZPlatform/Sleep/**` 或
     `JZAudio/SleepScheduler*`（App 组合根/Demo 假件不归此条）。
  R4 侧栏占位/入口：`JZFeatures/**` 字符串禁 `更多入口陆续搬进来|更多入口|敬请期待|即将上线|
     陆续搬进来`；`JZFeatures/**` 字符串里的 `sidebar.*.entry` 只许 `sidebar.sleep.entry`；
     `SidebarOverlay.swift` 必须存在（有 Sleep UI 时）且含 `sidebar.panel`/`sidebar.scrim`/
     `sidebar.sleep.entry`。
  R5 组合/路径唯一：产品源码（去注释后代码+字符串）禁 `sleep.customPresets.v1`；
     `Data/SleepPresets.json` 字符串只在 `JZCore/Policies/SleepPolicies.swift`；`SleepPresetStore(`
     只在 App/`SleepPresetStore*`；`JZDomain/Sleep/**` 禁 `UserDefaults`（R3 同禁，双报）。
  R6 资产存储唯一：`FileManager|URLSession|DownloadEngine(|MediaCacheLive(|DownloadFileWriter(|
     DownloadRecordStore(` 在 `JZDomain/Sleep/**`/`JZFeatures/Sleep/**` 禁；`SleepAssetStore(` 只在
     App/`SleepAssetStore*`；`SleepAssetFileLive(` 只在 App/JZAudio；Sleep 文件字符串禁
     `Documents/Download/Music`/`Data/Downloads.json`。
  R7 运行时不打包音频：`ios-v3/App/Resources` 与 `ios-v3/Packages/**/Resources` 下出现
     `.mp3/.wav/.m4a/.aac/.flac/.ogg/.ape`（不区分大小写）→ 每个音频文件一条红。
  R8 文案唯一：`JZFeatures/Sleep/**`、`JZFeatures/Shell/SidebarOverlay.swift`、`JZDomain/Sleep/**`、
     `JZDomain/Audio/**` 的字符串字面量出现以下任一关键文案 → 红（每个非重叠命中一条）：
     `正在播放|已暂停|已停止|搭配组合|存下当前混音|定时关闭|下载与存储|已下载|还没下载|助眠模式|
     我的组合|到点后先淡出|清理播放缓存|删除全部已下载|点左边图标`（引用 `SleepCopy`/`FailureCopy`）。
  R9 Demo 隔离：`ios-v3/Packages/*/Sources/**` 去注释后的代码+字符串出现 `DemoSleep|JZ_SLEEP_` → 红
     （App / UITests / Tests 允许；`#if DEBUG` 也不放行产品层）。

允许（不红）：
  - 注释、块注释、多行字符串里的同形文本：R1/R2(URL(string:)/adapter ctor)/R3/R4(entry)/R5(store ctor)/
    R6(ctor) 判去注释去字符串的代码；R2(host、/sounds/)、R4(占位词)、R5(旧 key)、R6(路径)、R8 判
    字符串字面量（R5 旧 key 判去注释代码+字符串）；R9 判去注释代码+字符串；注释里的 `DemoSleep`/旧 key/
    占位词/文案关键词都不红；注释里写 `// gate-g26-ok 理由` 不算逃逸；
  - `JZDomain/Sleep/SleepCatalog*.swift`：`SleepSound(`、`SleepPreset(`、`/sounds/<category>/<id>.<ext>`、
    `SleepCatalog`；`SleepCatalog` 只在 `JZDomain/Sleep/**` + `ios-v3/App/**` 出现（App 的 `DemoSleep`
    按 §9.3 使用真实目录；Features/其它 Domain/适配器仍红）；`JZDomain/Sleep/SleepAssetStore.swift`
    等 Domain/Sleep 内文件读目录合法（downloads 已知 ID 判定）；
  - `JZCore/SleepRules.swift` 的 `SleepPreset(`（纯规则 upsert）、`JZCore/Policies/SleepPolicies.swift`
    的 `presetsPath = "Data/SleepPresets.json"`（唯一字面量）与 `downloadFolderName = "SleepSounds"`；
  - `JZNetwork/Sleep/SleepSourceAdapter.swift`：`moodist.mvze.net`、`URL(string:)`、`/sounds/`、
    `SleepSourceAdapter(`（自身）；
  - `JZAudio/Sleep/SleepMixerLive.swift`：`AVAudioEngine()`、`AVAudioPlayerNode()`、`AVAudioFile(`、
    `SleepMixerPort`、`SleepSessionObserver`；`JZAudio/Sleep/SleepAssetFileLive.swift` 的 `FileManager`
    与 `URL.applicationSupportDirectory`/`URL.cachesDirectory`；`JZAudio/Sleep/SleepSchedulerLive.swift`
    或 `JZPlatform/Sleep/SleepSchedulerLive.swift` 的 `Task.sleep`/`ContinuousClock`/`Timer`；
    `JZAudio/AudioSessionObserver.swift` 的 `AVAudioSession`（G27 R2 允许的读通知文件）；
  - `JZDomain/Sleep/**`：`SleepCatalog.`、`SleepEngine` 引用 `SleepCopy.*`/`FailureCopy.*`、`SleepPreset(`、
    `JSONFileStore`、`HTTPTransport`、`Deadline`、`SleepPolicies.presetsPath`、`try await`/有语句 `catch`、
    `SleepAssetStore(`（自身）/`SleepPresetStore(`（自身）；不出现 `Task.sleep`/`Timer`/`FileManager`/
    `URLSession`/`UserDefaults`/`DownloadEngine(`/`MediaCacheLive(`/`DownloadFileWriter(`/`DownloadRecordStore(`；
  - `JZDomain/Audio/**`（arbiter）只引用 `SleepCopy.*` 写锁屏（不写文案字面量）、`SleepEngine` 只拿
    `AudioOwnerArbitrating`/`NowPlayingPort`；
  - `JZFeatures/Sleep/**`、`JZFeatures/Shell/SidebarOverlay.swift`：只读 `SleepSnapshot`/`SleepModel`、
    引用 `SleepCopy.*`/`FailureCopy.*`、identifier 字符串（`sleep.*`/`sidebar.*`）、`SleepSoundID`/
    `SleepPresetID`；`SidebarOverlay.swift` 含 `sidebar.panel`/`sidebar.scrim`/`sidebar.sleep.entry`；
  - `ios-v3/App/**`：`AppContainer+Sleep.swift`/`DemoSleep.swift` 构造 `SleepPresetStore(`、
    `SleepAssetStore(`、`SleepAssetFileLive(`、`SleepSourceAdapter(`、`SleepEngine(`；读 `JZ_SLEEP_*`、
    `DemoSleep*`、`SleepPreset(`、`SleepCatalog`（`DemoSleepAssetStore.downloadCategory` 用真实目录，
    §9.3）；不复制 `Data/SleepPresets.json`（引用 `SleepPolicies.presetsPath`）、不构造 `SleepSound(`
    （声音条目仍只在 Catalog）；
  - `ios-v3/UITests/**`、`**/Tests/**` 不扫描（其中 `SleepSound(`/`SleepCatalog`/`moodist.mvze.net`/
    `Timer`/`FileManager`/`DemoSleep`/`JZ_SLEEP_*`/`"正在播放"` 均不红）；`Tests` 下的音频 fixture 不在
    `Resources` 目录，不归 R7；
  - `JZCore/Policies/SleepCopy.swift` 的全部文案（JZCore 不在 R8 范围）、`JZCore/Policies/SleepPolicies.swift`；
  - 非 Sleep 层的 `JZAudio/DownloadFileWriter.swift` 的 `Documents/Download/Music`、`JZDomain/Download/**`
    的 `Data/Downloads.json` 不归 R6（R6 路径字符串只扫 Sleep 相关文件）；`JZAudio/AudioPortLive.swift`
    的 `Task.sleep`（非 Sleep 文件、非调度落点条范围）不红。

逃逸：违规同一行写 `// gate-g26-ok`，标记后**必须写理由**（如 `// gate-g26-ok 验收探针，M7 收口删除`）；
必须与违规同一行（写上一行不算），只写标记不写理由不算，写在字符串/多行字符串/块注释里的同形文本不算
注释逃逸，其它闸的逃逸标记（`gate-g25-ok` / `gate-g24-ok` / `gate-g22-ok` 等）不放行 G26。多行字符串
按关键词实际所在行报，逃逸标记写在该行；R1/R4 的文件级缺失报在文件第 1 行（逃逸也写第 1 行）；R7 的音频
资源文件是文件级规则，没有同行逃逸（删掉资源或改落点）。

不查什么（已知限制）：
  - 文本级，不是语义：`typealias SC = SleepCatalog; SC.lookup(...)`、`let make = SleepSound.init; make(...)`、
    `let f = SleepPreset.init`、动态拼接、改名换壳（`AmbientCatalog`、`EnvironmentStore` 等）抓不到；
  - R1 的 `SleepSound(` 只认构造形态：非 Catalog 文件仅做类型标注/持有（`let s: SleepSound`）不红（靠
    G19 依赖方向/评审）；`SleepCatalog` 整词覆盖（含类型标注），白名单 = `JZDomain/Sleep/**` +
    `ios-v3/App/**`（2026-12-18 lead 拍板 A：§9.3 Demo 用真实目录；Features/其它 Domain/适配器仍红），
    但别名类型抓不到；
  - R2 只认字面 `moodist.mvze.net` 与 `/sounds/`：换域名的第二源或把 host 拆成 `"moodist." + "mvze.net"`、
    用 `URLComponents`/字符串插值拼 `/sounds/` 抓不到；`URL(string:` 只认该写法（`URLComponents(string:)`、
    `URL(fileURLWithPath:)` 不命中；后者在 Domain 可能合法）；
  - R3 的 `AVAudioEngine`/`AVAudioPlayerNode`/`AVAudioFile` 只认构造带 `(`：仅类型标注（`let e: AVAudioEngine`）
    在非 JZAudio 抓不到（靠 G19/评审）；调度条只认 `Task.sleep|asyncAfter|Timer|ContinuousClock`：
    `DispatchSourceTimer`、`Task { try await sleep }` 之外的 `withTaskGroup` 轮询、`Thread.sleep` 抓不到；
    App 组合根/Demo 假件不归调度落点条（真实调度实现仍须在 JZPlatform/Sleep 或 JZAudio/SleepScheduler*）；
    `JZAudio/Sleep/SleepMixerLive.swift` 的 `Task.sleep` 会被调度条抓到（若将来确需 mixer 侧等待，应改结构或同行逃逸）；
  - R4 的占位词只认 5 个原文：改写措辞（「更多入口正在路上」）、拆串（`"敬请" + "期待"`）抓不到；entry 只认
    字符串字面量整字 `sidebar.<段>.entry`（插值/变量拼接抓不到）；`SidebarOverlay.swift`
    的文件存在/三 token 检查依赖文件名与字面写法，若 UI 改用共享常量文件需同步改闸（README 已写清）；
    `sidebar.panel` 等 token 允许出现在 SidebarOverlay.swift 的任何去注释代码/字符串里（不要求是字面量）；
  - R5 旧 key 只认整串 `sleep.customPresets.v1`（拆串/只写 `customPresets` 抓不到）；`Data/SleepPresets.json`
    只认整串（`"Data/" + "SleepPresets.json"` 抓不到）；`SleepPresetStore(` 只认构造形态；
  - R6 的 `DownloadEngine(` 等只认构造带 `(`：仅类型标注不红；`FileManager`/`URLSession` 在 Domain/Features
    的 Sleep 文件里红，但自造 `HTTPClient`/自写文件读写（非 FileManager）抓不到；路径只认两个整串
    （`Download/Music`、`Downloads.json` 等短串抓不到）；R6 路径字符串只扫 Sleep 相关文件 + `JZDomain/Audio/**`；
  - R7 只扫 Resources 目录下的文件扩展名：改扩展名/放进 Assets.xcassets 数据文件/压缩包（`.zip`）抓不到；
    `Tests` 下 `Fixtures` 的音频（非 Resources）不算；不检查 Info.plist/工程文件是否把音频作为资源引用；
  - R8 只认 15 个关键词原文（按最长重叠去重，`删除全部已下载` 只报 1 条）：改写措辞（「正在播放中」）、
    拆串（`"正在" + "播放"`）、从 `SleepCopy` 拼出来的新串抓不到；`JZFeatures/FeatureFactory.swift`、
    `RootShellView`、`RootViewModel`、`DiscoverScreen` 等非 Sleep/非 SidebarOverlay 的 Feature 文件不在 R8 范围
    （文案仍由 G15 + 评审 + UI 断言守）；`JZCore` 是文案唯一源，不在 R8 范围；
  - R9 按词根判 `DemoSleep` / `JZ_SLEEP_`：改名的 demo 开关（`isDemoMode`、`JZ_SLP_*`）抓不到；不区分
    `#if DEBUG` / Release（产品包内即使 `#if DEBUG` 也判红，需证明不含 demo 或同行逃逸）；
  - raw string（`#"..."#`）与正则字面量不做完整 Swift 词法（同 `gate_util` 口径）；闸只认文本，不区分
    `#if DEBUG` / Release 分支（与 G22/G23/G24/G25 同口径）。

用法：python tools/gates/g26_sleep_second_source.py --root <repo>
退出码 0 = 绿，1 = 红，2 = 闸无法执行（`--root` 不存在等）。
"""
from __future__ import annotations

import os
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

GATE_ID = "G26"
TITLE = "助眠第二源/占位/源隔离/资产落点/Demo"
# 逃逸标记必须与违规同一行，且标记后要写理由（空理由不算逃逸）。
ESCAPE = re.compile(r"//\s*gate-g26-ok(?![A-Za-z0-9_-])(.*)$")

SCOPE_GLOBS = ("ios-v3/Packages/*/Sources", "ios-v3/App")

PACKAGES_SOURCES_PREFIX = "ios-v3/Packages/"
APP_PREFIX = "ios-v3/App/"
JZ_CORE_MARK = "/Sources/JZCore/"
JZ_DOMAIN_MARK = "/Sources/JZDomain/"
JZ_NETWORK_MARK = "/Sources/JZNetwork/"
JZ_PLATFORM_MARK = "/Sources/JZPlatform/"
JZ_AUDIO_MARK = "/Sources/JZAudio/"
JZ_FEATURES_MARK = "/Sources/JZFeatures/"

EXPECTED_SIDEBAR_REL = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/SidebarOverlay.swift"
SIDEBAR_TOKENS = ("sidebar.panel", "sidebar.scrim", "sidebar.sleep.entry")
SLEEP_ENTRY_ID = "sidebar.sleep.entry"

# ── R1：目录唯一 ─────────────────────────────────────────────────────────────
_R1_SOUND_CTOR = re.compile(r"\bSleepSound\s*(?:\.\s*init\s*)?\(")
_R1_CATALOG = re.compile(r"\bSleepCatalog\b")
_R1_PRESET_CTOR = re.compile(r"\bSleepPreset\s*(?:\.\s*init\s*)?\(")

# ── R2：源地址唯一 ───────────────────────────────────────────────────────────
_R2_HOST = "moodist.mvze.net"
_R2_SOUNDS = "/sounds/"
_R2_URL_STRING = re.compile(r"\bURL\s*\(\s*string\s*:")
_R2_ADAPTER_CTOR = re.compile(r"\bSleepSourceAdapter\s*(?:\.\s*init\s*)?\(")

# ── R3：混音 / 调度落点 ──────────────────────────────────────────────────────
_R3_AUDIO_CTOR = re.compile(r"AVAudioEngine\s*\(|AVAudioPlayerNode\s*\(|AVAudioFile\s*\(")
# Domain/Sleep 与 Features/Sleep 的禁表（UserDefaults/FileManager/URLSession 与 R5/R6 重叠，双报）。
_R3_FORBIDDEN = re.compile(
    r"\bTask\s*\.\s*sleep\b|asyncAfter|\bTimer\b|ContinuousClock|AVFoundation|AVAudio"
    r"|\bFileManager\b|\bURLSession\b|\bUserDefaults\b|@AppStorage")
# 调度只许 JZPlatform/Sleep/** 或 JZAudio/SleepScheduler*（App 组合根/Demo 假件不归此条）。
_R3_SCHEDULING = re.compile(r"\bTask\s*\.\s*sleep\b|asyncAfter|\bTimer\b|ContinuousClock")

# ── R4：侧栏占位 / 入口 ──────────────────────────────────────────────────────
_R4_PLACEHOLDER = ("更多入口陆续搬进来", "更多入口", "敬请期待", "即将上线", "陆续搬进来")
_R4_SIDEBAR_ENTRY = re.compile(r"sidebar\.[A-Za-z0-9_-]+\.entry")

# ── R5：组合 / 路径唯一 ──────────────────────────────────────────────────────
_R5_OLD_KEY = "sleep.customPresets.v1"
_R5_PRESETS_PATH = "Data/SleepPresets.json"
_R5_PRESET_STORE_CTOR = re.compile(r"\bSleepPresetStore\s*(?:\.\s*init\s*)?\(")
_R5_USERDEFAULTS = re.compile(r"\bUserDefaults\b")

# ── R6：资产存储唯一 ─────────────────────────────────────────────────────────
_R6_FORBIDDEN = re.compile(
    r"\bFileManager\b|\bURLSession\b|\bDownloadEngine\s*\(|\bMediaCacheLive\s*\("
    r"|\bDownloadFileWriter\s*\(|\bDownloadRecordStore\s*\(")
_R6_ASSET_STORE_CTOR = re.compile(r"\bSleepAssetStore\s*(?:\.\s*init\s*)?\(")
_R6_ASSET_FILE_CTOR = re.compile(r"\bSleepAssetFileLive\s*(?:\.\s*init\s*)?\(")
_R6_MUSIC_PATHS = ("Documents/Download/Music", "Data/Downloads.json")

# ── R7：运行时不打包音频 ─────────────────────────────────────────────────────
_R7_AUDIO_SUFFIXES = {".mp3", ".wav", ".m4a", ".aac", ".flac", ".ogg", ".ape"}

# ── R8：文案唯一 ─────────────────────────────────────────────────────────────
_R8_COPY_KEYWORDS = (
    "正在播放", "已暂停", "已停止", "搭配组合", "存下当前混音", "定时关闭", "下载与存储",
    "已下载", "还没下载", "助眠模式", "我的组合", "到点后先淡出", "清理播放缓存",
    "删除全部已下载", "点左边图标",
)

# ── R9：Demo 隔离 ────────────────────────────────────────────────────────────
_R9_DEMO = re.compile(r"DemoSleep|JZ_SLEEP_")

# ── R10：发现页唯一入口（2026-12-21 老板口径：只保留侧栏，移除发现页月亮） ──
_R10_FORBIDDEN_CODE = re.compile(
    r"\bonOpenSleep\b|\bsleepEntryLabel\b|\bpublic\s+func\s+openSleep\s*\(")
_R10_DISCOVER_ENTRY = "discover.sleep"
_R10_DISCOVER_MOON = "moon.zzz"
_R10_DISCOVER_MARK = "/JZFeatures/Discover/"
_R10_APPEND_SLEEP = re.compile(r"discoverPath\s*\.\s*append\s*\(\s*\.sleep\s*\)")
_R10_ROOTVM_REL = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootViewModel.swift"
_R10_SIDEBAR_ENTRY_FUNC = re.compile(r"\bpublic\s+func\s+openSleepFromSidebar\s*\(")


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
    is_core_sleep: bool
    is_core_sleep_policy: bool
    is_sleep_catalog: bool
    in_domain_sleep: bool
    in_domain_audio: bool
    in_features_sleep: bool
    in_audio_sleep: bool
    in_network_sleep: bool
    in_platform_sleep: bool
    is_sleep_source_adapter: bool
    is_sidebar_overlay: bool
    is_sleep_related: bool


# ---------------------------------------------------------------------------
# 公共：逃逸、行号、关键词命中
# ---------------------------------------------------------------------------

def _escaped(tails: list[str], line: int) -> bool:
    """同行 `// gate-g26-ok` 且后面有理由才算逃逸；裸标记、上一行、字符串里的同形文本都不算。"""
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


def _literal_line(start_line: int, content: str, needle: str) -> int:
    """字符串字面量里 needle 实际所在行（多行字符串按内容换行推进）。"""
    position = content.find(needle)
    if position < 0:
        return start_line
    return start_line + content[:position].count("\n")


def _keyword_hits(content: str, keywords: tuple[str, ...]) -> list[tuple[int, str]]:
    """在字符串内容里找关键词命中：从左到右、同位置取最长（`删除全部已下载` 不再额外报 `已下载`）。"""
    ordered = sorted(keywords, key=len, reverse=True)
    hits: list[tuple[int, str]] = []
    index = 0
    length = len(content)
    while index < length:
        for keyword in ordered:
            if content.startswith(keyword, index):
                hits.append((index, keyword))
                index += len(keyword)
                break
        else:
            index += 1
    return hits


# ---------------------------------------------------------------------------
# 各规则扫描
# ---------------------------------------------------------------------------

def _scan_r1(src: _Source, violations: list[Violation]) -> None:
    for match in _R1_SOUND_CTOR.finditer(src.code):
        if src.is_sleep_catalog:
            continue
        _report(violations, src.tails, src.rel, src.code, match.start(),
                "`SleepSound(` 只许出现在 `JZDomain/Sleep/SleepCatalog*.swift` —— 84 条声音目录是唯一"
                "静态数据源；其它文件不得另列声音/自造第二份目录（FR-SLEEP-002 / D1 / NFR-ARCH-001 / "
                "G26 R1）；确需特例请在同一行标 // gate-g26-ok 并写理由")
    for match in _R1_CATALOG.finditer(src.code):
        if src.in_domain_sleep or src.in_app:
            continue
        _report(violations, src.tails, src.rel, src.code, match.start(),
                "`SleepCatalog` 只许出现在 `JZDomain/Sleep/**` 与 `ios-v3/App/**` —— Feature 只读 "
                "`SleepSnapshot`（快照由 SleepEngine 投影），不得直接读静态目录；其它 Domain/适配器也不得"
                "自持目录（§9.3 仅 App 的 Demo 用真实目录；FR-SLEEP-001/002 / NFR-ARCH-005 / G26 R1）；"
                "确需特例请在同一行标 // gate-g26-ok 并写理由")
    for match in _R1_PRESET_CTOR.finditer(src.code):
        if src.in_core or src.in_domain or src.in_app:
            continue
        _report(violations, src.tails, src.rel, src.code, match.start(),
                "`SleepPreset(` 构造只许在 JZCore 规则 / JZDomain / App 组合根 —— 内置组合在 "
                "`SleepCatalog`、自定义组合经 `SleepPresetStore`/`SleepPresetRules` 产生；Features 与"
                "适配器不得自己造组合（FR-SLEEP-003 / NFR-ARCH-001 / G26 R1）；"
                "确需特例请在同一行标 // gate-g26-ok 并写理由")


def _scan_r2(src: _Source, violations: list[Violation]) -> None:
    for match in re.finditer(re.escape(_R2_HOST), src.commentless):
        if src.is_sleep_source_adapter:
            continue
        _report(violations, src.tails, src.rel, src.commentless, match.start(),
                f"`{_R2_HOST}` 只许出现在 `JZNetwork/Sleep/SleepSourceAdapter.swift` —— 音源地址/URL 模板"
                "唯一属主是 SleepSourceAdapter（U13 隔离：换源只改 adapter；D1）；其它层不得写源域名"
                "（FR-SLEEP-008 / D1 / NFR-ARCH-004 / G26 R2）；确需特例请在同一行标 // gate-g26-ok 并写理由")
    for match in re.finditer(re.escape(_R2_SOUNDS), src.commentless):
        if src.is_sleep_catalog or src.is_sleep_source_adapter:
            continue
        _report(violations, src.tails, src.rel, src.commentless, match.start(),
                f"字符串 `{_R2_SOUNDS}` 只许出现在 `SleepCatalog*.swift`（相对 path）与 "
                "`SleepSourceAdapter.swift` —— 其它层不得自行拼音源路径/URL（D1 / FR-SLEEP-008 / "
                "NFR-ARCH-004 / G26 R2）；确需特例请在同一行标 // gate-g26-ok 并写理由")
    if src.in_domain_sleep or src.in_features_sleep:
        for match in _R2_URL_STRING.finditer(src.code):
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    "`URL(string:` 在 `JZDomain/Sleep/**` 与 `JZFeatures/Sleep/**` 禁止 —— 完整 URL 只由 "
                    "`JZNetwork/Sleep/SleepSourceAdapter.url(for:)` 生成；Domain 用 `source.url(for:)`/"
                    "`SleepAssetFilePort.url`，Feature 只展示快照（D1 / FR-SLEEP-008 / G26 R2）；"
                    "确需特例请在同一行标 // gate-g26-ok 并写理由")
    for match in _R2_ADAPTER_CTOR.finditer(src.code):
        if src.in_app or src.base == "SleepSourceAdapter.swift":
            continue
        _report(violations, src.tails, src.rel, src.code, match.start(),
                "`SleepSourceAdapter(` 只在 App 组合根或 `SleepSourceAdapter.swift` 自身 —— 唯一音源适配器"
                "只由 App 注入（U13 隔离，D1 / NFR-ARCH-004 / G26 R2）；"
                "确需特例请在同一行标 // gate-g26-ok 并写理由")


def _scan_r3(src: _Source, violations: list[Violation]) -> None:
    # R3a：混音引擎只在 JZAudio（Domain/Sleep、Features/Sleep 由下面的 AVAudio 禁表覆盖，避免同组双报）。
    if not src.in_audio and not (src.in_domain_sleep or src.in_features_sleep):
        for match in _R3_AUDIO_CTOR.finditer(src.code):
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    f"`{match.group(0).strip()}` 只许在 `JZMusicAdapters/Sources/JZAudio/**` —— 助眠混音"
                    "（AVAudioEngine/AVAudioPlayerNode/AVAudioFile）只在 `SleepMixerLive`；Domain/Features "
                    "不碰 AVFoundation 音频对象（FR-SLEEP-002 / NFR-ARCH-005 / G26 R3）；"
                    "确需特例请在同一行标 // gate-g26-ok 并写理由")
    # R3b：Domain/Sleep 与 Features/Sleep 的完整禁表。
    if src.in_domain_sleep or src.in_features_sleep:
        for match in _R3_FORBIDDEN.finditer(src.code):
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    f"助眠 Domain/Features 出现 `{match.group(0).strip()}` —— 混音只在 `JZAudio/**`，"
                    "调度只在 `JZPlatform/Sleep/**` 或 `JZAudio/SleepScheduler*`，文件/网络/存储只在 "
                    "`SleepAssetFileLive`/`SleepAssetStore`/`SleepPresetStore`；Domain/Sleep 与 "
                    "Features/Sleep 不得 sleep/Timer/AVFoundation/FileManager/URLSession/UserDefaults/"
                    "@AppStorage（FR-SLEEP-002/004/005 / NFR-ARCH-005 / G26 R3）；"
                    "确需特例请在同一行标 // gate-g26-ok 并写理由")
    # R3c：调度落点（JZCore/Sleep*、JZAudio/Sleep*、JZNetwork/Sleep*、JZPlatform/Sleep*；App 不归此条）。
    in_scheduling_scope = src.in_packages and (
        src.is_core_sleep or src.in_audio_sleep or src.in_network_sleep or src.in_platform_sleep)
    scheduling_allowed = (src.in_platform_sleep
                          or ((src.in_platform or src.in_audio) and src.base.startswith("SleepScheduler")))
    if in_scheduling_scope and not scheduling_allowed:
        for match in _R3_SCHEDULING.finditer(src.code):
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    f"Sleep 文件的调度写法 `{match.group(0).strip()}` 出圈 —— 真实调度只许在 "
                    "`JZPlatform/Sleep/**` 或 `JZAudio/SleepScheduler*`；引擎/规则/适配器不 sleep、不 "
                    "Timer（定时/淡出由注入的 `SleepScheduling` 端口驱动）（FR-SLEEP-004 / NFR-REL-005 / "
                    "G26 R3）；确需特例请在同一行标 // gate-g26-ok 并写理由")


def _scan_r4(src: _Source, violations: list[Violation]) -> None:
    for start_line, content in string_literals(src.raw):
        for position, keyword in _keyword_hits(content, _R4_PLACEHOLDER):
            line = start_line + content[:position].count("\n")
            _report_line(violations, src.tails, src.rel, line,
                         f"JZFeatures 字符串出现占位文案 `{keyword}` —— 侧栏只保留「助眠模式」一个真实"
                         "入口，不留任何占位行/占位文案（FR-SLEEP-001 / D4 / G26 R4）；"
                         "确需特例请在同一行标 // gate-g26-ok 并写理由")
        for match in _R4_SIDEBAR_ENTRY.finditer(content):
            if match.group(0) == SLEEP_ENTRY_ID:
                continue
            line = start_line + content[:match.start()].count("\n")
            _report_line(violations, src.tails, src.rel, line,
                         f"侧栏出现第二个/非助眠入口标识 `{match.group(0)}` —— 侧栏只许 "
                         f"`{SLEEP_ENTRY_ID}` 一个入口（FR-SLEEP-001 / D4 / G26 R4）；"
                         "确需特例请在同一行标 // gate-g26-ok 并写理由")


def _scan_r4_sidebar(sources: list[_Source], violations: list[Violation]) -> None:
    """R4 文件级：有 Sleep UI 时 SidebarOverlay.swift 必须存在且含三个标识。"""
    overlays = [src for src in sources if src.is_sidebar_overlay]
    has_sleep_ui = any(src.in_features_sleep for src in sources)
    if not overlays and has_sleep_ui:
        violations.append(Violation(
            path=EXPECTED_SIDEBAR_REL, line=1, rule=GATE_ID,
            message="有助眠 UI 但找不到 `SidebarOverlay.swift` —— 侧栏外壳必须落地为 "
                    "`JZFeatures/Shell/SidebarOverlay.swift`，含 `sidebar.panel`/`sidebar.scrim`/"
                    "`sidebar.sleep.entry`（FR-SLEEP-001 / D4 / G26 R4）；"
                    "确需特例请在该文件第 1 行标 // gate-g26-ok 并写理由"))
        return
    for overlay in overlays:
        for token in SIDEBAR_TOKENS:
            if token in overlay.commentless:
                continue
            _report_line(violations, overlay.tails, overlay.rel, 1,
                         f"`SidebarOverlay.swift` 缺少标识 `{token}` —— 侧栏必须有面板/遮罩/唯一助眠"
                         "入口三个 identifier（FR-SLEEP-001 / D4 / §9.3 / G26 R4）；"
                         "确需特例请在该文件第 1 行标 // gate-g26-ok 并写理由")


def _scan_r5(src: _Source, violations: list[Violation]) -> None:
    for match in re.finditer(re.escape(_R5_OLD_KEY), src.commentless):
        _report(violations, src.tails, src.rel, src.commentless, match.start(),
                f"产品源码出现旧版自定义组合 key `{_R5_OLD_KEY}` —— 旧组合不迁移（D11），新存 "
                f"`{_R5_PRESETS_PATH}`（`SleepPolicies.presetsPath`）；旧 key 在产品源码中完全禁止"
                "（FR-SLEEP-003 / D11 / G26 R5）；确需特例请在同一行标 // gate-g26-ok 并写理由")
    for start_line, content in string_literals(src.raw):
        if _R5_PRESETS_PATH not in content or src.is_core_sleep_policy:
            continue
        line = _literal_line(start_line, content, _R5_PRESETS_PATH)
        _report_line(violations, src.tails, src.rel, line,
                     f"出现字符串 `{_R5_PRESETS_PATH}` —— 组合落盘路径唯一源是 "
                     "`JZCore/Policies/SleepPolicies.presetsPath`；Store 用默认/策略，App 与其它层"
                     "一律引用 `SleepPolicies.presetsPath`，不得复制路径字面量（FR-SLEEP-003 / D11 / "
                     "NFR-ARCH-001 / G26 R5）；确需特例请在同一行标 // gate-g26-ok 并写理由")
    for match in _R5_PRESET_STORE_CTOR.finditer(src.code):
        if src.in_app or src.base.startswith("SleepPresetStore"):
            continue
        _report(violations, src.tails, src.rel, src.code, match.start(),
                "`SleepPresetStore(` 只在 App 组合根或 `SleepPresetStore*` 自身 —— 组合存储只由 App "
                "构造并注入 SleepEngine（一套存储；FR-SLEEP-003 / NFR-ARCH-001 / G26 R5）；"
                "确需特例请在同一行标 // gate-g26-ok 并写理由")
    if src.in_domain_sleep:
        for match in _R5_USERDEFAULTS.finditer(src.code):
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    "`JZDomain/Sleep/**` 出现 `UserDefaults` —— 自定义组合唯一落盘是 "
                    "`SleepPresetStore`（`JSONFileStore` + `SleepPolicies.presetsPath`）；旧 "
                    "`sleep.customPresets.v1` 不读、不建第二份 UserDefaults 存储（D11 / FR-SLEEP-003 / "
                    "NFR-ARCH-001 / G26 R5）；确需特例请在同一行标 // gate-g26-ok 并写理由")


def _scan_r6(src: _Source, violations: list[Violation]) -> None:
    if src.in_domain_sleep or src.in_features_sleep:
        for match in _R6_FORBIDDEN.finditer(src.code):
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    f"助眠 Domain/Features 出现资产/存储直连 `{match.group(0).strip()}` —— 资产只经 "
                    "`SleepAssetStore`（`SleepAssetFilePort` 由 `SleepAssetFileLive` 实现）+ 注入的 "
                    "`HTTPTransport`/`NetworkStatusPort`/`SleepSourceAdapting`；不直连 FileManager/"
                    "URLSession/DownloadEngine/MediaCacheLive/DownloadFileWriter/DownloadRecordStore"
                    "（FR-SLEEP-005/008 / D2 / NFR-ARCH-001 / G26 R6）；"
                    "确需特例请在同一行标 // gate-g26-ok 并写理由")
    for match in _R6_ASSET_STORE_CTOR.finditer(src.code):
        if src.in_app or src.base.startswith("SleepAssetStore"):
            continue
        _report(violations, src.tails, src.rel, src.code, match.start(),
                "`SleepAssetStore(` 只在 App 组合根或 `SleepAssetStore*` 自身 —— 资产存储只由 App 构造并"
                "注入 SleepEngine（一套资产存储；FR-SLEEP-005 / NFR-ARCH-001 / G26 R6）；"
                "确需特例请在同一行标 // gate-g26-ok 并写理由")
    for match in _R6_ASSET_FILE_CTOR.finditer(src.code):
        if src.in_app or src.in_audio:
            continue
        _report(violations, src.tails, src.rel, src.code, match.start(),
                "`SleepAssetFileLive(` 只在 App 组合根或 `JZAudio/**` —— 文件端口实现归平台层 "
                "`JZAudio/Sleep/SleepAssetFileLive.swift`；Domain/Features/其它适配器不得直接造它"
                "（FR-SLEEP-005 / D2 / NFR-ARCH-005 / G26 R6）；"
                "确需特例请在同一行标 // gate-g26-ok 并写理由")
    if src.is_sleep_related:
        for start_line, content in string_literals(src.raw):
            for position, keyword in _keyword_hits(content, _R6_MUSIC_PATHS):
                line = start_line + content[:position].count("\n")
                _report_line(violations, src.tails, src.rel, line,
                             f"助眠文件字符串出现音乐下载落点 `{keyword}` —— 助眠资产只落 "
                             "`Application Support/SleepSounds`（下载）与 `Caches/SleepSounds`（缓存）"
                             "（`SleepPolicies.downloadFolderName/cacheFolderName` + `SleepAssetFileLive`）；"
                             "不写音乐下载目录/记录（D2 / FR-SLEEP-005 / G26 R6）；"
                             "确需特例请在同一行标 // gate-g26-ok 并写理由")


def _resource_dirs(root: Path) -> list[Path]:
    """R7 扫描的 Resources 目录：`ios-v3/App/Resources` + `ios-v3/Packages/**/Resources`。"""
    dirs: list[Path] = []
    app_resources = root / "ios-v3/App/Resources"
    if app_resources.is_dir():
        dirs.append(app_resources)
    packages = root / "ios-v3/Packages"
    if not packages.is_dir():
        return dirs
    for package in sorted(packages.iterdir()):
        if not package.is_dir() or package.name.startswith("."):
            continue
        for current, dirnames, _files in os.walk(package):
            dirnames[:] = sorted(
                name for name in dirnames
                if not name.startswith(".") and name not in ("DerivedData", ".build", ".swiftpm"))
            path = Path(current)
            if path.name == "Resources":
                dirs.append(path)
    return dirs


def _scan_r7(root: Path, violations: list[Violation]) -> None:
    for resources in _resource_dirs(root):
        for path in sorted(resources.rglob("*")):
            if not path.is_file() or path.suffix.lower() not in _R7_AUDIO_SUFFIXES:
                continue
            rel = relative(root, path)
            violations.append(Violation(
                path=rel, line=1, rule=GATE_ID,
                message=f"运行时资源包里出现音频文件 `{path.name}`（{path.suffix.lower()}）—— 助眠环境音"
                        "只在运行时从源取流/下载缓存，不打包离线音频资源（D-20 被否：版权与包体；"
                        "FR-SLEEP-002 / G26 R7）；删掉音频资源或按既有目录规范放非音频资源"))


def _is_r8_scope(src: _Source) -> bool:
    return (src.in_features_sleep or src.is_sidebar_overlay
            or src.in_domain_sleep or src.in_domain_audio)


def _scan_r8(src: _Source, violations: list[Violation]) -> None:
    if not _is_r8_scope(src):
        return
    for start_line, content in string_literals(src.raw):
        for position, keyword in _keyword_hits(content, _R8_COPY_KEYWORDS):
            line = start_line + content[:position].count("\n")
            _report_line(violations, src.tails, src.rel, line,
                         f"助眠关键文案字面量 `{keyword}` 出现在 Features/侧栏/Domain/Sleep/Domain/Audio —— "
                         "非错误文案只许引用 JZCore 的 `SleepCopy.*`，错误/提示只许 `FailureCopy.*`；"
                         "界面/引擎/仲裁只引用，不写第二份字面量（FR-SLEEP-001~008 / §9.3 / G26 R8）；"
                         "确需特例请在同一行标 // gate-g26-ok 并写理由")


def _scan_r9(src: _Source, violations: list[Violation]) -> None:
    if not src.in_packages:
        return
    for match in _R9_DEMO.finditer(src.commentless):
        _report(violations, src.tails, src.rel, src.commentless, match.start(),
                f"产品包内出现 demo/调试词根 `{match.group(0)}` —— 助眠测试夹具与调试环境变量"
                "（`DemoSleep*` / `JZ_SLEEP_*`）只许放 `ios-v3/App`、`ios-v3/UITests`、`**/Tests/**`；"
                "即使 `#if DEBUG` 也不许渗进产品层（§9.3 / 计划 S3-10 / G26 R9）；"
                "确需特例请在同一行标 // gate-g26-ok 并写理由")


def _scan_r10(src: _Source, violations: list[Violation]) -> None:
    """R10：发现页不得再有助眠入口；侧栏是唯一入口（12-21 老板口径 / FR-SLEEP-001 / Z-1）。"""
    for match in _R10_FORBIDDEN_CODE.finditer(src.code):
        _report(violations, src.tails, src.rel, src.code, match.start(),
                f"产品源码出现已退役的助眠入口符号 `{match.group(0).strip()}` —— 12-21 老板口径："
                "只保留侧栏入口，发现页右上角月亮已移除（`discover.sleep.button`/`onOpenSleep`/"
                "`SleepCopy.sleepEntryLabel` 死标识不得复活；`RootViewModel.openSleep` 必须私有，"
                "`public func openSleepFromSidebar` 才许是唯一入口）（12-21 老板口径 / FR-SLEEP-001 / "
                "G26 R10）；确需特例请在同一行标 // gate-g26-ok 并写理由")
    for start_line, content in string_literals(src.raw):
        if _R10_DISCOVER_ENTRY in content:
            line = _literal_line(start_line, content, _R10_DISCOVER_ENTRY)
            _report_line(violations, src.tails, src.rel, line,
                         f"字符串出现已移除的发现页助眠入口标识 `{_R10_DISCOVER_ENTRY}*` —— 发现页不得"
                         "再设月亮/快捷入口，唯一入口是侧栏 `sidebar.sleep.entry`"
                         "（12-21 老板口径 / FR-SLEEP-001 / G26 R10）；"
                         "确需特例请在同一行标 // gate-g26-ok 并写理由")
        if _R10_DISCOVER_MARK in src.posix and _R10_DISCOVER_MOON in content:
            line = _literal_line(start_line, content, _R10_DISCOVER_MOON)
            _report_line(violations, src.tails, src.rel, line,
                         "发现页出现月亮图标字符串 `moon.zzz*` —— 12-21 老板口径：发现页右上角月亮"
                         "已移除，只保留侧栏入口（`SidebarOverlay` 行内月亮图标与助眠页定时图标不在"
                         "本规则范围；G26 R10）；确需特例请在同一行标 // gate-g26-ok 并写理由")
    for match in _R10_APPEND_SLEEP.finditer(src.commentless):
        if src.rel == _R10_ROOTVM_REL:
            continue
        _report(violations, src.tails, src.rel, src.commentless, match.start(),
                "`discoverPath.append(.sleep)` 只许出现在 `RootViewModel.swift` 的私有 `openSleep()` "
                "（仅由 `openSleepFromSidebar()` 调用）—— 助眠入口唯一，发现页/其它页面不得直接压栈"
                "（12-21 老板口径 / FR-SLEEP-001 / G26 R10）；"
                "确需特例请在同一行标 // gate-g26-ok 并写理由")


def _scan_r10_unique_entry(sources: list[_Source], violations: list[Violation]) -> None:
    """R10 文件级：RootViewModel 必须保留唯一侧栏入口函数，且 `.sleep` 压栈恰一处。"""
    for vm in sources:
        if vm.rel != _R10_ROOTVM_REL:
            continue
        appends = list(_R10_APPEND_SLEEP.finditer(vm.commentless))
        if len(appends) != 1:
            violations.append(Violation(
                path=vm.rel, line=1, rule=GATE_ID,
                message="`RootViewModel.swift` 必须有且仅有 1 处 `discoverPath.append(.sleep)` —— "
                        "助眠路由只由侧栏入口写入，不保留第二入口（12-21 老板口径 / FR-SLEEP-001 / "
                        "G26 R10）；确需特例请在该文件第 1 行标 // gate-g26-ok 并写理由"))
        if not _R10_SIDEBAR_ENTRY_FUNC.search(vm.code):
            violations.append(Violation(
                path=vm.rel, line=1, rule=GATE_ID,
                message="`RootViewModel.swift` 缺少 `public func openSleepFromSidebar` —— 侧栏是"
                        "唯一助眠入口，必须保留该唯一入口函数（12-21 老板口径 / FR-SLEEP-001 / "
                        "G26 R10）；确需特例请在该文件第 1 行标 // gate-g26-ok 并写理由"))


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

    is_core_sleep = in_core and ("/Policies/Sleep" in posix or base.startswith("Sleep"))
    is_core_sleep_policy = in_core and "/Policies/" in posix and base == "SleepPolicies.swift"
    in_domain_sleep = in_domain and "/Sleep/" in posix
    in_domain_audio = in_domain and "/Audio/" in posix
    is_sleep_catalog = in_domain_sleep and base.startswith("SleepCatalog")
    in_features_sleep = in_features and "/Sleep/" in posix
    in_audio_sleep = in_audio and ("/Sleep/" in posix or base.startswith("Sleep"))
    in_network_sleep = in_network and ("/Sleep/" in posix or base.startswith("Sleep"))
    in_platform_sleep = in_platform and ("/Sleep/" in posix or base.startswith("Sleep"))
    is_sleep_source_adapter = (in_network_sleep and base == "SleepSourceAdapter.swift")
    is_sidebar_overlay = in_features and base == "SidebarOverlay.swift"
    is_sleep_related = (is_core_sleep or in_domain_sleep or in_features_sleep
                        or in_audio_sleep or in_network_sleep or in_platform_sleep
                        or in_domain_audio or (in_app and "Sleep" in base))
    return _Source(
        rel=rel, posix=posix, base=base, raw=raw, tails=tails, code=code,
        commentless=commentless, in_app=in_app, in_packages=in_packages,
        in_core=in_core, in_domain=in_domain, in_network=in_network,
        in_platform=in_platform, in_audio=in_audio, in_features=in_features,
        is_core_sleep=is_core_sleep, is_core_sleep_policy=is_core_sleep_policy,
        is_sleep_catalog=is_sleep_catalog, in_domain_sleep=in_domain_sleep,
        in_domain_audio=in_domain_audio, in_features_sleep=in_features_sleep,
        in_audio_sleep=in_audio_sleep, in_network_sleep=in_network_sleep,
        in_platform_sleep=in_platform_sleep,
        is_sleep_source_adapter=is_sleep_source_adapter,
        is_sidebar_overlay=is_sidebar_overlay, is_sleep_related=is_sleep_related,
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

        _scan_r1(src, violations)
        _scan_r2(src, violations)
        _scan_r3(src, violations)
        if src.in_features:
            _scan_r4(src, violations)
        _scan_r5(src, violations)
        _scan_r6(src, violations)
        _scan_r8(src, violations)
        _scan_r9(src, violations)
        _scan_r10(src, violations)

    _scan_r4_sidebar(sources, violations)
    _scan_r7(root, violations)
    _scan_r10_unique_entry(sources, violations)

    violations.sort(key=lambda item: (item.path, item.line))
    return ScanResult(violations, f"扫描 {len(files)} 个 Swift 文件")


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
