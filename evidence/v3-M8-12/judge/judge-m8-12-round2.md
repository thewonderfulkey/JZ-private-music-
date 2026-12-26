# v3-M8-12 独立裁判报告 · 第二轮（2026-12-26T18:03:04+08:00）

- 审查对象：`evidence/v3-M8-12/`（README/manifest/CI/真机/KB）；第一轮判决见 `verdict-round1.json`、`judge-m8-12-round1.md`
- 裁判：independent-subagent（未参与开发）；只读、未联网、未跑 iOS/UI、未操作手机

## 结论：FAIL

第一轮唯一 MUST_FIX（manifest 的 README 指纹过期）已闭合；产品/CI/真机证据链未发现新的阻断项。仍 FAIL 是因为 HANDOFF 终态未同步，以及 manifest files 仍重复且 judge_history 的“去重”自述不实。

## must_fix

| # | 位置 | 必须修理由 |
|---|---|---|
| 1 | `docs/dev/HANDOFF.md`（L1/L21/§3/§4/§5/§7） | 标题仍“v2 修复待 r15”；T21 仍写“修复（未提交）”且只到 r14 10/20→刷新 20/20；§3 仍列已完成事项为“未完成”；§4 仍写 HEAD `3d5cdc0d`、“r15 待出”；§5 仍写“r15 的 CI 待跑”“独立裁判：未做”。与 README、plan、manifest 的 r15 首次 20/20 终态矛盾。需同步终态并重生成 manifest。 |
| 2 | `evidence/v3-M8-12/manifest.json` → `files` | 233 条只有 213 个唯一路径，20 个路径重复 2 次（requirements、AGENTS、CHANGELOG、HANDOFF、plan、KB 卡片、tools/gates 等）；`judge_history.fixed` 却说已“files 去重/路径转义修复”。转义/空 hash 已清，但去重未做。需去重重生成或改正陈述。 |

## 第一轮 MUST_FIX 与建议闭合

- README 指纹：manifest 全量 233 条 bytes/sha256 与磁盘一致（0 缺失/0 不一致/0 转义路径）；README 现 15,562 B / `992304f0…`。
- criteria 14/14 `ok=true` 且 evidence 路径都存在；`judge_history` 记录第一轮 FAIL，`judge` 仍为 pending。
- README §6 与 manifest residuals 已移除“UI 结果以 #34 为准”；#34 45/2 为历史，#35 47/0 为最终 UI 证据。
- plan 的 T21 已改为 r15 首次 20/20；HANDOFF 未同步（must_fix 1）。
- 已注明 local-gates-final 139.5s 与首次全量 355.1s 的区别（README §2 / residuals）；criteria detail 建议同步。
- requirements 转义/空 hash 记录已清、路径正常；manifest 全局重复项仍在（must_fix 2）。

## 关键事实核对

- KB：`kb.py check` → 26 张路径卡通过；KB-0023/0024/0025/0026 + KB-0005/0007；AGENTS §0-C、docs/knowledge/README §0b–§0e 已写入。
- CI：verify-fast #38（head `fdddbb8f`）success 3/3 jobs；#37（head `35d0eb33`）success；UI #35（head `3840db66`）47/0 TEST SUCCEEDED；UI #34（head `82913a46`）47 条 2 失败（历史）；IPA #15（head `82913a46`）success。
- 本地：core 1740/0（含 after-cache-v2）、adapters 31/0、gates 66/66（final 139.5s）。
- IPA：r15 6,797,131 B / sha256 `02906724…` / audit 16/16；r14 6,796,879 B / `19238faa…` / audit 16/16，仅中间候选。
- Git：`82913a46..HEAD` 对 App/Packages/Widget 无差异，`git status --short -- ios-v3` 为空；`3840db66` 仅改两个 UITests；`fdddbb8f..HEAD -- ios-v3` 为空。
- 真机：r14/r15 README 与截图存在；两个 install.log 均含 `Installation succeed`；r14 `08-t21` 显示 10/20；r15 `r15-01` 显示 20 首、`r15-02` 底部第 20 首存在。
- 未把 #34 写成 47/0，未把 r14 当最终包；未验/风险项已如实登记。

## 限制

未联网（CI 结论基于保存的 JSON/日志）；未重跑 iOS/UI；未操作手机（真机结论基于 README/install.log/截图）；未以产品源码实现细节作为通过依据。
