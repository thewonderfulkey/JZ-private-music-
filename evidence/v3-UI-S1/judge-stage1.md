# v3-UI 阶段 1 测试包（v2.5.1 build 3）独立裁判

> 裁判：独立裁判（未参与实现，只读审查 + 只写本文件）
> 时间：2026-12-20 19:07（Asia/Shanghai；run86 本裁判 19:03、19:07 两次查询均仍 `in_progress`）｜审查基线：产品代码 `89759f93`（= 修正代码 `5e1611f5` + 证据/文档；CI run #86）
> 文档/证据快照：`HEAD = 1589781f`（目标之后只有 docs/evidence/tools 提交；`git diff 89759f93..HEAD -- ios-v3` 为空）。审查期间 HEAD 从 `46a609b5` 前进到 `1589781f`，另有 `86255cd7`（新增 `tools/dev/apply_ui_tuning.py`）与 `9a1d8ef5`（阶段 2 风险补 M8 版本 pin）；**产品代码未变**，但 1589781f 新增的 S1 索引 §1.4.1 收口表本身有新的口径问题（见 R2/R8）。
> 范围：只裁阶段 1 测试包（build 3）；不裁阶段 2、不裁 `v3/ui-stage2`（P6 WIP）；真机/装 App/改代码/commit·push 均未做。

---

## 0 结论

**有条件可交付** —— 作为「给老板真机测试 + UI 调参」的阶段 1 测试包，主体代码、IPA 包内结构、静态闸/逻辑测试与 build 2 的 8 处失败修复基本成立；**但 run #86 模拟器全量 119 条 UI 尚未完成，不能现在发出。**

**唯一交付条件（未满足前不得交付）**：

1. **run #86 的 simulator job 完成且全量 119 条 UI 为 0 failed / 0 skipped**；
2. **结果、日志与截图回填**（`ci/run86.json`、`ci/jobs86.json`、`simulator/`，含 `Executed 119 tests, with 0 failures` 与 `launch/splash.png`、`tuning/{cover,lyrics,chrome}.png`）；
3. 回填证据必须能确认 **`TuningUITests` 真正走了「调参测试分支」**（产出三张 tuning 截图），而不是因 `player.tuning` 缺失误入「正式包分支」而假绿。

真机未验项（桌面图标、0–2s 开屏录屏、触觉/亮带/0.30s 手感、双击/下滑/拖动、歌词逐字/4s 回位、调参真实手势/落盘、明暗观感、新旧并排截图/录屏）**不是交付前条件**——它们按指南如实留给老板本轮验证；但必须继续保持「未验」口径，不能回填成已验。

除该条件外，**没有另立阻断测试包的产品项**。本裁判另发现若干应在阶段 2/正式包前修的交互缺陷与文档口径/覆盖缺口（R4–R12），列在 §2/§5；它们不单独阻断「老板拿测试包去测/调参」，但其中「调参恢复默认」「下载行命中区」「正式包隔离口径」建议在回填时至少先改说明或登记，避免老板踩坑。

---

## 1 C1–C12 逐项判定

> 状态口径：`PASS` = 该项在阶段 1 范围内有直接证据；`未验` = 缺运行时证据或只覆盖了一部分；`FAIL` = 与判据/事实明确相反（本表无整项 FAIL，缺陷与口径问题见 §2）。「真机未验（合理）」= 实现方已在指南/索引如实标注、属于本测试包交给老板验证的范围。

