# v3-M8-10 独立裁判报告（2.5.7 / 10 · 32ca5b53 · r7）

> 审查者：independent-subagent（未参与实现）。首次审查时间：2026-12-25 19:17 +08:00；**MUST_FIX 闭合复核：2026-12-25 19:20 +08:00**；**最终 manifest 复核：2026-12-25 19:23 +08:00**（见 §6）。
> 只读审查：未修改源码/测试/证据/DSH 配置，未操作手机，未联网抓新 CI；本次仅写 `judge/judge-m8-10.md`，未改 `manifest.json`、`verdict.json` 或其他文件。
> 复核范围：上轮为两项 MUST_FIX 涉及文件与 git 状态；本轮为最终 manifest（`108142ef`）的 356 个文件哈希、docs/外部文档、manifest 字段、产品树与证据引用。

## 0 结论

**PASS** — 最终产品、UI #25、verify-fast #25、IPA #7、audit/identity、最终包 2.5.7 (10) 真机与全部关键数字已独立核实成立；上轮 2 项 MUST_FIX（旧候选来源文件、FR-TRACE 预修复日志引用）已独立复核确认闭合；**最终 manifest `108142ef` 的 356 个文件哈希、7 个 docs、1 个外部 skill、字段与产品树均已独立复核通过（§6），本轮 0 项 MUST_FIX**。

一句理由：功能/出包/证据/manifest 链路全部对上，没有发现新的阻塞问题；剩余仅为已登记风险与本地 ipa 不入 git 的既有策略限制（无需重跑产品门禁）。

## 1 MUST_FIX（上轮 2 项均已闭合；本轮 0 项未闭合）

> 复核结论：上轮 MUST_FIX-1 / MUST_FIX-2 均已按最小闭合要求处理并独立核对；未发现新 MUST_FIX。以下保留原问题与闭合核验记录，便于追溯。

### MUST_FIX-1（已闭合）旧候选的“最终包来源”文件仍留在最终证据包

- 位置：
  - `evidence/v3-M8-10/product-tree-check.txt:3`（`HEAD: d5c01080…`）、`:6`（`product_commit: d5c01080…`）、`:15`（`note: … final IPA was built from d5c01080.`）。
  - `evidence/v3-M8-10/ci/ui-runner-change.txt:3`（`product_commit (final IPA #6): d5c01080…`）、`:11`（`keep final IPA #6 built from d5c01080`）、`:40`（`final_ipa_still_from: d5c01080 (IOS-V3-IPA #6 / artifact 17823255701)`）。
- 事实：最终包已改为 `32ca5b53` / 2.5.7 (10) / r7（IPA #7 / artifact 17837883420 / sha `dd5e8245…`），上述两文件仍把旧候选 `d5c01080` 写成“final IPA”来源，且位于最终证据包内、会被 manifest 收录。
- 为何必须：judge-request §0/§5.1 明确“旧候选证据只能作为历史，不能当最终包证据”。最终证据包里出现“final IPA 来自 d5c01080”的明文，与最终 README/CHANGELOG/HANDOFF 及实际包矛盾，属于旧候选冒充最终来源；即使 README 未引用，它仍会被 manifest 哈希并交给下一位读者。
- 最小闭合（二选一，均不需重跑）：
  1. 将两文件移入明确的 `ci/old-d5c01080/`（或把文件名/首行改为 `HISTORICAL-OLD-CANDIDATE-…`）并在 README §9 / manifest 说明；或
  2. 删除这两个仅记录旧候选的临时文件，并在 docs/evidence 提交后按 `32ca5b53` 生成一份新的 `product-tree-check.txt`（核对 docs/evidence 提交后 `ios-v3 tools/gates tools/dev/test_baseline.txt ios` 与 `32ca5b53` 零差异）。
- **闭合复核（19:20）— 已闭合**：
  - 旧 `product-tree-check.txt` / `ci/ui-runner-change.txt` 已移至 `evidence/v3-M8-10/historical/old-d5c01080/`；两文件首行均为 `HISTORICAL — OLD CANDIDATE d5c01080 / 2.5.7 (9) / r6; superseded by final 32ca5b53 / 2.5.7 (10) / r7 …`；旧路径 `ci/ui-runner-change.txt` 已不存在；新增 `historical/old-d5c01080/README.md` 明确旧候选来源与最终路径。
  - 新 `evidence/v3-M8-10/product-tree-check.txt`：`HEAD: 32ca5b537269…`、`product_commit: 32ca5b537269…`、`git status/diff 32ca5b53 -- ios-v3 tools/gates tools/dev/test_baseline.txt ios` 均为空、`product_tree_unchanged_since_32ca5b53: true`，并注明 docs/evidence 提交后再生成 HEAD 版随最终 manifest。
  - `README.md` §9 已登记 `historical/old-d5c01080/` 与“旧候选来源，不作为最终证据”。我实查非 historical 路径中已无 “final IPA was built from d5c01080 / final_ipa_still_from” 的最终来源声明。

### MUST_FIX-2（已闭合）FR-TRACE 的 M8-10 证据仍引用预修复 `local` 日志；被跟踪的预修复日志还被覆盖

- 位置：
  - `docs/requirements/FR-TRACE.md:828-839` 的 M8-10 表反复把 `local-gates-32.log`、`local/core-1717.log` 当作最终证据（T1/T2/T3/T4/T6/T7/T8/T9/T10/T11/T12）。
  - `evidence/v3-M8-10/local-gates-32.log` 当前工作树相对 HEAD 被改为“32 闸 + 32 考 64/64 绿”（`git diff` 显示它原记录 G09/G30 两项红、64 项红 2 项，是预修复记录）。
