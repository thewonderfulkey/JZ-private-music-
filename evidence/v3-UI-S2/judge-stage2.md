# v3-UI 阶段 2 收尾正式包（v2.5.2 build 4）独立裁判（首轮 run98；第二轮复审 run102）

> **第二轮复审（最终，2026-12-21）**：最终被验 commit **`881bdb21`** / run **#102**（run id 50697816641）/ 最终 IPA `evidence/v3-UI-S2/ipa/JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa`（5,932,234 B；sha256 `e5c0bbff…`）。**最终结论：PASS**——C1–C5 全部闭合；无越界改底层/旧 `ios/`/第二套真值；最终包**可交付、可发 IPA 群**。完整第二轮复审见 **§8**。以下 §0–§6 为首轮（run98）记录，保留作审计轨迹；§0 的「有条件 PASS」已被 §8 的「PASS」取代。

> 裁判：独立裁判（未参与实现；只读审查，只写本文件）
> 时间：2026-12-21（Asia/Shanghai）｜首轮被验 commit：`9b820ede`（`origin/v3/m5-library` 同点）｜首轮被验包：run #98（run id 50652652267）的 IPA artifact
> 首轮审查快照（2026-12-21 凌晨；第二轮快照见 §8）：`HEAD` / `origin/v3/m5-library` = `9b820ede`；`ios-v3/` 工作树干净；8 个文档/证据文件为未提交修改；run98 的 CI 日志/JSON、`simulator-r98/`、`ipa-audit-r98.json` 未跟踪（按 `.gitignore`，`evidence/*/ipa/` 与 `evidence/*/ci/*.zip` 约定不入库，只记 sha256）；`judge-stage2.md` 为本次新增。审查期间未改代码/测试/文档，未 commit/push，未触发 CI，未连真机。
> 依据：[`judge-request.md`](judge-request.md)、[`S2-EVIDENCE-INDEX.md`](S2-EVIDENCE-INDEX.md)、[`v3-UI-phase2-plan.md`](../../docs/dev/v3-UI-phase2-plan.md)、[`v3-UI-ALIGN-INVENTORY.md`](../../docs/dev/v3-UI-ALIGN-INVENTORY.md)、[`v3-UI-test-guide.md`](../../docs/dev/v3-UI-test-guide.md)、[`FR-TRACE.md`](../../docs/requirements/FR-TRACE.md)「UI 对齐片」、[`需求文档`](../../docs/requirements/2026-12-12-iOS重写-需求文档.md)、run98 日志/工件/IPA、`ios-v3/` 代码与测试、`ios/` 只读冻结线。

---

## 0 结论（首轮 run98；已由 §8 第二轮复审取代）

> **第二轮复审更新（2026-12-21）**：C1–C5 已全部闭合，**最终结论为 PASS**（见 §8）；最终包可交付、可发 IPA 群。以下首轮「有条件 PASS」及其 C1–C5 条件保留作审计轨迹；首轮 C1–C5 的闭合证据/剩余非阻断清理见 §8。

**首轮结论（run98，历史）：有条件 PASS（严格条件；当时不能写成「判据全过 / 阶段 2 收尾正式包已通过」）。**

**一句话理由**：最终包的二进制与自动证据本身成立——run98 四个 job 全 success、全量 UI 134 条 / 0 failed / 0 skipped、logic 1536/0、IPA 2.5.2(4) 包内核验通过、正式态 `JZ_UI_TUNING` 0 define 且无调参入口、主二进制与 r94 不同、无底层逻辑改动/无旧 `ios/` 改动/未发现第二套真值；但交付判据还差三个实质闭合点：**（1）CI「旧线冻结」步骤实际报 `fatal: bad revision` 被 `|| true` 吞掉，是假绿；（2）F2 要求的「逻辑测试 ≥1536 基线」并未落实——`test_baseline.txt` 仍是 `min_tests=1530`；（3）正式文档有 6 处把「搜索范围条横向可滚」写成已落码，实际代码是固定 `HStack`；另有 U42 进度缓冲段未做且未进入阶段 2 未做清单，以及 U21 保活后已 push 的「最近播放」页切 Tab 返回不刷新。**

**是否可交付最终包**：
- **作为安装包（IPA）**：可交付。C1–C3/C5 均不改产品代码，同一 `9b820ede` 的 IPA 仍可放行；C4（U21 重入）建议按「已知限制」登记或下一包修。
- **作为「阶段 2 收尾 PASS」**：在 §4 的 C1–C5 完成前**不成立**。若要求「零已知功能回归」，则先修 U21 并重跑全量 CI，**当前包应判 FAIL**；若接受把 U21 明确登记为已知限制，则完成文档/闸门条件后为 PASS。

**条件摘要**：修旧线冻结闸并重跑 gates；把 logic 基线抬到 1536 并重跑 logic；补 UI 0 skip 闸；更正 6 处文档虚报并补登 U42/测试覆盖缺口；补提交文档/证据；U21 明确「修或登记」。详见 §4。

---

## 1 判据表（D1–D4 / F1–F6 / G30–G32）

> 判定口径：`PASS` = 有独立证据且满足；`FAIL` = 判据未达到或证据与事实不符；`未验（合理/不该）` = 缺运行时/真机证据；真机项已披露的属「合理」，未披露的模拟器覆盖缺口属「不该」。本表同时记录「结果事实成立但判据/闸门未落实」的情况。

