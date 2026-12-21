# v3-UI 阶段 2 · 证据索引（收尾批已落码；2026-12-20 21:32 建，23:00 更新）

> 状态：**已交付。最终全量 run #102（`881bdb21`；run id 50697816641）四绿：gates（28+28+旧线冻结+自检）/ logic 1536/0（基线 1536）/ ipa（CI audit 16/16）/ simulator 136 条 / 0 failed / 0 skipped（5389.0s）；独立裁判复审 PASS（`judge-stage2.md` §8：C1–C5 全部闭合、最终包可交付）；最终包 `JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa`（5,932,234 B；sha256 `e5c0bbff…`）已于 2026-12-21 10:10 发 IPA 发布群（`file message: om_x100b7dbce4d6bca4c14d2948805ff3f`；md5 `192C1C36…`）。真机未验/未做项见 §3。**
> 计划：[`docs/dev/v3-UI-phase2-plan.md`](../../docs/dev/v3-UI-phase2-plan.md)；阶段 1 证据：[`evidence/v3-UI-S1/S1-EVIDENCE-INDEX.md`](../v3-UI-S1/S1-EVIDENCE-INDEX.md)；老板指南：[`docs/dev/v3-UI-test-guide.md`](../../docs/dev/v3-UI-test-guide.md)。

## 1 分支与提交

- 分支：`v3/m5-library`（`v3/ui-stage2` 已并入：merge `8cf3a0c5`）。
- **当前远端**：`origin/v3/m5-library` = `881bdb21` + 后续 `[skip ci]` 文档/证据/裁判回填提交（`HEAD == origin`）。
- **已推（历史时点）**：2026-12-20 21:52 推 `853189d6`（run94 时代）；下表为当时已推内容与结果，后续提交见 §1.1 与文末。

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