- 事实：`local/core-1717.log` 时间为 11:35、`local-gates-32.log` 原记录为 11:41 的预修复结果（红 2），均早于 15:00 后的修复轮、也早于最终产品 `32ca5b53`；judge-request 第 51 行明确“旧 `local/` 日志为修前历史，最终以 `local-gates-final.log` 与 verify-fast #25 为准”。最终 README §3 已正确写 `local-gates-final.log` 与 verify-fast #25，但 FR-TRACE 没有同步。
- 为何必须：FR-TRACE 是追溯表，要求“FR → 判据 → 证据 → 状态”。把预修复日志记为最终 head 的证据，即使数字恰好同为 1717/0、64/64，仍是证据链不实；同时 in-place 覆盖被跟踪的预修复日志，破坏了项目一贯的“历史失败不得抹掉”口径（与 UI #20 历史必须保留同理）。
- 最小闭合（仅文档，不需重跑）：
  1. 恢复被覆盖的 `evidence/v3-M8-10/local-gates-32.log`（`git checkout -- evidence/v3-M8-10/local-gates-32.log`），保留其预修复红记录；最终以 `local-gates-final.log` 为准。
  2. 将 FR-TRACE M8-10 行的 `local-gates-32.log` / `local/core-1717.log` 替换为最终证据：`local-gates-final.log`、`ci/verify-fast-final-run.json`（或 `ci/verify-fast-final-logs/…`）；如保留旧 `local/` 引用，必须显式标注“pre-fix 历史，不作为最终证据”。
  3. 在 M8-10 段首注一行：旧 `local/`、`local-gates-32.log` 为修前历史，最终以 `local-gates-final.log` 与 verify-fast #25 为准。
- **闭合复核（19:20）— 已闭合**：
  - `evidence/v3-M8-10/local-gates-32.log` 已恢复为 tracked 预修复内容（`git status`/`git diff` 均为空；含 `G09` / `G30` 两红、`共 64 项，红 2 项`），未被覆盖。
  - `docs/requirements/FR-TRACE.md` M8-10 段首（第 821 行）已加口径：旧 `local-gates-32.log`（G09/G30 红记录）、`local/core-1717.log`、`local/verify-logic.log` 为修前历史、不作为最终证据；最终以 `local-gates-final.log` 与 verify-fast #25（`ci/verify-fast-final-*`）为准。
  - FR-TRACE M8-10 表（830-841 行）已把 `local-gates-32.log` → `local-gates-final.log`，`local/core-1717.log` → `ci/verify-fast-final-run.json`（T1/T3/T4/T6/T8/T9/T12 等）；M8-10 段内不再把预修复 local 日志当最终证据。
  - `README.md` §9 已标注 `local/` 与 `local-gates-32.log` 为 pre-fix 历史；plan 头部已改为“独立裁判 verdict 见 README 头部/裁判报告”。
  - 说明（非阻塞）：`ci/verify-fast-final-run.json` 是最终 run 记录（含 head/结论），具体 1717/0、14/0 计数在 `ci/verify-fast-final-logs/…`；如需追溯表直接落到计数日志，可再补该日志路径，不影响本轮闭合与 PASS。

### 非 MUST_FIX 建议（写进 notes，不阻塞）

- 收尾回填后把 README 头部 `{{JUDGE_VERDICT}}` / `{{JUDGE_SUMMARY}}`、CHANGELOG 的 `{{JUDGE_VERDICT}}` / `{{JUDGE_SUMMARY}}`、FR-TRACE 的 `{{JUDGE_STATUS}}` 替换为本报告与 verdict 的实际内容（plan 头部“README §6”已在复核轮改为“README 头部/裁判报告”，此项已办）。
- docs/evidence 提交（`[skip ci]`）后按 `32ca5b53` 复核产品树零差异并再生成 HEAD 版 `product-tree-check.txt`，再生成 manifest；manifest 的 `files` 排除 `judge/`、judge 以顶层引用（按 README §9 设计，届时另行复核）。
- T15 的 `private-music-dev-loop` §13.1 在用户级 skill（`C:\Users\17948\.dsh\skills\…`），不在仓库内；仓库内已有 `docs/dev/HANDOFF-TEMPLATE.md` 与 `AGENTS.md` 0-A 指向它，但若要“仓库自包含”，建议把 §13.1 的关键规则复制到 `docs/dev/` 并在 AGENTS 引用；这不是本轮候选阻塞项。
- `local/` 与 `local-gates-32.log` 的 “pre-fix 历史” 口径已在 README §9 / FR-TRACE 段首登记（此项已办）；不得再覆盖 tracked 的 `local-gates-32.log`。
- T1 全 App 逐控件真机、T4 最终包真机、T7 整行按住、T8 4s/Reduce Motion、T12 选中/清除等未穷举项，已在 README §6 与 `device/v10/README.md` §3 如实登记，建议保持现状，不用模拟器结果冒充真机。

## 2 T1–T15 逐项核对

