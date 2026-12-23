# 工作流程（三环）· 2026-12-23

> 老板 2026-12-23 拍板，管家设计。替代旧流程（每次 push 全量 CI + 打包 + 全量 UI）。
> 边界：流程改动不碰产品功能；每次改动后用下面的数字说明变快了还是变慢了。

## 0 考核数字

| 指标 | 基线（2026-12-23，近 14 天） | 目标 |
|---|---|---|
| CI 成功率 | 35%（243 runs：84 成功 / 86 失败 / 72 取消） | ≥80% |
| `iOS v3` 中位时长 | 21.2 min（最长 557.7 min） | ≤10 min |
| 14 天 IPA 次数 | 98 | ≤20（约 1 个/天） |
| UI 测试条数 | 150 条（~110 min + 构建） | 20–30 条主路径 |
| 回归率 | —（代理指标 50.3%，2026-12-23 实测） | <10% |
| 同时在飞修复 | — | ≤3 |

取数：

```bash
python tools/dev/workflow_metrics.py --days 14        # 一页周报（Markdown）
python tools/dev/workflow_metrics.py --days 14 --format json
python tools/dev/workflow_metrics.py --selftest       # 不联网自检
```

口径：成功率 = 成功 / 全部运行（含取消）；时长为 `run_started_at → updated_at`；IPA 数为
`success` 的 ipa/fast-ipa 任务数；commit→IPA = 提交时间 → IPA 任务完成时间；回归率为
**代理指标**：同一 workflow 里 success 之后紧接着的 completed run 为 failure 的比例。

## 1 三环

### 环一 改（agent 自跑，分钟级，不打包）

- 本机静态闸（秒级）：`python3 tools/gates/run_all.py`、`python3 tools/ios/check_pbxproj_v3.py`、
  `python3 tools/ios/check_ui_hygiene.py`、版本号同步、新文件进对 target。
- `ios-v3-verify-fast`（push / PR）：gates + logic（swift test + 适配器 + 测试数基线），目标 ≤8 min。
- `ios-v3-ui-targeted`（push / PR）：改动文件 → 受影响 UI 类（`tools/dev/ui_impact.py`，保守映射；
  共享层/未知 → ALL）→ `--only-testing` 只跑这些类；环境失败自动重试一次
  （`tools/dev/run_ui_tests.sh`：区分测试失败 / 环境失败）。
- 失败只修失败项、只重跑受影响项；**不打包、不出 IPA、不请裁判**。

### 环二 验（每天一次，机器判）

- 逻辑测试覆盖规则（搜索过滤/排序/分页/空态/引擎/身份/队列）；UI 测试保持 20–30 条主路径；
  真机只测设备相关。
- `ios-v3-ui-full` 每天 02:00（Asia/Shanghai）：全量 UI，按 `tools/dev/ui_test_shards.json` 分片并行；
  `ui_plan.py` 校验每个 UI 类恰好在一个分片（新增测试类不登记 → 红）。
- 观测预置：诊断日志常开，出 bug 先拿数据再改，不猜。

### 环三 交（每天一个包）

- `ios-v3-ipa`：只在 push 到 `main` / push tag `v*` / 手动 `workflow_dispatch` 时打包；
  每天固定时间 1 个包，P0 热修例外。
- 中间包不发群：`ios-v3-fast-ipa` 只留 `workflow_dispatch`（真机走查用，artifact 不替代交付）。
- 群消息 = 批次报告 + 1 个包 + 5–10 条验收清单。
- 发群前核对：包名 sha = HEAD、主二进制与上一版不同、版本/嵌入/audit 闸、三道出包闸。

## 2 工作流地图

| workflow | 触发 | 内容 | 目标时长 |
|---|---|---|---|
| `ios-v3-verify-fast` | push `main`/`v3/**`、PR、dispatch | gates（ubuntu）+ logic（macos）+ adapters（ubuntu） | ≤8 min |
| `ios-v3-ui-targeted` | push `main`/`v3/**`、PR、dispatch | 改动映射 + 受影响 UI 子集 | 视子集 |
| `ios-v3-ui-full` | 每天 02:00、tag `v*`、dispatch | 分片并行全量 UI + 截图证据 | 墙钟 ~20-55 min |
| `ios-v3-ipa` | push `main`、tag `v*`、dispatch | 未签名 IPA + 版本/嵌入/audit 闸 | ~12 min |
| `ios-v3-fast-ipa` | 仅 dispatch | 真机走查 quick IPA（不交付） | ~12 min |
| `ios-ipa`（旧线） | 旧 `ios/**` | 旧线冻结，不再用于新线 | — |

**首次落地实测（2026-12-24 凌晨，v3/m5-library）**
- `verify-fast #7`：**3m35s 全绿**（gates 3m27 / logic 3m30 缓存命中 / adapters 1m11）；冷缓存 logic ≈6.4min。
- `ui-targeted #2`（42 条全量 UI，因 `pbxproj` 改动映射为 ALL）：build+UI 37m24s，42 条 **0 失败 0 跳过**；
  UI 耗时 28.3min（原 150 条 110min）。