| 判据 | 独立证据 | 判定 | 说明 |
|---|---|---|---|
| **D1** U 表本屏 A/已接受 C 项逐条有落点；B/不纳入项未动 | 逐文件读 `ios-v3` 关键 diff（55 文件，`git diff 853189d6..9b820ede -- ios-v3`）；U 表/FR-TRACE §重点 U 组与三份收尾状态；`ProgressPane.swift:37-62`；`DiscoverPagedRows`、`FavoritesScreen`、`DownloadFileStatusDot`、`MoreMenu/SourceSheet`、`Sleep*`、`Recognize*`、`Settings*` 核对；N01–N09 对照 | **FAIL（局部）**；其余 A/C 已落或已披露 | 大量 A/C 项有落点（U21/U25/U52/U47/U56–U61/U63/U65–U67 等），未发现 B/不纳入项被做进来（N01–N09 未做，U31 顺序保持，U49-B 保持）。**但 U42 的 0.34 缓冲段仍未实现**：`ProgressPane.swift:51-62` 只有轨/已播/圆点；它只在 `v3-UI-phase2-plan.md:86` 的 R10 待办里被提到，**没有进入 S2 索引 §3 或测试指南 §1.3 的未做清单**。按「已披露未做视觉项」才可放行；当前属于未披露漏项。 |
| **D2** 既有测试标识/文案/流程不变；新增/变更纯前端交互有用例 | run98 134 个 Test Case（全部 passed）；`SearchHeader.swift:89-103`、`SearchFocusUITests`、`SystemSurfaceUITests:69`、`SettingsUITests:434`、`SleepUITests:107,831-833`、`FavoritesUITests:296-397`；`search.scope` 全仓 grep；新用例清单 | **PASS（有保留；1 处标识移除已披露）** | 新交互均有至少一条用例：P6 自动开/随机不开（Favorites 2、Downloads 1、Discover 严格 helper、Recognize 2）、定位/Toast（SearchFocus、Discover、Favorites）、收藏滚动记忆（`FavoritesScrollMemoryUITests`）、三榜单分页（`assertHomeChartPages` 逐页 21/20 行）、Tab 保活（收藏切 Tab + `SystemSurface` 隐藏页不可点）。**保留项**：`search.scope` 容器标识被移除（`SearchHeader.swift` 注释、S2 索引 §1.1 已说明），子胶囊 `search.scope.<raw>` 恢复；`SystemSurfaceUITests:69` 从「发现页不存在」改为「`search.entry` 不可点」；`SettingsUITests:434` 从精确 `2.5.1 (3)` 改为格式正则；`SleepUITests` 卡内滑杆去掉 `adjust` 只走真实拖动。四处均是有理由的测试口径调整，但确实弱化了原断言；U21 的「重入补位」对已 push 页面无用例（见 §2 R5）。 |
| **D3** 截图对照；明/暗与旧版并排真机未做如实标注；无截断/重叠/白闪 | run98 simulator artifact 15,413,238 B / sha256 `396bc91a…`；74 条目=67 png+7 log；解压 `simulator-r98/` 与 zip 逐文件 sha256 一致；实看 16 张（launch/splash、01-launch、discover 模块顺序/网易重试/B 站整页、intent-favorites/downloads/search、about、sleep three-layers/download-sheet/presets、more-menu-dislike、queue-upcoming、player-cover、recognize/result） | **未验（部分合理 / 部分不该）** | 已看的截图无截断/重叠（局部内容被滚动/迷你条正常让位）；无 tuning 截图；真机明暗/新旧并排/录屏/AX5/白闪**未做且已披露**（合理）。**缺口**：run98 截图没有设置主页面、编辑页、批量写回、存储自检、播放诊断、音源详情、下载面板等新改屏；仅靠 `SettingsUITests` 等代码/用例不能替代视觉走查，且文档只披露「真机未做」，未说明模拟器截图覆盖不全（不该）。 |
| **D4** 共享组件（Tab/Mini/行/心/按钮/弹层）回归不破 | 134 条 UI 全过；`FavoritesScreen` List→ScrollView 后行/心/contextMenu；`SongRow`/`FavoriteButton`/`TabBar` 代码未改；`MoreMenu`/`SourceSheet` 仅 detent/滚动；`DownloadRow`/`DownloadFileStatusDot`；实看截图 | **PASS（自动回归）/未验（真机合理）** | 未发现共享组件硬回归；R4/R5 既有行为和用例仍过（`testStatusLineAndSelectionCircleAreTappable` 等）。保留：U21 隐藏页的 VoiceOver/AX 折叠真机未验；U21 重入缺口见 §2 R5；`SleepMiniSlider` 自绘后 AX adjust 不再被测（真机 VoiceOver 仍未验）。 |
| **F1** 正式包 `JZ_UI_TUNING` 移除、无入口/面板/保存/导出、`TuningStore` 不读写盘、`TuningUITests` 正式分支过 | `Package.swift:15-25` 无 define；`TuningStore.swift:50-56,73-86,141-155` 的 `#if JZ_UI_TUNING`；`PlayerTopBar.swift`/`PlayerScreen.swift` 入口/面板在 `#if`；`TuningUITests.swift:18-29`；run98 UI 日志 22364–22430；IPA 二进制字符串与 audit | **PASS（R7 口径如实）** | 正式态 0 define；`TuningUITests` 走正式分支：`player.tuning` 不存在，再断言 `tuning.panel/save/export` 不存在，1 passed，无 skip、无 tuning 截图；IPA 主二进制 `player.tuning`/`tuning.panel`/`tuning.save`/`tuning.export` 均为 0，`JZ_UI_TUNING` 为 0。**R7**：`UITuningFilePersistence` 仍编译、`AppContainer` 仍构造它（`AppContainer.swift:370-373`），构造只解析 Documents URL；`loadIfNeeded/saveNow/scheduleSave` 均编译排除，无文件读写；App 与 Widget 二进制各有 1 处 `ui-tuning.json` 字面量（Widget 来自 JZCore `FailureCopy`，App 另含 persistence 路径），**允许**，不以字符串不存在验收。文档已如实写明，未把「字面量不存在」当验收。 |
| **F2** logic ≥1536 基线；28 闸+28 考；旧线冻结；全量 UI 0 failed/0 skipped | run98 JSON/jobs；`r50652652267-gates…log` 28+28+pbxproj；`logic` 日志 1536/0；`run98-simulator-uitest.log` 134 passed / 0 failed / 无 skipped；本机 `run_all.py` 28+28（114.5s）；`test_baseline.txt:35`；`ios-v3.yml:57-67,144-170`；直接 `git diff ffb6ffb3 HEAD -- ios/` | **FAIL（严格口径；结果事实成立，闸门未落实）** | **实际结果**：gates 28 闸+28 考+pbxproj 绿；logic 1536/0；UI 134/0/0；旧 `ios/` 相对基线仅 `ios/FROZEN.md`（允许）。**但三条闸门不成立**：① **旧线冻结步骤假绿**——`frozen-baseline.txt` 前两行是 `#` 注释，workflow 用 `BASE="$(cat …)"`，`gates.log:317` 明确 `fatal: bad revision`，`git diff … \| grep … \|\| true` 把失败吞掉，`gates.log:320` 仍打印 `✔`，jobs 中步骤 5 为 success；即使 `ios/` 真被改，此步也不会红。实际旧线未改是我另行 `git diff` 核出的，不是该闸保出来的。② **基线**：`test_baseline.txt:35` 仍是 `min_tests=1530`；run98 logic 日志第 8227 行自述「执行 1536 条测试（基线 1530）」；F2 要求 ≥1536 基线，新增 6 条未被钉住。③ **UI 0 skip**：workflow 144–170 只查失败/`TEST SUCCEEDED`，不查 skipped；run98 实际 0 skip 是我逐条核日志确认，不是 CI 闸保证。 |
| **F3** 6 道 UI 验收门：能自动化的 PASS；真机项如实未验 | FR-TRACE UI-1~UI-6 表；run98 gates/ipa/UI；G30–G32；`AppearanceThemeTests`/`SplashTimelineTests` 在本机 28 闸外的 CI logic；截图 | **PASS（自动）/未验（合理：真机）** | UI-1 令牌/对比度自动验绿（G32）；UI-2 图标/开屏包内+G30+Splash 用例；UI-3 动效/Reduce Motion 代码+UI；UI-4 44pt/标签/hint 代码（**全量逐控件测量/真机 VoiceOver 未做**）；UI-5 视觉走查**未做**；UI-6 出包资源+IPA audit 全过。按「能自动化 PASS、真机如实未验」口径成立；但 UI-4/UI-5 的自动化覆盖本身有限（见 D3、U42）。 |
| **F4** 证据包 `evidence/v3-UI-S2/`（CI 四绿/工件/IPA/截图/索引/裁判） | 目录实存；run98 四份日志/JSON、IPA/zip/audit、simulator zip/解压、S2 索引、本文件；`git status` | **未验（部分合理）** | 自动证据完整、自洽、可核。**缺**：真机截图/录屏、明暗/新旧并排、调参前后对照（老板 JSON 未到）——已披露并允许；**但** 67 张截图的覆盖缺口未登记；**文档/证据/本文件尚未提交**（当前 HEAD 只有产品/代码提交；8 个文档/证据修改未提交，run98 的 CI 日志/JSON、`simulator-r98/`、`ipa-audit` 未跟踪；`ipa/` 与 artifact zip 按 `.gitignore` 不入库，记 sha256）；F4 的「独立裁判 PASS」在本文为有条件 PASS。 |
| **F5** 文档回填（FR-TRACE/需求/架构/旧稿/计划/指南/M8-S1 标注） | 逐份读 UI 相关章节与顶部标注；`git diff` 未提交状态；6 处 `横向可滚` grep；`requirements:711` vs 实际 `work/superseded-*` | **FAIL（局部）** | 回填主体完成：FR-TRACE UI 对齐片、需求 D-10/D-12/FR-APP/FR-SRCH/FR-LYR/FR-FAV/NFR-UI、架构「原型未评审/仅参考」更正、旧设计稿顶部作废标注、计划状态、M8-S1 未验披露、调参 R7 口径都到位；且多处明确「已落码≠已验收」「真机 0 验」。**但**：6 处写「搜索范围条横向可滚/改横向可滚」与代码相反（§2 R3）；U42 缓冲段和部分 R9/R10 测试缺口未入阶段 2 未做清单；`requirements:711` 说旧 M8 证据归档到 `evidence/v3-M8/device/superseded-ab0d0f40/`，实际在 `work/superseded-*`（`v3-M8-S1-device-checklist.md:4,9` 是对的）；`test-guide:58` 说 M5/M8 版本钉值到 `2.5.2 (4)`，M5 实际是 `2.5.2`（OCR 子串可过，但表述不精确）。 |
| **F6** 最终包（正式版无调参开关，2.5.2(4)）+ 证据 | IPA 5,924,455 B / sha256 `259d8584…`；22 条目；App/Widget Info.plist；`check_ipa_identity`；`audit_ipa_v3.py` 重跑 16/16；`jobs` run98 ipa；`Version.xcconfig`；`M5/M8` 场景 | **PASS（包本身）；证据提交/后续 M8 有前置** | IPA 为正式版本：App/Widget 2.5.2(4)、bundle id、`jzmusic`、background audio、方向、无 entitlements/App Group/CarPlay；主二进制 19,372,496 B / `01c6e93a…` 与 r94 19,150,976 B / `e5134b02…` 不同，和全部 `releases/*.ipa` 历史包不同；无调参入口（F1）。**前置**：`tools/dev/device_system_evidence.py:1387,1506` 仍钉 `2.5.0 (1)`（M8 重跑前必须同步，已披露）；`check_ipa_identity`/`audit_ipa_v3` 是人工脚本，不在 CI ipa 闸内；`device_system_evidence.py` 路径/版本是 M8 前置，不是本包产品缺陷。 |
| **G30** 资源门（图标/启动屏/Info） | run98 gates `G30 PASS` + 考试；本机 `run_all.py` PASS；独立看 `AppIcon.png` 1024×1024 RGB 无 alpha、`LaunchScreen.storyboard` `launchScreen="YES"` + `LaunchPaper`、无 imageView；IPA `LaunchScreen.storyboardc`/图标 | **PASS** | 与 P3-A 的「LaunchScreen 纯纸底」一致（U02 旧耳机标为既定调整，已披露）。真机 0–2s 白闪/录屏未验（允许）。 |
| **G31** 调参隔离门（正式态 0 define） | gates `G31 PASS` + 考试；本机 PASS；`Package.swift` 0 define；全仓 grep；IPA 字符串与 `TuningUITests` 正式分支 | **PASS** | 0 define；入口/面板/保存/导出不在正式包；`TuningStore` 读写盘编译排除；R7 允许字面量；没有把「字符串不存在」当唯一验收。 |
| **G32** 主色单源门 | gates `G32 PASS` + 考试；本机 PASS；`AppearancePolicies.swift:52-70`（浅色朱砂/暗色珊瑚、accent==accentFill）；`AccentColor.colorset` 明/暗值；`RootShellView.swift:99` 根 tint；`DesignTokens` 动态取色 | **PASS** | 明暗两值与令牌一致，根层 tint 在位；无青绿。真机明暗观感未验（允许）。 |