| 项 | 判定 | 我核对的实现 / 测试 | 证据位置 | 未验 / 风险 |
|---|---|---|---|---|
| T1 全 App 点击亮带 | **通过（有未验）** | `JZPressSurface` 共用 `JZTapFlashBand`/`JZTapFlashDriver`；`JZRowShell` 同行亮带；`JZPressShapePolicy`（≤52pt Capsule / 高卡片 Radius.card）；本轮无 `GeometryReader` in overlay | `ios-v3/Packages/JZMusicUI/Sources/JZUI/ButtonStyles.swift:49-72`、`TapFeedback.swift`；G36（我本地只读运行 exit 0）；`G33` 白名单（PlayerTuningOverlay/Sidebar 遮罩/DownloadRow 左滑自动按钮为已登记例外）；UI #25 全 56 通过；真机 `device/v10/recordings/t1-sort-v10-frames/frame-055.png`（已看图，排序分段可见亮带）；Core `VisualPoliciesTests.testPressTimingMatchesOldAppActual` | 未做全模块逐按钮真机/UI 命中枚举；Reduce Motion 亮带未在最终包真机量测；141 处 `.jzPress` 的“全 App”完整性靠结构闸+回归，非穷举 |
| T2 歌单广场热门/最新 | **通过** | `DiscoverSortSegmentedControl` 等宽分段+底板+matchedGeometry；保留 `discover.square.sort.hot/new`；未回退 FilterPill | G36 R2；`ci/ui-targeted-final…` Discover 13/0；真机 `device/v10/screens/24-playlist-square.png`（已看图，分段控件）与 `25-…latest.png` | 无功能性未验 |
| T3 网易歌单分页 | **通过** | `neteasePlaylistLimit=100`；端口/adapter offset；`NeteasePlaylistSquareModel` 按 total 翻页/去重/进度/到底/重试；缓存 v2 | UI #25 `testNeteaseSquareLoadsAllPages` passed；Core/Repository 1717/0；`api/netease-playlist-probe.txt`（total=676）；真机 `device/v10/screens/29-netease-scroll80.png`（已看图：「675 张 · 网易歌单」「已显示全部 675 张 · 网易歌单」） | 探针 676 vs 真机 675，服务端 1 张波动，已在 README §5 登记；不当作分页失败 |
| T4 播放页歌手弹层 | **通过（自动化）/ 最终包真机未重走** | `PlayerArtistSheet` 先查歌手大全 → `DiscoverArtistSearchRank.bestMatch` → 底部歌曲；多歌手 chooser；未收录 `onFallbackSearch`；防重入/解析 id 去重 | `PlayerScreen.swift:77-81,274-276`、`PlayerArtistSheet.swift:98,139,164,369`；UI #25 `SystemSurfaceUITests` 2 条（`testOpenArtistOpensArtistSongSheet`、`testMultiArtistChooserMissingFallsBackToSearch`）通过；Core `ArtistSearchTests`（1717 内） | **最终包真机未重走**（当前曲无 artistKeyword）；旧 2.5.7 (9) 单歌手证据仅为历史；多歌手/未收录仅模拟器，README/HANDOFF/plan/FR-TRACE 均已如实写 |
| T5 全局点键盘外收 | **通过** | 窗口级 `JZKeyboardDismissTapInstaller`：`cancelsTouchesInView = false`，排除 UITextField/UITextView/UISearchBar，先 resign 再让原动作执行；根壳安装 | `KeyboardDismiss.swift`；G36 R5；UI #25 `testTapOutsideKeyboardDismissesKeyboard` passed；真机 `device/v10/screens/19→21`（点最近搜索 Marshmello 键盘收起且执行搜索） | 无 |
| T6 歌手大全模糊搜索 | **通过** | `ArtistDirectoryModel` 防抖/清空/重试；`ArtistSearchRules` 原文/繁简/全角/拼音/首字母/别名/子序列；无本地命中保留服务端候选 | G36 R4；Core 1717/0；UI #25 `testArtistDirectoryFuzzySearchByAlias` passed；真机 `device/v10/screens/04/05`（`jay`→JAY 周杰伦） | 拼音依赖系统 ICU、生僻字/多音字未穷举（README §6） |
| T7 队列整行亮带+音波 | **通过（有未验）** | 队列行左右 inset=0 满宽；`QueuePlayingBars` 播放时 `repeatForever` 动态音波/暂停符号，Reduce Motion 静态；`JZRowShell` 共用亮带 | `QueueSheet.swift:90,267-268`；G36 R6；UI #25 PlayerUITests 5/0；真机 `device/v10/screens/09/10` + `10-queue-wave-a/b.png` | 整行按下亮带未在最终包真机单独按住；音波动画无逻辑断言（结构闸+两帧 crop diff） |
| T8 歌词当前行白底 | **通过（有未验）** | `LyricsList` 用 `visualFocusIndex` → `isHighlighted`；`LyricLineRow` 白底常显（`lyricHighlightFillOpacity`）；保留 seek/4s 回位 | G36 R7；UI #25 PlayerUITests 5/0；真机 `device/v10/screens/08-lyrics.png`（已看图：当前行白色圆角高亮） | 4s 回位、Reduce Motion 未在最终包真机逐帧；滚动中焦点连续切换未真机逐帧 |
| T9 浅色纸底 | **通过** | `AppearanceTheme.light.background` = #F4EFE5；DesignTokens/LaunchScreen/LaunchPaper 同步；对比度断言 ≥4.5/3.0 保留 | `AppearanceThemeTests.swift:29-57,92-113`；G30/G36；真机 `device/v10/paper-color-sample.txt`（7 点均 (244,239,229)）与 `00-launch.png` | 无 |
| T10 导入歌单迁发现侧栏 | **通过** | `DiscoverRoute.playlistImport` + sidebar entry；设置移除；同一 `ImportPlaylistScreen`；空态文案改口径 | G36 R9；UI #25 SleepUITests 3/0（含 `testSidebarImportEntryOpensImportPlaylistScreen`）与 SettingsUITests 4/0；真机 `device/v10/screens/01/02` | 无 |
| T11 发现标题 | **通过** | 衬线「发现」+ `DISCOVER` eyebrow + 朱砂短线；保留 `screen.discover` / sidebar 标识 | G12/G36 R10；UI #25 Discover 13/0；真机 `device/v10/screens/00-launch.png`（已看图） | 无 |
| T12 下载歌手筛选 | **通过（有未验）** | 紧凑 `downloads.artistFilter` 入口；`DownloadArtistPickerSheet` 搜索/全部置顶/分组；复用统一模糊查询；单一真源 `DownloadModel.selectedArtist` | G36 R11；UI #25 DownloadsUITests 10/0（含 `testArtistFilterOpensSearchablePickerAndAppliesArtist`）；真机 `device/v10/screens/15/16/17` | 选中/清除筛选状态未在最终包真机改变（README 已记）；搜索 `jay` 命中非仅 JAY，属拼音/子序列预期 |
| T13 搜索重进清词 | **通过** | 发现入口 `openSearch(keyword:nil)` → `prepareInput(nil)`；带词深链仍 `prepareInput(keyword, scope:)`；保留历史 | G36 R10；UI #25 `testReentryClearsPreviousQueryAndAutoFocusesKeyboard` passed；真机 `device/v10/screens/18→20`（重进为空） | 无 |
| T14 搜索自动键盘 | **通过** | `SearchScreen` 无初始词 `focused = true`；带词/深链不抢焦点；提交/点外可收 | G36 R10；UI #25 SearchFocusUITests 4/0；真机 `device/v10/screens/19/20` | 无 |
| T15 任务化 HANDOFF/skill | **通过（基准见备注）** | `docs/dev/v3-M8-10-plan.md` T1–T15 台账；`docs/dev/HANDOFF-TEMPLATE.md`（仓库内，提交 74fe7af6）；`AGENTS.md` 0-A 引用模板；skill `private-music-dev-loop` §13.1 已更新 | 仓库：`docs/dev/HANDOFF-TEMPLATE.md`、`AGENTS.md:6-`、`docs/dev/HANDOFF.md`（本轮任务化台账）；仓库外：`C:\Users\17948\.dsh\skills\private-music-dev-loop\SKILL.md` §13.1（2026-12-25 10:32 更新）；本报告/README/manifest | skill §13.1 本身不在 git 仓库内（用户级 skill），新环境需依赖本机全局 skill；DSH 自动交接运行时未实现（README §7 登记，老板 15:13 先收包，明确不属本候选） |

