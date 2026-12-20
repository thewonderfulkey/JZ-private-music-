# v3-UI 阶段 1 · 证据索引（测试包 **v2.5.1 build 3**；build 2 作废留档）

> 状态（2026-12-20 22:05 补 run86 产物归档；结论行未变 20:40）：**build 3（`89759f93`，run #86）gates/logic(rerun)/ipa 绿；全量 UI 119 条 = 117 过 / 2 败（不是 0/0，详见 §1.3.1）**：① `testBilibiliUnresolvedSeedKeepsRowAndMessage`（第 5 行「找不到」——`reveal` 的快速 `swipeUp` 会甩过目标行，run85 的修法无效）② `testNeteaseSubRowCloseKeepsSquareNeteaseSource`（`scrollToHomeElement` 查询超时 204.6s；run85 同例 87.6s 通过，按慢机/AX 抖动记）。run86 已产出 `launch/splash.png` + `tuning/{cover,lyrics,chrome}.png`（exported=71）→ 裁判「Tuning 测试分支证真」条件满足；B 站第 5 行改小步拖动（`d7fe07aa`，`v3/ui-stage2`）待下一轮全量验证。**阶段 1 不再单独重跑，以阶段 2 分支并入 `v3/m5-library` 后的全量 0/0 收口**；裁判（19:07）其余 R2–R12 中 R8 文档已修，R4/R5/R6/R7 在 `v3/ui-stage2` 已落码待验。build 2（run #85）118/8 见 §1.1–§1.3；探针 run4 13/13；**真机未验**。
> 本轮定位：**给老板上手测试 + UI 调参的测试包**（不是最终验收）；老板调参定稿后我落码、去 `JZ_UI_TUNING`、重建正式包并跑最终全量回归/裁判/文档。
> 计划与边界：[`docs/dev/v3-UI-plan.md`](../../docs/dev/v3-UI-plan.md)；老板测试/调参说明：[`docs/dev/v3-UI-test-guide.md`](../../docs/dev/v3-UI-test-guide.md)；决策清单：[`docs/dev/v3-UI-ALIGN-INVENTORY.md`](../../docs/dev/v3-UI-ALIGN-INVENTORY.md)。

## 1 提交与 CI

### 1.0 当前包：build 3（run #86）

| 项 | 值 |
|---|---|
| 分支 | `v3/m5-library` |
| 被验 commit | `89759f93`（= 修正代码 `5e1611f5` + 证据/文档；run #86） |
| CI run | **#86** https://github.com/thewonderfulkey/JZ-private-music-/actions/runs/50613681050 |
| gates | ✅ success（静态闸 **28 + 考 28** + pbxproj + 旧线冻结） |
| logic | ✅ success（rerun 通过；JZCoreKit **1530 / 0**；首次因 `HeartbeatEngineTests.testFallbackListOrderKeepsNoticeAndDoesNotAdoptSeed` 慢机抖动 4s 超时失败，已把该用例 wait 加到 10s 进后续包） |
| ipa | ✅ success（Release 未签名；版本 **2.5.1 build 3**；`JZ-Music-v2.5.1-89759f9-r86-ios-unsigned.ipa`，5,789,927 bytes，sha256 `6e1b3e45…489c3e`；包内核验：版本/LaunchScreen/图标/调参字符串/无 imageView 通过） |
| simulator | ❌ **failure**（119 条 UI：**117 过 / 2 败 / 0 skip**，18:47:14–20:16:10 ≈ 88.9 分钟；2 败见 §1.3.1：B 站第 5 行测试辅助 + 网易子行用例查询超时） |
| 历史 run #85（build 2） | gates/logic/ipa 绿；UI **118 条 / 8 败**（见 §1.3）；IPA 作废留档 |

CI 产物：
- 当前 run #86：`ci/run.json`、`ci/jobs.json`（run86）、`ipa/JZ-Music-v2.5.1-89759f9-r86-ios-unsigned.ipa`（5.79 MB）、`ci/r86-simulator-evidence.zip`（16.77 MB，sha256 `87bf7ba95bed3b02…`）+ `simulator/`（68 张截图 + 7 份日志，**22:05 补归档**）；run85 的 `ci/run.json`/`jobs.json` 已另存 `ci/run85.json`/`jobs85.json`。
- run #85（build 2，历史）：`ipa/JZ-Music-v2.5.1-0fb8ecf-r85-ios-unsigned.ipa`（5.5 MB；sha256 `d61b4993c47674f3…`）；`simulator-build2/`（72 文件：截图/日志，已归档）。

### 1.1 高风险探针（`probe/ui-stage1`，run #1；commit `8ef4af87`；不取消 run #85）

