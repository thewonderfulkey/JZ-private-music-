# v3-UI 阶段 1 · 证据索引（测试包 v2.5.1 build 2）

> 状态（2026-12-20 17:45）：**run #85（build 2）gates/logic/ipa 绿、全量 UI 回归进行中（已知探针 6 败，将被 build 3 取代）；探针 run1 29/6 → 收口 → run2 33/3（Tuning、Import 编辑、下载编辑多选、冷启动深链已实测过；剩 2 条左滑测试辅助 + 1 条开屏不可读限制），run3 验证中；修正包 v2.5.1 build 3（run 86）待 run #85 全量结果后推送；老板真机测试/调参待进行**。
> 本轮定位：**给老板上手测试 + UI 调参的测试包**（不是最终验收）；老板调参定稿后我落码、去 `JZ_UI_TUNING`、重建正式包并跑最终全量回归/裁判/文档。
> 计划与边界：[`docs/dev/v3-UI-plan.md`](../../docs/dev/v3-UI-plan.md)；老板测试/调参说明：[`docs/dev/v3-UI-test-guide.md`](../../docs/dev/v3-UI-test-guide.md)；决策清单：[`docs/dev/v3-UI-ALIGN-INVENTORY.md`](../../docs/dev/v3-UI-ALIGN-INVENTORY.md)。

## 1 提交与 CI

| 项 | 值 |
|---|---|
| 分支 | `v3/m5-library` |
| 本次构建 commit | `0fb8ecfe`（修正 run 84 两处编译错 + 开屏退场交还外观 + 调参面板/封面 290 + 启动订阅下载角标）；前序 `d54c808a`（阶段 1 全部落码） |
| CI run | **#85** https://github.com/thewonderfulkey/JZ-private-music-/actions/runs/50601011043 |
| gates | ✅ success（静态闸 25 + 考试 25 + pbxproj + 旧线冻结） |
| logic | ✅ success（JZCoreKit **1530 tests / 0 failures**，基线 1530） |
| ipa | ✅ success（Release 未签名；版本 2.5.1 build 2；嵌入校验过） |
| simulator | ⏳ in_progress（全量 UI 118 条，约 90–100 分钟；结果回来后回填本节与 §4） |
| 首次失败记录 | run #84 `d54c808a` ipa/simulator 编译失败：`Typography.subheadline`（应为 `subtitle`）、`UIFont.TextStyle.caption`（应为 `.caption1`）；已在 #85 修复并验证 ipa 绿 |

CI 产物：
- `ci/run.json`、`ci/jobs.json`（run #85 元数据/四 job 结论）
- `ipa/JZ-Music-v2.5.1-0fb8ecf-r85-ios-unsigned.ipa`（5.5 MB；sha256 `d61b4993c47674f3…`）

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
- 说明：run #85（`0fb8ecfe`）**不含**上述收口，预计在 Downloads/Import/Splash/Tuning 上同样失败；其剩余 83 条（Discover/Settings/Sleep/Recognize/SystemSurface/SearchFocus）结果仍用于发现其它问题；全量结果回来后合并修复合入下一包并重跑。

### 1.2 探针 run 2（`probe/ui-stage1` 0b5d4641，36 条：33 过 / 3 败）

- **已修好并实测通过**：`TuningUITests`（面板 `.contain` → 三模式/滑块/保存/重开/恢复默认全过）、`ImportMetadataUITests.testBatchWriteback...`（下载行 92→72 + 行延迟收窄）、`DownloadsUITests.testEditModeMultiDeleteNeedsConfirm`（同上）、**新增 `SplashUITests.testColdStartPlayerDeepLinkWaitsForSplash`**（冷启动 `/player` 深链等开屏、开屏后打开播放页；开屏类 3 条中 2 条通过）。
- **剩余 3 败**：
  1. `DownloadsUITests.testRetryFailedRowLeavesFailedGroup`（左滑没有重试按钮）＋ `testSwipeDeleteCompletedRow`（左滑没有删除按钮）：**根因在测试辅助 `revealRow` 只等 `exists`**；SwiftUI `List` 会预取屏外行（树里存在但中心在屏幕外/被迷你条挡），`swipeLeft()` 落空——**不是左滑功能坏**（编辑多选/删除已过）。修：`revealRow` 改为滚到 `isHittable` 且 `midY` 在可见带（`250...app.height-180`）。
  2. `SplashUITests.testSplashHoldsUntilTapped`（开屏期间首页应不可读）：XCUITest 对 SwiftUI 的 `accessibilityHidden`/`.accessibilityElement(children: .ignore)` **隐藏树不敏感**（已知限制；仍列出 `tab.discover`）。代码侧保留 `allowsHitTesting(false)` + `accessibilityHidden` + 整树 AX 折叠；模拟器测试改验 **`tab.discover.isHittable == false`（不可点）**；「不可读」真机 VoiceOver 待走查（文档/FR-TRACE 如实标注，不把模拟器写成已验不可读）。
