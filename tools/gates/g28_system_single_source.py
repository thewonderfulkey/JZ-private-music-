#!/usr/bin/env python3
"""G28 系统面单一源（FR-SYS-003/004/005；FR-APP-012；FR-MULTI-001/005；NFR-ARCH-001/002/005；v3-M8 S1；计划 §4）。

抓什么：主屏 Widget / 快捷指令 Intent / 深链 / 车载自动播放 / 无 App Group 这几条系统面上
「第二套入口、第二份池、第二个 Inbox、第二套 scheme、第二处挂载、App Group 共享容器」——
旧版系统面病根（Widget 自带 4 首池 + App Group 共享；Intent 里直接调播放器/开播放页；
Inbox/回调多处各写一份；scheme 在 Info.plist 与代码各写一份；`onOpenURL` 多处挂；
车机再写一套进度门槛/第二份当前曲记忆判断）：
  - R1 Intents 只经 Inbox：`*Intent*.swift`/`: AppIntent` 文件（含 `App/JZIntents.swift`）只许
    `import AppIntents/Foundation/JZCore`；`perform`（及 Intent 文件本身）不得出现
    `PlaybackEngine|QueueStarter|PlayerModel|RootViewModel|SearchModel|RecognizeModel|URLSession|
    FileManager|UserDefaults|AVAudioSession|UIApplication`；`openAppWhenRun` 必须为 `true`
    （白名单内的灵动岛后台动作 `RetryRecognitionIntent`/`CancelRecognitionIntent` 必须为 `false`
    且带 `LiveActivityIntent`，重试还要 `AudioRecordingIntent` 并只能用 `postAndWaitForHandling`）；
    `: AppIntent` 类型名只许 `PlayFavoritesIntent`/`StartRecognitionIntent`/`SearchMusicIntent`，
    且三个都必须在 `App/JZIntents.swift`；每个 Intent 的 `perform` 必须 `IntentInbox.shared.post(...)`，
    投递的 case 必须与类型匹配（playFavorites / startRecognition / search）；
  - R2 Inbox 唯一：`actor/class/struct/enum IntentInbox` 声明只许 `JZCore/IntentInbox.swift`；
    `IntentInbox` 只许出现在 5 个文件（`JZCore/IntentInbox.swift`、`App/JZIntents.swift`、
    `App/AppDelegate.swift`、`App/JZMusicApp.swift`、`JZFeatures/Shell/AppIntentRouter.swift`）；
    `takeAll(` 只许同 5 个文件；`post(` 调只许 `JZIntents.swift`/`AppDelegate.swift`/`JZMusicApp.swift`
    （`AppIntentRouter` 只 `takeAll`，不 post）；产品代码不得 `IntentInbox(` 自行构造；不得出现
    第二个 `*Inbox*` 类型；`IntentInbox.swift` 的 `static let shared` 同行必须有 `// singleton-ok`
    且理由含「唯一持有者」（G05 先拦裸单例，这里复核理由）；`AppDelegate` 通知点击只投
    `.openDownloads`（且必须有）；`AppIntentRouter` 必须 `takeAll(` 消费 Inbox；
  - R3 Widget 单池只依赖 JZCore：`ios-v3/Widget/**/*.swift` 只许 `import SwiftUI|WidgetKit|JZCore`；
    必须引用 `WidgetPolicies`、`AppLinkPolicy` 与 `WidgetPolicies.picks(`；不得出现
    `URLSession|FileManager|UserDefaults|application-groups|group.com.jz|UserDefaults(suiteName:`；
    不得出现 `DiscoverCatalog|hotSeedWords`；`WidgetSong(`/`WidgetSongGroup(` 构造只许
    `JZCore/Policies/WidgetPolicies.swift`（Widget 池必须定义在那里），`WidgetPolicies.groups`
    原始池只许 `WidgetPolicies.swift` 与 `ios-v3/Widget/**` 访问；Widget 内不得写死池内歌名、
    不得自持静态池数组（字符串数组 ≥3 项 / 二字符串元组 ≥2 个）；非 Widget 的非 demo 文件
    （demo = `Demo*.swift` / `AppContainer*.swift`，如 `AppContainer` 的 DemoMode 歌单与
    `DemoDownload` 夹具）不得出现 ≥5 个不同池内歌名字面量（复制池）；`project.pbxproj` 的
    Widget target 的 `packageProductDependencies` 只许 `JZCore`；
  - R4 无 App Group：`*.entitlements`、`App/Resources/Info.plist`、`Widget/Info.plist`、
    `project.pbxproj` 不得出现 `application-groups`/`com.apple.security.application-groups`/
    `group.com.jz`；`Sources`/`App`/`Widget` 不得 `UserDefaults(suiteName:`；非 Widget 的
    `Sources`/`App` 不得出现 `application-groups`/`group.com.jz`/`forSecurityApplicationGroupIdentifier`；
  - R5 scheme 单一源：`Info.plist` 用 `plistlib` 解析后 `CFBundleURLSchemes == ["jzmusic"]`；
    `JZCore/AppLink.swift` 含 `AppLinkPolicy` 且 `scheme = "jzmusic"`（读 Swift 常量，正则）；
    除 `AppLink.swift` 外 `Sources`/`App`/`Widget` 不得出现 `jzmusic://` 字面量（去注释查）；
    `onOpenURL` 只许 `JZFeatures/Shell/RootShellView.swift` 一处（别处出现、或同上挂两处都红）；
  - R6 Car 规则复用：`CarAudioRules`/`CarAudioAction` 声明（含 extension）只许
    `JZCore/Policies/CarAudioPolicies.swift`，且两者都在该文件；`CarAudioPolicies.swift` 必须复用
    `PlaybackMemoryRules.isRestorable(`（当前曲记忆唯一源）且不得自写 `>= 3`/`>= 8` 类恢复门槛；
    `CarAudioCoordinator` 声明只许 `JZDomain/Audio/CarAudioCoordinator.swift`，必须调
    `CarAudioRules.action(`，构造 `CarAudioCoordinator(` 只许 App 组合根（且 App 必须构造一次）；
    `CarAudioRouteMonitorLive` 声明只许 `JZAudio/AudioSessionObserver.swift`，构造只许 App 或该文件
    （且 App 必须构造一次）；`AVAudioSession` 仍只许 `JZAudio/AudioSessionLive.swift` 与
    `JZAudio/AudioSessionObserver.swift`（与 G27 R2 互补，单独跑 G28 也守得住）。

为什么编译器管不了：`struct X: AppIntent`、`IntentInbox.shared.post(...)`、`WidgetSong(...)`、
`UserDefaults(suiteName: "group.com.jz.x")`、`onOpenURL { ... }`、`CarAudioRules.action(...)`、
`AVAudioSession.sharedInstance()` 全是合法 Swift；编译器不问「Intent 有几条执行路径、Inbox 有几份、
Widget 池在谁手里、scheme 有几处真值源、深链有几个入口、车机阈值是不是第二套」。

结构解（M8-S1 计划 §0.1 K1–K10、§2、§4 G28）：
  - Intent 只把请求投进 `IntentInbox`（JZCore actor），`openAppWhenRun = true` 回前台；
    真正执行只在 `AppIntentRouter`（Features）经 `takeAll()` 消费，`RootShellView` 只挂一处 `onOpenURL`；
  - 深链唯一源 `AppLinkPolicy`（`JZCore/AppLink.swift`，scheme 常量 + URL 构造/解析）+ Info.plist 一份；
  - Widget 只读 `WidgetPolicies.picks`（池在 `JZCore/Policies/WidgetPolicies.swift`）+ `AppLinkPolicy.widgetURL`，
    Widget target 只依赖 JZCore，无 App Group；
  - 车机规则 `CarAudioRules`（JZCore）复用 `PlaybackMemoryRules.isRestorable`（当前曲记忆唯一源），
    `CarAudioCoordinator`（Domain）只做事件/执行，监听 `CarAudioRouteMonitorLive` 只读路由事件
    （`AudioSessionObserver.swift`），App 组合根唯一构造；不新增 `AVAudioSession` 文件/配置点。

可执行口径：扫描 `ios-v3/Packages/*/Sources/**/*.swift`、`ios-v3/App/**/*.swift`、
`ios-v3/Widget/**/*.swift`、`ios-v3/**/*.entitlements`、`ios-v3/App/Resources/Info.plist`、
`ios-v3/Widget/Info.plist`、`ios-v3/JZMusicHelper.xcodeproj/project.pbxproj`；Tests/UITests 不扫。
R1/R2/R3(import/禁词/池构造)/R5(`onOpenURL`/`jzmusic://` 字面量)/R6 判去注释后的代码（`jzmusic://`
与池歌名/数组读字符串字面量，注释不算）；R3 的 `DiscoverCatalog|hotSeedWords` 与 R4 的 Swift 禁词
判去注释但保留字符串（`group.com.jz` 常写在字符串里）；R4 的配置/工程文件按原文读；Info.plist 用
`plistlib` 解析；`project.pbxproj` 文本读。下列任一命中即红：

  R1（Intents 只经 Inbox）：
     - Intent 文件 = 文件名含 `Intent` 且声明了 `: AppIntent`，或文件名含 `Intents`（如 `JZIntents.swift`）；
     - Intent 文件只许 import `AppIntents` / `Foundation` / `JZCore`；
     - Intent 文件（含 `perform`）禁 `PlaybackEngine|QueueStarter|PlayerModel|RootViewModel|SearchModel|
       RecognizeModel|URLSession|FileManager|UserDefaults|AVAudioSession|UIApplication`（整词）；
     - 每个 `: AppIntent` 类型：`openAppWhenRun` 必须是 `= true`（或 `{ true }`）；缺/为 false 红；
       白名单内的灵动岛后台动作（`RetryRecognitionIntent`/`CancelRecognitionIntent`）反过来必须
       `= false` + 对应协议（重试 `LiveActivityIntent`+`AudioRecordingIntent`）且只能用
       `postAndWaitForHandling`；
       `perform` 必须出现 `IntentInbox.shared.post(`；投递 case 与类型匹配（见上）；缺 `perform` 红；
     - `: AppIntent` 类型名只许 3 个；不在 `App/JZIntents.swift` 的 `: AppIntent` 声明红；三个缺一红；
  R2（Inbox 唯一）：
     - `IntentInbox` 声明出 `JZCore/IntentInbox.swift` 红；`IntentInbox` 引用出 5 个允许文件红；
     - 第二个 `*Inbox*` 类型声明红；`IntentInbox(`/`IntentInbox.init(` 构造出 `IntentInbox.swift` 红；
     - `takeAll(` 出 5 个允许文件红；`post(` 调出 `JZIntents/AppDelegate/JZMusicApp`（及 `IntentInbox.swift` 内部）红；
       `AppIntentRouter` 出现 `post(` 调红；`AppIntentRouter` 缺 `takeAll(` 红；
     - `IntentInbox.swift` 的 `shared` 声明同行缺 `// singleton-ok` 或理由不含「唯一持有者」红；
     - `AppDelegate.swift` 必须 `IntentInbox.shared.post(.openDownloads)`，且其中 `post(` 参数只许 `.openDownloads`；
  R3（Widget 单池只依赖 JZCore）：
     - Widget 文件 import 非 `SwiftUI|WidgetKit|JZCore` 红；
     - Widget 文件出现 `URLSession|FileManager|UserDefaults|application-groups|group.com.jz` 红；
       `DiscoverCatalog|hotSeedWords` 红；
     - 全部被扫源码（Sources/App/Widget）里 `WidgetSong(`/`WidgetSongGroup(` 构造出 `WidgetPolicies.swift` 红；
       `WidgetPolicies.groups` 原始池出 `WidgetPolicies.swift`/`ios-v3/Widget/**` 红；
     - Widget 汇总必须引用 `WidgetPolicies`、`AppLinkPolicy`、`WidgetPolicies.picks(`；缺一红；
       `JZWidgets.swift` 缺失红；`WidgetPolicies.swift` 未定义 `WidgetSong(` 池红；
     - Widget 内出现池内歌名（任一）红；Widget 内字符串数组 ≥3 项 / 二字符串元组 ≥2 个红；
       非 Widget 的非 demo 文件（`Demo*.swift`/`AppContainer*.swift` 放行）出现 ≥5 个不同池内歌名
       字面量红（复制池）；
     - `project.pbxproj` 的 Widget target 缺 `JZCore`、或 `packageProductDependencies` 含非 `JZCore` 红；
  R4（无 App Group）：
     - `ios-v3/**/*.entitlements`、`App/Resources/Info.plist`、`Widget/Info.plist`、`project.pbxproj`
       出现 `com.apple.security.application-groups`/`application-groups`/`group.com.jz` 红；
     - 全部被扫 Swift（Sources/App/Widget）出现 `UserDefaults(suiteName:` 红；
     - 非 Widget 的 Sources/App 出现 `application-groups`/`group.com.jz`/`forSecurityApplicationGroupIdentifier` 红；
  R5（scheme 单一源）：
     - `Info.plist` 解析失败、缺 `CFBundleURLTypes`、或汇总 `CFBundleURLSchemes != ["jzmusic"]` 红；
     - `AppLink.swift` 缺 `AppLinkPolicy` 或 `scheme = "jzmusic"` 红（`scheme` 多值任一非 jzmusic 红）；
     - 除 `AppLink.swift` 外被扫 Swift 出现 `jzmusic://` 红；
     - `onOpenURL` 出 `RootShellView.swift` 红；`RootShellView.swift` 缺 `onOpenURL` 或出现 >1 次红；
  R6（Car 规则复用）：
     - `CarAudioRules`/`CarAudioAction` 声明/extension 出 `CarAudioPolicies.swift` 红；该文件缺任一或
       缺 `PlaybackMemoryRules.isRestorable(` 红；`CarAudio*` 文件出现 `>= 3`/`>= 8` 与 `<=`/`<`/`>`
       比较字面量阈值红；
     - `CarAudioCoordinator` 声明出 `JZDomain/Audio/CarAudioCoordinator.swift` 红；该文件缺声明或
       缺 `CarAudioRules.action(` 红；`CarAudioCoordinator(` 构造出 App 或该文件红；App 未构造红；
     - `CarAudioRouteMonitorLive` 声明出 `AudioSessionObserver.swift` 红；该文件缺声明红；
       构造出 App 或该文件红；App 未构造红；
     - `AVAudioSession` 出 `AudioSessionLive.swift`/`AudioSessionObserver.swift` 红。

允许（不红）：
  - 注释、块注释、多行字符串里的同形文本：R1/R2/R3(import/禁词/池构造)/R5(`onOpenURL`/`jzmusic://`)/
    R6 判去注释去字符串代码；当前 `Widget/JZWidgets.swift` 注释里的 `jzmusic://discover`、
    `App/JZMusicApp.swift` 注释里的 `onOpenURL`、`App/AppContainer.swift` 注释里的
    `CarAudioRouteMonitorLive`/`AVAudioSession` 都不红；
  - R5 `Info.plist` 的 `jzmusic`（不带 `://`）是 scheme 字符串，允许；`AppLink.swift` 可含 `jzmusic://`
    字面量，也允许用 `URLComponents` 不写字面量；`Widget` 的 `AppLinkPolicy.widgetURL` 合法；
  - `JZCore/IntentInbox.swift`：`IntentInbox` 声明、`static let shared`（同行 `static let shared` 的
    `// singleton-ok` 理由）、`post(`/`takeAll(` 定义与内部调用；`takeAll(` 在 5 个允许文件合法；
  - `App/JZIntents.swift`：`perform` 里 `IntentInbox.shared.post(...)`/
    `postAndWaitForHandling(...)`（灵动岛后台动作）、`trimmingCharacters(in:)`（Foundation）；
    `App/AppDelegate.swift`：`IntentInbox.shared.post(.openDownloads)`；
    `App/JZMusicApp.swift`：`#if DEBUG` 下 demo 钩子 `IntentInbox.shared.post(request)`；
    `JZFeatures/Shell/AppIntentRouter.swift`：`IntentInbox.shared.takeAll()` / `wakeups()`（不 post）；
  - `ios-v3/Widget/JZWidgets.swift`：只 import SwiftUI/WidgetKit/JZCore、`WidgetPolicies`/`AppLinkPolicy`、
    `WidgetPolicies.picks`、`WidgetPolicies.groupTitle`、`WidgetPolicies.nextRefresh`、`.widgetURL(...)`；
    `JZCore/Policies/WidgetPolicies.swift`：`WidgetSong(`/`WidgetSongGroup(` 池定义；
  - `ios-v3/App/**`：`AppContainer.swift` 构造 `CarAudioCoordinator(` 与 `CarAudioRouteMonitorLive(`；
    `CarAudioCoordinator.swift` 自身可构造/引用自己；`AudioSessionObserver.swift` 可含 `AVAudioSession`；
  - `ios-v3/UITests/**`、`**/Tests/**` 不扫描（`IntentInbox()` 新实例、`jzmusic://` 测试、AppIntent 替身、
    `CarAudioRules` 测试、`group.com.jz` 夹具均不红）。

逃逸：违规同一行写 `// gate-g28-ok`，标记后**必须写理由**（如 `// gate-g28-ok 验收探针，M8 收口删除`）；
必须与违规同一行（写上一行不算），只写标记不写理由不算，写在字符串/多行字符串/块注释里的同形文本不算
注释逃逸，其它闸的逃逸标记（`gate-g27-ok`/`gate-g26-ok` 等）不放行 G28。关键恒量（R1 Intent 直连、
R4 App Group、R5 scheme/onOpenURL）原则上不求逃逸：若确需 `gate-g28-ok`，理由里写清验收项与删除时间，
评审按「关键恒量」从严。文件级规则（缺文件/缺 token/缺引用、R3 pbxproj、R4 配置/工程文件）没有同行
Swift 注释，**不可逃逸**（要改就改结构或改闸+考试）；R1/R2/R6 的文件级缺失/缺内容报在期望文件第 1 行
（文件存在时可按行 1 逃逸；文件不存在时不可逃逸）。

不查什么（已知限制）：
  - 文本级，不是语义：`typealias P = PlaybackEngine; P(...)`、把 Intent 执行逻辑塞进 `@Parameter`
    以外的 helper 再按字符串/别名调、用 `@_exported`/包装类型改名换壳抓不到；`IntentInbox.shared`
    赋给别名后在 `AppIntentRouter` 里调 `alias.post(` 会被 `post(` 规则抓到（5 个 Inbox 文件里任何
    `.post(` 都算），但把请求交给别的自定义队列类型（名字不含 `Inbox`）抓不到（靠 R2 引用限制 + 评审）；
  - R1 禁词只认 11 个整词，不查 `AppIntentRouter` 之外的新路由服务/`NotificationCenter` 广播；
    `openAppWhenRun` 只认 `= true`/`{ true }` 两种写法（`return true` 已支持，其它计算属性写法抓不到）；
  - R3 池复制按「非 Widget 非 demo 文件 ≥5 个池内歌名」与 `WidgetSong(`/`WidgetSongGroup(`/
    `WidgetPolicies.groups` 落点判：把池改成别的歌名复制到 App/Domain 抓不到（`WidgetSong(` 仍会红）；
    demo 文件（`Demo*.swift`/`AppContainer*.swift`）里的 demo 歌名（如 `AppContainer.DemoMode` 的
    晴天/稻香/七里香、`DemoDownload` 夹具）放行，不因 3 首 demo 歌名误红；Widget 自持数组只认
    「≥3 字符串 / ≥2 二字符串元组」，用 enum case / 多行字符串 / 拼接规避抓不到；
    `DiscoverCatalog|hotSeedWords` 只是复核 G22 口径（G22 不扫 Widget），不是第二套发现规则；
  - R4 只认 `UserDefaults(suiteName:`（含空格/换行）与四个 group 词根；`suiteName` 常量拼接、
    `FileManager.containerURL(forSecurityApplicationGroupIdentifier:)` 已在非 Widget 源码禁
    `forSecurityApplicationGroupIdentifier`，但改名包装抓不到；Info.plist/entitlements 用 `plistlib`
    只解析 scheme，不解析 entitlements 语义（按文本查 group 词根）；
  - R5 `scheme = "jzmusic"` 只认 `=` 或 `{ "..." }` 赋值形态；`scheme` 写成 `String("jzmu" + "sic")`
    或从 Info.plist 反读抓不到；`onOpenURL` 只认整词，`openURL`/`scene(_:openURLContexts:)` 不在此条；
    `onOpenURL` 写成 `onOpenURL(perform:)` 外的修饰符别名抓不到；
  - R6 阈值只认比较字面量 `>=3/8` 等形态；`TimeInterval(3)`/`let three = 3` 抓不到（G01 管数字
    赋值，`PlaybackMemoryRules.isRestorable` 引用条兜底「必须复用」）；`CarAudio*` 文件按文件名
    含 `CarAudio` 或两个约定文件判，改名抓不到；
  - R6 `AVAudioSession` 与 G27 R2 有意重叠（单独跑 G28 也能守车机会话）；若用 `// gate-g27-ok` 放行
    `AVAudioSession` 而没标 `gate-g28-ok`，G28 仍红（两闸各自独立）；
  - raw string（`#"..."#`）与正则字面量不做完整 Swift 词法（同 `gate_util` 口径）；闸只认文本，不区分
    `#if DEBUG` / Release 分支（与 G22/G23/G24/G25/G26/G27 同口径）；R3 的 `JZ_DEMO*` demo 词根由
    G22 R5（产品 Sources）+ 本闸 R2（App 白名单）组合守，G28 不重复设规则；
  - `ios-v3` 存在但缺 `App/Resources/Info.plist`、`Widget/Info.plist`、`project.pbxproj` 时闸**无法执行**
    （exit 2，不静默绿）；缺 Swift 锚点文件（IntentInbox/AppLink/WidgetPolicies/AppIntentRouter/
    RootShellView/CarAudioPolicies/CarAudioCoordinator/JZIntents/AppDelegate/AudioSessionObserver）
    或 Widget 主文件时红（exit 1，报在期望路径第 1 行）；完全没有 `ios-v3/` 的空仓返回绿
    （「扫描 0 个 Swift 文件」），`--root` 不存在 exit 2；R7（iPad 外壳）本轮不做，片 2 再加。

用法：python tools/gates/g28_system_single_source.py --root <repo>
退出码 0 = 绿，1 = 红，2 = 闸无法执行（根不存在 / ios-v3 缺必需 plist 或工程文件）。
"""
from __future__ import annotations

