# 独立裁判请求 · v3-UI 阶段 2 收尾正式包（v2.5.2 build 4）

> 交付定位：**阶段 2 收尾的正式包**（无 UI 调参入口；v2.5.2 / build 4），给老板装/用。本轮同时收口阶段 1 遗留的 UI 全量失败与阶段 2 剩余项。
> **被验包**：最终 CI run（**全量 UI 0 failed / 0 skipped + gates/logic/ipa 绿**）的 IPA artifact；被验 commit = 最终树（`e990a095` 之后的 docs/evidence 提交不改变 `ios-v3` 产品代码）。
> 裁判产物：`evidence/v3-UI-S2/judge-stage2.md`（只写这一个文件；不改任何代码/测试/文档/证据、不 commit/push）。
> 时间：2026-12-21（Asia/Shanghai）｜证据索引：[`S2-EVIDENCE-INDEX.md`](S2-EVIDENCE-INDEX.md)。
> **第二轮（条件闭合复审，run #102）见本文末尾「第二轮：条件闭合复审」。**

## 你要判什么

对照老板口径（阶段 2 范围 = 本文件 §判据；**只动观感/动效/手感/纯前端交互，不改底层逻辑、不动 `ios/`**；**交付 = 判据全过 + 裁判 PASS**）回答：

1. **阶段 2 收尾正式包是否可交付？**（PASS / 有条件 PASS / FAIL）——一句话结论 + 条件（如有）。
2. **有没有虚报、漏项、越界（底层逻辑/旧 `ios/`/第二套真值）、回归风险？** 逐项给证据与判定。
3. **老板安装/使用时最可能踩到的坑？**（只列真实风险 + 建议；不要把「老板验收」列为交付前提。）
4. **已知未做/未验是否如实登记**？（U19 剩余来源、U26、U28 余项、U57、U59 部分、U68 其余弹层、真机 AX5/VoiceOver/触觉/录屏/M8-S1 等）

## 第一轮被验事实（run #98，历史；第二轮见文末）

- **第一轮全量 run**：`run #98（run id 50652652267）`（commit `9b820ede`；**gates ✅（28 闸+28 考）/ logic ✅（1536/0）/ ipa ✅ / simulator ✅（134 条 UI / 0 failed / 0 skipped；6469.7s）**）。日志/工件：`evidence/v3-UI-S2/ci/run50652652267.json`、`jobs50652652267.json`、`r50652652267-*.log`、`run98-simulator-uitest.log`；截图/日志 `evidence/v3-UI-S2/simulator-r98/`（67 png + 7 log，无 tuning 截图）；simulator artifact zip 15,413,238 B，sha256 `396bc91ad06d7ac0…`。
- **第一轮 IPA**：`evidence/v3-UI-S2/ipa/JZ-Music-v2.5.2-9b820ed-r98-ios-unsigned.ipa`（5,924,455 B；sha256 `259d8584cc454150f87a329f7131fd04e37f5cb4ebb9c14252cdf6f274f1ca5a`；包内版本 `2.5.2 (4)`、Widget 版本一致、bundle id `com.jz.musichelper`；主二进制与上一候选不同：`01c6e93a…` 19,372,496 B vs `e5134b02…` 19,150,976 B；`audit_ipa_v3.py` 全 ✅ 见 `evidence/v3-UI-S2/ipa-audit-r98.json`；`JZ_UI_TUNING` 0 define / 无调参入口——`TuningUITests` 正式分支通过；`ui-tuning.json` 字面量仍在二进制，正式态 load/save 编译排除、无 I/O，R7 允许）。
- **本机闸**：`python tools/gates/run_all.py` → 28 闸 + 28 考全绿（最终树复跑，耗时见索引）；`check_pbxproj_v3.py` 通过；`ios/` 冻结未动。
- **阶段 2 收尾批**（本地提交 `e990a095`，52 文件；详见 S2 索引 §1/§2）：
  - U21 Tab 保活（ZStack 保活 + 0.26 交叉淡变 + 首访 0.22 淡入 + Reduce Motion 直切 + 重入补位 + AX 折叠；`SystemSurfaceUITests` 1 条断言按 XCUITest 隐藏树限制改验不可点）
  - U25 首页三榜单 3 行/页 + 圆点（`DiscoverPagedRows`；点行仍完整 21/20 队列；`DiscoverUITests` 分页改写）
  - U52 收藏滚动记忆（`SceneStorage favorites.scroll.anchor` + `ScrollView`/`LazyVStack` + `scrollPosition(id:)`；`FavoritesScrollMemoryUITests` + DEBUG 测试钩子 `JZ_DEMO_FAVORITES_RESET/SEED`）
  - U47/U68：队列/更多/音源 `medium/large` + 拖动条 + 纸底（更多保留自绘 sheet）；下载面板过渡/圆角/纸底 + Reduce Motion；1.8s 自动收起不变
  - U56：6pt 文件状态点（只读现有 `item.status/fileMissing/fileFacts/container`）；U59：编辑封面 72 预览、对齐图例、记录/文件两行对照、批量写回卡片、存储自检危险色；U60：下载面板过渡
  - U61：识曲历史用 `SongRow`、空态「第一次用？」提示、其他版本行 44 封面/行高 72、状态文字按钮 44pt、倒计时环/replace Reduce Motion
  - U63：助眠视觉（预设 148×78 / 瓦片 74 / 满高 52 色块 / 自绘 11pt 迷你滑杆 / 混音条 46 / 音量 sheet 220 / 顶部错误胶囊 / 分类切换 0.26，Reduce Motion 直切）
  - U65–U67：设置说明入卡片、关于卡片化、诊断页内 34 标题 + 等宽数字；U12/U18：范围内 44pt 命中/标签/hint/value、Tab 选中 trait/封面 action 原有保留
  - **正式包配置**：`JZ_UI_TUNING` 从 `Package.swift` 移除（G31 正式态 0 define）；`Version.xcconfig` → 2.5.2(4)；`M5_SET_A.json` / `M8_SYS_ABOUT.json` 版本钉值同步