| # | 判据 | 我的独立证据 | 判定 | 说明 |
|---|---|---|---|---|
| **C1** | 浅色纸墨朱砂 + 暗色不变 + 对比度 + AccentColor 明暗 + 根 tint | `AppearancePolicies.swift:51-70`（光/暗 7 令牌；暗色 diff 未改）；`AccentColor.colorset` 明 `0.690/0.227/0.180`、暗 `1.0/0.541/0.463`；`RootShellView.swift:95` `.tint(Palette.accent)`；本机 `swift test` 1530/0（含 `AppearanceThemeTests` 非青绿/对比度）；G32 本机 PASS；我独立算对比度：光 墨/纸 13.44、弱字/纸 4.87、朱砂/纸 5.68、白/朱砂 6.02；暗 16.78/9.03/8.46/7.64 | **PASS（自动）**；真机明暗观感未验（合理） | 令牌与对比度成立；暗色未改；真机观感待老板。 |
| **C2** | 旧耳机图标 + LaunchScreen 纸底 + Info/pbxproj（IPA 包内） | 源 `AppIcon.png` 1024×1024、RGB（无 alpha），sha256 `46e9f5e5…` 与旧版 `ios/…/AppIcon.png` **完全相同**；IPA 内 `AppIcon60x60@2x.png`、`AppIcon76x76@2x~ipad.png`、`Assets.car`；`Info.plist`：2.5.1 (3)、`UILaunchStoryboardName(+~ipad)=LaunchScreen`、无 `UILaunchScreen`；`LaunchScreen.storyboardc` 在包内；NIB 含 `LaunchPaper`、无 `imageView`；G30 本机 PASS；`check_pbxproj_v3.py` 132 对象/3 target | **PASS（静态/包内）**；真机图标与 0–2s 无闪未验（合理） | LaunchScreen 纯纸底是 P3-A 的既定调整（旧 U02 有 150pt 耳机标），已在计划 §6/指南说明，不是漏图。 |
| **C3** | 三拍开屏 1.50s（+0.08 空拍）、跳过、冷启动一次、Reduce Motion 0.65s、固定浅色、首页不可点/不可读 | `SplashTimeline` 1.50 + `startDelay` 0.08；`SplashTimelineTests` 7/7（本机 1530 内）；`SplashView.swift` 时间轴/点击/Reduce Motion；`JZMusicApp.swift:57,64-66,114-124` `allowsHitTesting` + AX 折叠 + forceLight + 启动闸；`SplashUITests.swift` 3 条（HOLD+点击、冷启动 `/player` 深链等开屏、SKIP）；run85 该套件 1/2（失败项是旧「不可读」断言）；探针 run3 称 3/3；run86 待 | **PASS（单测+探针）**；**未验（run86 + 真机 0–2s 录屏 / Reduce Motion / 回前台 / VoiceOver，合理）** | 「不可读」只有代码层 `accessibilityHidden`+整树 AX 折叠；XCUITest 只验 `isHittable==false`；真机 VoiceOver **未验**——指南/FR-TRACE 已如实写，但 `SplashUITests.swift:9` 顶部注释仍说「tab.discover 找不到即代表不可读」，与同文件 37–40 行自相矛盾（见 R11）。无 v3 开屏截图/逐帧录屏；`03-开屏.png` 只有旧版。 |
| **C4** | TabBar：58 纸底/顶线/安全区、胶囊、仅选中出字、实心+弹、角标、触觉、标识/trait | `JZTabBar.swift`；`AppTab.swift`（house/heart/waveform/arrow.down.circle/gearshape 及实心）；`RootShellView.swift:86-87` `badgeCount: downloads.activeCount`；`DownloadModel.activeCount` 改 `status.isActive`；`AppContainer.startDownloadTasks` 启动订阅（幂等）；`JZMusicHelperUITests` run85 1/1（五 Tab 可达）；build2 `about.png` 可见底栏选中胶囊、下载角标 1、Mini 4 键；run86 待 | **PASS（代码+run85 五 Tab）**；**未验（run86 + 真机观感/触觉/角标，合理）** | 角标/`isSelected`/完整 label **没有专门 UI 断言**（仅代码+截图间接）；FR-TRACE 已登记「无专门 badge UI 用例」。 |
| **C5** | 按压/亮带/触觉/Reduce Motion | `PressTiming`（0.95/0.78/0.16；Tab 0.93/0.70；subtle 0.985/0.92）；`JZRowButton` 亮带 **`Palette.primaryText`**（旧版 `Color.primary`；非朱砂）18%、52%→100%/0.16s、0.17s 淡出、延迟 0.30s；`delaysAction` 只给点歌/开页（`DownloadRow.swift:74-76`）；`Haptics` 定义 11 种、实际调用 6 种（Tab/收藏/播放暂停/切歌/模式/歌词跳句/进度刻度/Mini）；Player `panelSwap`/下滑回弹/快捷心跳/模式播放键/Favorite/Control/Lyrics/Mini/Tab/Row/开屏 Reduce Motion 均 gate（逐处 grep+读代码）；`VisualPoliciesTests` 8 条；run85 相关 UI 通过；探针 2/3/4 相关回归 | **PASS（阶段 1 范围）**；**部分未验（真机亮带/触觉/Reduce Motion 走查，合理）**；**有偏差/漏项** | ① `jzPressSubtle` 全仓 **0 处使用**，C5 的「卡片 subtle」未落（R10）；② 约 **112 处 `.buttonStyle(.plain)`** 无按压，指南第 17 行却写「按钮按下去…」未加限定（R8）；③ 跨行快速连点会执行两次（R5）；④ 触觉 6/11 已在指南/FR-TRACE P8 如实降级，但 S1 索引 §5 仍把「刷新/识曲触觉」列进「只能真机验」（R8）。 |
| **C6** | MiniPlayer：浮卡/4 键含上一首/底部进度/解析中 spinner/标识 | `MiniPlayerBar.swift`（56/圆角 12/左右 8/底部 2pt/4 键/`player.mini*` 含新 `player.mini.prev`/解析中 `ProgressView`/助眠隐藏由 `RootShellView:250-252`）；`FavoritesUITests` 迷你收藏同步；`SystemSurfaceUITests` 迷你播放键状态（label=暂停，非点击）；`SleepUITests` 隐藏/恢复；build2 `about.png` 实拍 4 键 + 进度线；run85 相关套件通过；run86 待 | **PASS（代码+部分用例/截图）**；**未验（上一首/下一首/解析中/真机，缺口）** | **C6 的 UI 用例口径没有完全兑现**：全 UITests 无任何地方点 `player.mini.prev` / `player.mini.next`（grep 仅 `player.mini`、`.favorite`、`.toggle`；`player.prev/next` 是播放页内的）；解析中 spinner 也无用例。计划 C6 的「切歌、上一首」目前只是代码+视觉，不是实测。 |
| **C7** | 播放页封面：深色/封面/双击+提示/4 快捷/事实胶囊/自绘进度/白 64/下滑/失败+解析中/保留标识 | `PlayerScreen/CoverPane/ProgressPane/ControlPane/QuickActionsRow/PlayerTopBar/PlayerBackdrop/PlayerStyle` 代码；`PlayerUITests` run85 5/5（面板、双击封面进歌词、进度、偏移、字号）；`DiscoverUITests` 失败/队列/标题等；全部 `player.*` 标识逐项 grep 存在；build2 对照图（封面无图→纯暗）；run86 待 | **PASS（代码+run85 模拟器）**；**未验（run86 + 真机手势/触觉/录屏，合理）** | ① **真实封面/模糊背景/阴影无任何截图证据**：build2 截图和 run86 的 `JZ_DEMO` 曲目 `coverURL=nil`，播放页是纯黑占位；封面加载/模糊 46/0.85/三停/22 圆角阴影只有真机带封面的歌才能验（索引 §1.4 已注明，但 C7 不能写成已验）。② 下滑收起无 UI 用例；③ **缓冲段漏项**：旧 `NowPlayingView.swift:976-990` 有 0.20 轨 + 0.34 缓冲 + 12 圆点，新 `ProgressPane.swift:55-66` 只有轨/已播/圆点，C7/FR-TRACE 未登记（R10）。④ 封面实际大小（≈287）与默认上限 290 的实测对照仅 build2 图；run86 未回填。 |
| **C8** | 歌词：居中/当前三档/其他 17+55%/逐字 30fps/140ms/偏移 ±200 夹 ±2000/点行/4s 回位/字号同步/偏移文本/标识 | `LyricsPane/LyricsList/LyricLineRow`；`MotionPolicies`（30fps/140ms/4s/±200/±2000）；`PlayerModel` 偏移 clamp ±2000；`PlayerUITests` run85 5/5（点行 seek/回到当前、±/归零、字号同步）；build2 对照图（居中/55%/meta/偏移 0ms）；run86 待 | **PASS（代码+run85 模拟器）**；**未验（run86 + 真机逐字/4s 回位/触觉，合理）** | 4s 自动回位、逐字 30fps、按歌记忆、±2000 夹取**没有直接 UI/单测断言**（仅常量单测 + UI 点一次 ±/归零）；索引/指南已写「真机逐字/4s 待看」；另：暂停时改偏移，逐字颜色可能不刷新（`LyricLineRow.swift:44-50` 的 TimelineView paused；边缘，未验）。 |
| **C9** | 收藏/最近/搜索行封面 52+平台胶囊；下载行 48；行高 72；亮带；大标题 34 | `SongRow.swift`（52/8/72/平台胶囊/亮带；`SearchResultRow` 复用 `SongRow`）；`DownloadRow.swift`（48/8、主行 52+状态 20≈72、无平台胶囊）；`DiscoverScreen/Favorites/Recent/Recognize/Settings/About/DownloadHeader` 的 `Typography.pageTitle`；run85 相关套件通过（Discover 36/37、Downloads 5/8、Import 3/5 等，8 败已归因）；build2 `01-launch`/`netease-hot-search`/`about` 截图可见行/大标题；run86 待 | **PASS（代码+run85 用例/部分截图）**；**未验（收藏/搜索/下载行专项截图和真机，合理）** | ① 索引 §5 自认收藏行/搜索行/下载行/设置页/底栏特写无自动截图；run86 也不会补成完整明/暗矩阵（阶段 2 `UIAlignShots`）。② **下载行命中区缺陷**（R4）：底部约 20pt 状态条与编辑态左侧勾选圈不是按钮，点它们没反应；`downloads.row` 只包主行 52pt；指南「点下载行」未限定。③ 下载行不加平台胶囊、无 5 态文件点，已在计划 §6/FR-TRACE 登记。 |
| **C10** | UI 调参：入口/三模式/实时/保存/导出/恢复/正式包不编译 | `Package.swift:20,27` 两处 define；`PlayerTopBar.swift:69-89` 入口在 `#if`；`PlayerScreen.swift:67-75` 面板在 `#if`；`TuningStore` 读写盘 `#if`、正式态 `isEnabled=false`；`TuningUITests`（测试包全流程；正式包分支在 21–29）；G31 本机 PASS（28+28）；IPA 二进制含长串 `UI 调参 · 测试版`/`ui-tuning.json`/`双击封面看歌词`；探针 run2/3 称 TuningUITests 过（run4 **不含** Tuning）；run86 待 | **未验（build3 端到端待 run86；探针 2/3 已过）**；**未验（正式包隔离，合理后补）** | ① 新收口表 §1.4.1 写「probe2/3/4 `TuningUITests` 过」**不实**：run4 只跑 Downloads+ImportMetadata 13 条（commit 390a4685 与索引 §1.2 均如此）；build3 的 `TuningUITests`（含新正式包分支）从未在探针里跑过，run86 是第一次（R2）。② 正式包分支会在测试包入口缺失时误绿（R2）。③ 正式包**未实际构建**；`UITuningFilePersistence` 仍编译且在 `AppContainer` 无条件实例化，指南/计划的「读写盘全部不编译」不成立（R7）；G31 只做静态。④ 导出 JSON 无测试；「点选元素」字面未实现（实现是分组滑块，R10）。⑤ 二进制短串（如 `封面圆角`）走 Swift 小字符串内联，raw search 查不到，不能拿「串不在」当入口缺失证据；入口存在需靠 run86 tuning 截图/UI 证明。 |
| **C11** | 回归：1530 逻辑、28 闸+28 考、旧线未动、UI 119 条 | 本机复跑：`run_all.py` **28 闸+28 考全绿（120.7s）**；`check_pbxproj_v3.py` 通过（132 对象/3 target）；WSL `swift test --package-path ios-v3/Packages/JZCoreKit` → **1530/0**；`ios/` 对我冻结基线 diff 仅 `ios/FROZEN.md`；`JZCoreKit/Sources/JZCore` 源码仅 4 个允许文件、`JZMusicAdapters` 整包零改动、`JZDomain` 零改动；run85 全量 118/8；探针 run4 API=success；run86 gates/logic/ipa=success（API），**simulator 19:07 仍 in_progress** | **未验（合理：run86 进行中；自动/边界部分 PASS）** | 不能写「UI 全量通过」。run85 的 8 败均已可在 UI 层归因；build3 的修复由探针 2/3/4 覆盖大部分，**`DiscoverUITests` B 站第 5 行修法与 `SettingsUITests` 2.5.1 (3) 只在 run86 验**。另：logic 首次因 `HeartbeatEngineTests.testFallbackListOrderKeepsNoticeAndDoesNotAdoptSeed` 4s 等待抖动失败后 rerun 通过；索引说「wait 加到 10s 进后续包」，但 build3 里仍是 4s（`HeartbeatEngineTests.swift:1120,1131`，helper 默认 4000ms），该 flake 未在 build3 修（R3）。 |
| **C12** | 交付：测试包+指南+证据+旧/新对照；真机未验如实 | IPA 5,789,927 B / sha256 `6e1b3e45…489c3e`（与指南一致）；指南含安装/测试/调参/读数流程；S1 索引/审查/收口表；对照 4 张（build2）；build2 截图 65 张+7 日志；真机未验在各处如实列；run86 build3 截图/日志/CI JSON 未回填；`simulator/` 目录尚不存在 | **未验（部分；run86 回填 + 真机，合理）** | 作为「给老板去测」的包：安装方式/测试清单/调参说明/对照已有；作为「交付证据」：build3 截图、开屏/调参截图、明暗矩阵、真机截图/录屏、调参 JSON 都未齐（索引 §5 已披露）。`compare-stage1/03-开屏.png` 只有旧版；`ipa/` 同时有 r85 作废包与 r86 包，老板需按指南选 build 3（见 §4 坑）。 |

