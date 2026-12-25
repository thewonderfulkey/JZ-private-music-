# KB-0015 · UI 测试在 Intel runner 的时序坑：先分清“夹具/时序”还是“产品回归”

- **类型**：method
- **领域**：CI / UI 测试 / 模拟器
- **关键词**：UI 测试失败, UI targeted, Intel runner, 超时, 43/56, 120 分钟, 取消, 倒计时少 1, Recognize, Heartbeat reason, Discover 旧卡不 hittable, 慢 lane, 夹具, tick, 断言不变, macos-15-intel, run #20, 诊断
- **状态**：active
- **首次发现**：2026-12-25（M8-10 修复轮）
- **来源**：`evidence/v3-M8-10/README.md` §1；`docs/dev/v3-M8-10-plan.md` 状态行/时间线；`evidence/v3-M8-10/ci/ui-targeted-20-*`、`ui-targeted-21-*`；`evidence/v3-M8-10/judge/judge-request.md` §2
- **关联**：CI-only 提交 `d3f3481e`（UI runner → `macos-15-intel`）、`4ae77d23`（UI timeout 120→240）；commit `32ca5b53`（修复轮）

## 现象（用户可观察 / CI）

- UI targeted #20（Intel）跑到 43/56 被 job 120 分钟超时取消，4 条失败 + 13 条未跑：
  1. Discover 两条「加载中保留旧卡」：网易/排序慢加载中旧卡不 hittable；
  2. Heartbeat：`player.heartbeat.reason` 找不到；
  3. Recognize：倒计时首值 19（期望 20）。
- 之前 UI #18/#19 是 macOS arm64 runner 容量取消（0 tests）——**不是测试失败**，与 #20 的失败/超时不是一回事。

## 取证（怎么确认为真）

- 诊断 run #21（只在失败断言里加 message，不改断言）：失败 message 显示慢加载时 `meta=115 张 · 网易歌单`、`hotExists=false` / `sortNew=true`、`hotMatches=0` → 点击时目标 lane **已经加载并提交**，是 DEBUG 慢 lane 夹具 10 秒在 Intel 上被点击前跑完（不是产品/亮带命中回归）；
- Heartbeat：`JZPressSurface` 亮带 overlay 里放了 `GeometryReader` 测量高度 → 移出改为“背景测量 + 普通 overlay”后，run #22 HeartbeatUITests 通过（165.96s）；
- Recognize：测试钩子 `JZ_RECOGNIZE_TICK_MS` 8s 被 XCUITest 开销跑穿（19/20）→ 改 30s（产品倒计时/断言不变；run #23 通过）。

## 根因（为什么）

- **夹具/时序**：DEBUG 慢加载窗口比 Intel UI 操作还短；测试 tick 被 UI 查询耗时跑穿；
- **产品回归**：overlay 里的 GeometryReader 改变按钮命中/无障碍快照范围（见 KB-0016）；
- **基础设施**：arm64 容量取消（0 tests）、job timeout 120 分钟对 Intel 56 条不够（实测 43 条 106 分钟）；
- 一开始把 4 条失败都归因给新亮带 overlay（错），诊断 run #21 才推翻。

## 有效解法（现在怎么做）

- 修复只允许这三类，且要写清理由：
  - 测试/DEBUG 夹具：Discover 慢 lane 10s→60s、目标等待 20s→90s（断言不改）；
  - 测试钩子：Recognize tick 8s→30s（产品倒计时/断言不改）；
  - 产品根因：Heartbeat overlay GeometryReader 移出（见 KB-0016）。
- runner：UI 用 `macos-15-intel`、job timeout 240 分钟（CI-only 提交）；
- 永远不为了绿改产品断言/放宽阈值；取消（0 tests）与失败（有失败用例）分开记录；
- 最终 ALL 56：56 tests / 0 failures / `TEST SUCCEEDED`（run #25 / 51758996249）。

## 防再犯（闸 / 结构约束）

- 失败 run 的 run/jobs/日志/annotations 全部留档（`evidence/v3-M8-10/ci/ui-targeted-20-*`）；
- 诊断先用“失败 message 里加现场”的方法（不改断言），分清是否产品回归；
- 测试改动只能落在 UITests/DEBUG 夹具；产品修复另记；最终全量/受影响 UI 必须在新 commit 上通过；
- CI-only 提交记录在 manifest（`ci_only_commits`），产品树不因测试/runner 改动变化。

## 检索提示（下次遇到什么先看这张）

- “UI 测试失败/超时/被取消/倒计时少 1/找不到 reason/旧卡不 hittable/CI 很慢/Intel runner/要不要改断言”。
- 先看 run 类型（取消=0 tests vs 失败），再看失败 message/诊断 run，再决定改测试夹具、改产品、还是改 CI 基础设施；不要一上来改产品断言。


## 追加（2026-12-26，M8-11 T11：编辑多选删除用例在慢 runner 上「晴天没删掉」）

- **现象**：UI targeted run `51810139959`（head `5c796aec`，6 类 45 条）唯一失败 `DownloadsUITests.testEditModeMultiDeleteNeedsConfirm`：「晴天没删掉」（300.25s）；SystemSurface 3 条歌手用例全绿。同一 app 代码/同一测试在 r11 run `51798604949` 通过。
- **取证**：日志 `evidence/v3-M8-11/ci/ui-targeted-5c796aec-artifact-v3-ui-targeted-log/v3-uitest.log`——`revealRow` 先回顶 8×240pt、再找行，两次调用约 200s；测试先 `revealRow("晴天")`、`revealRow("稻香")` 再一起 `tap()`，第二次滚动把第一行滚出可点区后 tap 落偏 → 选中的不是晴/稻两行 → 确认后晴天仍在。修复后最终 UI run `51822434810` 45/0/`TEST SUCCEEDED`（日志 `ci/ui-targeted-2963792b--0_ui-targeted_受影响子集_.txt`）。
- **根因**：不是产品（`deleteSelected`/`DemoDownloadServing.delete` 未改，r11 同代码通过）；是测试把「先 revealed 的元素」在另一次滚动后再 tap，以及回顶固定 8 次在慢 runner 上把用例拖到 ~300s。
- **有效解法**（提交 `2963792b`，仅 UITests；app 二进制不变 = r12 `39acc759…`）：逐行 reveal+tap（tap 紧跟 reveal，目标仍在可点区）；tap 后核对 `downloads.selectedCount` ==「已选 2 首」；`revealRow` 目标已可点时不回顶（保留原回顶逻辑兜底）。产品断言不改（仍验晴天/稻香删掉）。
- **防再犯**：编辑多选用例保持逐行 reveal+tap + 已选数核对；`revealRow` 保留「可点即用」快路径；最终 UI 必须在最终 head 上 45/0。