- **已随 `853189d6` 推送**（2026-12-20 21:52；run94（历史）；本地与远端同步）：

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
- **二次探针与后续（2026-12-21 00:5x）**：
  - **probe run7（run id 50646608654；head `a402de69` = `21c4857b` + probe workflow）**：4 子集 134 条。
    - `player-download-favorites` 42 条：**Downloads 6 条 + Import 批量写回全部转绿**（`DownloadsUITests` 12/12、Import 4/5）；新暴露 2 条测试侧 flake：FavoritesUITests.testLocateToastWhenFilteredOut（1.8s Toast 的 exists→label 两次快照跨越消失点，抛 `No matches found`）、ImportMetadataUITests.testDownloadMoreMenuShowsImportEntryAndOpensSheet（`downloads.more` 的 Other 34×34 走 AX scroll-to-visible 失败）。
    - `discover` 39 条：probe run5 的 2 条**转绿**（scrollToHomeElement 回顶小步兜底 + B 站整页）；新暴露 2 条：testBilibiliModuleDisplayIdentityAndQueue（`scrollToHomeElement` 在整屏甩动后查到 viewAll 一次、下一次快照已卸载 → `exists` 瞬态）、testDarkAppearanceDiscoverS2Readable（同型：B 站行瞬时存在）；
    - `shell-sleep` 29 条：范围胶囊 2 条仍红 → 根因不再是横向 ScrollView（已回退），而是 **`b5f9b4c3` 起 `scopePills` 容器上的 `accessibilityIdentifier("search.scope")` 盖住胶囊自己的 `search.scope.<raw>`**（该搜索页改动此前没有完整 UI 跑过：run92/93 取消、run94 用的是带 ScrollView 的变体）。
    - `settings-recognize` 24 条：SettingsUITests 版本断言（regex）**转绿**；剩 RecognizeUITests.testCoverFallsBackToPlatformOriginal 1 条偶发（结果播放键点后 0.6s 就 openPlayer() 可能先点迷你条；主结果用例有等 P6 自动开页，cover 用例没有）。
  - **probe run8（run id 50650831960；head `cde7a8bb` = `9da65449` + 仅搜索复验 workflow）**：SearchFocusUITests + SystemSurfaceUITests + Recognize cover 用例 = **14 条 / 0 失败**（`ci/r50650831960-search-scope.log`：`Executed 14 tests, with 0 failures`）→ **移除 `scopePills` 容器 id 生效**；Recognize cover 未带测试加固也通过，确认其为偶发。
  - **测试加固（`a95c344c`）**：Favorites Toast 改「谓词单查询（存在且文案对）」；Import 工具栏「⋯」改按坐标点（不走 AX scroll-to-visible）；Discover `scrollToHomeElement` 加 `homeStableExists`（连续两次快照都在才算找到）；Recognize cover 与主结果用例同款：先等 `player.close` 出现（P6 自动开页）再 openPlayer。
  - **run96（`9da65449`）被 run97 取代取消；run97（run id 50651938721；head `a95c344c`）**：gates ✅；**logic ❌ 1536 条 / 1 败**——`HeartbeatEngineTests.testFallbackListOrderKeepsNoticeAndDoesNotAdoptSeed`（`waitUntil(10s)` 等 notice 清空在慢 runner 上超时；run #86 同型抖动加过一次 4s→10s）；ipa/simulator 被跳过。**修（`9b820ede`，测试同步）**：先 `waitForPlanningIdle(timeoutMs: 30_000)` 再 `waitUntil(timeoutMs: 30_000)` 等 notice 清空（绿时立返）。日志 `ci/r50651938721-logic*.log`。
  - **run98（run id 50652652267；head `9b820ede` = `a95c344c` + heartbeat 测试等待修复）**：**gates ✅ / logic ✅（1536 条，heartbeat 用例转绿）/ ipa ✅ / simulator ✅（134 条 UI / 0 failed / 0 skipped；6469.7s）**。日志：`ci/r50652652267-{gates,logic,ipa,simulator}.log`、`ci/run98-simulator-uitest.log`（全量 UI 日志）；工件：`ci/r50652652267-v3-simulator-evidence.zip`（15,413,238 B；sha256 `396bc91ad06d7ac0443c25aa5446a48fff23905f02ad331654b8f1601ecbb32d`；74 条目 = 67 png + 7 log；`testzip` 无坏块）→ 解压 `simulator-r98/`（无 tuning 截图；TuningUITests 正式分支通过）。IPA：`ipa/JZ-Music-v2.5.2-9b820ed-r98-ios-unsigned.ipa`，5,924,455 B；artifact zip 5,867,259 B；sha256 `259d8584cc454150f87a329f7131fd04e37f5cb4ebb9c14252cdf6f274f1ca5a`。
    - **IPA 包内核验（本机 `tools/dev/audit_ipa_v3.py`）**：`ipa-audit-r98.json` 全部 ✅（App=2.5.2 / build 4 == xcconfig；Widget 2.5.2(4)、bundle id `com.jz.musichelper.widgets`；App bundle id、URL scheme `jzmusic`、后台音频、方向、无 entitlements/App Group/CarPlay、Widget 可执行文件 2,689,064 B）。
    - **与上一包不同**：`check_ipa_identity.py --new <r98> --against <r94>`：主二进制 19,372,496 B `01c6e93a08a250c2` vs 19,150,976 B `e5134b02325bdd78` → ✅「包内二进制与所有历史包不同」。
    - 最终包归档：`ipa/JZ-Music-v2.5.2-9b820ed-r98-ios-unsigned.ipa` + `.zip`。
- **独立裁判（`judge-s2`，2026-12-21 03:1x；`judge-stage2.md`）**：**有条件 PASS**——run98 四绿/包里核验/无越界改底层/无第二套真值/真机未验如实披露均成立；阻断「PASS」的条件 C1–C5：
  - C1 旧线冻结假绿（`BASE="$(cat frozen-baseline.txt)"` 读进注释 → `fatal: bad revision` 被 `|| true` 吞；`verify.sh` 也不含旧线冻结）；+ UI 0 skip 闸缺失；+ IPA audit/identity 不在 CI（低）。
  - C2 logic 基线 `test_baseline.txt` 仍 1530，实际 1536。
  - C3 文档 6 处写「搜索范围条横向可滚」但代码是固定 HStack（虚报）；U42 进度缓冲段（0.34）未做且未进未做清单；R8/R9 测试覆盖缺口、R10 截图覆盖缺口未披露；R13 旧证据路径/M5·M8 pin 措辞/`device_system_evidence.py` 2.5.0；R11 下载面板拖动条是装饰。
  - C4 U21 保活后已 push 的「最近播放」页切 Tab 返回不重读（R5）：修（重跑全量）或登记已知限制。
  - C5 文档/证据/裁判文件未提交；`HEAD` 仍 `9b820ede`。