---

## 2 越界 / 虚报 / 回归风险

### 2.1 边界核验（先给结论：**未发现越界 / 未发现第二套真值**）

- **旧 `ios/`**：`git diff --name-only ffb6ffb3..HEAD -- ios/` 仅 `ios/FROZEN.md`（+11 行，允许）；`ios/` 无产品改动。**注意**：CI 的旧线冻结步骤本身失效（R1），所以这个结论来自直接 `git diff`，不是那一步。
- **底层逻辑**：`git diff 853189d6..9b820ede -- ios-v3/Packages/JZCoreKit/Sources ios-v3/Packages/JZMusicAdapters ios-v3/Packages/JZPlatform` 为空；`JZCoreKit/Tests` 仅 `HeartbeatEngineTests.swift` 改等待（测试侧）；App 层仅 `AppContainer.swift` 增加 DEBUG+demo 的收藏种子钩子、`Version.xcconfig`、`Package.swift` 去 define；`ios-v3` 共 55 个改动文件 = UI 源 43 + UITests 8 + App 2 + Core 测试 1 + Package 1（展示/动效/弹层/无障碍/测试），未改搜索/取流/播放/下载/收藏域逻辑。
- **测试钩子**：`JZ_DEMO_FAVORITES_RESET/SEED` 在 `AppContainer.swift:445-462`，`#if DEBUG` + `guard isDemo`（`demoEnabled` 仅 DEBUG + `JZ_DEMO=1`，`:465-471`），Release 常量折叠为 false；IPA 二进制 `JZ_DEMO_FAVORITES`/`JZ_DEMO` 均为 0。它通过真实 `library.addFavorite/removeFavorite` 播种/清理，`FavoritesScrollMemoryUITests` tearDown 清理；**仅测试路径，可接受**。无其它新增环境变量钩子。
- **第二套真值**：`DownloadFileStatusDot` 只读 `item.status/fileMissing/fileFacts?.unreadable/container` 与既有 `LocalLibraryPolicies.Writeback.sidecarOnlyContainers`（`DownloadFileStatusDot.swift:27-48`），未新增状态源；`DiscoverPagedRows` 分页是纯视图 `@State`，rank/队列仍由调用方整列决定；`Favorites` 滚动锚点是 `SceneStorage` 视图状态，不进 `LibraryStore`；`visitedTabs` 是纯视图状态；`Alignment` 图例只映射既有 `Alignment.State`；`SleepMiniSlider` 只复用 `onCommit` 模型命令，不新建引擎。**未发现第二套搜索/身份/取流/队列/封面/收藏/下载真值。**
- **调参**：`JZ_UI_TUNING` 0 define；正式态入口/面板不编译；`TuningStore` 仅默认值、无盘读写；`ui-tuning.json` 字面量保留属 R7 允许；`UITuningFilePersistence` 构造仅解析 URL、无读写；文档口径一致。
- **元数据**：`Version.xcconfig` 是唯一产品版本源；M5/M8 场景是测试期望值；`device_system_evidence.py` 的 2.5.0 是未同步的测试工具钉值（已披露，非产品真值）。

### 2.2 问题清单（按严重度；含虚报/漏项/回归/证据）

| # | 类型 | 位置 / 独立依据 | 严重度 | 建议 |
|---|---|---|---|---|
| **R1** | **闸门假绿（CI 未真正执行旧线冻结）** | `.github/workflows/ios-v3.yml:57-67`：`BASE="$(cat tools/dev/frozen-baseline.txt)"` 把 3 行全读入；`tools/dev/frozen-baseline.txt:1-3` 前两行是 `#` 注释；run98 gates 日志 `:317` `fatal: bad revision`；`:320` 仍打印 `✔`；`jobs50652652267.json` 步骤 5 = success；`tools/dev/verify.sh:43-46` 也不含旧线冻结 | **高（阻断「旧线冻结已过」宣称；非产品缺陷）** | 改 workflow：`BASE="$(grep -v '^[[:space:]]*#' tools/dev/frozen-baseline.txt \| sed '/^[[:space:]]*$/d' \| head -1)"`；去掉 `git diff` 的 `\|\| true`（失败即红）；用 `git diff --exit-code`/`--name-only` 并保留 `FROZEN.md` 例外；加一条「篡改 `ios/` 应红」的自检/考试；重跑 gates。实际 `ios/` 已由我直接 diff 确认未改。 |
| **R2** | **F2 基线未落实** | `tools/dev/test_baseline.txt:35` `min_tests=1530`；run98 logic 日志 `:8227`「执行 1536 条测试（基线 1530）」；F2 要求 ≥1536 基线 | **中（判据未达）** | 把 `min_tests` 抬到 `1536`（或明确记录 F2 基线口径为 1530）；重跑 logic 确认 1536/0；以后新增断言同步抬基线。 |
| **R3** | **虚报：搜索范围条「横向可滚」** | 代码 `SearchHeader.swift:88-103` 是固定 `HStack`，注释明确「不要在外面套 ScrollView」；文档 6 处写已改横向可滚：`S2-EVIDENCE-INDEX.md:83`、`FR-TRACE.md:603,645,678`、`v3-UI-plan.md:122`、`需求文档:795` | **中（文档与实现相反；AX5 风险被掩盖）** | 二选一：① 正确实现可滚且不盖子标识（用外层 ScrollView + 内层 `.accessibilityElement(children: .contain)` 并回归 `search.scope.<raw>`），或 ② 把 6 处改为「仍为固定 HStack；标准字号下可放下；AX5 横向溢出未验」，并在未做/未验中登记。 |
| **R4** | **未披露缺项：U42 0.34 缓冲段** | `v3-UI-ALIGN-INVENTORY.md:143`（U42-A：0.20 轨 / 0.34 缓冲 / 12pt 圆点）；`ProgressPane.swift:51-62` 只有轨/已播/圆点；`v3-UI-phase2-plan.md:86` 仅把「进度缓冲段」列在 R10 待办；`S2-EVIDENCE-INDEX.md:105` 与 `v3-UI-test-guide.md:40` 均未列 | **中（未披露漏项；属视觉细节）** | 若需真缓冲，先让 `PlayerModel/PlaybackEngine` 暴露既有缓冲真值（不要视图形造第二源）再画；本轮不做则在指南/S2 索引/FR-TRACE 明确登记「U42 缓冲段未做」。 |
| **R5** | **回归风险：U21 保活后已 push 的「最近播放」页不重读** | `RootShellView.swift:120-131,183-198,395-410`：keepalive 保留 Discover 导航栈，重入只调 `discoverModel.start()`；`RecentPlaysScreen.swift:35` `.task { await reload() }` 只在首次出现跑；`DiscoverHomeSections.swift:131-137` 从最近模块 push `RecentPlaysScreen`；`RecentPlaysScreen` 的 `@State tracks` 不观察 store | **中（真实边界回归；未测试、未披露）** | 在 `syncTabOnReentry(.discover)` 触发 Recent 页重读（如 `onRecentReentry`/通知/store 观察），或让 `RecentPlaysScreen` 观察 `RecentPlayRecording`/`onAppear` 重读；补一条「在最近播放页→切下载播新歌→切回最近播放页，新歌出现」的 UI 用例。若本包不修，必须在指南/索引登记为已知限制，并说明可下拉刷新。 |
| **R6** | **CI 不守 UI 0 skip** | `.github/workflows/ios-v3.yml:144-170` 只查 `TEST SUCCEEDED`/`Test Case .* failed`/`Executed ... failures`；不查 skipped；`verify.sh` 对 logic 有 `grep -q "skipped"`，对 UI 无 | **中（闸门弱；本次实际 0 skip）** | 在 UI step 加 `grep -qE "Executed 134 tests, with 0 failures"` 及 `! grep -qE "Test Case .* skipped"`/`skipped` 检查（注意排除 `Metadata extraction skipped` warning，按 `Test Case`/`Executed` 行判断）；重跑/保留 run98 日志证据。 |
| **R7** | **文档未做清单不完整** | `v3-UI-test-guide.md:40` 只列 U26/U28/U57/U59/U68/U19；缺 U23/U13 全仓/U14 ScrollTouchPolicy/U15 刷新触觉/U16 歌单 pageSwap/U34 下载定位/U37 流式/U44/U58/U69/U70 其余等；`S2-EVIDENCE-INDEX.md:105` 较全但仍缺 U42 缓冲段、R9 测试缺口；`v3-UI-plan.md:85` 也不含 U42 | **低-中（诚实性/对齐）** | 以 S2 索引 §3 为底，补 U42、R9 测试缺口（mini prev/next/export/4s/swipe/badge/natural splash）及 U16/U70 等；测试指南 §1.3 至少指到完整清单；不要只留「等」字。 |
| **R8** | **测试覆盖被收窄/调整** | `SystemSurfaceUITests.swift:69` 改验不可点（隐藏树限制；已披露）；`SettingsUITests.swift:434` 只守版本格式（About 读 bundle，`BundleVersionLive.swift:13-16`，CI ipa 守包内版本）；`SleepUITests.swift:107,831-833` 卡内自绘滑杆不再 `adjust`；`TuningUITests.swift:18-29` 正式分支无显式 `player.tuning` 断言（依赖入口不存在） | **低-中** | 接受这些为平台限制/解耦，但需登记「AX adjust/VoiceOver、About 实际显示值、调参入口」的覆盖缺口；建议补一条 `About` 版本显示值来源单测/断言（可读 `BundleVersionLive` mock），以及真机 VoiceOver 调整卡内滑杆的清单。 |
| **R9** | **模拟器截图覆盖缺口** | `simulator-r98/` 67 png 无设置主页、编辑/批量写回/存储自检、播放诊断、音源详情、下载面板等；`run98-simulator-uitest.log` 70 条 shot（66 唯一 + `01-launch` = 67）可核对；文档只披露「真机未做」 | **低-中（证据完整性）** | 补这些屏的截图（可下一轮全量跑时加 `attachScreen`），或在 S2 索引逐屏登记「无 run98 截图」；不要用「67 张」暗示全屏覆盖。 |
| **R10** | **文档/证据未入库** | `git status`：8 个 docs/evidence 文件 M；run98 的 CI 日志/JSON、`simulator-r98/`、`ipa-audit-r98.json` 未跟踪（`ipa/`、`ci/*.zip` 按 `.gitignore` 不入库，只记 sha256）；HEAD 仍 `9b820ede`；`judge` 文件为本次新增；`S2` 索引/指南仍写「独立裁判待出」 | **低-中（交付卫生）** | 裁判条件闭合后一次性提交 docs/evidence/judge（确保 `git diff 9b820ede..HEAD -- ios-v3` 为空）；不要只留工作树；`ipa/` 与 artifact zip 按仓库约定不入库，保留 sha256/字节数记录；提交后再回填「裁判结论/证据提交」。 |
| **R11** | **使用坑：下载面板的拖动条是装饰** | `DownloadPanel.swift:42-49` 注释「拖动指示条……不接拖拽关闭，仅作形态提示」；`DownloadPanel` 是底部 overlay 非系统 sheet；用户可能拖它没反应 | **低** | 要么把拖动条做成可拖拽关闭，要么去掉/改成无拖动语义的短横线并在指南说明关闭方式；至少别让老板误以为坏。 |
| **R12** | **真机/AX 风险点（已披露但值得提前说）** | `MoreMenu`/`Queue`/`Source` 纸底在深色播放页截图正常；`SleepMetrics.swift:76` 音量 sheet 从 300 改回 220（注释自认 207 内容、上下约 6.5pt 余量）；`SearchHeader` 固定 HStack；`DiscoverScreen`/`Recent` 重入；真实封面在演示队列为 nil（player-cover 为占位） | **低-中** | 真机至少走：小屏/AX5 下音量 sheet 开关层是否裁切、搜索范围条是否溢出、真实封面进入播放页的模糊/阴影、隐藏 Tab 的 VoiceOver 朗读、最近播放页切 Tab 回读；异常即按「回退 R5/R12」处理，不要现场加补丁。 |
| **R13** | **M8 前置与文档小错** | `tools/dev/device_system_evidence.py:1387,1506` 仍 `2.5.0 (1)`（已披露于 plan:87 / guide:58）；`requirements:711` 旧证据路径写 `evidence/v3-M8/device/superseded-ab0d0f40/`，实际 `work/superseded-*`；`guide:58` 说 M5/M8 钉值都是 `2.5.2 (4)`，M5 是 `2.5.2` | **低** | M8 重跑前同步脚本版本钉值并复核 `M8_SYS_ABOUT`；修正 requirements 路径和指南措辞；旧证据已在 `work/superseded-*`，不混入新包。 |
| **R14** | **CI 设计弱项（非本次失败）** | `check_ipa_identity`/`audit_ipa_v3` 不在 `ios-v3.yml`（人工脚本）；`ipa` job `needs` 仅 logic，不依赖 gates/simulator；本次 run98 全绿、我独立跑过两脚本，结论成立 | **低** | 把 binary identity/audit 纳入 ipa job（或最终出包脚本必须调用），并让最终包选择依赖四 job 全绿；当前人工证据可保留。 |

