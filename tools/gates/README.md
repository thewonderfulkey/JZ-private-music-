# M0 静态闸（tools/gates）

> **闸规则与代码同源：规则在 `<gate>.py`，考试在 `<gate>_test.py`；没有考试的闸不许合。**
>
> 架构 §11.1：能交给编译器的绝不写闸；写闸必须同时写红/绿样本，否则闸自己就是下一个假绿。
> 本目录 M0 交付 G01 / G02 / G03 / G05 / G10 / G13 / G19 七道闸；后续按同一模板（规则 + 考试 + 本文件一段）补到 G20 / G21 / G22 / G23 / G24 / G25，现共 21 道闸。
> G19 是 2026-12-13 从 A-1 演练实测里补出来的：Xcode 打包构建不执行 SwiftPM 依赖图，依赖方向只能靠闸。
> G05 / G10 是 2026-12-13 给 v3 补的两道「语义级」闸：单例与诊断读数都是合法语法，编译器永远不管。
> G22 是 2026-12-15 给 M6 S1 发现页补的：发现缓存/显隐策略/种子兜底/demo 夹具渗进产品层都是合法 Swift，编译器不管。
> G23 是 2026-12-15 给 M6 S2 B 站榜补的：B 站行展示身份被解析结果回写/冒充、取流种子绕过 `TrackSeedProviding`、Feature 持有解析结果、B 站 seed 自造身份判定都是合法 Swift，编译器不管（FR-HOME-009 历史复发 3 次）。
> G24 是 2026-12-16 给 M7 S1 识曲补的：识曲自造打分/选序、UI 自己搜/造引擎、引擎造展示行/单元素队列、采集/WebKit/去设置使用点出圈、录音落盘/第二份历史、视图 sleep/引擎吞错、原唱字面量散落、Demo 词根渗进产品包都是合法 Swift，编译器不管（识曲主结果错 2 次、「只播一首」3 次、录音不落盘是隐私承诺）。
> G25 是 2026-12-17 给 M7 S2 心动补的：第二套引擎/存储/信号源、Feature 自己读信号或算推荐、理由/降级/设置/队列文案字面量散落、UserDefaults/旧版 heartbeat_* 文件/缓存目录等第二存储、心动 Domain/桥直接取流落盘或升档（QualityStreamServing）、JZCore 纯逻辑里 Date()/sleep/I/O、心动 Domain 吞错或自造队列、Feature 直接发 .heartbeatAdvance、DemoHeartbeat/JZ_HEARTBEAT_* 渗进产品包都是合法 Swift，编译器不管（旧版「画像/打分各算各、文案各写各、播放事件另写存储」；D-05/D-06/T1/T4/T7/T10/T11）。

## 闸清单

| 编号 | 闸 | 扫描范围 | 对应需求 |
|---|---|---|---|
| G01 | 内联数字 | `ios-v3/Packages/*/Sources/**/*.swift`、`ios-v3/App/**/*.swift` | NFR-ARCH-007 |
| G02 | 视图层禁用 API | `.../JZMusicUI/Sources/JZFeatures/**`、`.../JZMusicUI/Sources/JZUI/**` | NFR-ARCH-005 |
| G03 | 静默失败 | `.../JZCoreKit/Sources/JZCore/**`、`.../JZCoreKit/Sources/JZDomain/**`、`.../JZMusicUI/Sources/JZNetwork/**` | NFR-REL-001 |
| G05 | 单例白名单 | `ios-v3/Packages/*/Sources/**/*.swift`、`ios-v3/App/**/*.swift` | NFR-ARCH-013 |
| G06 | 规模上限 | `ios-v3/Packages/*/Sources/**/*.swift`、`ios-v3/App/**/*.swift` | NFR-ARCH-011 |
| G07 | 焦点结构 | `.../JZMusicUI/Sources/JZFeatures/**`、`.../JZMusicUI/Sources/JZUI/**` | FR-SRCH-015 |
| G09 | 第二套身份 | `ios-v3/Packages/*/Sources/**`（不含 App） | NFR-ARCH-001 / NFR-ARCH-002 |
| G10 | 诊断进判断 | `ios-v3/Packages/*/Sources/**/*.swift`、`ios-v3/App/**/*.swift` | NFR-ARCH-005 |
| G12 | 设计令牌 | `.../JZMusicUI/Sources/JZFeatures/**`、`.../JZMusicUI/Sources/JZUI/**`（`DesignTokens.swift` 除外） | NFR-UI-002 / NFR-UI-005 |
| G13 | 文档追溯 | 业务源码改动 vs docs/requirements/** + 豁免登记 | NFR-ARCH-010 |
| G15 | 错误文案 | `.../JZMusicUI/Sources/JZFeatures/**`、`.../JZMusicUI/Sources/JZUI/**` | NFR-MULTI-007 |
| G16 | 队列入口 | `ios-v3/Packages/*/Sources/**/*.swift`、`ios-v3/App/**/*.swift`（`Playback.swift` 除外） | FR-PLAY-003 |
| G17 | 收藏第二源 | `ios-v3/Packages/*/Sources/**`、`ios-v3/App/**`（①②只扫 `**/Sources/JZFeatures/**`） | FR-FAV-001 / NFR-ARCH-001 |
| G18 | 下载第二源 | `ios-v3/Packages/*/Sources/**`、`ios-v3/App/**`（②③只扫 `**/Sources/JZFeatures/**`） | FR-DL-001 / FR-DL-008 / NFR-ARCH-001 |
| G19 | 依赖方向 | ios-v3/Packages/*/Sources/** 的 import vs Package.swift 依赖图 | NFR-ARCH-002/005 |
| G20 | 导入第二源 | `ios-v3/Packages/*/Sources/**`、`ios-v3/App/**`（②③④部分只扫 `**/Sources/JZFeatures/**` / `**/Sources/JZDomain/LocalLibrary/**`） | FR-LIB-001 / FR-LIB-002 / FR-LIB-005 / FR-LIB-008 |
| G21 | 设置第二源 | `ios-v3/Packages/*/Sources/**`、`ios-v3/App/**`（①②只扫 `**/Sources/JZFeatures/**`） | FR-SET-013 / NFR-ARCH-013 / NFR-ARCH-001 |
| G22 | 发现第二源 | `ios-v3/Packages/*/Sources/**`、`ios-v3/App/**`（R1 只扫 `**/Sources/JZFeatures/**`、R2 只扫 `**/Sources/JZNetwork/**`、R3 只扫 `**/Sources/JZFeatures/Discover/Home/**`、R4 只扫 `**/Sources/{JZDomain,JZNetwork,JZFeatures}/Discover/**`、R5 只扫 `ios-v3/Packages/*/Sources/**`） | FR-HOME-003 / FR-HOME-005 / FR-HOME-014 / NFR-ARCH-001 / NFR-ARCH-005 |
| G23 | B站展示身份 | `ios-v3/Packages/*/Sources/**`、`ios-v3/App/**`（R1 Platform.swift + 全仓引用；R2 全仓，R2e 只扫 `JZDomain/Playback/**`、`JZFeatures/Player/**`；R3a 只扫 `JZFeatures/**`、R3b 只扫 `JZNetwork/**`、R3c/R3d/R3e 只扫产品包 Sources；R4 只扫 `JZFeatures/Discover/**`；R5 只扫产品包里路径含 `bili`+`seed` 或 provider 实现文件） | FR-HOME-009 / FR-HOME-007 / NFR-ARCH-001 / NFR-ARCH-004 |
| G24 | 识曲第二源/隐私 | `ios-v3/Packages/*/Sources/**`、`ios-v3/App/**`（R1 只扫识曲源码；R2a 只扫 `JZFeatures/Recognize/**`；R2b/R2c/R2d-Domain 只扫 `JZDomain/Recognize/**`（R2d 另含 Features）；R2e 扫 JZCore 识曲文件；R3 全仓；R4a 只扫 `JZAudio/**/Recognize*`、`JZPlatform/Recognize/**`、`JZDomain/Recognize/**`、`JZFeatures/Recognize/**`；R4b 扫全部识曲文件；R5a 只扫 `JZFeatures/Recognize/**`，R5b 只扫 Domain/Audio/Platform 识曲文件；R6 扫 Domain/Features/Adapter 识曲文件；R7 扫全部 `ios-v3/Packages/*/Sources/**`） | FR-REC-003 / FR-REC-004 / FR-REC-005 / FR-REC-006 / FR-REC-007 / FR-REC-010 / FR-REC-011 / NFR-PRIV-002 / NFR-ARCH-001 / NFR-ARCH-005 |
| G25 | 心动第二源 | `ios-v3/Packages/*/Sources/**`、`ios-v3/App/**`（R1 全仓白名单；R2 只扫 `JZFeatures/Player/**` 与 `JZFeatures/Settings/**`；R3 只扫 `JZFeatures/Player/**`、`JZFeatures/Settings/**`、`JZDomain/Heartbeat/**`、`JZDomain/Stream/HeartbeatStreamResolver.swift`；R4a 扫 `JZCore/Heartbeat*`、`Policies/Heartbeat*`、`JZDomain/Heartbeat/**`、桥、Player/Settings；R4b 扫全部被扫描文件；R5 只扫 `JZDomain/Heartbeat/**` + 桥；R6a 扫 `JZCore/Heartbeat*`，R6b 扫 `JZDomain/Heartbeat/**`；R7a 扫 `JZDomain/Heartbeat/**`，R7b 扫 `JZFeatures/**`；R8 扫全部 `ios-v3/Packages/*/Sources/**`） | FR-HB-001~008 / FR-SET-008 / FR-PLAY-003 / NFR-ARCH-001 / NFR-ARCH-002 / NFR-ARCH-004 / NFR-ARCH-005 / NFR-REL-001 |

统一输出格式：`path:line: [Gxx] message`；统一退出码：`0` = 绿，`1` = 红，`2` = 闸无法执行。

## G01 内联数字

- **抓什么**：超时 / 预算 / 上限 / 阈值类的数字字面量出现在 `TimeBudget` 或 `Policies` 之外（旧版 38 处 / 12 种取值的复发点）。
- **口径（可执行的那一句）**：去注释、去字符串后，`0`/`1` 以外的数字字面量出现在下列任一上下文即红：
  1. 变量/常量赋值，名字命中关键词表：`let timeout = 8`、`private let maxRetries: Int = 3`；
  2. 函数默认参数，名字命中：`func fetch(timeout: TimeInterval = 5)`；
  3. 时间单位调用：`Duration.seconds(8)`、`.milliseconds(2500)`、`TimeInterval = 15`；
  4. 命名实参，名字命中：`fetch(url, timeout: 12)`、`retry: 2`、`limit: 20`。

  关键词表：`timeout deadline budget interval delay retry retries maxAttempts maxCount maxRetries capacity limit threshold tolerance duration milliseconds seconds ms secs`。名字按 camelCase / 下划线拆词后命中（`maxRetries`、`searchTimeoutSeconds`），或整名命中（`maxCount`）。
- **允许的位置**：`ios-v3/Packages/JZCoreKit/Sources/JZCore/Time.swift`（`TimeBudget` 表）、路径含 `/Policies/`、文件名以 `Policies` 开头。
- **逃逸标记**：`// gate-g01-ok`，**必须与违规同一行**（写上一行不算）。
- **对应 NFR**：NFR-ARCH-007（阈值集中：超时、上限、步进、重试次数只许引用唯一常量表）。
- **考试**：`g01_inline_numbers_test.py`。红样本 = 5 种违规写法逐行被抓；绿样本 = Time.swift 预算 / Policies / `0,1` / 注释与字符串里的数字 / 不命中关键词的普通常量 / Tests 目录；另验同行逃逸绿、上一行逃逸仍红。

## G02 视图层禁用 API

- **抓什么**：视图层直接碰网络、文件、系统计时、存储，或 import 实现层（旧版「视图层费手段」的复发点）。
- **口径（可执行的那一句）**：去注释、去字符串后，`JZFeatures` / `JZUI` 里出现下列任一 token 即红：
  `import AVFoundation`、`import UIKit`、`import WebKit`、`import JZNetwork`、`import JZPlatform`、`import JZAudio`、`URLSession`、`URL(string:`、`FileManager`、`UserDefaults`、`Timer`（整词匹配，`PlaybackTimer` 这类自定义名字不算）。
  允许：`import SwiftUI / JZCore / JZDomain / JZUI` —— 视图只调 Domain 的协议与用例。
- **逃逸标记**：`// gate-g02-ok`，必须与违规同一行。
- **对应 NFR**：NFR-ARCH-005（视图层不做业务判定）；架构 §2.1 依赖方向、§7.5 禁止清单、§8.8 视图层禁令。
- **考试**：`g02_view_layer_apis_test.py`。红样本 = `import AVFoundation`、`URL(string:`、`UserDefaults` 分别被抓；绿样本 = 只 import SwiftUI/JZCore/JZDomain/JZUI 的普通视图；范围样本 = JZNetwork 用 URLSession/FileManager/Timer 必须绿（实现层允许碰，闸只管视图层）；另验逃逸标记。

## G03 静默失败

- **抓什么**：把失败吞掉的两种写法 —— `try?` 与空 `catch { }`（旧版 429 处 `try?` 的复发点）。
- **口径（可执行的那一句）**：去注释、去字符串后，① `try` 后面跟 `?`；② `catch` 的花括号里没有任何语句（`catch {}`、`catch { }`、跨行空 catch）→ 红。
  允许：`catch { return }`、`catch { throw ... }`、`catch let error { report(error) }` 等有语句的 catch —— 失败必须映射成 `AppFailure` 并向上返回。
- **逃逸标记**：`// gate-g03-ok`。`try?` 标在同一行；空 catch 标在 catch 起始行到 `}` 之间任一行即可。
- **对应 NFR**：NFR-REL-001（失败可见，禁止静默与假成功）；架构 §7.5 禁止清单。
- **考试**：`g03_silent_failure_test.py`。红样本 = `try?` / `catch {}` / `catch { }` / 跨行空 catch 逐行被抓；绿样本 = `try await`、`catch { return }`、`catch { throw ... }`、`catch let error { ... }`；范围样本 = JZUI 里的 `try?` 必须绿；另验两种逃逸标记。

## G05 单例白名单

- **抓什么**：新增的全局单例 / 可写全局 —— `public static let shared`、`static var shared`、`nonisolated static let shared`、`static private(set) var shared`、`class var shared`、`static let instance = …`，以及**文件级（花括号深度 0）的 `var`**（例：`var globalSettings = SettingsStore()`）。
- **为什么编译器管不了**：`static let shared = SettingsStore()` 与「`AppContainer` 构造一次再往下注入」都是合法 Swift，编译结果一模一样；编译器不问这个实例到底有几份。旧版两份 `SettingsStore`（`play_mode` / `quality` 两个真值源）就是第二个 `shared` 长出来的。
- **口径边界（会抓 / 不抓）**：名字按整词判，`sharedDefaults` / `instanceCount` / `myShared` 不算；`static var` 的其它名字（例：`public static var barItems` 计算属性）、`static let` 普通常量（例：`static let iso8601 = ISO8601DateFormatter()`）、普通实例属性、`@State` / `@Environment` / `@AppStorage` 都不抓 —— 本闸只认「单例命名（shared/instance）」和「文件级可写 `var`」两类。
- **逃逸标记**：`// singleton-ok`，**必须与违规同一行**；标记后写清「唯一持有者是谁、为什么必须单例」。它只放行同一行的那一个声明，不放行同文件其它行。
- **对应 NFR**：NFR-ARCH-013（全局状态收敛：核心服务经唯一入口暴露，禁止多处各自持有可写副本）；架构 §5.13、§11.4。
- **考试**：`g05_singleton_whitelist_test.py`。红样本 = 六种单例写法（含 `private(set)` / `class var`）逐行被抓 + 文件级 `var` 被抓；绿样本 = 注入式写法、`static let` 普通常量、注释/字符串里的写法、`sharedDefaults` 不误伤、类型内部 `var` 不误伤；范围样本 = Widget / Tests 绿（闸只管 Sources 与 App）；另验同行逃逸绿、标记只放行同一行。

## G10 诊断进判断

- **抓什么**：`Diagnostics` 的读 API（`recent` / `recentEntries` / `export` / `read` / `entries`）出现在诊断实现文件之外 —— 产品逻辑拿诊断读数做判断（旧版「下载列表有时 80 行、有时 8 行」的复发点）。
- **为什么编译器管不了**：读诊断和写诊断都是合法方法调用，类型系统不会问「这个读值有没有进 `if`」。结构解是端口只写（架构 §5.14 的 `DiagnosticsWriting`），本闸兜文本级残余。
- **口径（可执行的那一句）**：去注释、去字符串后，① 任何 `.recent(` 与 `.recentEntries(` 都红（这两个名字在本仓库唯一指向诊断缓冲，包括 `DiagnosticsLive().recent(`、`reader.recentEntries(`、`source.recentEntries(`）；② `.export(` / `.read(` / `.entries(` 在**接收者链含 `diagnostic` / `diag` / `export`** 时红（`diagnostics.read(`、`container.diagnostics.export(`、`exporter.export(`），`fileStore.read(at:)` 这类普通读取不误伤。
- **允许清单**：只有 `ios-v3/Packages/JZMusicAdapters/Sources/JZPlatform/DiagnosticsLive.swift`（整文件跳过，唯一的合法实现处）。**别往路径白名单里加文件** —— 加多了闸就退化成一张名单。
- **新增合法读点怎么做（M1 导出页 / M5-S4 播放诊断页）**：在读取那一行写 `// diagnostics-read-ok`，并写清「给哪个页面/探针用、为什么不会进业务分支」。M1 的 Diagnostics 导出页读 `recent` / `export` 时会红，标了标记即放行；M5-S4 新增的 `recentEntries`（`DiagnosticsReading.recentEntries(limit:)`，给播放诊断页/关于页展示）当前合法读点是 `JZFeatures/Settings/PlaybackDiagnosticsModel.swift` 的刷新行（同行标 `// diagnostics-read-ok 播放诊断页只展示，不进任何业务分支`）；**合法读点 = 文件里的显式标记 + 用途说明，不是路径白名单**。
- **逃逸标记**：`// diagnostics-read-ok`，必须与读取调用同一行。
- **对应 NFR**：NFR-ARCH-005（视图不做业务判定；诊断读数不得进入判断分支）；架构 §5.14、§11.4。
- **考试**：`g10_diagnostics_read_test.py`。红样本 = 视图模型 `diagnostics.recent(`、`exporter.export(`、`container.diagnostics.read(`、`.entries(`、临时构造 `DiagnosticsLive().recent(`、无标记的 `reader.recentEntries(` 与任意接收者 `buffer.recentEntries(`（含标记写在上一行仍红）；绿样本 = `diagnostics.record(...)`（写）与 `files.read(at:)`（普通读）必须绿 —— 防误伤；同行标记的 `reader.recentEntries(` 与 `DiagnosticsReading` 协议声明绿；白名单文件实现 `recent` / `recentEntries` 绿；注释/字符串绿；Widget 越界绿；另验同行逃逸绿、标记写在上一行仍红。
- **已知限制**：`export` / `read` / `entries` 三个名字太通用，只按接收者判 —— `let p = container.diagnostics; p.entries()` 这种先赋别名再读的写法抓不到（`recent` / `recentEntries` 不受影响：任何 `.recent(` / `.recentEntries(` 都红）。结构解仍是「产品逻辑拿到的端口只有写口」。

## G13 文档追溯

- **抓什么**：改了业务源码，但同一次变更没改需求文档、也没登记豁免（「代码改了文档没改」，NFR-ARCH-010）。
- **口径（可执行的那一句）**：
  - 业务源码 = `ios-v3/Packages/*/Sources/**/*.swift` 与 `ios-v3/App/**/*.swift`；
    排除 `Package.swift`、`**/Tests/**`、`**/Resources/**`，以及 M0 基建默认豁免
    `ios-v3/App/JZMusicApp.swift` / `AppDelegate.swift` / `AppContainer.swift`（骨架期入口/组合根不是行为改动）；
  - 变更清单里只要有业务源码，就必须同时有 `docs/requirements/**` 的变更，或该文件被
    `docs/requirements/TRACE-EXEMPT.txt` 的某一行 glob 命中；否则每一处未覆盖的业务文件报一条红。
- **防「闸自己开洞」**：`TRACE-EXEMPT.txt` 自身的改动**不算**「改了需求文档」；本次变更里**新加的豁免行**
  也不能放行同一笔业务改动 —— 只认基线（`git show <base>:docs/requirements/TRACE-EXEMPT.txt`）里已有、
  且现在还在的豁免行。取不到基线（临时目录 / 没有 git / 文件在基线不存在）时按**空豁免**处理（保守，不授权）。
  要新增豁免，先单独提交豁免登记（单独一次变更），再改业务代码。
- **纯重命名不算行为改动**：`git diff --name-status -M` 里标成 `R100` 的（内容一字未变的移动/包拆分）
  直接放行 —— 移动文件不需要改需求文档；`R<100`（边移动边改内容）或 `A`/`D` 仍按改动处理，照常追溯。
- **变更清单怎么来**：
  - `--changed a,b,c`：显式覆盖（逗号分隔、相对仓库根）—— 考试与临时检查用；
  - 默认 git：基线 = `--base <rev>`，缺省 `git merge-base HEAD origin/main`，取不到退回 `HEAD~1`；
    比较 `git diff --name-only <base>...HEAD`（**只看提交**，CI 语义）；
  - `--worktree`：把工作区已跟踪文件的改动也算进来（本地预检；未 `git add` 的新文件不算）。
- **`docs/requirements/TRACE-EXEMPT.txt` 格式**：每行 `glob  理由`，`#` 开头的整行是注释。
  glob 按仓库相对路径匹配：`*`/`?`/`[...]` **不跨 `/`**，`**` 跨目录（`.../JZCore/*.swift` 不豁免
  `.../JZCore/Sub/Foo.swift`，要递归得写 `.../JZCore/**`）。只写 glob 不写理由 = 红
  （无理由的豁免三个月后没人敢删，也没人知道它为什么在）。例：

  ```
  # 纯 M0 基建 / 构建脚本改动，不涉及用户可见行为
  ios-v3/Packages/JZCoreKit/Sources/JZCore/*.swift  M0 骨架期常量表，行为未定义
  ```
- **逃逸标记**：无（豁免只能通过 `TRACE-EXEMPT.txt` 或同一次改 `docs/requirements/**`，保证可追溯）。
- **对应 NFR**：NFR-ARCH-010（文档即唯一来源）；架构 §11.4 / §11.6。
- **考试**：`g13_doc_trace_test.py`。① 业务文件 + 豁免命中 → 绿；② 业务文件 + `docs/requirements` 变更 → 绿；③ 业务文件无豁免无文档 → 红且报出具体文件；④ 只改 `Package.swift` / Tests / Resources / App 基建 → 绿；⑤ 豁免只写 glob 不写理由 → 红；⑥ 豁免 glob 不命中 → 红；⑦ 有 git 时验证默认检测（`origin/main` 不存在时退回 `HEAD~1`）能抓到业务改动、`--base HEAD` 为绿；⑧ 业务改动 + 只改 `TRACE-EXEMPT.txt`（新加命中行）→ 红；⑨ 业务改动 + 动过 `TRACE-EXEMPT.txt`、但命中原有豁免行 → 绿；⑩ 业务改动 + `TRACE-EXEMPT.txt` + 真需求文档 → 绿；⑪ 豁免 glob：`*` 不跨 `/`（嵌套文件仍红）、`**` 递归（嵌套文件绿）。

## 怎么跑

```bash
# 仓库根目录：21 道闸 + 21 场考试，全绿 exit 0
python tools/gates/run_all.py

# 单道闸（也能独立跑）
python tools/gates/g01_inline_numbers.py --root <repo>
python tools/gates/g02_view_layer_apis.py --root <repo>
python tools/gates/g03_silent_failure.py --root <repo>
python tools/gates/g05_singleton_whitelist.py --root <repo>
python tools/gates/g10_diagnostics_read.py --root <repo>
python tools/gates/g13_doc_trace.py --root <repo>
python tools/gates/g13_doc_trace.py --root <repo> --changed "ios-v3/App/X.swift,docs/requirements/Y.md"
python tools/gates/g13_doc_trace.py --root <repo> --base origin/main
python tools/gates/g13_doc_trace.py --root <repo> --worktree
python tools/gates/g21_settings_second_source.py --root <repo>
python tools/gates/g22_discover_second_source.py --root <repo>
python tools/gates/g23_bili_identity.py --root <repo>
python tools/gates/g24_recognize_second_source.py --root <repo>
python tools/gates/g25_heartbeat_second_source.py --root <repo>

# 单场考试
python tools/gates/g01_inline_numbers_test.py
python tools/gates/g05_singleton_whitelist_test.py
python tools/gates/g10_diagnostics_read_test.py
python tools/gates/g21_settings_second_source_test.py
python tools/gates/g22_discover_second_source_test.py
python tools/gates/g23_bili_identity_test.py
python tools/gates/g24_recognize_second_source_test.py
python tools/gates/g25_heartbeat_second_source_test.py
```

- 只用 Python 3 标准库，不联网；考试全部在 `tempfile` 临时目录里造样本，**不写仓库内文件**。
- 单次全跑约 60–100 秒（42 项，每项一个 Python 子进程；G17/G18/G20/G21/G22/G23/G24/G25 的考试各起多组红/绿样本子进程，G13 走 git）。变慢先看单项耗时。
- 全部脚本 `python -m py_compile` 通过。

## 范围与已知限制（别把闸当编译器）

- **空仓即绿**：`ios-v3/` 还没建或目标目录没有 Swift 文件时，各闸返回绿（没有文件 = 没有违规），这是 M0 早期的预期行为；有文件后按上面的口径判。
- **G01 是文本级启发式**，不是完整语义分析：它只认上面四种写法 + 关键词命名；`let t = 8` 这类"故意起一个不含关键词的名字"能绕过。真正的第一道防线是 `Deadline` / `TimeBudget` 的 API 不收数字（架构 §5.1），G01 只兜残余。
- **扫描器支持**：`//`、`/* */`（含 Swift 嵌套块注释）、`"..."`（含 `\` 转义与 `\(...)` 插值）、`"""..."""`。**不支持** raw string（`#"..."#`）—— 遇到时按普通字符串粗判，数字可能漏扫。
- **G03 的 `Timer` 类误伤不存在**：G02 用整词匹配，`TimerPublisher` / `PlaybackTimer` 不会命中。
- 闸只认文本，对生成代码 / 注释掉的代码 / `#if` 分支不做区分；确需特例用对应逃逸标记并在旁边写一句原因。
- 接入 CI：在 M0 的 `verify.sh` / CI job 里加一行 `python tools/gates/run_all.py`；本目录不修改 `.github/`。