- **探针 run 3**（`probe/ui-stage1` 3f85e280；只跑 Downloads/ImportMetadata/Splash/Tuning 4 套件 ~17 条）验证上述两处修；结果见 `ci/probe-run3.log`（回填时更新）。

## 2 本地验证（WSL / 本机）

- `swift test --package-path ios-v3/Packages/JZCoreKit` → **Executed 1530 tests, with 0 failures**（+16：Appearance 浅色朱砂 1 + VisualPolicies 8 + SplashTimeline 7）。
- 静态闸：G01/G02/G03/G06/G12/G15/G19 绿；`check_pbxproj_v3.py` → 通过（132 对象 / 3 target）。
- `swiftc -parse`：Player/App/UI 测试改动文件全过（无语法错）。
- **IPA 包内核验**（Python 解包）：
  - `CFBundleShortVersionString=2.5.1`、`CFBundleVersion=2`；
  - `UILaunchStoryboardName=LaunchScreen`（+`~ipad`）、无 `UILaunchScreen`；`LaunchScreen.storyboardc/` 在包内；
  - `AppIcon60x60@2x.png`、`AppIcon76x76@2x~ipad.png` 在包内；`Assets.car` 在包内；
  - 二进制含 `ui-tuning.json`、`UI 调参`、`双击封面看歌词` → 调参入口/持久化与播放页新文案已编进 Release 测试包。

## 3 改动边界（三张单子，详见计划 §0）

- **允许改**：JZCore `AppearancePolicies` + 新 `VisualPolicies`/`SplashTimeline` + 测试；JZUI 令牌/按压/触觉/调参字体/行亮带/调参存储/`JZTabBar`/`SplashView`；JZFeatures 播放页/歌词/顶栏/快捷/进度/控制/MiniPlayer/SongRow/FavoriteButton/Favorites/Recent/DownloadRow/页面大标题/RootShellView；App 资源/Info/Version/JZMusicApp/AppContainer/`UITuningFilePersistence`/pbxproj；`Package.swift`（测试包 define）；UI 测试；文档/证据。
- **未动**：`ios/`（冻结）；JZDomain/JZMusicAdapters/JZPlatform/JZAudio；搜索/取流/播放队列/下载/本地库/迁移/存储/系统路由逻辑；既有错误文案（`FailureCopy` 只加调参 2 条）；设置键/数据格式。
- **小改但需登记**：`PlayerModel` 歌词偏移夹 ±2000ms（`MotionPolicies.lyricOffsetLimitMs`）；`DownloadModel.activeCount`（纯计算）；`AppContainer.startDownloadTasks` 加 `await downloads.start()`（幂等，冷启动角标）。

## 4 判据 C1–C12 当前状态（老板测试/调参前）