> **老板安装/使用最可能踩的坑（非交付前提，仅真实风险 + 建议）**：
> 1. **M8-S1 系统面未在 2.5.2 真机重跑**（Widget/快捷指令/车载/通知/导出诊断/深链/关于）：新 UI 包上这些仍是旧证据；建议先按 `v3-M8-S1-device-checklist.md` 人工段过一遍，尤其通知/车载/导出；成本约一次真机走查。
> 2. **最近播放页切 Tab 返回旧数据**（R5）：先下拉刷新；如果老板常用「最近播放」，建议下一包修。
> 3. **搜索页大字号**：默认字号正常（`intent-search.png` 4 胶囊 + 定位同排可放下），AX5 下固定 HStack 可能溢出；建议等实现/验证可滚后再用大字。
> 4. **助眠音量 sheet 220**：默认 402×874 正常（`sleep/download-sheet.png` 四行完整），小屏/大字号可能压到开关层；出现裁切先改回 300（`SleepMetrics.swift:76` 一处）。
> 5. **下载面板拖动条**（R11）只是提示、不能拖；关闭请点遮罩/关闭/取消；别误报「拖不动」。
> 6. **播放页真实封面**：演示队列无封面（`player-cover.png` 是占位），真实封面下的模糊/阴影/换歌淡入未在模拟器证据里；老板装包后用带封面的真实歌曲看一次。
> 7. **不要以 `ui-tuning.json` 字样判断调参残留**：R7 允许字面量，正式态无入口、无读写；看 `TuningUITests` 正式分支与 `player.tuning` 即可。

---

## 3 已知未做/未验清单核对

| 项 | 是否如实登记 | 核对结果 |
|---|---|---|
| U26 榜单 96 品牌标、U28 其余空/骨架、U57 工具栏/多选条/未对齐明细、U59 部分（恢复自动/来源/原文件名/绿蓝图例）、U68 其余 detent、U19 其余 Toast、U23 侧栏、U13 全仓 `.plain`、U34 下载列表定位、U37 流式、U33 徽章、U58 其余、U44 换歌淡入/音源行、U69、U14 `ScrollTouchPolicy`、U15 刷新触觉、N01/N02/N03/N08 | **是**（主体） | S2 索引 `:105`、FR-TRACE `:617,702-715`、清单 §10 `:324`、计划 `:86-87`、测试指南 `:40`（子集）均未把它们写成已完成；未发现「未做写成已做」。 |
| U42 0.34 缓冲段 | **否（漏报）** | 清单/FR-TRACE U42/指南/S2 索引均未列；只在 plan R10 待办；属未披露缺项（R4）。 |
| R9/R10 残余测试缺口（mini prev/next 点击、export JSON、4s 回位/逐字/夹取直接断言、下滑收起、badge UI、自然退场/Reduce Motion/回前台、U42 缓冲） | **部分** | 计划 `:86` 把 R9/R10 其余项「以独立裁判为准，不在本轮写成已收口」，但最终「已知未做/未验」清单未逐项列；其中若干已由真机未验覆盖，mini prev/next、export、badge 等测试缺口没有明确登记。 |
| 真机 0 验（触觉/亮带/开屏录屏/AX5/VoiceOver/明暗并排/录屏/M8-S1 人工段） | **是** | S2 索引 `:102`、FR-TRACE `:617,705`、清单 `:326`、测试指南 `:41,58`、计划 `:87` 均如实写；未发现回填成已验。 |
| 调参 JSON 未到 → 默认值定稿 | **是** | 计划 `:15`、测试指南 `:3,35,49`、S2 索引 `:104`、FR-TRACE `:627` 均说明；未假装老板调参。 |
| `ui-tuning.json` 字面量在包内 / R7 | **是** | 计划 `:46`、指南 `:49`、S2 索引 `:104`、FR-TRACE `:604,697`、`v3-UI-plan:19` 均按「无 I/O、字面量允许、不以字符串不存在验收」写；与 IPA 实扫一致（App/Widget 各 1 处）。 |
| M8-S1 人工段并入/旧证据标注 | **部分** | 未重跑已披露；旧证据在 `work/superseded-*`，但 `requirements:711` 写成 `evidence/v3-M8/device/superseded-ab0d0f40/`（R13）；指南只说未验，未提旧证据位置。 |
| U21 重入（已 push 页面） | **否（新发现漏报）** | 见 R5；文档只写「重入补位：发现重读/下载对账/识曲历史/设置计数」，未覆盖 push 的最近播放页。 |
| 模拟器截图未覆盖的屏（设置/编辑/写回/自检/诊断/音源/下载面板） | **否（漏报）** | 文档只披露真机未做，未说明 67 张的覆盖面；见 R9。 |

**结论**：没有发现把真机未验写成已验、把未做写成已做（除 R3 的「横向可滚」这一类实现口径）；但清单**有漏报**：U42 缓冲段、U21 重入、R9 测试缺口、部分 U 组（测试指南只列子集）与截图覆盖；按 judge-request「未披露缺项按 FAIL 或严格条件」处理。

---

## 4 阻断交付项 / 可后补项

### 4.1 阻断「判据全过 / PASS」的条件（C1–C5）

> C1–C3、C5 **不要求重打 IPA**；C4 视是否要求零已知回归。