## G19 依赖方向

- **抓什么**：`Sources` 里 import 了本仓库模块（任一 target 名 / product 名）却没在 `Package.swift` 里声明依赖；或 `.product(name:package:)` 用了包级 dependencies 没声明的包。
- **为什么需要它（证据）**：2026-12-13 A-1 演练（CI run #8，带对照实验）：`JZFeatures import JZNetwork`（跨包未声明）、`Widget import JZUI`（跨包 product 未声明）、`JZAudio import JZNetwork`（同包兄弟）在 **Xcode 打包构建里全部编译通过**；同样写法本机 SwiftPM `swift build` 报 `no such module`。SwiftPM 依赖图在打包链路上不生效 —— 所以"编译器强制边界"不能作为唯一防线。
- **口径（可执行的那一句）**：解析 `ios-v3/Packages/*/Package.swift` 的 `.package(path:)` / `.target(name:dependencies:)` / `.library(name:targets:)`；每个 target 的允许模块 = 同包 target 依赖 + `.product(...)` 的 product 名；扫 `Sources/<target>/**/*.swift` 的 `import`，import 的若是本仓库模块名且不在允许集合 → 红。系统框架不在本闸范围（归 G02）。
- **逃逸标记**：`// gate-g19-ok`，必须与 import 同一行。
- **对应 NFR**：NFR-ARCH-002（依赖方向）/ NFR-ARCH-005（视图层禁令）；架构 §2.1、ADR-16。
- **考试**：`g19_dependency_direction_test.py`。合规树绿；同包兄弟未声明红；跨包 product 未声明红；缺包级依赖红；同行逃逸绿；系统框架绿；Tests 目录不扫；空仓库 exit 2（不许静默绿）。

## G17 收藏第二源

- **抓什么**：Features 层自持收藏集合（`var favorites: [Track]` / `@State private var favorites`）、绕过 `MigrationPaths` 直写收藏/最近/识曲历史的文件路径、或在 `JZDomain/Library` 之外另建 `FavoriteStore` 类 —— 旧版「心形四处不同步、两个收藏状态源」的病根。
- **为什么编译器管不了**：上面全是合法 Swift，编译结果和正确写法一模一样；`@State private var favorites` 与「读 `FavoriteModel` 的投影」在类型系统里没有区别。结构解是 `LibraryStore` 唯一可写 + `FavoriteState` 唯一投影（v3-M5 S1-1，§5.5），本闸兜文本级残余（§11.4）。
- **口径（可执行的那一句）**：去注释后的代码，下列任一命中即红：
  1. `JZFeatures/**` 里 `var` / `let` 声明名为收藏集合的属性，名字命中 `favorites` / `favoriteIDs` / `favoriteIds` / `favoriteKeys` / `favoriteSet` / `favoriteEntries`，且不是 `private(set)` → 红。放行：`private(set)`（只读投影），以及显式类型是 `FavoriteModel` / `FavoriteReading` / `any FavoriteReading` 的注入属性（视图拿同一份模型，不是第二份集合）；但 `= FavoriteModel(...)` 现场自建第二份模型仍是红。
  2. `JZFeatures/**` 里 `@State` / `@Published` 修饰上述名字 → 红（视图自持第二份收藏）。
  3. `Sources` / `App` 里出现字符串字面量 `Data/Favorites.json` / `Data/RecentPlays.json` / `Data/RecognizeHistory.json` → 红 —— 路径只许来自 `MigrationPaths.newFile(for:)`。允许 `Sources/JZDomain/Library/`（唯一实现处）与声明 `MigrationPaths` 类型本身的文件（路径字面量的唯一定义处，当前是 `JZDomain/MigrationModels.swift`）。
  4. `Sources` / `App` 里声明类型名命中 `FavoriteStore` / `FavoritesStore` / `FavoriteRepository` / `FavoritesManager` / `FavoriteCache` / `FavoritePersist` → 红 —— 只许出现在 `Sources/JZDomain/Library/`（`LibraryStore` 是唯一可写收藏）。
- **逃逸标记**：`// gate-g17-ok`，**必须与违规同一行**（写上一行不算）。
- **对应 NFR**：NFR-ARCH-001（单一真值源）；FR-FAV-001（收藏态任何界面实时一致）；v3-M5 S1-1；架构 §5.5 / §11.4。
- **考试**：`g17_favorite_second_source_test.py`。红样本 = `var favorites: [FavoriteEntry]` / `let favoriteIDs: Set<TrackID>` / `let favorites: FavoriteModel = FavoriteModel(...)`（自建第二份模型）/ `@State private var favoriteSet` / `@Published var favorites` / 硬编码三条库数据路径 / 非 Library 的 `FavoriteStore` 与 App 里的 `FavoriteCache`，逐条被抓；绿样本 = `FavoriteModel` 的 `private(set) var state / entries / favorites`、视图注入 `private let favorites: FavoriteModel`、`LibraryStore` 自身、`MigrationPaths` 定义文件、注释与块注释里的同样文本、Tests 目录、`favoriteButton` / `favoritesLabel` / `AppTab.favorites` 不误伤；另验同行逃逸绿、上一行逃逸仍红、空仓库/没有 ios-v3/根不存在与既有闸一致（绿/绿/exit 2）。
- **已知限制**：只认同一行写法（`@State` 与属性名分开两行抓不到）；`let favorites = …` 这类局部临时变量也会红（文本级不区分存储属性与局部变量），确属瞬时局部时同行标 `// gate-g17-ok` 并写清原因。

## G18 下载第二源

- **抓什么**：下载记录路径被第二处硬编码、视图层现场造下载引擎/记录存储、视图自己算或手改进度、状态字符串在 Domain 之外被当落盘映射 —— 旧版「下载页和播放页各算各的、记录格式两套」的病根。
- **为什么编译器管不了**：`DownloadEngine(...)`、`"Data/Downloads.json"`、`status: "completed"`、`item.progress = ...` 全是合法 Swift，编译结果和正确写法一模一样；编译器不问「下载记录到底有几个真值源、进度是谁算的」。结构解是 `DownloadServing` 唯一入口 + `DownloadRecordCodec` 唯一落盘映射（v3-M5 S2，§5.10），本闸兜文本级残余（§11.4）。
- **口径（可执行的那一句）**：去注释后的代码 + 字符串字面量，下列任一命中即红：
  1. 字符串字面量 `Data/Downloads.json`、代码里的 `DownloadPolicies.recordsPath`，出现在 `Sources/JZDomain/Download/` 之外 → 红。允许两个唯一定义处：`Sources/JZCore/` 里声明 `DownloadPolicies` 的文件（记录路径常量的定义处）与 `Sources/JZDomain/` 里声明 `MigrationPaths` 的文件（迁移类别 → 历史路径的定义处，与 G17 同口径）；同名类型在别处声明（遮蔽）不算定义处，仍红。
  2. `JZFeatures/**` 里构造 `DownloadEngine(` / `DownloadRecordStore(` → 红（视图只许拿 `DownloadServing` / `DownloadModel`；引擎与记录存储在 `AppContainer` 组合根构造一次）。
  3. `JZFeatures/**` 里构造 `DownloadProgress(`、手改 `.progress =`、或拿 `receivedBytes` / `expectedBytes` 自己做除法 → 红（进度只有一个产生方 `DownloadMachine`；视图只读 `item.progress.fraction`，体积文案只调 `ByteText`）。
  4. `Sources` / `App` 里字符串字面量恰为 `completed` / `downloading`，且同一行出现写盘/映射入口 `status:` / `persisted:`（含 `"status":` 字典键）→ 红；`Sources/JZDomain/**` 是唯一允许处（状态编解码与迁移都在 Domain 内）。旧版的 `pending` 不在关键词里 —— 它由 `DownloadStatus(persisted:)` 统一映射。