**C1–C12 小结**：无整项 FAIL；C11/C12 因 run86 未完成「未验」；C3/C6/C10 是「部分已验/部分未验」；C5/C7/C8/C9 有非阻断缺陷或覆盖缺口；C1/C2/C4 自动/代码证据较实。**结论只能是「有条件可交付」。**

---

## 2 发现清单（按严重度；含虚报/漏项/越界/回归）

### 2.1 交付条件 / 高优先

**R1【阻断（条件）】run #86 全量 119 条 UI 未完成，C11/C12 不能通过**
- 证据：GitHub API 查询 `50613681050`：`head_sha=89759f93…`，`status=in_progress`（19:03、19:07 两次查询）；`gates`（10:31–10:34Z）、`logic`（10:35–10:38Z）、`ipa`（10:38–10:44Z）success；`simulator` 10:38:43Z（18:38 本地）开始，尚无 conclusion。本地 `evidence/v3-UI-S1/ci/run.json` 仍是 **run85**（`run_number=85`、failure、head `0fb8ecfe`）；`simulator/` 不存在；`ipa/…r86…` 已有。
- 影响：run85 的 118/8 不能代表 build3；build3 只有探针子集（run4 13 条 Downloads/Import、run3 17 条含 Splash/Tuning）与静态/包内/单测证据；`DiscoverUITests.testBilibiliUnresolvedSeedKeepsRowAndMessage` 的 `reveal` 修法与 `SettingsUITests` 版本 (3) 只有 run86 能验；C11 明确要求 119/0/0。
- 建议：等 run86 完成；绿则回填，红则先区分产品回归 vs 用例预期，修后重跑；**回填前不得写「通过」/「已交付」**。

**R2【高】build3 的 `TuningUITests` 端到端没有独立证据，且正式包分支会「误绿」；新收口表还把 run4 写成跑过 Tuning**
- 证据：
  - `evidence/v3-UI-S1/S1-EVIDENCE-INDEX.md:70`（1589781f 新增）写「probe2/3/4 `TuningUITests` 过」；但 run4（`390a4685`）commit 与索引 §1.2 均写明只跑 Downloads+ImportMetadata 13 条；run4 不含 Tuning。`6cf99189`（17:11）加入正式包分支；probe run3 的 `3f85e280`（17:44）**不是** `6cf99189` 的后代（`git merge-base --is-ancestor` 退出 1），即 probe3 仍是无正式包分支的旧测试；build3 的 `TuningUITests` 只会在 run86 首次跑。
  - `TuningUITests.swift:21-29`：若 `player.tuning` 8 秒内不出现，就直接走「正式包」分支，断言无面板/保存/导出后 `return`。**在测试包里若入口/按钮坏掉，这条用例会假绿**，C11「0 failed」不能证明调参可用。
  - 测试分支会在 `attachScreen("UI调参-封面/歌词/全局")` 产出三张附件；正式包分支不产出。CI workflow `ios-v3.yml:273-281,370-375` 会把它们导出为 `tuning/{cover,lyrics,chrome}.png`。
- 影响：新收口表营造了「Tuning 已被 probe4 证明」的印象；若 run86 的 TuningUITests 误走正式包分支，C10 仍无端到端证据却显示绿。
- 建议：run86 回填必须同时给出 `tuning/{cover,lyrics,chrome}.png`（或日志显示测试分支断言通过）；给 `TuningUITests` 增加「测试包/正式包」的显式区分（如 CI 传 `JZ_EXPECT_TUNING=1/0`，测试包断言入口存在，正式包才走隔离断言；或测试包单独加一条必过入口用例）；正式包另行构建验证。R2 与 R7 一起在正式包前收口。

**R3【中】build3 的 1530 逻辑「全绿」依赖 rerun；已知 4s 抖动未修进 build3**
- 证据：`HeartbeatEngineTests.swift:1120,1131` 的 `waitForUpcoming(2)` 默认 `timeoutMs=4_000`（helper 在同一文件）；run86 logic 首次因此超时失败、rerun 通过（索引 §1.0 自述）；索引称「把 wait 加到 10s 进后续包」，但 `git diff 89759f93..HEAD -- ios-v3` 为空，build3 仍是 4s。
- 影响：C11 的「1530/0」在慢机/冷缓存下可能再现；不指向产品回归，但影响后续正式包/CI 可信度。
- 建议：把 10s（或更稳的等待）提交进下一包；在索引写清「run86 logic 为 rerun 通过，build3 未含 10s 修」。

### 2.2 产品 / 交互缺陷（非阻断，应在阶段 2/正式包前修）

**R4【中】下载行只有主行 52pt 可点/可选；底部状态条与编辑勾选圈是「死区」**
- 证据：`DownloadRow.swift:47-70`：`JZRowButton` 只包 `rowContent`（52pt 主行）；`statusLine` 是兄弟（约 20pt）；编辑态 `Image`（`downloads.row.select`）是兄弟；外层 `VStack`/`HStack` 无 tap。旧版 `DownloadsTabView.swift:1206-1232` 的已完成行是**整行 Button**（含 72pt 的 DownloadRow 与勾选图标）；`activeRow`/`failedRow` 也整行 `onTapGesture`（:1270-1309）。
- 影响：点歌名/封面能起播，但点「已完成 · 320k · x MB」状态条没反应；编辑态点左侧圆圈/对勾没反应，只能点主行中间；与指南「点下载行」/C9「整行」预期不一致，老板容易误报「下载行点不动」。现有 UI 用例只 `first.tap()` 点按钮中心，测不到。
- 建议：让整行（含状态条、勾选圈）共享同一个 tap 处理；编辑/重试/重下保持立即，已完成非编辑行保持 0.30s 延迟；`downloads.row.redownload` 保持独立按钮（避免嵌套冲突）；补一条点状态条/勾选圈的 UI 用例；至少先写进指南「点主行/标题区」。

**R5【中】`JZRowButton` 跨行快速连点会执行两次，和旧版全局取消不一致**
- 证据：`RowButton.swift:20,72-117`：`actionTask` 是每个视图实例的 `@State`，只在**同一行**再次点击时取消；注释第 6 行却写「连点只执行最后一次」。旧版 `AppRouter.swift:119-133` 的 `RowTap` 是 `static var pending`，任何新行点击会取消上一行。无跨行连点用例。
- 影响：0.30s 窗口内先点 A 再点 B，A/B 两个 `action()` 都会在各自延迟后执行（先起播 A，再被 B 覆盖；阶段 2 自动开页后可能连开/闪一下）。与旧版手感不一致，注释与事实不符。
- 建议：把 pending 提到 JZUI 的 `@MainActor` 单例/actor（只保留最后一个行点击）；补一条「快速点两行 → 只播第二首」的 UI 或模型测试。阶段 2 接 P6 前更应修。