- **条件收口（提交 `7dfb7caf`；run99 运行中）**：
  - C1：新建 `tools/dev/check_ios_frozen.sh`（首行非注释取 BASE、`git rev-parse` 校验、`git diff` 不再 `|| true`）与 `check_ios_frozen_selftest.sh`（不 checkout 的轻量临时提交篡改 `ios/` 必红；~3s；干净树必绿；输出须列被篡改文件）；`verify.sh gates()` 与 workflow gates job 接入；CI UI 步骤加 `Test Case '.*' skipped` 红闸 + 通用 `Executed [0-9]+ tests?, with 0 failures`；ipa job 加 `audit_ipa_v3.py` 并把 `build/ipa-audit.json` 入 artifact；`simulator` timeout 140→160。
  - C2：`min_tests=1536`。
  - C4：**修**而非登记——`Shell/TabReentrySignal.swift`（`\.tabReentryTick` 重入信号，纯视图事件）+ `RootShellView` 重入时自增并经环境下发 + `RecentPlaysScreen` `.onChange(of: tabReentryTick)` 重读 `store.recentPlays()`；新增 `DiscoverUITests.testRecentPageRefreshesAfterTabReentry`（最近页 → 设置清空最近播放 → 切回发现：仍在最近页且旧行消失/空态/条数 0 → 返回首页 section 消失）。
  - R11：`DownloadPanel` 拖动条改为真可下拉关闭（视觉仍 36×4，热区 20pt，阈值 32pt 收 metrics；VoiceOver label/hint/id `sheet.download.handle` + `accessibilityAction` 关闭）；新增 `DownloadsUITests.testDownloadPanelDragHandleDismisses`（拖拽关 + 「关闭」路径回归）。
  - 本机已验：tree-sitter 6 文件 0 ERROR；28 闸+28 考（109.2s）；pbxproj；YAML safe_load；冻结闸+自检（WSL 3s）；`device_system_evidence.py --selftest` 45 PASS。
  - C3：文档更正与漏项补登已完成（`横向可滚` 0 残留；U42/R8–R10/R12/R13 已登记/修正；`device_system_evidence.py` 2.5.2/4；guide 指向完整清单）；**文档 run 数字/最终包由 `judge-s2` 复审前统一回填为 run102（`[skip ci]`）**。
  - C5：docs + 证据 + 裁判文件提交（`[skip ci]`，`HEAD == origin`，`git diff 881bdb21..HEAD -- ios-v3` 为空；`ipa/`、`ci/*.zip` 按 .gitignore 不入库，记 sha256）；复审结论与发送记录在裁判/发送后追加 `[skip ci]` 提交。