import plistlib
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path

from gate_util import (
    GateError,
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

GATE_ID = "G28"
TITLE = "系统面单一源"
# 逃逸标记必须与违规同一行，且标记后要写理由（空理由不算逃逸）。
ESCAPE = re.compile(r"//\s*gate-g28-ok(?![A-Za-z0-9_-])(.*)$")
ESCAPE_SINGLETON = re.compile(r"//\s*singleton-ok(.*)$")

SWIFT_GLOBS = ("ios-v3/Packages/*/Sources", "ios-v3/App", "ios-v3/Widget")

CORE = "ios-v3/Packages/JZCoreKit/Sources/JZCore"
CORE_POLICIES = f"{CORE}/Policies"
DOMAIN = "ios-v3/Packages/JZCoreKit/Sources/JZDomain"
FEATURES = "ios-v3/Packages/JZMusicUI/Sources/JZFeatures"
AUDIO = "ios-v3/Packages/JZMusicAdapters/Sources/JZAudio"

INTENTS_FILE = "ios-v3/App/JZIntents.swift"
INBOX_FILE = f"{CORE}/IntentInbox.swift"
APPLINK_FILE = f"{CORE}/AppLink.swift"
WIDGET_POLICIES_FILE = f"{CORE_POLICIES}/WidgetPolicies.swift"
CAR_POLICIES_FILE = f"{CORE_POLICIES}/CarAudioPolicies.swift"
CAR_COORDINATOR_FILE = f"{DOMAIN}/Audio/CarAudioCoordinator.swift"
ROUTER_FILE = f"{FEATURES}/Shell/AppIntentRouter.swift"
ROOTSHELL_FILE = f"{FEATURES}/Shell/RootShellView.swift"
WIDGET_MAIN_FILE = "ios-v3/Widget/JZWidgets.swift"
APP_DELEGATE_FILE = "ios-v3/App/AppDelegate.swift"
APP_ENTRY_FILE = "ios-v3/App/JZMusicApp.swift"
APP_CONTAINER_FILE = "ios-v3/App/AppContainer.swift"
AUDIO_SESSION_LIVE_FILE = f"{AUDIO}/AudioSessionLive.swift"
AUDIO_OBSERVER_FILE = f"{AUDIO}/AudioSessionObserver.swift"
APP_INFO_PLIST = "ios-v3/App/Resources/Info.plist"
WIDGET_INFO_PLIST = "ios-v3/Widget/Info.plist"
PBXPROJ = "ios-v3/JZMusicHelper.xcodeproj/project.pbxproj"
APP_PREFIX = "ios-v3/App/"
WIDGET_PREFIX = "ios-v3/Widget/"

# 必需的非 Swift 文件：缺一个就 exit 2（不静默绿）。
REQUIRED_FILES = (APP_INFO_PLIST, WIDGET_INFO_PLIST, PBXPROJ)

# 必需 Swift 锚点（缺文件 → 期望路径第 1 行红；Widget 主文件在 R3 单独报）。
REQUIRED_SWIFT = (
    (INTENTS_FILE, "G28 R1：缺少 App/JZIntents.swift（3 个 AppIntent 的唯一落点）"),
    (INBOX_FILE, "G28 R2：缺少 JZCore/IntentInbox.swift（IntentInbox 唯一声明处）"),
    (APPLINK_FILE, "G28 R5：缺少 JZCore/AppLink.swift（scheme / 深链唯一源）"),
    (WIDGET_POLICIES_FILE, "G28 R3：缺少 JZCore/Policies/WidgetPolicies.swift（Widget 静态池唯一源）"),
    (ROUTER_FILE, "G28 R2：缺少 JZFeatures/Shell/AppIntentRouter.swift（Inbox 唯一消费 / 路由）"),
    (ROOTSHELL_FILE, "G28 R5：缺少 JZFeatures/Shell/RootShellView.swift（onOpenURL 唯一挂载点）"),
    (CAR_POLICIES_FILE, "G28 R6：缺少 JZCore/Policies/CarAudioPolicies.swift（车机规则唯一源）"),
    (CAR_COORDINATOR_FILE, "G28 R6：缺少 JZDomain/Audio/CarAudioCoordinator.swift（车机协调器）"),
    (APP_DELEGATE_FILE, "G28 R2：缺少 App/AppDelegate.swift（通知点击 → openDownloads 投递点）"),
    (AUDIO_OBSERVER_FILE, "G28 R6：缺少 JZAudio/AudioSessionObserver.swift（CarAudioRouteMonitorLive 唯一落点）"),
)

# ── R1：Intents 只经 Inbox ────────────────────────────────────────────────────
APPINTENT_NAMES = ("PlayFavoritesIntent", "StartRecognitionIntent", "RetryRecognitionIntent",
                   "CancelRecognitionIntent", "PlayRecognizedIntent",
                   "ToggleRecognizedFavoriteIntent", "SearchMusicIntent")
EXPECTED_POST = {
    "PlayFavoritesIntent": ".playFavorites",
    "StartRecognitionIntent": ".startRecognition",
    "RetryRecognitionIntent": ".retryRecognition",
    "CancelRecognitionIntent": ".cancelRecognition",
    "PlayRecognizedIntent": ".playRecognized",
    "ToggleRecognizedFavoriteIntent": ".toggleRecognizedFavorite",
    "SearchMusicIntent": ".search",
}
# T109/T110/T113/T131：小卡后台动作 = 「重试」（失败/没听出后 45 秒重试窗口内，复用保活会话）
# 与「取消识别」，必须 openAppWhenRun = false + LiveActivityIntent；重试还要 AudioRecordingIntent
# （后台用麦克风）。其余快捷指令/结果动作必须 openAppWhenRun = true。
# 为什么重试可以回后台：T113 真机结论（iOS 不允许被小卡唤醒后在后台从零启动录音，r65：
# recognize.capture.live:engine → 没采到声音）仍成立；T131 R1 改为失败/没听出后把音频会话 +
# 采集引擎保活 45 秒，后台重试复用已激活会话（不 beginSession、不重启引擎），窗口外灵动岛已收起。
LIVE_ACTIVITY_INTENTS = {
    "RetryRecognitionIntent": ("LiveActivityIntent", "AudioRecordingIntent"),
    "CancelRecognitionIntent": ("LiveActivityIntent",),
}
INTENT_ALLOWED_IMPORTS = {"AppIntents", "Foundation", "JZCore"}
INTENT_BANNED = re.compile(
    r"\b(?:PlaybackEngine|QueueStarter|PlayerModel|RootViewModel|SearchModel|RecognizeModel"
    r"|URLSession|FileManager|UserDefaults|AVAudioSession|UIApplication)\b"
)
IMPORT_RE = re.compile(
    r"^[ \t]*(?:@testable[ \t]+)?import[ \t]+"
    r"(?:(?:typealias|struct|class|enum|protocol|let|var|func)[ \t]+)?"
    r"([A-Za-z_][A-Za-z0-9_.]*)",
    re.M,
)
OPEN_APP_WHEN_RUN = re.compile(
    r"\bopenAppWhenRun\b(?:\s*:\s*Bool\s*)?"
    r"(?:\s*=\s*(?P<assign>true|false)\b|\s*\{\s*(?:return\s+)?(?P<computed>true|false)\s*\})"
)
INTENT_POST = re.compile(
    r"\bIntentInbox\s*\.\s*shared\s*\.\s*(?P<method>postAndWaitForHandling|post)\s*\(")
PERFORM_DECL = re.compile(r"\bfunc\s+perform\s*\(")

# ── R2：Inbox 唯一 ────────────────────────────────────────────────────────────
INBOX_FILES = {
    INBOX_FILE,
    INTENTS_FILE,
    APP_DELEGATE_FILE,
    APP_ENTRY_FILE,
    ROUTER_FILE,
}
POST_FILES = {INTENTS_FILE, APP_DELEGATE_FILE, APP_ENTRY_FILE}
TAKEALL_FILES = INBOX_FILES

INBOX_DECL = re.compile(r"\b(?:actor|class|struct|enum)\s+IntentInbox\b")
INBOX_REF = re.compile(r"\bIntentInbox\b")
INBOX_CTOR = re.compile(r"\bIntentInbox\s*(?:\.\s*init\s*)?\(")
SECOND_INBOX = re.compile(r"\b(?:actor|class|struct|enum)\s+([A-Za-z_][A-Za-z0-9_]*Inbox[A-Za-z0-9_]*)\b")
SHARED_DECL = re.compile(r"\b(?:static|class)\s+(?:private\s*\(\s*set\s*\)\s*)?(?:let|var)\s+shared\b")
TAKEALL_CALL = re.compile(r"\btakeAll\s*\(")
DOT_POST_CALL = re.compile(r"\.\s*post\s*\(")

# ── R3：Widget 单池只依赖 JZCore ──────────────────────────────────────────────
WIDGET_ALLOWED_IMPORTS = {"SwiftUI", "WidgetKit", "JZCore", "ActivityKit", "AppIntents"}
WIDGET_BANNED_CODE = re.compile(r"\b(?:URLSession|FileManager|UserDefaults)\b")
WIDGET_BANNED_DISCOVER = re.compile(r"\b(?:DiscoverCatalog|hotSeedWords)\b")
GROUP_TOKENS = re.compile(
    r"com\.apple\.security\.application-groups|application-groups|group\.com\.jz"
)
WIDGET_POOL_CTORS = re.compile(
    r"\b(?:WidgetSong|WidgetSongGroup)\s*(?:\.\s*init\s*)?\("
)
WIDGET_POOL_HINT = re.compile(r"\bWidgetSong\s*\(")
WIDGET_PICKS = re.compile(r"\bWidgetPolicies\s*\.\s*picks\s*\(")
WIDGET_GROUPS_REF = re.compile(r"\bWidgetPolicies\s*\.\s*groups\b")
WIDGET_TUPLE = re.compile(r'\(\s*"[^"\n]*"\s*,\s*"[^"\n]*"\s*\)')
# 非 Widget 文件复制池的阈值：demo 歌单里出现 2–4 首池内歌名是常态（AppContainer.DemoMode /
# DemoDownload 夹具），≥5 首才判「复制池」；demo 文件（Demo*.swift / AppContainer*.swift）直接放行。
POOL_COPY_THRESHOLD = 5


def _is_demo_like(base: str) -> bool:
    return base.startswith("Demo") or base.startswith("AppContainer")

# ── R4：无 App Group ──────────────────────────────────────────────────────────
SUITE_NAME = re.compile(r"\bUserDefaults\s*\(\s*suiteName\s*:")
GROUP_SWIFT_TOKENS = re.compile(
    r"com\.apple\.security\.application-groups|application-groups|group\.com\.jz"
    r"|forSecurityApplicationGroupIdentifier"
)

# ── R5：scheme 单一源 ─────────────────────────────────────────────────────────
SCHEME_CONST = re.compile(
    r"\bscheme\s*(?::\s*String\s*)?(?:=\s*\"([^\"]*)\"|\{\s*\"([^\"]*)\"\s*\})"
)
JZMUSIC_URL = re.compile(r"jzmusic://")
ON_OPEN_URL = re.compile(r"\bonOpenURL\b")

# ── R6：Car 规则复用 ──────────────────────────────────────────────────────────
CAR_DECL = re.compile(r"\b(?:actor|class|struct|enum|extension)\s+(CarAudioRules|CarAudioAction)\b")
CAR_RULES_DECL = re.compile(r"\b(?:actor|class|struct|enum)\s+CarAudioRules\b")
CAR_ACTION_DECL = re.compile(r"\b(?:actor|class|struct|enum)\s+CarAudioAction\b")
CAR_COORD_DECL = re.compile(r"\b(?:actor|class|struct|enum)\s+CarAudioCoordinator\b")
CAR_COORD_CTOR = re.compile(r"\bCarAudioCoordinator\s*(?:\.\s*init\s*)?\(")
CAR_RULES_ACTION = re.compile(r"\bCarAudioRules\s*\.\s*action\s*\(")
CAR_RESTORE = re.compile(r"\bPlaybackMemoryRules\s*\.\s*isRestorable\s*\(")
CAR_THRESHOLD = re.compile(
    r"(?:>=|<=|>|<)\s*(?:3|8)(?:\.0+)?\b|(?<![A-Za-z0-9_])(?:3|8)(?:\.0+)?\s*(?:>=|<=|>|<)"
)
CAR_MONITOR_DECL = re.compile(r"\b(?:actor|class|struct|enum|extension)\s+CarAudioRouteMonitorLive\b")
CAR_MONITOR_CTOR = re.compile(r"\bCarAudioRouteMonitorLive\s*(?:\.\s*init\s*)?\(")
AUDIO_SESSION = re.compile(r"\bAVAudioSession\b")

# ── 类型声明解析 ──────────────────────────────────────────────────────────────
_DECL_RE = re.compile(r"\b(actor|class|struct|enum|extension)\s+([A-Za-z_][A-Za-z0-9_]*)")
_DECL_SKIP = {"func", "var", "let", "subscript", "init", "deinit", "typealias", "associatedtype"}
_WHERE_RE = re.compile(r"\bwhere\b")


@dataclass(frozen=True)
class _TypeDecl:
    kind: str
    name: str
    line: int
    start: int
    inherits: tuple[tuple[str, int], ...]
    body_start: int
    body_end: int


@dataclass
class _Source:
    rel: str
    base: str
    raw: str
    tails: list[str]
    code: str
    commentless: str
    decls: list[_TypeDecl] = field(default_factory=list)


# ---------------------------------------------------------------------------
# 公共：逃逸、类型声明、括号/参数、数组
# ---------------------------------------------------------------------------

def _escaped(tails: list[str], line: int) -> bool:
    """同行 `// gate-g28-ok` 且后面有理由才算逃逸；裸标记、上一行、字符串里的同形文本都不算。"""
    tail = tails[line - 1] if 0 <= line - 1 < len(tails) else ""
    match = ESCAPE.search(tail)
    return match is not None and bool(match.group(1).strip())


def _report(violations: list[Violation], tails: list[str], rel: str, code: str,
            index: int, message: str) -> None:
    line = line_of(code, index)
    if _escaped(tails, line):
        return
    violations.append(Violation(path=rel, line=line, rule=GATE_ID, message=message))


def _report_line(violations: list[Violation], tails: list[str], rel: str, line: int,
                 message: str) -> None:
    if _escaped(tails, line):
        return
    violations.append(Violation(path=rel, line=line, rule=GATE_ID, message=message))


def _file_hit(violations: list[Violation], rel: str, line: int, message: str) -> None:
    """文件级/配置级规则：无同行 Swift 注释，不可逃逸。"""
    violations.append(Violation(path=rel, line=line, rule=GATE_ID, message=message))


def _brace_end(code: str, brace: int) -> int:
    depth = 0
    for index in range(brace, len(code)):
        char = code[index]
        if char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return index
    return len(code) - 1


def _type_decls(code: str) -> list[_TypeDecl]:
    """列出 actor/class/struct/enum/extension 的类型名、继承列表（含 token 偏移）与类型体范围。"""
    results: list[_TypeDecl] = []
    for match in _DECL_RE.finditer(code):
        kind, name = match.group(1), match.group(2)
        if name in _DECL_SKIP:
            continue
        index = match.end()
        length = len(code)
        angle = 0
        seen_where = False
        inherit_start: int | None = None
        inherit_end: int | None = None
        brace: int | None = None
        while index < length:
            char = code[index]
            if angle == 0 and _WHERE_RE.match(code, index):
                seen_where = True
                if inherit_start is not None and inherit_end is None:
                    inherit_end = index
                index += 5
                continue
            if char == "<":
                angle += 1
            elif char == ">" and angle > 0:
                angle -= 1
            elif char == ":" and angle == 0 and inherit_start is None and not seen_where:
                inherit_start = index + 1
            elif char == "{" and angle == 0:
                brace = index
                break
            index += 1
        if brace is None:
            continue
        if inherit_start is not None and inherit_end is None:
            inherit_end = brace
        inherits: list[tuple[str, int]] = []
        if inherit_start is not None and inherit_end is not None and inherit_end > inherit_start:
            segment = code[inherit_start:inherit_end]
            depth = 0
            seg_start = 0
            for offset, char in enumerate(segment + ","):
                if char in "<([":
                    depth += 1
                elif char in ">)]":
                    depth = max(0, depth - 1)
                elif char == "," and depth == 0:
                    piece = segment[seg_start:offset]
                    found = re.search(
                        r"(?:@[A-Za-z_][A-Za-z0-9_]*(?:\([^)]*\))?\s+)*"
                        r"([A-Za-z_][A-Za-z0-9_]*)",
                        piece,
                    )
                    if found:
                        token = found.group(1)
                        if token not in {"some", "any"}:
                            inherits.append((token, inherit_start + seg_start + found.start(1)))
                    seg_start = offset + 1
        results.append(_TypeDecl(
            kind=kind, name=name, line=line_of(code, match.start()), start=match.start(),
            inherits=tuple(inherits), body_start=brace, body_end=_brace_end(code, brace),
        ))
    return results


def _paren_args(text: str, open_paren: int) -> tuple[str, int]:
    """从 text[open_paren] == '(' 起取括号内文本与闭括号下标（字符串原样保留，不做转义细分）。"""
    depth = 0
    index = open_paren
    in_string = False
    length = len(text)
    while index < length:
        char = text[index]
        if in_string:
            if char == "\\" and index + 1 < length:
                index += 2
                continue
            if char == '"':
                in_string = False
            index += 1
            continue
        if char == '"':
            in_string = True
        elif char == "(":
            depth += 1
        elif char == ")":
            depth -= 1
            if depth == 0:
                return text[open_paren + 1:index], index
        index += 1
    return text[open_paren + 1:], length - 1


def _string_arrays(text: str) -> list[tuple[int, int]]:
    """返回 `[ ... ]` 数组字面量里直接含 ≥3 个字符串字面量的 (offset, 字符串数)（嵌套数组各算各的）。"""
    results: list[tuple[int, int]] = []
    stack: list[list[int]] = []  # [start, string_count, has_nested_array]
    index = 0
    length = len(text)
    while index < length:
        char = text[index]
        if char == '"':
            cursor = index + 1
            while cursor < length:
                if text[cursor] == "\\" and cursor + 1 < length:
                    cursor += 2
                    continue
                if text[cursor] == '"':
                    break
                cursor += 1
            if stack and not stack[-1][2]:
                stack[-1][1] += 1
            index = cursor + 1
            continue
        if char == "[":
            if stack:
                stack[-1][2] = 1
            stack.append([index, 0, 0])
            index += 1
            continue
        if char == "]" and stack:
            start, count, nested = stack.pop()
            if not nested and count >= 3:
                results.append((start, count))
            index += 1
            continue
        index += 1
    return results


def _pool_songs(commentless: str) -> tuple[list[str], list[str]]:
    """从 WidgetPolicies 源码里抽出 `WidgetSong(title: "…", artist: "…")` 的标题/歌手字面量。"""
    titles: list[str] = []
    artists: list[str] = []
    for match in WIDGET_POOL_HINT.finditer(commentless):
        open_paren = match.end() - 1
        args, _close = _paren_args(commentless, open_paren)
        title = re.search(r'title\s*:\s*"([^"]*)"', args)
        artist = re.search(r'artist\s*:\s*"([^"]*)"', args)
        if title and title.group(1):
            titles.append(title.group(1))
        if artist and artist.group(1):
            artists.append(artist.group(1))
    return titles, artists


def _line_at(text: str, index: int) -> int:
    return text.count("\n", 0, index) + 1


# ---------------------------------------------------------------------------
# R1：Intents 只经 Inbox
# ---------------------------------------------------------------------------

def _is_intent_source(src: _Source) -> bool:
    if "Intents" in src.base:
        return True
    if "Intent" not in src.base:
        return False
    return any(
        token == "AppIntent"
        for decl in src.decls
        for token, _offset in decl.inherits
    )


def _perform_body(src: _Source, decl: _TypeDecl) -> tuple[int, int, int] | None:
    """返回 (func 关键字 offset, 函数体起, 函数体止)；没有 perform 返回 None。"""
    body = src.code[decl.body_start:decl.body_end + 1]
    match = PERFORM_DECL.search(body)
    if not match:
        return None
    func_offset = decl.body_start + match.start()
    brace = src.code.find("{", decl.body_start + match.end())
    if brace < 0 or brace > decl.body_end:
        return None
    return func_offset, brace, _brace_end(src.code, brace)


def _scan_r1(sources: list[_Source], by_rel: dict[str, _Source],
             violations: list[Violation]) -> None:
    declared_in_intents: dict[str, list[str]] = {}
    for src in sources:
        appintent_decls = [
            decl for decl in src.decls
            if any(token == "AppIntent" for token, _offset in decl.inherits)
        ]
        is_intent = _is_intent_source(src) or bool(appintent_decls)
        if not is_intent:
            continue
        declared_in_intents[src.rel] = [decl.name for decl in appintent_decls]

        # 文件命名：`: AppIntent` 只许落在文件名含 Intent 的 *Intent*.swift / *Intents*.swift。
        if appintent_decls and "Intent" not in src.base:
            _report(violations, src.tails, src.rel, src.code, appintent_decls[0].start,
                    "AppIntent 类型只许定义在文件名含 `Intent` 的 *Intent*.swift（或 *Intents*.swift）"
                    "里（G28 R1：App/JZIntents.swift 是 7 个 Intent 的唯一落点）")

        # 导入白名单：Intent 只 import AppIntents / Foundation / JZCore。
        for match in IMPORT_RE.finditer(src.code):
            module = match.group(1).split(".")[0]
            if module not in INTENT_ALLOWED_IMPORTS:
                _report(violations, src.tails, src.rel, src.code, match.start(),
                        f"Intent 文件不得 `import {module}` —— 只许 `AppIntents` / `Foundation` / "
                        "`JZCore`（G28 R1：Intent 只投 Inbox，不碰播放器/模型/路由/网络/文件）")

        # 禁词：Intent 文件（含 perform）不得直接触达任何执行层/系统 API。
        for match in INTENT_BANNED.finditer(src.code):
            token = match.group(0)
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    f"Intent 文件不得出现 `{token}` —— Intent 只许 `IntentInbox.shared.post(...)`，"
                    "执行由 AppIntentRouter 回前台统一做（G28 R1；禁直连播放器/模型/路由/网络/文件/会话）")

        # 每个 AppIntent 类型：openAppWhenRun（快捷指令 true / 小卡重试 false）、perform 只 post、白名单。
        appintent_spans = [(decl.body_start, decl.body_end) for decl in appintent_decls]
        handled_open_lines: set[int] = set()
        for decl in appintent_decls:
            if decl.name not in APPINTENT_NAMES:
                _report(violations, src.tails, src.rel, src.code, decl.start,
                        f"`{decl.name}: AppIntent` 不在白名单 —— 只许 "
                        f"{' / '.join(APPINTENT_NAMES)}；新增 Intent 必须同步改 G28 白名单 + 考试"
                        "（计划 §2.5 / §4 R1）")
            body = src.code[decl.body_start:decl.body_end + 1]
            open_matches = list(OPEN_APP_WHEN_RUN.finditer(body))
            false_matches = [
                m for m in open_matches
                if (m.group("assign") or m.group("computed")) == "false"
            ]
            live_protocols = LIVE_ACTIVITY_INTENTS.get(decl.name)
            if live_protocols is not None:
                inherited = {token for token, _offset in decl.inherits}
                for required in live_protocols:
                    if required not in inherited:
                        _report(violations, src.tails, src.rel, src.code, decl.start,
                                f"`{decl.name}` 必须同时采用 `{required}` —— 小卡后台动作要在后台"
                                "运行 App 进程并允许后台麦克风（G28 R1 / T109 / T110）")
                for m in open_matches:
                    if (m.group("assign") or m.group("computed")) != "false":
                        _report(violations, src.tails, src.rel, src.code,
                                decl.body_start + m.start(),
                                "小卡后台动作 `openAppWhenRun` 必须为 `false` —— 点小卡按钮"
                                "不弹回 App（G28 R1 / T109 / T110）")
                if not false_matches:
                    _report(violations, src.tails, src.rel, src.code, decl.start,
                            f"`{decl.name}` 缺 `openAppWhenRun = false`（小卡后台动作必须后台运行；"
                            "G28 R1 / T109 / T110）")
            elif false_matches:
                for m in false_matches:
                    _report(violations, src.tails, src.rel, src.code,
                            decl.body_start + m.start(),
                            "`openAppWhenRun` 必须为 `true` —— 否则系统不会把 App 带到前台，"
                            "IntentInbox 里的请求没人消费（G28 R1 / K5）")
            elif not open_matches:
                _report(violations, src.tails, src.rel, src.code, decl.start,
                        f"`{decl.name}` 缺 `openAppWhenRun = true`（允许 "
                        "`static var openAppWhenRun: Bool = true` / `static let ... = true`；G28 R1）")
            for m in open_matches:
                handled_open_lines.add(line_of(src.code, decl.body_start + m.start()))

            found_perform = _perform_body(src, decl)
            if found_perform is None:
                _report(violations, src.tails, src.rel, src.code, decl.start,
                        f"`{decl.name}` 缺 `perform()` —— 7 个 Intent 必须各自只投一次 Inbox（G28 R1）")
                continue
            func_offset, body_start, body_end = found_perform
            perform = src.code[body_start:body_end + 1]
            post_matches = list(INTENT_POST.finditer(perform))
            if not post_matches:
                _report(violations, src.tails, src.rel, src.code, func_offset,
                        f"`{decl.name}.perform` 未调用 `IntentInbox.shared.post(...)` / "
                        "`postAndWaitForHandling(...)` —— Intent 只经 Inbox（G28 R1 / K4 / K5）")
                continue
            expected = EXPECTED_POST.get(decl.name)
            needs_wait = decl.name in LIVE_ACTIVITY_INTENTS
            for post in post_matches:
                method = post.group("method")
                open_paren = body_start + post.end() - 1
                args, _close = _paren_args(src.code, open_paren)
                argument = args.strip()
                if expected is not None and not argument.startswith(expected):
                    _report(violations, src.tails, src.rel, src.code,
                            body_start + post.start(),
                            f"`{decl.name}` 投递 `{argument or '（空）'}` 与类型不匹配 —— "
                            f"期望 `{expected}...`（G28 R1 / K5 一一对应）")
                if needs_wait and method != "postAndWaitForHandling":
                    _report(violations, src.tails, src.rel, src.code,
                            body_start + post.start(),
                            f"后台小卡 Intent `{decl.name}.perform` 必须用 "
                            "`IntentInbox.shared.postAndWaitForHandling(...)` —— "
                            "`openAppWhenRun = false` 的 Intent 返回后系统会挂起 App，"
                            "不等处理完音频会话来不及激活（T109/T110 真机 r63）")
                if not needs_wait and method == "postAndWaitForHandling":
                    _report(violations, src.tails, src.rel, src.code,
                            body_start + post.start(),
                            f"前台 Intent `{decl.name}.perform` 只能用 `IntentInbox.shared.post(...)` —— "
                            "postAndWaitForHandling 只留给 openAppWhenRun = false 的后台小卡 Intent")

        # 类型体之外的 openAppWhenRun = false 也要抓（例如挂到 helper 上）。
        for match in OPEN_APP_WHEN_RUN.finditer(src.code):
            line = line_of(src.code, match.start())
            if line in handled_open_lines:
                continue
            if (match.group("assign") or match.group("computed")) == "false":
                _report(violations, src.tails, src.rel, src.code, match.start(),
                        "`openAppWhenRun` 必须为 `true`（G28 R1）")

    # 7 个 Intent 类型必须都在 App/JZIntents.swift。
    intents_src = by_rel.get(INTENTS_FILE)
    if intents_src is not None:
        names = set(declared_in_intents.get(INTENTS_FILE, []))
        for expected_name in APPINTENT_NAMES:
            if expected_name not in names:
                _report_line(violations, intents_src.tails, INTENTS_FILE, 1,
                             f"App/JZIntents.swift 缺 `{expected_name}: AppIntent` —— "
                             "播放我的收藏 / 听歌识曲 / 小卡重试 / 小卡取消 / 结果播放 / "
                             "结果收藏 / 搜索歌曲 7 个 Intent 统一落此文件"
                             "（计划 §2.5 / §4 R1；新增/删减须改 G28 白名单 + 考试）")