**R6【中】调参「恢复默认」三组一起清空并立即写盘；指南措辞容易让老板误以为只重置当前模式**
- 证据：`TuningStore.swift:109-112` `resetAll()` 重置 `player+lyrics+chrome` 后 `saveNow()`；`PlayerTuningOverlay.swift:250-260` 按钮直接调用，无确认/撤销；`v3-UI-test-guide.md:54` 写「恢复默认回到旧版实际默认值」，:64 写「只影响当前全部；单项可手动拖回」——「当前全部」歧义，实际是三组全部。`TuningUITests` 只做最后清理，不测误触。
- 影响：老板可能调完封面/歌词/全局后，在某个模式点「恢复默认」想对比，结果把三组全清且已落盘覆盖；调参成果丢失、需重调。
- 建议：改成按当前模式重置（或二次确认/撤销），至少把指南写清「恢复默认 = 封面/歌词/全局三组全部回到默认并立即保存，建议先导出 JSON」；「完成」前自动保存 0.35s，误触即覆盖。

**R7【中】正式包隔离只做到「入口不编译 + 不调用读写」；指南/计划的「读写盘全部不编译」不成立，且正式包未实际构建**
- 证据：
  - `UITuningFilePersistence.swift:4-7` 自述「本文件仍编译但无副作用」；其 `init` 拼 `ui-tuning.json`（:16），`load/save` 代码仍在；`AppContainer.swift:370-372` **无条件** `UITuningFilePersistence()` + `UITuningStore(...)`；`TuningPanel`/`TuningSections`（`PlayerTuningOverlay.swift:100` 等）与 `FailureCopy.tuning*` 不在 `#if JZ_UI_TUNING` 内。
  - `v3-UI-test-guide.md:98` 写「调参入口/面板/读写盘全部不编译（G31 闸）」；`v3-UI-plan.md:19` 写「调参入口与读写盘不编译」——与事实不符；真实保证是「入口不编译、load/save 调用被 `#if` 排除、运行时无 I/O」（G31 的 4 个 `#if` 检查 + `TuningStore` 逻辑成立）。
  - 正式包没有构建/运行证据；G31 只静态扫 `JZMusicUI/Package.swift`、入口/面板、`TuningStore`；不检查 App 层的 persistence 实例化，也不检查 `TuningPanel`/`TuningSections`。
  - 阶段 2 F1（`v3-UI-phase2-plan.md:44`）写「正式包无调参入口/无 `ui-tuning.json` 读写（IPA 字符串/包内核验）」：按当前结构，正式 IPA 仍会编进 `UITuningFilePersistence` 并被实例化，`ui-tuning.json` 字面量很可能仍在包里；用「字符串不存在」当验收会误报。
  - `TuningUITests` 正式分支只验 UI 不存在，不验文件不读/不写；它也无法区分「测试包入口坏」与「正式包」（R2）。
- 影响：正式包目标「调参入口与读写盘全不编译」目前是**口径超前**，不是已达成事实；按字符串验收会失败。
- 建议：二选一——① 把 `UITuningFilePersistence`（以及 `TuningPanel`/`TuningSections`/`FailureCopy.tuning*`）整体用 `JZ_UI_TUNING` 隔离，或由 JZUI 侧提供正式态恒 nil 的工厂，App 不再无条件构造；② 明确口径为「入口不编译、不读/不写盘、不显示面板」，把 guide/plan/F1 改成检查调用与入口（并允许 `ui-tuning.json` 字面量存在）。无论哪种，正式包都要实际构建并跑一次 `TuningUITests` 正式分支。

### 2.3 文档 / 证据 / 覆盖（建议随 run86 回填一起改）

**R8【中】多处「已完成/已交付」口径超前或互斥（含 1589781f 新收口表）**
- `S1-EVIDENCE-INDEX.md:70`（§1.4.1）：**「probe2/3/4 TuningUITests 过」不实**——run4 没跑 Tuning（同索引 §1.2 与 commit 390a4685 可证）；索引称只有 run2/3 在 build3 之前的旧探针里过（run2/3 日志未归档，仅 run1 日志本地有）。
- `S1-EVIDENCE-INDEX.md:78`（§1.4.1 ⑩）：「phase2 状态更新」「S1 索引区分 build2/build3」不实/只做了一半：`v3-UI-phase2-plan.md:3` 仍写「**阶段 1 测试包已交付**」、:12 仍写「UI 回归绿（118 条）」；`S1 索引` 的 :96 仍 `CFBundleVersion=2`、:113 仍 SplashUITests(2)、:121 仍 UI 118 条、:87 仍「03-开屏未产出」（实际有旧版单图）。
- `S1-EVIDENCE-INDEX.md:128`（§5）：把「**刷新/识曲**」触觉列进「只能真机验」——这两项阶段 1 **没接**（指南:17、FR-TRACE P8:591 都说阶段 2）；这是把「未实现」写成了「只差真机」。
- `v3-UI-test-guide.md:17`：「按钮按下去缩到 0.95、压暗到 0.78…」没有限定；实际只有 22 处 `.jzPress`，**112 处 `.buttonStyle(.plain)` 不动**（FR-TRACE:604,657 自己承认）。老板按设置/发现/弹层按钮会看不到按压。
- `v3-UI-test-guide.md:98` / `v3-UI-plan.md:19`：「读写盘全部不编译」不实（R7）。
- `FR-TRACE.md:586` P3 仍 `SplashUITests`（2）（实际 3）；:597 P14 仍 build 2；:604 U18 仍把 Player `panelSwap`/下滑回弹列为「阶段 2 待做」（实际已 gate，同文 :630 又写已 gate）；:620 证据仍 `ci/run.json（#85）`；:654 仍「UI 全量 118 条进行中」。
- `docs/dev/v3-UI-plan.md` 状态行仍停在 17:18/build 2/「待 run85」；`phase2` 状态行仍 16:40 草案；`S1 索引` 头仍 18:35（当前 19:07）。
- 影响：老板/下一任 Agent 会以为 Tuning 已被 run4 验证、阶段 1 已交付、Phase 2 状态已更新、刷新/识曲有触觉、所有按钮都有按压；与事实冲突。
- 建议：run86 回填时统一改：删掉「probe4 Tuning」、phase2 改「待 run86+裁判」与 119、S1 索引 §2/§4/§5 改 build3/119/3 条/删刷新识曲、指南按压加「核心组件已接；其余阶段 2」、读写盘改「不调用」、FR-TRACE 同步计数/U18/证据引用/构建号。

**R9【中】部分判据的「UI 用例」实际没有，别把「代码+截图」写成已测**
- C6：`player.mini.prev`/`.next` 无任何点击用例；解析中 spinner 无；计划 C6 却写「UI 用例（收藏同步、切歌、上一首、进入播放页）」。
- C10：导出 JSON 无测试；仅代码 + 正式分支「不存在」断言；`TuningUITests` 不测 auto-save 0.35s（只测保存/重开/重置）。
- C8：4s 自动回位、逐字 30fps、按歌记忆、±2000 夹取无直接断言；`PlayerUITests` 只 ± 一次/归零/字号/点行。
- C7：下滑收起无 UI 用例；C4：角标/`isSelected`/完整 label 无断言；C3：自然退场、Reduce Motion、回前台不重播无 UI 用例（只有单测/代码）。
- C9/C7：收藏/搜索/下载行专项截图、真实封面模糊背景无证据；`JZ_DEMO` 曲目无 `coverURL`，run86 也补不了真实封面。
- 影响：C3/C6/C7/C8/C10 的「已验」实际是「代码/部分用例/探针」；不影响老板真机测试，但验收表不能按「测试已覆盖」写。
- 建议：阶段 2 按需补最关键的（mini prev/next、4s 回位、导出、角标）；其余保留为老板真机清单；回填时在 C 表逐项写清「已测/未测」，不要用「相关 UI 用例绿」概括。