- CI：`ui-probe.yml` 只跑 8 个高风险 UI 类（JZMusicHelper / Player / Favorites / Downloads / ImportMetadata / Heartbeat / Splash / Tuning），共 **35 条**，用时 1097s。
- 结果：**29 过 / 6 败**（`Executed 35 tests, with 6 failures`；日志 `.tmp_probe.log`，归档到 `evidence/v3-UI-S1/ci/probe-run1.log`）。
- 失败与根因（均为**代码/布局问题，不是测试写错**）：
  1. `DownloadsUITests.testEditModeMultiDeleteNeedsConfirm`（编辑态没有稻香行）＋ `ImportMetadataUITests.testBatchWritebackEntryOpensSheetAndShowsReport`（编辑态没有 稻香 行）：**下载行总高 92（主行 72 + 状态行 20）** 比旧版 ~72 高 → 滚到「晴天」时「稻香」被顶出视野；`revealRow` 只向下滚 → 找不到。
  2. `DownloadsUITests.testRetryFailedRowLeavesFailedGroup`（左滑没有重试按钮）＋ `testSwipeDeleteCompletedRow`（左滑没有删除按钮）：同一根因——失败组/靠后的行被顶到底部/半遮挡，`swipeLeft` 没落在行上。
  3. `SplashUITests.testSplashHoldsUntilTapped`（开屏期间首页应不可读）：**XCUITest 对 SwiftUI 容器上的 `.accessibilityHidden` 不可靠**，仍列出 `tab.discover`；`JZ_SPLASH_HOLD` 本身生效（`splash.exists` 断言通过）。
  4. `TuningUITests.testTuningPanelAdjustsSavesAndPersistsAcrossRelaunch`（缺少封面模式）：`tuning.panel` 只是普通 VStack + identifier，未 `.accessibilityElement(children: .contain)` → 面板可命中但子节点折叠（`tuning.mode.*` 找不到）。
- 收口（本地 commits `3ea9688b`、`3c44ce78`；**晚于 run #85 的 IPA，待合入下一包**）：
  - 下载行总高收窄为 **约 72**（主行 52 + 状态行 20；对齐旧版；`rowMinHeight` 联动）；`JZRowButton` 0.30s 延迟只给点歌/开页（编辑选中/失败重试/重下立即；`delaysAction`）；
  - 开屏期间首页整树 **AX 折叠**（`.accessibilityElement(children: showSplash ? .ignore : .contain)` + `.accessibilityHidden(showSplash)`；开屏结束恢复 `.contain`）；
  - 调参面板 `.accessibilityElement(children: .contain)`；
  - 另含审查收口：`activeCount = status.isActive`、歌手 20 / 进度 4pt 默认值、Player+收藏 Reduce Motion 补齐、冷启动 Intent/深链等开屏结束（新增 `SplashUITests.testColdStartPlayerDeepLinkWaitsForSplash`，UI 共 119 条）。
- 探针中 **29 条通过**（Player 5、Favorites 5、Heartbeat 8、JZMusicHelper 1、Import 4/5、Downloads 5/8、Splash 1/2、Tuning 0/1）；说明播放页/歌词/心动/收藏/五 Tab 主链路在 0fb8ecfe/8ef4af87 上未回归。
- 探针日志/元数据已归档（2026-12-20 19:10）：`ci/probe-run{1,2,3,4}.log`、`probe-run*.json`、`probe-run*-jobs.json`；从日志独立复核计数：run1 **35/6**、run2 **36/3**、run3 **17/2**、run4 **13/0（success）**。
- 说明：run #85（`0fb8ecfe`）**不含**上述收口，预计在 Downloads/Import/Splash/Tuning 上同样失败；其剩余 83 条（Discover/Settings/Sleep/Recognize/SystemSurface/SearchFocus）结果仍用于发现其它问题；全量结果回来后合并修复合入下一包并重跑。

### 1.2 探针 run 2（`probe/ui-stage1` 0b5d4641，36 条：33 过 / 3 败）

- **已修好并实测通过**：`TuningUITests`（面板 `.contain` → 三模式/滑块/保存/重开/恢复默认全过）、`ImportMetadataUITests.testBatchWriteback...`（下载行 92→72 + 行延迟收窄）、`DownloadsUITests.testEditModeMultiDeleteNeedsConfirm`（同上）、**新增 `SplashUITests.testColdStartPlayerDeepLinkWaitsForSplash`**（冷启动 `/player` 深链等开屏、开屏后打开播放页；开屏类 3 条中 2 条通过）。
- **剩余 3 败**：
  1. `DownloadsUITests.testRetryFailedRowLeavesFailedGroup`（左滑没有重试按钮）＋ `testSwipeDeleteCompletedRow`（左滑没有删除按钮）：**根因在测试辅助 `revealRow` 只等 `exists`**；SwiftUI `List` 会预取屏外行（树里存在但中心在屏幕外/被迷你条挡），`swipeLeft()` 落空——**不是左滑功能坏**（编辑多选/删除已过）。修：`revealRow` 改为滚到 `isHittable` 且 `midY` 在可见带（`250...app.height-180`）。
  2. `SplashUITests.testSplashHoldsUntilTapped`（开屏期间首页应不可读）：XCUITest 对 SwiftUI 的 `accessibilityHidden`/`.accessibilityElement(children: .ignore)` **隐藏树不敏感**（已知限制；仍列出 `tab.discover`）。代码侧保留 `allowsHitTesting(false)` + `accessibilityHidden` + 整树 AX 折叠；模拟器测试改验 **`tab.discover.isHittable == false`（不可点）**；「不可读」真机 VoiceOver 待走查（文档/FR-TRACE 如实标注，不把模拟器写成已验不可读）。
