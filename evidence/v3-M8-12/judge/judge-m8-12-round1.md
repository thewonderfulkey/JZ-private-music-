# v3-M8-12 独立裁判报告 · 第一轮（2026-12-26T17:58:09+08:00）

- 审查对象：`evidence/v3-M8-12/` 证据包（r15 / 82913a46；UI #35 / 47-0；T13–T24）
- 裁判：independent-subagent（未参与本轮开发）；只读、未联网、未跑 iOS/UI、未操作手机

## 结论：FAIL

12 项功能均有对应代码候选、自动测试、CI、r14/r15 真机证据和知识库记录，功能实质证据基本成立；但 `manifest.json` 对最终 `README.md` 的文件指纹已过期，证据包自身不一致，必须先修复。

## must_fix

| # | 证据位置 | 必须修理由 |
|---|---|---|
| 1 | `evidence/v3-M8-12/manifest.json` 的 README.md 项 | manifest 记 14,452 B / `cbb6bdc6…`；磁盘最终 README 15,382 B / `a00bd8a5…`。README 在 17:56 追加 #38/知识库流程段，晚于 manifest 生成。必须重生成 manifest 并复查全量指纹。 |

## 逐项核对（T13–T24 全部通过）

T13 600ms 播放页、T14 队列居中、T15 删入口+搜索筛选、T16 无加载小字、T17 转场后聚焦、T18 花海播放（搜索入口，已登记 residual）、T19 加载更多、T20 四段条、T21 r15 首次 20 首、T22 菜单收窄、T23 25 GB、T24 设置页保存位置保留。

## 独立核实要点

- KB：`kb.py check` 26 张通过；KB-0023/0024/0025/0026 + KB-0005/0007 覆盖；AGENTS §0-C / README §0b–§0e 已写入。
- criteria 14 项全 ok，evidence 路径均存在；files 230 条有哈希记录中 229 条一致，唯一不一致为 README.md。
- 本地 core 1740/0、adapter 31/0、gates 66/66；CI #38 fdddbb8f 三 job 成功、#37 成功、#35 UI 47/0、#34 UI 45/2（未被误写）；IPA r15 6,797,131 B / sha256 `02906724…` / audit 16/16。
- Git：`82913a46..HEAD` 对 App/Packages/Widget 无差异；`3840db66` 仅 UITests；`35d0eb33` 仅 KB-0026；`fdddbb8f` 不触碰 ios-v3；`git status --short -- ios-v3` 空。
- 真机：r14/r15 README 与截图均存在，两个 install.log 均含 `Installation succeed`。

## 非阻塞建议（本轮一并修）

1. README §6 与 manifest residuals 仍写“UI 结果以 #34 为准” → 改为 #35 47/0。
2. HANDOFF/plan 的 T21 行仍有 r15 未出/待验表述 → 更新终态。
3. 最终 #38 日志、manifest/README 相对 fdddbb8f 未提交 → 交付收尾提交并说明 docs_evidence_commit。
4. manifest files 第一条 requirements 路径为转义字符串（hash null）且与后条重复 → 生成器清理。
5. `local-gates-final.log` 汇总 139.5s 与文稿 355.1s 口径 → 注明（首次全量 355.1s 与 final 重跑 139.5s）。

## 限制

未联网（CI 结论基于保存的 JSON/日志）；未重跑 iOS/UI；未操作手机（真机结论基于 README/install.log/截图录屏）。