- **允许清单（只认这三个定义处，别扩）**：`Sources/JZDomain/Download/`（记录实现唯一处）、`Sources/JZCore/` 里声明 `DownloadPolicies` 的文件（路径常量唯一定义处）、`Sources/JZDomain/` 里声明 `MigrationPaths` 的文件（历史路径唯一定义处）。
- **逃逸标记**：`// gate-g18-ok`，**必须与违规同一行**（写上一行不算）。
- **对应 NFR**：NFR-ARCH-001（单一真值源）；FR-DL-001（下载入口唯一）/ FR-DL-008（下载页主体与记录）；v3-M5 S2；架构 §5.10 / §11.4。
- **考试**：`g18_download_second_source_test.py`。红样本 = `JZFeatures` / `JZPlatform` / `App` 里的记录路径字面量、`JZDomain/Library` 引用 `recordsPath`、`JZFeatures` 里用同名类型遮蔽 `DownloadPolicies` / `MigrationPaths` 再写路径、`JZFeatures` 造 `DownloadEngine` / `DownloadRecordStore`、`JZFeatures` 造 `DownloadProgress` / 手改 `.progress` / 自己除字节、`DownloadRecord(status: "completed")` / `DownloadStatus(persisted: "downloading")` / `["status": "completed"]`，逐条被抓；绿样本 = `JZDomain/Download` 记录实现、`JZCore` 里的 `DownloadPolicies` 声明文件、`JZDomain` 里的 `MigrationPaths` 声明文件、注入 `any DownloadServing` 的视图（读 `fraction` + `ByteText` + `ProgressView`）、JZDomain 里的状态映射、JZPlatform 对旧记录的只读比较、App 组合根造 `DownloadEngine`、注释/块注释、Tests 目录、`status: .completed` 枚举写法、同行逃逸；另验上一行逃逸仍红、空仓库/没有 ios-v3/根不存在与既有闸一致（绿/绿/exit 2）。
- **已知限制**：字符串按「恰为 `completed` / `downloading`」判，且要求 `status:` / `persisted:` 在同一行 —— `let raw = "completed"; DownloadStatus(persisted: raw)` 这种先赋值再映射抓不到（结构解仍是 `DownloadStatus(persisted:)` 统一入口）。只读比较（`record.status == "completed"`）不算持久化入口、不抓：`JZPlatform/LocalAudioLocator` 现在直接读旧记录的 status 找本地文件，若要收口到 `DownloadRecordCodec` 需改实现层（本闸只管写盘侧的第二套映射）。

## G20 导入第二源

- **规则**：`g20_import_second_source.py`。抓四类「本地导入出现第二套」的病根：
  1. **列表第二源**：字符串字面量 `LocalLibrary.json` / `Import(s).json` / `LocalTracks.json` / `LocalMusic.json`（带不带 `Data/` 前缀都算）→ 红
     （本地文件列表唯一真值源是 `Data/Downloads.json`）；`JZFeatures/**` 自持 `[DownloadItem]`/`[ImportedRecord…]` 存储属性（`private(set)`/计算属性/只读投影放行）→ 红。
  2. **导入第二套**：`JZFeatures/**` 构造 `…ImportEngine(` / `…LocalLibrary…(` / 自己 `copyItem(` → 红；`UIDocumentPickerViewController` 只许在 `Sources/JZPlatform/`。
  3. **标签写入口唯一**：`TagWritingPort` 的实现/conformance 与 `TagContainerEditor` 的类型声明只许在 `Sources/JZDomain/LocalLibrary/`（含 `TagContainers/`）与 `Sources/JZPlatform/`；
     `JZFeatures/**` 出现 `.rewrite(` 或构造 `TagFieldSet(` → 红（UI 只许调 `LocalLibraryServing.writeback`）。
  4. **同一首判定**（只在 `JZDomain/LocalLibrary/`）：自造 `similarity`/`levenshtein`/`…distance(`/元数据字段 `.contains(` → 红，同一行出现 `IdentityEngine` 放行（FR-LIB-008 必须复用身份引擎）。
- **逃逸标记**：`// gate-g20-ok`，必须与违规同一行。
- **考试**：`g20_import_second_source_test.py`（23 条红样本 + 14 条绿样本 + 3 条环境断言）。
- **已知限制**：多行写法（`@State` 与属性名分行、`.rewrite` 与 `(` 分行）抓不到；`let f = editor.rewrite` 这类别名绕过抓不到；
  第二列表文件名只认四个已知病根名；规则 ④ 的 `.contains` 只在接收者名字是元数据字段时抓，先赋别名抓不到。

## G21 设置第二源

- **抓什么**：设置长出第二份真值源 —— `JZFeatures/**` 绕过 `SettingsStore` 自存偏好（`UserDefaults` / `@AppStorage`）、在组合根之外自建 `SettingsStore`、在别处硬编码 `Data/Settings.json` 或旧版/私设设置键（`player.lyricFont` 等）—— 旧版「两份 `SettingsStore` 导致开关看起来没生效」与「播放页字号自带 `UserDefaults` 第二源」的病根。
- **为什么编译器管不了**：`UserDefaults.standard`、`@AppStorage`、`SettingsStore(...)`、`"Data/Settings.json"`、`"play_mode"` 全是合法 Swift，编译结果和正确写法一模一样；编译器不问「这份设置到底有几个真值源、键字面量从哪来」。结构解是 `SettingsStore` 唯一实例（只在 `AppContainer` 组合根构造一次）+ 类型化 `SettingKey` / `SettingsPolicies`（v3-M5 S4，§5.13），本闸兜文本级残余（§11.4）。
- **口径（可执行的那一句）**：去注释、去字符串后的代码 + 字符串字面量，下列任一命中即红：
  1. `JZFeatures/**` 出现 `UserDefaults` 或 `@AppStorage` → 红（设置只许经 `SettingsStore` / `SettingKey`；`// gate-g02-ok` 不放行 G21）。
  2. `JZFeatures/**` 构造 `SettingsStore(`（含 `SettingsStore.init(`）→ 红（唯一实例只在 `AppContainer` 组合根构造一次；Feature 层只经模型读写）。
  3. 字符串字面量恰为 `Data/Settings.json`，且所在文件没有声明 `enum MigrationPaths` → 红（设置文件路径只许来自 `MigrationPaths.settings`；定义处按「文件里声明 `enum MigrationPaths`」识别，不写死路径白名单；只在注释里写 `enum MigrationPaths` 或用 `struct` 都不算定义处）。
  4. 字符串字面量恰为 17 个旧版/私设键之一：`appearance` / `lyrics_font` / `rec_seconds` / `wifi_only` / `bg_download` / `icloud_backup` / `lyrics_cache_limit` / `playback_cache_limit` / `car_auto_play` / `heartbeat_old_share` / `lyric_offset_by_song` / `lyric_offset_ms` / `play_mode` / `quality` / `download_folder_name` / `download_folder_bookmark` / `player.lyricFont` → 红；键只许来自 `SettingKey` / `SettingsPolicies.legacyKey(for:)`。
- **允许集合（写明理由，别扩）**：
  - `ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/SettingsPolicies.swift` 的 `legacyKey(for:)` 函数体：旧版 key → `SettingKey` 的唯一映射表；只放行 16 个旧版键的映射，`player.lyricFont` 是 v3 私设键，即使写进 legacyKey 也红。
  - `ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/**` 里的 `"quality"`：上游 HTTP 请求体 JSON 字段名（协议字段，不是设置键；当前出现在 `Stream/StreamEndpoints.swift` 的 3 处请求体）。`quality` 在其它目录仍红；`JZNetwork` 里其它 16 个键也红。
  - `Data/Settings.json` 的定义处：按「文件里声明 `enum MigrationPaths`」识别（当前 `JZDomain/MigrationModels.swift`），不写死路径白名单。
  - 扫描范围：`ios-v3/Packages/*/Sources/**/*.swift`、`ios-v3/App/**/*.swift`（规则 ①② 只扫 `JZFeatures/**`；Tests 不扫）。
- **逃逸标记**：`// gate-g21-ok`，**必须与违规同一行**，且标记后必须写理由（如 `// gate-g21-ok 迁移期临时兼容，S4 收口删除`）；写上一行不算，只写标记不写理由不算，写在字符串里的同形文本不算注释逃逸，`gate-g02-ok` 不能放行 G21。
- **对应 NFR**：FR-SET-013（设置唯一实例）/ NFR-ARCH-013（全局状态收敛）/ NFR-ARCH-001（单一真值源）；v3-M5 S4；架构 §5.13 / §11.4。
- **考试**：`g21_settings_second_source_test.py`（23 组红样本 + 11 组绿样本 + 3 条环境断言；其中 17 个键字面量在 Features 与 JZDomain 各逐键断言，共 34 个键样本）。红样本 = `UserDefaults`（含带 `gate-g02-ok` 仍红）/ `@AppStorage`（含带 `gate-g02-ok`）/ Features 造 `SettingsStore(` 与 `SettingsStore.init(` / `Data/Settings.json` 在 Features·JZPlatform·JZDomain·App / 只在注释里写 `enum MigrationPaths` / `struct MigrationPaths` 冒充定义处 / 17 个键在 Features 与 JZDomain 非定义处 / legacyKey 表外写键 / `player.lyricFont` 在 Feature 与 legacyKey 表内 / `quality` 出 JZNetwork / JZNetwork 里非 quality 键 / App 里键 / 字符串里的 `// gate-g21-ok` 标记；绿样本 = `SettingsStore` 实现文件、`AppContainer` 组合根、`MigrationPaths` 声明文件（故意换目录，证明不是路径白名单）、`SettingsPolicies` legacyKey 表（16 个旧版键 + quality）、`SettingsModel` 用枚举键 + 注入、修好后的 `PlayerModel` 注入 `SettingsStore`、注释/块注释/非 key 字符串/普通中文文案、Tests、JZNetwork 的 `quality` 协议字段、同行逃逸（Features 四规则 + JZDomain 旧键）；另验上一行逃逸仍红、裸标记仍红、空仓库/没有 ios-v3/根不存在与既有闸一致（绿/绿/exit 2）。
- **已知限制**：
  - 字面量按「恰等」判：`"Data/" + "Settings.json"`、`"\(base)/Data/Settings.json"`、`"appear" + "ance"`、`"player.lyricFont"` 拆段拼接、`UserDefaults` 与 `.standard` 分行等抓不到；
  - 规则 ①② 只扫 `JZFeatures/**`：`JZDomain` / `JZPlatform` / `App` 若另建 `SettingsStore` 或直接碰 `UserDefaults` 不归本闸（单例归 G05，组合根纪律靠评审/测试）；
  - 别处重新声明同名 `enum MigrationPaths` 并写路径字面量会被当作定义处放行（与 G17/G18 同口径）；
  - `legacyKey` 允许处按 `SettingsPolicies.swift` 的固定路径 + 函数体定位；若该文件迁移，本闸会立刻在自身报红（需同步改闸，不会静默放行）；
  - 键字面量只认 17 个已知旧版/私设 key；新造键名（如 `"foo_bar"`）、`@AppStorage` 之外的属性包装器（自建 `@SettingsBacked`）与别名绕过抓不到；
  - raw string（`#"..."#`）与正则字面量不做完整 Swift 词法（同 `gate_util` 扫描器口径）。

## G22 发现第二源

- **抓什么**：发现页长出第二份真值源 / 第二套判定 / 假数据兜底 —— `JZFeatures` 自持或构造发现缓存（`DiscoverCache*`）、`JZNetwork` 适配器顺手读写缓存、`JZFeatures/Discover/Home` 自写显隐/空/失败判定（`DiscoverPolicies` / `DiscoverDisplayPolicy` / `.hidden` / `.stale` / `.failed` / `isEmpty`）、发现代码继承旧版种子词兜底/猜你喜欢/内置目录（`hotSeedWords` / `DiscoverCatalog` / `guessKeywords` / `guessSignature`）、demo 夹具与调试环境变量（`DemoDiscover*` / `JZ_DISCOVER_*` / `JZ_DEMO*`）渗进产品包 —— 旧版「视图管缓存、热歌失败拿种子词凑、Home 自己判空/判隐藏」的病根。
- **为什么编译器管不了**：`DiscoverCache(...)`、`DiscoverPolicies.rule(for:)`、`display == .hidden`、`items.isEmpty`、`hotSeedWords`、`environment["JZ_DISCOVER_FAIL"]` 全是合法 Swift，编译结果和正确写法一模一样；编译器不问「发现缓存有几个读写口、显隐/空/失败由谁判、失败时会不会偷偷造内容、demo 开关会不会进 Release」。结构解是缓存只经 `DiscoverCacheBacking`（JZDomain 引擎读写、JZPlatform 唯一 live 实现）、策略唯一在 `DiscoverPolicies` / `DiscoverDisplayPolicy`（JZCore，§2.3）、失败走失败行/隐藏而不造假（§0.1 D3/D6/D14）、demo 只放 App/UITests（§2.8），本闸兜文本级残余（§11.4）。
- **口径（可执行的那一句）**：R1–R4 判去注释、去字符串后的代码；R5 判去注释后的代码 + 字符串字面量（环境变量名在 Swift 里就是字符串）。下列任一命中即红：
  1. **R1** `JZFeatures/**` 出现 `DiscoverCache` / `DiscoverCacheLive` / `DiscoverCacheBacking` / `DiscoverCacheEnvelope` / `DiscoverCacheKey` / `DiscoverCacheCodec`（整词）→ 红（发现缓存只许 Domain 引擎经注入端口读写；Feature 只读模型）。`DiscoverCacheCodec` 是实际落盘代码里的缓存编解码入口（`JZDomain/Discover/DiscoverCache.swift`，M6-S1 接入时确认）：约定的 5 个 token 不含它，但 Feature/Network 一旦引用就能绕过读写端口，故一并纳入；`DiscoverCacheLocation` 只是路径常量（不读写缓存），不纳入。
  2. **R2** `JZNetwork/**` 出现同一组 6 个 token（整词）→ 红（网络适配器只取数，不读写发现缓存）。
  3. **R3** `JZFeatures/Discover/Home/**` 出现 `DiscoverDisplayPolicy` / `DiscoverPolicies` / `DiscoverSectionRule` / `DiscoverSectionRuntime` / `DiscoverSectionState`（整词），或 `.hidden` / `.stale` / `.failed` / `isEmpty` → 红（Home 只渲染 `DiscoverSectionDisplay`：`.skeleton` / `.content` / `.failure`；隐藏块已由 `visibleSections` 过滤，显隐/空/失败判定唯一在 JZCore 策略表；注意 `.failure` 不红、`DiscoverSectionDisplay` 本身不红）。
  4. **R4** `JZDomain/Discover/**`、`JZNetwork/Discover/**`、`JZFeatures/Discover/**` 出现 `hotSeedWords` / `DiscoverCatalog` / `guessKeywords` / `guessSignature`（按词根前缀/子串判：`DiscoverCatalogEntry`、`hotSeedWordsV2`、`LegacyDiscoverCatalog` 等变体也红）→ 红（不继承种子词兜底/猜你喜欢/内置目录；失败走失败行+重试，FR-HOME-003）。
  5. **R5** `ios-v3/Packages/*/Sources/**`（全部产品包：JZCore / JZDomain / JZNetwork / JZPlatform / JZAudio / JZUI / JZFeatures）出现 `DemoDiscover`、`JZ_DISCOVER_`、`JZ_DEMO` 词根 → 红（测试夹具/调试环境变量只许放 `ios-v3/App` 与 `ios-v3/UITests`；`#if DEBUG` 也不放行产品层）。R5 同时判代码标识符与字符串字面量；按词根前缀/子串判（覆盖 `DemoDiscoverServing`、`LegacyDemoDiscoverView`、`JZ_DISCOVER_FAIL_ONCE` 等）；`DemoPorts` / `DemoLyrics` / `DemoDownload` 不命中（词根是 `DemoDiscover`）。
