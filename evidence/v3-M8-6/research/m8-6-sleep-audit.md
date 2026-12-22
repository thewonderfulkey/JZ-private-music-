# M8-6 助眠审计：入口唯一化 + 首次点击“加载很久”根因与方案

- 审计对象：`D:\Projects\Private_music`，分支 `v3/m5-library`，HEAD `812304d2`（工作区存在既有未提交/未跟踪文件，与本审计无关）。
- 范围：只读调研；**未改任何产品代码、测试、文档、手机**；只写本文件。
- 方法：逐行读旧版/新版源码；核对 M7-S3 真机证据与场景/证据脚本；对唯一音源做 **1 次 GET 取样 + 1 次 HEAD 取样**（共 2 次外部请求，未批量探测）。
- 证据等级：`observed`=源码或证据直接可读；`derived`=由源码/证据直接推导；`inferred`=推断（均明确标注）。
- 录屏 `.tmp_m8_6/feedback_1221.mp4`：按工单说明**未直接展示助眠页**；本次**没有**从该录屏测助眠首声；工作区已有该录屏的扫描/提取结果（`.tmp_m8_6/scan/timeline.json`、`.tmp_m8_6/frames/`，时长 303.43s / 9103 帧），补测应另录一段“助眠冷/暖对比”并带屏幕点击时刻。

---

## 0. 结论（先看这里）

### 0.1 入口

1. **旧版没有“发现页右上角月亮”**：旧版发现页顶栏只有左侧 ☰（`topBarLeading`），没有任何 trailing 入口；旧版助眠入口只在 ☰ 侧栏的「助眠模式」行里，行内图标是 `moon.zzz.fill`（**这是侧栏入口的图标，不是发现页顶栏按钮**）。旧版 `SleepView` 还有一个 `moon.zzz`，只是定时按钮图标。
2. **当前 v3 的发现页月亮是 M7-S3 新增**（`DiscoverScreen.swift:98-107`，`discover.sleep.button`，a11y「助眠」；commit `f7583f6f`，按 D4“侧栏+月亮”落地）。侧栏 `sidebar.sleep.entry` 同时存在。
3. **老板 12-21 口径（只保留侧栏、发现页右上角移除月亮）与旧版行为、FR-SLEEP-001“从发现页侧边栏进入”一致**；与 12-18 D4、12-20 K07/U24、iPad 原型的“保留月亮”口径冲突，以最新口径为准并同步文档。
4. **最小且结构性的移除**：删除 `DiscoverScreen` 的 `onOpenSleep` 参数与月亮按钮；`RootShellView` 不再传 `onOpenSleep`；`RootViewModel.openSleep()` 收为私有或并入 `openSleepFromSidebar()`（**唯一 public 入口**）；删除只为月亮服务的 `SleepCopy.sleepEntryLabel` 与 `discover.sleep.button`；同步 `SleepUITests`、G26 闸、M7 真机场景/证据脚本/清单、架构/需求/UI 对齐/M8 iPad 计划。**保留**侧栏入口行内的 `moon.zzz.fill` 与 `SleepView` 定时按钮的 `moon.zzz`（待确认，见 §6）。**不留死标识**（`discover.sleep.button`、`SleepCopy.sleepEntryLabel`、`onOpenSleep` 全部消失）。

### 0.2 首次点击“加载很久”

1. **直接机制（旧版也有，不是 v3 新引入）**：首声必须等**整个音频文件下载完**→校验→写缓存→`AVAudioFile`×2 装载→启动 `AVAudioEngine`→从 0 淡入（约 0.5s）才出声。**没有边下边播、没有预取/预热、没有内置音频包**；音源与旧版相同（唯一 `https://moodist.mvze.net`，84 条相对路径）。旧版 `SleepLibrary.playableFile` 同样整文件 `URLSession.download` 后才返回，`SleepAudioEngine.prepareAndStart` 同样等文件完整才建层起播。
2. **v3 可确定的倒退（主因候选，直接放大“点一次”的等待）**：**预设/恢复路径把冷层准备串行化了**。
   - 新版 `SleepEngine+Presets.swift:109-112`：`for entry in toPrepare { await prepareLayer(...) }`，一条下载/装载完才轮到下一条；`SleepEngine+Playback.swift:97-99` 的恢复路径同样串行。
   - 旧版 `SleepAudioEngine.swift:229-251` 遍历组合时逐项 `switchOn`，而 `switchOn` 在 `:138-140` **每层各起一个 `Task { await prepareAndStart }`**，所有冷层并发。
   - 后果：① 组合首声要等**组合顺序里第一条冷层**下完；若后面的层已缓存/已下载，它会被前面的冷层堵住（旧版会立即出声）；② 全部层就绪 ≈ 各层下载时间之和（旧版 ≈ 最慢一层）；③ 最坏超时 3×30s 串行（旧版 30s 并发）。
   - 结合“之前没听过的声音”：如果点的是「雨夜」等 3 层组合，且其中 1–2 层没听过，旧版能先响已缓存层 / 并行拉冷层；新版会按顺序等完。**这最符合“点一次、没听过的声音要加载很久才出现声音”的体感**（`inferred`：录屏未展示助眠页，无法确认老板点的是单卡还是组合）。
3. **其他 v3 差异（次要/推断，未 A/B 实测）**：新版 `SleepAssetStore` 用 `URLSession.data(for:)` **整包进内存**再原子写（旧版 `URLSession.download` 边下到临时文件再 move）；`turnOn` 在取流前先 `arbiter.acquire(.sleep)`（暂停音乐/激活会话）；`SleepAssetStore.playableFile` 在同 id 正在下载时会等下载完成（旧版不等）。这些都不是“数秒级”的已证根因，但应进入计时分解。
4. **UI 不是“完全没有加载态”**：卡片左侧图标在 `preparing`/`downloading` 时显示 `ProgressView`（`SleepTile.swift:55-75`），引擎在取流前先发 `.preparing` 快照（`SleepEngine+Mix.swift:96-102`）。**但**混音条把 `.preparing` 也显示成「正在播放（N）」（`SleepModel.swift:107-112`），没有进度/a11y 加载态；预设串行时 3 张卡同时转圈但实际只有第 1 张在下载。这是“点了没声、界面却说在播”的误导点。
5. **为什么 M7 真机没暴露**：全量 `evidence/` 中 `sleep.asset:playable:remote` **0 命中**；D-S 轮首播/组合证据全部是 `playable:cache` 或 `playable:download`（如 `d_s03/diag-copy.txt:4-9`、`d_s08/diag/diag-copy.txt:7-8`）；`d_s03` 开跑前缓存已有 15,039,767 B。M7 判据/清单**没有首声延迟项**；单测/UI demo 的 fake 资产是立即完成。在**留存的真机证据**里，冷缓存首次路径没有被验证（不能仅凭“15MB 缓存不知何时写入”反推它验过）。
6. **实测量级（只读取样，非真机）**：真机证据中文件大小 `heavy-rain.mp3`=541,741 B、`rain-on-window.mp3`=838,145 B、`brown-noise.wav`=913,096 B；本机 2026-12-21 单次 GET `https://moodist.mvze.net/sounds/rain/heavy-rain.mp3`：HTTP 200、541,741 B、TTFB **1.833s**、总耗时 **3.472s**（`audio/mpeg`）；HEAD `brown-noise.wav` TTFB 0.915s、未回 `Content-Length`，响应头 `Server: cloudflare`、`cf-cache-status: DYNAMIC`、`Cache-Control: public, max-age=0, must-revalidate`。按同量级推断：单层冷 ≈ 数秒；3 层全冷串行 ≈ 10 秒级；若 3 层中第 3 层已缓存而前两层冷，新版首声会被堵到前两层下完。
7. **推荐方案**：① 立即修入口；② `applyPreset`/`resumePlayback` 冷层并行准备（结构化 helper，保持单层失败隔离/取消/owner 语义）；③ 加载态如实化（`.preparing` 不显示“正在播放”，补 a11y）；④ 加首声计时诊断与冷缓存单测/UI/真机判据；⑤ **预取/预热作为老板拍板项**（进页/切分类预热当前分类，可选加内置组合层；复用 `SleepAssetStore`/`SleepSourceAdapter`，不新增第二套资产/源）；⑥ 换 CDN/自建镜像作为降 TTFB 的源侧选项；⑦ 流式/内置音频包**本轮不建议**（违背 D-20/G26 R7 或大改 D12 混音循环）。

---

## 1. 入口事实：旧版 vs 新版

### 1.1 旧版（`ios/JZMusicHelper`，只读事实）

