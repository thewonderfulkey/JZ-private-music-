# v3-UI 阶段 2 · 证据索引（收尾批已落码；2026-12-20 21:32 建，23:00 更新）

> 状态：**阶段 2 收尾批已落码（本地 `e990a095`，未推 v3），probe/ui-stage2 子集探针与 run94 在跑；未交付**。本索引只写「已落码 / 已推 / 已跑 CI / 未验」；在「全量 UI 0 failed / 0 skipped + 证据归档 + 独立裁判 PASS」之前，不写「通过 / 已交付」。
> 计划：[`docs/dev/v3-UI-phase2-plan.md`](../../docs/dev/v3-UI-phase2-plan.md)；阶段 1 证据：[`evidence/v3-UI-S1/S1-EVIDENCE-INDEX.md`](../v3-UI-S1/S1-EVIDENCE-INDEX.md)；老板指南：[`docs/dev/v3-UI-test-guide.md`](../../docs/dev/v3-UI-test-guide.md)。

## 1 分支与提交

- 分支：`v3/m5-library`（`v3/ui-stage2` 已并入：merge `8cf3a0c5`）。
- **已推**（远端 `origin/v3/m5-library` = `853189d6`，2026-12-20 21:52 推）：

| 提交 | 内容 | CI 结果 |
|---|---|---|
| `01ee6c48` / `6fb6ae85` / `cec84bf9` | P6 点行/播放全部自动开页（随机不开；识曲无例外）；R4 下载行整行命中区；R5 跨行连点只留最后一次；R6 调参恢复默认按当前块；R11 清理 | run89（`cec84bf9`）：**122 过 / 2 败**（B 站第 5 行——分支没有小步拖动修法；R4 新用例断言写「已完成」，实际文案 `FailureCopy.downloadDone`「下载完成」） |
| `fd08dc15` / `d6db7314` / `18151617` / `d7fe07aa` | 收藏页 U51 大标题「我的收藏」+ 96 渐变头图；下载页 U55 96 头图 + 摘要（曲数·时长·体积，`DownloadListQuery.completedSeconds` + 单测）+ 歌手胶囊条；头图按钮 `.jzPress`；B 站第 5 行小步拖动 `revealBySmallDrag` | 合并进 `8cf3a0c5`（run90 被 run91 取消） |
| `8cf3a0c5` | merge `v3/ui-stage2` → `v3/m5-library`（3 个文档冲突已按两边最新内容解决） | run90 取消 |
| `4905f2fc` / `c6d88bbb` | U62 识曲四拍触觉（model→stage 同步）/ 结果卡入场 0.42/0.86 / 舞台图标 replace+stagePop；下载开始触觉；P7 双击歌词空白/加载空态/黑底回封面 + 用例 | run91（`d3d23e85`）：gates ✅ logic ✅ **ipa 编译失败**——`DiscoverListScaffold.swift:276 cannot find 'locateNotice' in scope`（删状态漏了一处赋值）；simulator 被 run92 取消 |
| `d3d23e85` | R4 用例文案改「下载完成」+ 上两行合批 | 同 run91 |
| `b5f9b4c3` | 修 `locateNotice` 残留 + **搜索页 U32/U34/U36/U37** + **U19/U53**（`JZToast`、`JZListLocator`、`ListLocate` 引擎、收藏/发现/搜索定位）+ U70/U68 危险色与遮罩 | run92：gates ✅ logic ✅ ipa ✅；**simulator 未跑完就被 run93 取消**（同分支推送）→ 无 UI 结论 |
| `77d15672` | 合并上表所有「随 77d15672」条目 | run93：gates ✅ logic ✅ ipa ✅（编译通过）；simulator 进行中 → 被 run94 并发取消（无 UI 结论） |
| `853189d6` | 合并上表 + 本地 10 笔（U24/U28 发现小项、下载面板 1.8s 自动收起、搜索联想过渡+等宽数字、U18 歌手胶囊 Reduce Motion、U61 识曲结果卡、S2 索引、指南预告、文档） | **run94 in_progress**（21:52 推；gates ✅ logic ✅ ipa ✅；simulator 跑中；run93 并发取消） |
| `e990a095` | **阶段 2 收尾批（本地，未推 v3）**：U21 Tab 保活/首访淡入/切换淡变 + 重入补位；U25 首页三榜单 3 行/页 + 圆点（DiscoverUITests 分页改写）；U52 收藏滚动记忆（SceneStorage + ScrollView/LazyVStack，含 `JZ_DEMO_FAVORITES_*` 测试钩子 + 新用例 `FavoritesScrollMemoryUITests`）；U47/U68 更多/音源 medium/large + 拖动条 + 纸底，下载面板过渡/圆角/纸底；U56 6pt 文件状态点（现有真值）；U59 编辑封面 72 预览/对齐图例/真实文件标签上下两行、批量写回卡片；U60 下载面板过渡 + Reduce Motion；U61 识曲历史/其他版本/结果卡视觉；U63 助眠视觉（预设 148×78/瓦片 74/满高 52 色块/自绘迷你滑杆/混音条 46/音量 sheet 220/顶部错误胶囊）；U65–U67 设置/关于/诊断视觉与 44pt 命中；U12/U18 范围无障碍（44pt/标签/提示/Reduce Motion 补门）；**正式包配置**：`JZ_UI_TUNING` 从 Package.swift 移除（G31 正式态 0 define）、`Version.xcconfig` → 2.5.2(4)、M5_SET_A/M8_SYS_ABOUT 版本钉值同步 | 本地提交 `e990a095`；`probe/ui-stage2`（+.github/workflows/ui-probe.yml，4 子集并行）运行中；**v3 全量待推** |