- [ ] **C1 修旧线冻结假绿并重跑 gates（R1，最高优先）**：修正 `ios-v3.yml:57-67` 的基线读取与错误屏蔽；增加「改 `ios/` 应红」自检；重跑 gates（或提供修正后的 CI gates 结果）并归档。附：把 UI 0 skip 检查加进 simulator step（R6），把 binary identity/audit 纳入 ipa 或最终出包脚本（R14，可后补）。
- [ ] **C2 抬 logic 基线并重跑 logic（R2）**：`tools/dev/test_baseline.txt` `min_tests=1536`；重跑 `verify.sh --logic-only`，确认 `Executed 1536 tests, with 0 failures`；在索引/指南写明「基线 1536」。
- [ ] **C3 文档更正与漏项补登（R3/R4/R7/R13）**：6 处「横向可滚」改为事实（或实现可滚并回归）；U42 缓冲段与 R9/R10 测试缺口进入未做/未验清单；测试指南 §1.3 指向完整清单；修正 M8 旧证据路径与 M5/M8 版本 pin 措辞；保持「已落码≠已验收」。
- [ ] **C4 U21 重入（R5）二选一**：① 修 `RecentPlaysScreen`（及类似 push 详情）重入刷新 + 补用例，出新包并重跑全量 CI（则当前 IPA 不 PASS）；或 ② 在本包指南/S2 索引明确登记为已知限制（可下拉刷新、下一包修），由老板/验收方知情接受。**若采用②，本包可交付；若要求零已知功能回归，必须①。**
- [ ] **C5 证据/文档提交（R10）**：将 8 个修改文档、run98 的 CI 日志/JSON、`simulator-r98/`、`ipa-audit-r98.json`、本裁判文件提交（仅 docs/evidence/judge，不改 `ios-v3`；`evidence/*/ipa/` 与 `evidence/*/ci/*.zip` 按 `.gitignore` 约定不入库，记录 sha256）；提交后确认 `git diff 9b820ede..HEAD -- ios-v3` 为空，并在 S2 索引/计划/指南回填本裁判结论；`HEAD = origin`（如需推）。

### 4.2 可后补项（不阻断本包，但应登记/下一轮做）

- U42 缓冲段实现（需先有缓冲真值）、其余 U 组（U26/U28/U57/U59 余项/U68 其余/U19 其余/U23/U13 余量/U14/U15/U16/U34/U37/U44/U58/U69/U70 其余）按现有清单推进。
- 测试补齐：mini prev/next 点击与解析中 spinner、export JSON、4s 自动回位/逐字/夹取直接断言、下滑收起、badge UI、自然退场/Reduce Motion/回前台、`Favorites` 重启后滚动恢复、U21 重入、About 实际版本显示值、卡内滑杆 AX adjust/VoiceOver。
- 证据补齐：设置/编辑/批量写回/自检/诊断/音源/下载面板等 run98 截图；真机明暗 × 各屏并排、开屏 0–2s 录屏、真实封面播放页、触觉/亮带、AX5/VoiceOver、M8-S1 人工段。
- 真机/体验：下载面板拖动条（R11）、音量 sheet 220 在小屏/AX5 的表现（R12）、搜索范围条大字号（R3）、`device_system_evidence.py` 同步 2.5.2(4)（R13）。
- CI 加固：UI skip 检查、binary identity/audit 纳入 CI、最终包依赖四 job 全绿。
- iPad M8-S2、M9（不在本片）。

---

## 5 独立证据（实际读/跑/核过什么）

**Git / 范围**
- `git rev-parse HEAD` = `git rev-parse origin/v3/m5-library` = `9b820edeac0583c73ce1836f1f267bb09a23e8ef`；`git status`：`ios-v3/` 干净；8 个 docs/evidence 修改（清单见 R10）；run98 的 CI 日志/JSON、`simulator-r98/`、`ipa-audit-r98.json` 未跟踪，`ipa/` 与 `ci/*.zip` 被 `.gitignore` 忽略；`judge-stage2.md` 审查前不存在。
- `git diff --stat 853189d6..9b820ede`：174 文件（其中 `ios-v3` 55、`ios/` 0）；`git diff 853189d6..9b820ede -- ios-v3/Packages/JZCoreKit/Sources ios-v3/Packages/JZMusicAdapters ios-v3/Packages/JZPlatform` 为空；`JZCoreKit/Tests` 仅 Heartbeat 等待；`ios-v3` 改动为 43 个 UI 源文件 + 8 个 UITests + AppContainer/Version.xcconfig + Package.swift + Heartbeat 测试（2 个场景版本 pin 在 `tools/dev/scenarios/mtc/`）。
- 直接旧线冻结：`git diff --name-only ffb6ffb33ff89b6f51b9610dcd9ced49c70eca34 HEAD -- ios/` → 仅 `ios/FROZEN.md`；`frozen-baseline.txt` 3 行内容已核对。
- 人工扫 `ios-v3` 中 `JZ_UI_TUNING`：只有 `#if`/注释；`Package.swift` 无 `.define`；`JZ_DEMO_FAVORITES` 只出现在 `#if DEBUG` 钩子与 UI 测试；`grep` 结果逐条看过。

**CI run98（文件核验）**
- `run50652652267.json`：`run_number=98`、`id=50652652267`、`head_sha=9b820ede…`、`head_branch=v3/m5-library`、`status=completed`、`conclusion=success`。
- `jobs50652652267.json`：4 jobs 全 success（gates/logic/ipa/simulator），head 均 `9b820ede…`；gates 步骤 3/4/5/6 success；simulator `UI 测试` step success。
- gates 日志：28 闸 + 28 考全绿（`:389` 等）、pbxproj 132 对象/3 target；同时 `:317` 有 `fatal: bad revision`，`:320` 假 `✔`（R1）。
- logic 日志：`Executed 1536 tests, with 0 failures`；`:8227`「执行 1536 条测试（基线 1530）」；Heartbeat 用例 `:5755-5756` passed；run97 日志 `:5761` 同用例 `XCTAssertTrue failed`（10.394s）。
- simulator：`run98-simulator-uitest.log`（1,645,233 B，sha256 `197fc620…`，与 artifact `build/v3-uitest.log` 相同）——134 个 `Test Case` 全 `passed`；17 个 suite 全 passed；`Executed 134 tests, with 0 failures`；`** TEST SUCCEEDED **`；无 `Test Case ... skipped`；唯一 `skipped` 是 `:610` 的 `appintentsmetadataprocessor` warning。`TuningUITests` `:22364-22430` 正式分支 passed。
- ipa：`版本：v2.5.2 (build 4)`；`BUILD SUCCEEDED`；`✔ 版本单一源、Widget 嵌入/构建号/id、URL scheme、无 App Group 都通过`。
- 本机复跑：`python tools/gates/run_all.py` → 28 闸 + 28 考全绿（114.5s，exit 0）；`python tools/ios/check_pbxproj_v3.py` → 132 对象/3 target 通过；G30/G31/G32 均 PASS。
- 未跑：真机、Xcode、模拟器、`swift test`（只读审查，WSL 的 Swift 可用但未在仓库内跑构建，避免写 `.build`；logic 以 run98 日志为准）。

**simulator 工件**
- `r50652652267-v3-simulator-evidence.zip`：15,413,238 B，sha256 `396bc91ad06d7ac0443c25aa5446a48fff23905f02ad331654b8f1601ecbb32d`；`testzip()` 无坏块；74 个非目录条目 = 67 png + 7 log。
- 逐文件 sha256 与 `simulator-r98/` 对比 74/74 一致（zip 内 `build/*.log` 对应本地 `logs/*.log`）；`tuning` 无条目/无目录；无 tuning 截图。
- 日志：`v3-sim-build.log` `BUILD SUCCEEDED`；`a1-*` 4 份 + `a1-drill-result.log` 均如预期；`v3-uitest.log` 同上。
- 截图：实看 16 张（见 D3）；无截断/重叠；`player-cover.png` 为无封面占位；`sleep/download-sheet.png` 220 高下四行完整；`intent-search.png` 标准字号下 4 胶囊 + 定位同排。

**IPA**
- 文件：`JZ-Music-v2.5.2-9b820ed-r98-ios-unsigned.ipa` = 5,924,455 B，sha256 `259d8584cc454150f87a329f7131fd04e37f5cb4ebb9c14252cdf6f274f1ca5a`；zip artifact `5,867,259 B`，sha256 `ee9f0d22…`（与归档 `.zip` 同）；22 条目，`testzip` 无坏块。
- `Payload/JZMusicHelper.app/Info.plist`：App `com.jz.musichelper`、2.5.2(4)、`MinimumOSVersion 17.0`、`jzmusic`、background audio、iPhone 竖屏 + iPad 4 方向；Widget `com.jz.musichelper.widgets`、2.5.2(4)、WidgetKit；无 entitlement/App Group/CarPlay/Live Activity 文件或字符串。
- 二进制：App 19,372,496 B，sha256 `01c6e93a08a250c2…`；Widget 2,689,064 B，sha256 `f3ead405…`；r94 App 19,150,976 B，sha256 `e5134b02325bdd78…`。
- `check_ipa_identity.py --new r98 --against releases/*.ipa` → 与所有历史包不同；`--against r94` → 不同；`audit_ipa_v3.py` 重跑到临时文件 → 16/16 checks ok，与归档 `ipa-audit-r98.json` 一致。
- 二进制字符串：`ui-tuning.json` App 1 / Widget 1；`JZ_UI_TUNING` 0；`player.tuning`/`tuning.panel`/`tuning.save`/`tuning.export` 0；`JZ_DEMO_FAVORITES`/`JZ_DEMO` 0；无 App Group/CarPlay 等。