# ---------------------------------------------------------------------------
# R2：Inbox 唯一
# ---------------------------------------------------------------------------

def _scan_r2(sources: list[_Source], by_rel: dict[str, _Source],
             violations: list[Violation]) -> None:
    for src in sources:
        decl_spans = [m.span() for m in INBOX_DECL.finditer(src.code)]

        # IntentInbox 引用只许 5 个文件（注释/字符串里的不算）。
        for match in INBOX_REF.finditer(src.code):
            if src.rel in INBOX_FILES:
                continue
            if any(start <= match.start() < end for start, end in decl_spans):
                # 第二处 IntentInbox 声明由下面的声明规则报，不重复。
                continue
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    "`IntentInbox` 只许出现在 `JZCore/IntentInbox.swift`、`App/JZIntents.swift`、"
                    "`App/AppDelegate.swift`、`App/JZMusicApp.swift`、`JZFeatures/Shell/AppIntentRouter.swift`"
                    " —— 其它文件不得直接拿 Inbox，回前台路由只经 AppIntentRouter（G28 R2 / K4）")

        # 声明只许在 JZCore/IntentInbox.swift。
        for match in INBOX_DECL.finditer(src.code):
            if src.rel == INBOX_FILE:
                continue
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    "`IntentInbox` 声明只许在 `JZCore/IntentInbox.swift` —— 不得另建第二个 Inbox"
                    "（G28 R2 / NFR-ARCH-001）")

        # 第二 inbox 类型（名字带 Inbox 的非 IntentInbox 类型）。
        for match in SECOND_INBOX.finditer(src.code):
            name = match.group(1)
            if name == "IntentInbox":
                continue
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    f"出现第二个 Inbox 类型 `{name}` —— Inbox 只许 `IntentInbox`（JZCore/IntentInbox.swift）；"
                    "别用新队列/新 actor 绕过唯一信箱（G28 R2）")

        # 产品代码不得自行构造 IntentInbox()（测试新实例在 Tests，不扫）。
        for match in INBOX_CTOR.finditer(src.code):
            if src.rel == INBOX_FILE:
                continue
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    "产品代码不得 `IntentInbox(` 自行构造（测试用新实例留在 Tests）—— "
                    "App/Features 只用 `IntentInbox.shared`（G28 R2）")

        # takeAll( 只许 5 个允许文件。
        for match in TAKEALL_CALL.finditer(src.code):
            if src.rel in TAKEALL_FILES:
                continue
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    "`takeAll(` 只许出现在 `JZCore/IntentInbox.swift`、`App/JZIntents.swift`、"
                    "`App/AppDelegate.swift`、`App/JZMusicApp.swift`、`JZFeatures/Shell/AppIntentRouter.swift`"
                    " —— 回前台只由 AppIntentRouter 消费一次（G28 R2 / K4）")

        # post( 调：Inbox 文件里任何 `.post(` 都按 Inbox post 判；其它文件只看接收者含 inbox 的。
        for match in DOT_POST_CALL.finditer(src.code):
            line_start = src.code.rfind("\n", 0, match.start()) + 1
            receiver_text = src.code[line_start:match.start()]
            is_inbox_post = src.rel in INBOX_FILES or "inbox" in receiver_text.lower()
            if not is_inbox_post:
                continue
            if src.rel in POST_FILES or src.rel == INBOX_FILE:
                continue
            if src.rel == ROUTER_FILE:
                _report(violations, src.tails, src.rel, src.code, match.start(),
                        "`AppIntentRouter` 只 `takeAll` / 消费 Inbox，不得 `post(` —— "
                        "投递只许 3 个 Intent / AppDelegate 通知点击 / JZMusicApp demo 钩子（G28 R2）")
            else:
                _report(violations, src.tails, src.rel, src.code, match.start(),
                        "`post(` 只许在 `App/JZIntents.swift`、`App/AppDelegate.swift`、"
                        "`App/JZMusicApp.swift`（及 `JZCore/IntentInbox.swift` 定义内）—— "
                        "AppIntentRouter 只 takeAll，不 post（G28 R2）")

    # IntentInbox.shared：同行 `// singleton-ok` + 理由含「唯一持有者」。
    inbox_src = by_rel.get(INBOX_FILE)
    if inbox_src is not None:
        for match in SHARED_DECL.finditer(inbox_src.code):
            line = line_of(inbox_src.code, match.start())
            tail = inbox_src.tails[line - 1] if 0 <= line - 1 < len(inbox_src.tails) else ""
            marker = ESCAPE_SINGLETON.search(tail)
            reason = marker.group(1).strip() if marker else ""
            if marker is None or "唯一持有者" not in reason:
                _report_line(violations, inbox_src.tails, INBOX_FILE, line,
                             "`IntentInbox.shared` 同行须写 `// singleton-ok 唯一持有者=…` 并说明理由"
                             "（理由须含「唯一持有者」；G05 拦裸单例，G28 R2 复核理由）")

    # AppIntentRouter 必须 takeAll( 消费 Inbox（否则 Inbox 没人 drain）。
    router_src = by_rel.get(ROUTER_FILE)
    if router_src is not None and not TAKEALL_CALL.search(router_src.code):
        _report_line(violations, router_src.tails, ROUTER_FILE, 1,
                     "`AppIntentRouter` 未调用 `takeAll(` —— Inbox 的唯一消费口在 router.drain()"
                     "（G28 R2 / K4）")

    # AppDelegate：通知点击必须投 `.openDownloads`，且只投它。
    delegate_src = by_rel.get(APP_DELEGATE_FILE)
    if delegate_src is not None:
        post_matches = list(INTENT_POST.finditer(delegate_src.code))
        for post in post_matches:
            args, _close = _paren_args(delegate_src.code, post.end() - 1)
            argument = args.strip()
            if argument.startswith(".openDownloads") or argument.startswith(".startRecognition"):
                continue
            else:
                _report(violations, delegate_src.tails, APP_DELEGATE_FILE, delegate_src.code,
                        post.start(),
                        f"`AppDelegate` 的 `IntentInbox.shared.post({argument or '（空）'})` 只许投 "
                        "`.openDownloads`（通知点击）或 `.startRecognition`（App 图标长按听歌识曲）"
                        "（K8 / G28 R2）")
        if not post_matches:
            _report_line(violations, delegate_src.tails, APP_DELEGATE_FILE, 1,
                         "`AppDelegate` 缺 `IntentInbox.shared.post(.openDownloads)` —— "
                         "下载完成通知点击必须走 Inbox → 下载页（K8 / FR-APP-012 / G28 R2）")