- `ios-v3-ui-full #1`（tag `v-ci-validate-2026-12-24` 触发，验证后已删 tag）：**attempt 4 全绿**；
  3 分片并行：discover 9 条 0 失败（16m12s）、library 15 条 0 失败（21m16s）、audio 18 条 0 失败（19m35s）；
  各分片导出截图证据；期间分片被 runner 容量取消 3 次（每次排队 15min 后取消）→ 只重跑被取消的分片。
- `ios-v3-ipa #1`（同 tag 触发）：**attempt 3 success**，job 8m06s（macos-15-intel）。
- 容量备注：macOS runner 排队 15min 会被 GitHub 取消（本次 ui-targeted 被取消 2 次、verify-fast #3 的 macOS job 1 次、
  ui-full 分片 3 次）；logic/adapters 已按实测分工（adapters ubuntu 稳定；logic 留 macos-15-intel，因为 ubuntu Swift 6.4 下
  `PlaybackEngineTests.testSeekArrivingRightAsSlowSeekSettlesAppliesAndTicksResume` 时序 flaky）。
- **workflow_dispatch 实测**：workflow 从未跑过时 API dispatch 404；跑过一次后 API dispatch 成功（`ios-v3-ipa` 204，
  测试后立即 cancel）。GitHub UI 的 "Run workflow" 按钮与 `schedule` 仍需 workflow 文件在默认分支。

**GitHub 触发限制（2026-12-24 实测）**：`schedule` 与 `workflow_dispatch` **只在默认分支（本仓是 `main`，旧线）上的
workflow 文件生效**；v3 的 workflow 只在 `v3/m5-library` 上，所以夜间 schedule 与手动 dispatch 目前对 v3 不可用。
当前交付用 **push tag `v*`** 触发（同时跑 `ios-v3-ipa` 与 `ios-v3-ui-full`）；每天出包也可用 API `workflow_dispatch`
（workflow 跑过至少一次后可用）。
注意：commit message 里的 `[skip ci]` 会连带跳过指向该 commit 的 tag push（实测：tag 指到 `[skip ci]` 的 docs commit → 0 run）；
发版 tag 要打在不带 `[skip ci]` 的 commit 上。要恢复夜间自动（schedule），二选一（待拍板）：
① 把 v3 的 workflow 文件放到 `main`（checkout 仍指 v3 分支，不改产品）；② 把默认分支切到 `v3/m5-library`。

- 缓存：SwiftPM / DerivedData（`actions/cache`，只加速，不影响判据；缓存键只含清单与工具包，源文件变更走 restore-keys 增量）。
- 失败分类：环境失败（模拟器/测试管理器/runner 初始化、无结果汇总行）在 `run_ui_tests.sh` 内自动重试一次；
  断言失败（`Test Case ... failed` / `Executed N tests, with M failures`）不重试；编译失败不重试。
- runner 排队被取消（job 未启动）属容量问题，不是代码失败：按 run 记录后重跑受影响 job（本次用循环重跑脚本验证过）。

## 3 并行与状态

- 任务卡 `docs/tasks/<id>.md`：现象 / 验收 / 文件 / owner / 状态 / 证据；**会话只是执行器**。
- 固定集成分支 `v3/m5-library`；任务分支 <1 天、每天合并、用完即删；不长期分叉。
- 共享文件（AudioPlayer / DownloadManager / SearchService）同时只一个 owner；在飞 ≤3。
- 不“继续 session-xxx”，从任务卡 + git 状态接续（模板：`docs/tasks/_TEMPLATE.md`）。

## 4 规则

- 5 条宪法：一套引擎 / 不改范围外 / 无 workaround / 证据先于结论 / 交付物唯一。
- 其余变成脚本闸；过程播报/教学卡不强制。
- 测试分层：UI 只留主路径；规则类断言下沉到逻辑测试。分类清单与两批改造见
  `docs/dev/UI-TEST-LAYERING.md`。当前 **42 条 UI**（150 → 42，第一批 108 条已删）；目标 23 条主路径
  （第二批：19 条先补逻辑断言再删 + 8 条改薄；其中 13 条规则源头在 `JZMusicUI`、无测试 target，待拍板）。

## 5 每轮汇报附「本轮流程数据」

汇报时附一行：

```
流程数据：verify-fast X.Xmin（目标≤8）｜ui-targeted 跑 N 类 M 条 X.Xmin / 跳过｜ui-full 最近一次 X.Xmin（T 条 0 失败）｜IPA 今日 N 个
```

没有跑到的项写「未跑」，不要拿旧数据充当本轮。

## 6 变更记录

- 2026-12-23：拆 `ios-v3.yml` 为 `ios-v3-verify-fast` / `ios-v3-ui-targeted` / `ios-v3-ui-full` / `ios-v3-ipa`；
  `ios-v3-fast-ipa` 改仅手动；新增 `tools/dev/workflow_metrics.py`、`ui_impact.py`、`ui_plan.py`、
  `run_ui_tests.sh`、`export_ui_evidence.py`、`ui_test_shards.json`；A-1 演练从 simulator 移到 gates。