- **run94（`853189d6`）产物（22:10 归档）**：ipa artifact `JZ-Music-v3-m0-ios-ipa`（id 17369352984，5,842,564 字节）→ `evidence/v3-UI-S2/ipa/JZ-Music-v2.5.1-853189d-r94-ios-unsigned.zip`（sha256 `2837c3066c069451…`）；解压 `JZ-Music-v2.5.1-853189d-r94-ios-unsigned.ipa`（5,898,917 字节；sha256 `bb2fe2446b0d0776…`；22 条目）；Info.plist 实测 `CFBundleShortVersionString=2.5.1`、`CFBundleVersion=3`、`CFBundleIdentifier=com.jz.musichelper`（**仍是 build 3 版本号**，阶段 2 正式包前按计划升版）。simulator artifact 待跑完再抓。

- **已随 `853189d6` 推送**（2026-12-20 21:52；run94 验证中；本地与远端同步）：

| 提交 | 内容 |
|---|---|
| `ce7a83b3` | 文档：run93 推送状态 / S2 索引同步 |
| `5280870e` | U24 搜索胶囊右侧「四家一起找」+ U28 失败三角 `Palette.warning`（橙） |
| `2e8e12e5` | 文档 |
| `624a1c1f` | U47/U68 下载面板开始下载后 1.8s 自动收起（失败/待确认/选档不动；`downloadPanelAutoDismissSeconds` 首次接入） |
| `cb9b9bc6` | 文档 |
| `4a3ae8d6` | U16 搜索联想浮层过渡 0.34/0.90（Reduce Motion 只淡）+ U66 关于版本号/诊断条数等宽数字 |
| `2ae75b2b` | 文档 |

### 1.1 run94（`853189d6`）与 probe run5（`e990a095` + probe workflow）结果 + 红项收口（2026-12-20 23:5x）

- **run94（`853189d6`，iOS v3）**：gates ✅ / logic ✅ / ipa ✅；simulator ❌ **133 条 / 9 败 / 0 skip**（5250.4s）。失败（**全部在 `853189d6` 已存在，与收尾批无关**）：
  - `DownloadsUITests` 6：testArtistChipsFilterAndAllRestores（选周杰伦后没有晴天）、testEditModeMultiDeleteNeedsConfirm（编辑态没有稻香行）、testRetryFailedRowLeavesFailedGroup（重试后行不见了）、testSearchAndArtistFilterAreBothRequired（搜 yest 后没有 Yesterday）、testStatusLineAndSelectionCircleAreTappable / testSwipeDeleteCompletedRow（没有温柔行）；
  - `ImportMetadataUITests` 1：testBatchWritebackEntryOpensSheetAndShowsReport（编辑态没有 稻香 行）；
  - `SearchFocusUITests` 1：testScopePillsSwitchResultsAndEmpty（没有「综合」范围胶囊）；`SystemSurfaceUITests` 1：testOpenArtistOpensSearchWithResults（搜索范围没有选中「歌手」）。
  - 完整日志：`ci/run94-simulator-uitest.log`（artifact 里的 `build/v3-uitest.log`，1.4MB；artifact zip 17.39MB 与截图未入库，run94 被最终 run 取代）。