# ---------------------------------------------------------------------------
# R3：Widget 单池只依赖 JZCore
# ---------------------------------------------------------------------------

def _scan_r3(sources: list[_Source], by_rel: dict[str, _Source], root: Path,
             violations: list[Violation]) -> None:
    widget_srcs = [src for src in sources if src.rel.startswith(WIDGET_PREFIX)]
    main_src = by_rel.get(WIDGET_MAIN_FILE)

    # Widget 主文件缺失。
    if main_src is None:
        _file_hit(violations, WIDGET_MAIN_FILE, 1,
                  "缺少 `ios-v3/Widget/JZWidgets.swift` —— Widget 主文件只读 `WidgetPolicies.picks` + "
                  "`AppLinkPolicy.widgetURL`（G28 R3 / S1-1）")

    for src in widget_srcs:
        for match in IMPORT_RE.finditer(src.code):
            module = match.group(1).split(".")[0]
            if module not in WIDGET_ALLOWED_IMPORTS:
                _report(violations, src.tails, src.rel, src.code, match.start(),
                        f"Widget 不得 `import {module}` —— 只许 `SwiftUI` / `WidgetKit` / `JZCore` / `ActivityKit` / "
                        "`ActivityKit`（不依赖 JZUI/JZDomain/JZFeatures/Foundation；G28 R3 / S1-1）")

        for match in WIDGET_BANNED_CODE.finditer(src.code):
            token = match.group(0)
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    f"Widget 不得出现 `{token}` —— 无 App Group / 不直连网络与文件；"
                    "池只读 `WidgetPolicies.picks`（G28 R3 / R4；FR-SYS-003）")

        for match in GROUP_TOKENS.finditer(src.commentless):
            line = _line_at(src.commentless, match.start())
            _report_line(violations, src.tails, src.rel, line,
                         f"Widget 不得出现 App Group 标识 `{match.group(0)}` —— Widget 与主 App "
                         "不共享容器，数据只来自 JZCore 静态池（G28 R3 / R4；FR-MULTI-005）")

        for match in WIDGET_BANNED_DISCOVER.finditer(src.code):
            token = match.group(0)
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    f"Widget 不得用 `{token}` —— 静态池不是发现页冷启动种子，不复活旧版 "
                    "DiscoverCatalog / hotSeedWords（G22 R4 口径复核；G28 R3 / K1）")

    # 池构造只在 JZCore/Policies/WidgetPolicies.swift；`WidgetPolicies.groups` 原始池只许
    # WidgetPolicies.swift 与 ios-v3/Widget/**；其它包/App 不得构造/读原始池。
    for src in sources:
        if src.rel == WIDGET_POLICIES_FILE:
            continue
        for match in WIDGET_POOL_CTORS.finditer(src.code):
            ctor = re.match(r"\w+", src.code[match.start():]).group(0)
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    f"`{ctor}(` 构造只许在 `JZCore/Policies/WidgetPolicies.swift` —— Widget 静态池"
                    "只有一份；Widget 只能 `WidgetPolicies.picks`，其它包/App 不得构造/复制池"
                    "（G28 R3 / K1 / NFR-ARCH-001）")
        if not src.rel.startswith(WIDGET_PREFIX):
            for match in WIDGET_GROUPS_REF.finditer(src.code):
                _report(violations, src.tails, src.rel, src.code, match.start(),
                        "`WidgetPolicies.groups` 原始池只许 `WidgetPolicies.swift` 与 `ios-v3/Widget/**`"
                        " 访问 —— 其它包/App 不得读原始池/复制池；Widget 只经 `picks`/`groupTitle`/"
                        "`nextRefresh`（G28 R3 / K1）")

    # 池内容 + 复制池检测。
    policies_src = by_rel.get(WIDGET_POLICIES_FILE)
    pool_titles: list[str] = []
    if policies_src is not None:
        pool_titles, _artists = _pool_songs(policies_src.commentless)
        if not pool_titles:
            _report_line(violations, policies_src.tails, WIDGET_POLICIES_FILE, 1,
                         "`WidgetPolicies.swift` 未定义 `WidgetSong(...)` 静态池 —— 池必须定义在 "
                         "JZCore/Policies/WidgetPolicies.swift（G28 R3 / K1）")
        title_set = set(pool_titles)
        for src in sources:
            if src.rel == WIDGET_POLICIES_FILE:
                continue
            hits: list[tuple[int, str]] = []
            seen: set[str] = set()
            for line, content in string_literals(src.raw):
                if content in title_set and content not in seen:
                    seen.add(content)
                    hits.append((line, content))
            if src.rel.startswith(WIDGET_PREFIX):
                for line, title in hits:
                    _report_line(violations, src.tails, src.rel, line,
                                 f"Widget 里写死池内歌名「{title}」—— Widget 只能读 "
                                 "`WidgetPolicies.picks`，不得自带/复制池（G28 R3 / K1）")
            elif not _is_demo_like(src.base) and len(hits) >= POOL_COPY_THRESHOLD:
                first_line, first_title = hits[0]
                _report_line(violations, src.tails, src.rel, first_line,
                             f"疑似复制 Widget 静态池（{len(hits)} 个池内歌名：「{first_title}」…）"
                             "—— 池只在 `JZCore/Policies/WidgetPolicies.swift`，其它包/App 不得复制"
                             "（≥5 首才判；demo 文件放行；G28 R3 / K1）")

    # Widget 汇总必须引用 WidgetPolicies / AppLinkPolicy / WidgetPolicies.picks(。
    if widget_srcs:
        widget_code = "\n".join(src.code for src in widget_srcs)
        anchor_rel = WIDGET_MAIN_FILE if main_src is not None else widget_srcs[0].rel
        anchor_tails = main_src.tails if main_src is not None else widget_srcs[0].tails
        for token, missing_message in (
            (r"\bWidgetPolicies\b", "未引用 `WidgetPolicies` —— 池/轮换只许来自 JZCore/Policies/WidgetPolicies.swift（G28 R3）"),
            (r"\bAppLinkPolicy\b", "未引用 `AppLinkPolicy` —— 点击落点只许 `AppLinkPolicy.widgetURL`（G28 R3 / K2）"),
        ):
            if not re.search(token, widget_code):
                _report_line(violations, anchor_tails, anchor_rel, 1, f"Widget {missing_message}")
        if not WIDGET_PICKS.search(widget_code):
            _report_line(violations, anchor_tails, anchor_rel, 1,
                         "Widget 未调用 `WidgetPolicies.picks(` —— 只许读 picks 的 3 首，不得自算/自列池（G28 R3 / K1）")

    # Widget 内不得自持静态池数组（≥3 字符串的数组 / ≥2 个二字符串元组）。
    for src in widget_srcs:
        for offset, count in _string_arrays(src.commentless):
            line = _line_at(src.commentless, offset)
            _report_line(violations, src.tails, src.rel, line,
                         f"Widget 内出现含 {count} 个字符串的数组字面量 —— 疑似自持静态池；"
                         "Widget 只能读 `WidgetPolicies.picks`（G28 R3 / K1）")
        tuples = list(WIDGET_TUPLE.finditer(src.commentless))
        if len(tuples) >= 2:
            first = tuples[0]
            _report_line(violations, src.tails, src.rel, _line_at(src.commentless, first.start()),
                         f"Widget 内出现 {len(tuples)} 个二字符串元组 —— 疑似复制静态池；"
                         "Widget 只能读 `WidgetPolicies.picks`（G28 R3 / K1）")

    # project.pbxproj：Widget target 的 packageProductDependencies 只许 JZCore。
    _scan_pbxproj_widget(root, violations)