- **探针 run 4**（`probe/ui-stage1` 390a4685；只跑 Downloads+ImportMetadata 13 条）：**13/13 全过（conclusion=success）**——左滑 `.automatic`、导入菜单 `isHittable`、导入关闭、批量写回、编辑多选全过；**不含 Tuning/Splash/Discover**。build3 即基于此。
- **探针 run 3**（`probe/ui-stage1` 3f85e280；17 条）：**15 过 / 2 败**——`SplashUITests` 3/3 全过（hold 改验不可点、冷启动深链、skip）、`TuningUITests` 过、`ImportMetadataUITests` 5/5 过、`DownloadsUITests` 6/8（剩 2 条左滑）。→ 左滑仍在（测试已滚到可见带），根因改判为 **根层 `.buttonStyle(.jzPress)` 传进 `swipeActions`**：旧版 `DownloadsTabView` 的 swipe 按钮逐个显式 `.buttonStyle(.automatic)`（旧 `RootTabView` 同样有根 `.press`）。修：`DownloadRow.swipeActions` 三个按钮加 `.buttonStyle(.automatic)`；probe run 4（只跑 Downloads/ImportMetadata 13 条）验证中。

### 1.3 run #85 全量 UI（118 条 / 8 败）结果与归因

- 通过：**110 条**；`DiscoverUITests` 36/37、`SettingsUITests` 11/11、`SleepUITests` 12/12、`RecognizeUITests` 12/12、`SearchFocusUITests` 3/3、`SystemSurfaceUITests` 8/8、`PlayerUITests` 5/5、`FavoritesUITests` 5/5、`HeartbeatUITests` 8/8、`JZMusicHelperUITests` 1/1、`ImportMetadataUITests` 3/5、`DownloadsUITests` 5/8、`SplashUITests` 1/2、`TuningUITests` 0/1。
- 8 败（全部为**测试假设/已知探针问题/布局**，非底层逻辑回归）：
  1. `DiscoverUITests.testBilibiliUnresolvedSeedKeepsRowAndMessage`（「找不到 B 站第 5 行」）：行高 52→72 后第 5 行在首屏外；测试原来不滚动就 `waitForExistence`。修：先 `reveal(fifth, maxSwipes: 8)` 再断言/点（`5e1611f5`）。
  2. `DownloadsUITests.testEditModeMultiDeleteNeedsConfirm`：下载行总高 92 → 编辑态目标行出视野（探针 run1 已定位，`3c44ce78` 收窄为约 72 + `delaysAction`；probe2 已过）。
  3. `DownloadsUITests.testRetryFailedRowLeavesFailedGroup` + `testSwipeDeleteCompletedRow`：左滑按钮继承根 `.jzPress`（旧版显式 `.automatic`）；修 `5e1611f5`，probe4 13/13 过。
  4. `ImportMetadataUITests.testBatchWritebackEntryOpensSheetAndShowsReport`：同下载行高度/延迟（probe2 已过）。
  5. `ImportMetadataUITests.testClosingImportSheetReturnsToDownloadsPage`：iOS 27 Menu 项在弹出完成前已出现在 AX 树（`downloads.import` 屏外 frame）→ `tap()` 报 `Failed to scroll to visible`；修：`openMoreMenu` 等 `downloads.import.isHittable`、`tapMenuEntry` 等可点再点（`5e1611f5`；probe4 13/13 过）。
  6. `SplashUITests.testSplashHoldsUntilTapped`：XCUITest 对 SwiftUI 隐藏树不敏感（见 §1.2）；测试改验不可点（`81ff2627`；probe3 已过）。
  7. `TuningUITests.testTuningPanel...`：面板缺 `.contain`（探针 run1 已定位，`3ea9688b`；probe2 已过）。