- **允许与不查（写明理由，别扩）**：
  - **R1 只扫 `JZFeatures/**`**：`JZDomain/Discover/**` 的 `DiscoverCache` / `DiscoverCacheEnvelope` / `DiscoverCacheKey` / `DiscoverCacheCodec` 与 `JZPlatform/DiscoverCacheLive.swift` 是缓存实现与唯一 live 实现，合法；`App` 组合根也不扫。
  - **R2 只扫 `JZNetwork/**`**：`JZPlatform` 的 `DiscoverCacheLive` 不红；普通 HTTP 适配器（`URLRequest` / `HTTPClient` / 解析）不红。
  - **R3 只扫 `JZFeatures/Discover/Home/**`**：`JZFeatures/Discover/Detail/**`、`JZFeatures/Discover/Shared/**`、`JZUI`、`JZCore` 可正常使用 `.hidden` / `.stale` / `.failed` / `isEmpty` 与策略表；`JZCore/Policies/DiscoverPolicies.swift` 是策略表唯一源，不红。Home 里 `.failure`（`DiscoverSectionDisplay.failure`）与 `.skeleton` / `.content` 不红。
  - **R4 只扫三个 Discover 目录**：JZCore 策略表（`DiscoverPolicies` 等）不红；不跨目录把普通 `contains` 等误判成种子词；按词根前缀/子串判，`DiscoverCatalogEntry` 等变体也红，但改成不含这四个词根的新名字（如 `BakedPickList`）抓不到。
  - **R5 只扫 `ios-v3/Packages/*/Sources/**`**：`ios-v3/App`（含 `AppContainer.swift` 的 `JZ_DEMO` 与 `DemoDiscover.swift`）、`ios-v3/UITests`、`**/Tests/**` 不扫；只认 `DemoDiscover` 前缀，`JZAudio/DemoPorts.swift` 的 `DemoLyrics` / `DemoPorts` 不误伤。`JZ_DEMO` 只查 Packages Sources，不查 App。
  - **扫描范围**：`ios-v3/Packages/*/Sources/**/*.swift`、`ios-v3/App/**/*.swift`（Tests 不扫）。
- **逃逸标记**：`// gate-g22-ok`，**必须与违规同一行**，且标记后必须写理由（如 `// gate-g22-ok 验收探针，M6 收口删除`）；写上一行不算，只写标记不写理由不算，写在字符串 / 多行字符串 / 块注释里的同形文本不算注释逃逸，其它闸的逃逸标记（`gate-g02-ok` 等）不放行 G22。
- **对应 FR / NFR**：FR-HOME-003（数据不造假，无种子/猜你喜欢/内置目录兜底）/ FR-HOME-005（每日缓存单一入口）/ FR-HOME-014（显隐/空/失败策略集中，Home 只渲染 display）/ NFR-ARCH-001（单一真值源）/ NFR-ARCH-005（视图不做业务判定）；v3-M6 S1；架构 §4.3 / §4.5 / §11.4；计划 §0.1 D3/D6/D7/D14、§2.1–§2.3、§2.8、§3 D 行。
- **考试**：`g22_discover_second_source_test.py`（18 组红样本 + 13 组绿样本 + 3 条环境断言；R5 全 7 包一次 7 文件、R5 绿树 6 文件）。红样本 = R1 JZFeatures 六个缓存 token 一次计数 6（整词不重复命中）/ R2 JZNetwork 同六 token / R3 Home 5 个策略状态类型 + `.hidden`·`.stale`·`.failed`·`isEmpty` 一次计数 9 / R4 三个 Discover 目录逐 token + 前缀变体（`hotSeedWordsV2` / `DiscoverCatalogEntry` / `guessKeywordsFor` / `guessSignatureFor`）/ R5 全部 7 个产品包（代码与字符串两种形态，含 `DemoDiscoverServing` / `LegacyDemoDiscoverView` 变体）+ JZDomain 环境变量字符串 + JZFeatures `JZ_DISCOVER_SLOW`/`JZ_DEMO` 字符串 / 裸标记（五规则各一条）/ 上一行标记带理由 / 字符串、多行字符串与块注释里的 `// gate-g22-ok 理由` / `gate-g02-ok` 其它闸标记；绿样本 = JZDomain 缓存实现（含 `DiscoverCacheCodec`）与解析器、JZPlatform `DiscoverCacheLive`、JZNetwork 普通 HTTP 适配器、JZFeatures 注入 repository 的模型、Home 正常 switch `DiscoverSectionDisplay`（`.skeleton`/`.content`/`.failure`，`.failure` 不红）、Detail 正常用 `.hidden`/`.stale`/`.failed`/`isEmpty` 与策略表、JZCore 策略表、注释/块注释/字符串/多行字符串里的 R1–R4 同形词、App（`AppContainer`/`DemoDiscover`）/UITests/`JZAudio/DemoPorts`/Tests 不扫、Domain 注释里的 demo 词、同行逃逸（Home 五规则 + Network + Domain 环境变量）；另验空仓库/没有 ios-v3/根不存在与既有闸一致（绿/绿/exit 2）。
- **真实边界与误报处理（2026-12-15 接入）**：
  - 接入时当前仓库（`python tools/gates/g22_discover_second_source.py --root .`）0 命中、未加任何豁免；`JZDomain/Discover` 里的 `DiscoverCacheBacking` / `DiscoverCacheEnvelope` / `DiscoverCacheCodec` / `DiscoverSectionState`、`JZCore/Policies` 的 `DiscoverPolicies` / `DiscoverDisplayPolicy` 均为允许位置。
  - **R1/R2 的 `DiscoverCacheCodec` 是接入时按落盘代码补的**：约定 5 个 token 里没有它，而实际落盘的缓存编解码入口叫 `DiscoverCacheCodec`（`JZDomain/Discover/DiscoverCache.swift`）；不补则 Feature/Network 可直接 `DiscoverCacheCodec(backing:…)` 绕过端口，规则等于失效。补后全仓 0 误报（`DiscoverCacheCodec` 只出现在 `JZDomain/Discover`、`App/AppContainer.swift` 组合根、`JZPlatform` 注释与 `Tests`，均不在 R1/R2 射程；`JZFeatures` / `JZNetwork` 为 0）；`DiscoverCacheLocation` 只是路径/上限常量，未纳入。
  - `JZFeatures/Discover/Home/**` 若用 `switch display` 显式枚举 `case .hidden: EmptyView()`，会命中 R3 的 `.hidden`（口径要求 Home 用 `visibleSections`、不枚举隐藏态）；改用 `if case` 链或 `default` 即可，确需保留时同行标 `// gate-g22-ok` 写理由。`.failure` 不是 `.failed`，不红。
  - `JZFeatures/Discover/Home/**` 里 SwiftUI 的 `.hidden()` 视图修饰器也会被 `.hidden` 规则命中（当前发现 Home 未使用）；如确需，同行逃逸并写理由。
  - R5 的 `JZ_DEMO` 只查 Packages Sources：`App/AppContainer.swift` 与 `App/DemoDiscover.swift` 的 `JZ_DEMO` / `DemoDiscoverServing` 合法；若把 demo 夹具挪进任何产品包（哪怕 `#if DEBUG`），R5 立即红。
  - Home 里用 `isEmpty` 判文案（如 `notice.isEmpty`）同样会被 R3 拦下；按计划 §2.3 文案空值用 `if let notice` 表达，不在 Home 判空。
- **已知限制**：
  - 多行/别名绕过抓不到（先把类型或策略表赋给别名、字符串拼接出的环境变量名 `"JZ_DISCOVER_" + "FAIL"` 等）；
  - R1/R2 只认列出的 6 个整词：新造名字（`DiscoverCacheStore`、`DiscoverCacheReader`、`MyDiscoverCache`）不在此列，抓不到；`DiscoverCacheLocation` 是路径常量、不在规则内（结构解仍是缓存只在 Domain/Platform 存在）；
  - R4 按词根前缀/子串判；改成不含 `hotSeedWords` / `DiscoverCatalog` / `guessKeywords` / `guessSignature` 的新名字（如 `BakedPickList`、`seedTracks`）抓不到（结构解是不提供种子兜底数据源）；
  - R3 只扫 Home 目录：`JZFeatures/Discover/Detail/**` / `Shared/**` 里的判定不受 R3 约束（属详情页自身逻辑，由测试/评审与 G15/G16 等约束）；
  - R1–R4 判去注释/去字符串后的代码：`\(...)` 插值里的表达式会被 `gate_util` 扫描器按字符串内容去掉，R1–R4 抓不到（R5 的字符串规则能看到插值文本）；raw string（`#"..."#`）与正则字面量不做完整 Swift 词法（同 gate_util 口径）；
  - R5 匹配含 `DemoDiscover` / `JZ_DISCOVER_` / `JZ_DEMO` 词根的标识符/字符串（`LegacyDemoDiscoverView`、`JZ_DEMO_MODE` 也红）；不含这些词根的自定义开关名（如 `isDemoMode`）抓不到；
  - 闸只认文本，不区分 `#if DEBUG` / Release 分支（R5 因此有意把 `#if DEBUG` 里的 demo 夹具也判红，需同行逃逸并写理由）。

## G23 B站展示身份

- **抓什么**：B 站榜「展示身份」被解析结果回写/冒名、取流种子绕过唯一通道、Feature 持有解析结果、B 站 seed 自造身份判定 —— 旧版 `BiliChartResolveCache` 只按 `music_id` 缓存展示字段、`displayIdentity(resolved, for: item)` 覆盖行、播放页显示解析后的歌名/封面（历史 R9/R17、「雨爱」样例）的病根。
- **为什么编译器管不了**：`platform: .kuwo`、`DisplayedTrack(title: resolved.title, ...)`、`TrackSeed(...)`、`PlaybackTarget(display:)`、`resolvedRows.filter`、`title.lowercased().contains(...)` 全是合法 Swift，编译结果和正确写法一模一样；编译器不问「B 站行的展示身份从哪来、取流种子经谁解析、播放/队列/下载的 display 是不是行快照、Feature 有没有拿到解析结果」。
- **结构解（M6-S2 计划 E5，2026-12-15 定稿）**：B 站行 = 合成行身份 `DisplayedTrack`（`id = TrackID(platform: "bilibili", raw: music_id)`、`platform = .local`、`artists = [singer 原串]`、`duration = 0`、`title/album/coverURL` 原样）；唯一映射 `JZDomain/Discover/BiliSeedRules.swift` 的 **`BiliRowRules.track(from:)`**（另有 `BiliChartItem.displayedTrack` 计算属性；计划早期写的 `BiliChartRules.displayedTrack(for:)` 未采用，G23 口径不依赖 helper 名）；解析只用于取流：`TrackSeedProviding`（实际 **`BilibiliSeedResolver`**）→ `PlaybackTarget(display: seed:)`，展示字段永不从解析结果回写；队列=当前可见整列（Feature 拿不到解析结果）；下载走同一 seed；B 站行歌词不做（缺口登记）。
- **口径（可执行的那一句）**：R1–R5 判去注释、去字符串后的代码（R2 用只去注释代码定位并解析 `DisplayedTrack(`/`PlaybackTarget(` 参数）。下列任一命中即红：
  1. **R1 `MusicPlatform` 封闭**：R1a `JZCore/Platform.swift` 的 `enum MusicPlatform` 的 `case` 名单必须恰为 `{netease, qq, kuwo, kugou, local}`（多/少/改名/新增，含 `bilibili`/`bili`/`bstation` → 红）；R1b `Platform.swift` 的 enum 体之外任何含 `bili` 的标识符 → 红（防 `extension MusicPlatform { static let bilibili ... }`）；R1c 全产品源码（含 `ios-v3/App`）整词 `case bilibili`/`case bili` 或 `MusicPlatform.bilibili`/`MusicPlatform.bili` → 红（`case bilibiliChart` 不匹配）。
  2. **R2 展示身份**：B 站行构造 = `DisplayedTrack(` 参数含 `bili*`/`musicID`/`isBilibiliChartRow`/`BiliChartItem`，或文件路径含 `bili`。R2a B 站行 `platform:` 必须 `.local` 或 `MusicPlatform.local`（`.kuwo`/`.netease`/`.qq`/`.kugou`/`resolved.platform`/`row.platform`/缺失 → 红，即「B 站行用 `.kuwo` 冒充」）；R2b 展示字段 `title/artists/album/coverURL/duration` 不得取 `resolved*`/`seed*`/`candidate*`/`matched*`/`SearchCandidate`/`TrackSeed`/`searchResult*`；`id:` 不得取解析候选或四平台在线字面量（`kuwo`/`netease`/`qq`/`kugou`）；R2c 产品源码出现 `displayIdentity`/`overwriteDisplay*`/`applyDisplay*`/`withDisplay*`/`copyDisplay*`/`displayOverride*`/`resolvedDisplay*` 回写助手 → 红；R2d 声明 `TrackSeedProviding` conformance 的 provider 实现文件出现 `DisplayedTrack(` 构造 → 红；R2e `JZDomain/Playback/**`、`JZFeatures/Player/**` 出现 `DisplayedTrack(` 构造 → 红；R2f `JZFeatures/**`、`ios-v3/App/**` 不得自造 B 站行 `DisplayedTrack(`（即使 `.local` 合规也要走 `BiliRowRules.track(from:)` / `BiliChartItem.displayedTrack` 唯一映射）→ 红。
  3. **R3 取流种子**：R3a `JZFeatures/**` 不得构造 `TrackSeed(`/`PlaybackTarget(`/`BiliSeedResolver(`/`BilibiliSeedResolver(`/`IdentityTrackSeedProvider(`；R3b `JZNetwork/**` 同样 → 红；R3c 产品包 Sources：`TrackSeed(` 只允许 `JZCore/Stream.swift` 或声明 `TrackSeedProviding` conformance 的文件（如 `BiliSeedResolver.swift`），`PlaybackTarget(` 只允许 `JZCore/Stream.swift`、`JZDomain/Playback/**`、`JZDomain/Download/**`、`JZDomain/Stream/**` 或 provider 实现文件（`JZFeatures/**`/`JZNetwork/**` 由 R3a/R3b 报，不重复）；R3d `PlaybackEngine.swift`/`DownloadEngine.swift` 必须含 `TrackSeedProviding`（注入依赖）；R3e `JZDomain/Playback/**`、`JZDomain/Download/**` 每个 `PlaybackTarget(` 必须带 `seed:` 且不得为 `nil`（`SearchRescue` 在 `JZDomain/Stream/**` 豁免）。
  4. **R4 Feature 发现层**：`JZFeatures/Discover/**` 出现 `resolved*`/`unresolved*`/`seed*`，或 `resolvedRows|resolvedSongs|resolvedItems|resolvedMap|visibleSongs|playableRows|playableItems|playableTracks` → 红（Feature 拿不到解析结果 ⇒ 队列只能是展示整列；解析失败只在播放侧呈现）。
  5. **R5 B 站 seed 身份判定**：产品包内路径含 `bili`+`seed` 或 provider 实现（`func seed(for`）的文件出现 `.lowercased(`/`.folding(`、`levenshtein|jaroWinkler|jaro|editDistance|diceCoefficient|tokenSimilarity|stringSimilarity`、元数据字段（`title/name/singer/artist/album/track`）点调用 `.contains(`（同行有 `IdentityEngine`/`IdentityPolicies` 放行）→ 红；其它归一化/相似度函数定义由 G09 自动覆盖（G09 扫全产品包，白名单不含 Bili 文件）。