**代码/文档**
- 读过的关键代码：`RootShellView.swift` 全文、`FavoritesScreen.swift` 全文、`ProgressPane.swift`、`RecentPlaysScreen.swift`、`SearchHeader.swift`、`DiscoverPagedRows.swift`、`DiscoverHomeSections.swift`、`DownloadFileStatusDot.swift`、`DownloadRow.swift`、`DownloadPanel.swift`、`DownloadEntry.swift`、`MoreMenu.swift`、`SourceSheet.swift`、`SleepLevelSlider.swift`、`SleepTile.swift`、`SleepScreen.swift`、`SleepVolumeSheet.swift`、`Recognize*`、`Settings*`、`TuningStore.swift`、`AppContainer.swift` 相关段、`UITuningFilePersistence.swift`、`Package.swift`、`Version.xcconfig`、`TuningUITests.swift`、`SleepUITests` 相关段、`SettingsUITests` 相关段、`SystemSurfaceUITests` 相关段、`FavoritesUITests` 新类、`DiscoverUITests` 分页 helper、`HeartbeatEngineTests` 改动、`check_ipa_identity/audit_ipa_v3/run_all/verify.sh`、workflow 关键段。
- 读过的文档：judge-request、S2 索引、phase2 计划、清单、测试指南、FR-TRACE UI 节、需求 UI/拍板/验收门、S1 裁判、架构顶部标注、旧稿标注、M8-S1 checklist 相关段、requirements 行 711。
- 独立检查 G30：`AppIcon.png` 1024×1024 RGB（无 alpha）；LaunchScreen storyboard `launchScreen="YES"` + `LaunchPaper`（0.980/0.973/0.953）、无 imageView；G32：浅/暗 accent 值、根 tint、AppearancePolicies 明暗 7 令牌与 `accent==accentFill`。

---

## 6 限制

1. **无真机/无 USB/无 Xcode 本机**：不能安装/签名 IPA、不能跑模拟器 UI、不能验证触觉/亮带/开屏 0–2s 录屏/真实封面/AX5/VoiceOver/手势/明暗并排/M8-S1 人工段；这些只能按已披露未验处理。
2. **未联网复核 GitHub API**：run98 的 JSON/日志/工件取自仓库证据包，无法独立确认远端 artifact 与本地文件逐字节同源；但 run JSON/jobs/日志/zip/IPA 之间内部一致，且哈希/字节数与索引一致。
3. **未本机重跑 `swift test`**：为保持只读（避免在仓库内写 `.build`），logic 以 run98 归档日志 + 测试文件计数（1536 个 `func test`）核对；未独立复跑 1536 条。
4. **截图只抽查 16/67**：未逐张看全部 67 张，也未看未覆盖屏；D3 的「无截断/重叠」仅对抽查图成立；「无白闪/开屏录屏」无证据，不能判。
5. **UI 全量结论依赖 CI 归档**：本机没有运行模拟器；`run98-simulator-uitest.log` 可逐条核对，但不是本机现场复跑。CI 未守 skip（R6）是我人工核日志确认 0 skip。
6. **文档仍在未提交工作树**：审查以当前工作树文档为准；`HEAD` 上的文档还是 run98 回填前状态；若提交后文档再改，需按本报告重新对账（尤其 R1–R5）。
7. **静态推断边界**：U21 最近播放页 stale、下载面板拖动条、Sleep 220 风险、搜索/AX5 溢出是代码+截图推断，未真机复现；U42 缓冲段是代码事实（无 buffer 层）。
8. **真机未验不阻断交付**：本报告不把触觉/亮带/录屏/AX5/VoiceOver/新旧并排/M8-S1 人工段列为交付前提，但必须保持「未验」；若老板验收时出现实际故障，应有回退/下一包路径。

---

## 8 第二轮复审（run #102 / `881bdb21`；最终结论：**PASS**）

> 复审：独立裁判（同一人，未参与实现）；时间：2026-12-21；只读核验 + 只写本文件；未 commit/push、未触发 CI、未连真机。最终被验 commit **`881bdb21`**（`origin/v3/m5-library` 同点）；最终 run **#102**（run id 50697816641）；最终 IPA `evidence/v3-UI-S2/ipa/JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa`（5,932,234 B；sha256 `e5c0bbff79d509af1dcf6f299b4b13272cac80ce61328957cfa8e576f7dd11f2`）。
>
> **结论：PASS。** 首轮 C1–C5 全部闭合；未发现新的越界改底层/旧 `ios/`/第二套真值/虚报/阻断性漏项；**最终包可交付、可发 IPA 群**。首轮 §0–§6 保留作审计轨迹；以本节为最终口径。非阻断清理见 §8.6（不影响 PASS 与发送）。

### 8.1 C1–C5 闭合核验

| 条件 | 独立核验（本次实际读/跑/核） | 状态 |
|---|---|---|
| **C1** 旧线冻结假绿 + 自检 + UI 0 skip 闸 + IPA audit 入 CI | **脚本**：`tools/dev/check_ios_frozen.sh` 取首个非注释行、`git rev-parse` 校验 commit、`git diff` 不再 `|| true`；`check_ios_frozen_selftest.sh` 用临时 index + `commit-tree` 篡改受冻文件、不 checkout。**实跑**：`bash tools/dev/check_ios_frozen.sh` → exit 0（基线 `ffb6ffb3…` 无改动）；`bash tools/dev/check_ios_frozen_selftest.sh` → exit 0（`✔ 旧线冻结自检：篡改 ios/ 后判定报红（抓得住）`），跑后 `HEAD`/工作树无变化。**run102**：`gates` 日志 `:305/:310` 冻结、`:311` 自检、`:295/:378` 28+28、`:300/:379` pbxproj 132/3、`:383/:385` verify 判据全过；全文无 `bad revision`/`fatal:`；`jobs` 步骤 5/6/7 全 success。**UI 0 skip**：workflow `:171-175` 加 `Test Case '.*' skipped` 红闸 + 通用 `Executed N tests, with 0 failures`；run102 136 个 Test Case 全 passed、无 skipped。**audit**：workflow `:492-498`、ipa 日志 `:318-341`、artifact 内 `build/ipa-audit.json` 16/16 且与归档一致；timeout 160。 | **闭合** |
| **C2** 基线 1536 | `tools/dev/test_baseline.txt:36` `min_tests=1536`；run102 logic 日志 `:8234`「执行 1536 条测试（基线 1536），0 失败」、`:8227` `Executed 1536 tests, with 0 failures`；run100 的 `testRestoreNotInterestedClearsAndAllowsArtistAgain` 失败已由 `8c115cce` 测试侧同步修掉（run102 日志 `:5799` passed）。 | **闭合** |
| **C3** 文档更正 + 漏项补登 | **6 处「横向可滚」**：当前 6 份文档 + `v3-UI-plan` 均无该宣称（仅 S2 索引 §1.1 的历史记录与 `judge-request` 引用保留旧词）；`SearchHeader` 固定 `HStack`、`search.scope` 容器 id 已移除、AX5 横向溢出未验已写入指南 `:26`、FR-TRACE `:603/:647`、需求 `:795`、清单 `:143`。**U42 0.34 缓冲段**已登记未做：指南 `:41`、FR-TRACE `:618/:647/:717`、清单 `:143/:324`、S2 索引 `:126`、计划 `:89`。**R8/R9 测试缺口**（指南 `:44`、FR-TRACE `:719`、计划 `:90`、S2 `:127`）、**R10 截图缺口**（指南 `:45`、FR-TRACE `:720`、计划 `:91`、S2 `:128`）、**R12 真机风险**（指南 `:47`、FR-TRACE `:706`、清单 `:326`）均已登记。**R13**：`requirements:711` 改为 `work/superseded-ab0d0f40/`；M5=`2.5.2`、M8=`2.5.2 (4)`；`device_system_evidence.py:1387,1506` = `2.5.2`/`4`（L223 标题保留，已披露）。 | **闭合（指定项）；旧状态残留见 §8.6** |
| **C4** U21 重入（R5） | 代码：`TabReentrySignal.swift:1-18` 环境信号；`RootShellView.swift:38,129,206` 重入自增/下发；`RecentPlaysScreen.swift:12,40-42` `onChange` 重读 `store.recentPlays()`；纯视图事件、不存业务数据。测试：`DiscoverUITests.swift:737` `testRecentPageRefreshesAfterTabReentry`，run102 `51.149s passed`；验证「最近页→设置清空→切回发现仍在最近页、旧行消失/空态/0 首→返回首页 section 消失」。`run102` 136 条 = run98 的 134 条全保留 + 2 条新增（无删除/改名）。 | **闭合** |
| **C5** 提交树 | `HEAD` = `origin/v3/m5-library` = `4606434c5023eff68f18a08fa1acb6fb7b33da81`；`git diff --name-only 881bdb21..HEAD -- ios-v3` 为空；`judge-stage2.md`/`judge-request.md` 已随首轮证据入库；`simulator-r98/`、`simulator-r102/` 各 67 png 入库；`ci/` 的 run102 JSON/4 份 job 日志/`run102-simulator-uitest.log`/`ipa-audit-r102.json` 均在库；`ipa/`、`ci/*.zip` 按 `.gitignore` 不入库并记 sha256。`README` 未见；解压 log 入库细节见 §8.6。 | **闭合（核心）；证据小缺口见 §8.6** |

