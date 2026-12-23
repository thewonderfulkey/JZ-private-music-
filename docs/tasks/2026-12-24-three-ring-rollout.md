# 任务卡：2026-12-24-three-ring-rollout · 三环流程落地（拆 workflow + metrics + WORKFLOW.md + 测试分层）

- 状态：完成（workflow 拆分/metrics/WORKFLOW.md/测试分层第一批已落并实测；测试分层第二批与默认分支决策待拍板）
- owner：lead（老板 2026-12-23 放权给管家，细则经管家转发）
- 分支：`v3/m5-library`
- 创建 / 更新：2026-12-24 00:30

## 现象 / 需求

- 现状：每次 push 跑全量 CI（gates/logic/ipa/150 条 UI ≈2h），14 天 243 runs（成功率 35%）、IPA 98 次、
  `iOS v3` 中位 21.2min；UI 测试与布局强耦合、2 条失败只是布局变了。
- 目标（三环）：环一 改（分钟级、不打包）→ 环二 验（每天一次、机器判）→ 环三 交（每天一个包）。

## 验收（可机器判）

- [ ] 拆 workflow：`verify-fast`（gates+logic，≤8min）/ `ui-targeted`（改动映射 + `--only-testing`）/
      `ui-full`（夜间/发版，分片并行）/ `ipa`（合并/tag/dispatch 才跑）；全部 job 设超时；DerivedData/SPM 缓存；
      区分 runner 挂了 vs 测试失败（环境失败自动重试一次）。
- [ ] `tools/dev/workflow_metrics.py`：CI 成功率/失败/取消、各 workflow 中位时长、commit→IPA、每天 IPA 数、回归率；
      输出一页周报（+ selftest）。
- [ ] `docs/dev/WORKFLOW.md`（精简）+ 任务卡模板 + 每轮汇报附流程数据。
- [ ] 测试分层：150 条 UI 分类清单；第一批（删 108 条）落地 → 42 条；第二批（19 条下沉 + 8 条改薄 + 主路径 23 条）计划与阻塞。

## 文件范围

- 允许改：`.github/workflows/**`、`tools/dev/**`（新增脚本）、`docs/dev/**`、`docs/tasks/**`、`ios-v3/UITests/**`（第一批删除 + pbxproj 登记）。
- 不许动：产品功能代码（`ios-v3/Packages/**` 产品层、`ios-v3/App/**`、`ios/` 冻结线）、搜索/取流/身份/封面/队列口径。
- 影响面：CI 触发与耗时；UITests 套件条数（150→42）；无产品行为变化。

## 证据（本轮）

- 基线（2026-12-23，近 14 天）：242 runs，成功率 34.3%；`iOS v3` 中位 18.8min；成功 IPA 任务 134 次；
  commit→IPA 中位 9.4min；回归率代理 50.3%。
- 落地后：新 workflow 首次 push 的 duration/结果、`ui-plan` 42 条分片、metrics 复跑数字（见汇报）。

## 状态日志

- 2026-12-24 00:20：workflow/工具/文档落盘；本地 selftest 全过（ui_impact 14 例、ui_plan、metrics、run_ui_tests 7 例）。
- 2026-12-24 00:18：push `3216179b` 触发 `verify-fast #1`（成功；gates 3m29s + logic 11m53s；logic 排队 10m）与 `ui-targeted #1`（plan 成功、ui skipped，符合预期）。
- 2026-12-24 00:30：测试分层第一批落地（删 108 条 UI 测试 + `ImportMetadataUITests.swift` 文件/pbxproj 登记；剩余 42 条）；本地 `ui_plan` 42/13 类/3 分片、gates 29+29、`swiftc -parse` 全过。
- 2026-12-24 00:43：`verify-fast` logic/adapters 拆两个并行 job（`83235246`）→ #2 成功（10m33s；logic 3m38 缓存命中，adapters 排队 5m 后 5m26）。
- 2026-12-24 01:10：macOS runner 容量紧张，`de6b0398` 触发的 verify-fast #3 与 ui-targeted #2 的 macOS job 排队 15m 被 GitHub **取消**（非测试失败）→ 重跑。
- 2026-12-24 01:31：`230138fb` logic/adapters 改 `ubuntu-latest`（Swift 6.4 自带）→ logic 红：测试全 1688 passed，但 Swift 6.4 汇总行只写 715（误判低于基线）→ `c7fbd6e7` 改 verify.sh 执行数取 summary/per-case 较大者。
- 2026-12-24 01:36：`verify-fast #5` **3m13s 全绿**（logic 2m03 / gates 3m06 / adapters 1m18；ubuntu 无排队）。
- 2026-12-24 01:47：`48ff638f`（仅文档/注释）触发的 verify-fast #6 logic 在 ubuntu 红：
  `PlaybackEngineTests.testSeekArrivingRightAsSlowSeekSettlesAppliesAndTicksResume`（时序用例，Linux 上 flaky；#5 全过）→
  实测结论：adapters 留 ubuntu（稳定 1m18-1m40），**logic 回 macos-15-intel**（1688/0 稳定；适配器拆出后冷构建+测试 ≈6.4min）。
- 2026-12-24 02:31：`ui-targeted #2` **attempt 4 成功**（build+42 条 UI 37m24s；`Executed 42 tests, with 0 failures`；UI 耗时 28.3min，原 150 条 110min）；前 3 次均为 macOS runner 排队 15min 被取消（非测试失败）。
- 2026-12-24 02:35：发现 **schedule / workflow_dispatch 只在默认分支 `main` 的 workflow 文件生效**（本仓默认分支是旧线 main）→ v3 的夜间/手动 dispatch 暂不可用；改为 **tag `v*` 触发**发版（ipa + ui-full 同跑）。是否把 v3 workflow 放到 main 或切默认分支，待拍板。
- 2026-12-24 04:07：验收全部通过——
  - `verify-fast #7`（370829c）**3m35s 全绿**（最终设计：gates ubuntu / logic macos-15-intel / adapters ubuntu）；
  - `ui-targeted #2` 42 条 UI **0 失败 0 跳过**（attempt 4；前 2 次被 macOS 容量取消）；
  - `ios-v3-ui-full #1`（tag 触发）**attempt 4 全绿**：discover 9 / library 15 / audio 18，全 0 失败；
  - `ios-v3-ipa #1`（tag 触发）**attempt 3 success**（job 8m06s）；
  - API `workflow_dispatch` 在 workflow 跑过一次后可用（实测 204；从未跑过时 404）；schedule 仍需默认分支。
  - 验证 tag `v-ci-validate-2026-12-24` 已删除；`tag-probe` 探针文件与 tag 已删除。
- 待拍板：① 测试分层第二批（19 条先补逻辑再删 + 8 条改薄；13 条源头在 JZMusicUI 无测试 target）；
  ② 夜间 `schedule` 是否需要把 v3 workflow 放到 `main` 或把默认分支切到 `v3/m5-library`。