- **probe run5（run id 50640514390；head `17b942f2` = `e990a095` + 仅 probe 分支的 `ui-probe.yml`）**：4 子集并行，**134 条 / 12 败**：
  - `discover`：39 条 / 2 败（testBilibiliPageSearchKeepsOfficialRank：revealAndTap 读 frame 时快照 `No matches found`；testCachedFirstFrameHasContentNoSkeleton：滚动跳过了歌单广场 section——U25 页变短 + 整屏甩动）；
  - `shell-sleep`：29 条 / 2 败（SearchFocus+SystemSurface 的两条范围胶囊，与 run94 同源）；
  - `settings-recognize`：24 条 / 1 败（SettingsUITests 版本断言硬编码 `2.5.1 (3)`，实际 `2.5.2 (4)`）；
  - `player-download-favorites`：42 条 / 7 败（与 run94 同 7 条 Downloads/Import）。
  - 已验证通过的关键面：Sleep 12/12、Recognize 12/12、Player 6/6、Heartbeat 8/8、Favorites（含新 `FavoritesScrollMemoryUITests`）全过、Settings 10/11、Splash/Tuning/JZMusicHelper 全过、Discover 分页改写后 37/39（含三条分页队列用例）。
  - 探针日志/工件：`ci/r50640514390-probe_*.log`、`ci/r50640514390-ui-probe-*.zip`（`*.log` 内含 `Executed N tests` 与失败行）。
- **U21 隔离实验（run id 50643659653；`probe/ui-stage2-nou21` = `e990a095` 去 U21、RootShellView 回到 `853189d6`，只跑 Downloads+Import）**：17 条 / **7 败（与 run94/probe 同 7 条）** → 证明这 7 条不是 U21 引起；U21 保留。日志 `ci/r50643659653-downloads-import.log`。
- **根因判断（基于 run94 截图 + 日志）**：`d6db7314`（U55 下载页 96 头图 + 摘要 + 歌手胶囊 + 搜索行）把固定 header 加到约 380pt，而 run89（`cec84bf9`）是 U55 之前的树（`git merge-base --is-ancestor d6db7314 cec84bf9` = 1）；run90（含 U55 的合并）被 run91 取消，直到 run94 才第一次全量跑到 U55 → 下载页的 6+1 条失败是 U55 以来的既有测试假设失效：
  1. 搜索框聚焦 + 键盘时固定 header 把列表挤到 0 高（搜 yest 看不到结果）——**真 bug**；
  2. 测试 `app.swipeUp()` 从屏幕中心起手落在固定头图区（不滚列表），且整屏甩动越过行——**测试辅助假设失效**（不是筛选/删除逻辑坏）。
  3. 范围胶囊：`bb8da068` 把范围条包进横向 ScrollView 后 `search.scope` 容器标识盖住胶囊自己的 `search.scope.<raw>` → 2 条失败。
- **已落收口（未提交/未推，待二次探针）**：
  - `SearchHeader.scopeRow` 恢复 U32 的 `HStack + search.scope 容器`（去掉外层横向 ScrollView，保留胶囊 44pt）；
  - `DownloadHeader`：搜索框聚焦（`@FocusState`）时把「标题 + 96 头图 + 保存位置/编辑」整块高度收到 0（保留在视图树里、`accessibilityHidden`；搜索框不在条件块里，焦点不丢）→ 键盘上方留出列表结果区；
  - `DownloadsUITests` / `ImportMetadataUITests`：`revealRow` 改为**列表可见带内小步拖动**（先回顶再向下找；不再用从屏心起手的 `app.swipeUp()`），保留下来的行断言不变；重试用例改 `revealRow("七里香")`；筛选测试对首屏外的「晴天」改 `revealRow`；
  - `SettingsUITests` 版本断言改为格式 `\d+\.\d+\.\d+ \(\d+\)`（具体值由 CI ipa 出包闸判）；
  - `DiscoverUITests.scrollToHomeElement`：整屏甩动两遍找不到后回顶用小步拖动（修 U25 后跳过模块）；B 站整页用例的快照超时保持原 `revealAndTap`（未改；若二次探针复现再处理）。