## 3 数字与证据核对

### 3.1 Git / 产品树 / CI-only

- 分支/HEAD：`final/m810-v10` 与 `origin/v3/m5-library` = `32ca5b53`（`git rev-parse HEAD` 核对）；基线 `0a70771f`；旧产品候选 `d5c01080`（2.5.7 (9)）。
- 最终修复的 4 个提交（我逐个 `git show` 核对）：
  - `6ac04eda` fix：`ButtonStyles.swift` 把 `GeometryReader` 从 overlay 移到 background（背景测高 + 普通 overlay），保留 `JZPressShapePolicy`；**无第二个亮带实现**。
  - `cd1bbfd9` test：`RecognizeUITests` 仅 `JZ_RECOGNIZE_TICK_MS` 8s→30s；测试断言（首值 20）未改。
  - `02ae2a67` test：`DemoDiscover` DEBUG 夹具 10s→60s；`DiscoverUITests` 目标等待 20→90s、网易 meta 10→60s；断言未改（`#if DEBUG` 内，Release 不生效）。
  - `32ca5b53` chore：`Version.xcconfig` build 9→10。
- `4ae77d23..32ca5b53` 仅 5 文件（`DemoDiscover.swift`、`Version.xcconfig`、`ButtonStyles.swift`、`DiscoverUITests.swift`、`RecognizeUITests.swift`），无搜索/取流/身份/播放队列内核文件。
- `0a70771f..32ca5b53`：旧线 `ios/` 0 文件改动；未发现 `IdentityEngine`、`SearchEngine`、`StreamVerifier`、`PlaybackQueue` 等内核文件改动（Discover/Search 页面与解析/适配器按 M8-10 范围改动）。
- CI-only：`d3f3481e` 仅 `.github/workflows/ios-v3-ui-targeted.yml`（`macos-15`→`macos-15-intel`）；`4ae77d23` 仅同文件（`timeout-minutes: 120`→`240`）；最终 workflow 确认 runner=`macos-15-intel`、timeout=240。
- 最终 UI/verify-fast/IPA 三个 run 的 head 均为 `32ca5b53`（见下）；当前工作树中 `ios-v3 tools/gates tools/dev/test_baseline.txt ios .github` 无改动（`git status` 为空），docs/evidence 尚未提交（按计划在裁判后）。

### 3.2 UI #20 失败历史（必须保留，未抹）