- **run99（`7dfb7caf`；run id 50671574405；136 条）**：gates ✅（冻结闸+自检、28 闸+28 考、pbxproj）/ logic ✅（1536/0，基线 1536）/ ipa ✅（**CI 内 audit 16/16**，`build/ipa-audit.json` 入 artifact；IPA `JZ-Music-v2.5.2-7dfb7ca-r99-ios-unsigned.ipa`，5,932,254 B，sha256 `92a3969449bf354ce2a3f00a8fff3a37f1fb5e124d4cd5aedef00992972a1510`；二进制 `1a60bbb5…` 19,413,656 B，与 r98 不同）/ simulator ❌ **136 条 / 2 败 / 0 skip**：`testBilibiliPageSearchKeepsOfficialRank`（`revealAndTap` 读 frame 竞态）、`testBilibiliPeriodSheetSwitchesPeriod`（`scrollToHomeElement` 瞬态 exists）——都在 B 站 `discover.viewAll.bilibiliChart`（首页最底部 + 分页后变短 → 整屏甩动把它瞬态带过又卸载）；**其余 134 条全过**，含新用例 `testRecentPageRefreshesAfterTabReentry`（49.2s passed）、`testDownloadPanelDragHandleDismisses`（21.2s passed）、Tuning 正式分支 passed；日志 `ci/run99-simulator-uitest.log`、`ci/r50671574405-*`；工件 15,288,876 B（`ci/r50671574405-v3-simulator-evidence.zip`）。
  - 修（`6aeb414c`，仅测试文件）：新增 `scrollFromTopToHittable`（从首页顶部小步 `smallDrag` 扫到 `exists && isHittable`，不读 frame、不整屏甩动）；`openBilibiliPage`、`testBilibiliModuleDisplayIdentityAndQueue`、`testBilibiliPageFailureRetries` 改用它；`homeStableExists` 惯性等待 0.3→0.8s。
  - **run100（`6aeb414c`；run id 50683989149）**：gates ✅；**logic ❌ 1536/1**——`HeartbeatEngineTests.testRestoreNotInterestedClearsAndAllowsArtistAgain`（恢复后第二首应为 o2 却成 h2）；simulator/ipa 被跳过。根因（WSL 复现）：测试在首轮 lookahead 只填到 `[o1]` 时就 `consumeNext()`，补位规划会按「当前曲 o1 的歌手」避开 o2 重排成 `[h2, o2]`；且恢复前未等补位排满 `[o2, h2]`。日志 `ci/r50683989149-logic*.log`。
  - 修（`8c115cce`，仅测试）：该用例先 `waitForUpcoming(2)` 等首轮 lookahead 排满 `[o1, o2]` 再消费首曲；消费后仍 `waitForUpcoming(2)` 等补位把 `[o2, h2]` 排好再恢复；恢复后不依赖 planDelay 窗口。**WSL 复验：该用例 20/20 通过；`verify.sh --logic-only` 1536/0/0（基线 1536）。**
  - **run101（`8c115cce`；run id 50685885282）**：gates ✅ / logic ✅（1536/0，基线 1536）/ ipa ✅（IPA `JZ-Music-v2.5.2-8c115cc-r101-ios-unsigned.ipa`，5,932,252 B，sha256 `fd2c5788…`，audit 16/16，artifact 5,876,294 B）/ simulator ❌ **136 条 / 1 败 / 0 skip**：`testNeteaseSubRowCardsAndDetailActions`（`scrollToHomeElement("discover.viewAll.playlistSquare")` 整屏甩动把底部的歌单广场/网易子行瞬态带过；line 1600「发现页没有歌单广场」）；**其余 135 条全过**，含新用例 `testRecentPageRefreshesAfterTabReentry`（62.0s passed）、`testDownloadPanelDragHandleDismisses`（27.7s passed）、B 站两条修复用例（`testBilibiliPageSearchKeepsOfficialRank` 51.6s passed、`testBilibiliPeriodSheetSwitchesPeriod` 37.5s passed）、Tuning 正式分支 passed；日志 `ci/run101-simulator-uitest.log`、`ci/r50685885282-*`；工件 15,249,619 B。
  - 修（`881bdb21`，仅测试文件）：`scrollToHomeElement` **全部改为小步扫描**（`smallDrag` 约 1/8 屏/步；先向下扫，未找到则回顶再扫；不再用 `app.swipeUp()` 整屏甩动），彻底消除「底部懒加载模块瞬态 exists→卸载」竞态（probe5/7、run99 B 站、run101 歌单广场同一类）；`homeStableExists` 等 0.8s 稳定。
  - **run102（`881bdb21`；run id 50697816641）**：gates ✅ / logic ✅（1536/0，基线 1536）/ ipa ✅（IPA `JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa`，5,932,234 B，sha256 `e5c0bbff79d509af1dcf6f299b4b13272cac80ce61328957cfa8e576f7dd11f2`；artifact 5,876,273 B；audit 16/16；二进制 `1a60bbb59f9bca2d` 19,413,656 B = 与 r99/r101 相同〔r100–r102 只改测试〕、与 r98 `01c6e93a…` / r94 `e5134b02…` 不同）/ simulator ✅ **136 条 UI / 0 failed / 0 skipped**（5389.0s；新用例 `testRecentPageRefreshesAfterTabReentry` 51.1s passed、`testDownloadPanelDragHandleDismisses` 20.4s passed；B 站两条 52.2s/39.0s passed；`testNeteaseSubRowCardsAndDetailActions` 76.8s passed；TuningUITests 正式分支 passed；无 skip）；日志 `ci/run102-simulator-uitest.log`、`ci/r50697816641-*`；工件 15,414,651 B（sha256 `4cb7e6c26e08b3efd2a388884a0be1ecbd98727fa67626d5ae291a38efeb5fce`；74 条目 = 67 png + 7 log；testzip 无坏块）→ `simulator-r102/`；无 tuning 截图。**run102 = 最终全量 run（四绿）；产品代码自 run99 起未变（r100–r102 仅测试）。**