**R10【低】实现偏差/小漏项**
- C10「点选元素 + 滑块」：实际是分组滑块（封面/歌词/全局三块 + section），没有「点页面元素选中」的交互；指南描述与实现一致（三块/滑块），但与 C10 字面不一致，建议改 C10 或补元素选择。
- C5「卡片 `.jzPressSubtle` 0.985/0.92」：样式定义存在（`ButtonStyles.swift:26-28`），全仓 **0 次使用**；卡片/小按钮实际走 `.plain`（112 处）或根 `.jzPress`。
- U42 缓冲段：旧 `NowPlayingView.swift:976-990` 的 0.34 缓冲未落（`ProgressPane.swift:55-66` 无缓冲）；C7/FR-TRACE 未登记，建议阶段 2 补或降级登记。
- `S1 索引` §3「FailureCopy 只加调参 2 条」：实际 2 个错误常量 + 1 个成功函数（`tuningEncodeFailed`/`tuningSaveFailed`/`tuningSaved`），只是文案口径；建议写成「2 错 + 1 成功」。
- Haptics `prepare()` 仅在 `PlayerScreen.task`（`PlayerScreen.swift:62`）；冷启动先点 Tab/收藏时未预热（旧版有 3 处 prepare），手感可能略迟；低。

**R11【低】过时注释/未用令牌**
- `RowButton.swift:5`「主色 18%」与 `VisualPolicies.swift:6`「18% 主色」：实际 `Palette.primaryText`（旧版 `Color.primary`）；代码/指南/FR-TRACE 已改为主文字色，注释未改。
- `DesignTokens.swift:60` `playerArtist = 18` 为旧值、全仓未用（播放页已走 `PlayerVisualTuning.artistFontSize=20`）；留着会被误当默认。
- `SplashUITests.swift:9` 顶部注释「tab.discover 找不到即代表不可读」与同文件 37–40 行及实际测试相反；应改为「模拟器只验不可点」。
- `S1 索引` §1.4 说 `03-开屏.png` 未产出，实际存在旧版单图（无 v3 侧）；措辞宜改为「v3 侧未产出」。

**R12【低】证据完整性/边界登记**
- 探针仅 `ci/probe-run1.log` 归档；run2/3/4 只有索引计数；run4 我用 GitHub API 核到 `success`（job `ui-probe`），但 13 条计数与 run2/3 的 33/3、15/2 未从日志独立核（run4 日志接口 403，已停止不重试）。建议归档 run2–4 的 CI 日志或 run.json。
- `S1 索引` §3「小改但需登记」缺 **App 层 `launchGate` 改动**：`AppContainer.markLaunchReady()` → `noteLaunchTasksFinished()`+`noteSplashFinished()`，`JZMusicApp` 冷启动 Intent/深链现在最多等开屏 1.58s；这是系统路由时序变化（虽为 P3/C3 所必需、旧版 waitForSplash 同款、计划 §6/FR-TRACE 已写），应补进「小改登记」并标注影响面。
- `ci/run.json`/`jobs.json` 是 run85；run86 的 JSON 未回填（索引已说待抓取，回填时替换/另存 `run86.json`）。
- 审查开始时工作区有 `RecognizeModel.swift` 的未提交 P6 改动（后来清理）；不属 89759f93，但当时本机跑闸/测试是在该瞬态树上（JZCoreKit 不受影响，gates 仍全绿）。回填/重跑务必确认不带入阶段 2 代码。

---

## 3 越界 / 虚报 / 漏项 / 回归对账

### 3.1 三张单子（边界）—— 未发现越界

- **允许改 / 实际改动**：`JZCoreKit/Sources/JZCore` 只 4 个文件（`AppearancePolicies`、新增 `VisualPolicies`/`SplashTimeline`、`FailureCopy` 加 3 个调参文案）；`JZMusicUI` 的 JZUI/JZFeatures 展示层；App 资源/Info/Version/`AppContainer`/`JZMusicApp`/`UITuningFilePersistence`/pbxproj；`Package.swift` 两处 define；UITests/工具/文档/证据。
- **不许动 / 未动**：`ios/` 自冻结基线 `ffb6ffb3` 仅新增 `ios/FROZEN.md`（允许项），产品文件零改；`JZMusicAdapters` 整包（JZAudio/JZNetwork/JZPlatform）**零改动**；`JZCoreKit/Sources/JZDomain` **零改动**；无底层播放/搜索/下载/迁移/存储/系统路由算法或业务改动（系统路由时序变化见下第 4 项）；旧错误文案未回退（`FailureCopy` 只加调参文案）；数据格式/设置键未改；未动 `ios/` 旧线。
- **边界内的非纯 UI 改动（均已登记/应登记）**：
  1. `PlayerModel` 歌词偏移夹 ±5000→±2000（`MotionPolicies` 单一源；C8 要求）；
  2. `DownloadModel.activeCount` 纯投影（`status.isActive`；C4 角标）；
  3. `AppContainer.startDownloadTasks` 加 `await downloads.start()`（幂等；C4 启动角标）；
  4. **`launchGate` 改为「启动任务 + 开屏结束」双条件**（App 层系统路由时序；计划 §6/FR-TRACE 已写，S1 索引 §3 小改登记漏列——R12）；
  5. `FailureCopy` 3 个符号（索引写 2 条，R10）；
  6. `UITuningFilePersistence` 无条件编译/实例化（R7）。
- **结论**：越界 **PASS**；没有发现改底层逻辑、动 `ios/` 产品文件、丢 v3 功能/5 Tab、或阶段 2 项被写进阶段 1 代码完成。

### 3.2 虚报 / 口径超前（逐条）

1. `S1 索引:70`「probe2/3/4 TuningUITests 过」→ **假**（run4 无 Tuning；R2）。
2. `phase2-plan:3,12`「阶段 1 测试包已交付」「UI 回归绿 118 条」→ **超前/过期**（run86 未完成、裁判未出、实际 119 条；R8）。
3. `S1 索引:78`「phase2 状态更新、S1 索引区分 build2/build3」→ **只做一半**（:96/:113/:121 仍 build2/118/2 条；R8）。
4. `S1 索引:128` 把刷新/识曲触觉列进「只能真机验」→ **把未实现写成只差真机**（R8）。
5. `v3-UI-test-guide.md:17` 泛指「按钮按下去…」→ **过宽**（22 处 vs 112 `.plain`；R8）。
6. `v3-UI-test-guide.md:98`/`v3-UI-plan.md:19`「读写盘全部不编译」→ **不实**（persistence 仍编译/实例化；R7）。
7. `v3-UI-plan.md` C6「UI 用例（切歌、上一首）」→ **无对应测试**（R9）。
8. `v3-UI-plan.md` C5「卡片 `.jzPressSubtle`」→ **0 处使用**（R10）。
9. `v3-UI-plan.md` C10「点选元素」→ **未按字面落**（分组滑块；R10）。
10. `FR-TRACE:586` SplashUITests 2 / :597 build2 / :604 U18 仍待做 / :620 #85 / :654 118 → **过期/自相矛盾**（R8）。
11. `S1 索引:87`「03-开屏未产出」→ 有旧版单图，仅 v3 侧未产出（R11，轻微）。
12. 真机未验项在指南/索引/FR-TRACE 总体**如实**；「开屏不可读」写作「代码保证 + VoiceOver 待验」，基本如实（建议把「保证」改「代码按…实现」；R11）。
13. P7/P6 没有虚报：代码只有 `CoverPane.swift:98` 与 `LyricsPane.swift:64` 两处 `count:2`；FR-TRACE P7/P12/指南 §5/计划 §6 均如实写「双击歌词区/黑底阶段 2」；P6 未做、指南/FR-TRACE 均写阶段 2。

### 3.3 漏项 / 未落项（多数已如实降级；标 * 的未登记）

- 已如实登记为阶段 2：P6 自动开页；P7 双击歌词区/黑底；P8 其余 5 种触觉（刷新/识曲 4 拍/助眠/下载开始）、约 112 处 `.plain` 按压、Toast；P9 其余屏/详情/弹层/骨架封面；P11 搜索定位/Tab 保活/收藏定位高亮/滚动记忆；P12 收藏滚动记忆/定位高亮/Toast/换歌淡入；U51 收藏大标题「我的收藏」+96 头图；U63–U70 逐屏视觉/危险色；iPad M8-S2；功能型 N01–N03。
- **未登记/登记不全***：U42 进度缓冲段（R10）；`jzPressSubtle` 无落点（R10）；C10「点选元素」（R10）；C6 mini prev/next 无用例（R9）；C10 导出无用例（R9）；C8 4s/逐字/夹取无用例（R9）；真实封面模糊背景无证据（C7/R9）；暗色开屏整窗浅色/声波颜色未验（`SplashView` 声波用动态 `Palette.accent`，靠 `forceLight`/窗口外观传播；无暗色开屏截图）；`Tuning` 正式包未构建（R7）。
- **漏项对老板测试的影响**：最大的是「真实封面/模糊背景」和「开屏逐帧/暗色」——所有模拟器播放页截图都是 demo 无封面；开屏只有旧版单图；这些**只能老板真机首测**（指南已让测，但证据上不能算已验）。