- run `51728757657` / #20 / attempt 1，head `d3f3481e`（product tree = `d5c01080`），Intel；job `159912648941`，05:02:40→07:04:02 UTC（约 121 分钟），conclusion `cancelled`；workflow 当时 `timeout-minutes: 120`。
- 日志实读：**43/56 executed、4 failures、13 条未完成**。算术核对：Discover 13（2 失败）+ Downloads 10 + Favorites 3 + Heartbeat 1（1 失败）+ JZMusicHelper 1 + Player 5 + Recognize 2（1 失败）+ SearchFocus 4 + Settings 4 = 43；未跑 Sleep 3（首条在 07:01:33 开始、07:02:53 `##[error]The operation was canceled.`）+ Splash 2 + SystemSurface 7 + Tuning 1 = 13。
- 4 条失败原文：Discover 来源切换断言 561「网易加载中不应撤掉已呈现的酷我热门卡」、Discover 排序切换断言 600「最新加载中不应撤掉已呈现的热门卡」、Heartbeat `No matches found … "player.heartbeat.reason"`、Recognize `("19") is not equal to ("20")`。与 judge-request 一致。
- 对照：M8-9 `evidence/v3-M8-9/ci/ui-targeted-final.log` 实读 **49/0 / TEST SUCCEEDED**。UI #18/#19 的 job annotations 实读为 `The job was not acquired by Runner of type hosted even after multiple attempts` + capacity constraints，0 tests，与测试失败区分正确。

### 3.3 修复验证 run（#21–#24、#26）

- #21 / `51745603243` / head `022e8ed1`（诊断分支）：Discover 13 条、2 failures；断言 message 含 `meta=115 张 · 网易歌单; hotExists=false; hotHittable=false; hotMatches=0`（来源）与 `meta=75 张 · 酷我歌单; sortNew=true; sortHot=true; hotMatches=0`（排序），支持“点击时目标 lane 已加载提交、10s 慢窗口被点击前跑完”的结论；`022e8ed1` 与最终产品修复树仅差测试诊断与 workflow timeout 行。
- #22 / `51745975379` / head `ae16cfda`：scope Heartbeat+Recognize；Heartbeat passed（165.960s），Recognize 仍 19/20。`ae16cfda` 与最终 `6ac04eda` 树仅差 workflow timeout（fix 分支基于 `d3f3481e`）。
- #23 / `51750559267` / head `23cfd3e9`（= 最终 tick 改动）：Recognize 2/0 / `TEST SUCCEEDED`。
- #24 / `51752313397` / head `8cc0bd59`（= 最终 Discover 夹具改动）：Discover 13/0 / `TEST SUCCEEDED`（1873.8s，约 31.2 分钟）。
- #26 / `51762482190` / head `8cc0bd59`：Sleep/Splash/SystemSurface/Tuning 13/0 / `TEST SUCCEEDED`；仅辅助，不代替 #25。
- 判断：两条 Discover 修复是测试夹具/等待窗口，不是产品断言放宽；Heartbeat 的 overlay 修复是真根因修复（单源）；Recognize 的 30s tick 是 DEBUG 测试钩子，产品 1s tick 引擎未改，首值 20 断言仍在；未发现“改断言/隐藏失败”。

### 3.4 最终 UI #25（ALL 56）

- run `51758996249` / #25 / attempt 1，head `32ca5b53`，push，conclusion `success`；plan 实读 `selected: ALL`、`min_tests: 56`；job 08:57:27→11:02:25 UTC（7498s ≈ 125 分钟，<240 分钟）。
- 日志实读：**56 条 `Test Case … passed`、0 条 failed**；`Executed 56 tests, with 0 failures (0 unexpected)`（两处）；`** TEST SUCCEEDED **`；无 skipped。
- 逐套件合计：Discover 13 + Downloads 10 + Favorites 3 + Heartbeat 1 + JZMusicHelper 1 + Player 5 + Recognize 2 + SearchFocus 4 + Settings 4 + Sleep 3 + Splash 2 + SystemSurface 7 + Tuning 1 = 56（与 `ios-v3/UITests` 的 56 个 `func test` 方法数一致）。
- 原 4 条失败在 #25 中全部 passed：Discover 来源/排序、Heartbeat、Recognize；Sleep 3、Splash 2、SystemSurface 7、Tuning 1 也都执行通过。

### 3.5 最终 verify-fast #25

- run `51758996305` / #25 / head `32ca5b53` / push / success；三 job（gates、logic、adapters）均 success。
- 日志实读：gates `✅ 全绿：32 道闸 + 32 场考试，共 64 项`、G36 PASS；logic `Executed 1717 tests, with 0 failures`、基线 1717；adapters `执行 14 条适配器测试（基线 14），0 失败` + 假绿自检通过。
- 本地 `evidence/v3-M8-10/local-gates-final.log`（17:29）实读同为 64/64；我另只读运行 `python tools/gates/g36_m8_10_contracts.py` 返回 exit 0。

### 3.6 最终 IPA / audit / 身份

- run `51759029680` / #7 / head `32ca5b53` / success；日志 `** BUILD SUCCEEDED **`；`版本：v2.5.7 (build 10)`；artifact `17837883420`，artifact digest `sha256:da510187…`。
- 我实测 `evidence/v3-M8-10/ci/JZ-Music-v3-m0-ios-ipa-17837883420.zip` 的内层 IPA 与 `evidence/v3-M8-10/ipa/out/JZ-Music-v2.5.7-32ca5b5-r7-ios-unsigned.ipa` **sha256 完全相同**：`dd5e82459100c67b219eef58b537bd79b140ee3c09cf2cf1e3b58a5d8bf2537b`，6,808,516 B。
- 我独立解包核对：22 个条目；App `2.5.7 (10)`；Widget `2.5.7 (10)`；主二进制 `d68c3b5228fbeac236cbf104278acff9b3ceb5d2643a2351c9b33e8931981d32`，22,718,896 B；本地 audit `16/16`（16 项 checks 全 ok，`ipa-audit-final-local.json` 与 CI audit 一致）。
- 与旧包主二进制对比（我独立解包计算）：r6 `e48b8aca…` / 22,711,296 B；r5 `ded792d7…` / 21,914,928 B；三者不同。`ipa/identity-final-vs-r6-r5.txt` 与实测一致。