- **允许与不查（写明理由，别扩）**：
  - `DiscoverSourceIDs.bilibiliTrackPlatform = "bilibili"`（字符串，不是 `MusicPlatform` case）、`TrackID(platform: "bilibili", raw:)` 合成行身份、`DiscoverSectionID.bilibiliChart`/`DiscoverSectionContent.bilibiliChart`、`isBilibiliChartRow`、`DiscoverCopy.bili*`、`BiliChartKind` 的 `hot/creation`；
  - `JZDomain/Discover/BiliSeedRules.swift` 的唯一映射（实际实现 `BiliRowRules.track(from:)` / `BiliChartItem.displayedTrack`；计划早期写过的 `BiliChartRules.displayedTrack(for:)` 也按同一口径接受；规则只认 `.local` + 榜单字段 + `bilibiliTrackPlatform` 合成 id）；非 B 站 `DisplayedTrack(`（酷我/网易/新歌/歌手）不误伤；
  - `JZCore/Stream.swift` 的 `TrackSeedProviding`/`IdentityTrackSeedProvider`/`TrackSeed(display:)`/`PlaybackTarget(display:seed:)`；`BiliSeedResolver.swift`（`BilibiliSeedResolver`）内 `TrackSeed(` + `IdentityEngine`；
  - `JZDomain/Playback/**`、`JZDomain/Download/**` 的 `PlaybackTarget(display:..., seed:...)`；`SearchRescue` 的 `PlaybackTarget(display: song)`；`DownloadModels` 由持久化记录重建 `DisplayedTrack`（不在 R2e 范围）；
  - `ios-v3/App/DemoDiscover.swift` / `DemoDiscoverS2.swift` 的 `DemoBiliSeedProvider` 构造 `TrackSeed`（App 不在 R3c 范围），但 Demo 的 B 站行也必须经 `BiliRowRules.track(from:)`（R2f 仍管 App；`DemoDiscover.swift` 用 `makeTrack(...)` 统一构造、S2 文件不写 `DisplayedTrack(`，避免与 provider 同文件触发 R2d）；
  - `JZFeatures/Player/**` 读 `currentItem`/`queue`、`ShareText`/`SongRow` 用 `isBilibiliChartRow` 显示来源「B站」；Home 只渲染 `DiscoverSectionDisplay`；`JZFeatures/Discover/**` 合法变量 `visible`/`rows`/`filtered`/`matches`；
  - 注释/块注释/字符串/多行字符串里的同形文本（R1–R5 判去注释/去字符串后的代码；R2 参数解析保留字符串但字符串里的 `DisplayedTrack(` 不当作构造）。
- **逃逸标记**：`// gate-g23-ok`，**必须与违规同一行**，且标记后必须写理由（如 `// gate-g23-ok 验收探针，S2 收口删除`）；写上一行不算，只写标记不写理由不算，写在字符串/多行字符串/块注释里的同形文本不算注释逃逸，其它闸的逃逸标记（`gate-g02-ok` 等）不放行 G23。
- **对应 FR / NFR**：FR-HOME-009（B 站展示身份取榜单行、解析只用于取流、不新增 `MusicPlatform.bilibili`）/ FR-HOME-007（点行整列队列）；NFR-ARCH-001（单一真值源）/ NFR-ARCH-004（取流种子唯一通道）；v3-M6 S2；架构 §4.3/§4.5/§11.4；计划 §0.2 E5、§1.1 S2-6。
- **考试**：`g23_bili_identity_test.py`（约 40 条红样本 + 18 组绿样本 + 3 条环境断言）。红样本 = R1 `case bilibili`/`case bili = "bilibili"`/新 `case bstation`/缺 case/扩展 `static let bilibili`/全仓 `MusicPlatform.bilibili`/别的枚举 `case bilibili`；R2 B 站行 `platform: .kuwo/.netease/resolved.platform/row.platform`、展示字段取 resolved（4 条）、`duration: candidate.duration`、`id: candidate.trackID`、`id: TrackID(platform: MusicPlatform.kuwo.rawValue, ...)`、`displayIdentity(`、`withDisplay(`、provider 造 `DisplayedTrack(`、Playback/Player 造 `DisplayedTrack(`、Feature 自造 B 站行（含 `.local` 合规行与 `.kuwo` 双命中样本）；R3 Feature `TrackSeed(`/`PlaybackTarget(`/`BiliSeedResolver(`、Network `TrackSeed(`、Playback/Download 直接造 `TrackSeed(`、缺 `TrackSeedProviding`、`PlaybackTarget(display:)`、`seed: nil`；R4 `resolvedRows`/`seedCache`/`visibleSongs`；R5 `lowercased()`/`folding(`/`singer.contains(`/`levenshtein(`/组合写法；逃逸：裸标记（R1/R5）、上一行标记、字符串/块注释里的标记、`gate-g02-ok`；绿样本 = 现状 Platform、合规 B 站行、非 B 站 `DisplayedTrack(`、`BiliSeedResolver`、`Stream`、`PlaybackEngine`/`DownloadEngine`、`SearchRescue`、Feature 只读、`PlayerModel`、Home Banner、App Demo、Policies/Models（`case bilibiliChart`）、注释/字符串、同行逃逸（R1/R2a/R3a/R3e/R4/R5）；另验空仓库/没有 ios-v3/根不存在（绿/绿/exit 2）。
- **真实边界与误报处理（2026-12-15 接入）**：
  - 共用件：`comment_tails` / `string_literals` / `strip_comments_only` 已上提至 `gate_util.py`；G22 同步改用（行为不变，G22 考试重跑通过）。
  - 接入时当前仓库（`python tools/gates/g23_bili_identity.py --root .`）**0 命中**；`AppContainer.swift` 的 `DemoMode.tracks` 是酷我/QQ 的 S1 演示队列（非 B 站行），**不归 R2d**（R2d 只认声明 `TrackSeedProviding` conformance 的 provider 实现文件，不是组合根里的 `any TrackSeedProviding` 引用）——接入时第一版把「含 `TrackSeedProviding`」当 provider，曾误报 `AppContainer.swift` 3 行，已修正为 conformance 判定（`struct/class/actor/enum/extension X: ... TrackSeedProviding`）。
  - `BiliSeedRules.swift` / `BiliSeedResolver.swift` 落地后若与上述口径有差异（如改用常量平台、helper 落点不同），先把实际写法给 verify 线核对；**不要先放宽规则**，优先保持 E5 结构（`.local` 字面量、`BiliRowRules.track(from:)` 唯一映射）。实际落地：`BiliRowRules.track(from:)`/`BiliChartItem.displayedTrack`、`BilibiliSeedResolver`、`DemoDiscoverS2.swift`（S2 夹具 + `DemoBiliSeedProvider`）；G23 扫描真实仓库 0 命中。
- **已知限制**：
  - 文本级，不是语义：`typealias DT = DisplayedTrack; DT(...)`、`let make = DisplayedTrack.init; make(...)`、`let p = PlaybackTarget.self` 等别名/反射绕过抓不到；raw string（`#"..."#`）与正则字面量不做完整 Swift 词法；
  - R2 的「B 站行构造」依赖参数标记或文件名含 `bili`：把映射放进非 Bili 命名文件且参数不带 `bili*`/`musicID`/`isBilibiliChartRow`/`BiliChartItem` 的通用 helper 抓不到（结构解：唯一入口 `BiliRowRules.track(from:)` + 单测 + 真机 D14b）；
  - R2a 只认 `.local`/`MusicPlatform.local` 字面量；R2c 只认列出的旧版回写助手名，换新名字（如 `applyRowIdentity`）抓不到（结构解：`DisplayedTrack` 全 `let` + R2d/R2e + 单测）；
  - R3d 只查 `PlaybackEngine.swift`/`DownloadEngine.swift` 路径与 `TrackSeedProviding` 字样：保留依赖却绕过（`seed: nil` 由 R3e、`TrackSeed(display:)` 由 R3c 抓）；引擎文件改名/挪位置需同步改 `PLAYBACK_ENGINE_FILE`/`DOWNLOAD_ENGINE_FILE`；
  - R4 只扫 `JZFeatures/Discover/**`（`JZFeatures/Player/**` 允许未来歌词用 seed，按计划 E5⑥ 登记缺口）；`playableRows` 等显式 token 是启发式，合法命名可同行逃逸写理由；
  - R5 只扫 B 站 seed 文件（`bili`+`seed` 路径或 provider 实现）：身份逻辑拆到别处由 G09 兜底；只认列出的归一化/相似度/元数据 `.contains(` 写法；
  - 闸只认文本，不区分 `#if DEBUG` / Release 分支（与 G22 同口径）。

## G24 识曲第二源与隐私

- **抓什么**：识曲链上长出第二份真值 / 第二套判定 / 隐私承诺被写盘 / demo 夹具渗进产品层 —— 自造打分或重排（`memberScore` / `RecognizeScore` / `fuse*` / `score`…，旧版 8 因子把《谁》的正确答案排走）、UI 自己搜索/解析/造引擎、引擎造 `DisplayedTrack`/`PlayQueue`/`QueueFactory`、单元素数组起播（`play(from: [main])`，「只播一首」3 次）、采集/WebKit 指纹/去设置使用点出圈、录音写文件/第二份历史（`AVAudioFile`/`FileManager`/`UserDefaults`/`Data/RecognizeHistory.json`）、视图 sleep（G04 缺位：`Task.sleep`/`asyncAfter`/`Timer`）、识曲 Domain/Adapter 吞错（`try?`/空 `catch`）、「原唱」字面量散落、`DemoRecognize`/`JZ_RECOGNIZE_*` 渗进产品包（G22 R5 不覆盖这两个词根）。
- **为什么编译器管不了**：`memberScore`、`SearchEngine(...)`、`SearchRequest(text:)`（默认 `recordHistory: true`）、`play(from: [main])`、`AVAudioEngine()`、`FileManager.default`、`try?`、`"原唱"`、`DemoRecognize` 全是合法 Swift，编译结果和正确写法一模一样；编译器不问「选序有没有打分、UI 有没有自己搜、展示行谁造、队列是不是整列、录音有没有落盘、字面量从哪来、demo 有没有进 Release」。
- **结构解（M7-S1，2026-12-16 计划 S1-11 + rec-research §4.7-2 校准）**：双通道结果只按官方序 `RecognizeRules.orderedCandidates`（酷狗非空用酷狗、否则网易；不重排/不打分）；过闸只经 `RecognizeRules.resolve` / `fallbackOriginal`（`IdentityEngine.verdict` + `DurationTolerance.recognizePrimary` + 歌手硬闸，`JZCore/RecognizeRules.swift` 唯一规则源）；解析只经注入的 `SearchServing`（`SearchEngine` 只在 App 组合根构造；所有 `SearchRequest` 显式 `recordHistory: false`，E7）；Feature 只读 `RecognizeResult` / `history`，起播走 `QueueStarting` 整列（点主结果 `[main] + others`、点其它版本 `others`、点历史 `history`）；麦克风采集只 `JZAudio`、WKWebView 指纹桥与「去设置」只 `JZPlatform`；录音 PCM 只内存、历史唯一源 `LibraryStore`；倒计时/早问在引擎（经注入 `RecognizeTicking`），视图不 sleep；徽标字面量只在 JZCore（`RecognizeCopy`/`FailureCopy`/`RecognizeRules`）；demo 只在 App/UITests/Tests。
- **口径（可执行的那一句）**：扫描 `ios-v3/Packages/*/Sources/**/*.swift` 与 `ios-v3/App/**/*.swift`；Tests/UITests 不扫。**R1–R5 判去注释、去字符串后的代码**；R2 的 `SearchRequest(` 用只去注释代码解析实参；R4 历史路径与 R6 读字符串字面量；R7 判去注释代码 + 字符串。下列任一命中即红：
  1. **R1 免打分/官方序**：识曲源码（`JZCore/**/Recognize*`、`JZDomain/Recognize/**`、`JZFeatures/Recognize/**`、适配器 `JZAudio|JZPlatform|JZNetwork` 的 `*/Recognize/**` 或 `Recognize*` 文件）出现整词 `memberScore` / `RecognizeScore` / `fuseCandidates` / `fuse` / `candidateScore` / `scoreWeight` / `rankingScore` / `reRank` / `rerank` / `rescore` / `score` / `scores` → 红。`rank`（候选官方序字段）不命中；`RecognizePolicies.durationTolerance` 等策略名不命中；官方顺序由 `RecognizeRules.orderedCandidates` + 单测守（闸不证明排序语义）。
  2. **R2 主结果同源 / 不重搜 / 整列队列**：
     - **R2a `JZFeatures/Recognize/**`** 出现 `SearchServing` / `SearchEngine` / `SearchRequest` / `IdentityEngine` / `QueueFactory` / `PlayQueue(` / `RecognizeEngine` / `AudioCaptureLive`（含 `RecognizeAudioCaptureLive`）/ `NeteaseFingerprintLive` / `RecognizeRules.` → 红（UI 只读 `RecognizeResult`，只调 `RecognizeControlling`/`QueueStarting`/`SettingsStore`/`SystemSettingsOpening`）；
     - **R2b `JZDomain/Recognize/**`** 出现 `SearchEngine`（具体实现，只在 App 组合根构造）/ 旧 `RecognizeRules.pick` / `IdentityEngine.<非 baseTitle>`（`verdict`/`singerMatches`/`identityKey`…；身份判定只许在 `RecognizeRules.resolve`/`fallbackOriginal`）/ `PlayQueue(` / `QueueFactory.` / `DisplayedTrack(` → 红；`SearchServing`、`SearchRequest`、其它 `RecognizeRules.*`（实际落盘：`orderedCandidates`/`resolve`/`fallbackOriginal`/`otherVersions`/`mainBadge`/`badge`/`evidence`/`broadSearchText`/`searchText(for:)`）、`IdentityEngine.baseTitle` 允许；
     - **R2c `JZDomain/Recognize/**` 的每个 `SearchRequest(`** 必须显式传 `recordHistory: false`（缺省=默认 true、`true`、变量/常量等非字面量 `false` → 红；E7 不写搜索历史）；
     - **R2d 单元素数组起播**：`JZFeatures/Recognize/**` 与 `JZDomain/Recognize/**` 出现 `play(from: [标识符])`（`[` 后单个表达式、无逗号、闭 `]` 后紧跟 `,` 或 `)`）→ 红；`play(from: [main] + others, ...)`、`play(from: others.map(\.track), ...)`、`play(from: history, ...)`、`play(from: [first, second], ...)` 不红；
     - **R2e 规则文件双闸**：JZCore 有识曲模块时，规则文件（JZCore 内文件名以 `Recognize` 开头且含 `func resolve(` 的文件；没有则含 `func fallbackOriginal(` 的；再没有则 `RecognizeRules.swift`；拆文件时以含 `resolve`/`fallbackOriginal` 的文件为准）必须同时含 `IdentityEngine` 与 5s 时长闸 `DurationTolerance.recognizePrimary`——实际实现经别名 `RecognizePolicies.durationTolerance` 引用时，要求 `JZCore/Policies/RecognizePolicies.swift` 把 `durationTolerance` 绑定为 `DurationTolerance.recognizePrimary`；`JZCore` 有识曲文件却找不到规则文件、缺任一闸、别名未绑定 → 红。
  3. **R3 采集/指纹/开设置使用点唯一（全产品源码 + App）**：`AVAudioApplication`（含 `.requestRecordPermission`）/ `requestRecordPermission` / `AVAudioEngine(` / `installTap(` 只许 `JZMusicAdapters/Sources/JZAudio/**`；`import WebKit` / `WKWebView(` / `WKUserContentController` 只许 `JZMusicAdapters/Sources/JZPlatform/**`；`openSettingsURLString` / `UIApplication.shared.open` 只许 `JZPlatform/**`；出圈 → 红。`AVAudioSession` 不在 R3 禁表（`AudioSessionLive.swift` 仍是唯一会话配置点）。
  4. **R4 录音只内存 / 唯一历史**：R4a 识曲相关文件（`JZAudio/**/Recognize*`、`JZPlatform/Recognize/**`、`JZDomain/Recognize/**`、`JZFeatures/Recognize/**`）出现 `AVAudioFile(` / `AVAudioRecorder` / `FileManager` / `FileStore` / `writeAtomically` / `Data(contentsOf:` / `.write(to:` / `UserDefaults` / `@AppStorage` → 红（内存 `Data()` 缓冲允许）；R4b 任何识曲文件（R1 范围）的字符串字面量出现 `Data/RecognizeHistory.json` → 红（唯一源=`LibraryStore`）。
  5. **R5 禁延时 / 禁吞错（识曲范围）**：R5a `JZFeatures/Recognize/**` 出现 `Task.sleep` / `asyncAfter` / `Timer` / `ContinuousClock` → 红（倒计时/早问在引擎经 `RecognizeTicking`）；R5b `JZDomain/Recognize/**`、`JZAudio/**/Recognize*`、`JZPlatform/Recognize/**` 出现 `try?` 或空 `catch {}`（含多行）→ 红（`try await` 不算；`JZPlatform/Recognize` 的 `Task.sleep` 允许——ticker/指纹桥等待）。
  6. **R6 原唱字面量只在 JZCore**：`JZDomain/Recognize/**`、`JZFeatures/Recognize/**`、适配器识曲文件（含 `JZNetwork/Recognize/**`）出现字符串字面量含 `原唱` → 红（徽标/文案只许来自 JZCore `RecognizeCopy`/`FailureCopy`/`RecognizeRules`；`JZCore` 内可直写 `"原唱"` 或引用 `RecognizeCopy.badgeOriginal`）；多行字符串按 `原唱` 实际所在行报。
  7. **R7 demo 隔离**：`ios-v3/Packages/*/Sources/**` 代码或字符串出现 `DemoRecognize` / `JZ_RECOGNIZE_` → 红（App / UITests / Tests 允许；`#if DEBUG` 也不放行产品层；补齐 G22 R5 盲区）。