| 项 | 事实（文件:行号） |
|---|---|
| 发现页顶栏 | 只有 `ToolbarItem(placement: .topBarLeading)` 的 `SidebarMenuButton`（☰）；**没有** trailing 月亮/助眠按钮（[DiscoverView.swift:78-82](ios/JZMusicHelper/Views/DiscoverView.swift#L78-L82)） |
| ☰ 按钮 | `SidebarMenuButton`，`line.3.horizontal`，a11y「打开侧边栏」（[DiscoverSidebar.swift:10-26](ios/JZMusicHelper/Views/DiscoverSidebar.swift#L10-L26)） |
| 侧栏助眠入口 | 唯一一行：`moon.zzz.fill` +「助眠模式」+「八十四种环境音，可叠加」+ chevron；`onSleep` 回调（[DiscoverSidebar.swift:32](ios/JZMusicHelper/Views/DiscoverSidebar.swift#L32)、[:64-70](ios/JZMusicHelper/Views/DiscoverSidebar.swift#L64-L70)、[:94-119](ios/JZMusicHelper/Views/DiscoverSidebar.swift#L94-L119)） |
| 入口 → 页面 | `RootTabView` 把 `onSleep` 设为 `router.pendingSleep = true`（[RootTabView.swift:63-65](ios/JZMusicHelper/Views/RootTabView.swift#L63-L65)）；`DiscoverView` 监听 `pendingSleep` → `showSleep = true` → `navigationDestination` 推 `SleepView`（[DiscoverView.swift:35](ios/JZMusicHelper/Views/DiscoverView.swift#L35)、[:84-91](ios/JZMusicHelper/Views/DiscoverView.swift#L84-L91)） |
| 其它 moon | 仅 `SleepView` 定时按钮的 `Image(systemName: "moon.zzz")`（[SleepView.swift:149-166](ios/JZMusicHelper/Views/SleepView.swift#L149-L166)）；**不是入口** |
| 标识 | 旧版没有 `discover.sleep.button`；无 `sidebar.sleep.entry`（v3 新标识体系） |
| 进入后行为 | `SleepView.onAppear` 置 `router.sleepPageVisible = true` → `MiniPlayerBar` 隐藏迷你条（[SleepView.swift:100-101](ios/JZMusicHelper/Views/SleepView.swift#L100-L101)、[MiniPlayerBar.swift:167](ios/JZMusicHelper/Views/MiniPlayerBar.swift#L167)）；进页不暂停音乐，真正点开声音时 `SleepAudioEngine.onWillStart` 才暂停（[RootTabView.swift:96-99](ios/JZMusicHelper/Views/RootTabView.swift#L96-L99)） |

**结论**：旧版助眠入口**只有侧栏**；发现页没有月亮。老板“只保留侧边栏入口，发现页右上角移除月亮”是在**回到旧版口径**，不是新增约束。

### 1.2 当前 v3

| 项 | 事实（文件:行号） |
|---|---|
| 发现页顶栏 | ☰ `discover.sidebar.button`（a11y「打开侧边栏」）+ 标题「发现」+ `Spacer` + **月亮按钮** `discover.sleep.button`（a11y「助眠」，`moon.zzz.fill`）（[DiscoverScreen.swift:76-112](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Discover/Home/DiscoverScreen.swift#L76-L112)，月亮在 [:98-107](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Discover/Home/DiscoverScreen.swift#L98-L107)） |
| `onOpenSleep` | 存属性/初始化参数/默认空闭包（[DiscoverScreen.swift:21-22](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Discover/Home/DiscoverScreen.swift#L21-L22)、[:27-28](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Discover/Home/DiscoverScreen.swift#L27-L28)、[:36-37](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Discover/Home/DiscoverScreen.swift#L36-L37)）；唯一调用点在 [RootShellView.swift:319](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootShellView.swift#L319) |
| 侧栏入口 | `SidebarOverlay` 仅品牌 + 唯一入口；`sidebar.scrim`/`sidebar.panel`/`sidebar.brand`/`sidebar.sleep.entry`；入口行 `moon.zzz.fill` +「助眠模式」+「84 种环境音 · 定时淡出」；a11y 文案 = `soundAccessibilityLabel("助眠模式", category: "84 种环境音 · 定时淡出")`（[SidebarOverlay.swift:55-139](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/SidebarOverlay.swift#L55-L139)，入口 [:98-139](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/SidebarOverlay.swift#L98-L139)，a11y/标识 [:136-138](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/SidebarOverlay.swift#L136-L138)） |
| 侧栏接线 | `RootShellView` 的 `SidebarOverlay { model.openSleepFromSidebar() }`（[RootShellView.swift:96-98](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootShellView.swift#L96-L98)）；`openSleepFromSidebar` 收侧栏、切发现、`openSleep()`（[RootViewModel.swift:66-71](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootViewModel.swift#L66-L71)） |
| 月亮接线 | `onOpenSleep: { model.openSleep() }`（[RootShellView.swift:319](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootShellView.swift#L319)）；`openSleep` 直接 `discoverPath.append(.sleep)`（[RootViewModel.swift:60-64](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootViewModel.swift#L60-L64)） |
| 路由/页面 | `DiscoverRoute.sleep`（[RootViewModel.swift:6-9](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootViewModel.swift#L6-L9)）；`sleepPresented` 由路径派生（[:30-33](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootViewModel.swift#L30-L33)）；`navigationDestination` 推 `SleepScreen`（[RootShellView.swift:320-323](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootShellView.swift#L320-L323)）；助眠页隐藏 `MiniPlayerBar`（[RootShellView.swift:215-218](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootShellView.swift#L215-L218)） |
| 标识/文案 | `discover.sidebar.button`、`discover.sleep.button`、`sidebar.sleep.entry`、`screen.sleep`；`SleepCopy.sleepEntryLabel = "助眠"`（[SleepCopy.swift:10-16](ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/SleepCopy.swift#L10-L16)）**只被月亮使用**（grep 仅 `DiscoverScreen.swift:106` 与 `SleepCopyTests.swift:18,90`） |
| 其它入口 | 全仓 grep：无深链/Intent 直达助眠；`discoverPath.append(.sleep)` 仅 `RootViewModel.openSleep()` 一处；`DiscoverScreen` 仅 `RootShellView` 构造一次。没有第三个入口。 |

### 1.3 为什么会有月亮（口径变更时间线）

- 2026-12-18：`docs/dev/v3-M7-plan.md` §0.3 **D4** 写“侧栏必做 + 右上月亮入口都做”（[v3-M7-plan.md:77](docs/dev/v3-M7-plan.md#L77)）；同计划 §1.2 S3-1、§9.3 标识表都包含 `discover.sleep.button`（[:135](docs/dev/v3-M7-plan.md#L135)、[:416](docs/dev/v3-M7-plan.md#L416)）；commit `f7583f6f` 落码。
- 2026-12-20：UI 对齐盘点把月亮列为 **K07 v3 新增快捷入口**、U24 推荐 C“保留 v3 月亮快捷入口（更顺手），或选 A 去掉月亮（你定）”（[v3-UI-ALIGN-INVENTORY.md:110](docs/dev/v3-UI-ALIGN-INVENTORY.md#L110)、[:216](docs/dev/v3-UI-ALIGN-INVENTORY.md#L216)）；`v3-UI-phase2-plan.md:23,33` 也按“保留月亮”。
- 2026-12-21：老板明确口径：**只保留侧边栏入口，发现页右上角移除月亮**。按“最新老板口径压过旧计划”处理；**不要篡改历史证据**（D-S01 旧截图/manifest 是当时真实结果，应标 superseded 而不是改成“当时就没有月亮”）。
- 历史原始消息（[SESSION-LESSONS.md:778](docs/dev/SESSION-LESSONS.md#L778)）“发现页右上角没有月亮的标志，只有发现页才可以进入助眠模式”表述有歧义，不应作为当前口径依据；以 12-21 明确指令为准。

### 1.4 最小且结构性的移除方案

**目标**：结构上让“发现页顶栏月亮”写不出来、测试/闸/文档/无障碍标识全部收口，侧栏成为唯一入口；不顺手改其它 UI/功能。

#### A. 产品代码（改动面最小、结构闭合）

1. [DiscoverScreen.swift](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Discover/Home/DiscoverScreen.swift)：
   - 删除 `onOpenSleep` 属性、`init` 参数（含默认空闭包）、赋值；
   - 删除 `topBlock` 里月亮 `Button` 整块（`:98-107`），保留 `Spacer`、`discover.sidebar.button`、标题、搜索胶囊；
   - 仍引 `SleepCopy.openSidebarLabel`（保留）；不再引 `SleepCopy.sleepEntryLabel`。
2. [RootShellView.swift:319](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootShellView.swift#L319)：删除 `onOpenSleep: { model.openSleep() }` 实参；`SidebarOverlay` 的 `model.openSleepFromSidebar()`（`:96-98`）保持不变。
3. [RootViewModel.swift:60-71](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootViewModel.swift#L60-L71)：把 `openSleep()` 改为 `private`，或直接把“幂等 append `.sleep`”并入 `openSleepFromSidebar()`；**只保留 `openSleepFromSidebar()` 一个 public 入口**。`DiscoverRoute.sleep`/`sleepPresented`/路径恢复保持不变（它们不是入口）。注释同步（删除“发现页月亮入口”字样）。
4. [SleepCopy.swift:12](ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/SleepCopy.swift#L12)：删除 `sleepEntryLabel`（只被月亮用；`pageTitle`/`sidebarEntryTitle` 仍在）；`SleepCopy` 属计划登记“已冻结”，这次删除死常量需 lead 在计划/变更说明里登记。
5. **保留**：`SidebarOverlay.swift:107` 的 `moon.zzz.fill`（侧栏入口行图标，旧版同款）；`SleepView`/`SleepToolbar` 定时按钮的 `moon.zzz`（与入口无关）。若老板要求“任何月亮图标都不留”，再单独拍板（见 §6 D7）。

**为什么这是结构性的**：`DiscoverScreen` 不再拥有进入助眠的回调；`RootViewModel` 不再暴露可直接 append 的 public `openSleep()`；只有侧栏入口能触发唯一路径。再想加回月亮，必须重新加参数/标识并过闸/测试，而不是改一行 `if`。

#### B. 测试与闸（防回归）

| 文件 | 改动 |
|---|---|
| [SleepUITests.swift](ios-v3/UITests/SleepUITests.swift) | ① 入口用例重命名：`testSidebarAndMoonEntryOpenSleepWithoutPlaceholder` → 如 `testSidebarEntryOpensSleepWithoutPlaceholder`；删 `:86-95` 月亮步骤，改为**断言不存在**：`XCTAssertFalse(app.buttons["discover.sleep.button"].exists)`（并在返回发现页后再次断言）；保留侧栏品牌/唯一入口/无占位/遮罩关闭/进入/返回断言。② helper `openSleepViaMoon()`（`:715-724`）→ `openSleepViaSidebar()`：点 `discover.sidebar.button` → 等 `sidebar.sleep.entry` → 点它 → 等 `screen.sleep` + 分类胶囊；替换 16 处调用（`:102,169,241,265,284,375,436,467,511,530,563,576,593,613,623,660`）。③ 如后续加“加载中”文案/加载态，再补对应用例（见 §5.4）。 |
| [SleepCopyTests.swift:18,90](ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/SleepCopyTests.swift#L18) | 从 `allNonErrorCopy()` 列表移除 `sleepEntryLabel`；删 `XCTAssertEqual(SleepCopy.sleepEntryLabel, "助眠")`。 |
| [g26_sleep_second_source.py](tools/gates/g26_sleep_second_source.py) + [_test.py](tools/gates/g26_sleep_second_source_test.py) + [README](tools/gates/README.md) | 在 G26 增 **R10「发现页不得再有助眠入口」**（或并入 R4）：扫描 `JZFeatures/Discover/**`、`JZFeatures/Shell/RootShellView.swift`、`SleepCopy.swift`：禁 `discover.sleep.button`、`onOpenSleep`、`sleepEntryLabel`；`JZFeatures/**` 的 `sidebar.*.entry` 仍只许 `sidebar.sleep.entry`（已有 R4）；`discoverPath.append(.sleep)` 只许出现在 `RootViewModel.swift` 的入口函数（可用简单正则/计数）。同步红/绿探针与 README；把 `_test.py:951-966` 的绿样本 `GREEN_SHELL_AND_FACTORY` 里的月亮/`onOpenSleep` 去掉（它当前仍含 `discover.sleep.button`，不改会被新规则判红）。 |
| 既有 `DiscoverUITests` | 不需改断言（grep 无 `discover.sleep`/月亮）；回归跑一遍（顶栏/搜索/模块顺序）。 |

#### C. 真机场景/证据/脚本（必须同步，否则 D-S 轮直接点空）

- **14 个 M7 场景 JSON** 的首段或中途用 `(0.9, 0.1)` 当发现页右上入口（note 写“月亮入口 discover.sleep.button”），全部要改成“☰ `(0.10,0.10)` → `sidebar.sleep.entry` / `tap_text "助眠模式"`”：
  `M7_SLEEP_CLEANUP.json`、`M7_SLEEP_DS01.json`（另有显式 `:112-148` moon 段与 `d_s01-moon-sleep`/`d_s01-back2-discover`）、`M7_SLEEP_DS02.json`、`M7_SLEEP_DS03.json`、`M7_SLEEP_DS03_RELAUNCH.json`、`M7_SLEEP_DS04.json`、`M7_SLEEP_DS04_LOCK_SETUP.json`、`M7_SLEEP_DS05.json`、`M7_SLEEP_DS05_CLEAN.json`、`M7_SLEEP_DS06.json`（2 处）、`M7_SLEEP_DS06_LOCK_SETUP.json`、`M7_SLEEP_DS07.json`（2 处）、`M7_SLEEP_DS08_SETUP.json`、`M7_SLEEP_DS10.json`（均在 `tools/dev/scenarios/mtc/`；`DS06` 的 `:86-90`、`:226-228`；`DS07` 的 `:271-275` 已核对）。
- [evidence_v3.py:3684-3689](tools/dev/evidence_v3.py#L3684-L3689)：D-S01 `d_s01_req` 去掉 `d_s01-moon-sleep`、`d_s01-back2-discover`（或按新场景重算），同步 `m7_s3_evidence_selftest.py:1003-1007` 的 `bad-d_s01-moon`（改为新失败探针，如侧栏入口缺失/占位）、`judge-v3.md:286` 的 S3-1 口径。
- [v3-M7-S3-device-checklist.md](docs/dev/v3-M7-S3-device-checklist.md)：`:179`（坐标说明含月亮 `(0.90,0.10)`）、`:188`（D-S01 判据“月亮入口也进”）、`:216-218`（D-S01 场景）、`:278-299`（D-S06/DS07/DS11 流程中“发现→月亮”）、`:443`（标识表 `discover.sleep.button`）、`:463`（发现页 ☰/月亮坐标）、`:549`（D-S01 汇总）、`:661`（“月亮入口”）、`:703`（“从发现页月亮再进”）等；**历史结果 §8 保留旧值并加“旧口径（含月亮）— 12-21 起作废”注记**；新跑 D-S01/相关轮次按新流程回填。
- 证据：`evidence/v3-M7/device/sleep/d_s01/` 的旧截图/manifest 保留归档并标 superseded；**不伪造/不删旧证据**。

#### D. 文档同步（当前有效文档必须改；历史研究/证据快照只标注不改写）

| 文档 | 需改点 |
|---|---|
| [需求文档](docs/requirements/2026-12-12-iOS重写-需求文档.md) | FR-SLEEP-001（`:614`）补“**唯一入口=发现页侧栏；发现页不设月亮/顶栏快捷入口**”；IA（`:298`）本来就只有侧栏，可加一句“发现顶栏无月亮”，并记 12-21 口径变更。 |
| [架构设计](docs/design/2026-12-13-架构设计/iOS重写-架构设计.md#L588) | `:588` 去掉“+ 右上月亮入口”，改“发现页 ☰ 抽屉为唯一助眠入口”。 |
| [v3-M7-plan.md](docs/dev/v3-M7-plan.md) | S3 摘要（`:25`）删“月亮入口”；D4（`:77`）改为“入口唯一：仅侧栏，移除发现页月亮”；S3-1（`:135`）去掉月亮步骤；§9.3（`:416`）删 `discover.sleep.button`；§9.5（`:451`）删“☰/月亮多一行”；加一行“2026-12-21 口径变更（D4 修订）”，注明旧证据/旧场景已作废。 |
| [v3-M7-S3-device-checklist.md](docs/dev/v3-M7-S3-device-checklist.md) | 见 §C；尤其标识表、D-S01、坐标、历史结果注记。 |
| [FR-TRACE.md](docs/requirements/FR-TRACE.md) | `:468`“侧栏/月亮”、`:471`“侧栏+月亮”、`:645` U24“保留月亮入口”改为“仅侧栏 / 月亮已撤销（12-21）”；登记 U24-C 作废。 |
| [v3-UI-ALIGN-INVENTORY.md](docs/dev/v3-UI-ALIGN-INVENTORY.md) | `:110` U24：选 **A（去掉月亮）**；`:216` K07 标“已撤销（12-21 老板口径）”；`:35` 示例同步。 |
| [v3-UI-phase2-plan.md](docs/dev/v3-UI-phase2-plan.md) | `:23`“U24（保留月亮）”、`:33`“月亮入口”改为按新口径；可加变更注记。 |
| [v3-M8-plan.md](docs/dev/v3-M8-plan.md#L219) | `:219` “助眠入口只发现顶月亮” → “助眠入口走 D-19 侧栏/图标栏，不设发现顶月亮（12-21 口径）”；`work/m8-ipad-recon.md:21/238/248/552` 的待拍板④/月亮方案标 superseded（由 lead 决定是否改 recon 文件）。 |
| 原型/研究快照 | `docs/design/2026-12-12-原型/README.md:13`、`index.html:1635`、`docs/dev/ui-align-research/20-v3-ui.md:31,65,967,1043`、`30-spec-conflicts.md:253,556,836`、`40-visual-evidence.md:16,345,356,370,381,601` 是原型/历史盘点：**不改写历史**，在 UI 对齐清单/README 加“K07 已撤销”注记即可。 |
| 历史会话 | `docs/dev/SESSION-LESSONS.md:778` 为原始反馈，保留；不当作当前口径。 |

#### E. iPad 冲突（需老板确认）

D-19 的 iPad 方案是“侧栏 + 两栏”，但 `work/m8-ipad-recon.md` 建议“iPad 侧栏不加入口，仅发现顶部月亮”，`v3-M8-plan.md:219` 也写“助眠入口只发现顶月亮”。这与 12-21“只保留侧栏”冲突。**建议**：iPad 也以侧栏/图标栏（PadShell 的侧栏）为唯一入口，复用 `RootViewModel.openSleepFromSidebar` 语义；更新 M8 计划/recon；避免 M8-2 再造一个月亮。待老板确认（§6 D7）。

---

## 2. 首次点击加载路径：旧版 vs 新版

### 2.1 旧版路径（`ios/JZMusicHelper`，observed）

```
点卡片（SleepView.swift:305-315）
  → SleepAudioEngine.toggle (:106-109) → switchOn (:111-141)
     → onWillStart?() 暂停音乐 (:113；RootTabView.swift:96-99)
     → activeIDs.append、master=1、startTicker、applyVolumes (:114-117)
     → preparing.insert(:139) → Task { await prepareAndStart(sound) } (:138-140)   ← 每层独立 Task
  → prepareAndStart (:144-167)
     → SleepLibrary.playableFile (:90-107)
         localFile（downloads > cache）(:74-86)
         同一 sound inFlight 合并 (:92,101-102)
         fetch (:171-185)：URLRequest.timeoutInterval=30；UA；URLSession.shared.download(for:)
                           （整文件到临时文件；要求 200 且 Content-Type audio/*）
         moveItem(tmp → Caches/SleepSounds/<id>.<ext>) (:94-99)；trimCache 200MB (:208-227)
     → makeLayer (:379-391)：AVAudioFile(forReading:) ×2（本地文件）
     → connect (:393-397)
     → ensureEngine (:412-424)：activateSession → engine.prepare() → engine.start()
     → 若仍 activeIDs.contains → schedule×2 (:155-156,432-446) → node.play() (:157)
       → isPlaying=true、applyVolumes、publishNowPlaying (:158-161)
     → 失败：lastError 4s 自动消失 + 移除层 (:162-166；:50-58)
  → 包络：ticker 30Hz，envelope 0→1 step 1/15 ≈ 0.5s 淡入 (:450-483)
```

- `apply(preset)`（`:229-251`）：**循环每项 `switchOn`**；每次 `switchOn` 都立即返回、各起 `Task` → **冷层并发**；已缓存层通常先就绪先响。
- 预取：`SleepView`/`SleepAudioEngine` 无任何预取/预热；只按点击/下载取流。
- UI：卡片 `isPreparing` 时 spinner（`SleepView.swift:470-476`）；底栏 `barTitle` 在 preparing（`isPlaying=false`）显示「已暂停（N）」而非播放中（`SleepView.swift:385-390`）。
- 超时/重试：单次 30s；无重试；无 Range/断点续传；同 sound 并发取流合并。

### 2.2 新版路径（`ios-v3`，observed）

```
点卡片（SleepTile.swift:57-84；Task { await model.toggleLayer(id) }）
  → SleepModel.toggleLayer (SleepModel.swift:52) → SleepEngine.toggleLayer (SleepEngine+Mix.swift:11-23)
  → turnOn (SleepEngine+Mix.swift:62-113)
     → await arbiter.acquire(.sleep) (:73)
         → AudioSessionArbiter.acquire (AudioSessionArbiter.swift:50-75)
            · 切 owner；清旧锁屏；旧 owner yielder（music → PlaybackEngine .command(.pause)）
            · session.activateForPlayback()（AudioSessionLive.swift:31-43）
     → activeIDs.append / preparingIDs.insert / token++ / phase=derivePhase() (:95-99)
     → publishSnapshot()  ← 先发「准备中」帧 (:102)
     → await prepareLayer(sound, token:) (:103)   ← 当前调用会 await 到整层就绪
  → prepareLayer (SleepEngine+Prepare.swift:21-75)
     ① url = try await assets.playableFile(for: sound) (:25-33)
        SleepAssetStore.playableFile (SleepAssetStore.swift:102-154)
          - downloads 命中 → 返回 (:105-109)
          - 同 id 下载中 → 先等下载完成 (:111-119)      ← 旧版不等
          - cache 命中 → touch 后返回 (:121-128)
          - 离线且无本地 → .offline (:130-134)
          - 同 id in-flight 合并 (:136-153)
          - fetchIntoCache (:157-197)：source.url → transport.send(Deadline.after(30s))
            → SleepAssetRules.validate(status/headers/body) → files.writeAtomically
            → waitForInFlightDownload → trimCache(200MB) → publishStatus(:332-358)
     ② try await mixer.load(sound, from: url) (:36-43)
        SleepMixerLive.loadOnMain：url.isFileURL；AVAudioFile×2；ensureEngine（仅建 engine）；
        attach/connect（不启动 engine、不碰 session）(SleepMixerLive.swift:105-128)
     ③ let volume = effectiveVolume(for: id)（此时 envelope=0 → 0）
        try await mixer.play(id, volume:) (:52-63)
        SleepMixerLive.playOnMain：ensureEngineRunning（prepare+start）；schedule×2；node.play()
        (SleepMixerLive.swift:130-157, 222-232, 255-284)
     → liveIDs.insert、envelopes[id]=0 (:48-50)
     → 成功后 preparingIDs.remove、soundingIDs.insert、phase=derivePhase、publishSnapshot (:69-74)
  → turnOn 收尾：stopDormantLayers、derivePhase、updateTicker、applyVolumes、commit (:104-112)
  → ticker 30Hz：envelope 0→1，step 1/15 ≈ 0.5s 淡入 (SleepEngine+Mix.swift:171-229)
```

- **组合** `applyPreset`（`SleepEngine+Presets.swift:27-126`）：先收集 `toPrepare`（`:55-76`），`publishSnapshot`（`:107`），然后 **`:109-112` 逐条 `await prepareLayer`**，全部结束再收尾（`:121-125`）。**串行**。
- **恢复** `resumePlayback`（`SleepEngine+Playback.swift:41-104`）：`toPrepare` 后 `:97-99` 同样逐条 `await prepareLayer`。**串行**。
- 预取：`SleepScreen.task → model.start()`（`SleepScreen.swift:63`；`SleepModel.swift:31-43`；`SleepEngine.swift:117-147`）只读预置/资产目录/订阅流；**不联网**；无任何预热。`SleepAssetStore` 只有按需 `playableFile` 与手动 `download*`；没有按分类/全量预取。
- 超时：`TimeBudget.sleepAsset = 30s`（`Time.swift:51`）；`URLSessionHTTPClient.send` 设 `urlRequest.timeoutInterval = remaining`（`URLSessionHTTPClient.swift:26-49,34`）；无重试、无 Range/续传；`URLSession` 超时为 idle timeout（推断：若慢速滴流可能超过 30s 总时长，未实测）。
- UI：卡片 spinner 同上（`SleepTile.swift:55-75`，由 `SleepModel.isPreparing` 驱动 `:89-91`）；底栏 `mixBarTitle` 把 `.playing/.preparing` 都映射成「正在播放（N）」（`SleepModel.swift:107-120`；`SleepMixBar.swift:19-23`）；无进度、无 a11y 加载态。
- 失败：`failPrepare`（`SleepEngine+Prepare.swift:101-143`）移除层、常驻 `notice`、必要时 `finishIdle` 释放 owner；不自动恢复音乐（旧行为）。

**命名核对**：新版 `SleepAssetStore` **没有** `localFile` / `stream` 方法（旧版 `SleepLibrary` 才有 `localFile` 与 `fetch`）；新版对应物是 `playableFile`（downloads > cache > 在线）、`fetchIntoCache`（整包取流 + 校验 + 原子写 + LRU）、`ensureReady`（按需建目录）、`downloadedURL`/`files.exists`/`files.url`（本地命中）。`SleepSourceAdapter` 只产 URL（`SleepSourceAdapter.swift:18-26`）；`SleepMixerLive` 只吃本地 `file://`（`:105-110`）；`AppContainer` 给 `SleepAssetStore` 的 `transport` 是共享 `URLSessionHTTPClient()`（`AppContainer.swift:92`；`AppContainer+Sleep.swift:55-59`）。本报告以下均按实际 API 名称描述。

### 2.3 对照表（逐项回答审计问题）

| 问题 | 旧版 | 新版 | 判断 |
|---|---|---|---|
| 首次点击是否要下载整个文件才播？ | **是**：`URLSession.shared.download` 整文件→move→`AVAudioFile`×2 (`SleepLibrary.swift:90-107,171-185`；`SleepAudioEngine.swift:147-161`) | **是**：`URLSessionHTTPClient.send` 用 `session.data(for:)` 整包进内存→validate→原子写→`AVAudioFile`×2 (`SleepAssetStore.swift:157-197`；`URLSessionHTTPClient.swift:37`；`SleepMixerLive.swift:105-128`) | **两版都整文件下完才出声**；不是 v3 新引入 |
| 走哪个远端源？ | 唯一 `https://moodist.mvze.net`；84 条 `/sounds/<category>/<id>.<ext>` (`SleepCatalog.swift:25-35,37-214`) | 同一 `baseURL`、同一相对 path；`SleepSourceAdapter.swift:11,18-26`；84 条 `SleepCatalog*.swift` | **同源同路径**；不是换源导致变慢 |
| 是否按分类/全量预取？ | 否；无预热 | 否；进页只读本地（`SleepEngine.swift:117-147`）；`SleepAssetStore` 无预取 API | 首次点击必冷（除非历史缓存/已下载） |
| 是否等待多个层？ | 组合：各层并发，不互相等（`SleepAudioEngine.swift:138-140,229-251`） | 组合/恢复：**逐条 await**，后面的层等前面（`SleepEngine+Presets.swift:109-112`；`+Playback.swift:97-99`）；单卡连续点不同层：分属不同 `toggleLayer` 调用，actor 在 await 处重入 → 可并发（`inferred`） | **组合是 v3 倒退**；单卡并发未见阻塞 |
| 是否多次重试？ | 无；失败一次即报错；用户再点重试 | 无；`downloadCategory` 顺序（手动下载）；取流失败即 `failPrepare`；用户再点 | 两版都无自动重试 |
| 是否有并发/超时串行？ | 单层 30s；组合并发 → 最坏 30s；同 sound 合并 | 单层 30s；组合串行 → 单层失败可串成 3×30s=90s 最坏；同 sound 取流合并；同 id 在途下载会先等待（`:111-119`） | **组合超时串行叠加**，违背 FR-SRC-002“禁止串行叠加超时”精神（该条现用于点歌，但原则同源） |
| 缓存策略 | downloads > cache > 在线；cache 200MB LRU；命中 touch；本地文件完整；`URLSession.shared` 默认 HTTP 缓存（可能二次兜底） | downloads > cache > 在线；cache 200MB LRU；命中 touch；完整本地文件；`URLSession` ephemeral + 无 URLCache + reloadIgnoringLocalCacheData（`URLSessionHTTPClient.swift:20-23,35`） | 本地缓存语义一致；新版**故意去掉** HTTP 缓存（单一真值源，避免旧响应回放）；首次未见音无差别 |
| 与 `AudioSessionArbiter`/暂停/切换 | `onWillStart` 同步暂停音乐；`ensureEngine` 下载后才 `activateSession` (`SleepAudioEngine.swift:113,412-417`) | `turnOn` 先 `await arbiter.acquire(.sleep)`（可能暂停音乐+清锁屏+激活会话），再取流 (`SleepEngine+Mix.swift:73`)；music yielder → `PlaybackEngine .command(.pause)` → `AudioPortLive.pause`（`player?.pause()` 立即，`PlaybackEngine.swift:165-166`；`AudioPortLive.swift:102-105`） | 代码未见数秒阻塞；acquire 在取流前是**串行固定开销**（音乐暂停/会话激活），实际耗时未打点；`inferred` 次要 |
| UI 有无加载态？ | 有卡片 spinner（`SleepView.swift:470-476`）；底栏 preparing 显示「已暂停（N）」 | 有卡片 spinner（`SleepTile.swift:55-75`）；底栏 preparing **显示「正在播放（N）」**（`SleepModel.swift:107-112`）；无进度/无 a11y 加载态；组合串行时全部卡片同时 spinner 但只下一条 | **有加载态但文案误导**；不是“完全无加载态” |
| 失败表现 | 顶部错误胶囊 4s 自动消失；层移除；不自动恢复音乐 | 顶部 `notice` 常驻至关闭/成功；层移除；不自动恢复音乐；owner 释放（全空时）；同 id 下载等待后回退 | 新版失败提示更明确；但 30s 超时期间反馈慢 |

### 2.4 根因排序

**R1（确定，v3 倒退，组合/恢复场景主因）：冷层串行准备**

- 位置：`SleepEngine+Presets.swift:109-112`、`SleepEngine+Playback.swift:97-99`；旧版对照 `SleepAudioEngine.swift:138-140,229-251`。
- 机制：`toPrepare` 的所有层在 `applyPreset` 开始时就标成 `preparing`（`:60-76`），但只有 `for` 循环当前项真正取流；后面的冷层/已缓存层都要等前面层全部就绪。旧版所有层各自 `Task` 并发，已缓存层可立即出声。
- 影响：组合首声从“最快层”退化为“组合顺序第一条冷层”；全层就绪从“最慢层”退化为“各层之和”（带宽受限时总字节相同，但首声/中间层体感显著变差）；失败最坏 3×30s 串行。
- 典型场景（`inferred`）：点「雨夜」= heavy-rain、thunder、rain-on-window；若 rain-on-window 已缓存、前两层的冷，旧版雨打窗先响，新版要等前两层下完；若三层全冷，旧版三层并发取流，新版逐条等。
- 验证缺口：M7-S3 留存的真机证据没有冷取流记录（D-S03 开跑前缓存已有 15MB）；单测 fake 资产立即返回；UI demo 立即完成；因此串行问题没有暴露。

**R2（继承旧版，单层冷缓存主因）：首声 = 整文件下载 + 装载 + 启动 + 淡入；无预取/流式/内置**

- 位置见 §2.1/§2.2；新 `SleepAssetStore.fetchIntoCache:157-197`、`SleepMixerLive.loadOnMain:105-128`、`playOnMain:130-157`、`SleepEngine+Prepare.swift:21-75`；旧 `SleepLibrary.playableFile:90-107`、`SleepAudioEngine.prepareAndStart:144-167`。
- 首声前固定串行段：整文件网络（0.5–0.9MB 样本；本机单次 0.54MB=3.47s，TTFB 1.83s）→ 校验 → 原子写 → `AVAudioFile`×2 → 引擎准备/启动 → 0.5s 包络淡入。缓存未命中时网络占主导。
- 结论：**单层点击 v3 不比旧版多一次下载**；旧版在同样冷缓存下也会慢（旧版源码同构；M7 留存证据是 v3 的全程 cache/download，**没有旧版冷基线**；`inferred`：老板旧版体感快更可能来自旧缓存/旧组合并发）。

**R3（确定，体验/可信度）：加载态文案与信息不真实**

- 卡片 spinner 存在，但：① `mixBarTitle` 在 `.preparing` 显示「正在播放（N）」；② 组合串行时 3 张卡同时转圈，实际只有第 1 张在下；③ 无进度/大小/百分比；④ 卡片 a11y label/value 不含“加载中”（`SleepTile.swift:81-83`），VoiceOver 用户无法知道在加载；⑤ 准备中无法真正取消网络请求（`turnOff` 只作废 token；`prepareLayer` 仍在等 `playableFile`，下载会继续并写缓存）。
- 旧版底栏 preparing 显示「已暂停（N）」也不准确，但至少没有说“正在播放”。

**R4（次要，推断，未 A/B 实测）：整包进内存 + 原子写 vs 旧版临时文件流**

- 新 `URLSessionHTTPClient.swift:37` `session.data(for:)`；`SleepAssetStore.swift:161-172`；`SleepAssetFileLive.swift:75-89`（`Data.write(.atomic)`）。
- 旧 `SleepLibrary.swift:176` `download(for:)` 直接落临时文件 → `moveItem`（`:94-99`）。
- 对 0.5–0.9MB 文件，内存/额外拷贝预计为几十 ms 量级；不是“很久”的主因。但若 CDN 慢/文件大，整包内存会加重内存压力且无法流式；建议作为 P2 优化（见 §4.4）。

**R5（边界）：同 id 下载等待 + 超时串行**

- `SleepAssetStore.playableFile:111-119`：若用户先点「下载雨全部」/单条下载，再点正在下载的同一音效，会先等该下载完成（最长 30s）再决定返回 downloads/cache/remote；旧版 `SleepLibrary` 的 `download` 与 `inFlight` 不共享，不会等下载。`inferred`：如果老板在下载过程中点播，会额外等；未在录屏/日志确认。
- 单层 30s timeout；组合串行最多 3×30s；无自动重试；失败后从 0 重下（无 Range）。
- `TimeBudget.sleepAsset=30s` 与旧一致；对 0.5–0.9MB 文件，30s 失败提示偏长；是否缩短待拍板（§6 D5）。

**R6（验证缺口，导致问题漏到老板手里）：M7 真机证据无冷缓存首播**

- `evidence/` 全量 grep `sleep.asset:playable:remote` = 0；所有记录为 `playable:cache`/`playable:download`：
  - `d_s03/diag-copy.txt:1`：开跑前 `cacheBytes=15039767`；`:4-9` 三层组合全部 `playable:cache` 且同一秒 `prepare:ok`。
  - `d_s10/diag-copy.txt:3-6`：`heavy-rain` `playable:cache`；`:11-14` `brown-noise` `playable:cache`。
  - `d_s05/diag-copy.txt:13-16`：`white-noise` `playable:download`（已下载）。
  - `d_s08/diag/diag-copy.txt:7-8`：`rain-on-window` `playable:download`；`:12-13` 离线提示。
  - `pre/snapshot.json`：旧缓存 3 个（4,266,300 B，brown/pink/white-noise.mp3）。
- `docs/dev/v3-M7-S3-device-checklist.md` 的 D-S 轮无“首声计时”判据；`device_sleep_evidence.py` 能解析 `playable:remote`，但从未出现过。
- `SleepEngineTests` 用 `FakeSleepAssets` 立即返回（`SleepFakes.swift:562-577`），`DemoSleepAssetStore.playableFile` 也立即返回（`DemoSleep.swift:132-150`）；`SleepUITests` 只断言最终状态；没有冷缓存/延迟/并发 gate。
- 结论：**没有测试/证据能阻止“首声慢/串行”漏出**；这次必须补“指标 + 冷缓存测试 + 真机计时”。

---

## 3. 入口移除的影响面与回归清单

**允许改（本项）**：`DiscoverScreen.swift`、`RootShellView.swift`（仅删 `onOpenSleep` 实参）、`RootViewModel.swift`（入口收口）、`SleepCopy.swift`（删 `sleepEntryLabel`）、`SleepUITests.swift`、`SleepCopyTests.swift`、G26 闸/考试/README、M7 场景/证据/清单/文档。
**不动**：`SleepAssetStore`/`SleepEngine`/`SleepCatalog`/混音/定时/下载/互斥/播放链；侧栏视觉与入口行图标；助眠页布局；既有 `sidebar.*` 标识。
**相邻回归**：`DiscoverUITests`（顶栏/搜索/模块顺序/首屏）、`SleepUITests` 全 12 条（把 helper 换成侧栏后逐条过）、`SearchFocusUITests`/`JZMusicHelperUITests`（发现顶栏高度/焦点不受影响）、G26 R4/R8、`g26` 考试与变异演练、`test_baseline`（若新增用例）、真机 D-S01（新入口流程）与 D-S02/D-S03/D-S05/D-S06/D-S07/D-S08/D-S10/D-S11 中所有“发现页→助眠”路径（若重跑）。
**风险**：状态栏/顶栏右侧空了，视觉可能觉得空——符合旧版；iPad/M8-2 需按侧栏方案；旧证据与新场景不一致需清晰标注，避免裁判误判。

---

## 4. 结构性优化方案与代价（不写临时补丁）

> 约束：一套引擎（复用 `SleepEngine`/`SleepAssetStore`/`SleepMixerLive`/`SleepSourceAdapter`）；不新造第二套资产/缓存/源/播放路径；不新增临时 sleep/定时器；数字阈值进 `Policies`/`TimeBudget`（G01）；Domain/Features 不碰 AV/File/URLSession（G26 R3/R6）；文案只走 `SleepCopy`/`FailureCopy`（G26 R8）；不改音乐缓存/下载（`MediaCache`/`DownloadEngine`/`Downloads.json`）。

### 4.1 P0（建议立即落码）：组合/恢复并行准备 + 加载态如实

**A. 冷层并行准备（结构性修 R1）**

- 抽一个私有 helper（如 `SleepEngine+Prepare.swift` 内 `prepareColdLayers(_ entries:)`），用 `withTaskGroup` 同时启动 `await prepareLayer(sound, token:)`，**`applyPreset` 与 `resumePlayback` 都只走这一个 helper**（不在两处各写一遍循环）。
- 保持不变量：
  - 每个 `prepareLayer` 仍遵守 `prepareStillWanted(id, token)`；任务组结束前不提前 `finishIdle`；
  - 单层失败只移除该层并给 notice，其他层继续（现有 `failPrepare` 的 `activeIDs.isEmpty && liveIDs.isEmpty` 判断在并发下仍成立：全部层在启动前已加入 `activeIDs`，只有最后一层失败才为空）；
  - 全部失败时 `owner` 只释放一次；有成功层时保持 `owner`；
  - 已被用户关层/换组合/让位取消的层，迟到结果丢弃；`prepareTokens` 不变；
  - 首层就绪即响（不等其余层）；全层就绪 ≈ 最慢层，而非各层之和；
  - 任务组/子任务随引擎 actor 结构化；不引入 `Task.sleep`/手动计时器；可取消 token 语义不变。
- **红先测试**（`SleepEngineTests`）：
  - `testApplyPresetPreparesColdLayersConcurrently`：`gateNextPlayable` 同时卡住 `waves/wind/seagulls`；启动 `applyPreset("seaside")`；断言**三个 gate 都 reached** 再逐个打开（当前串行实现只会 reached 第一个 → 红）。
  - `testApplyPresetFirstReadyLayerPlaysWhileOthersPreparing`：先开 `seagulls` gate，断言其 `sounds`/`phase` 就绪且 `waves/wind` 仍 preparing（证明首层不被慢层堵）。
  - `testApplyPresetOneColdLayerFailureKeepsOthersAndOwner` / `testApplyPresetAllColdLayersFailReleasesOwnerOnce` / `testApplyPresetReplacingInFlightPreparationCancelsOldLayers`。
  - `testResumePlaybackPreparesColdLayersConcurrently`（对 `yieldToMusic` 后点播放的恢复路径）。
- 既有测试：`testApplyPreset...` 仍绿（只断言最终集合/音量/次数，不断言 `prepare:ok` 顺序；如断言顺序，改为集合/计数，不放松行为）。
- 真机证据：`prepare:ok` 顺序可能变化；`device_sleep_evidence.py` 只计数/集合，不受影响（需回归）。

**B. 加载态如实（修 R3，需拍板 D6 文案）**

- 方案 1（推荐）：`SleepModel.mixBarTitle` 把 `.preparing` 与 `.playing` 拆开：无任何层出声（`soundingIDs` 空）时显示「正在加载（N）」/「正在准备（N）」；有层出声才「正在播放（N）」；新文案进 `SleepCopy`，更新 `SleepCopyTests`/`SleepUITests`/证据预期/设备场景。缺点：改动冻结文案 + 多处断言。
- 方案 2（最小）：保留「正在播放（N）」但加一个加载副标题/spinner；不改文案但仍有“正在播放”误导；不解决信息不真实。
- 卡片/混音条加载态建议：`isPreparing` 时卡片 spinner 已有；可给 toggle button 的 a11y value 追加“加载中”或加 `sleep.tile.<id>.preparing` 标识（仅测试/可访问性用）；UI 用例可用 `JZ_SLEEP_FETCH_DELAY_MS`（仅 DEBUG+demo 夹具）让 preparing 可观察，断言 spinner/文案，再断言完成后「正在播放」。
- 取消语义：若老板在意“点错了不能取消下载”，再另立（当前 token 只防迟到结果，不取消网络；取消网络需要把 `SleepAssetStore` 的 fetch 做成可取消；改动面大，先不做）。

### 4.2 P1（建议老板拍板后做）：页面级预热/预取（复用同一资产存储）

**触发与范围（数据驱动，不写死音效清单）**

- `SleepModel.start()` 在拿到首帧快照后，**不阻塞首帧**地发起当前 `selectedCategory` 的预热；`SleepCategoryStrip` 的切换改为 `model.selectCategory(_:)` → 设置展示态并通知 `SleepServing.prefetch(category:)`；离开助眠页时取消未开始的预热（`onDisappear`/`SleepModel.stopWarmup()`）。
- 可选范围（老板选）：
  - **B（推荐最小）**：当前分类（默认自然 12 条；按样本 0.54–0.91MB/条约 6.5–11MB，`inferred`）；切分类再预热该分类。
  - **C（推荐体验）**：B + 内置 6 套组合的全部层（去重后 14 条，新增约 9 条≈5–8MB；与当前分类合计约 21 条≈11–19MB，`inferred`）。这样“点组合”也大概率命中缓存。
  - **D**：整库 84 条（按 3 个样本推算约 45–76MB，`inferred`；首进后台预热耗时可能数分钟，仅 Wi-Fi 可考虑）；不推荐默认。
- **绝不**在 App 启动时预热（FR-APP-009/旧版不预热）；只在进入助眠页后。

**实现契构（保持一套引擎）**

- 在 `SleepAssetStoring` 增加 `prefetch(_ sounds: [SleepSound], limit: Int)`（或 `prefetch(category:)`）：只写 cache（`downloads` 不动、不亮下载徽标、不写 `Downloads.json`），复用 `SleepSourceAdapter`/`HTTPTransport`/`SleepAssetRules.validate`/`trimCache`/`SleepAssetFilePort`；**与 `playableFile` 共用同一取流实现**（内部抽 `fetchIntoCache(purpose:)`，诊断分成 `sleep.asset:prefetch:*` / `sleep.warmup:*`，避免污染 `playable` 计数与证据）。
- 并发上限：`SleepPolicies.prefetchConcurrency = 2`（或 3，G01 允许位置）；遵守 NFR-PERF-007“禁止无上限并发”；同 id 去重/在途共享；命中 downloads/cache 直接跳过；离线跳过；失败静默（不弹 notice、不占 owner/会话/锁屏）；不改变 `phase`/`preparing`/混音条。
- 用户点播优先：预取任务与点播若同 id，共享同一 in-flight 取流（现有 waiters 机制复用）；不同 id 点播立即发请求，不被预取队列阻塞（预取不排队点播）；若预取已排队该 id，点播可提升优先级或直接发起、两条合并（需在 store 里单飞去重），避免重复请求（NFR-PERF-007）。
- 网络策略（需拍板）：可复用现有 `DownloadNetworkPort.isCellular()`（`DownloadPorts.swift:77-78`、`DownloadNetworkLive.swift:33-35`）做“蜂窝不预取”；需要 AppContainer 共享一个实例或新增注入（改动共享端口/测试 fake，影响面中等）。若不做 Wi-Fi 判定，则所有在线网络都会预取（流量风险）。
- 流量/存储：缓存上限 200MB（`SleepPolicies.cacheMaxBytes`）；预取受 LRU；若缓存接近上限，预热可能淘汰旧缓存（正常 LRU，但体感上“听过的又变冷”），需在判据/说明里明示。
- **证据/测试影响（必须提前接受）**：预热会改变缓存占用/文件集合，现有 D-S 断言会变：
  - `SleepUITests` 多处 `缓存 1.0 MB`/`缓存 0.0 MB`（`:377-421` 等）；demo 若默认预热会打破；建议 `DemoSleepAssetStore.prefetch` 默认 no-op，仅新 env（如 `JZ_SLEEP_PREFETCH=1`）开启，供新用例；旧用例保持原语义。
  - 真机 `D-S05` 清缓存后「缓存 0」、`D-S08` 离线/仅下载、`D-S10` cache 名单、`D-S01` 初始缓存等都会受预热影响；**若采用预取，需要重跑/重定基线**（D-S01/D-S02/D-S03/D-S05/D-S08/D-S10 至少），并把 `evidence_v3.py`/`device_sleep_evidence.py`/`judge-v3.md` 的 cache 相关判据改成“考虑预热”的口径（或让预热范围/开关在证据轮可确定控制——不能用产品特判，只能用明确的场景/网络条件）。
  - 这是预取的主要“隐藏代价”：不是加几行代码，而是**证据与 UI 断言的再基线**。

### 4.3 其他可选优化（按测量结果决定）

- **换 CDN/自建镜像（源侧，U13）**：唯一改 `SleepSourceAdapter.baseURL`（`:11`）；相对 path/文件名不变 → 本地 cache/downloads 文件名不变，旧缓存仍可命中；可显著降 TTFB/跨洋。当前样本显示 Cloudflare `SEA` 边缘、TTFB 1.83s、`cf-cache-status: DYNAMIC`、`Cache-Control: max-age=0, must-revalidate`（`observed`），跨洋/回源可能是耗时主因；需核 U13 许可与自建成本。**这是不预取/不内置前提下最有杠杆的结构性选项之一**，建议先真机测网络再定。
- **超时/失败反馈**：保留 30s 还是缩短到 10–15s（`TimeBudget.sleepAsset` 单处改）；是否增加“快速失败/一次重试”；不要做“每层独立 30s 串行”（并行后自然消失）；若要重试，必须在一处（`SleepAssetStore`）做且有界、有总预算，避免第二套超时口径。
- **同 id 下载等待**：可考虑 `playableFile` 不等整段下载，而是让 in-flight 下载的**已写入 cache** 可被优先读取（下载先写临时/缓存、完成再标 downloads）；或保持等待但在 UI 说明；改动涉及下载原子性，需单独设计，不混入本轮。

### 4.4 P2（可选）：流式落盘（不改变“整文件才能播”）

- 若测量显示整包内存/原子写本身造成显著固定开销：给 `HTTPTransport` 增加流式下载到临时文件的能力（或 `SleepAssetStore` 专用传输方法），仍经 `SleepAssetStore` 校验/落盘/cache；注意这是共享 `HTTPTransport` 协议扩展，影响 fakes/调用方，属跨模块改动，先报影响面再动。
- **不建议**做“边下边播”：`SleepMixerLive` 以本地完整 `AVAudioFile`×2 交替 `scheduleFile`（D12；`SleepMixerLive.swift:105-128,255-284`）为循环基础；边下边播需要改成增量解码/`scheduleBuffer` 或换播放器，牵动循环接缝、后台/锁屏、淡入、多层混音与“一套引擎”，风险远大于收益。若老板要求“冷缓存首次也 ≤1s”，优先选预取/内置/镜像，而不是本轮改流式。

### 4.5 方案代价对比

| 方案 | 首次点击体感 | 流量/存储 | 改动面/风险 | 证据/测试影响 | 建议 |
|---|---|---|---|---|---|
| **A. 只修组合并行 + 加载态 + 计时** | 组合首声：从“首条冷层”提升到“最快层/已缓存层”；单层冷不变（数秒） | 0 额外流量/存储 | 小–中：`SleepEngine+Presets/Playback`、`SleepModel/Tile/Copy`、计时、测试 | 无缓存基线变化；组合 `prepare:ok` 顺序可变 | **P0，必做** |
| **B. A + 进页/切分类预热当前分类** | 已预热卡≈缓存命中（≤1s）；未完成/未覆盖仍冷；组合视预热进度 | 首进≈6.5–11MB（inferred）；缓存 200MB 内 | 中：`SleepAssetStoring`/`SleepServing`/`SleepModel`/`SleepScreen`/`AppContainer+Sleep`；并发 2；Wi-Fi/蜂窝策略 | **较大**：UI cache 断言、D-S05/D-S08/D-S10 等 cache 基线需重定 | 若老板接受流量，**推荐**；否则 A + 镜像 |
| **C. B + 预热 6 套内置组合层** | 进页后常见组合也近乎即时 | 首进≈11–19MB（inferred） | 中（同 B）；预热集合由 Catalog 派生 | 同 B，更大 | 老板要“组合也快”时推荐 |
| **D. 全 84 条后台预热** | 预热完成后全目录即时；未完成仍冷 | 首进≈45–76MB（inferred）；后台负载/耗电 | 中（策略/限速） | 同 B + 首进网络/电量证据 | 不推荐默认；仅 Wi-Fi 可选 |
| **E. 内置音频包** | 离线/冷首次即取即播 | 全量≈45–76MB 包体；或仅常用子集≈10MB | 大：推翻 D-20（自带音频包被否）、G26 R7（禁打包音频）、许可/包体 | 全部缓存/离线证据与规则重写 | **不建议**（除老板明确要离线兜底） |
| **F. 流式/边下边播** | 冷缓存首声可 <1s | 仍会缓存 | 大：D12 混音循环、解码/排程、接缝/欠载、锁屏/后台 | 重写混音/长播证据 | **本轮不建议**；先量 P0+P1 |
| **G. 换 CDN/自建镜像** | 降 TTFB/整文件下载时间，不改交互 | 0 端侧流量；源侧成本/许可 | 小（改 `SleepSourceAdapter` 一处）+ 基础设施 | URL/许可/可达性需重验 | **与 A 组合，优先验证** |

---

## 5. 可执行判据草案（本机单测 / UI / 真机计时）

> 目标值均为**草案**，需老板按网络基线拍板（§6）；先红后绿；只写判据，不在本审计里落码。

### 5.1 指标定义与测量

- **T0（点击）**：推荐用引擎诊断 `sleep.toggle:<id>:on`（`SleepEngine+Mix.swift:72`）或录屏中点击帧；两者都记，差值作为对齐误差。
- **T1_ready**：`sleep.prepare:ok:<id>`（`SleepEngine+Prepare.swift:72`）或新计时事件；代表引擎已装载并起播（不含淡入到可闻）。
- **T1_audible（首声）**：录屏音轨中首次出现持续 ≥100ms、高于底噪阈值（如 -45 dBFS）的音频帧；**不能用“准备完成”冒充“出声”**（与 M7 长播证据口径一致）。
- **新计时诊断（P0 建议加）**：`SleepEngine` 用注入的 `clock()`（不要用 `ContinuousClock`，G26 R3 禁）在 `prepareLayer` 记录并输出：
  - `sleep.prepare:timing:<id>:fetchMs=<n>,loadMs=<n>,startMs=<n>,totalMs=<n>`（独立事件，不改变现有 `sleep.prepare:ok:<id>` 精确匹配；`device_sleep_evidence.py` 需能忽略/解析）；
  - `sleep.preset:timing:<presetID>:layers=<n>,firstMs=<n>,allMs=<n>`（组合首次/全层）；
  - 预取：`sleep.warmup:start:<category>:count=<n>`、`sleep.warmup:ok:<id>:ms=<n>`、`sleep.warmup:failed:<id>:<reason>`、`sleep.warmup:done:ok=<n>,failed=<m>`（与 `playable` 计数分开）。
  - 注意：导出诊断时间戳目前 ISO8601 秒精度（`DiagnosticsExportBuilder.swift:143-150`），屏幕复制 `HH:mm:ss`（`PlaybackDiagnosticsModel.swift:52-60`），**秒级日志无法算 P95**；所以必须在事件 payload 里带 ms，或真机用录屏音轨。
- **样本与报告**：每个条件 N≥20 次（单层冷/暖各 20；3 层组合 ≥10；预热后 ≥10；离线 ≥10），报告 P50/P95/Max + 网络基线（Wi-Fi/蜂窝、信号、日期、设备、App build）；P95 用排序后第 ⌈0.95N⌉ 个；**禁止挑样本/用平均代替 P95**。
- **达标网络条件（草案）**：Wi-Fi（与老板常用网络一致）+ 连续 3 次源站下载 TTFB 记录（或用诊断 fetchMs）；弱网另列，不混入 P95。若现场网络与本机样本一样 TTFB>1.5s，则记录为环境基线，不静默把目标改松。

### 5.2 目标表（草案，待拍板）

| 编号 | 条件 | 判据（P95，除非注明） | 说明 |
|---|---|---|---|
| C1 | **入口唯一** | 发现页不存在 `discover.sleep.button`；顶栏只有 `discover.sidebar.button` + 标题 + 搜索；侧栏 `sidebar.*.entry` 恰 1 个；点侧栏唯一入口 → `screen.sleep`；返回回发现；无占位文案 | UI + G26 R10 + 真机 D-S01（新流程） |
| C2 | **加载态可见** | 冷缓存点击后 ≤200ms 出现 `sleep.tile.<id>.toggle` 的 spinner/加载态；成功/失败后 1s 内消失；`preparing` 期 a11y 能读出加载中（若采纳） | UI 用 demo 延迟夹具；真机截图 |
| C3 | **文案真实** | `preparing` 且无层出声时，`sleep.mixbar.title` **不得**是「正在播放（N）」；应为「正在加载/准备（N）」或等价（若 D6 采纳）；有层出声后才是「正在播放（N）」 | 需改 `SleepCopy`/测试/证据；若 D6 选保留现状，则此项登记为例外 |
| C4 | **缓存命中（暖）** | tap→ready ≤300ms（理想值；先用计时事件量固定开销，若 `AVAudioEngine` 启动本身 >300ms 则按实测校准）；tap→首声 ≤1.0s（含约 0.5s 淡入；NFR-PERF-004 的 300ms 为点歌口径，助眠淡入另计）；`playable:cache|download`，0 次 remote | 先杀 App 再进/重进；N≥20；与 C5 的“固定开销”同源 |
| C5 | **冷缓存单层（无预取）** | tap→首声 P95 ≤3s（“常见网络”，与 NFR-PERF-004/FR-SRC-002 同口径）；最差 ≤8s；固定开销（ready−fetch）P95 ≤0.8s；失败提示不晚于 30s（若保留 30s 预算） | 先清 cache/downloads；N≥20 个不同声音（含 ≥1 个 WAV）；网络基线记录；本机单样本 3.47s 说明 3s 目标需真机/镜像/预取支撑，**若现场达不到须如实登记并重议** |
| C6 | **冷缓存 3 层组合** | 首声 ≤ C5（最快层；不得等全部）；全层 ready ≤ max(C5 单层) 且 `all_ready_p95 ≤ 1.5× single_cold_p95`（并行回归闸）；全失败最坏 ≤30s（不得 3×30s）；单层失败不影响其余层 | 单测 gate 断言并发；真机 D-S03 冷缓存变体；组合顺序不改变语义 |
| C7 | **缓存后冷启动** | 杀 App 重启 → 进助眠 → 点已缓存层：0 次 remote；tap→首声 ≤1.0s；缓存仍在（`playable:cache`） | 验证缓存持久化与冷启动不被预热/启动任务拖慢 |
| C8 | **离线首次** | 飞行模式、无本地：点未下载层 → 提示 P95 ≤1.0s、0 次 HTTP、spinner ≤1s 内结束、无假播放；离线已下载/已缓存 → 首声 ≤1.0s、无提示 | 单测 `testOfflineUndownloadedThrowsOfflineWithoutRequest` 已有；真机 D-S08 |
| C9 | **失败降级** | 单层源不可达/超时：其他层不受影响（并行后）；提示常驻；层移除、无残留 cache/download 半文件；全失败 owner 释放、phase idle、清锁屏；不自动恢复音乐 | 单测 + 真机假源/离线；检查 `sleep.asset:playable:failed:*`、`sleep.prepare:failed:*` |
| C10 | **预热（若 D1 采纳）** | 进页前/启动阶段 0 次助眠网络请求；进页后当前分类在 30s 内（基线 Wi-Fi）≥80% 落 cache；点播不被预热阻塞（冷层首声不因预热变慢）；同 URL 并发请求=1（NFR-PERF-007）；预热并发 ≤2；失败静默；不写 downloads、不亮徽标、不占 owner/session/锁屏 | 需要排期与证据再基线；蜂窝策略按 D2 |
| C11 | **并发/去重** | 连续快速点 3 个不同卡：3 个取流都启动（gate 证据），首声不被最慢层阻塞；同 id 点播+预热/重复点：请求=1；总并发 ≤上限 | 单测 gated transport + 真机诊断/抓包（若可用） |
| C12 | **回归** | `SleepUITests` 更新后全绿；`DiscoverUITests` 全绿；`SleepEngineTests`/`SleepAssetStoreTests`/`SleepCopyTests`/`AudioSessionArbiterTests` 全绿；G26/G27/G01/G02/G03/G06/G12/G15/G22 全绿；真机 D-S01/D-S02/D-S03/D-S05/D-S08/D-S10 回归 | 跑整张表，不只跑改动项 |

### 5.3 本机单测（红先）

| 文件 | 用例 |
|---|---|
| `SleepEngineTests.swift` | `testApplyPresetPreparesColdLayersConcurrently`；`testApplyPresetFirstReadyLayerPlaysWhileOthersPreparing`；`testApplyPresetOneColdLayerFailureKeepsOthersAndOwner`；`testApplyPresetAllColdLayersFailReleasesOwnerOnce`；`testApplyPresetReplacingInFlightPreparationCancelsOldLayers`；`testResumePlaybackPreparesColdLayersConcurrently`；若加计时：`testPrepareTimingDiagnosticReportsFetchLoadStart`（用可控 clock）；相邻：`testDoubleToggleDuringAcquireDoesNotDuplicateLayer`（见 §7 风险，若修）。 |
| `SleepAssetStoreTests.swift` | `testDifferentSoundsFetchConcurrently`（gate transport：两个 id 都到达 transport 再放行）；`testPrefetchPopulatesCacheOnly...`（若做）；`testPrefetchAndTapShareSingleFetch`；`testPrefetchRespectsConcurrencyLimit`；`testPrefetchSkipsDownloadsCacheOffline`；`testPrefetchDoesNotMarkDownloaded`；`testPlayableWaitsForSameIDDownload`（记录现状）。 |
| `SleepCopyTests.swift` | 删 `sleepEntryLabel`；若新增 preparing 文案，加入 `allNonErrorCopy` 与断言；禁用词/占位词检查保持。 |
| 其它 | `AudioSessionArbiterTests` 回归（预取不得 acquire/release）；`PlaybackEngineTests` 回归（助眠 acquire 暂停音乐路径不变）。 |

### 5.4 UI 用例（XCUITest，更新/新增）

1. `SleepUITests.testSidebarEntryOpensSleepWithoutPlaceholder`（重命名）：保留 `:41-84`；删除 `:86-95` 月亮步骤；加 `XCTAssertFalse(app.buttons["discover.sleep.button"].exists)`；可加“顶栏没有 a11y=助眠 的按钮”（注意侧栏未开时 `sidebar.sleep.entry` 不存在）。
2. `openSleepViaSidebar()` helper 替换所有 `openSleepViaMoon()`（16 处）；逐条回归 `SleepUITests`（组合、混音、定时、下载、离线、互斥、隐藏迷你条、保留等）。
3. 新增（若 D6 采纳）：`testPreparingShowsLoadingCopyThenPlaying`：用 demo 延迟开关（如 `JZ_SLEEP_FETCH_DELAY_MS=800`，仅 DEBUG+demo，不改产品路径）点一层 → 断言 spinner/「正在加载（1）」→ 完成后「正在播放（1）」；再点组合 → 断言三层并行准备时文案/状态合理（不把“全完成”当“首声”）。
4. 新增（若 D1 采纳）：`testPrefetchDoesNotBreakExistingCacheSemantics`：`JZ_SLEEP_PREFETCH=1` 下进页、等预热，断言 cache 增长但不亮下载徽标/不计 downloaded/`playable` 计数不混；旧用例默认 no-op 保持原断言。
5. `DiscoverUITests` 全量回归（顶栏布局/搜索/模块顺序）；无需改断言，但确认 `screen.discover`、搜索胶囊、模块首屏仍正常。

### 5.5 真机计时与场景（草案）

- **D-S01（入口重基线）**：按新流程（无月亮）重跑；判据：侧栏唯一入口/无占位/进页/返回；**发现顶栏无月亮**；建议保留旧证据归档 + 新 manifest；`evidence_v3.py`/`m7_s3_evidence_selftest.py`/`judge-v3.md` 同步。
- **新增 D-S12「冷缓存首次点击」**（或扩展现有 D-S02/D-S03）：
  - 前置：`cleanup` 后清 `SleepSounds`（cache+downloads）；确认 `sleep_assets` 0/0；记录网络基线（Wi-Fi/蜂窝、TTFB）。
  - 步骤：进助眠（侧栏）→ 等页面稳定 → 点一个未缓存单卡（录屏）→ 记 T0/T1 与 `sleep.prepare:timing`/`playable:remote`/`prepare:ok`；重复 ≥20 个不同声音（含 WAV）；再清/换组测 3 层冷组合 ≥10 次；对比“点单卡”与“点组合”。
  - 判据：C5/C6/C11；若失败，保留录屏/diag，不重跑掩盖。
- **D-S03 扩展**：冷组合首次（无缓存/部分缓存）→ 首声/全层/`prepare:ok` 时间；验证已缓存层不再被前面冷层堵（并行后）；诊断中三层 `playable` 并发（时间戳/order 不作硬判，用 timing 事件）。
- **D-S02/D-S05/D-S08/D-S10 回归**：多卡并发、下载/清缓存、离线、长播/缓存；若做预取，按 §4.2 重定 cache 断言。
- **计时展示**：`device_sleep_evidence.py` 增加解析 `sleep.prepare:timing`/`sleep.preset:timing`/`sleep.warmup`；录屏音轨用现有音频分析工具测首声；输出 P50/P95/Max 与网络基线，写入 `evidence/v3-M7/device/sleep/<轮>/timing-report.json`（新产物，不改旧 manifest 语义）。
- **旧基线**：如能装回旧包，用同一网络/同一组冷缓存声音测旧版单层与组合首声，作为“旧版行为是否可接受”的对照；若不可行，如实标未测（inferred）。

### 5.6 闸与基线

- G26 新增 R10（入口唯一，见 §1.4B）；G26 R4 绿样本更新；G26 考试红/绿/逃逸/环境补 R10；需要时跑 `g26_g27_sleep_drill.py` 变异演练。
- 若加计时诊断/预取：G01（新阈值只在 Policies/TimeBudget，如 `prefetchConcurrency`）；G02/G26 R3/R6（Domain/Features 不碰 URLSession/FileManager/ContinuousClock）；G26 R8（新文案只进 `SleepCopy`，补禁词/文案表）；G27（预取不占 owner）；G06（文件行数）；R7（不打包音频）。
- 测试基线：重命名 UI 用例不增数；若新增 UI/单测，更新 `test_baseline.txt` 与 CI 预期（当前 1536 tests / 136 UI；以实际 CI 为准）。
- 文档/证据：更新 `docs/dev/v3-M7-S3-device-checklist.md`、`v3-M7-plan.md`、`FR-TRACE.md`、`judge-v3.md`、`evidence_v3.py`、`m7_s3_evidence_selftest.py`、场景 JSON；历史证据标 superseded。

---

## 6. 待老板拍板（冲突/取舍）

| 编号 | 问题 | 选项/代价 | 建议 | 不拍板的后果 |
|---|---|---|---|---|
| **D1** | 是否允许**进页/切分类预下载**（缓存未命中前先下）？ | A 不预取：只修并行+UI，单层冷仍等整文件（本机样本 3.47s/0.54MB；组合首声最快层）；零流量。B 预热当前分类（≈6.5–11MB/首进，inferred）；C B+内置组合层（≈11–19MB/首进）；D 全 84 条（≈45–76MB/首进，仅 Wi-Fi） | **A 保底 + B（或 C）体验**；先真机量网络再定；若坚持冷单层 ≤1s，需 E/F/G 之一 | 只修并行后，单层“没听过的声音”仍可能数秒；老板可能仍觉得慢 |
| **D2** | 预取的**流量/网络策略** | 所有在线网络都预热（简单，耗蜂窝流量）；仅 Wi-Fi 预热（需复用/注入 `DownloadNetworkPort.isCellular()`，共享端口/改 AppContainer，影响面中等）；是否新增设置开关（FR 无要求，新增需需求/设置页改动） | 仅 Wi-Fi；不新增设置项；蜂窝走点播 | 不区分网络可能偷跑流量；加设置则动设置页 11 组与 UI 基线 |
| **D3** | **旧版“整文件下完才出声”是否可接受**？ | 接受：冷单层 P95 按网络基线（如 3s 常见/8s 最差，需网络达标）；不接受：只能预取（D1）、内置包（D4）、流式（F）、换源（G） | 接受旧版机制；先做 A+B/G，不强行流式 | 目标矛盾：既不加流量/不内置，又要求冷单层 ≤1s，做不到 |
| **D4** | 是否**内置音频包**？ | 全量≈45–76MB 包体+许可/版权；仅常用组合层≈10MB；推翻 D-20（自带音频包被否）与 G26 R7；App 体积/上架风险 | **不内置**（先用预取/镜像/点播）；除非老板明确要离线兜底 | 选了内置就要改需求/架构/闸/证据，工期明显增加 |
| **D5** | **超时/失败反馈** | 保留 30s（旧值，失败提示可能等 30s；组合串行已消，最坏 30s）；缩短到 10–15s（更快提示，弱网更容易失败）；失败自动重试一次（需总预算，避免 22s 事故重演） | 单层 30s 暂留，先修并行；若老板常遇到“转很久才提示失败”，改 15s + 不自动重试（或 1 次、总预算≤20s） | 30s 对 0.5–0.9MB 文件偏长；但缩太短会误杀弱网 |
| **D6** | `preparing` 时混音条文案 | 改「正在加载/准备（N）」（需改冻结 `SleepCopy`、`SleepCopyTests`、UI 测试、设备场景/证据预期）；保留「正在播放（N）」+ 加 spinner（不改文案仍误导）；保留现状 | 改文案 + a11y“加载中”；同步测试/证据 | 用户仍会看到“正在播放却没声”，与报障同类体感 |
| **D7** | **iPad（M8-2）入口** 与图标口径 | iPad 也走侧栏/图标栏（守 D-19/FR-SLEEP-001，推荐）；或 iPad 保留发现顶月亮（与 12-21“只保留侧栏”冲突）；侧栏行内 `moon.zzz.fill` 与定时 `moon.zzz` 是否保留（旧版同款，建议保留） | 手机+iPad 统一侧栏唯一入口；保留侧栏行内图标与定时图标；“任何月亮都不留”需另行明确 | M8-2 可能按旧 recon 再造月亮；或误删定时/侧栏图标 |
| **D8** | **判据目标与验收网络** | 冷单层 P95 3s/8s、暖 ≤1s、组合并行比、预热命中率/30s、样本量 N≥20 等；验收网络基线（Wi-Fi/蜂窝）、是否允许弱网豁免 | 按 §5.2 草案；先真机取 1 轮基线再冻结；本机 3.47s 样本提示 CDN TTFB 是变量 | 目标不可执行/事后扯皮；无法判断“修好没有” |
| **D9** | **旧证据/旧场景处理** | 仅重跑 D-S01 入口轮 + 保留旧证据标 superseded；或把 14 个 M7 场景全部改侧栏并重跑相关 D-S；或冻结历史口径只改文档 | 改 14 个场景（一次性机械替换）+ 重跑 D-S01 入口轮 + 历史证据归档；其余 D-S 只在下次真机时按新流程回归 | 旧场景点 `(0.9,0.1)` 会点空；裁判/证据口径打架 |

---

## 7. 未确认项与风险（每条给建议）

| 项 | 现状/影响 | 建议（代价） |
|---|---|---|
| 老板到底点了**单卡**还是**组合**、当时缓存状态、网络（Wi-Fi/蜂窝/信号） | 录屏未显示助眠页；无法区分“单层整文件”与“组合串行”哪个是主诉 | 请老板补 1 段仅助眠页录屏（清缓存点单卡 vs 点「雨夜」各一次，带点击）；或从手机导出诊断；代价：几分钟 |
| 老板手机实际冷缓存首声耗时、旧版冷基线 | 只有本机单次取样（3.47s/0.54MB）与真机文件大小；旧版冷基线无证据 | 按 §5.5 真机计时（可先只跑 D-S12 小样本）；如能装旧包，同网络对照；代价：一轮真机+录屏 |
| 84 条完整大小/总流量 | 只知 3 条（0.54/0.84/0.91MB）；预取流量为推断 | 先按当前分类/组合层小范围预热；如需全量，先以 HEAD/样本估算（控制请求预算）或离线镜像核对；代价：少量探测/时间 |
| CDN 对老板网络的实际 TTFB/带宽 | 本机样本 TTFB 1.83s、Cloudflare SEA、`cf-cache-status: DYNAMIC`；老板可能在别的边缘/蜂窝 | 在老板网络用真机 diagnostics 的 fetchMs 或一次测速确认；若确实高，优先评估镜像/换 CDN（G）；代价：源侧/许可核实 |
| `AudioSessionArbiter` 前置 + 音乐暂停/切换的实际耗时 | 代码未见多秒阻塞；acquire 在取流前串行；未打点 | 在计时事件里拆 `acquireMs`、`fetchMs`、`loadMs`、`startMs`；若 acquire >300ms 再单独优化（如并行/延迟激活需重审 owner 语义）；代价：少量代码+一轮测量 |
| 整包进内存 vs 旧版临时文件流 的实际差异 | 仅结构推断；未 A/B | 加 fetchMs 对比；若 fetch 明显慢于预期，再做 P2 流式落盘；代价：改共享 HTTPTransport 的影响面评估 |
| 预取对现有证据/UI 基线的连锁影响 | UI 多处 `缓存 0/1 MB`、D-S05/D-S08/D-S10 等会被预热改变 | 先拍板 D1/D2；若做，单列一次“证据再基线”任务与预算；代价：多轮 UI/真机重跑 |
| `SleepCopy` 冻结与 D6 文案变更 | 改文案需同步测试/文档/证据；不改则信息不真实 | 拍板 D6；若改，按“删旧增新+测试红绿”一次性做；代价：小–中 |
| iPad 入口/M8-2 计划冲突 | recon/计划仍写发现顶月亮 | 拍板 D7 并改 `v3-M8-plan.md` / recon；代价：文档+后续 Pad 实现 |
| 相邻并发隐患：快速双击同一卡可能重复 `activeIDs` | `turnOn` 在 `await arbiter.acquire` 之后才 `activeIDs.append`；actor 重入窗口内两次 `toggleLayer` 可能都进入（旧版在同步段插入 `preparing` 防重） | 顺手把 `activeIDs/preparingIDs` 登记移到首个 `await` 之前（或 `preparingIDs.contains` 短路），并加 `testDoubleToggleDuringAcquireDoesNotDuplicateLayer`；未列为本次报障主因，建议与并行准备同一批修（改动小） |
| 旧版在冷缓存下是否也同样慢 | 旧版同样整文件下载；但旧版组合并发、可能缓存更暖 | 不把“旧版快”当事实；用旧包/同网络对照验证；若无法验证，报告中保持“推断” |
| `.tmp_m8_6/feedback_1221.mp4` 未覆盖助眠 | 无法从录屏量 T0/T1；其它反馈项不在本审计范围 | 补录助眠冷/暖对比；其它报障另开审计；代价：几分钟 |

---

## 8. 关键证据索引（文件:行号）

**旧版**
- 入口：[DiscoverView.swift:78-91](ios/JZMusicHelper/Views/DiscoverView.swift#L78-L91)（仅 ☰；`pendingSleep`→`SleepView`）；[DiscoverSidebar.swift:10-26](ios/JZMusicHelper/Views/DiscoverSidebar.swift#L10-L26)、[:32](ios/JZMusicHelper/Views/DiscoverSidebar.swift#L32)、[:64-70](ios/JZMusicHelper/Views/DiscoverSidebar.swift#L64-L70)、[:94-119](ios/JZMusicHelper/Views/DiscoverSidebar.swift#L94-L119)；[RootTabView.swift:63-65](ios/JZMusicHelper/Views/RootTabView.swift#L63-L65)、[:94-99](ios/JZMusicHelper/Views/RootTabView.swift#L94-L99)；[SleepView.swift:100-101](ios/JZMusicHelper/Views/SleepView.swift#L100-L101)、[:149-166](ios/JZMusicHelper/Views/SleepView.swift#L149-L166)；[MiniPlayerBar.swift:167](ios/JZMusicHelper/Views/MiniPlayerBar.swift#L167)。
- 首播：[SleepLibrary.swift:42-52](ios/JZMusicHelper/Services/SleepLibrary.swift#L42-L52)、[:74-107](ios/JZMusicHelper/Services/SleepLibrary.swift#L74-L107)、[:171-185](ios/JZMusicHelper/Services/SleepLibrary.swift#L171-L185)；[SleepAudioEngine.swift:106-167](ios/JZMusicHelper/Services/SleepAudioEngine.swift#L106-L167)、[:229-251](ios/JZMusicHelper/Services/SleepAudioEngine.swift#L229-L251)、[:379-424](ios/JZMusicHelper/Services/SleepAudioEngine.swift#L379-L424)、[:432-492](ios/JZMusicHelper/Services/SleepAudioEngine.swift#L432-L492)；[SleepView.swift:303-321](ios/JZMusicHelper/Views/SleepView.swift#L303-L321)、[:470-476](ios/JZMusicHelper/Views/SleepView.swift#L470-L476)、[:385-390](ios/JZMusicHelper/Views/SleepView.swift#L385-L390)。
- 目录/源：[SleepCatalog.swift:25-35](ios/JZMusicHelper/Services/SleepCatalog.swift#L25-L35)、[:37-214](ios/JZMusicHelper/Services/SleepCatalog.swift#L37-L214)。

**新版**
- 入口：[DiscoverScreen.swift:76-112](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Discover/Home/DiscoverScreen.swift#L76-L112)；[RootShellView.swift:96-98](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootShellView.swift#L96-L98)、[:215-218](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootShellView.swift#L215-L218)、[:311-323](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootShellView.swift#L311-L323)；[RootViewModel.swift:6-9](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootViewModel.swift#L6-L9)、[:30-33](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootViewModel.swift#L30-L33)、[:60-71](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/RootViewModel.swift#L60-L71)；[SidebarOverlay.swift:98-139](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Shell/SidebarOverlay.swift#L98-L139)；[SleepCopy.swift:10-16](ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/SleepCopy.swift#L10-L16)；[SleepCopyTests.swift:17-18](ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/SleepCopyTests.swift#L17-L18)、[:88-98](ios-v3/Packages/JZCoreKit/Tests/JZCoreTests/SleepCopyTests.swift#L88-L98)。
- 首播/并行/UI：[SleepEngine+Mix.swift:11-23](ios-v3/Packages/JZCoreKit/Sources/JZDomain/Sleep/SleepEngine+Mix.swift#L11-L23)、[:62-113](ios-v3/Packages/JZCoreKit/Sources/JZDomain/Sleep/SleepEngine+Mix.swift#L62-L113)、[:171-229](ios-v3/Packages/JZCoreKit/Sources/JZDomain/Sleep/SleepEngine+Mix.swift#L171-L229)；[SleepEngine+Prepare.swift:21-75](ios-v3/Packages/JZCoreKit/Sources/JZDomain/Sleep/SleepEngine+Prepare.swift#L21-L75)、[:101-143](ios-v3/Packages/JZCoreKit/Sources/JZDomain/Sleep/SleepEngine+Prepare.swift#L101-L143)；[SleepEngine+Presets.swift:55-112](ios-v3/Packages/JZCoreKit/Sources/JZDomain/Sleep/SleepEngine+Presets.swift#L55-L112)；[SleepEngine+Playback.swift:73-99](ios-v3/Packages/JZCoreKit/Sources/JZDomain/Sleep/SleepEngine+Playback.swift#L73-L99)；[SleepAssetStore.swift:102-197](ios-v3/Packages/JZCoreKit/Sources/JZDomain/Sleep/SleepAssetStore.swift#L102-L197)；[SleepAssetFileLive.swift:75-89](ios-v3/Packages/JZMusicAdapters/Sources/JZAudio/Sleep/SleepAssetFileLive.swift#L75-L89)；[URLSessionHTTPClient.swift:15-49](ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/URLSessionHTTPClient.swift#L15-L49)；[SleepSourceAdapter.swift:9-26](ios-v3/Packages/JZMusicAdapters/Sources/JZNetwork/Sleep/SleepSourceAdapter.swift#L9-L26)；[SleepMixerLive.swift:105-157](ios-v3/Packages/JZMusicAdapters/Sources/JZAudio/Sleep/SleepMixerLive.swift#L105-L157)、[:222-284](ios-v3/Packages/JZMusicAdapters/Sources/JZAudio/Sleep/SleepMixerLive.swift#L222-L284)；[SleepModel.swift:31-43](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Sleep/SleepModel.swift#L31-L43)、[:89-91](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Sleep/SleepModel.swift#L89-L91)、[:107-120](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Sleep/SleepModel.swift#L107-L120)；[SleepTile.swift:55-84](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Sleep/SleepTile.swift#L55-L84)；[SleepMixBar.swift:19-23](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Sleep/SleepMixBar.swift#L19-L23)；[SleepScreen.swift:63-67](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Sleep/SleepScreen.swift#L63-L67)；[SleepCategoryStrip.swift:38-40](ios-v3/Packages/JZMusicUI/Sources/JZFeatures/Sleep/SleepCategoryStrip.swift#L38-L40)。
- 仲裁/会话：[AudioSessionArbiter.swift:50-75](ios-v3/Packages/JZCoreKit/Sources/JZDomain/Audio/AudioSessionArbiter.swift#L50-L75)；[AudioSessionLive.swift:31-43](ios-v3/Packages/JZMusicAdapters/Sources/JZAudio/AudioSessionLive.swift#L31-L43)；[AppContainer+Sleep.swift:52-59](ios-v3/App/AppContainer+Sleep.swift#L52-L59)、[:84-97](ios-v3/App/AppContainer+Sleep.swift#L84-L97)；[PlaybackEngine.swift:161-166](ios-v3/Packages/JZCoreKit/Sources/JZDomain/Playback/PlaybackEngine.swift#L161-L166)；[AudioPortLive.swift:97-105](ios-v3/Packages/JZMusicAdapters/Sources/JZAudio/AudioPortLive.swift#L97-L105)。
- 策略/时间：[Time.swift:50-51](ios-v3/Packages/JZCoreKit/Sources/JZCore/Time.swift#L50-L51)；[SleepPolicies.swift:34-52](ios-v3/Packages/JZCoreKit/Sources/JZCore/Policies/SleepPolicies.swift#L34-L52)；[SleepRules.swift:180-194](ios-v3/Packages/JZCoreKit/Sources/JZCore/SleepRules.swift#L180-L194)。
- 测试/证据：[SleepUITests.swift:37-96](ios-v3/UITests/SleepUITests.swift#L37-L96)、[:715-724](ios-v3/UITests/SleepUITests.swift#L715-L724)；[SleepEngineTests.swift:896-930](ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/SleepEngineTests.swift#L896-L930)；[SleepFakes.swift:562-577](ios-v3/Packages/JZCoreKit/Tests/JZDomainTests/SleepFakes.swift#L562-L577)；[DemoSleep.swift:132-150](ios-v3/App/DemoSleep.swift#L132-L150)。

**真机证据**
- `evidence/v3-M7/device/sleep/pre/snapshot.json`（旧缓存 3 个，4,266,300 B）；
- `evidence/v3-M7/device/sleep/d_s03/diag-copy.txt:1-9`（cacheBytes=15,039,767；三层组合全 `playable:cache`；同秒 `prepare:ok`）；
- `evidence/v3-M7/device/sleep/d_s10/snapshot.json`（`sleep_assets`：heavy-rain.mp3 541,741 B；brown-noise.wav 913,096 B；rain-on-window.mp3 838,145 B）；
- `evidence/v3-M7/device/sleep/d_s05/diag-copy.txt:13-16`、`d_s08/diag/diag-copy.txt:7-8,12-13`（download/offline 路径）；
- `evidence/v3-M7/device/sleep/d_s01/manifest.json`（`d_s01-moon-sleep` 旧口径 PASS；历史证据）；
- 全 `evidence/` grep `sleep.asset:playable:remote` = 0 命中。

**文档/脚本**
- [v3-M7-plan.md:77](docs/dev/v3-M7-plan.md#L77)、[:135](docs/dev/v3-M7-plan.md#L135)、[:416](docs/dev/v3-M7-plan.md#L416)、[:451](docs/dev/v3-M7-plan.md#L451)；[v3-M7-S3-device-checklist.md:179](docs/dev/v3-M7-S3-device-checklist.md#L179)、[:188](docs/dev/v3-M7-S3-device-checklist.md#L188)、[:216-218](docs/dev/v3-M7-S3-device-checklist.md#L216-L218)、[:443](docs/dev/v3-M7-S3-device-checklist.md#L443)、[:463](docs/dev/v3-M7-S3-device-checklist.md#L463)、[:549](docs/dev/v3-M7-S3-device-checklist.md#L549)、[:661](docs/dev/v3-M7-S3-device-checklist.md#L661)、[:703](docs/dev/v3-M7-S3-device-checklist.md#L703)；[v3-M8-plan.md:219](docs/dev/v3-M8-plan.md#L219)；[架构设计:588](docs/design/2026-12-13-架构设计/iOS重写-架构设计.md#L588)；[需求文档:298](docs/requirements/2026-12-12-iOS重写-需求文档.md#L298)、[:614](docs/requirements/2026-12-12-iOS重写-需求文档.md#L614)；[FR-TRACE.md:468](docs/requirements/FR-TRACE.md#L468)、[:471](docs/requirements/FR-TRACE.md#L471)、[:645](docs/requirements/FR-TRACE.md#L645)；[v3-UI-ALIGN-INVENTORY.md:110](docs/dev/v3-UI-ALIGN-INVENTORY.md#L110)、[:216](docs/dev/v3-UI-ALIGN-INVENTORY.md#L216)；[v3-UI-phase2-plan.md:23](docs/dev/v3-UI-phase2-plan.md#L23)、[:33](docs/dev/v3-UI-phase2-plan.md#L33)。
- [M7_SLEEP_DS01.json:112-148](tools/dev/scenarios/mtc/M7_SLEEP_DS01.json#L112-L148)；其余 13 个 `M7_SLEEP_*.json` 的 `(0.9,0.1)` 月亮步（见 §1.4C）；[evidence_v3.py:3684-3689](tools/dev/evidence_v3.py#L3684-L3689)；[m7_s3_evidence_selftest.py:1003-1007](tools/dev/m7_s3_evidence_selftest.py#L1003-L1007)；[judge-v3.md:286](tools/dev/judge-v3.md#L286)；[g26_sleep_second_source.py:40-42](tools/gates/g26_sleep_second_source.py#L40-L42)、[:69-72](tools/gates/g26_sleep_second_source.py#L69-L72)；[g26_sleep_second_source_test.py:951-966](tools/gates/g26_sleep_second_source_test.py#L951-L966)。
- [requirements NFR-PERF-004](docs/requirements/2026-12-12-iOS重写-需求文档.md#L759)（点歌到出声 本地/缓存 ≤300ms、常见 ≤3s、最差 ≤8s）与 [FR-SRC-002](docs/requirements/2026-12-12-iOS重写-需求文档.md#L474)（禁止串行叠加超时，首声 ≤8s/常见 ≤3s）；[work/m7-sleep-context.md](work/m7-sleep-context.md)（旧版行为调研；D12 双 AVAudioFile；D-20 自带音频包被否）；`work/m8-ipad-recon.md:21,238,248,552`（iPad 月亮旧建议）。

---

## 9. 建议落码顺序（给 lead）

1. **入口收口**（低风险）：§1.4 A/B/C/D 一次性；`SleepUITests` helper 改侧栏后跑全量 `SleepUITests` + `DiscoverUITests`；G26 R10；文档当前有效项；旧证据标 superseded。
2. **组合并行 + 加载态**（P0）：§4.1；先红测试再改；`SleepCopy` 文案按 D6；计时事件 + 单测。
3. **真机冷缓存计时**（D-S12/扩展 D-S03）：按 §5.5 拿 P50/P95 与网络基线；再拍板 D1/D2/D3。
4. **预取（若批）**：§4.2；单列“证据/UI 再基线”任务；不建议与入口/并行混在一个包（风险类别不同，按项目规矩 UI 与播放/网络改动分批）。
5. **源侧（G）/P2 流式落盘**：按测量结果决定；流式混音与内置包保持否决，除非目标经 A+B/G 仍不达标且老板明确改 D-20/D12。