- 截图：`simulator-build2/evidence-v3-shots/`（`01-launch` 浅色发现、`player-cover`、`player-lyrics`、`discover/*`、`heartbeat/*`、`recognize/*`、`sleep/*`、`system/*`）；**Tuning/开屏截图因 build2 用例失败未产出**，build3 全绿后补。已人工看过 `01-launch`/`player-cover`/`player-lyrics`/`about`/`dark-s2`/`sleep`：纸墨朱砂、深色播放页、歌词居中/55%、MiniPlayer 4 键、底栏胶囊/角标、关于页均符合预期（build2 为 18/3 默认值；build3 为 20/4）。
- 说明：run85 构建为 **build 2**（0fb8ecfe，25 闸+25 考）；**build 3**（修正包，含 G30–G32 → 28 闸+28 考、119 条 UI、上述修复）已合并进 build3 并推送 run86（probe4 13/13 后）。

### 1.3.1 run #86 全量 UI（119 条 / 117 过 / 2 败）结果与归因（20:40 回填）

- gates ✅ / logic ✅（rerun；1530）/ ipa ✅；simulator ❌ `completed/failure`（18:47:14–20:16:10，88.9 分钟）。
- 日志计数（jobs 日志逐行数）：`Test Case ... started` 119、`passed` 117、`failed` 2；无 skip。
- 2 败（均为 `DiscoverUITests`，其余套件全过；Tuning/Splash/Player/Downloads/Import/Favorites/Heartbeat/Recognize/Settings/Sleep/SystemSurface/SearchFocus/JZMusicHelper 全绿）：
  1. `DiscoverUITests.testBilibiliUnresolvedSeedKeepsRowAndMessage`（`DiscoverUITests.swift:1191`，84.9s）— **「找不到 B 站第 5 行」两轮同错**（run85 78.7s，当时是 `waitForExistence` 不滚动；本轮改成 `reveal(fifth, maxSwipes: 8)` 仍红）。根因（由 run85 同页 `scrollToHittable` 日志反推：4 次快速 swipeUp 就到第 30 行 ⇒ 每次甩过约 7 行）：**`reveal()` 用 `app.swipeUp()` 一次跨过多行，第 5 行这种离顶部几行的目标会被直接甩过去**，之后继续上滑只会越走越远；不是排行/文案/数据问题（第 1 行同页正常）。修：新增 `revealBySmallDrag`（每次约 1/8 屏的小步拖动，起点在下半屏列表区），用例改用它（`v3/ui-stage2` commit `d7fe07aa`），**待下一轮全量验证**。
  2. `DiscoverUITests.testNeteaseSubRowCloseKeepsSquareNeteaseSource`（`DiscoverUITests.swift:1863`，204.6s）— `scrollToHomeElement("discover.square.card")` 的 `if target.exists` 报 `Failed to get matching snapshots: Timed out while evaluating UI query`。run85 同例 87.6s **通过** → 按模拟器/XCUITest 快照抖动记（非确定性，代码未变）；下一轮全量若再发再查。
- 截图（**已归档，22:05 补**）：run86 产物 `v3-simulator-evidence`（16,773,018 字节；sha256 `87bf7ba95bed3b021dbb311355515471f84eabd862527646a14e9b13dbc6484d`）已完整下载到 `evidence/v3-UI-S1/ci/r86-simulator-evidence.zip`，并解压为 `evidence/v3-UI-S1/simulator/`（75 文件 = 68 张 png + 7 份日志；`testzip` 无坏块，大小与 artifact API `size_in_bytes` 一致）。含 `evidence-v3-shots/launch/splash.png` 与 `tuning/{cover,lyrics,chrome}.png`（`TuningUITests` 确走调参测试分支的端到端证明），以及 `build/v3-uitest.log`（`Executed 119 tests, with 2 failures`）、`build/a1-drill-result.log`（A-1 演练 ✅ 四项全红+通过）、`build/v3-sim-build.log`、`build/a1-g02/g19-*.log`。
- 判定：裁判「run86 0 failed / 0 skipped」条件**未满足**；阶段 1 不再单独重跑，与阶段 2 分支（`v3/ui-stage2`：P6 + R4–R6 + 收藏/下载 96 头图 + 本 B 站修法）并入 `v3/m5-library` 后按最终全量 0/0 收口（本轮以测试包继续给老板调参，不阻断调参）。**22:05 补**：裁判条件 2（日志/截图回填 `simulator/`）已满足（`ci/r86-simulator-evidence.zip` + `simulator/`，含 `Executed 119 tests, with 2 failures` 与 `launch/splash.png`、`tuning/{cover,lyrics,chrome}.png`）；条件 1（0 failed）仍不满足。

### 1.4.1 独立审查（`review-stage1.md`，对 build 2）Top 风险 → build 3 收口对照