- **允许与不查（写明理由，别扩）**：
  - 注释、块注释、字符串、多行字符串里的 R1–R5 同形文本不红（判去注释/去字符串的代码）；注释里的「原唱」/`DemoRecognize` 也不红（R6 只读字符串字面量、R7 判去注释代码）；但 Features/Domain 的**字符串**里写「原唱」、产品包**字符串**里写 `DemoRecognize`/`JZ_RECOGNIZE_` 会红（这正是 R6/R7 要抓的散落/渗入形态）；
  - `JZAudio/Recognize/RecognizeAudioCaptureLive.swift` 的 `AVAudioApplication.requestRecordPermission` / `AVAudioEngine()` / `installTap(...)` / 内存 `Data()`；`JZAudio/AudioSessionLive.swift` 的 `AVAudioSession`；非识曲 `JZAudio/DemoPorts.swift`；
  - `JZPlatform/Recognize/NeteaseFingerprintLive.swift` 的 `import WebKit` / `WKWebView(` / `WKUserContentController` / `Task.sleep`、`SystemSettingsOpeningLive.swift` 的 `openSettingsURLString` / `UIApplication.shared.open`、`RecognizeTickerLive.swift` 的 `Task.sleep` + 非空 `catch`；
  - `JZDomain/Recognize/RecognizeEngine.swift` 注入 `any SearchServing`、构造 `SearchRequest(..., recordHistory: false)`、调 `RecognizeRules.orderedCandidates/resolve/fallbackOriginal/...` 与 `IdentityEngine.baseTitle(...)`、非空 `catch`、`[DisplayedTrack]` 类型标注；
  - `JZCore/RecognizeRules.swift`（含 `IdentityEngine` + 时长闸）、`RecognizeCopy.swift`（`"原唱"`/`"原唱(Live)"`）、`RecognizeModels.swift`（`rank` 字段）、`Policies/RecognizePolicies.swift`（`durationTolerance = DurationTolerance.recognizePrimary`）；
  - `JZFeatures/Recognize/**` 只读 `RecognizeResult` / `history`、调 `RecognizeControlling`/`QueueStarting`/`SettingsStore`/`SystemSettingsOpening`、`play(from: [main] + others, ...)`/`play(from: others.map(\.track), ...)`/`play(from: history, ...)`；
  - `ios-v3/App` 的 `DemoRecognize.swift`、`AppContainerRecognize.swift`（`DemoRecognize`/`JZ_RECOGNIZE_*`、`SearchEngine(`/`RecognizeEngine(`/`RecognizeAudioCaptureLive(`/`NeteaseFingerprintLive(` 构造只在组合根）；`ios-v3/UITests/**`、`**/Tests/**` 不扫；
  - `ios-v3/Packages/JZCoreKit/Sources/JZDomain/Library/LibraryStore.swift`、`MigrationModels.swift` 里的 `"Data/RecognizeHistory.json"`：历史唯一源的实现，不是识曲文件，不归 R4b。
- **逃逸标记**：`// gate-g24-ok`，**必须与违规同一行**，且标记后必须写理由（如 `// gate-g24-ok 验收探针，M7 收口删除`）；写上一行不算，只写标记不写理由不算，写在字符串/多行字符串/块注释里的同形文本不算注释逃逸，其它闸的逃逸标记（`gate-g22-ok` 等）不放行 G24；多行字符串按实际行号，R2e 文件级缺失报在第 1 行（逃逸也写第 1 行）。
- **对应 FR / NFR**：FR-REC-003（双通道官方序、不重排/不打分）/ FR-REC-004（结果闸：身份+5s 时长+歌手+版本）/ FR-REC-005（标签只认平台证据）/ FR-REC-006（结果卡同源）/ FR-REC-007（原唱字面量只在 JZCore）/ FR-REC-010（历史唯一源）/ FR-REC-011（整列队列）；NFR-PRIV-002（录音只内存、不落盘）/ NFR-ARCH-001（单一真值源）/ NFR-ARCH-002 / NFR-005（视图层禁令）；v3-M7 S1；计划 §0.1 R1–R16、§1 S1-11、§2.1–§2.4；rec-context §4.7-2。
- **考试**：`g24_recognize_second_source_test.py`（62 组红样本 + 12 组绿样本 + 3 条环境断言）。红样本 = R1 12 个 token 一次计数 12 + Domain `score`；R2 Features 9 类（`SearchEngine(`/`RecognizeEngine(`/`SearchServing`/`SearchRequest`/`RecognizeRules.`/`IdentityEngine`/`RecognizeAudioCaptureLive(`+`NeteaseFingerprintLive(`/`QueueFactory`+`PlayQueue(`/单元素起播）、Domain（`PlayQueue(`/`QueueFactory.`/`DisplayedTrack(`/`SearchEngine`/旧 `RecognizeRules.pick`/`IdentityEngine.singerMatches`/`IdentityEngine.verdict`/`SearchRequest` 缺省·`true`·变量/单元素起播）、R2e（缺 `IdentityEngine`/缺时长闸/规则文件不存在/别名未绑定）；R3（`AVAudioApplication.requestRecordPermission` 在 Features、`AVAudioEngine()` 在 Domain、`import WebKit`+`WKWebView(` 在 JZNetwork、`openSettingsURLString`+`UIApplication.shared.open` 在 Features）；R4（`AVAudioFile(`/`FileManager`/`FileStore`/历史路径字符串/`UserDefaults`/`@AppStorage`/`Data(contentsOf:)`/`.write(to:)`）；R5（Features `Task.sleep`+`asyncAfter`+`Timer`+`ContinuousClock` 一次 4 条、Domain `try?`/`catch {}`/多行空 catch、Platform 空 catch、Audio `try?`）；R6（Features/Domain/Network adapter `"原唱"` + 多行字符串实际行）；R7（`DemoRecognize` 在 Domain/Features、`JZ_RECOGNIZE_` 在 JZCore 字符串/Audio 字符串）；逃逸（裸标记/上一行/字符串/块注释/`gate-g22-ok` 各规则）。绿样本 = 规则别名+策略绑定树、字面量 `DurationTolerance.recognizePrimary`、拆文件 `RecognizeOrdering.swift`、合规 Domain 引擎、合规 Features（`[main] + others`/`others.map(\.track)`/`[first, second]`/`history`）、合规采集、合规平台指纹桥+开设置+ticker、App demo+组合根、UITests/Tests 不扫、注释/字符串/多行字符串、同行逃逸（R1/R2/R3/R4/R5/R6/R7 共 5 文件）、完整合规树；另验空仓库/没有 ios-v3/根不存在（绿/绿/exit 2）。
- **真实边界与误报处理（2026-12-16 接入）**：
  - **R2 Domain 作用域按 rec-context §4.7-2 校准**：`RecognizeEngine` 必须注入 `SearchServing` 并构造 `SearchRequest(recordHistory:false)` 才能解析候选/宽搜；因此 Domain **允许** `SearchServing`、`SearchRequest`（但 R2c 强制 `recordHistory: false`）、`RecognizeRules.orderedCandidates/resolve/fallbackOriginal/otherVersions/badge/evidence` 与 `IdentityEngine.baseTitle`（title-only 宽搜词）；**禁** `SearchEngine`（具体实现，只在 App 组合根构造）、旧 `RecognizeRules.pick`、`IdentityEngine` 其它成员（`verdict`/`singerMatches`/`identityKey`…，防引擎自做身份判定绕过 `resolve`）、`DisplayedTrack(`、`PlayQueue(`、`QueueFactory.`。计划早期草案写「Features 与 Domain 都禁 `SearchServing|SearchEngine|SearchRequest|IdentityEngine|RecognizeRules.pick`」，会误伤引擎，已按校准版落地；`JZFeatures/Recognize/**` 仍整表禁。
  - **R2e 接受策略别名**：实际 `RecognizeRules.resolve` 写的是 `tolerance: RecognizePolicies.durationTolerance`（`RecognizePolicies.swift` 绑定 `= DurationTolerance.recognizePrimary`），没有字面写 `DurationTolerance.recognizePrimary`；闸按「解析文件含 `DurationTolerance.recognizePrimary` **或** 含 `RecognizePolicies.durationTolerance` 且 `RecognizePolicies.swift` 中 `durationTolerance = DurationTolerance.recognizePrimary`」判绿；把策略改成 15s 或删绑定会红（考试 `R2ResolverAliasUnbound` 钉住）。规则文件拆多文件时取 JZCore 内 `Recognize*` 且含 `func resolve(` / `func fallbackOriginal(` 的文件（`Stream.swift` 也有 `func resolve(`，不误认）。
  - **实际落盘补充**：`RecognizeEngine+Resolve.swift` 用 `RecognizeRules.broadSearchText(heard:)` / `RecognizeRules.searchText(for:)` 做宽搜/候选搜索词（JZCore 内用 `IdentityEngine.baseTitle`），Domain 不直接调 `IdentityEngine`；`RecognizeRules.*` 的新函数全部放行，只禁旧 `pick`。两个 `SearchRequest(... recordHistory: false)` 构造都是多行实参，R2c 的 `_calls` 解析已覆盖（真实仓库 0 命中）。
  - **连续时钟不在 R5a**：`RecognizeEngine+Resolve.swift` 用 `try await ContinuousClock().sleep(until:)` 做截止竞速/超时；R5a 的 `ContinuousClock` 禁令只扫 `JZFeatures/Recognize/**`（视图不 sleep），引擎侧不算违规（倒计时仍经注入 `RecognizeTicking`）。
  - **R1 只禁打分/重排标识符**：`rank` 是候选官方序字段，必须放行（绿样本含 `let rank = candidate.rank`）；`score`/`scores` 整词禁（真库当前无合法出现，未加豁免）。若未来须合法使用，同行 `// gate-g24-ok` 写理由或按 README 改口径（不要放宽成只禁打分配对而失去「8 因子」拦截）。
  - **R3 的音频 token 合并计数**：`AVAudioApplication.requestRecordPermission` 记为 1 处（不是 2 处）；`AVAudioSession` 不在 R3 禁表：会话唯一配置点仍在 `JZAudio/AudioSessionLive.swift`，R3 只抓「权限/引擎/tap」出圈、WebKit 出圈、开设置出圈。
  - **R4 内存 vs 落盘**：`RecognizeAudioCaptureLive` 的 `Data()`/`Data(bytes:count:)` 内存缓冲合法；`Data(contentsOf:)`/`FileManager`/`.write(to:)`/`FileStore`/`UserDefaults`/`@AppStorage` 红。`LibraryStore.swift`/`MigrationModels.swift` 的 `"Data/RecognizeHistory.json"` 是唯一历史源实现（非识曲文件），R4b 不误报；识曲文件（含 JZCore/Adapter）出现该字符串才红。
  - **R5 平台层允许 `Task.sleep`**：`RecognizeTickerLive`（1s 一 tick）与 `NeteaseFingerprintLive`（等待信号/截止）必须 sleep，R5a 只扫 `JZFeatures/Recognize/**`；R5b 只抓 Domain/Audio/Platform 识曲文件的 `try?`/空 `catch`（`catch is CancellationError`/有语句的 `catch` 不算）。
  - **R6 Scope**：JZCore 允许 `"原唱"`/`"原唱(Live)"`（`RecognizeCopy`）与 `RecognizeRules` 内直写；Domain/Features/Adapter（含 `JZNetwork/Recognize`）只许引用 `RecognizeCopy.badge*`。App（`DemoRecognize`/UI）不在 R6 范围。
  - **R7 补齐 G22 R5 盲区**：G22 R5 只扫 `DemoDiscover`/`JZ_DISCOVER_`/`JZ_DEMO`；G24 R7 扫 `DemoRecognize`/`JZ_RECOGNIZE_`（全部产品包 Sources，含 JZCoreKit/JZMusicAdapters/JZMusicUI），App/UITests/Tests 允许。
  - 接入时真实仓库（`python tools/gates/g24_recognize_second_source.py --root .`）**0 命中**、未加任何豁免（2026-12-16 14:35 最终复扫 289 个 Swift 文件；`run_all.py` 20 闸 + 20 场考试全绿）；`RecognizeRules.swift` 命中过「缺时长闸」的红，按上面「策略别名」边界收窄后绿（不是放宽到失效：未绑定策略仍红）。
  - **变异演练（本机 WSL，不进 CI）**：`tools/dev/g24_recognize_drill.py` → 日志 `evidence/v3-M7/g24-recognize-drill.log`（副本 `build/g24-drill/`，不碰真实工作树；`.build` 不拷贝；每个变异后还原并校验 sha）。2026-12-16 14:34 通过：**M1** 去掉 `RecognizeRules.passesGate` 的 `IdentityEngine.verdict` 身份/版本闸 + 把 `RecognizePolicies.durationTolerance` 改为 `DurationTolerance.sameRecording`（等价去掉 5s 时长闸）→ G24 R2e 红 + `RecognizeRulesTests.testResolveDurationGateBoundaryAtFiveSeconds` 红（56 tests/6 failures）；**M2** Features 构造 `SearchEngine` → G24 R2 红；**M3** capture 写 `AVAudioFile(` → G24 R4 红；**M4** `JZDomain/Recognize` 混入 `DemoRecognize` → G24 R7 红；**日志末行** `✅ G24 变异演练通过（M1,M2,M3,M4 预期红）`（`evidence_v3.py` 的 required 行 `✔ M1`…`✔ M4` + `G24 变异演练通过` 均命中）。提示：WSL 里多个 Agent 同时 `swift test` 时可能瞬时 `could not build C module 'Dispatch'`（环境，不是规则/变异失效），重跑即可；`--gate-only` 可只跑闸（跳过单测红）。
  - **真实仓库当前结果（2026-12-16 14:35）**：`g24_recognize_second_source.py --root .` 0 命中（289 个 Swift 文件）；`g24_recognize_second_source_test.py` 62 红 + 12 绿 + 3 环境全过；`run_all.py` = 20 道闸 + 20 场考试全绿；`check_pbxproj_v3.py` 通过（108 对象 / 3 target）。接入过程中 G24 未报出产品代码违规；唯一一次红是 R2e 对 `RecognizeRules` 缺字面 `DurationTolerance.recognizePrimary` 的「规则误伤」，按上面策略别名边界收窄后绿。
- **已知限制**：
  - 文本级，不是语义：`typealias SE = SearchEngine; SE(...)`、`let f = RecognizeRules.pick`、动态拼接、`registerDefaults` 代替 `UserDefaults.standard` 等别名/绕过抓不到；不能证明官方顺序真的没重排、队列真是整列、卡面字段真取 `main`（由 `RecognizeRulesTests`/`RecognizeEngineTests` 单测 + UI + 真机 D-REC 钉住）；不能证明录音真的没上传第三方（R4 只证无文件写入 + 采集/指纹使用点唯一；上传协议靠网络层评审/真机预算核对）；
  - R4a 只扫列出的四个识曲目录：`JZNetwork/Recognize/**` 适配器写文件抓不到（适配器只解析 HTTP，仍靠评审/测试）；`JZAudio/AudioSessionLive.swift` 不在 R4a；
  - R5a 只禁 `JZFeatures/Recognize/**` 的 sleep：`App` 启动/组合根的 sleep 不归 G24（G04 仍缺位，infra 已登记缺口）；`RecognizeEngine` 自身直接 `Task.sleep` 不被 R5b 抓（R5b 只抓吞错；引擎倒计时经注入 ticker，靠设计与单测）；`ContinuousClock` 在 Domain 截止竞速里允许（真库 `RecognizeEngine+Resolve.swift` 使用）；
  - R5b 空 `catch` 只认 `catch {}` / `catch { }`（含换行）：`catch let e { }`、`catch where ... { }` 等变体抓不到；`try?` 只认 `try ?`（`try!` 不归本闸）；
  - R6 只认字符串字面量里的 `原唱`：`"原" + "唱"`、拼接/变量、raw string 插值表达式抓不到；注释里的「原唱」不算；App 文案不在 R6 范围；
  - R7 按词根判 `DemoRecognize` / `JZ_RECOGNIZE_`：改名的 demo 开关（如 `isDemoMode`）抓不到；不区分 `#if DEBUG`/Release（产品包内即使 `#if DEBUG` 也判红，需同行逃逸并写理由）；
  - R2e 规则文件识别依赖 JZCore 内 `func resolve(` / `func fallbackOriginal(` 或 `RecognizeRules.swift`：若把 `resolve` 定义在别处且 `RecognizeRules.swift` 只是空壳，需同步改闸（README 此处已写清）；R2c 只认字面量 `recordHistory: false`（先建变量再传默认 `true` 会红；用常量/非字面量写法需同行逃逸并写理由）；
  - raw string（`#"..."#`）与正则字面量不做完整 Swift 词法（同 `gate_util` 口径）；闸只认文本，不区分 `#if DEBUG` / Release 分支（与 G22/G23 同口径）。