- **独立裁判复审（第二轮，`judge-s2`，2026-12-21 10:0x；`judge-stage2.md` §8）**：**PASS**——C1–C5 全部闭合；未发现新的越界改底层、旧 `ios/` 改动、第二套真值、虚报或阻断性漏项；**最终包可交付、可发 IPA 群**。复审独立核验：run102 四绿/136 条 0 failed 0 skipped/无 skip、IPA 5,932,234 B `e5c0bbff…` audit 16/16、`check_ipa_identity` 对历史包/r98/r94 均不同、`testRecentPageRefreshesAfterTabReentry` 51.149s 与 `testDownloadPanelDragHandleDismisses` 20.376s passed、134 条旧用例全保留、本机 `check_ios_frozen*.sh` + `verify.sh --gates-only` 56 项全绿（282.1s）、冻结/自检全过；C3 指定项闭合、未把未验写成已验。**首轮 §0–§6 记录保留作审计轨迹；最终口径以 §8 为准。** 非阻断残留（已在本次提交顺手处理/登记）：S2 §2/§3 旧状态句清理；FR-TRACE `SplashUITests（2）`→3、plan `:87`/`:51` 旧句；U21 重入信号只接了 Recent（推入的播放诊断页/搜索历史在切 Tab 返回后仍可能不重读——登记为已知限制，下一包补）；`simulator-r98/r102/logs` 7 个日志被 `logs/` 规则忽略（本次 `-f` 补入库）；R14 `check_ipa_identity` 仍为人工脚本。
- **最终包已发群（2026-12-21 10:10:36；Asia/Shanghai）**：`python tools/notify/lark.py --title "JZ音乐助手 v2.5.2 (build 4) 正式包（UI 对齐阶段 2 收尾）" --file evidence/v3-UI-S2/ipa/JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa --name JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa` → `file message: om_x100b7dbce4d6bca4c14d2948805ff3f  name=JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa  md5=192C1C36C979D89FB20D0F79C51CABD3` / `OK`；群 `oc_7415e1f3f566578d75b858996e5b39e8`（音乐软件开发 = IPA 发布群）；`lark_fetch` 复核：`[12-21 10:10:41] file id=om_x100b7dbce4d6bca4c14d2948805ff3f sender=cli_aa7f82d1 — JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa (5932234 B)`。文件 5,932,234 B；sha256 `e5c0bbff79d509af1dcf6f299b4b13272cac80ce61328957cfa8e576f7dd11f2`；md5 `192C1C36C979D89FB20D0F79C51CABD3`。

## 2 阶段 2 逐项落地（诚实口径：已落码 ≠ 已验）

> 历史口径说明：本表「`e990a095` 本地 / `run94` 验证中」是 2026-12-20 收尾批落码时的状态；这些改动随后续提交（`21c4857b`/`9da65449`/`7dfb7caf`/`881bdb21`）全部推上，并在 **run102 全量通过（136/0/0）**；最终状态见 §1.1/§3。