### 3.7 最终包真机（device/v10）

- 装前 `2.5.7 (9)`（`app-version-before.json`），装后与最终 `2.5.7 (10)`（`app-version-after/final.json`）；签名 `Apple Distribution: MINGJIE WANG (9FTC7XBR6A)` 未变。
- `install-r7.log` 实读：上传的正是 r7 包名与 6,808,516 B，`Installation succeed.`，`launched com.jz.musichelper`。
- 数据前后一致（实读 JSON）：Music 680、Cover 680、Lyrics 662、下载记录 680、backup 690 / **27,376,735,176 B**（before-install / after-install / final 三份相同）。
- 真机范围：T1/T2/T3/T5/T6/T7/T8/T9/T10/T11/T12/T13/T14 **定向**；T4 最终包未重走（当前曲无 artistKeyword），README/device §3/plan/HANDOFF/FR-TRACE 均已如实登记；旧 `device/online/` 已加 HISTORICAL 标头，旧包/旧真机未冒充最终。
- 我看了关键截图：24/25（T2 分段）、00（T9 纸色/T11 标题）、08（T8 歌词白底）、29（T3 675/已显示全部）、T1 frame-055（亮带）；与 device README 描述一致。`paper-color-sample.txt` 7 点均 #F4EFE5。

### 3.8 文档一致性

- 一致项（实读）：README 最终版（2.5.7 (10) / 32ca5b53 / r7；UI #20 历史；旧候选作废；最终包真机范围与 T4 未验；风险 §6）；CHANGELOG 新增 v2.5.7/10（旧候选作废、UI #20 历史、最终数字）；plan T1–T15 全 `[x]` + 状态行；HANDOFF 任务台账逐项完整、未提交状态如实；FR-TRACE 新增 M8-10 段（内容与 README 基本一致）；旧候选在五处均标历史/作废。
- **复核后一致**：MUST_FIX-1 已把旧候选来源文件移入 `historical/old-d5c01080/`（首行 HISTORICAL + 历史 README），新 `product-tree-check.txt` 为 `32ca5b53` 且产品树零差异，README §9 已登记；MUST_FIX-2 已把 FR-TRACE M8-10 证据引用改为 `local-gates-final.log` / `ci/verify-fast-final-run.json`，M8-10 段首加 pre-fix 历史口径，`local-gates-32.log` 已恢复 tracked 红记录，README §9 已标 pre-fix 历史；plan 头部“README §6”已改为“README 头部/裁判报告”。
- 已回填/提交（见 §6）：README/CHANGELOG/FR-TRACE 的 `{{JUDGE_*}}` 占位符已回填为 PASS / 0 MUST_FIX；docs/evidence 已提交 `b36b0bce`（[skip ci]）；`product-tree-check.txt` 已更新为 HEAD=`b36b0bce` 版并随 manifest 提交 `108142ef`；manifest 已生成。
- `docs/dev/HANDOFF-TEMPLATE.md` 与 `AGENTS.md` 0-A 已在 74fe7af6 提交；skill §13.1 在用户级 skill（2026-12-25 10:32），不在仓库。
- 证据文件引用：README 引用 `local-gates-final.log`/verify-fast #25（正确）；FR-TRACE 已改引最终证据（复核后正确）；`local/` 与 `local-gates-32.log` 仅作 pre-fix 历史保留。

### 3.9 manifest（最终已生成并复核，详见 §6）

- `evidence/v3-M8-10/manifest.json` 已随 `108142ef` 提交；复核结果：files 356/356 哈希与本地一致、docs 7/7、external_docs 1/1、无 judge/manifest 混入、judge 顶层 PASS/must_fix []，产品树相对 `32ca5b53` 零差异。详见 §6。

## 4 只读复核记录（实际执行）

- `git log/show/diff/status`：核对 32ca5b53、6ac04eda/cd1bbfd9/02ae2a67 修复 diff、d3f3481e/4ae77d23 CI-only、0a70771f..32ca5b53 文件清单、工作树产品零差异、FR-TRACE 去 EOL 后仅新增 M8-10 段。
- 解析：所有 run/job/artifact JSON；逐行 grep/阅读 `ci/ui-targeted-*-logs/0_ui-…`、`verify-fast-final-logs`、`ipa-final-logs`；核对 #20 43/56、4 failures、取消时刻；#25 56/0/`TEST SUCCEEDED`；#21 诊断 message；#22/#23/#24/#26 结果。
- 包：`zipfile`/`plistlib`/hashlib 内存读取 IPA 与 artifact zip（不写盘）：主二进制/Info.plist/Widget/audit；独立计算 r5/r6 主二进制哈希。
- 闸：只读运行 `python tools/gates/g36_m8_10_contracts.py`（exit 0）。
- 文档：实读 README、CHANGELOG diff、plan、HANDOFF、FR-TRACE M8-10、device/v10 README 与 JSON、device/online 标头、skill §13.1、AGENTS 0-A；查看 5 张关键截图。
- **闭合复核（19:20，只读，仅写本报告与 verdict）**：实读新 `product-tree-check.txt`、`historical/old-d5c01080/{README.md,product-tree-check.txt,ui-runner-change.txt}`、`README.md` §9、`FR-TRACE.md:821,830-841`、`local-gates-32.log`；`git status --porcelain` 确认旧 `ci/ui-runner-change.txt` 已不存在、`local-gates-32.log` 相对 HEAD 无改动（红记录已恢复）、产品树（`ios-v3 tools/gates tools/dev/test_baseline.txt ios .github`）仍零差异、HEAD 仍 `32ca5b53`；未发现新的 MUST_FIX。
- **最终 manifest 复核（19:23，只读，仅写本报告）**：见 §6（逐文件 SHA-256/字节核验、覆盖集核对、git 产品树 diff、字段与引用路径检查）。
- 未执行：Swift 测试/构建（以保存的 CI 日志为准，未重跑）；手机操作；联网；git add/commit。