- **调参定稿**：老板 `ui-tuning.json` 未到 → 以现存默认值（=旧版实测参数）定稿；正式包不带调参入口（`TuningUITests` 正式分支守「无入口/面板/保存/导出」）。

## 判据清单

**逐屏门（D1–D4）**
- D1：U 表本屏 A/已接受 C 项逐条有落点；B/不纳入项未动。
- D2：既有测试标识/文案/流程不变（diff + 相关 UI 用例绿）；新增/变更的纯前端交互都有用例（P6 自动开页、定位、Toast、滚动记忆、分页、Tab 保活等）。
- D3：截图对照（模拟器最终 run 的截图；明/暗与旧版并排的真机走查**未做**，按未验如实标注）；无截断/重叠/白闪。
- D4：共享组件（Tab/Mini/行/心/按钮/弹层）回归不破。

**片级门（F1–F6）**
- F1：`JZ_UI_TUNING` 移除（正式包实际构建：无调参入口/面板/保存/导出；`TuningStore` 不读写盘；`TuningUITests` 正式分支过）。
- F2：逻辑测试 ≥1536 基线；28 闸 + 28 考 + 考试；旧线冻结；全量 UI 0 failed / 0 skipped。
- F3：6 道 UI 验收门（令牌、图标/开屏、动效/反馈、无障碍、视觉走查、出包资源）：能自动化的 PASS；真机项（AX5/VoiceOver/触觉/录屏/新旧并排）如实未验。
- F4：证据包 `evidence/v3-UI-S2/`（CI 四绿日志/工件/IPA/截图/索引/本文件 + 独立裁判）。
- F5：文档回填（要求见 `docs/dev/v3-UI-phase2-plan.md` §2 F5：FR-TRACE、需求文档、测试指南、计划状态、M8-S1 人工段合并/旧证据标注）。
- F6：最终包（正式版：无调参开关；版本 2.5.2(4)）+ 证据；之后 iPad M8-S2 → M9。

**G30–G32**：资源门、调参隔离门（正式态 0 define）、主色单源门均绿（含考试）。

## 必读证据

- 范围/拍板：`docs/dev/v3-UI-ALIGN-INVENTORY.md`；计划/判据：`docs/dev/v3-UI-phase2-plan.md`（含 §5 状态行与 §6 交接点的历史）；阶段 2 证据索引：`evidence/v3-UI-S2/S2-EVIDENCE-INDEX.md`。
- 阶段 1 证据：`evidence/v3-UI-S1/S1-EVIDENCE-INDEX.md`、`evidence/v3-UI-S1/judge-stage1.md`（旧条件与 R2–R12，核对本轮处置）。
- 指南：`docs/dev/v3-UI-test-guide.md`（正式包版）。
- 代码/差异：`git show e990a095`（52 文件）；`git diff 7f2a3e4c..9b820ede -- ios-v3/`；重点文件 `RootShellView.swift`、`FavoritesScreen.swift`、`DiscoverPagedRows.swift`、`MoreMenu.swift`、`SourceSheet.swift`、`DownloadPanel.swift`、`DownloadFileStatusDot.swift`、`SleepTile.swift`、`SleepLevelSlider.swift`、`RecognizeScreen.swift`、`SettingsSupportViews.swift`、`FavoritesUITests.swift`、`DiscoverUITests.swift`、`SleepUITests.swift`、`SystemSurfaceUITests.swift`。
- CI：`evidence/v3-UI-S2/ci/run50652652267.json`、`jobs50652652267.json`、`r50652652267-*.log`、`evidence/v3-UI-S2/ipa/`、`evidence/v3-UI-S2/simulator-r98/`。
- 旧版参考：`ios/`（只读；冻结）、`docs/dev/ui-align-research/`、`evidence/v3-UI-S1/old/`。