### 3.4 回归风险

1. **共享面改动大**：`Typography` 全 App 字号、`Palette`/根 tint、根 `.buttonStyle(.jzPress)`、`SongRow` 行高 44→72、`MiniPlayer`/`JZTabBar`/`DownloadRow` 重写 → 必须全量 UI；run85 118/8 已暴露 Downloads/Import/Discover/Splash/Tuning 问题；build3 靠探针子集恢复，**run86 全量仍是关键回归门**。风险：中；待 run86。
2. **下载行命中区**（R4）：新回归（旧版整行可点/可选）；主流程可用，但点状态条/勾选圈无反应。风险：中。
3. **跨行连点**（R5）：旧版全局取消 → 新版两次执行；低频但真实；阶段 2 自动开页会放大。风险：中。
4. **根按压样式残留**：左滑三按钮已显式 `.automatic`（probe4 过）；但长按 `contextMenu`（收藏/搜索行下载菜单、下载行编辑/对齐）没有 UI 用例，根样式/长按是否误触发按钮动作**真机未验**；风险：中低。
5. **冷启动路由闸**：Intent/深链要等开屏；probe3 测了 `/player` 深链；但 M8-S1 其它冷启动 Intent（`playFavorites`/`openDownloads`/`search`）现在也会等到开屏结束；属于预期时序变化，需老板顺手确认（指南 §4.1）；风险：低。
6. **真实封面/模糊背景/暗色开屏/调参 Release 行为**：未验；风险：中（首测才暴露，不阻断测试包）。
7. **Heartbeat 4s flake**（R3）：后续 CI/正式包可能再红；风险：低。
8. **正式包隔离**（R7）：若按「字符串检查」验收会失败；若维持现状，运行时不读写但二进制仍带 persistence；风险：中（正式包前必办）。

### 3.5 P1–P14 / 16 条非 A 默认对账

| 口径 | 阶段 1 实际 | 判定 |
|---|---|---|
| P1 A 浅色纸墨朱砂 | 令牌/对比度/AccentColor/根 tint 已落；暗色未改 | 已落（真机观感未验） |
| P2 A 播放页深色沉浸 | 代码/模拟器/对照已落；真实封面模糊背景未验 | 已落（真封面未验） |
| P3 A 三拍开屏 | 时间轴/单测/代码/probe3；LaunchScreen 纯纸底按 P3-A 调整；真机逐帧/暗色/VoiceOver 未验 | 已落（真机未验） |
| P4 A 旧耳机图标 | 源图标与旧版同 hash；IPA 在包内 | 已落（真机桌面未验） |
| P5 A 系统字体+语义字号+动态字体 | 令牌/TuningFont；AX5/其余屏阶段 2 | 部分（如实） |
| P6 A 点行自动开页 | **未做**；指南/FR-TRACE 均写阶段 2 | 未做（如实） |
| P7 A 双击封面↔歌词 | 仅封面双击 + 顶栏/快捷/meta 回封面；歌词区/黑底阶段 2；FR-TRACE/指南已改 | 部分（如实） |
| P8 A 反馈/11 触觉 | 核心按压/亮带/6 触觉/动效；112 `.plain`/5 触觉/Toast 阶段 2；`jzPressSubtle` 未用；跨行连点缺陷 | 部分（大体如实；指南按压过宽） |
| P9 A 尺寸/字号/圆角 | 行 72/封面 52/圆角 22/歌手 20/进度 4/播放键 64/Tab 58/Mini 56 已落；其余屏阶段 2 | 部分（如实） |
| P10 C 歌词 | 居中/三档/55%/行距 3/逐字/±200/±2000/4s/字号同步 | 已落（真机逐字/4s 未验） |
| P11 A 纯前端小项 | Mini 上一首/解析中/30fps/4s/±200/行亮带已落；P6/定位/Tab 保活阶段 2；功能型不纳入 | 部分（如实） |
| P12 A 旧交互 | 下滑/4 快捷/4s/偏移/解析中已落；歌词双击/收藏滚动记忆/Toast/定位高亮阶段 2 | 部分（如实） |
| P13 A 原型/旧稿地位 | 旧稿标注/架构更正/FR 回填；K01–K12 保留 | 持续（文档已回填） |
| P14 A 排期/6 门 | 测试包+调参包+6 门定义+G30–G32；最终 6 门/全量/裁判阶段 2 | 部分（如实） |

**16 条非 A 默认**（我逐条核对清单，确为 16 条：U24/U30/U31/U35/U36/U45/U47/U49/U54/U58/U59/U60/U65/U66/U67/U71）：
- 保持/不纳入：U30/U35/U54 未纳入（未偷做）；U31 模块顺序未动；U49 歌手简化未动；U66 关于结构未动；U67 设置说明行保留；U71 错误文案保持（只加调参 3 文案）。
- 阶段 1 已落：U45（居中/55%/三档）；U65 仅大标题+主色（其余阶段 2）；U24 保留月亮、大标题 34（搜索胶囊视觉阶段 2）；U36 自动加载未改（搜索视觉阶段 2）。
- 阶段 2：U47（弹层形态）、U58/U59/U60（下载/编辑/导入/弹层视觉）。**没有把 16 条非 A 中属于阶段 2 的项写成阶段 1 完成**；唯一的越界式表述是 phase2 的「已交付」与索引里「刷新/识曲触觉已实现」的暗示（R8/R12），不是 P/U 拍板项本身。

---

## 4 老板测试/调参最可能踩的坑（Top 5 + 建议）

1. **调参「恢复默认」三组一起清空且立刻落盘，没有确认/撤销；指南「只影响当前全部」有歧义。**
   - 建议：调完先点「导出 JSON」/截图留底，再试「恢复默认」；把「恢复默认」当成「全部三组重置」；我建议阶段 2 改成按当前模式重置或加确认（R6）。另：面板 340/508 会挡下半屏；小屏机型可能盖住歌名/歌手，点右上 ▾ 收起再看整页；「完成」会保存并退出，之后仍可点滑杆图标重开。
2. **下载行不是整行都能点：底部状态条（约 20pt）和编辑态左侧勾选圈点不动；只有主行 52pt 是按钮。**
   - 建议：点歌名/封面/主行区域起播；编辑多选点行中间文字区，不要点圆圈；点「重新下载」小字可重下；长按出菜单。这个已在 R4 记录，建议阶段 2 扩全行命中区，并在回填时给指南加一句。
3. **按旧版肌肉记忆会以为「坏了」的两件事：双击歌词区/黑底不回封面；点歌行不会自动开播放页。**
   - 这是阶段 1 明确未做：回封面用顶栏「封面」/快捷「歌词·封面」/歌词 meta 行双击；点行只起播（0.3s 后），要自己点 MiniPlayer 进播放页（P6 阶段 2）。指南 §1/§5 已写，老板测试时按新行为走；文档不要再被改回「已落」。
4. **反馈不是全 App 都有：触觉只接 6/11（Tab/收藏/播放暂停/切歌/模式/歌词跳句/进度/迷你条），刷新/识曲/助眠/下载开始没有；约 112 处 `.plain` 按钮（设置、弹层、发现头图/播放全部/随机、收藏/下载 header 等）没有按压缩放/压暗；`.jzPressSubtle` 未用。**
   - 建议：按指南「核心组件已接、其余阶段 2」理解，不要在每个按钮上找旧版按压；若发现某个核心按钮没反馈，记下位置（比整体否定更有用）。回填时请把指南第 17 行的「按钮」改成「核心组件按钮」并列出这 6 种触觉。