**R11/R12/R13/R14 处置**：R11 已修（`DownloadPanel.swift:42-66,407-411`：热区 20pt、阈值 32、`sheet.download.handle`、VoiceOver action；`DownloadsUITests.swift:283` 新用例 run102 `20.376s passed`，并回归「关闭」路径）；R12 已逐项登记、真机未验保留；R13 已修；R14 **部分**——audit 与 UI 0-skip 已入 CI，`check_ipa_identity` 仍为人工、`ipa` job 仍只 `needs: logic`（低，见 §8.6）。

### 8.2 run102 / 产物 / 行为核验

- **CI**：`run50697816641.json`：run 102、id 50697816641、head `881bdb215dc2758fc2ba0b2c53f470b56944b23e`、branch `v3/m5-library`、completed/success。`jobs50697816641.json` 四 job success（gates/logic/ipa/simulator）。
- **gates**：28 闸+28 考（56 项）两次通过；pbxproj 132/3；旧线冻结 + 自检；无 `bad revision`；`verify.sh --gates-only` 在 CI 内再跑一遍（`:318-385`）。本机 `bash tools/dev/verify.sh --gates-only` 独立复跑：**56 项全绿（282.1s）+ pbxproj + 旧线冻结 + 自检 + `✅ 判据全过`，exit 0**。
- **logic**：`Executed 1536 tests, with 0 failures`；基线 1536；`testRestoreNotInterestedClearsAndAllowsArtistAgain` passed；run97/run100 的 logic 红均为测试同步（等待/consume 时序），产品 `JZCoreKit/Sources` 无改动。
- **ipa**：v2.5.2(4)，`BUILD SUCCEEDED`，CI 内 audit 16/16；artifact `5,876,273 B`（sha256 `ff030f61…`，与归档 `.zip` 同）含 `out/*.ipa` + `build/ipa-audit.json`；artifact 内 audit 与 `ipa-audit-r102.json` 完全相同。
- **simulator**：`run102-simulator-uitest.log`（1,713,398 B；与 `simulator-r102/logs/v3-uitest.log` 逐字节相同）——136 个 `Test Case` 全 passed、0 failed、0 skipped；`Executed 136 tests, with 0 failures`（5389.018s）、`** TEST SUCCEEDED **`；15 个 suite 共 136；`TuningUITests` 正式分支 `20.432s passed`（日志确认 `player.tuning` 不存在、`tuning.panel/save/export` 不存在）；无 tuning 截图。
- **新用例**：`testRecentPageRefreshesAfterTabReentry` 51.149s passed、`testDownloadPanelDragHandleDismisses` 20.376s passed；B 站 `testBilibiliPageSearchKeepsOfficialRank` 52.214s、`testBilibiliPeriodSheetSwitchesPeriod` 39.032s、`testBilibiliModuleDisplayIdentityAndQueue` 184.099s、`testNeteaseSubRowCardsAndDetailActions` 76.818s 均 passed。
- **simulator 工件**：`r50697816641-v3-simulator-evidence.zip` 15,414,651 B / sha256 `4cb7e6c26e08b3efd2a388884a0be1ecbd98727fa67626d5ae291a38efeb5fce`；74 条目 = 67 png + 7 log；`testzip` 无坏块；与 `simulator-r102/` 74/74 逐字节一致；无 tuning 条目/截图。
- **红项链**（均已核日志）：run99（`7dfb7caf`）136/2（B 站 viewAll 测试辅助）；run100（`6aeb414c`）logic 1536/1（heartbeat 恢复用例 consume 竞态；simulator/ipa skipped）；run101（`8c115cce`）136/1（netease 子行 `scrollToHomeElement` 瞬态）；run102（`881bdb21`）136/0/0。**均为测试辅助/同步，产品代码自 run99 起未变。** 注：口述「新用例在 run99/100/101/102 均 passed」不准确——**run100 的 simulator 被跳过，新用例未在 run100 跑**；实际为 run99 49.2s/21.2s、run101 62.0s/27.7s、run102 51.1s/20.4s passed；文档 S2 索引 §1.1 记得是对的。
- **测试调整核验**：`9b820ede..881bdb21` 中 `JZCoreKit/Sources`/`Adapters`/`Platform` 0 改动；`ios/` 0 改动；产品源仅 4 个 UI 文件（`DownloadPanel`/`RecentPlaysScreen`/`RootShellView`/新增 `TabReentrySignal`，+56/-4）；其余为 2 个 UITests、`HeartbeatEngineTests`（仅等待）、CI/工具/文档。B 站/滚动辅助、heartbeat 调整均只在测试文件；测试集合 134 → 136（+2、无删除）；run102 全绿。**不认为这些测试调整有问题**（没有删断言/降覆盖；滚动辅助改为小步扫描 + 0.8s 稳定；heartbeat 等首轮 lookahead 排满/补位后再恢复，断言未变）。
- **最终 IPA**：5,932,234 B / sha256 `e5c0bbff…`；22 条目；App/Widget 2.5.2(4)、bundle id、`jzmusic`、background audio、方向、无 entitlements/App Group/CarPlay；主二进制 `1a60bbb59f9bca2d` 19,413,656 B；Widget `f3ead405…` 2,689,064 B。`check_ipa_identity --against releases/*.ipa` → 与所有已发布历史包不同；与 r98/r94 不同；与 r99/r101 相同（同一产品代码 `7dfb7caf` 的中间失败包，不作为「上一版」）。`check_ipa_identity` 若指向 r99/r101 会报「相同」，属预期；文档已写明 r99/r101 相同。完整 IPA 与 r101 并非逐字节相同（`Assets.car`/`extract.actionsdata` 因构建非确定性不同；主二进制/源码不变），不影响产品代码判定。
- **IPA 字符串**：`JZ_UI_TUNING` 0、`player.tuning`/`tuning.panel`/`tuning.save`/`tuning.export` 0、`JZ_DEMO_FAVORITES`/`JZ_DEMO` 0、App Group/CarPlay/Live Activity 0；`ui-tuning.json` App 1 / Widget 1（R7 允许）；`sheet.download.handle`、`下拉关闭下载面板` 各 1；`tabReentryTick` 出现在二进制（C4 代码已进包）。
- **截图**：run102 67 png 与 run98 同名同覆盖（无新增屏）；实看 r102 的 `intent-favorites`、`netease-hot-retry`、`player-cover`、`sleep/presets`，未见新回归；覆盖缺口仍同 R10，已披露。

### 8.3 最终判据表（对照首轮）

| 判据 | 最终判定 | 说明 |
|---|---|---|
| **D1** U 表 A/C 落点；B/不纳入未动 | **PASS（附已披露未做 U42）** | 首轮未披露的 U42 0.34 缓冲段已登记为未做（不造第二源）；其余 A/C 落点或已披露；N01–N09/U31/U49-B 未动。 |
| **D2** 标识/文案/流程；新交互有用例 | **PASS** | 134 条全保留 + 2 新用例；无删除；`search.scope` 容器 id 移除仍为已披露的修复；U21/R11 新用例覆盖；真机未验如实保留。 |
| **D3** 截图对照；真机未做如实标注 | **PASS（覆盖缺口已披露）/未验（真机合理）** | 67 png 同覆盖；无新截断/重叠；R10 已登记；真机明暗/并排/录屏/AX5 未验。 |
| **D4** 共享组件回归 | **PASS（自动）/未验（真机合理）** | 136/0/0；U21/R11 修复；未发现共享组件硬回归；同型 push 页边缘见 §8.6。 |
| **F1** 正式包无调参入口/不读写盘 | **PASS** | 0 define；Tuning 正式分支；二进制/字符串；R7 口径如实。 |
| **F2** 1536 基线 + 28+28 + 旧线冻结 + 136/0/0 | **PASS** | 基线 1536；冻结/自检；UI skip 闸；136/0/0；旧线直接 diff 仅 FROZEN；本机 verify 全绿。 |
| **F3** 6 道 UI 验收门 | **PASS（自动）/未验（真机合理）** | 自动项绿；真机项（AX5/VoiceOver/触觉/录屏/并排）如实未验。 |
| **F4** 证据包 + 裁判 | **PASS（自动 + 裁判）/真机未验（合理）** | 证据/工件/索引/裁判齐；真机未做已披露；log/README 小缺口见 §8.6。 |
| **F5** 文档回填 | **PASS（指定更正闭合）；旧状态残留见 §8.6** | 6 处虚报已清、U42/R8–R10/R12/R13 已登记；S2 索引 §2/§3 与两处旧句需回填时修（非阻断）。 |
| **F6** 最终包 2.5.2(4) + 证据 | **PASS** | 包/版本/audit/身份成立；可交付/可发群；M8-S1 人工段仍真机未验。 |
| **G30** 资源门 | **PASS** | run102 gates + 本机 verify；IPA 图标/LaunchScreen/Info 齐。 |
| **G31** 调参隔离门 | **PASS** | 0 define；正式分支；无入口；R7。 |
| **G32** 主色单源门 | **PASS** | run102 gates + 本机 verify；令牌/根 tint。 |

### 8.4 越界 / 第二套真值 / 虚报复核