| # | 判据 | 当前证据 | 状态 |
|---|---|---|---|
| C1 | 浅色纸墨朱砂 + 暗色不变 + 对比度；AccentColor 明暗；根 tint | `AppearanceThemeTests` 绿（含“不是青绿”）；`AccentColor` 明暗两值；RootShellView `.tint(Palette.accent)` | ✅ 自动验（真机观感待老板） |
| C2 | 图标（旧耳机）+ LaunchScreen 纸底 + Info/pbxproj | IPA 包内核验（图标/启动屏/Info）；静态检查 | ✅ 自动验；真机桌面图标/冷启动逐帧**待老板** |
| C3 | 三拍开屏 1.50s + 跳过 + 冷却一次 + Reduce Motion 0.65s；固定浅色；开屏首页不可点/不可读 | `SplashTimelineTests`（7）绿；`SplashUITests`（2 条：HOLD+点击、SKIP 直进）在模拟器跑；真机录屏待做 | ⏳ 模拟器 + 老板真机 |
| C4 | TabBar 胶囊/仅选中出字/实心+弹/角标/触觉/安全区/标识 | 代码 + `JZMusicHelperUITests` 五 Tab；角标数据源启动订阅；真机观感/触觉待做 | ⏳ 模拟器 + 老板真机 |
| C5 | 按压/亮带/0.30s/触觉/Reduce Motion | 代码；`PlayerUITests`/`FavoritesUITests`/`DownloadsUITests`/`ImportMetadataUITests`/`DiscoverUITests` 行点击时序；真机亮带/触觉待做 | ⏳ 模拟器 + 老板真机 |
| C6 | MiniPlayer 浮卡/4 键含上一首/底部进度/解析中/spinner/标识 | 代码 + `FavoritesUITests`（迷你心形同步）、`Downloads`/`Recognize`/`Sleep`（打开播放页、播放键） | ⏳ 模拟器 + 老板真机 |
| C7 | 播放页封面态（深色/封面/双击/提示/4 快捷/进度/白 64/下滑/状态/标识） | 代码 + `PlayerUITests`（各面板/双击进歌词/进度/字号同步）；`DiscoverUITests`（标题/歌手/失败/队列）；真机手势/触觉/录屏待做 | ⏳ 模拟器 + 老板真机 |
| C8 | 歌词态（居中/30fps/三档/55%/点行/偏移 ±200/4s 回位/字号同步/标识） | 代码 + `PlayerUITests`（点行/回到当前/偏移归零/字号）；真机逐字/自动回位待看 | ⏳ 模拟器 + 老板真机 |
| C9 | 行补封面/行高/平台胶囊/亮带 | 代码 + 相关 UI 用例；模拟器截图 | ⏳ 模拟器 + 老板真机 |
| C10 | UI 调参（入口/三模式/实时/保存/导出/恢复/正式包不编译） | IPA 二进制含 `ui-tuning.json`/`UI 调参`；`TuningUITests`（入口→调圆角→保存→重开仍在→恢复默认）；正式包（去 define）待阶段 2 | ⏳ 模拟器 + 真机调参 |
| C11 | 回归（1530 逻辑 + 闸 + 旧 ios 未动 + UI 118 条） | 1530 逻辑绿；闸绿；旧线冻结绿；UI 全量 in_progress | ⏳ 模拟器 |
| C12 | 交付（测试包 + 说明 + 证据 + 对照） | IPA + 测试指南 + 本索引；旧/新对照图见 `docs/dev/ui-align-research/shots/`；真机截图/录屏待做 | ⏳ 部分 |

## 5 未验 / 待老板

本机无 Xcode、手机 USB 未连接、全能签服务不可达（`172.20.10.1:8080` 超时），以下**只能真机验**（老板测试或手机接回后我做）：
- 桌面图标（纸底黑耳机）、冷启动 0–2s 逐帧（无黑/白闪、三拍节奏、点跳过、回前台不重播、Reduce Motion）。
- 触觉（Tab/收藏/播放暂停/切歌/模式/歌词跳句/刷新/识曲）；按压缩放/压暗/亮带/0.30s 延迟手感；Tab 胶囊滑动/图标弹；MiniPlayer 4 键与浮卡。
- 播放页双击封面、下滑收起、进度拖动、白 64 圆播放键；歌词逐字 30fps/点行/±200ms/4s 自动回位；浅/暗外观切换。
- 调参面板真实手势、`ui-tuning.json` 真机落盘/重开保留/导出/恢复默认；调完把 JSON 给我（USB 拉取或导出分享）。
- 真机截图/录屏证据（旧/新对照）。
- **截图覆盖缺口**（阶段 2 补）：当前 CI 自动导出覆盖 `01-launch`（浅色首页）、开屏、播放页封面/歌词、调参三态、关于/深色发现；**收藏行/搜索结果行/下载行/设置页/底栏特写** 尚无自动截图 → 阶段 2 加一个 `UIAlignShots` 用例（明/暗 × 核心屏）并扩展 workflow 导出；真机录屏（开屏/按压亮带/Tab/播放页手势/歌词）待手机接回或老板提供。

## 6 下一步

1. 老板真机测试 + 调参（按测试指南 §3/§4）；把 `ui-tuning.json`（或「导出 JSON」/具体数值）发我。
2. 模拟器全量 UI 结果回来：若红→修（先区分代码回归 vs 用例预期）→ 重跑；绿→回填本索引 + 截图（`simulator/`）。
3. 调参定稿 → 写回 `VisualTuningValues` 默认值/令牌 → 移除 `Package.swift` 的 `JZ_UI_TUNING` → 正式包 → 阶段 2 其余屏/交互 → 全量回归 + 证据 + 独立裁判 PASS + FR-TRACE/需求/设计文档回填。