- **待办**：二次 probe（验证上述 5 处收口）→ 全绿后推 `v3/m5-library` 最终全量（预计 ~95 分钟）→ 最终证据/裁判/出包。

## 2 阶段 2 逐项落地（诚实口径：已落码 ≠ 已验）

| U 项 | 状态 |
|---|---|
| U19 Toast | **部分（e990a095 本地）**：`JZToast` 组件 + 定位失败 Toast 1.8s（收藏/发现列表/搜索）；旧版「收藏 2.4s」只用于重复收藏/去重合并提示（v3 不做 N02 重复合并）、「发现 flash 1.4s」是旧版 B 站解析失败回调（v3 播放失败由播放页失败态承担）→ 不新增来源；其余来源未接 |
| U29 最近心形常显 | 已随 `853189d6` 推（run94 验证中） |
| U32–U34 / U36–U37 搜索 | 已随 `b5f9b4c3` 推（run92/94 验证）：U33 徽章（数据缺）不做；U37 历史仍是自适应网格；**e990a095 本地**：清空/搜索/范围/定位/历史 44pt 命中、范围条横向可滚、联想/失败 44pt 与 hint |
| U47 队列弹层 | 队列 detent（`84fa575f`）+ 下载面板 1.8s 自动收起（`624a1c1f`）已推（run94）；**e990a095 本地：更多/音源 medium/large + 拖动条 + 纸底**（更多保留自绘 sheet，属计划允许的「或小 detent」）；下载面板过渡/圆角/纸底 + Reduce Motion |
| U51–U53 收藏/最近 | U51 头图 + U53 定位（高亮/滑行/VoiceOver/Toast）已推（run94）；**e990a095 本地：U52 滚动位置记忆（SceneStorage `favorites.scroll.anchor` + ScrollView/LazyVStack + `scrollPosition(id:)`；新用例 `FavoritesScrollMemoryUITests`，DEBUG 测试钩子 `JZ_DEMO_FAVORITES_RESET/SEED`）** |
| U55–U60 下载 | U55 头图/摘要/歌手胶囊已推（run94）；**e990a095 本地**：U56 6pt 文件状态点（只读 `item.status/fileMissing/fileFacts/container` 现有真值）；U59 编辑封面 72 预览/对齐图例/「记录/文件」上下两行、批量写回卡片、存储自检「清理」危险色；U60 下载面板过渡/圆角/纸底（未改系统 sheet）；**U57 未做**；U59「恢复自动/来源/待确认/原文件名/绿蓝图例」因缺 Model/令牌未做 |
| U61–U62 识曲 | U62 触觉/入场/图标 replace 已推（`4905f2fc`，run94）；U61 结果卡已推（`853189d6`）；**e990a095 本地**：历史改用 `SongRow`（52 封面/亮带/0.30s）、空态「第一次用？」纯文本提示、其它版本行 44 封面/行高 72、无匹配/无权限/失败文字按钮与 44pt、倒计时环/replace Reduce Motion 补齐 |
| U63–U64 助眠 | 触觉/按压/分类过渡已推（`da988431`/`f40f2c1c` 本地？随 853189d6 已推）；**e990a095 本地**：U63 视觉（预设 148×78/瓦片 74/满高 52 色块/自绘 11pt 迷你滑杆/混音条 46/音量 sheet 220/顶部错误胶囊/分类切换 0.26）；下载勾用 accent 替代旧系统绿（无 success 令牌） |
| U65–U67 设置/关于 | 危险红/系统 `.alert` 已随 `57be08a4` 推（run94）；**e990a095 本地**：说明入卡片、等宽数字、关于卡片化、诊断页内 34 标题、44pt 命中/提示、恢复行整行可点 |
| U68 弹层统一 | 遮罩 0.45 已推；**e990a095 本地**：队列/更多/音源 medium/large + 拖动条 + 纸底；下载面板圆角/纸底/过渡；更多保留自绘（不改成系统 Menu）；批量写回/自检/导入/编辑 detent 未统一 |
| U70 危险动作 | 危险色 + 系统确认已推（run94）；**e990a095 本地**：存储自检「清理」改危险色（仍系统 confirmationDialog）、批量写回失败行卡片；下载删确认（自绘）/其它删除入口保持 v3 流程，未统一 |
| U71 文案 | 保持 v3 文案 |
| U12/U18 无障碍/Reduce Motion | 新增代码已 gate Reduce Motion；**e990a095 本地**：搜索/识曲/设置/关于/诊断/助眠/下载等范围补 44pt 命中、标签/hint/value、动态字体检查、Tab 选中 trait/封面进歌词原有保留；**全量 VoiceOver/AX5 真机走查未做** |
| P6/P7/P12 | P6/P7 已推（run94）；P12 余项：收藏滚动记忆（U52，e990a095 本地）、其它列表定位/Toast（`JZListLocator` 已用）、Tab 保活（U21，e990a095 本地） |
| U21 Tab 保活 | **e990a095 本地**：已访问 Tab 保活（ZStack + opacity/allowsHitTesting/AX 折叠）+ 0.26 交叉淡变 + 首访 0.22 + 重入补位（discover start/downloads refreshFilePresence/recognize loadHistory/settings refresh）；SystemSurface 1 条断言改验「发现页入口不可点」（XCUITest 隐藏树限制）；待 CI |
| U25–U28 / U31 发现页 | U24/U28 已推（run94，`5280870e`）；`ListLocate` 已推；**e990a095 本地：U25 酷我/网易/B 站 3 行/页 + 圆点（`DiscoverPagedRows`，点行仍整列 21/20 队列；DiscoverUITests 分页改写）**；**未做**：U26 榜单 96 品牌标、U28 其余空/骨架视觉、U31 不改（保持） |
| 调参定稿 / 正式包 | **e990a095 本地**：老板 `ui-tuning.json` 未到 → 以现存默认值（=旧版实测参数）定稿；`JZ_UI_TUNING` 已从 `Package.swift` 移除（G31 正式态 0 define）；`Version.xcconfig` 2.5.2(4)；M5/M8 场景版本钉值同步；**正式包 CI / 最终证据 / 裁判待做** |