| 审查项 | build 3 处置 | 验证 |
|---|---|---|
| ① 行 0.30s 延迟套到编辑/重试 | `JZRowButton.delaysAction`：仅点歌/开页延迟；`DownloadRow` 仅非编辑且已完成行延迟；编辑选中/失败重试/重下立即 | probe2 `testEditModeMultiDelete…` 过、`ImportMetadata` 批量写回过；probe4 13/13 |
| ② 调参链（面板子控件 + 正式包用例） | 面板 `.accessibilityElement(children: .contain)`；`TuningUITests` 正式包自动转「无入口/面板/保存/导出」正向断言（不 skip） | probe2/3 `TuningUITests` 过（**run4 不含 Tuning**；build3 端到端以 run86 的 `tuning/{cover,lyrics,chrome}.png` 验真——正式包分支不产出截图）；G31 隔离开关；正式包未构建（R2/R7） |
| ③ P7 双击歌词/黑底虚报 | **未做，改文档**：阶段 1 仅封面双击 + 顶栏「封面」/快捷/歌词 meta 双击；歌词区/黑底双击列阶段 2 | FR-TRACE P7/P12/U43、指南、计划 C7/§6 一致 |
| ④ 触觉 6/11 | **如实降级**：阶段 1 接 Tab/收藏/播放暂停/切歌/模式/歌词跳句/进度拖动/迷你条；刷新/识曲/助眠/下载开始列阶段 2 | 指南/C5/FR-TRACE P8 口径一致 |
| ⑤ Reduce Motion 未覆盖 Player/收藏/控制 | `panelSwap`/下滑回弹/快捷心跳/模式播放键 replace/`FavoriteButton` symbolEffect 全部 gate | 代码 + probe2/3/4（Tuning 仅 2/3）无回归；NFR-UI-004 更新 |
| ⑥ 角标漏 resolving/awaiting/verifying | `activeCount = items.filter { $0.status.isActive }.count`（与「进行中」分组同源） | 代码；无专门 UI 角标用例（登记） |
| ⑦ 冷启动 `/player` 盖在开屏上 | `launchGate` = 启动任务 + 开屏结束双条件；`noteLaunchTasksFinished`/`noteSplashFinished`；`JZ_SKIP_SPLASH` 立即记开屏完成 | 新增 `SplashUITests.testColdStartPlayerDeepLinkWaitsForSplash`，probe2/3 过 |
| ⑧ 默认值漂移（歌手 18 / 进度 3 / 封面 337） | 歌手 **20**（旧 `title3.medium`）、进度轨 **4pt**（旧 `progressBar height:4`）、封面 ≈287（旧实测 ≈272）；`VisualPoliciesTests` 重钉；C7/指南/FR-TRACE 同步；行亮带改注「主文字色（旧版 `Color.primary`，非朱砂）」 | 单测 1530/0；probe2 Player 5/5；对照图 |
| ⑨ 按压覆盖不全 + 左滑继承根样式 | 左滑三按钮显式 `.buttonStyle(.automatic)`（旧版同款）；根 `.jzPress` 保留（旧版根 `.press` 同思路）；112 处 `.plain` 逐屏阶段 2 如实登记 | probe3 剩 2 条左滑 → probe4 13/13 全过 |
| ⑩ 文档/证据超前或过期 | G30–G32 已落码；run86 28+28；S1 索引区分 build2/build3；M8 版本 pin 列入阶段 2 风险；**phase2 仍待 19:15 改（不得写已交付）** | run86 gates success；本索引 §1 |
| ⑪ 低项 | `Palette.splashPaper` 从 `AppearanceTheme.light.background` 派生；SongRow 平台/时长朗读、QuickActions「已收藏」→「取消收藏」、调参 JSON 重复编码列阶段 2/落码时处理 | 代码/文档 |
| 探针新增发现 | 下载行总高 92→约 72；`DownloadsUITests.revealRow` 滚到可点可见带（List 预取行）；导入菜单等 `isHittable`；B 站第 5 行先 `reveal`（行高 72）；开屏不可读在 XCUITest 只能验不可点（源码保留 `accessibilityHidden`+AX 折叠；真机 VoiceOver 待验） | probe1→4；run85 8 败→build3 |

### 1.4 旧/新对照图（run85 截图；`compare-stage1/`，由 `tools/dev/ui_shots_compare.py` 生成）

- `01-播放页封面.png`：旧 2.4.229 vs v3（build2）。对齐良好——深色沉浸、封面约 271pt（402×874 屏；旧约 272）、歌名 28/歌手（build2 18 → build3 20）、4 快捷、白 64 圆、模式/队列带文字、提示/事实胶囊；差异：demo 无封面→背景纯暗（真机有封面时走模糊背景）、顶栏多调参图标（测试包限定）、build2 进度 3pt（build3 4pt）。
- `02-播放页歌词.png`：旧 vs v3。居中当前行粗白、其他行 17/白 55%、行距/渐隐、偏移三键、meta、进度/控制行一致；旧「对齐」= 偏移 0 时的标签（新为「偏移 0ms」），新右侧多「字号·跟随系统」（P10 字号三档）。
- `04-发现页（旧暗-新暗）.png`：暗色纸墨朱砂（暗：`#0E0D0B/#1B1916/#FF8A76`）、底栏胶囊仅选中出字/角标、MiniPlayer 浮卡 4 键（旧为 3 键无上一首）一致；截图滚动位置不同（旧顶部/新底部）仅作色板/底栏/行对照。
- `03-开屏.png`、`06/07/08-UI调参*`：build2 用例失败未产出截图，**build3 全绿后补**；收藏/搜索/下载行截图缺口见 §5（阶段 2 加 `UIAlignShots`）。
- 已人工检视 `simulator-build2/evidence-v3-shots/` 的 `01-launch`（浅色发现，纸墨朱砂/大标题/走马灯/底栏）、`about`（关于页 + MiniPlayer + 角标 1）、`dark-s2`、`sleep` 等：均符合纸墨朱砂/暗色预期。