## 输出要求（写进 `judge-stage2.md`）

1. 结论（PASS / 有条件 PASS / FAIL）+ 一句话理由 + 条件（如有）。
2. D1–D4 / F1–F6 / G30–G32 表：`判据 | 证据 | PASS/FAIL/未验（合理/不该）| 说明`。
3. 越界/虚报/回归风险清单（file:line + 依据 + 严重度 + 建议）。
4. 已知未做/未验清单核对（是否如实登记；有无漏报）。
5. 阻断交付项（如有）/ 可后补项。
6. 你的独立证据（跑过的检查/读过的关键文件/IPA 包内与截图核验结果）。
7. 限制：真机未验（无 USB/无 Xcode 本机），UI 全量以最终 CI 与归档工件为准；不要替实现方补理由，不要把未验写成已验。

> 注意：真机 AX5/VoiceOver/触觉/亮带/手势/录屏/新旧并排与 M8-S1 人工段若未做，**允许**作为已披露未验项；但必须如实出现在结论/表里。若发现未披露的缺项、把未验写成已验、或越界改底层逻辑，按 FAIL 处理。

---

## 第二轮：条件闭合复审（run #102；2026-12-21）

> 首轮（run #98，`9b820ede`）结论为「有条件 PASS」，条件 C1–C5 见 `judge-stage2.md` §4.1。实现方随后完成 C1–C5 收口并推出 run #99 → #100 → #101 → **#102**（最终）；请按首轮口径**独立核验**条件是否闭合，并在 `judge-stage2.md` 追加/修订复审结论（仍只写该文件）。**最终被验 commit = `881bdb21`；最终包 = run #102 的 IPA。**

### 条件闭合事实（请从文件/日志复核，不要照抄）

- **最终 CI：run #102**（run id 50697816641；commit `881bdb21`；branch `v3/m5-library`；2026-12-21）**四 job 全绿**：
  - gates ✅：28 闸+28 考 + pbxproj + **旧线冻结** + **篡改自检**（`ci/r50697816641-gates*.log`：`✔ ios/ 自冻结基线 ffb6ffb3…`、`✔ 旧线冻结自检：篡改 ios/ 后判定报红（抓得住）`，无 `bad revision`；`verify.sh --gates-only` 内再跑一遍）。
  - logic ✅：`Executed 1536 tests, with 0 failures`，`执行 1536 条测试（基线 1536）`（`ci/r50697816641-logic*.log`）。
  - ipa ✅：`audit_ipa_v3.py` 在 CI 内通过（16/16；`build/ipa-audit.json` 入 artifact）。
  - simulator ✅：**136 条 UI / 0 failed / 0 skipped**（`ci/run102-simulator-uitest.log`；`simulator-r102/` = 67 png + 7 log；artifact 15,414,651 B（sha256 `4cb7e6c2…`）；无 tuning 截图；TuningUITests 正式分支 passed）。
  - 新用例：`DiscoverUITests.testRecentPageRefreshesAfterTabReentry`、`DownloadsUITests.testDownloadPanelDragHandleDismisses` 均 passed；B 站 6 条相关用例（含 `openBilibiliPage`）passed。