def _pbxproj_target_blocks(raw: str) -> list[tuple[int, str]]:
    """返回 PBXNativeTarget section 里的 (起始 offset, block 文本)。"""
    begin = raw.find("/* Begin PBXNativeTarget section */")
    end = raw.find("/* End PBXNativeTarget section */")
    if begin < 0 or end < 0 or end <= begin:
        return []
    section = raw[begin:end]
    blocks: list[tuple[int, str]] = []
    for match in re.finditer(
        r"(?ms)^\t\t[0-9A-Fa-f]{24} /\* [^\n]* \*/ = \{\n\t\t\tisa = PBXNativeTarget;.*?^\t\t\};",
        section,
    ):
        blocks.append((begin + match.start(), match.group(0)))
    return blocks


def _scan_pbxproj_widget(root: Path, violations: list[Violation]) -> None:
    path = root / PBXPROJ
    raw = read_text(path)
    if not raw:
        return
    widget_blocks: list[tuple[int, str]] = []
    for offset, block in _pbxproj_target_blocks(raw):
        name_match = re.search(r"\bname\s*=\s*\"?([A-Za-z0-9_]+)\"?\s*;", block)
        name = name_match.group(1) if name_match else ""
        if "Widget" in name:
            widget_blocks.append((offset, block))
    if not widget_blocks:
        _file_hit(violations, PBXPROJ, 1,
                  "`project.pbxproj` 未找到 Widget target（JZWidgets）—— Widget 必须作为 app extension "
                  "嵌入且只依赖 JZCore（G28 R3 / S1-1）")
        return
    for offset, block in widget_blocks:
        deps_match = re.search(r"packageProductDependencies\s*=\s*\((.*?)\)\s*;", block, re.S)
        if deps_match is None:
            _file_hit(violations, PBXPROJ, _line_at(raw, offset),
                      "Widget target 缺 `packageProductDependencies` —— 只许依赖 `JZCore`（G28 R3 / S1-1）")
            continue
        deps = [item.strip() for item in re.findall(r"/\*\s*([^*]+?)\s*\*/", deps_match.group(1))]
        if "JZCore" not in deps:
            _file_hit(violations, PBXPROJ, _line_at(raw, offset + deps_match.start()),
                      "Widget target 未依赖 `JZCore` —— Widget 只许依赖 JZCore（池/链接策略在 JZCore；"
                      "G28 R3 / S1-1）")
        for dep in deps:
            if dep == "JZCore":
                continue
            dep_pos = raw.find(dep, offset + deps_match.start(), offset + deps_match.end())
            dep_line = _line_at(raw, dep_pos if dep_pos >= 0 else offset)
            _file_hit(violations, PBXPROJ, dep_line,
                      f"Widget target 的 `packageProductDependencies` 含 `{dep}` —— 只许 `JZCore`"
                      "（Widget 不依赖 JZUI/JZDomain/JZFeatures 等；G28 R3 / S1-1）")