- **无越界**：`9b820ede..881bdb21` 产品源仅 4 个 UI 文件；`JZCoreKit/Sources`、`JZMusicAdapters`、`JZPlatform`、`App`、`Widget`、`ios/` 0 改动；C5 提交 `881bdb21..HEAD -- ios-v3` 为空；旧 `ios/` 直接 diff 仅 `FROZEN.md`。`TabReentrySignal` 是纯视图事件，不存业务数据；`DownloadPanel` 只加 UI 手势/无障碍；未造第二套真值。
- **无新虚报**：C3 六处已改事实；「已完成/已验收/裁判 PASS」仍未提前写（文档均写复审待回填）；真机未验/未做项（U42 等）保留；`ui-tuning.json` 字面量/R7 口径如实；主二进制 = r99/r101、≠r98/r94 如实写明。未发现把未验写成已验。
- **无产品回归证据**：run102 136/0/0；新用例与 B 站/netease 用例通过；产品二进制 = r99，源码 diff 仅测试；红项链全部测试辅助/同步。

### 8.5 未做/未验清单（复核）

- **仍如实登记**：U42 缓冲段（新）、U26/U28/U57/U59 余项/U68 其余/U19 其余/U23/U13 余量/U14/U15/U16/U34/U37/U33/U58/U44/U69/U70 其余、N01–N03/N08、真机 0 验（触觉/亮带/开屏录屏/AX5/VoiceOver/新旧并排/录屏/M8-S1）、调参 JSON 未到；R8/R9 测试缺口、R10 截图缺口、R12 真机风险均在指南/FR-TRACE/清单/索引登记。**没有把未做写成已完成，没有把真机未验写成已验。**
- **未新增未披露的阻断性缺项**；非阻断残留见 §8.6。

### 8.6 非阻断残留 / 建议（不影响 PASS 与发送；建议在复审回填的同一次 `[skip ci]` 提交顺手修）

1. **S2 索引旧状态（文档卫生，低）**：顶部 `:3` 仍写「文档/证据提交与裁判复审进行中」（C5 提交已完成）；`:9` 仍写远端 `853189d6`；§2 `:102-118` 仍写「e990a095 本地/待 CI/正式包·最终证据·裁判待做」；§3 `:122` 仍写「最终 CI：run #98」、`:128` 仍写「run98/run99」；`:96` 待办仍含已完成的 C3 回填/证据提交。与顶部/§1.1 的 run102 结论自相矛盾（是**滞后/自相矛盾，不是虚报**）。回填时建议：§2 加「历史快照」标题或改为 run102；§3 第 1 条改 run102；`:9` 加「2026-12-20 时点」。
2. **少量旧句（低）**：`FR-TRACE:626` 写 `SplashUITests（2）`（实际 3 条）；`v3-UI-phase2-plan.md:87` 写「真机 0 验（run #98 仍为模拟器）」（应 run102）；`:51` F6 仍写「老板验收待老板」（与「交付=判据+裁判」口径略不一致，建议标为「老板使用反馈」而非交付前置）。
3. **U21 同型边缘（低-中，非本轮 R5）**：信号只接到 `RecentPlaysScreen`。`PlaybackDiagnosticsScreen:43` `.task` 只跑一次，`syncTabOnReentry(.settings)`（`RootShellView.swift:412-414`）只刷 `settingsModel`，不刷 `diagnosticsModel`——停在播放诊断页→切 Tab 播歌→切回，条目数/列表可能旧；`SearchScreen:60-61` 只在 `.task(id:)` 读历史，设置清空搜索历史后返回保活搜索页，历史胶囊可能旧。两者均为只读/边缘页，不影响数据；建议下一包统一接 `.onChange(of: tabReentryTick)`（或重入时刷 `diagnosticsModel`/`searchModel.loadHistory`）并补用例，或在指南 R12 登记。当前文档只声称修「最近播放」，无虚报。
4. **C5 证据细节（低）**：`simulator-r102/` 磁盘 74 文件，但 `logs/` 被 `.gitignore:10` 忽略，git 仅 67 png；`v3-uitest.log` 同 `ci/run102-simulator-uitest.log` 已入库；`v3-sim-build.log`/a1 独立日志仅在 ignored 目录 + ignored artifact zip，`r50697816641-simulator` job 日志在库且含 A1/构建/测试关键输出。若要求「74/74 入库」，建议加 `!evidence/*/simulator-*/logs/` 例外或把解压目录改名；否则在索引注明「PNG 入库、log 见 ci/job 日志」。**首次要求里的 `README` 在 `evidence/v3-UI-S2/` 未找到**（`git ls-files` 无）；首轮 C5 未要求 README，若需请补，不影响 C5 实质。
5. **R14 剩余（低）**：`check_ipa_identity` 仍人工；`ipa` job 仍 `needs: logic`（不依赖 gates/simulator）；本包已人工核（对 releases/r98/r94 不同），不影响本次判定。建议后续把 identity 纳入 ipa 或最终出包脚本。
6. **`device_system_evidence.py:223` 标题**：仍是「本轮不 bump；SettingsUITests 硬编码 2.5.0 (1)」；功能钉值已改 2.5.2/4，标题按「不改写顺序/标题」保留；M8 重跑前可一并校正（已披露；低）。
7. **测试稳定性（低）**：run99/100/101 连续三次红均为测试辅助/同步；run102 首次全绿。B 站/netease 用例 52–184s；helper 已改小步扫描/0.8s 稳定；建议下一轮全量再观察，若复发再收窄（非产品缺陷）。

### 8.7 独立核验记录（第二轮实际跑/读）

- **git**：`HEAD`=`origin`=`4606434c`；`git diff 881bdb21..HEAD -- ios-v3` 空；`git diff 9b820ede..881bdb21` 共 13 文件 = `ios-v3` 7 文件（4 UI 源 + 2 UITests + Heartbeat 测试） + workflow + 2 冻结脚本 + verify/baseline/device 工具；`ios/` 0；`JZCoreKit/Sources` 0；产品 4 文件 +56/-4。
- **实跑**：`bash tools/dev/check_ios_frozen.sh`（exit 0）、`bash tools/dev/check_ios_frozen_selftest.sh`（exit 0，篡改必红）、`bash tools/dev/verify.sh --gates-only`（56 项全绿 282.1s + pbxproj 132/3 + 冻结 + 自检 + 判据全过，exit 0）；`python tools/dev/audit_ipa_v3.py`（r102，16/16，与归档一致）；`python tools/ios/check_ipa_identity.py`（对 r98/r94/releases；r99/r101 相同属预期）。
- **哈希/工件**：sim zip 15,414,651 / `4cb7e6c2…`；IPA 5,932,234 / `e5c0bbff…`；artifact zip 5,876,273 / `ff030f61…`；sim 74=67+7 与本地 74/74 一致；无 tuning 条目；Tuning 正式分支日志；136 用例/0 skip；run102 各 job 日志、artifact audit、IPA 包内字符串/Info/entitlements 均核。
- **截图**：r102 实看 4 张（收藏/网易分页/播放页/助眠）；r98 首轮实看 16 张；r102 集与 r98 同名；无新视觉回归证据；覆盖缺口同 R10。
- **未跑**：真机/模拟器/Xcode；本机 `swift test`（只读约束；logic 以 run102 日志 + 1536 个 `func test` 计数核对；`verify.sh --gates-only` 已跑）；未联网核对 GitHub API。

### 8.8 限制

1. **无真机/无 USB/无 Xcode**：触觉、亮带、开屏 0–2s 录屏、真实封面、AX5、VoiceOver、明暗/新旧并排、M8-S1 人工段仍为未验；本 PASS 不把这些写成已验，也不把它们列为交付前提。
2. **未联网**：run102 artifact 的远端同源性未通过 API 复核；但本地 JSON/jobs/日志/zip/IPA/audit 内部一致，hash/字节数与文档一致。
3. **未本机重跑 `swift test` / 136 条 UI**：以 run102 归档日志逐条核验（136 passed、无 skip、Tuning 正式分支、新用例/B 站/netease 时间）；本机只跑 gates 全套（含冻结/自检）。
4. **截图未全量**：D3 仅抽查；R10 覆盖缺口已披露。
5. **文档为审查时快照**：`4606434c` 下的 docs；本裁判更新写回后，lead 的 `[skip ci]` 回填提交会再动 docs/judge；若回填改动超出 §8.6 清理，需按本报告重新对账。`README`/解压 log 细节见 §8.6。
6. **同型边缘**：播放诊断/搜索历史重入（§8.6-3）是代码阅读推断，未真机复现；不构成当前 R5 未闭合，但下一包建议补。

### 8.9 最终放行

**PASS。** C1–C5 全部闭合；run102 四绿、136/0/0、1536/0 基线 1536、冻结+自检、audit 16/16、最终 IPA 包内核验/二进制身份成立；无越界/第二套真值/新虚报/阻断性漏项。**最终包可交付、可发 IPA 群**；发送与发送记录、复审结论回填由 lead 在本次返回后 `[skip ci]` 提交完成。建议在该回填提交中一并修 §8.6-1/2 的旧状态（S2 索引 §2/§3、FR-TRACE `SplashUITests` 计数、plan run98 旧句），无需重打 IPA 或重跑全量 CI；其余 §8.6 项可后补。真机未验项保持「未验」，不写成已验。