## G25 心动第二源

- **抓什么**：心动链上长出第二份真值 / 第二套判定 / 文案散落 / 第二存储 / 升档 / 纯逻辑偷读时钟 / 自造队列 / demo 渗入 —— 白名单外构造 `HeartbeatEngine(` / `HeartbeatSignalStore(` / `HeartbeatSignalCollector(` / `HeartbeatPlayRecorder(` / `HeartbeatStreamResolver(` 或调用 `HeartbeatProfileRules.buildProfile(` / `HeartbeatRanker.` / `HeartbeatMix.` / `HeartbeatColdStart.`（旧版「画像/打分/惩罚各算各」）；`JZFeatures/Player` / `Settings` 自己读信号源（`SearchServing` / `SearchEngine` / `DiscoverRepository` / `DownloadServing` / `LibraryStore` / 心动内部端口与模型）或自算规则；理由/降级/设置/队列文案字面量散落在 Player/Settings/Domain/桥；`UserDefaults` / `@AppStorage` / 旧版 `heartbeat_disliked` / `heartbeat_events` / `Caches/Heartbeat` / `hb_*` 缓存与复制 `Data/HeartbeatState.json` 路径；心动 Domain/桥直接 `URLSession` / `FileManager` / `MediaCache` / `cache.store` / `QualityStreamServing` / `resolve(..., quality:)` / `DownloadEngine` / `DownloadResolver` / `AVAudio` / 具体 `StreamEngine`（升档 D-06）；`JZCore/Heartbeat*` 里 `Date()` / `Date.now` / `Date.init()` / `Task.sleep` / I/O；心动 Domain 里 `Task.sleep` / `try?` / 空 `catch {}`；心动 Domain 自造队列（`.startQueue(` / `QueueFactory.` / `PlayQueue(` / `QueueStarter`）或 Feature 直接发 `heartbeatAdvance`；`DemoHeartbeat` / `JZ_HEARTBEAT_*` 渗进产品包（G22 R5 不覆盖这两个词根）。
- **为什么编译器管不了**：`HeartbeatEngine(...)`、`UserDefaults.standard`、`SearchServing`、`DownloadServing`、`QualityStreamServing`、`try await Task.sleep(...)`、`try?`、`"暂无新歌"`、`DemoHeartbeat`、`JZ_HEARTBEAT_*` 全是合法 Swift，编译结果和正确写法一模一样；编译器不问「引擎/存储/采集有几份、Feature 有没有自己读信号或算推荐、文案从哪来、状态谁落盘、取流有没有升档、纯逻辑有没有偷读时钟、队列谁构造、demo 有没有进 Release」。
- **结构解（M7-S2 计划 §8.1 / §8.3 / §0.2）**：一套引擎 `HeartbeatEngine: HeartbeatServing, HeartbeatAdmin, HeartbeatNextProviding` 只由 App 组合根（`App/AppContainer+Heartbeat.swift`）装配，Feature 只拿 `HeartbeatServing` / `HeartbeatAdmin` / `HeartbeatSnapshot` / `HeartbeatPick` / `HeartbeatCopy` / `SettingsStore` / `LibraryDataAdmin`；一套信号/存储 `HeartbeatSignalStore` 是 `Data/HeartbeatState.json` 唯一写者（路径唯一定义在 `HeartbeatPolicies.stateFilePath`，经 `JSONFileStore`），`HeartbeatSignalCollector` 只读既有端口（收藏/下载/搜索日期/导入只读/播放事件）；一套规则只经 JZCore 纯逻辑（`HeartbeatProfileRules` / `HeartbeatRanker` / `HeartbeatMix` / `HeartbeatColdStart`，无 `Date()` 默认值/无 sleep/无 I/O）；一套文案只在 `HeartbeatCopy`（错误词仍归 G15 `FailureCopy`）；一套取流只经 `HeartbeatStreamResolving` → `StreamServing.resolve(..., intent: .heartbeat, before:)`（`HeartbeatStreamResolver` 唯一桥，不升档 D-06）；队列只追加只经 `PlaybackControlling.send(PlaybackEvent.heartbeatAdvance)`；Demo 只换外部端口（`DemoHeartbeat*` / `JZ_HEARTBEAT_*` 只在 App/UITests/Tests；真实引擎/规则/`PlaybackEngine`/`PlayerModel` 不换）。
- **口径（可执行的那一句）**：扫描 `ios-v3/Packages/*/Sources/**/*.swift` 与 `ios-v3/App/**/*.swift`；Tests/UITests 不扫。**R1/R2/R5/R6/R7 判去注释、去字符串后的代码**；**R3/R4b 读字符串字面量**；**R4a/R8 判去注释代码+字符串**（`commentless`）；R5 的升档实参用只去注释代码解析 `resolve(...)` 实参。下列任一命中即红：
  1. **R1 第二引擎/第二存储**：全产品源码 + App 出现 `HeartbeatEngine(` / `HeartbeatSignalStore(` / `HeartbeatSignalCollector(` / `HeartbeatPlayRecorder(` / `HeartbeatStreamResolver(`（含 `.init(`）、`HeartbeatProfileRules.buildProfile(`、`HeartbeatRanker.` / `HeartbeatMix.` / `HeartbeatColdStart.` → 只许出现在 `JZCore/Heartbeat*`（含 `Policies/Heartbeat*`）、`JZDomain/Heartbeat/**`、`JZDomain/Stream/HeartbeatStreamResolver.swift`、`ios-v3/App/**`；出圈红。`HeartbeatPlayRecorder(` / `HeartbeatStreamResolver(` / `HeartbeatColdStart.` 是计划 §8.4 基线 6 token 的同族补全（同属唯一引擎/桥/信号源；合法位置只增加 App/本文件，不误伤）。
  2. **R2 Feature 不读信号/不自算**：`JZFeatures/Player/**`、`JZFeatures/Settings/**` 出现 `HeartbeatEngine` / `HeartbeatSignalStore` / `HeartbeatSignalCollector` / `HeartbeatPlayRecorder` / `HeartbeatStreamResolver`（整词，含 `(` 构造）、`HeartbeatProfileRules.` / `HeartbeatRanker.` / `HeartbeatMix.` / `HeartbeatColdStart.`、`SearchServing` / `SearchEngine` / `DiscoverRepository` / `DownloadServing` / `LibraryStore`，以及信号/取流/下一首端口与内部模型（`HeartbeatSignalReading` / `HeartbeatPlaylistReading` / `HeartbeatHotChartReading` / `HeartbeatSignalStoring` / `HeartbeatSettingsReading` / `HeartbeatStreamResolving` / `HeartbeatNextProviding` / `HeartbeatProfile` / `HeartbeatSignals` / `HeartbeatScored` / `HeartbeatRankContext` / `HeartbeatHotEntry` / `HeartbeatSearchHint`）→ 红；只许 `HeartbeatServing` / `HeartbeatAdmin` / `HeartbeatSnapshot` / `HeartbeatPick` / `HeartbeatCopy` / `SettingsStore` / `LibraryDataAdmin` 等。**注意**：在 Player/Settings 里构造 `HeartbeatEngine(` 等同时命中 R1 与 R2（两条都报）；`HeartbeatProfileRules.decay(` 等非 `buildProfile` 成员只报 R2（R1 只抓 `.buildProfile(`）。
  3. **R3 文案只在 JZCore**：`JZFeatures/Player/**`、`JZFeatures/Settings/**`、`JZDomain/Heartbeat/**`、`JZDomain/Stream/HeartbeatStreamResolver.swift` 的字符串字面量含任一关键词 → 红：`你下载过` / `你收藏过` / `来自你导入的` / `搜过「` / `因为你常听` / `你常听的歌手` / `和《` / `同风格` / `为你探索` / `热歌榜第` / `大家都在听` / `暂无新歌` / `正在按你的口味` / `已停在最后一首` / `选不出下一首` / `已减少《` / `恢复被减少` / `向左更多没听过`；每个关键词命中报一条，多行字符串按关键词实际所在行报；文案只许引用 `HeartbeatCopy.*`（错误词走 `FailureCopy.*`）。
  4. **R4 无第二存储/缓存**：
     - **R4a** 心动相关文件（`JZCore/Heartbeat*`、`Policies/Heartbeat*`、`JZDomain/Heartbeat/**`、`JZDomain/Stream/HeartbeatStreamResolver.swift`、`JZFeatures/Player/**`、`JZFeatures/Settings/**`）出现 `UserDefaults` / `@AppStorage` / `heartbeat_disliked` / `heartbeat_events` / `Caches/Heartbeat` / `hb_` 缓存前缀（去注释代码+字符串）→ 红；
     - **R4b** 任何被扫描文件（产品包 + App）的字符串字面量出现 `Data/HeartbeatState.json`，只许出现在 `JZCore/Policies/HeartbeatPolicies.swift` 与 `JZDomain/Heartbeat/HeartbeatSignalStore.swift`（App/其它文件一律引用 `HeartbeatPolicies.stateFilePath` 或由 store 默认）→ 其余红。
  5. **R5 取流/落盘/升档**：`JZDomain/Heartbeat/**` + `JZDomain/Stream/HeartbeatStreamResolver.swift` 出现 `URLSession` / `FileManager` / `MediaCache` / `cache.store` / `QualityStreamServing` / `DownloadEngine` / `DownloadResolver` / `AVAudio` / `StreamEngine`，或 `resolve(...)` 调用带 `quality:` 实参、或任一位置实参以 `quality` 开头（`resolve(quality, ...)` / `resolve(target, quality, ...)`）→ 红；候选只经 `HeartbeatStreamResolving` → `StreamServing.resolve`（intent `.heartbeat`，不升档 D-06）；状态只经 `JSONFileStore`；`PlaybackTarget(` 在桥里允许。
  6. **R6 纯逻辑/不睡**：
     - **R6a** `JZCore/Heartbeat*.swift`（含 `Policies/Heartbeat*`）出现无参 `Date()`（含 `Date.now` / `Date.init()`）、`Task.sleep`、`URLSession`、`FileManager`、`JSONFileStore` → 红；
     - **R6b** `JZDomain/Heartbeat/**` 出现 `Task.sleep`、`try?`、空 `catch {}`（含换行）→ 红（等待用 `ContinuousClock().sleep(until:)` / Deadline；`try await` 与有语句的 `catch` 不算）。
  7. **R7 队列入口**：
     - **R7a** `JZDomain/Heartbeat/**` 出现 `.startQueue(` / `QueueFactory.` / `PlayQueue(` / `QueueStarter` → 红（只许 `PlaybackEvent.heartbeatAdvance` 经 `PlaybackControlling.send`）；
     - **R7b** `JZFeatures/**` 出现 `heartbeatAdvance` 整词（覆盖 `send(.heartbeatAdvance` / `send(PlaybackEvent.heartbeatAdvance` / 先赋给变量再 `send`）→ 红（走 `HeartbeatServing` / `PlayerModel`）。
  8. **R8 Demo 隔离**：`ios-v3/Packages/*/Sources/**` 出现 `DemoHeartbeat` / `JZ_HEARTBEAT_`（去注释代码+字符串）→ 红（App / UITests / Tests 允许；`#if DEBUG` 也不放行产品层）。
- **允许与不查（写明理由，别扩）**：
  - 注释、块注释、多行字符串里的同形文本不红（R1/R2/R5/R6/R7 判去注释去字符串代码；R4a/R8 判去注释但保留字符串；R3/R4b 只读字符串字面量、注释跳过）；但 Player/Settings/Domain 的**字符串**里写 18 关键词会红（R3 要抓的散落形态）；产品包**字符串**里写 `DemoHeartbeat`/`JZ_HEARTBEAT_` 会红（R8）；HB 相关文件字符串里的 `UserDefaults`/`hb_` 等也会红（R4a 判 commentless，属有意从严）；
  - `JZCore/Heartbeat*`：`Heartbeat.swift`、`HeartbeatProfileRules.swift`、`HeartbeatRankRules.swift`、`Policies/HeartbeatPolicies.swift`（`stateFilePath = "Data/HeartbeatState.json"` 唯一源）、`Policies/HeartbeatCopy.swift`（全部 18 关键词与其它文案唯一源）；
  - `JZDomain/Heartbeat/**`：`HeartbeatEngine(...)` / `HeartbeatSignalStore(...)` / `HeartbeatSignalCollector(...)` / `HeartbeatPlayRecorder(...)`、`HeartbeatProfileRules.buildProfile(`、`HeartbeatRanker.*`、`HeartbeatMix.*`、`HeartbeatColdStart.*`、`PlaybackControlling`、`JSONFileStore`、`SearchServing`、`DownloadServing`、`LibraryStore`、`MigrationPaths`、`Date(timeIntervalSince1970:)`、`Date.init` 注入、`try await`、有语句的 `catch`、`ContinuousClock().sleep(until:)`、`Task { ... }`、`PlaybackEvent.heartbeatAdvance` 经 `PlaybackControlling.send`；`HeartbeatPorts.swift` 的 `extension DiscoverRepository: HeartbeatHotChartReading` 与各端口协议合法；
  - `JZDomain/Stream/HeartbeatStreamResolver.swift`：`PlaybackTarget(display:)` 唯一桥、`StreamServing.resolve(..., intent: .heartbeat, before:)`；不升档；
  - `JZFeatures/Player/**` / `Settings/**`：`HeartbeatServing` / `HeartbeatAdmin` / `HeartbeatSnapshot` / `HeartbeatPick` / `HeartbeatCopy` / `SettingsStore` / `LibraryDataAdmin` / `PlaybackControlling` / `QueueStarting` / `LyricsServing`；`send(.command(.next))` / `send(.userTappedRow(...))` 等非 `heartbeatAdvance` 事件；`"心动模式"` / `"不感兴趣"` / `"熟悉度"` / `"来自心动"` / `"高品 320k"` 等非 18 关键词 UI 文案；`player.heartbeat.*` / `settings.heartbeat.*` / `sheet.queue.upcoming.*` 等 identifier（点号 `heartbeat.` 不是 `hb_`/`heartbeat_disliked`）；
  - `JZFeatures/FeatureFactory.swift`、`JZFeatures/Search/**`、`JZFeatures/Discover/**`、`JZFeatures/Download/**` 等非 Player/Settings 的 Feature 文件不归 R2：`SearchModel` 合法用 `SearchServing`、Home 合法用 `DiscoverRepository`、下载模型合法用 `DownloadServing`；
  - `JZDomain/Download/**` 的 `DownloadEngine` / `resolve(..., quality:)` / `MediaCache` / `AVAudioSession` 与 `JZDomain/Stream/StreamEngine.swift` 的 `QualityStreamServing` / `cache.store` 不归 R5（它们是取流/下载实现自身，不是心动桥/Domain）；`JZCore/PlaybackRules.swift` 等非 `Heartbeat*` 的 JZCore 文件不归 R6a；`JZDomain/Library/LibraryStore.swift` 的 `Data/SearchHistory.json` 等普通路径不归 R4b；
  - `ios-v3/App/**`（组合根）合法构造 `HeartbeatEngine(` / `HeartbeatSignalStore(` / `HeartbeatSignalCollector(` / `HeartbeatPlayRecorder(` / `HeartbeatStreamResolver(`、`HeartbeatRanker.` / `HeartbeatMix.` / `HeartbeatColdStart.`、`SearchEngine(`、`DemoHeartbeat*`、`JZ_HEARTBEAT_*`；`App` 不复制状态路径字面量（R4b 也扫 App：只许策略表 + SignalStore，App 用 store 默认或 `HeartbeatPolicies.stateFilePath`）；`ios-v3/UITests/**`、`**/Tests/**` 不扫（含 `JZ_HEARTBEAT_*` / `DemoHeartbeat` / `try?` / `Date()` / `UserDefaults` / `"Data/HeartbeatState.json"` 均不红）。
