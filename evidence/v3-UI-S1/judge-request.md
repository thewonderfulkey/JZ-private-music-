# 独立裁判请求 · v3-UI 阶段 1 测试包（v2.5.1 build 3）

> 交付定位：**给老板真机测试 + UI 调参的测试包**（不是最终验收；老板调参定稿后还有正式包 + 阶段 2 + 最终裁判）。
> **被验包**：v2.5.1 **build 3**（run #86；修正 build 2 / run #85 的 8 条 UI 失败 + 审查收口；119 条 UI、28 闸+28 考、1530 逻辑）。build 2（run #85，0fb8ecfe）的完整失败/归因/修复见 `S1-EVIDENCE-INDEX.md` §1.1–§1.3；`review-stage1.md` 是对 build 2 的独立代码审查，其 Top 风险已按 FR-TRACE 收口或如实降级（逐条见 S1 证据索引 / FR-TRACE「阶段 1 期间额外收口」）。
> 裁判产物：`evidence/v3-UI-S1/judge-stage1.md`（只写这一个文件；不改任何代码/测试/文档/证据）。

## 你要判什么

对照老板 2026-12-20 拍板（**P1–P14 全按推荐**、接受 U 表 16 条非 A 默认、目标=保留 v3 功能与 5 Tab，只对齐观感/动效/手感/交互；**不改底层逻辑、不动 `ios/`**）与阶段 1 承诺，回答：

1. **阶段 1 测试包是否可交给老板真机测试/调参？**（可交付 / 有条件可交付 / 不可交付）
2. **有没有虚报/漏项/越界/回归风险？** 逐项给 `PASS / FAIL / 未验（合理）/ 未验（不该）`。
3. **老板按测试指南测试/调参时，最可能踩到什么坑？**（列出 + 建议）

## 必读证据

- 拍板与范围：[`docs/dev/v3-UI-ALIGN-INVENTORY.md`](../../docs/dev/v3-UI-ALIGN-INVENTORY.md)（P1–P14、U01–U71、K/N、P14 六门）
- 计划/判据/边界/实现落点与偏差：[`docs/dev/v3-UI-plan.md`](../../docs/dev/v3-UI-plan.md)
- 老板测试/调参说明：[`docs/dev/v3-UI-test-guide.md`](../../docs/dev/v3-UI-test-guide.md)
- 证据索引：[`S1-EVIDENCE-INDEX.md`](S1-EVIDENCE-INDEX.md)
- 代码审查（实现方之外的独立审查）：[`review-stage1.md`](review-stage1.md)（若尚未生成，可基于代码自查）
- CI run #85：`ci/run.json`、`ci/jobs.json`（gates/logic/ipa 绿；simulator 全量 UI 结果以实际抓取为准）、`simulator/` 截图（若已抓取）、`ipa/*.ipa`
- 旧版参考：`old/`（旧版真机截图）、`docs/dev/ui-align-research/shots/`
- 代码：`git log`（`d54c808a`、`0fb8ecfe` = IPA 提交；本地 `8ef4af87`/`4e3b93cf` 为未推加固/文档）；`git diff 09ae8149..0fb8ecfe`；`ios-v3/UITests/*`；`ios-v3/Packages/JZMusicUI/Sources/{JZUI,JZFeatures}`；`JZCoreKit` 仅 `AppearancePolicies`/`VisualPolicies`/`SplashTimeline`/`FailureCopy` 常量。

## 判据清单（阶段 1）

- **C1** 浅色纸墨朱砂 + 暗色不变 + 对比度 + AccentColor 明暗 + 根 tint
- **C2** 旧耳机图标 + LaunchScreen 纸底 + Info/pbxproj（IPA 包内核验）
- **C3** 三拍开屏 1.50s（+0.08 空拍）、跳过、冷启动一次、Reduce Motion 0.65s、固定浅色、开屏期间首页不可点（模拟器验 `isHittable==false`）/不可读（`accessibilityHidden`+AX 折叠；XCUITest 树不敏感 → 真机 VoiceOver 待验）
- **C4** TabBar：58 纸底/顶线/安全区、胶囊、仅选中出字、实心+弹、角标、触觉、标识/trait
- **C5** 按压 0.95/0.78/0.16s、行亮带 18%/0.16/0.17/0.30、触觉、Reduce Motion
- **C6** MiniPlayer：浮卡/4 键含上一首/底部进度/解析中/spinner/标识
- **C7** 播放页封面：深色/封面/双击+提示/4 快捷/事实胶囊/自绘进度/白 64/下滑/失败+解析中/保留标识
- **C8** 歌词：居中/当前三档/其他 17+55%/逐字 30fps/140ms/偏移 ±200 夹 ±2000/点行/4s 回位/字号同步/偏移文本/保留标识
- **C9** 收藏/最近/搜索行封面 52+平台胶囊；下载行封面 48；行高 72；亮带；大标题 34
- **C10** UI 调参：入口、封面/歌词/全局三模式、实时真页 + 预览、保存（0.35s 自动 + 立即）、导出 JSON、恢复默认、重开保留、正式包不编译；单测/UI 用例
- **C11** 回归：1530 逻辑、28 闸+28 考、旧线未动、UI **119 条**（run86 结果；build2/run85 的 8 败见 S1 索引 §1.3）
- **C12** 交付：测试包 + 指南 + 证据 + 旧/新对照；真机未验如实

## 输出要求（写进 `judge-stage1.md`）

1. 结论（可交付测试 / 有条件 / 不可）+ 一句话理由。
2. C1–C12 表：`判据 | 证据 | PASS/FAIL/未验（合理/不该）| 说明`。
3. 越界/虚报/回归风险清单（file:line + 依据 + 严重度 + 建议）。
4. 老板测试/调参最可能踩的坑（Top 5，含建议）。
5. 必改项（阻断测试包）/ 可后补项（正式包/阶段 2）。
6. 你的独立证据（跑过的检查/读过的关键文件/IPA 包内核验结果）。
7. 限制：真机未验、UI 全量结果以当前证据为准；不要替实现方补理由。

> 注意：本测试包**允许**“真机未验（无 USB/无 Xcode/全能签不可达）”作为已披露未验项；但不得把未验写成已验，不得把阶段 2 项写成阶段 1 已完成。