- **最终 IPA**：`evidence/v3-UI-S2/ipa/JZ-Music-v2.5.2-881bdb2-r102-ios-unsigned.ipa`（5,932,234 B；sha256 `e5c0bbff79d509af1dcf6f299b4b13272cac80ce61328957cfa8e576f7dd11f2`；artifact 5,876,273 B；`ipa-audit-r102.json` 16/16；App/Widget 2.5.2(4)；bundle id / scheme / 无 App Group / 无 entitlements / Widget 可执行；`JZ_UI_TUNING` 0 define、无调参入口；`ui-tuning.json` 字面量仍在（正式态无 I/O，R7 允许））。**主二进制 `1a60bbb59f9bca2d` 19,413,656 B = 与 r99/r101 相同**（r100–r102 只改测试/滚动辅助与 heartbeat 用例），**与 r98 `01c6e93a…` / r94 `e5134b02…` 不同**。
- **C1（旧线冻结假绿 + 自检 + UI 0 skip 闸 + audit 入 CI）**：`tools/dev/check_ios_frozen.sh`（首行非注释取 BASE、`git rev-parse` 校验、`git diff` 不再 `|| true`）与 `tools/dev/check_ios_frozen_selftest.sh`（对象级临时提交篡改 `ios/` 必红；干净树必绿；输出须列被篡改文件；不 checkout）已接入 `verify.sh` 与 workflow gates；`ios-v3.yml` UI 步骤加 `Test Case '.*' skipped` 红闸 + 通用 `Executed [0-9]+ tests?, with 0 failures`；ipa job 加 `audit_ipa_v3.py`（`build/ipa-audit.json` 入 artifact）；simulator timeout 140→160。
- **C2**：`tools/dev/test_baseline.txt` `min_tests=1536`；run102 logic 1536/0。
- **C3（文档更正与漏项补登）**：6 处「搜索范围条横向可滚」已全部改为事实（`横向可滚` grep = 0：固定 HStack、默认字号可放下、AX5 横向溢出未验）；U42 0.34 缓冲段已登记为未做；R8/R9 测试覆盖缺口、R10 截图覆盖缺口、R12 真机风险已登记；`requirements:711` 旧证据路径改 `work/superseded-ab0d0f40/`；guide 版本 pin 措辞修正；`device_system_evidence.py` 功能钉值 2.5.2/4（L223 为清单标题保留）。**请核 6 份 docs 是否仍有虚报/漏项。**
- **C4（U21 重入）**：已修——`Shell/TabReentrySignal.swift`（`\.tabReentryTick` 环境信号）+ `RootShellView` 重入自增/下发 + `RecentPlaysScreen.onChange(of: tabReentryTick)` 重读；新用例 `DiscoverUITests.testRecentPageRefreshesAfterTabReentry` 在 run99/100/101/102 的 UI 中均 passed。**不再登记为已知限制。**
- **R11（下载面板把手）**：已修——`DownloadPanel` 把手真可下拉关闭（视觉 36×4、热区 20pt、阈值 32 收 `DownloadPanelMetrics`；`sheet.download.handle`、label/hint、VoiceOver `accessibilityAction` 关闭）；新用例 `DownloadsUITests.testDownloadPanelDragHandleDismisses` 在 run99/100/101/102 均 passed。
- **C5（提交）**：docs（6 份）+ 证据 + 本裁判文件已提交并推送（`[skip ci]`；`HEAD == origin/v3/m5-library`；`git diff 881bdb21..HEAD -- ios-v3` 为空；`ipa/` 与 `ci/*.zip` 按 `.gitignore` 不入库，仅记 sha256；`simulator-r98/`、`simulator-r102/` 已入库）。
- **红项收口链（证据在 S2 索引 §1.1 / `ci/`）**：run98 134/0/0（首轮）→ run99（7dfb7caf）136/2 B 站 viewAll 测试辅助竞态 → `6aeb414c` 修（`scrollFromTopToHittable`）→ run100（6aeb414c）logic 1536/1 heartbeat 恢复用例 consume 竞态 → `8c115cce` 修（等首轮 lookahead 排满 + 补位排好再恢复；WSL 20/20 + 1536/0）→ run101（8c115cce）136/1 `scrollToHomeElement` 整屏甩动瞬态（netease 子行）→ `881bdb21` 修（`scrollToHomeElement` 全部小步扫描 + 回顶兜底）→ run102 136/0/0。**以上各次失败均为测试辅助/同步问题，产品代码自 run99 起未变（`1a60bbb5…` 二进制）。**

### 复审要点

1. 逐条核 C1–C5 是否闭合（以文件/日志为准）；R11、R12、R13、R14 处置是否到位。
2. 核 run102 证据：`run50697816641.json`、`jobs50697816641.json`、`ci/r50697816641-*.log`、`ci/run102-simulator-uitest.log`、`simulator-r102/`；136 条 0 failed / 0 skipped；无 tuning 截图；`TuningUITests` 正式分支 passed。
3. 核最终 IPA：包内 2.5.2(4)、audit 16/16、与 r98/r94 二进制不同；`r101/r102` 与 r99 二进制相同是「只改测试」的预期（最终产品代码 = 7dfb7caf 起未变）。
4. 核文档：不再有虚报/漏项；「首轮有条件 PASS / 复审」状态是否如实；「已落码≠已验收」、真机未验、未做项（U42 等）是否保留。
5. 核 C5：提交树/HEAD/`git diff 881bdb21..HEAD -- ios-v3` 为空；`judge-stage2.md` 是否已随证据提交（复审后我会再补一次 `[skip ci]` 提交回填复审结论与发送记录）。
6. **判定**：C1–C5 全部闭合、无新虚报/漏项/越界 → **PASS**（保留首轮记录）；仍有阻断 → 写清剩余条件/FAIL。若认为 U21 重入修复方式或新测试仍不足，请直接指出（不要因实现方已完成就放水）。

> 文档/证据已回填至 `881bdb21` 的 run102；`judge-stage2.md` 复审结论以裁判本次写入为准。