| U 项 | 状态 |
|---|---|
| U19 Toast | **部分（e990a095（run102 已验证））**：`JZToast` 组件 + 定位失败 Toast 1.8s（收藏/发现列表/搜索）；旧版「收藏 2.4s」只用于重复收藏/去重合并提示（v3 不做 N02 重复合并）、「发现 flash 1.4s」是旧版 B 站解析失败回调（v3 播放失败由播放页失败态承担）→ 不新增来源；其余来源未接 |
| U29 最近心形常显 | 已随 `853189d6` 推（run94，历史） |
| U32–U34 / U36–U37 搜索 | 已随 `b5f9b4c3` 推（run92/94 验证）：U33 徽章（数据缺）不做；U37 历史仍是自适应网格；**e990a095**：清空/搜索/范围/定位/历史 44pt 命中、联想/失败 44pt 与 hint；**范围条是固定 HStack**（曾尝试横向 ScrollView，因容器 id 盖住胶囊标识/测试失败回退；标准字号 4 胶囊 + 定位可放下，**AX5 横向溢出未验**）；`search.scope` 容器 id 已移除（子胶囊 `search.scope.<raw>` 才可查） |
| U47 队列弹层 | 队列 detent（`84fa575f`）+ 下载面板 1.8s 自动收起（`624a1c1f`）已推（run94）；**e990a095（run102 已验证）：更多/音源 medium/large + 拖动条 + 纸底**（更多保留自绘 sheet，属计划允许的「或小 detent」）；下载面板过渡/圆角/纸底 + Reduce Motion |
| U51–U53 收藏/最近 | U51 头图 + U53 定位（高亮/滑行/VoiceOver/Toast）已推（run94）；**e990a095（run102 已验证）：U52 滚动位置记忆（SceneStorage `favorites.scroll.anchor` + ScrollView/LazyVStack + `scrollPosition(id:)`；新用例 `FavoritesScrollMemoryUITests`，DEBUG 测试钩子 `JZ_DEMO_FAVORITES_RESET/SEED`）** |
| U55–U60 下载 | U55 头图/摘要/歌手胶囊已推（run94）；**e990a095（run102 已验证）**：U56 6pt 文件状态点（只读 `item.status/fileMissing/fileFacts/container` 现有真值）；U59 编辑封面 72 预览/对齐图例/「记录/文件」上下两行、批量写回卡片、存储自检「清理」危险色；U60 下载面板过渡/圆角/纸底（未改系统 sheet）；**U57 未做**；U59「恢复自动/来源/待确认/原文件名/绿蓝图例」因缺 Model/令牌未做 |
| U61–U62 识曲 | U62 触觉/入场/图标 replace 已推（`4905f2fc`，run94）；U61 结果卡已推（`853189d6`）；**e990a095（run102 已验证）**：历史改用 `SongRow`（52 封面/亮带/0.30s）、空态「第一次用？」纯文本提示、其它版本行 44 封面/行高 72、无匹配/无权限/失败文字按钮与 44pt、倒计时环/replace Reduce Motion 补齐 |
| U63–U64 助眠 | 触觉/按压/分类过渡已推（`da988431`/`f40f2c1c` 本地？随 853189d6 已推）；**e990a095（run102 已验证）**：U63 视觉（预设 148×78/瓦片 74/满高 52 色块/自绘 11pt 迷你滑杆/混音条 46/音量 sheet 220/顶部错误胶囊/分类切换 0.26）；下载勾用 accent 替代旧系统绿（无 success 令牌） |
| U65–U67 设置/关于 | 危险红/系统 `.alert` 已随 `57be08a4` 推（run94）；**e990a095（run102 已验证）**：说明入卡片、等宽数字、关于卡片化、诊断页内 34 标题、44pt 命中/提示、恢复行整行可点 |
| U68 弹层统一 | 遮罩 0.45 已推；**e990a095（run102 已验证）**：队列/更多/音源 medium/large + 拖动条 + 纸底；下载面板圆角/纸底/过渡；更多保留自绘（不改成系统 Menu）；批量写回/自检/导入/编辑 detent 未统一 |
| U70 危险动作 | 危险色 + 系统确认已推（run94）；**e990a095（run102 已验证）**：存储自检「清理」改危险色（仍系统 confirmationDialog）、批量写回失败行卡片；下载删确认（自绘）/其它删除入口保持 v3 流程，未统一 |
| U71 文案 | 保持 v3 文案 |
| U12/U18 无障碍/Reduce Motion | 新增代码已 gate Reduce Motion；**e990a095（run102 已验证）**：搜索/识曲/设置/关于/诊断/助眠/下载等范围补 44pt 命中、标签/hint/value、动态字体检查、Tab 选中 trait/封面进歌词原有保留；**全量 VoiceOver/AX5 真机走查未做** |
| P6/P7/P12 | P6/P7 已推（run94）；P12 余项：收藏滚动记忆（U52，e990a095（run102 已验证））、其它列表定位/Toast（`JZListLocator` 已用）、Tab 保活（U21，e990a095（run102 已验证）） |
| U21 Tab 保活 | **e990a095（run102 已验证）**：已访问 Tab 保活（ZStack + opacity/allowsHitTesting/AX 折叠）+ 0.26 交叉淡变 + 首访 0.22 + 重入补位（discover start/downloads refreshFilePresence/recognize loadHistory/settings refresh）；SystemSurface 1 条断言改验「发现页入口不可点」（XCUITest 隐藏树限制）；待 CI |
| U25–U28 / U31 发现页 | U24/U28 已推（run94，`5280870e`）；`ListLocate` 已推；**e990a095（run102 已验证）：U25 酷我/网易/B 站 3 行/页 + 圆点（`DiscoverPagedRows`，点行仍整列 21/20 队列；DiscoverUITests 分页改写）**；**未做**：U26 榜单 96 品牌标、U28 其余空/骨架视觉、U31 不改（保持） |
| 调参定稿 / 正式包 | **e990a095（run102 已验证）**：老板 `ui-tuning.json` 未到 → 以现存默认值（=旧版实测参数）定稿；`JZ_UI_TUNING` 已从 `Package.swift` 移除（G31 正式态 0 define）；`Version.xcconfig` 2.5.2(4)；M5/M8 场景版本钉值同步；**正式包 CI / 最终证据 / 裁判待做** |