## 5 总体风险 / 未验（每条给建议）

1. **最终包真机为定向**（T4 未重走、T1 只重走排序分段、T7 整行按住、T8 4s/Reduce Motion、T12 选中/清除未真机）：已如实登记，不冒充穷举。建议：若交付要求真机全状态，按 `device/v10/README.md` §3 另补一轮真机；代价是一次 USB 真机时段。
2. **证据包旧候选/预修复残留（已闭合）**：旧来源文件已隔离到 `historical/old-d5c01080/` 并加 HISTORICAL 头，FR-TRACE 已改引最终日志，tracked `local-gates-32.log` 已恢复预修复红记录。建议：后续不得重新覆盖该日志；docs/evidence 提交后再生一次 `product-tree-check.txt`（HEAD 版）随 manifest。
3. **T1 全 App 覆盖靠结构闸+回归**：141 处 `.jzPress` + G33 白名单 + G36，但无逐控件视觉/命中穷举。建议：若后续出现“某控件无亮带”，按共享组件补调用点并加 G36 锚点，不新造局部实现。
4. **测试时序韧性**：Discover 60s、Recognize 30s、UI timeout 240 分钟均为 Intel CI 慢 runner 调整；断言与产品 1s tick/真实加载未改。最终 UI #25 步骤内还有 1 次环境失败（0 条测试，xcodebuild exit 65）后自动重试，第二次 FULL 56/0 / `TEST SUCCEEDED`（workflow“环境失败自动重试一次”设计，run attempt 1 结论 success；非测试失败）。建议：runner 变化时优先看真实加载/首值断言，不继续无边界放大窗口。
5. **T3 服务端波动 676/675、T6 ICU/多音字**：按 README §6 记录。建议：T3 按服务端 total/页尾为准；T6 遇具体名字补 Core 样例，不建第二套匹配。
6. **T15 skill §13.1 不在仓库**：新环境依赖本机用户级 skill；建议把关键规则镜像到 `docs/dev/`，成本低。
7. **manifest 已生成并复核通过（§6）**；限制：`.gitignore` 既有策略不入库的 24 个文件仍记录在 manifest.files（8 个 `ipa/**` 含最终 r7 IPA 与旧 r6 IPA、16 个 `ci/**.zip`），哈希已在本机逐条核对；git clone 不会带这些二进制，但解包日志与其余证据已入库。建议发布/归档时另存最终 IPA 或按 manifest 指引重建；这是既有仓库策略，不是本轮漏提交。

---

## 6 最终 manifest 复核（只读）

> 复核时间：2026-12-25 19:23 +08:00。复核对象：HEAD `108142ef` 的 `evidence/v3-M8-10/manifest.json`（`108142ef` 提交）与 `evidence/v3-M8-10/product-tree-check.txt`；docs/evidence 提交 `b36b0bce`；产品提交 `32ca5b53`。
> 本轮只写本报告；未改 `manifest.json`、`verdict.json` 或其他文件；verdict 维持 **PASS**。

### 6.1 检查方式

- 用 Python `json` 读入 manifest，对 `files`（356 条）逐条重新计算 `os.path.getsize` 与 SHA-256，并与 `path`/`bytes`/`sha256` 比对；对 `docs`（7 条）与 `external_docs`（1 条）做同样比对。
- 枚举本地 `evidence/v3-M8-10` 全部文件（360 个），排除 `judge/` 3 个文件与 `manifest.json` 1 个文件后，与 `manifest.files` 做集合比对（覆盖/多余/缺失）。
- 检查 `files` 是否含 `judge/` 或 `manifest.json`；扫描 manifest 中所有 `evidence/v3-M8-10/...` 引用路径是否存在。
- 用 `git -c core.quotepath=false` 核对 manifest 文件是否在 git 跟踪；用 `git check-ignore -v` 核对本地-only 文件的 `.gitignore` 规则。
- 运行 `git diff 32ca5b53 HEAD -- ios-v3 tools/gates tools/dev/test_baseline.txt ios .github`、`git diff 32ca5b53 b36b0bce -- 同一路径`、`git show --name-only 108142ef`，核对产品树与两个提交的范围。
- 比对 manifest 字段与 README/CHANGELOG/plan/HANDOFF/FR-TRACE、最终 IPA/audit/device 证据；比对 manifest `judge.notes` 与当前 `verdict.json` 的 notes；检查 `{{JUDGE*}}` 占位符；检查 `ci/ui-targeted-final-result.json` 与 `ci/ui-targeted-final.log` 的 56/0 结果。

### 6.2 结果