- **逃逸标记**：`// gate-g25-ok`，**必须与违规同一行**，且标记后必须写理由（如 `// gate-g25-ok 验收探针，M7 收口删除`）；写上一行不算，只写标记不写理由不算，写在字符串 / 多行字符串 / 块注释里的同形文本不算注释逃逸，其它闸的逃逸标记（`gate-g24-ok` / `gate-g22-ok` / `gate-g21-ok` / `gate-g16-ok` / `gate-g03-ok` / `gate-g01-ok` 等）不放行 G25；多行字符串与 `Data/HeartbeatState.json` 按实际所在行报、逃逸标记写该行；R3 同一行多个关键词整行豁免（该行有带理由的同行标记即可）。
- **对应 FR / NFR**：FR-HB-001（第 4 模式 + 理由条）/ FR-HB-002（五路信号画像）/ FR-HB-003（理由取最强证据、文案唯一）/ FR-HB-004（去重/惩罚/多样性统一）/ FR-HB-005（不感兴趣与计数恢复）/ FR-HB-006（预取与接续、降级不静默、D-06 不升档）/ FR-HB-007（队列只追加、末尾不回）/ FR-HB-008（冷启动热歌）；FR-SET-008（设置心动组）；FR-PLAY-003（队列入口）；NFR-ARCH-001（单一真值源）/ NFR-ARCH-002（依赖方向）/ NFR-ARCH-004（取流唯一通道）/ NFR-ARCH-005（视图层禁令）/ NFR-REL-001（不吞错）；v3-M7 S2；计划 §0.2 T1/T4/T7/T10/T11、§1.1 S2-9、§8.1–§8.4；`work/m7-hb-context.md` §4.12。
- **考试**：`g25_heartbeat_second_source_test.py`（56 组红样本 + 29 组绿样本 + 3 条环境断言；其中 11 组为逃逸红样本、9 组为同行逃逸绿样本）。红样本 = R1 9 token 一次计数 9 / 桥只认 `HeartbeatStreamResolver.swift` / `JZCore/PlaybackReducer.swift` 调 `HeartbeatMix.` / `JZFeatures/Search` 造引擎 / `HeartbeatEngine.init(`+`HeartbeatSignalStore.init(` 显式 init 别名 2；R2 Player 7 内部端口 / 6 内部模型 / 5 信号源 / `HeartbeatProfileRules.decay(` / 全部 9 个 R1 形态与 R1 各报一条共 18 / Settings 造存储 R1+R2 共 2 / 5 信号源 / 2 端口 / 仅类型标注 `HeartbeatEngine`+`HeartbeatSignalStore`（无括号）2；R3 Player 18 关键词一次计数 18 / Settings 2 / Domain 3 / 桥 2 / 多行字符串实际行；R4 Domain 6 token 一次计数 6 / Player `@AppStorage("heartbeat_disliked")` 2 / Settings `UserDefaults`+`heartbeat_disliked` 2 / 状态路径在 LibraryStore、App、Domain 引擎各 1；R5 Domain 9 token 一次计数 9 / 桥 `QualityStreamServing`+`resolve(..., quality:)` 2 / 位置 `resolve(quality, ...)` 1 / 桥 `URLSession`+`MediaCache` 2；R6 `JZCore/HeartbeatRankRules` 7 token 一次计数 7 / 默认参数 `now: Date = Date()` / Domain `try?` / `catch {}`+多行空 catch 2 / Domain `Task.sleep`；R7 Domain 4 token 一次计数 4 / Player 3 种 `heartbeatAdvance` 形态 / Settings 直接 send；R8 Domain `DemoHeartbeat` / JZCore `JZ_HEARTBEAT_FAST` / Player `"DemoHeartbeat"` / JZAudio `JZ_HEARTBEAT_PLAN` / JZNetwork `JZ_HEARTBEAT_SIGNALS` / `#if DEBUG` 内 `DemoHeartbeatStub` 仍红；逃逸（R1/R2/R3/R4a/R4b/R5/R6a/R6b/R7a/R7b/R8 各一组：裸标记/上一行/块注释/其它闸/字符串内标记仍红）。绿样本 = 核心 5（`Heartbeat.swift` 只存 Date 类型、`HeartbeatProfileRules`/`HeartbeatRankRules` 纯逻辑、`HeartbeatPolicies` 状态路径唯一源+注释里的 demo/UserDefaults 不算、`HeartbeatCopy` 全 18 关键词只在 JZCore）、域 6（`HeartbeatPorts` 的 `extension DiscoverRepository: HeartbeatHotChartReading`、`HeartbeatSignalStore` 的 `JSONFileStore`+路径字面量、`HeartbeatSignalCollector` 的 `DownloadServing`/`JSONFileStore`、`HeartbeatPlayRecorder` 的 `PlaybackControlling`+`Task {}`、`HeartbeatEngine` 的 `PlaybackControlling`/`SearchServing`/`HeartbeatCopy`/`heartbeatAdvance` 经 send/`ContinuousClock`/非空 catch、`HeartbeatStreamResolver` 的 `PlaybackTarget(`+`intent: .heartbeat`）、Features 5（PlayerModel、HeartbeatStrip、QueueSheet/MoreMenu/Settings 心动组、SettingsModel、FeatureFactory+Search/Discover/Download 非 Player/Settings 范围）、App 1（组合根合法构造+R8 允许的 `DemoHeartbeat`/`JZ_HEARTBEAT_*`）、UITests/Tests 越界不扫、注释/字符串/非 HB 边界树（`JZCore/PlaybackRules.swift` 的 `Date()`、`JZDomain/Download/DownloadEngine.swift` 的 `quality:`/`MediaCache`/`AVAudioSession`、`JZDomain/Stream/StreamEngine.swift` 的 `QualityStreamServing`/`cache.store`、`JZDomain/Library/LibraryStore.swift` 普通路径不红）、整树、同行逃逸 9 组；另验空仓库/没有 ios-v3/根不存在（绿/绿/exit 2）。
- **真实边界与误报处理（2026-12-17 接入）**：
  - **R1 白名单补全 + 显式 init 别名**：计划 §8.4 R1 列 6 个 token；接入时把同族的 `HeartbeatPlayRecorder(`、`HeartbeatStreamResolver(`（构造）与 `HeartbeatColdStart.`（自算冷启动）纳入同一白名单（合法位置只有 `JZCore/Heartbeat*`、`JZDomain/Heartbeat/**`、桥、`App`），防「白名单外另起录制器/第二座桥/第二处冷启动」绕过；构造形态同时匹配 `X(`、`X (` 与 `X.init(`（显式 init 别名不能绕过，考试 `R1ExplicitInitAlias` 钉住）；不误伤真实落盘（`HeartbeatPlayRecorder(` 只在 App 构造，`HeartbeatStreamResolver(` 只在 App 构造，`HeartbeatColdStart.` 只在 `JZDomain/Heartbeat` 引擎调用）。
  - **R2 从计划禁表补内部端口/内部模型/整词**：计划 §8.4 R2 的 12 个 token 之外，把 `HeartbeatSignalReading` / `HeartbeatPlaylistReading` / `HeartbeatHotChartReading` / `HeartbeatSignalStoring` / `HeartbeatSettingsReading` / `HeartbeatStreamResolving` / `HeartbeatNextProviding`（信号/取流/下一首端口）与 `HeartbeatProfile` / `HeartbeatSignals` / `HeartbeatScored` / `HeartbeatRankContext` / `HeartbeatHotEntry` / `HeartbeatSearchHint`（内部模型）纳入禁表；若 Feature 通过 App 注入的信号端口直接读信号，仅禁 `HeartbeatSignalCollector(` 抓不到，故补齐。`HeartbeatEngine` 等 5 个具体类型按整词判（不只 `(`），防 Feature 持有具体引擎类型绕过；`HeartbeatServing`/`HeartbeatAdmin` 等不匹配（整词）。计划列出的 `SearchServing`/`SearchEngine`/`DiscoverRepository`/`DownloadServing`/`LibraryStore` 只扫 `JZFeatures/Player/**` 与 `JZFeatures/Settings/**`，`SearchModel`/`FeatureFactory`/Discover/Download 等不误伤。
  - **R3 关键词表**：按计划 §8.4 的 18 个关键词原文逐条；`HeartbeatCopy` 为唯一源（JZCore 不扫）。真实 UI 文案 `心动模式`/`不感兴趣`/`熟悉度`/`来自心动`/`高品 320k` 等不在表内，不误伤；`SettingsNote` 已改用 `HeartbeatCopy.settingsNote`（接入时首版真实仓库曾在 `SettingsSectionPlayback.swift:105` 命中「向左更多没听过」硬编码，hb-ui 按计划改为引用 `HeartbeatCopy` 后 0 命中——这正是 R3 要抓的散落形态，未放宽规则）。
  - **R4b 扫描面**：计划写「字符串 `Data/HeartbeatState.json` 只许 `HeartbeatPolicies.swift` 与 `HeartbeatSignalStore.swift`」；实现按**全部被扫描文件**（产品包 + App）判，范围比「HB 相关文件」更宽（App/资料库/迁移若复制路径字面量也红，应引用 `HeartbeatPolicies.stateFilePath` 或 store 默认）。真实落盘：`HeartbeatPolicies.swift` 是唯一字面量定义，`HeartbeatSignalStore.swift` 用 `HeartbeatPolicies.stateFilePath` 默认参数，`AppContainer+Heartbeat` 不写字面量 → 0 命中。`HeartbeatPlayRecorder.swift`/`HeartbeatPorts.swift` 注释里的路径不算（R4b 只读字符串字面量）。
  - **R5 升档判定**：除 `QualityStreamServing` 外，`_calls` 解析 `resolve(...)` 实参，`quality:` 具名或首个位置实参 `quality…` 均红；`StreamServing.resolve(PlaybackTarget(display: track), intent: .heartbeat, before: deadline)` 的实参（`PlaybackTarget(...)`/`intent:`/`before:`）不红；`func resolve(_ track: DisplayedTrack, before deadline: Deadline)` 声明不红。`StreamEngine`（具体取流引擎）也纳入 R5 禁表：心动 Domain/桥只应拿 `HeartbeatStreamResolving` / `StreamServing` 端口，不直接持具体引擎；`JZDomain/Stream/StreamEngine.swift` 与 `JZDomain/Download/**` 不归 R5（自身实现 `QualityStreamServing` / `quality:` 合法）。
  - **R6 纯逻辑边界**：`Date.now`/`Date.init()` 与无参 `Date()` 同禁（无参构造的等价偷读时钟）；`Date(timeIntervalSince1970:)`/`now: Date` 入参/`Date` 类型不红；R6a 只扫 `JZCore/Heartbeat*`（`PlaybackRules.swift` 等非心动 JZCore 文件不红）；R6b 只扫 `JZDomain/Heartbeat/**`（桥的 `try?`/空 catch 由 G03 扫 JZDomain 兜底，桥的 `Task.sleep` 不在 R6b，桥应只做取流转发）。
  - **R7 队列入口**：R7a 只扫 `JZDomain/Heartbeat/**`（允许 `PlaybackEvent.heartbeatAdvance` 经 `PlaybackControlling.send`）；R7b 扫全部 `JZFeatures/**`，按整词 `heartbeatAdvance` 判（覆盖 `send(.heartbeatAdvance`、`send(PlaybackEvent.heartbeatAdvance` 与先赋变量再 `send`）；`send(.command(.next))`/`send(.userTappedRow(...))` 不红。`PlayerModel.play(from:)` 等既有 `starter` 调用不红。
  - **R8 与 G22 R5 分工**：G22 R5 扫 `DemoDiscover`/`JZ_DISCOVER_`/`JZ_DEMO`；G25 R8 扫 `DemoHeartbeat`/`JZ_HEARTBEAT_`（全部 `Packages/*/Sources/**`）。`HeartbeatPolicies.swift` 文档注释里的 `JZ_HEARTBEAT_FAST` 不红（R8 判去注释代码+字符串）；`App/DemoHeartbeat.swift` 与 `App/AppContainer+Heartbeat.swift` 的 `DemoHeartbeat*`/`JZ_HEARTBEAT_*` 合法（App 不扫）；若借 `#if DEBUG` 把 demo 夹具塞进产品包仍红（考试 `R8IfDebugStillRed` 钉住）。
- **真实仓库当前结果（2026-12-17 23:44 复扫；产品源码自 23:33 未再变动）**：`g25_heartbeat_second_source.py --root .` **0 命中**（扫描 307 个 Swift 文件；产品代码无任何 `// gate-g25-ok` 豁免）；`g25_heartbeat_second_source_test.py` **56 红 + 29 绿 + 3 环境全过**（约 8.9s）；`run_all.py` **21 道闸 + 21 场考试全绿**（42 项，64.2s；其余 20 闸保持全绿）；`check_pbxproj_v3.py` 通过（114 对象 / 3 target）。接入过程中 G25 对真实 HB 代码无命中、未加任何 `// gate-g25-ok` 豁免；唯一一次「疑似误报」是 `SettingsSectionPlayback.swift:105` 硬编码 `向左更多没听过`，属真实违规（已由 hb-ui 改为引用 `HeartbeatCopy.settingsNote`，非规则放宽）。M2/M3/M4 变异（Player 持有 `SearchServing` / SignalStore 写 `UserDefaults` / 产品包混入 `DemoHeartbeat`）已在临时副本上按真实落盘文件验证：G25 均 exit 1 且命中 `G25 R2`+`SearchServing` / `G25 R4`+`UserDefaults` / `G25 R8`+`DemoHeartbeat`（M1 为 `HeartbeatRankTests` 行为红，不归 G25；正式演练由 lead 的 `tools/dev/g25_heartbeat_drill.py` 跑）。
- **已知限制**：
  - 文本级，不是语义：`typealias HE = HeartbeatEngine; HE(...)`、`let make = HeartbeatEngine.init; make(...)`、`typealias HR = HeartbeatRanker; HR.score(...)`、`let f = HeartbeatProfileRules.buildProfile; f(...)`、动态拼接、改名换壳等别名/绕过抓不到；不能证明推荐理由真的取最强证据、惩罚/MMR 真的全通道生效、预取真的走 `StreamServing`（由 `HeartbeatRankTests`/`HeartbeatEngineTests`/`HeartbeatPlaybackTests` + 真机钉住）；
  - R1 只认构造/调用形态与 `HeartbeatRanker.`/`HeartbeatMix.`/`HeartbeatColdStart.`：非白名单文件里仅做类型标注/持有（`let e: HeartbeatEngine`）不在 R1 射程（Player/Settings 由 R2 整词覆盖；其它层靠 G19/评审/单测）；
  - R2 是「禁表」而非真正白名单：新造不在表内的信号/自算助手（如 `HeartbeatSignalReader`）或把信号端口改名抓不到；`HeartbeatPolicies`/`HeartbeatTiming` 未禁（UI 读策略常量不是信号/自算；若 UI 自己用策略数字重算推荐，需靠评审/单测）；
  - R3 只认 18 个关键词原文：改写措辞（「你曾下载过」/「榜单第 N 名」）抓不到；拆成 `"热歌榜第" + ...` 仍会红（关键词在字符串里）；`HeartbeatCopy` 之外的动态拼接（`"暂无" + "新歌"`）抓不到；raw string（`#"..."#`）不做完整 Swift 词法；`"心动模式"`/`"不感兴趣"` 等不在关键词表（按计划 §8.4 口径）；
  - R4a 的 `hb_` 只认小写前缀（`HB_`/`hb-` 抓不到）；`UserDefaults`/`@AppStorage` 在字符串里也红（判 commentless，有意从严）；R4b 只认整串 `Data/HeartbeatState.json`（拆串/只写 `HeartbeatState.json` 抓不到；SignalStore 改名需同步改闸）；`Caches/Heartbeat` 只认该字面写法（改成 `Caches/HB` 抓不到）；
  - R5 只扫 `JZDomain/Heartbeat/**` 与精确桥文件：自造 `HTTPClient` 等非 `URLSession` 网络封装、从 App 把网络能力注入 Domain 抓不到（靠端口收窄/G19/评审）；`MediaCache` 按前缀判（`MediaCachePort` 也红）；
  - R6a 只抓 `Date()` / `Date.now` / `Date.init()`：`Calendar.current` / `TimeZone.current` / `ProcessInfo.processInfo` / `UUID()` 等非确定性来源抓不到；R6b 只扫 `JZDomain/Heartbeat/**`（桥的 `try?`/空 catch 归 G03；桥的 `Task.sleep` 不归 R6b）；`catch let e { }`、`catch where ... { }` 等变体空 catch 抓不到（同 G03/G24 口径）；`try!` 不归本闸；
  - R7b 的整词 `heartbeatAdvance` 对「正常代码里仅出现该词」也会红（如特征名 `let heartbeatAdvanceEnabled`；`code` 已去字符串，字符串里的同形文本不红）；Feature 若经其它事件（如 `.userTappedRow`）间接触发队列推进不归 R7b（由 `PlaybackEngine`/单测守）；`App` 发送 `heartbeatAdvance` 不归 R7b（App 是组合根，现有流程由 Domain 引擎发）；
  - R8 按词根判 `DemoHeartbeat` / `JZ_HEARTBEAT_`：改名的 demo 开关（`isDemoMode`、`JZ_HB_FAST`）抓不到；不区分 `#if DEBUG` / Release（产品包内即使 `#if DEBUG` 也判红，需证明不含 demo 或同行逃逸）；`DemoHeartbeat` 作为正常类型名出现在产品包也会红（有意的词根禁令）；
  - raw string（`#"..."#`）与正则字面量不做完整 Swift 词法（同 `gate_util` 口径）；闸只认文本，不区分 `#if DEBUG` / Release 分支（与 G22/G23/G24 同口径）。
