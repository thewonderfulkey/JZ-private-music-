# v3-M8-12 独立裁判报告 · 第四轮（2026-12-26T18:11:23+08:00）

- 审查对象：`evidence/v3-M8-12/`（manifest/README/CI/真机/KB）；前几轮判决见 `judge/verdict-round1..3.json`
- 裁判：independent-subagent（未参与开发）；只读、未联网、未跑 iOS/UI、未操作手机

## 结论：FAIL

第三轮唯一 MUST_FIX（HANDOFF §4/§5 旧 HEAD /「工作区未提交」/「修复中」）已闭合；但本轮清单仍未过：manifest `judge_history` 只有 2 条（缺第三轮）、HANDOFF §7 仍指旧轮次、manifest residuals 的 gates 耗时口径与文件时间不符。均为 docs/evidence 自洽问题，无需重跑产品/测试/真机。

## must_fix

| # | 位置 | 必须修理由 |
|---|---|---|
| 1 | `manifest.json` → `judge_history`；`scripts/build_manifest.py` | 只有 round 1、2 两条 FAIL；第三轮 FAIL 已入库且列入 files，却没有历史记录。改为从 `judge/verdict-round*.json` 动态生成历史，补入第三轮与本轮。 |
| 2 | `docs/dev/HANDOFF.md` §7 | 仍要求读 `judge/verdict-round2.json`、跑「第三轮独立裁判」；§7.1 的 git status 说法与实际不符。改为终态口径。 |
| 3 | `manifest.json` → `residuals` 末条；`scripts/build_manifest.py` | 仍称 `local-gates-final.log` 的 139.5s 是「文档/KB 更新后的重跑」；与文件时间线矛盾。改为准确口径并重生成。 |

## 四轮闭合

- 第一轮（README 指纹过期）：已闭合（evidence README 15,612 B / `dc7bff9f…` 与 manifest 一致）。
- 第二轮（manifest files 20 重复/自述不实）：已闭合；files 217/217 唯一、0 空 hash、全量 bytes+sha256 一致。
- 第二轮①/第三轮（HANDOFF §4/§5）：§4/§5 已闭合；但 §7 仍有旧轮次残留，见 must_fix #2。
- 第四轮：FAIL（must_fix 三项）。

## 逐项核对

- manifest：217 条全唯一、0 空 hash；217/217 bytes+sha256 与磁盘一致；criteria 14/14 ok、evidence 缺失 0；`judge.verdict=null`（pending）；`deleted_product_files` 1 个正确。
- KB：`kb.py check` → 26 张通过；KB-0023/0024/0025/0026、KB-0005/0007 存在；AGENTS §0-C、知识库 README §0b–§0e 存在。
- CI：verify-fast #38（fdddbb8f）/#37（35d0eb33）/ IPA #15（82913a46）success；UI #35 日志 47/0 `TEST SUCCEEDED`；UI #34 日志 47 条 2 失败（45/2）。未把 #34 写成 47/0。
- 本地：core 1740/0（原始与 after-cache-v2 两份）、adapters 31/0、gates 66/66（final 139.5s；首次全量 355.1s；最终以 CI #38 为准）。
- Git：`git diff --stat 82913a46..HEAD -- ios-v3/App ios-v3/Packages ios-v3/Widget` 空；`git status --short -- ios-v3` 空；HEAD=5275161f；3840db66 仅 UITests、35d0eb33 仅 KB-0026、82913a46 含缓存键 v2。
- 真机：r14/r15 README、两个 install.log 均含 `Installation succeed.`、关键 PNG 存在；r15 为最终包（6,797,131 B / `02906724…`，audit 16/16），r14 仅中间候选；#34 45/2 登记正确。
- 未验/风险：T18 仅走搜索入口、大歌单 deadline/缓存上限、旧 v1 缓存残留、录屏不可计秒等已登记。

## 限制

未联网（CI 结论来自保存的 JSON/日志）；未跑 iOS/UI 构建与测试；未操作手机（真机结论来自 README/install.log/截图）；未审计源码实现细节。

## 非阻塞建议

- 5275161f 提交说明里的「files 唯一 215」已过时（当前 217）；历史提交说明无需改写，后续提交说明按实际数量即可。