- **文件哈希**：`files` 共 **356 条、路径唯一**，**356/356 的字节数与 SHA-256 全部与本地一致**（0 missing、0 mismatch、0 size mismatch）。
- **排除项**：`files` **不含** `judge/`、**不含** `manifest.json`；`judge` 为顶层字段：`report = evidence/v3-M8-10/judge/judge-m8-10.md`、`verdict = PASS`、`must_fix = []`、`notes` 与当前 `verdict.json` 完全一致。
- **覆盖集**：本地 `evidence/v3-M8-10` 共 360 个文件 = `manifest.files` 356 + `judge/` 3（judge-request.md、judge-m8-10.md、verdict.json）+ `manifest.json` 1；无遗漏、无多出（集合差为 0）。
- **docs / 外部**：`docs` 7/7 一致（CHANGELOG.md、AGENTS.md、HANDOFF-TEMPLATE.md、需求文档、plan、FR-TRACE、HANDOFF.md）；`external_docs` 1/1（`private-music-dev-loop/SKILL.md`）哈希一致。
- **产品树**：`git diff 32ca5b53 HEAD -- ios-v3 tools/gates tools/dev/test_baseline.txt ios .github` **为空**；`b36b0bce` 相对 `32ca5b53` 的产品树 diff 为空；`108142ef` 仅改 `manifest.json` 与 `product-tree-check.txt`。`product-tree-check.txt` 记录 `HEAD: b36b0bce`（docs/evidence 提交）、`product_commit: 32ca5b53`、`git status/diff` 为空；当前 HEAD `108142ef` 再查产品树仍零差异。
- **字段与证据一致**：product_commit `32ca5b53` / base `0a70771f` / version `2.5.7 (10)` / r `r7` / final_ci_head `32ca5b53` / docs_evidence_commit `b36b0bce`；old_candidate `d5c01080` / 2.5.7 (9) / r6 标 superseded；verify-fast #25（51758996305）success；UI #25（51758996249）head 32ca5b53 / plan ALL / min_tests 56 / executed 56 / failures 0 / test_succeeded true；IPA #7（51759029680）success / artifact 17837883420；IPA 6,808,516 B / sha256 `dd5e8245…` / audit 16/16 / 主二进制 `d68c3b52…` 22,718,896 B ≠ r6 `e48b8aca…` / r5 `ded792d7…`；device final 2.5.7 (10)、T1–T14 除 T4 外定向、T4 未重走、数据 680/680/662/680、backup 690 / 27,376,735,176 B；declarations 11 项、residuals 5 项（R1–R5）与报告 §5 一致；21 个 criteria 全部 `ok: true`。
- **引用完整性**：manifest 中引用的所有 `evidence/v3-M8-10/...` 路径（含 `ui-targeted-final-result.json`、`ui-targeted-final.log`、`verify-fast-final-*`）均存在；README/CHANGELOG/FR-TRACE 的 `{{JUDGE*}}` 占位符已全部回填；FR-TRACE 已补 `ci/verify-fast-final-logs/` 计数路径。
- **结果**：**最终 manifest 复核通过；未发现新的 MUST_FIX；verdict 维持 PASS，`verdict.json` 未改、`manifest.json` 未改。**

### 6.3 限制 / 非实质观察（不影响通过）

1. **24 个 manifest.files 仅本地（既有 `.gitignore` 策略）**：8 个 `evidence/v3-M8-10/ipa/**`（含最终 r7 IPA、旧 r6 IPA、audit/identity）与 16 个 `evidence/v3-M8-10/ci/**.zip`（CI artifact/日志原 zip）不在 git 跟踪内；`.gitignore:106-108,127` 明确“只入库 manifest/日志/截图，CI artifact 原 zip 与 IPA 二进制不入库”。这 24 个文件在本机全部可读且哈希已逐条核对；git clone 不会带这些二进制，但解包日志与其余 332 个 manifest 文件已入库。建议归档发布时另存最终 IPA 或按 manifest 重建；这不是本轮漏提交，也不是 manifest 哈希错误。
2. **最终 UI #25 步骤内环境重试**：workflow 的“环境失败自动重试一次”步骤第 1 次为 `env_failed`（0 条测试，xcodebuild exit 65），自动第 2 次运行完成 ALL 56、0 failures、`TEST SUCCEEDED`；run attempt 1、job conclusion success。manifest 的 `executed=56 / failures=0` 指最终成功那次，准确；manifest 摘要未单列该环境重试（非测试失败，不影响结论）。
3. **`ci.ui_precheck_unrun_13.executed`** 为字符串数组 `["13","0"]`（其他数字多为整数）；语义可读为 13 tests / 0 failures，属非实质格式问题。
4. **manifest 提交自引用**：`108142ef` 是 manifest 自身提交，不在 `post_product_commits`（该字段列 `b36b0bce` 正确）；`product-tree-check` 的 HEAD 为 `b36b0bce` 而非 `108142ef`，但产品树相对 `32ca5b53` 仍零差异，已核对。
5. **judge 报告未入哈希**：按设计 `files` 排除 `judge/`；本报告追加 §6 后 judge 文件哈希变化，不影响 manifest（manifest 不哈希 judge，仅顶层引用）。
6. **judge.notes 是 verdict 的冻结快照**：manifest 的 `judge.notes` 与 `verdict.json` 完全相同；其中“verdict 后收尾（生成 manifest 并复核）”是 verdict 时点的待办，现已随本报告 §6 完成。按“manifest 不哈希 judge、verdict 不被 manifest 反写”的设计，notes 未更新，属时间点记录，不影响 `verdict`/`must_fix`。

---

**结论重申：PASS — 产品/验证通过；上轮 MUST_FIX-1（旧候选来源文件）与 MUST_FIX-2（FR-TRACE/预修复日志）均已独立复核闭合；最终 manifest `108142ef` 的 356 个文件哈希、7 个 docs、1 个外部文档、字段、引用路径与产品树均复核通过，本轮 0 项 MUST_FIX；仅保留已登记风险与本地-only 二进制（24 个，既有 `.gitignore` 策略）限制，无需重跑产品门禁。**