5. **开屏「不可读」与暗色开屏只能真机验，模拟器绿不等于 VoiceOver 合格；真实封面/模糊背景同样只有真机才看得到。**
   - run86 的 SplashUITests 只验 `tab.discover.isHittable==false`（XCUITest 对 SwiftUI 隐藏树不敏感）；真机请开 VoiceOver 看开屏期间首页是否读不到；再切暗色录一遍 0–2s 开屏（确认整窗纸底、声波颜色、无黑/白闪）。播放页请用**带封面的真实歌曲**看模糊背景/22 圆角阴影（模拟器 demo 曲无封面，截图全是纯黑占位）。
   - 另两件小事：`ipa/` 里同时有 r85 作废包与 r86 包，认准 `JZ-Music-v2.5.1-89759f9-r86-ios-unsigned.ipa`（5,789,927 B，sha256 `6e1b3e45…489c3e`）；调参面板「导出 JSON」是系统分享，选「拷贝」或发文件均可，USB 拉 `Documents/ui-tuning.json` 也行。

---

## 5 必改项 / 可后补项

### 5.1 阻断测试包（唯一条件，见 §0）

- [ ] **run86 simulator 全量 119 条 UI 完成，0 failed / 0 skipped**；
- [ ] 回填 `ci/run86.json`、`ci/jobs86.json`、`simulator/`（含 `Executed 119 tests, with 0 failures`、`launch/splash.png`、`tuning/{cover,lyrics,chrome}.png`）；
- [ ] 证明 `TuningUITests` 实际走调参测试分支（三张 tuning 截图）；
- [ ] 若 run86 红：先区分产品回归 vs 用例预期，修后重跑，不能只改口径。

> 不把真机观感/触觉/开屏录屏/调参 JSON 列为交付前条件；它们是老板本轮要验的内容，保持「未验」。

### 5.2 正式包前必须收口（不阻断测试包）

- [ ] R2/R7：正式包实际构建 + 跑一次 `TuningUITests` 正式分支；修 `TuningUITests` 的误绿；按 §2.2 R7 二选一收口 `UITuningFilePersistence`/`TuningPanel` 编译隔离，统一 guide/plan/F1 口径（不要再写「读写盘全部不编译」，或真的隔离）。
- [ ] R8：统一文档/证据口径（phase2 不写已交付、S1 索引 build3/119/3 条、删「刷新/识曲触觉真机验」、指南按压限定、FR-TRACE 计数/U18/#85、S1 索引 §1.4.1 的 probe4 Tuning 假记录）。
- [ ] R3：把 Heartbeat wait 10s 修入下一包；在证据里注明 run86 logic 是 rerun 通过。
- [ ] R6：调参「恢复默认」改按模式/确认，或至少把指南写清三组全清 + 先导出。
- [ ] R4/R5：阶段 2 修下载行命中区、`JZRowButton` 全局 pending；补对应 UI 测试。
- [ ] R10/R11：清掉 `jzPressSubtle` 未用/进度缓冲段/`DesignTokens.playerArtist=18`/`RowButton`「主色」/`SplashUITests` 头注释；最后统一 `ui-tuning` 读数并入 `apply_ui_tuning.py` 流程（新工具不在本次目标内，未审）。
- [ ] R12：归档 probe2–4 日志/run JSON；把 launchGate 改动补进「小改登记」。

### 5.3 可后补（阶段 2 / 非必须）

- C6 mini prev/next/解析中 spinner 用例；C8 4s 回位/逐字/夹取断言；C7 下滑收起用例；C4 角标/`isSelected` 断言；C3 自然退场/Reduce Motion/回前台用例；C10 导出用例。
- C5 的其余按压（112 处 `.plain`）/其余 5 种触觉/Toast；P6/P7 余项/P9 其余屏/P12 余项；U51 收藏大标题+96 头图；真实封面模糊背景/暗色开屏/暗色播放页等真机证据。
- 长按 contextMenu 真机走查；进度条与下滑手势冲突真机走查；AX5/VoiceOver 全量。

---

## 6 独立核验记录

### 6.1 跑过的命令与结果（本机）

| 检查 | 命令/对象 | 结果 |
|---|---|---|
| Git 目标/HEAD | `git rev-parse 89759f93`；`git log` | 目标 `89759f934eee…`；审查时 HEAD `1589781f`；`git diff 89759f93..HEAD -- ios-v3` **空**；`-- ios-v3 tools .github` 仅新增 `tools/dev/apply_ui_tuning.py`（不在目标内） |
| 全量静态闸 | `py -3.14 tools/gates/run_all.py` | **28 闸 + 28 考全绿，56 项，120.7s**（G30/G31/G32 均 PASS） |
| pbxproj | `py -3.14 tools/ios/check_pbxproj_v3.py` | **通过：132 对象 / 3 target** |
| 逻辑测试 | WSL `/home/zhou/swift/usr/bin/swift test --package-path ios-v3/Packages/JZCoreKit` | **Executed 1530 tests, 0 failures**（27.862s） |
| 旧线冻结 | `git diff ffb6ffb3..89759f93 -- ios/` | 仅 `ios/FROZEN.md`（+11 行，允许）；产品旧线零改 |
| Domain/Adapters | `git diff 09ae8149..89759f93 -- ios-v3/Packages/JZMusicAdapters`；`JZCoreKit/Sources` | Adapters 整包零改；JZCoreKit/Sources 仅 4 个允许文件；JZDomain 零改 |
| UI 用例数 | 逐文件 `func test` 计数 | **119**（Discover 37 / Downloads 8 / Favorites 5 / Heartbeat 8 / Import 5 / JZMusicHelper 1 / Player 5 / Recognize 12 / SearchFocus 3 / Settings 11 / Sleep 12 / Splash 3 / SystemSurface 8 / Tuning 1） |
| run85 日志 | `evidence/v3-UI-S1/simulator-build2/build/v3-uitest.log` | **Executed 118 tests, with 8 failures**；8 条名称/断言与索引一致；pass 110 |
| run86 状态 | GitHub API `actions/runs/50613681050` 及 `/jobs`（19:03、19:07） | `in_progress`；gates/logic/ipa success；simulator 18:38:43 开始、无 conclusion；`head_sha=89759f93` |
| probe 历史 | GitHub API `runs?branch=probe/ui-stage1` | run1/2/3 failure、run4 success（`390a4685`）；仅 run1 日志本地归档；run4 日志 403（已停，不重试） |
| IPA 哈希 | `Get-FileHash` | 5,789,927 B；sha256 `6E1B3E45FD772D60C7B8E8DF178BADA65C782EB6720BDE3D222AD3B920489C3E`（与指南一致） |
| IPA 解包 | Python zipfile/plistlib + 检查二进制/资产 | `CFBundleShortVersionString=2.5.1`、`CFBundleVersion=3`；`UILaunchStoryboardName(+~ipad)=LaunchScreen`、无 `UILaunchScreen`；`LaunchScreen.storyboardc` 在包内；view nib 含 `LaunchPaper`、无 `imageView`；`Assets.car`、两枚 AppIcon、Widget、`jzmusic` scheme 均在；二进制含长串 `UI 调参 · 测试版`/`ui-tuning.json`/`双击封面看歌词`（短串如 `封面圆角` 走 Swift 小字符串内联，raw search 不适用） |
| 图标 | PNG IHDR + sha256 | 源 `AppIcon.png` 1024×1024 RGB（无 alpha），sha256 `46e9f5e5…` 与旧 `ios/JZMusicHelper/Assets.xcassets/AppIcon.appiconset/AppIcon.png` **完全一致** |
| 对比度 | 独立 Python WCAG 计算 | 光：墨/纸 13.44、弱字/纸 4.87、朱砂/纸 5.68、白/朱砂 6.02；暗：16.78/9.03/8.46/7.64；均达标 |
| 视觉抽查 | `read_image`：源 AppIcon、compare 01/02/03、build2 01-launch/player-cover/player-lyrics/about/netease-hot-search | 纸墨朱砂、播放页深色、歌词居中/55%、Mini 4 键、底栏胶囊/角标 1、关于页、行 52/72/平台胶囊可见；**播放页无真实封面**；03 只有旧版开屏 |
| 行/按压统计 | Python 计数 JZFeatures+JZUI | `.buttonStyle(.plain)` **112**；`.buttonStyle(.jzPress)` **22**；`.jzPressSubtle` **0**；`Haptics` 11 定义、6 种被调用；`count:2` 仅 `CoverPane:98`/`LyricsPane:64` |
| 工作区 | `git status` | 当前无已跟踪改动；仅大量既有未跟踪文件；审查初期曾有 `RecognizeModel.swift` 未提交 P6 改动，后清理（不属目标） |