## 3 未验 / 风险（本索引随每轮更新）

1. **最终 CI**：run #102（`881bdb21`，run id 50697816641）四绿：gates ✅（28 闸+28 考 + pbxproj + 旧线冻结 + 篡改自检）/ logic ✅（1536/0，基线 1536）/ ipa ✅（CI 内 audit 16/16）/ simulator ✅（**136 条 UI / 0 failed / 0 skipped**，5389.0s）。工件/日志/截图见 §1.1 与 `simulator-r102/`（首轮候选 run98/134 条见 §1.1 历史与 `simulator-r98/`）。
2. **真机 0 验（无 USB）**：触觉/亮带手感、开屏 0–2s 录屏、AX5 大字/VoiceOver 真机走查、明暗/新旧并排截图/录屏、M8-S1 人工段（Widget/快捷指令/车载/通知/导出诊断/深链/关于）均**未验**；不写成已验。
3. **独立裁判**：`evidence/v3-UI-S2/judge-stage2.md` — 首轮（run98）：有条件 PASS（C1–C5，保留作审计轨迹）；**第二轮复审（run102，§8）：PASS**——C1–C5 全部闭合，最终包可交付、可发 IPA 群。结论以该文件为准。
4. **调参 JSON 未到**：老板 `ui-tuning.json` 未提供 → 以现存默认值（=旧版实测参数）定稿；正式包无调参入口（`JZ_UI_TUNING` 0 define；`TuningStore` 正式态 `loadIfNeeded/saveNow/scheduleSave` 编译排除，不读写盘）；`ui-tuning.json` 字面量仍在二进制（`UITuningFilePersistence` 保留编译，无 I/O；R7 允许）。
5. **已知未做（不写成已完成）**：**U42 进度条 0.34 缓冲段未做**（`ProgressPane` 只有轨/已播/12pt 圆点；Player 层无缓冲真值，按「不造第二源」不画）；U26 榜单 96 品牌标、U28 其余空/骨架视觉、U57 工具栏/多选条/未对齐明细视觉、U59「恢复自动/来源/原文件名/绿蓝图例」（缺 Model/令牌）、U19 其余 Toast 来源（旧版收藏 2.4s 是重复收藏提示，v3 不做 N02；发现 flash 1.4s 由播放页失败态承担）、U68 编辑/自检/导入/批量写回 detent 统一、U23 侧栏圆角 20/阴影/纸浮、U13 全仓约 78 处 `.plain` 未全换、U16 歌单 pageSwap、U34 下载列表定位、U37 流式胶囊、U33 徽章（数据缺）、U58 其余、U44 换歌旧图淡入/无图渐变、U69 空/骨架/重试逐项统一、U14 `ScrollTouchPolicy`、U15 刷新触觉；N01/N02/N03/N08（含 iPad）。完整清单以 FR-TRACE「诚实缺口」为准。
   - **测试覆盖缺口（R8/R9，未补）**：mini 上一首/下一首点击与解析中 spinner、收藏导出 JSON、歌词 4s 自动回位/逐字/偏移夹取直接断言、播放页下滑收起、badge UI、开屏自然退场/Reduce Motion/回前台、`Favorites` 重启后滚动恢复、About 实际版本显示值、卡内自绘滑杆 AX adjust/VoiceOver、调参入口（正式包无入口，仅断言不存在）。
   - **截图覆盖缺口（R10）**：run98/run102 的模拟器截图（各 67 张）只覆盖已映射的关键屏；**没有**设置主页、编辑页、批量写回、存储自检、播放诊断、音源详情、下载面板等新改屏的 run 截图；不用「67 张」暗示全屏覆盖。
   - **U21 重入边缘（裁判复审非阻断项，下一包补）**：`tabReentryTick` 重入信号目前只接了「最近播放」页；推入的播放诊断页、搜索历史等在切 Tab 返回后仍可能不重读（旧版靠整页重建）。本包登记为已知限制，不影响本次交付。