# ---------------------------------------------------------------------------
# R4：无 App Group
# ---------------------------------------------------------------------------

def _scan_group_text(violations: list[Violation], rel: str, raw: str) -> None:
    for match in GROUP_TOKENS.finditer(raw):
        _file_hit(violations, rel, _line_at(raw, match.start()),
                  f"出现 App Group 标识 `{match.group(0)}` —— 本项目无账号/无云/无 App Group，"
                  "Widget 与主 App 不共享容器（FR-MULTI-001/005 / G28 R4）")


def _entitlement_files(root: Path) -> list[Path]:
    base = root / "ios-v3"
    skip = {".build", ".swiftpm", "DerivedData", "__pycache__"}
    found: list[Path] = []
    for path in sorted(base.rglob("*.entitlements")):
        if not path.is_file():
            continue
        rel_parts = path.relative_to(root).parts
        if any(part in skip or part.startswith(".") for part in rel_parts):
            continue
        found.append(path)
    return found


def _scan_r4(sources: list[_Source], root: Path, violations: list[Violation]) -> None:
    # 配置/工程文件：entitlements + 两个 Info.plist + project.pbxproj（原文查 group 词根）。
    for path in _entitlement_files(root):
        rel = relative(root, path)
        _scan_group_text(violations, rel, read_text(path))
    for rel in (APP_INFO_PLIST, WIDGET_INFO_PLIST, PBXPROJ):
        _scan_group_text(violations, rel, read_text(root / rel))

    for src in sources:
        # 全部被扫 Swift（Sources/App/Widget）禁 UserDefaults(suiteName:)。
        for match in SUITE_NAME.finditer(src.commentless):
            line = _line_at(src.commentless, match.start())
            _report_line(violations, src.tails, src.rel, line,
                         "出现 `UserDefaults(suiteName:` —— 无 App Group，禁止用共享 suite 读写；"
                         "主 App 与 Widget 不共享 UserDefaults（FR-MULTI-005 / G28 R4）")
        # 非 Widget 的 Sources/App 再禁 group 词根/容器 API（Widget 由 R3 覆盖）。
        if src.rel.startswith(WIDGET_PREFIX):
            continue
        for match in GROUP_SWIFT_TOKENS.finditer(src.commentless):
            line = _line_at(src.commentless, match.start())
            _report_line(violations, src.tails, src.rel, line,
                         f"出现 App Group 标识/容器 API `{match.group(0)}` —— 无 App Group；"
                         "Widget 与主 App 不共享容器（FR-MULTI-005 / G28 R4）")