### 6.2 build 2 的 8 败复核

| run85 失败 | 根因（我核对的日志/代码） | build3 处置 | 当前证据 |
|---|---|---|---|
| Discover: B 站第 5 行 | 行高 52→72 后首屏外；日志 `找不到 B 站第 5 行` | `DiscoverUITests` 先 `reveal(fifth, maxSwipes:8)` 再点（5e1611f5） | 仅 run86 可验（探针 4 不含 Discover） |
| Downloads: 编辑多选删除 | 下载行总高 92 顶出行；日志 `编辑态没有稻香行` | 行高收窄主行 52+状态 20≈72；`delaysAction` 编辑立即 | probe2 过；run86 待 |
| Downloads: 左滑重试 | 行被顶出/预取行；后改判根样式传入 swipeActions；日志 `左滑没有重试按钮` | `revealRow` 滚到可点带；三按钮显式 `.automatic` | probe4 13/13（API success）；run86 待 |
| Downloads: 左滑删除 | 同上 | 同上 | 同上 |
| Import: 批量写回 | 下载行高度/延迟；日志 `编辑态没有 稻香 行` | 同上下修行高+延迟 | probe2 过；run86 待 |
| Import: 关闭导入返回 | iOS 27 Menu 项已入 AX 但未可点；日志 `Failed to scroll to visible downloads.import` | `openMoreMenu` 等 `isHittable`、`tapMenuEntry` 等可点 | probe4 13/13；run86 待 |
| Splash: 首页不可读 | XCUITest 对 SwiftUI `accessibilityHidden` 隐藏树不敏感；日志 `首页应不可读` | 测试改验 `isHittable==false`；代码保留 AX 折叠；文档如实标「真机 VoiceOver 待验」 | probe3 3/3；run86 待 |
| Tuning: 面板子控件 | `tuning.panel` 未 `.contain`；日志 `缺少封面模式` | 加 `.accessibilityElement(children: .contain)` | probe2/3 过；**run86 是 build3 首次验**（R2） |

**结论**：8 败全部在 UI 层有可解释根因，未指向底层逻辑回归；但其中下载行高度/左滑样式/调参 AX/开屏 AX 是**产品 UI 代码修正**，不应轻描淡写为「只是测试改预期」。`Discover` 的修法尚未被任何已归档探针验证，run86 才能定。

### 6.3 `review-stage1.md` Top 风险收口复核（对照 1589781f §1.4.1 与代码）

| 审查项 | 我核到的状态 | 判定 |
|---|---|---|
| ① 0.30s 延迟套编辑/重试 | `delaysAction` 已落；DownloadRow 编辑/未完成/缺文件立即；probe2/4 过 | **已收口**；跨行 pending 残留（R5） |
| ② 调参链 + 正式包用例 | `.contain` 已落；正式分支已写；但 build3 Tuning 未被任何探针验过（probe3 不含正式分支，probe4 不含 Tuning）、正式分支有误绿、正式包未构建、persistence 未隔离 | **部分收口**（R2/R7） |
| ③ P7 双击歌词/黑底虚报 | 未做；FR-TRACE P7/P12、指南、计划 §6 已改阶段 2；代码只 2 处 count:2 | **已按「如实降级」收口**（非实现） |
| ④ 触觉 6/11 | 代码仍 6 种；指南/FR-TRACE P8 已如实；S1 索引 :128 仍错 | **基本收口**；索引残留（R8） |
| ⑤ Reduce Motion 未覆盖 Player/收藏/控制 | Player/Quick/Favorite/Control/Lyrics/Mini/Tab/Row/开屏均 gate；真机走查未做 | **已收口**（真机未验） |
| ⑥ 角标漏 resolving 等 | `activeCount=status.isActive` 已改；无专门 UI 用例 | **已收口**（测试缺口登记） |
| ⑦ 冷启动 `/player` 盖开屏 | `launchGate` 双条件；SplashUITests 第 3 条；probe3 过 | **已收口**（run86 待） |
| ⑧ 歌手 18/进度 3/封面 337 | 已改 20/4/290；单测重钉；C7/指南/FR-TRACE 同步；旧代码核对 `title3.medium`=20、`height:4`；`DesignTokens` 未用 18 残留 | **已收口**；小残留（R11） |
| ⑨ 按压覆盖/左滑根样式 | 左滑三按钮 `.automatic`；112 `.plain` 已登记；指南按压仍过宽；`jzPressSubtle` 0 用 | **部分收口**（R8/R10） |
| ⑩ 文档/证据超前/过期 | G30–G32 落码、run86 28+28、phase2 风险加 M8 pin；但 phase2 仍「已交付」、索引/FR-TRACE 多处过期、新收口表 probe4 Tuning 假记录 | **未完全收口**（R8） |
| ⑪ 低项 | splashPaper 派生已做；SongRow 朗读/QuickActions 取消收藏/JSON 重复编码列阶段 2 | **已登记**（未做） |

---

## 7 限制与未知

1. **没有 Xcode / 手机 USB / 真机**：本裁判不能跑 UI 用例、不能装 IPA、不能测触觉/手势/开屏逐帧/VoiceOver/调参落盘/真实封面/暗色开屏；所有真机项仍为「未验」。`build3` 的 UI 结论以 CI run86 为准。
2. **run86 simulator 截至 2026-12-20 19:07 仍 in_progress**（18:38:43 开始）；无 run86 日志/截图/artifact、无 `simulator/`、无 `ci/run86.json`。C11/C12 只能记未验；run86 完成后需按 §5.1 回填并**补裁**（重点：119/0/0、Tuning 测试分支、Discover B 站第 5 行、Settings 2.5.1 (3)、有无新回归）。
3. **正式包未构建**：`JZ_UI_TUNING` 去掉后的编译、`UITuningFilePersistence` 是否影响正式包、`TuningUITests` 正式分支、IPA 字符串/入口/读写——均未实测；R7 是代码+结构推演，不是正式包实测。
4. **视觉证据只到 build2**（run85 截图/对照），build3 的新默认（歌手 20/进度 4/activeCount/版本 3）与 run86 截图未回填；`compare-stage1` 的 03 只有旧版；播放页无真实封面；暗色开屏无证据。
5. **probe run2/3/4 的精确条数**来自索引（33/3、15/2、13/13）；我只独立核到 CI 状态（run2/3 failure、run4 success）与 run1 日志；run4 日志接口 403，未重试。`run86` 的 logic 首次失败/rerun 通过也来自索引描述；我看到的 job 是 success，未拿到首次失败日志。
6. **文档在审查期间仍在更新**（HEAD 从 46a→9a1→1589，另有 8625 工具提交）；本报告以 89759f93 产品代码为准、文档/证据取 19:07 快照。若之后继续改文档/工具或 run86 回填，本报告的 R2/R8/C10/C11/C12 需按新事实更新；`tools/dev/apply_ui_tuning.py` 不在被验 commit 内，未审。
7. **工作区瞬态**：审查初期曾见 `RecognizeModel.swift` 的未提交 P6 改动（阶段 2 WIP，后清理）；本机跑闸/测试时该改动可能短暂在树上（JZCoreKit 测试不受影响、闸全绿）。目标 commit 本身无该改动；`git diff 89759f93..HEAD -- ios-v3` 为空。
8. **二进制字符串核验的边界**：Swift 小字符串（≤15 UTF-8 字节）内联在代码里，raw search 查不到；因此「IPA 里没搜到 `封面圆角`」不能说明控件缺失；长串 checks 只证明入口/面板的字符串编入，不证明测试分支；C10 仍以 run86 tuning 截图/UI 为准。
9. **静态推演风险**：R4（下载行命中区）、R5（跨行连点）、R6（恢复默认）、R7（正式包隔离）为代码阅读结论，未在真机/模拟器复现；R5 的实际用户可见程度取决于 0.3s 内跨行点击频率；R4 的「死区」在 SwiftUI 列表手势下未做真机确认（按钮外无手势是代码事实，但系统 List 行是否额外命中需真机确认）。
10. **本裁判未审**：阶段 2 分支/代码（`v3/ui-stage2`、P6 WIP）、`apply_ui_tuning.py`、真实调参 JSON 落码流程、最终正式包、M8-S1 人工段。**本报告不构成阶段 2/正式包 PASS**。