6. **测试侧收口记录**：run94 133/9 → probe5 134/12 → probe7/8 定位 → run97 logic 抖动（`HeartbeatEngineTests` 10s 等待超时）→ run98 134/0/0（首轮裁判）→ run99 136/2（B 站 viewAll 竞态）→ run100 logic 1536/1（heartbeat 恢复用例 consume 竞态）→ run101 136/1（`scrollToHomeElement` 整屏甩动瞬态）→ **run102 136/0/0（最终）**。修/加固：`search.scope` 容器 id 移除（胶囊标识不被覆盖）、下载头图搜索聚焦收起（键盘时列表不被挤到 0 高）、Downloads/Import 测试滚动辅助改列表带内小步、SettingsUITests 版本改格式断言、Discover `homeStableExists` + 回顶小步兜底、Favorites Toast 谓词单查询、Import 更多菜单坐标点、Recognize cover 等 P6 自动开页、heartbeat 测试等待 30s。**红项都是测试/同步/可访问性标识层面，未改底层搜索/取流/播放/下载/收藏逻辑**。
7. **已归档**：S1 run86 产物（S1 索引）；run94 UI 日志；probe5/7/8 日志与失败工件；U21 隔离实验（`probe/ui-stage2-nou21`，同 7 败证明与 U21 无关）；run97/99/100/101/102 日志与 JSON；run98 与 run102 两套模拟器证据（各 67 png + 7 log；日志以 `-f` 入库）；`ipa-audit-r98/r99/r101/r102.json`；`judge-stage2.md`（首轮+§8 复审）；`judge-request.md`（含第二轮复审节）。`ipa/` 与 `ci/*.zip` 按 `.gitignore` 不入库（sha256/字节数见 §1.1）。
8. **其他非阻断项（裁判复审）**：R14 `check_ipa_identity` 仍为人工脚本（audit 已入 CI）；`SplashUITests` 实际 3 条（文档已更正）；真机风险项见 `docs/dev/v3-UI-test-guide.md` §1.3（R12）。