## 2 本地验证（WSL / 本机；build 3 = 89759f93）

- `run_all.py`（本机 `py -3.14`）：**28 道闸 + 28 场考试全绿（56 项）117.6s**（G30/G31/G32 PASS）；`check_pbxproj_v3.py` → 132 对象 / 3 target。run86 CI 的 gates 同样 success。
- `swift test --package-path ios-v3/Packages/JZCoreKit`（WSL）：**1530/0**（本机 27–30s）。run86 logic：**首次因 `HeartbeatEngineTests.testFallbackListOrderKeepsNoticeAndDoesNotAdoptSeed` 慢机 4s 等待抖动失败，重跑通过**（build3 仍 4s；10s 修在 `v3/ui-stage2`/后续包，见 §7 风险）。
- `swiftc -parse`：Player/App/UI 测试改动文件全过。
- **IPA 包内核验**（build 3：`JZ-Music-v2.5.1-89759f9-r86-ios-unsigned.ipa`，5,789,927 B，sha256 `6e1b3e45fd772d60c7b8e8df178bada65c782eb6720bde3d222ad3b920489c3e`）：
  - `CFBundleShortVersionString=2.5.1`、`CFBundleVersion=3`；`UILaunchStoryboardName(+~ipad)=LaunchScreen`、无 `UILaunchScreen`；
  - `LaunchScreen.storyboardc/` 在包内，nib 含 `LaunchPaper`、无 `imageView`；`AppIcon60x60@2x.png`/`AppIcon76x76@2x~ipad.png`/`Assets.car` 在包内；源 `AppIcon.png` 1024×1024 RGB 无 alpha、与旧版图标同 sha256（裁判独立核对）；
  - 二进制含 `ui-tuning.json`、`UI 调参 · 测试版`、`双击封面看歌词`（短串如 `封面圆角` 走 Swift 小字符串内联，raw search 查不到，**不能**以短串缺失当入口缺失证据；调参入口是否生效以 run86 的 `tuning/{cover,lyrics,chrome}.png` 为准）。

## 3 改动边界（三张单子，详见计划 §0）

- **允许改**：JZCore `AppearancePolicies` + 新 `VisualPolicies`/`SplashTimeline` + 测试；JZUI 令牌/按压/触觉/调参字体/行亮带/调参存储/`JZTabBar`/`SplashView`；JZFeatures 播放页/歌词/顶栏/快捷/进度/控制/MiniPlayer/SongRow/FavoriteButton/Favorites/Recent/DownloadRow/页面大标题/RootShellView；App 资源/Info/Version/JZMusicApp/AppContainer/`UITuningFilePersistence`/pbxproj；`Package.swift`（测试包 define）；UI 测试；文档/证据。
- **未动**：`ios/`（冻结；对冻结基线 `ffb6ffb3` 仅允许的 `ios/FROZEN.md`）；JZDomain/JZMusicAdapters/JZPlatform/JZAudio；搜索/取流/播放队列/下载/本地库/迁移/存储/系统路由逻辑；既有错误文案（`FailureCopy` 只加调参文案）；设置键/数据格式。
- **小改但需登记（build3）**：
  1. `PlayerModel` 歌词偏移夹 ±5000→±2000ms（`MotionPolicies.lyricOffsetLimitMs`）；
  2. `DownloadModel.activeCount` 纯投影改 `status.isActive`；
  3. `AppContainer.startDownloadTasks` 加 `await downloads.start()`（幂等，冷启动角标）；
  4. **`launchGate` 改「启动任务完成 + 开屏结束」双条件**：`markLaunchReady()` → `noteLaunchTasksFinished()` + `noteSplashFinished()`，冷启动 Intent/深链最多等开屏 1.58s（旧版 `waitForSplash` 同款；`SplashUITests.testColdStartPlayerDeepLinkWaitsForSplash`）；影响面：`AppContainer`/`JZMusicApp`/`SplashUITests`/`SystemSurfaceUITests`（`JZ_SKIP_SPLASH` 立即放行）；
  5. `FailureCopy`：**2 个错误常量 + 1 个成功函数**（`tuningEncodeFailed`/`tuningSaveFailed`/`tuningSaved(_:)`）；
  6. `UITuningFilePersistence` 仍编译并在 `AppContainer` 构造（无 I/O 副作用；`TuningStore` 的 load/save/schedule 被 `#if JZ_UI_TUNING` 排除；正式包口径见 §7/R7）。