# ---------------------------------------------------------------------------
# R5：scheme 单一源
# ---------------------------------------------------------------------------

def _scan_r5(sources: list[_Source], by_rel: dict[str, _Source], root: Path,
             violations: list[Violation]) -> None:
    # Info.plist：plistlib 解析后 CFBundleURLSchemes 必须 == ["jzmusic"]。
    plist_path = root / APP_INFO_PLIST
    try:
        parsed = plistlib.loads(plist_path.read_bytes())
    except Exception as exc:  # noqa: BLE001 - 坏 plist 归为违规（不静默绿）
        _file_hit(violations, APP_INFO_PLIST, 1,
                  f"`Info.plist` 解析失败（plistlib）：{exc} —— 无法校验 scheme 单一源（G28 R5）")
    else:
        url_types = parsed.get("CFBundleURLTypes") if isinstance(parsed, dict) else None
        if not isinstance(url_types, list):
            _file_hit(violations, APP_INFO_PLIST, 1,
                      "`Info.plist` 缺 `CFBundleURLTypes` 数组 —— 深链 scheme 唯一源必须登记 "
                      "`CFBundleURLSchemes == [\"jzmusic\"]`（G28 R5 / K4）")
        else:
            schemes: list[str] = []
            shape_ok = True
            for item in url_types:
                if not isinstance(item, dict):
                    shape_ok = False
                    continue
                raw_schemes = item.get("CFBundleURLSchemes")
                if not isinstance(raw_schemes, list) or not all(
                    isinstance(scheme, str) for scheme in raw_schemes
                ):
                    shape_ok = False
                    continue
                schemes.extend(raw_schemes)
            if not shape_ok:
                _file_hit(violations, APP_INFO_PLIST, 1,
                          "`Info.plist` 的 `CFBundleURLTypes` 形状不对 —— 每项须为 dict 且 "
                          "`CFBundleURLSchemes` 为字符串数组（G28 R5）")
            elif schemes != ["jzmusic"]:
                _file_hit(violations, APP_INFO_PLIST, 1,
                          f"`CFBundleURLSchemes` 解析为 {schemes}，必须 == [\"jzmusic\"] —— "
                          "scheme 单一源：Info.plist 与 `AppLinkPolicy.scheme` 一致，改 scheme 须同步 "
                          "AppLink.swift / G28 / 考试（G28 R5 / K4）")

    # AppLink.swift：AppLinkPolicy + scheme = "jzmusic"。
    applink_src = by_rel.get(APPLINK_FILE)
    if applink_src is not None:
        if not re.search(r"\bAppLinkPolicy\b", applink_src.code):
            _report_line(violations, applink_src.tails, APPLINK_FILE, 1,
                         "`AppLink.swift` 未出现 `AppLinkPolicy` —— 深链/scheme 唯一源是 "
                         "`AppLinkPolicy`（G28 R5 / K4）")
        scheme_matches = list(SCHEME_CONST.finditer(applink_src.commentless))
        if not scheme_matches:
            _report_line(violations, applink_src.tails, APPLINK_FILE, 1,
                         "`AppLink.swift` 未找到 `scheme = \"jzmusic\"` 常量 —— scheme 只许在此一处定义"
                         "（G28 R5 / K4；改为 `static let scheme = \"jzmusic\"` 形态）")
        for match in scheme_matches:
            value = match.group(1) if match.group(1) is not None else match.group(2)
            if value != "jzmusic":
                _report_line(violations, applink_src.tails, APPLINK_FILE,
                             _line_at(applink_src.commentless, match.start()),
                             f"`AppLinkPolicy.scheme` 为 `{value}` —— 必须 `\"jzmusic\"`，且与 "
                             "Info.plist 的 `CFBundleURLSchemes` 一致（G28 R5 / K4）")

    for src in sources:
        # jzmusic:// 字面量只许 AppLink.swift（注释不算）。
        if src.rel != APPLINK_FILE:
            for match in JZMUSIC_URL.finditer(src.commentless):
                line = _line_at(src.commentless, match.start())
                _report_line(violations, src.tails, src.rel, line,
                             "出现 `jzmusic://` 字面量 —— 深链只许由 `AppLinkPolicy`（JZCore/AppLink.swift）"
                             "构造/解析，Widget 用 `AppLinkPolicy.widgetURL`；其它文件不得写死 "
                             "（G28 R5 / K4）")

        # onOpenURL 只许 RootShellView.swift 一处。
        matches = list(ON_OPEN_URL.finditer(src.code))
        if not matches:
            continue
        if src.rel != ROOTSHELL_FILE:
            for match in matches:
                _report(violations, src.tails, src.rel, src.code, match.start(),
                        "`onOpenURL` 只许挂在 `JZFeatures/Shell/RootShellView.swift` 一处 —— "
                        "JZMusicApp 等其它层不得再挂第二个深链入口（G28 R5 / K4）")
            continue
        if len(matches) > 1:
            for match in matches[1:]:
                _report(violations, src.tails, src.rel, src.code, match.start(),
                        f"`RootShellView.swift` 出现 {len(matches)} 处 `onOpenURL` —— 只许一处"
                        "（回前台/启动/深链统一走 AppIntentRouter；G28 R5 / K4）")

    root_src = by_rel.get(ROOTSHELL_FILE)
    if root_src is not None and not ON_OPEN_URL.search(root_src.code):
        _report_line(violations, root_src.tails, ROOTSHELL_FILE, 1,
                     "`RootShellView.swift` 未挂 `onOpenURL` —— 深链唯一入口应在 "
                     "`RootShellView` 一处（G28 R5 / K4）")