## 3 未验 / 风险（本索引随每轮更新）

1. **run94（`853189d6`）在跑**：simulator 自 22:04 起跑，预期约 90 分钟；覆盖此前全部已推阶段 2 内容。**probe/ui-stage2 在跑**（本地 `e990a095` + 仅 probe 分支的 `.github/workflows/ui-probe.yml`，4 个子集并行：Discover / Sleep+Search+SystemSurface+Tuning+Splash / Player+Heartbeat+Downloads+Import+Favorites+FavoritesScrollMemory / Settings+Recognize+JZMusicHelper），用于先拿到 e990a095 的编译与 UI 子集信号；**v3 全量待推**。
2. **e990a095 未本地编译**（本机无 macOS）：48 个改动 Swift 文件已过 tree-sitter 语法解析（0 ERROR）与 28 闸+28 考（本机 111.0s）；类型/链接以探针与 CI 为准。若探针红，先在 probe 分支修（不取消 run94），绿后再把最终树推到 v3 全量。
3. **真机 0 验**：阶段 2 所有视觉/触觉/手势都只有代码 + 闸 + CI 模拟器（待）；真机触觉/亮带/双击/下滑/助眠触觉、AX5 大字/VoiceOver、新旧并排截图/录屏、M8-S1 人工段均未验。
4. **独立裁判**：阶段 2 尚无独立裁判文件；阶段 1 裁判（`evidence/v3-UI-S1/judge-stage1.md`，19:07）是「有条件可交付」，条件（run86 0/0）由阶段 2 全量 0/0 收口替代。
5. **调参 JSON 未到**：以现存默认值（=旧版实测参数）定稿，`JZ_UI_TUNING` 已移除；最终包不再带调参入口（`TuningUITests` 正式分支守「无入口/面板/保存/导出」）。
6. **已知未做（不写成已完成）**：U26 榜单 96 品牌标、U28 其余空/骨架视觉、U57 工具栏/多选条/未对齐明细视觉、U59「恢复自动/来源/原文件名/绿蓝图例」（缺 Model/令牌）、U19 其余 Toast 来源、U68 编辑/自检/导入/批量写回 detent 统一、无源置灰（N03）/我的歌单（N01）/iPad（M8-S2）。
7. **旧 run86 simulator 产物已归档**：`evidence/v3-UI-S1/ci/r86-simulator-evidence.zip` + `simulator/`（68 截图 + 7 日志，22:05）；S1 条件 2 已满足，条件 1 由阶段 2 全量 0/0 替代。