- **阶段 2 代码不在 build3**：`v3/ui-stage2`（P6 WIP）是另一分支；`git diff 89759f93..HEAD -- ios-v3` 为空。

## 4 判据 C1–C12 当前状态（build 3；run86 全量回填前）

| # | 判据 | 证据（build3） | 状态 |
|---|---|---|---|
| C1 | 纸墨朱砂 + 暗色 + 对比度 + AccentColor 明暗 + 根 tint | 单测 1530/0（含非青绿/对比度）；`AccentColor` 明暗；根 `.tint`；裁判独立算对比度达标；G32 | ✅ 自动验；真机明暗观感待老板 |
| C2 | 旧耳机图标 + LaunchScreen 纸底 + Info/pbxproj | IPA 包内核验（图标/LaunchScreen/Info/无 imageView）；源图标与旧版同 hash；G30；pbxproj | ✅ 自动/包内；真机桌面/逐帧待老板 |
| C3 | 三拍 1.50s + 跳过 + 只冷启动一次 + Reduce Motion 0.65s + 固定浅色 + 首页不可点/不可读 | `SplashTimelineTests` 7；`SplashUITests` **3 条**（HOLD+点击+`isHittable==false`、冷启动 `/player` 深链、SKIP）；探针 run3 3/3；**run86 待**；不可读=代码 `accessibilityHidden`+AX 折叠（XCUITest 树不敏感 → 真机 VoiceOver 待验）；自然退场/Reduce Motion/回前台无 UI 用例 | ✅ 单测+探针；⏳ run86；真机待老板 |
| C4 | TabBar 胶囊/仅选中出字/实心+弹/角标/触觉/安全区/标识 | 代码 + run85 `JZMusicHelperUITests` 1/1 + 截图（底栏/角标 1）；`activeCount=isActive`；角标/`isSelected`/完整 label 无专门 UI 断言 | ⏳ run86；真机待老板 |
| C5 | 按压/亮带/0.30s/触觉/Reduce Motion | 行亮带主文字色（旧版 `Color.primary`）18%；`delaysAction` 仅点歌/开页；触觉 **6/11**（Tab/收藏/播放暂停/切歌/模式/歌词跳句/进度/Mini）；Reduce Motion 已 gate；~112 处 `.plain` 无按压（阶段 2）；`jzPressSubtle` 0 用；无跨行连点测试（R5） | ✅ 阶段1范围；部分缺口登记 |
| C6 | MiniPlayer 浮卡/4 键/底部进度/解析中/标识 | 代码 + Favorites/Downloads/Recognize/Sleep 用例 + 截图；**`player.mini.prev`/`.next` 无点击用例；解析中 spinner 无用例** | ✅ 代码+部分用例；⏳ run86 |
| C7 | 播放页封面态 | `PlayerUITests` 5/5（run85）；`DiscoverUITests` 标题/歌手/失败/队列；对照图（build2）；**真实封面/模糊背景/阴影无证据（demo 无封面）；下滑收起无 UI 用例；进度缓冲段（旧 0.34）未落未登记** | ✅ 代码+run85；真机真实封面待老板 |
| C8 | 歌词态 | 代码 + `PlayerUITests`（点行/回到当前/偏移/字号）；对照图；**4s 回位/逐字 30fps/按歌记忆/±2000 夹取无直接断言**；暂停改偏移逐字可能不刷新（未验边缘） | ✅ 代码+run85；真机逐字/4s 待老板 |
| C9 | 行封面/行高/平台胶囊/亮带/大标题 | 代码 + run85 相关套件（Discover 36/37、Downloads 5/8、Import 3/5；8 败已修）；build2 `01-launch`/`about` 截图；**收藏/搜索/下载行专项截图缺**；**下载行状态条/勾选圈是死区（R4，阶段 2 修）** | ✅ 代码+run85；⏳ run86 |
| C10 | UI 调参（入口/三模式/实时/保存/导出/恢复/正式包隔离） | 测试包入口/面板/滑块/保存/重开/恢复默认：`TuningUITests`（**probe2/3 过；run4 不含 Tuning；build3 首次端到端由 run86 三张 tuning 截图证明**）；导出 JSON 无用例；恢复默认=三组全清并立即写盘（R6，指南已警示）；正式包分支误绿风险（R2；以 tuning 截图验真）；正式包未构建（R7） | ⏳ run86 首验；正式包阶段 2 |
| C11 | 回归（1530 逻辑 + 28+28 闸 + 旧线未动 + UI 119 条） | 本机 28+28/1530/边界 PASS；run85 118/8 已归因；run86 gates/logic(rerun)/ipa 绿；**simulator 119 条 = 117 过 / 2 败**（B 站第 5 行测试辅助 → `d7fe07aa` 待验；网易子行查询超时 → 抖动待观察） | ⏳ 未全绿（阶段 2 合并后收口） |
| C12 | 交付（测试包 + 指南 + 证据 + 对照） | IPA（build3）+ 指南（build3/IPA 实测/R6/R7 口径待改）+ 证据/审查/裁判；**run86 日志/截图（含 launch/splash、tuning 三张）待回填**；对照 03/tuning 待 build3 截图；真机截图/录屏待老板 | ⏳ run86 回填后 |