# ---------------------------------------------------------------------------
# R6：Car 规则复用
# ---------------------------------------------------------------------------

def _scan_r6(sources: list[_Source], by_rel: dict[str, _Source],
             violations: list[Violation]) -> None:
    app_money_ctor = 0
    app_coord_ctor = 0

    for src in sources:
        # CarAudioRules / CarAudioAction 声明（含 extension）只许 CarAudioPolicies.swift。
        for match in CAR_DECL.finditer(src.code):
            if src.rel == CAR_POLICIES_FILE:
                continue
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    f"`{match.group(1)}` 声明/extension 只许在 `JZCore/Policies/CarAudioPolicies.swift` —— "
                    "车机判定/动作只有一套纯规则（G28 R6 / K6 / NFR-ARCH-001）")

        # CarAudioCoordinator 声明只许 CarAudioCoordinator.swift。
        for match in CAR_COORD_DECL.finditer(src.code):
            if src.rel == CAR_COORDINATOR_FILE:
                continue
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    "`CarAudioCoordinator` 声明只许在 `JZDomain/Audio/CarAudioCoordinator.swift` —— "
                    "不得另写第二个协调器（G28 R6 / K6）")

        # CarAudioCoordinator( 构造只许 App 或自身文件。
        for match in CAR_COORD_CTOR.finditer(src.code):
            if src.rel.startswith(APP_PREFIX):
                app_coord_ctor += 1
                continue
            if src.rel == CAR_COORDINATOR_FILE:
                continue
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    "`CarAudioCoordinator(` 只许在 App 组合根或 `CarAudioCoordinator.swift` 自身构造 —— "
                    "唯一协调器经 AppContainer 注入（G28 R6 / K6）")

        # CarAudioRouteMonitorLive 声明只许 AudioSessionObserver.swift。
        for match in CAR_MONITOR_DECL.finditer(src.code):
            if src.rel == AUDIO_OBSERVER_FILE:
                continue
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    "`CarAudioRouteMonitorLive` 声明只许在 `JZAudio/AudioSessionObserver.swift` —— "
                    "监听复用该文件（G27 R2 唯一 AVAudioSession 文件；G28 R6 / K7）")

        for match in CAR_MONITOR_CTOR.finditer(src.code):
            if src.rel.startswith(APP_PREFIX):
                app_money_ctor += 1
                continue
            if src.rel == AUDIO_OBSERVER_FILE:
                continue
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    "`CarAudioRouteMonitorLive(` 只许在 App 组合根或 `AudioSessionObserver.swift` 自身构造"
                    "（G28 R6 / K7）")

        # AVAudioSession 仍只许 AudioSessionLive / AudioSessionObserver（与 G27 R2 互补）。
        for match in AUDIO_SESSION.finditer(src.code):
            if src.rel in (AUDIO_SESSION_LIVE_FILE, AUDIO_OBSERVER_FILE):
                continue
            _report(violations, src.tails, src.rel, src.code, match.start(),
                    "`AVAudioSession` 只许出现在 `JZAudio/AudioSessionLive.swift`（配置）与 "
                    "`JZAudio/AudioSessionObserver.swift`（只读路由通知）—— 车机监听不得另开会话/配置点"
                    "（G27 R2 同口径；G28 R6 / K7）")

        # Car* 文件不得自写恢复门槛（复用 PlaybackMemoryRules.isRestorable；不写第二份记忆口径）。
        is_car_file = (
            src.rel in (CAR_POLICIES_FILE, CAR_COORDINATOR_FILE)
            or "CarAudio" in src.base
        )
        if is_car_file:
            for match in CAR_THRESHOLD.finditer(src.code):
                _report(violations, src.tails, src.rel, src.code, match.start(),
                        "Car 规则/协调器不得自写 `3`/`8` 秒恢复门槛 —— 当前曲记忆复用 "
                        "`PlaybackMemoryRules.isRestorable` 唯一定义"
                        "（G28 R6 / K6 / G01）")

    # CarAudioPolicies.swift：两类型 + 复用 PlaybackMemoryRules.isRestorable(。
    policies_src = by_rel.get(CAR_POLICIES_FILE)
    if policies_src is not None:
        if not CAR_RULES_DECL.search(policies_src.code):
            _report_line(violations, policies_src.tails, CAR_POLICIES_FILE, 1,
                         "`CarAudioPolicies.swift` 缺 `CarAudioRules` 声明 —— 车机判定纯规则唯一源"
                         "（G28 R6 / K6）")
        if not CAR_ACTION_DECL.search(policies_src.code):
            _report_line(violations, policies_src.tails, CAR_POLICIES_FILE, 1,
                         "`CarAudioPolicies.swift` 缺 `CarAudioAction` 声明 —— 车机动作枚举唯一源"
                         "（G28 R6 / K6）")
        if not CAR_RESTORE.search(policies_src.code):
            _report_line(violations, policies_src.tails, CAR_POLICIES_FILE, 1,
                         "`CarAudioPolicies.swift` 未复用 `PlaybackMemoryRules.isRestorable(` —— "
                         "当前曲记忆规则只许在 PlaybackMemoryRules（G28 R6 / K6 / G01）")

    # CarAudioCoordinator.swift：声明 + 走 CarAudioRules.action(。
    coord_src = by_rel.get(CAR_COORDINATOR_FILE)
    if coord_src is not None:
        if not CAR_COORD_DECL.search(coord_src.code):
            _report_line(violations, coord_src.tails, CAR_COORDINATOR_FILE, 1,
                         "`CarAudioCoordinator.swift` 缺 `CarAudioCoordinator` 声明（G28 R6 / K6）")
        if not CAR_RULES_ACTION.search(coord_src.code):
            _report_line(violations, coord_src.tails, CAR_COORDINATOR_FILE, 1,
                         "`CarAudioCoordinator` 未调用 `CarAudioRules.action(` —— 决策只走唯一纯规则"
                         "（G28 R6 / K6）")

    # AudioSessionObserver.swift：CarAudioRouteMonitorLive 声明必须在。
    observer_src = by_rel.get(AUDIO_OBSERVER_FILE)
    if observer_src is not None and not CAR_MONITOR_DECL.search(observer_src.code):
        _report_line(violations, observer_src.tails, AUDIO_OBSERVER_FILE, 1,
                     "`AudioSessionObserver.swift` 缺 `CarAudioRouteMonitorLive` 声明 —— 车机路由监听"
                     "必须复用该文件（K7 / G28 R6；G27 R2 只许此文件与 AudioSessionLive 碰 AVAudioSession）")

    # App 组合根必须构造两者（否则车机监听/协调器没接线）。
    if app_coord_ctor == 0:
        _file_hit(violations, APP_CONTAINER_FILE, 1,
                  "App 组合根未构造 `CarAudioCoordinator(` —— 车机自动播放协调器必须由 App 唯一构造并注入"
                  "（K6 / K7 / G28 R6）")
    if app_money_ctor == 0:
        _file_hit(violations, APP_CONTAINER_FILE, 1,
                  "App 组合根未构造 `CarAudioRouteMonitorLive(` —— 车机路由监听必须由 App 唯一构造"
                  "（K7 / G28 R6）")


# ---------------------------------------------------------------------------
# 扫描入口
# ---------------------------------------------------------------------------

def _load_sources(root: Path) -> list[_Source]:
    sources: list[_Source] = []
    for path in iter_swift_files(root, SWIFT_GLOBS):
        raw = read_text(path)
        if not raw:
            continue
        rel = relative(root, path)
        src = _Source(
            rel=rel,
            base=rel.rsplit("/", 1)[-1],
            raw=raw,
            tails=comment_tails(raw),
            code=strip_comments_and_strings(raw),
            commentless=strip_comments_only(raw),
        )
        src.decls = _type_decls(src.code)
        sources.append(src)
    return sources


def scan(root: Path, _opts) -> ScanResult:
    if not (root / "ios-v3").is_dir():
        return ScanResult([], "扫描 0 个 Swift 文件（未发现 ios-v3，空仓跳过）")

    missing = [rel for rel in REQUIRED_FILES if not (root / rel).is_file()]
    if missing:
        raise GateError(
            "ios-v3 存在但缺少必需文件："
            + "、".join(missing)
            + "（缺 Info.plist/工程文件无法校验 scheme 与无 App Group，不静默绿）"
        )

    sources = _load_sources(root)
    by_rel = {src.rel: src for src in sources}
    violations: list[Violation] = []

    for rel, message in REQUIRED_SWIFT:
        if rel not in by_rel:
            _file_hit(violations, rel, 1, message)

    _scan_r1(sources, by_rel, violations)
    _scan_r2(sources, by_rel, violations)
    _scan_r3(sources, by_rel, root, violations)
    _scan_r4(sources, root, violations)
    _scan_r5(sources, by_rel, root, violations)
    _scan_r6(sources, by_rel, violations)

    violations.sort(key=lambda item: (item.path, item.line))
    return ScanResult(
        violations,
        f"扫描 {len(sources)} 个 Swift 文件 + 2 个 Info.plist + pbxproj + "
        f"{len(_entitlement_files(root))} 个 entitlements",
    )


if __name__ == "__main__":
    sys.exit(main_gate(GATE_ID, TITLE, scan))
