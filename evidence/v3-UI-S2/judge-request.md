# 独立裁判请求 · v3-UI 阶段 2 收尾正式包（v2.5.2 build 4）

> 交付定位：**阶段 2 收尾的正式包**（无 UI 调参入口；v2.5.2 / build 4），给老板装/用。本轮同时收口阶段 1 遗留的 UI 全量失败与阶段 2 剩余项。
> **被验包**：最终 CI run（**全量 UI 0 failed / 0 skipped + gates/logic/ipa 绿**）的 IPA artifact；被验 commit = 最终树（`e990a095` 之后的 docs/evidence 提交不改变 `ios-v3` 产品代码）。
> 裁判产物：`evidence/v3-UI-S2/judge-stage2.md`（只写这一个文件；不改任何代码/测试/文档/证据、不 commit/push）。
> 时间：2026-12-21（Asia/Shanghai）｜证据索引：[`S2-EVIDENCE-INDEX.md`](S2-EVIDENCE-INDEX.md)。

## 你要判什么

对照老板口径（阶段 2 范围 = 本文件 §判据；**只动观感/动效/手感/纯前端交互，不改底层逻辑、不动 `ios/`**；**交付 = 判据全过 + 裁判 PASS**）回答：

1. **阶段 2 收尾正式包是否可交付？**（PASS / 有条件 PASS / FAIL）——一句话结论 + 条件（如有）。
2. **有没有虚报、漏项、越界（底层逻辑/旧 `ios/`/第二套真值）、回归风险？** 逐项给证据与判定。
3. **老板安装/使用时最可能踩到的坑？**（只列真实风险 + 建议；不要把「老板验收」列为交付前提。）
4. **已知未做/未验是否如实登记**？（U19 剩余来源、U26、U28 余项、U57、U59 部分、U68 其余弹层、真机 AX5/VoiceOver/触觉/录屏/M8-S1 等）

## 被验事实（由证据索引/CI 产物复核，不要照抄实现方口述）

- **最终全量 run**：`<FINAL_RUN>`（commit `<FINAL_SHA>`；gates / logic / ipa / simulator 四绿；simulator `Executed <N> tests, with 0 failures`，0 skipped）。日志/工件归档在 `evidence/v3-UI-S2/ci/`、`evidence/v3-UI-S2/simulator-r<FINAL_RUN>/`。
- **最终 IPA**：`evidence/v3-UI-S2/ipa/<FINAL_IPA>`（包内版本 `2.5.2 (4)`、Widget 版本一致、bundle id `com.jz.musichelper`；主二进制 sha256 与上一正式候选不同；`JZ_UI_TUNING` 0 define / 无调参入口——`TuningUITests` 正式分支通过）。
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
- 代码/差异：`git show e990a095`（52 文件）；`git diff 7f2a3e4c..<FINAL_SHA> -- ios-v3/`；重点文件 `RootShellView.swift`、`FavoritesScreen.swift`、`DiscoverPagedRows.swift`、`MoreMenu.swift`、`SourceSheet.swift`、`DownloadPanel.swift`、`DownloadFileStatusDot.swift`、`SleepTile.swift`、`SleepLevelSlider.swift`、`RecognizeScreen.swift`、`SettingsSupportViews.swift`、`FavoritesUITests.swift`、`DiscoverUITests.swift`、`SleepUITests.swift`、`SystemSurfaceUITests.swift`。
- CI：`evidence/v3-UI-S2/ci/run<FINAL_RUN>-*.json/log`、`evidence/v3-UI-S2/ipa/`、`evidence/v3-UI-S2/simulator-r<FINAL_RUN>/`。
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
