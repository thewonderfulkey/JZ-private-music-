# M0 静态闸（tools/gates）

> **闸规则与代码同源：规则在 `<gate>.py`，考试在 `<gate>_test.py`；没有考试的闸不许合。**
>
> 架构 §11.1：能交给编译器的绝不写闸；写闸必须同时写红/绿样本，否则闸自己就是下一个假绿。
> 本目录 M0 交付 G01 / G02 / G03 / G05 / G10 / G13 / G19 七道闸；后续按同一模板（规则 + 考试 + 本文件一段）补到 G20 / G21 / G22 / G23，现共 19 道闸。
> G19 是 2026-12-13 从 A-1 演练实测里补出来的：Xcode 打包构建不执行 SwiftPM 依赖图，依赖方向只能靠闸。
> G05 / G10 是 2026-12-13 给 v3 补的两道「语义级」闸：单例与诊断读数都是合法语法，编译器永远不管。
> G22 是 2026-12-15 给 M6 S1 发现页补的：发现缓存/显隐策略/种子兜底/demo 夹具渗进产品层都是合法 Swift，编译器不管。
> G23 是 2026-12-15 给 M6 S2 B 站榜补的：B 站行展示身份被解析结果回写/冒充、取流种子绕过 `TrackSeedProviding`、Feature 持有解析结果、B 站 seed 自造身份判定都是合法 Swift，编译器不管（FR-HOME-009 历史复发 3 次）。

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
# 仓库根目录：19 道闸 + 19 场考试，全绿 exit 0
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

# 单场考试
python tools/gates/g01_inline_numbers_test.py
python tools/gates/g05_singleton_whitelist_test.py
python tools/gates/g10_diagnostics_read_test.py
python tools/gates/g21_settings_second_source_test.py
python tools/gates/g22_discover_second_source_test.py
python tools/gates/g23_bili_identity_test.py
```

- 只用 Python 3 标准库，不联网；考试全部在 `tempfile` 临时目录里造样本，**不写仓库内文件**。
- 单次全跑约 40–60 秒（38 项，每项一个 Python 子进程；G17/G18/G20/G21/G22/G23 的考试各起多组红/绿样本子进程，G13 走 git）。变慢先看单项耗时。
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