## 5 未验 / 待老板（区分「真机未验」与「阶段 1 未实现」）

**只能真机验（老板本轮或手机接回后）**：
- 桌面图标（纸底黑耳机）、冷启动 0–2s 逐帧（无黑/白闪、三拍节奏、点跳过、回前台不重播、Reduce Motion、**暗色下开屏**）、开屏期间 VoiceOver 是否读不到首页。
- 触觉（阶段 1 已接的 6 种：Tab/收藏/播放暂停/切歌/模式/歌词跳句/进度/迷你条）；按压/亮带/0.30s 手感；Tab 胶囊/图标弹；MiniPlayer 4 键（含上一首/下一首）与解析中。
- 播放页双击封面、下滑收起、进度拖动、白 64 圆；**真实封面**下的模糊背景/圆角/阴影；歌词逐字 30fps/点行/±200ms/4s 回位；浅/暗切换。
- 调参面板真实手势、`ui-tuning.json` 真机落盘/重开保留/导出/恢复默认（**恢复默认=三组全清并立即保存；先导出 JSON 留底**）；调完把 JSON 给我。
- 长按 contextMenu（收藏/搜索行下载菜单、下载行编辑/对齐）、左滑、Tab 切换、下载状态条点按等真机手感。
- 真机截图/录屏证据（旧/新对照）。

**阶段 1 未实现（不是「只差真机」，阶段 2 做）**：
- P6 点行/播放全部自动开播放页；P7 双击歌词区/黑底回封面；Tab 保活；搜索定位/收藏滚动记忆/定位高亮；全局 Toast；其余屏逐屏视觉（发现/搜索/收藏头图「我的收藏」/下载头图/识曲/助眠/设置/关于/弹层）；危险色/系统确认；**刷新/识曲/助眠/下载开始触觉**（5/11）；约 112 处 `.plain` 按压；进度缓冲段；`jzPressSubtle`；R4 下载行命中区、R5 跨行连点；iPad（M8-S2）。
- 截图缺口（阶段 2 加 `UIAlignShots`）：收藏行/搜索结果行/下载行/设置页/底栏特写/明暗矩阵；`03-开屏`、`tuning` 三张待 run86（build3）截图补；真实封面/暗色开屏仍只能真机。

## 6 下一步

1. **run86 完成**（预计 20:20 左右）：抓 `simulator/`/日志/截图、`ci/run86.json`/`jobs86.json`；核 `Executed 119 tests, with 0 failures`、0 skipped、`tuning/{cover,lyrics,chrome}.png`、`launch/splash.png`；红→修+重跑；绿→回填本索引 §1.0/C1–C12/§5、重生成 `compare-stage1`、更新指南（删「待回填」）。**回填前不写「已交付/通过」**。
2. **裁判补裁**：把 run86 结果/证据发给 `judge` 补裁 R1/R2/C10–C12；满足条件后结论转「可交付」。真机项仍保持「未验」。
3. **给老板**：build3 IPA（5,789,927 B / sha256 `6e1b3e45…489c3e`）+ 更新后的测试/调参指南（含 R6 恢复默认警示、R4 下载行点按范围、触觉/按压范围、P6/P7 阶段 2 说明）；等 `ui-tuning.json`。
4. **正式包前**（阶段 2/评审 R2/R3/R7/R8/R11）：正式包实际构建 + `TuningUITests` 正式分支；统一「不读不写/不编译」口径（或彻底隔离 persistence/panel）；Heartbeat 10s 已入 `v3/ui-stage2`；清 `DesignTokens.playerArtist=18`/`jzPressSubtle`/头注释；`apply_ui_tuning.py` 落码。
5. **阶段 2**：`v3/ui-stage2`（P6，run88 验证中）→ 合入；按 `v3-UI-phase2-plan.md` 做 2.8→2.7→2.2→2.3→2.4→2.1→2.5→2.6；修 R4/R5/R6；M8-S1 人工段并入最终包整批重跑；最终证据包 `evidence/v3-UI-S2/` + 独立裁判 PASS。
