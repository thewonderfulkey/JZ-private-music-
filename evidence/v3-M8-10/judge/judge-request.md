# v3-M8-10 独立裁判请求（2026-12-25，UI #20 失败后的修复轮）

## 0 身份与独立性

你是本轮（M8-10 修复轮）**独立裁判**，没有参与实现。请对抗性核对：只认可代码/日志/产物/证据事实，不把 lead 的 README / manifest 自述当结论。

- 只读；**不要修改源码、测试、数据、设备或任何证据文件**。唯一允许写入：
  - `evidence/v3-M8-10/judge/judge-m8-10.md`
  - `evidence/v3-M8-10/judge/verdict.json`
- 不要操作手机；不要联网抓取新的 CI 状态（已保存的 run/jobs/artifacts/日志可用）；不要运行会改写仓库或证据的命令。允许只读检查（`python tools/gates/g36_m8_10_contracts.py`、只读哈希/解包、`audit_ipa_v3.py` 不带 `--out` 等）。
- 只审最终候选；**旧候选 `d5c01080` / 2.5.7 (9) / r6 已因 UI 回归作废**。旧候选的真机证据、旧 IPA、旧 README/CHANGELOG 草稿只能作为历史，不能当最终包证据。
- **关键背景**：UI targeted #20（run 51728757657）不是排队/网络失败，跑到 43/56 时被 job 120 分钟超时取消，并暴露 4 条失败；必须审这次失败与修复，不许把旧草稿“UI #20 通过”当事实。
- 取消的 UI #18/#19 attempts 是 GitHub arm64 runner 容量取消（0 tests），不是测试失败；最终 UI 以真正跑完 ALL 56、0 failures、`TEST SUCCEEDED` 的最终 run 为准。

## 1 待审对象

- 分支 `v3/m5-library`；基线 `0a70771f`；旧产品提交 `d5c01080`；当前主分支已有 CI-only：
  - `d3f3481e`：UI runner `macos-15`→`macos-15-intel`；
  - `4ae77d23`：UI job timeout 120→240 分钟（#20 实测 106 分钟只跑完 43/56）。
- 修复轮产品提交：`32ca5b53`（在 `4ae77d23` 之上，修复 `JZPressSurface` overlay + 测试时序/夹具 + 2.5.7 (10)）；最终 UI/IPA 的 CI head 也是 `32ca5b53`，docs/evidence 提交在此之后且不改产品树。
- 版本：最终 **`2.5.7 (10)`**（老板 15:39 决定：修复回归后从 9 bump 到 10；旧候选 `2.5.7 (9)` / r6 作废）。
- 最终包：`evidence/v3-M8-10/ipa/out/JZ-Music-v2.5.7-32ca5b5-r7-ios-unsigned.ipa`，`6,808,516` B，SHA-256 `dd5e82459100c67b219eef58b537bd79b140ee3c09cf2cf1e3b58a5d8bf2537b`；来自 `ios-v3-ipa` run `#7 / 51759029680` / artifact `17837883420`。
- 需求：`docs/requirements/2026-12-25-歌单发现歌手搜索交互整改.md`（T1–T15）；计划：`docs/dev/v3-M8-10-plan.md`。
- 证据：`evidence/v3-M8-10/README.md`（最终）；`manifest.json` 由 lead 在裁判 verdict 后最终生成（届时只读复核，不要自己改）；CI 历史在 `ci/`；旧 UI #20 在 `ci/ui-targeted-20-attempt1-*`；修复验证 run #21/#22 及最终 run 在 `ci/`；IPA/audit/identity 在 `ipa/`；旧候选真机 `device/online/`（历史，d5c01080）；最终包真机 `evidence/v3-M8-10/device/v10/README.md`。最终 HANDOFF 已更新为收尾版。

## 2 失败与修复事实

### 2.1 UI #20 失败（保留为历史）

- `ios-v3-ui-targeted` #20 / attempt 1，run `51728757657`，head `d3f3481e`（CI-only；产品树同 `d5c01080`），Intel。
- **43/56 executed、4 failures、13 条未执行**；测试步骤在 `SleepUITests testSidebarEntryOpensSleepWithoutPlaceholder` 开始时被 120 分钟 job 超时取消（本地 15:02:53），`失败时附日志` 步骤因此跳过；run/job/日志已存 `evidence/v3-M8-10/ci/ui-targeted-20-attempt1-*`。
- 4 条失败：
  1. `DiscoverUITests.testSquareFirstSourceSwitchKeepsPresentedContentWhileNeteaseLoads`（断言 561）：网易慢加载中，已呈现的酷我热门卡不 hittable。
  2. `DiscoverUITests.testSquareFirstSortSwitchKeepsPresentedContentWhileNewLoads`（断言 600）：最新慢加载中，已呈现的热门卡不 hittable。
  3. `HeartbeatUITests.testSwitchToHeartbeatShowsReasonAndMode`：strip 存在，`player.heartbeat.reason` 找不到。
  4. `RecognizeUITests.testRecognizeStartsCountdownAndCancels`：首值 19，期望 20。
- **历史对照**：M8-9 49/0 全绿（`evidence/v3-M8-9/ci/ui-targeted-final.log`），上述两条 Discover、Heartbeat、Recognize 全部通过；M8-9 的 `.jzPress` 还没有亮带 overlay。
- 新共享改动：`cb6db98a` 在 `JZPressSurface` 的 overlay 内加了 `GeometryReader`；UI #16/#17 被 arm64 容量取消，UI #20 是 M8-10 全量 UI 第一次真正跑到。它最初是两条 Discover 失败的嫌疑人，但 run #21 诊断推翻了这一点（见 §2.2）；后经 run #22 确认 Heartbeat 在 overlay 修复后通过。**请独立判断：产品修复与测试夹具/测试时序修复各自是否成立、是否放水。**

### 2.2 修复验证

- 诊断分支 `diag/m810-ui` @ `022e8ed1`：亮带改为**背景测量高度 + 普通 overlay**（overlay 不再放 `GeometryReader`），并在两条 Discover 失败断言 message 里临时加入诊断（meta/hotExists/hotHittable/hotFrame/hotMatches）。
- **诊断 UI #21 / `51745603243`（Discover 13 条）completed failure（仍 2 条）**：失败 message 显示来源慢加载 `meta=115 张 · 网易歌单`、`hotExists=false`；排序慢加载 `sortNew=true`、`hotMatches=0`。说明点击时目标 lane **已经加载并提交**，慢 lane 夹具 10s 在 Intel 上被点击前跑完；不是 overlay 命中/产品回归。M8-9 通过、UI #20 失败是同一个 10s 窗口在快/慢 runner 上的差异。
- 修复分支 `fix/m810-overlay` @ `ae16cfda`：仅亮带修复、不带诊断。UI #22 / `51745975379`，scope `HeartbeatUITests RecognizeUITests`；结果 **HeartbeatUITests passed（165.96s），Recognize 仍 19/20（tick 8s 被跑穿）**。
- `fix/m810-overlay` 追加 `23cfd3e9`：仅 Recognize 测试钩子 `JZ_RECOGNIZE_TICK_MS` 8s→30s（产品倒计时/断言不变）；run #23 / `51750559267`，scope `RecognizeUITests`，结果 **2 tests / 0 failures / `TEST SUCCEEDED`**。
- 新建 `fix/m810-discover-fixture` @ `8cc0bd59`（含 overlay 修复 + Recognize tick + Discover 夹具修复）：DEBUG 夹具 `slowSquareLaneNanoseconds` 10s→60s；两条慢加载用例目标加载等待 20s→90s、网易 meta 等待 10s→60s；run #24 / `51752313397`，scope `DiscoverUITests`，结果 **13 tests / 0 failures / `TEST SUCCEEDED`（31.2 分钟）**。
- 追加未跑 13 条预检：run #26 / `51762482190`，head `8cc0bd59`，scope `SleepUITests SplashUITests SystemSurfaceUITests TuningUITests`，结果 **13 tests / 0 failures / `TEST SUCCEEDED`**；仅作早期预检，最终 ALL 56 仍以 UI #25 为准。
- **最终产品代码包含：亮带 overlay 修复（Heartbeat 无障碍；#22 起通过）+ 测试夹具/测试时序修复（Discover 60s 窗口、Recognize 30s tick）+ 版本 bump 10。** 测试改动不得改变产品断言；最终 UI ALL 必须验证它们。
- 最终 UI run：`UI targeted #25 / run 51758996249`，head `32ca5b53`，ALL 56，attempt 1，**56 tests / 0 failures / `TEST SUCCEEDED`**（应含 `Executed 56 tests, with 0 failures`、`TEST SUCCEEDED`）。
- 最终 verify-fast：`#25 / run 51758996305` success（gates / logic 1717/0 / adapters 14/0）；最终 IPA：`#7 / 51759029680` success；artifact `17837883420`；本地 audit `16/16`；主二进制 `d68c3b5228fbeac236cbf104278acff9b3ceb5d2643a2351c9b33e8931981d32`（22,718,896 B）与旧 r6 `e48b8aca…` / M8-9 r5 `ded792d7…` 不同。
- 本地最终工作树全闸：32 闸 + 32 考 64/64（`evidence/v3-M8-10/local-gates-final.log`）；最终 verify-fast #25 的 logic 1717/0、adapters 14/0；G36 契约闸/考试通过。旧 `local/` 日志为修前历史，最终以 `local-gates-final.log` 与 verify-fast #25 为准。

### 2.3 真机

- 旧候选（`d5c01080` / **2.5.7 (9)** / r6）：13:15 手机接入后经全能签安装；T1–T14 定向证据 `device/online/`；内容数据 Music/Cover 680、Lyrics 662、Records 680、backup 690 / 27,376,735,176 B 前后一致。**旧包已作废，仅作历史。最终包版本为 2.5.7 (10)，旧 9 的证据不能冒充最终。**
- 最终包：**已安装 2.5.7 (10)**（全能签签名成功，`Installation succeed`）；装前/装后/最终数据 Music/Cover 680、Lyrics 662、Records 680、backup 690 / 27,376,735,176 B 完全一致；签名身份仍 `Apple Distribution: MINGJIE WANG (9FTC7XBR6A)`。最终包真机定向：T1/T2/T3/T5/T6/T7/T8/T9/T10/T11/T12/T13/T14；**T4 最终包未重走**（当前播放曲来自识曲队列，artistKeyword 为空；旧 9 单歌手历史 + 最终 UI 56 覆盖）。手机 16:41 重新上线，17:11 安装后在线。若只算定向，必须如实写范围，不能写成“真机穷举/全量通过”。
- 若最终包未上真机，必须写明“最终包真机未验”，不能拿旧包证据冒充；若已上真机但只验部分，写清未验项。

## 3 目标 / 验收

T1–T15（详见需求文档）：
- T1 全 App 点击亮带（共享 `JZPressSurface`/`JZTapFlashBand`、形状按高度、可点/无障碍不能回归）；
- T2 歌单广场热门/最新重做；T3 网易歌单分页到底；T4 播放页歌手弹层/多歌手/搜索兜底；T5 全局点键盘外收；T6 歌手大全模糊搜索；T7 队列整行亮带+动态音波；T8 歌词当前行白底常显；T9 浅色纸底；T10 导入歌单迁发现侧栏；T11 发现标题；T12 下载歌手筛选弹层；T13 搜索重进清词；T14 搜索自动键盘；T15 任务化 HANDOFF/skill。

## 4 Lead 自述（请独立核对，不要照抄）

**已验（请抽样/独立复核）**
- 最终产品修复：`JZPressSurface` 的亮带 overlay 从 `GeometryReader` 改为“背景测量高度 + 普通 overlay”，保留 `JZPressShapePolicy`（≤52pt Capsule，高卡片 Radius.card），不复制远程图片内容；Heartbeat reason 缺失在旧产品 UI #20 失败、在修复后 run #22 通过，修复以后续全量 UI 复验。
- 测试修复：Discover 慢 lane 夹具 10s→60s + 目标等待 90s（run #21 诊断证明 10s 窗口在 Intel 点击前跑完；不是产品回归）；Recognize tick 8s→30s（倒计时首值 20 的断言不变）。**这两项只改测试/DEBUG 夹具，请核对没有放宽产品断言、最终 ALL 56 确实覆盖。**
- 最终 UI FULL 56/0/`TEST SUCCEEDED`；最终 verify-fast 绿；最终 IPA build 成功、artifact 下载、audit 16/16、主二进制身份与旧包不同。
- 旧候选真机 T1–T14 证据只作历史；最终包真机范围如 §2.3。

**已知风险/未验（请判断是否 MUST_FIX 或可接受）**
- 旧候选 UI #20 的 4 条失败是真实历史；最终修复已用全量 UI 验证，但旧候选的错误不能被抹掉。
- 若最终包版本仍 `2.5.7 (9)` 但 commit/hash 已变：需在 README 区分“旧 r6 作废 / 最终 rX”，旧候选真机历史不能冒充最终。
- Heartbeat/Recognize 的 Intel 时序失败：Heartbeat 在 overlay 修复后通过；Recognize 增加测试 tick；最终 ALL 56 已通过（56/0/`TEST SUCCEEDED`）。请核对是否真的修了根因、是否仅掩盖；产品倒计时/心动断言未改。
- 真机最终包未全状态穷举；T3 服务端 676/675 波动；T6 ICU/多音字；T1 亮带视觉/命中未全模块真机逐按钮；具体按 `device/` README。
- DSH 自动交接仍未实现（老板 15:12 再次追问）；本轮不改 DSH，不属本候选代码验收。

## 5 请审的 MUST_FIX 维度

1. **需求覆盖与诚实性**：T1–T15 是否都有实现/证据；是否把旧 UI #20 失败/取消写成通过；是否把旧包/旧真机证据冒充最终；是否把局部真机说成穷举；T15 是否真落到仓库。
2. **结构与边界**：亮带修复是否共用单源、根因修复（不是隐藏/特判/测试掩盖）；有无第二套实现；是否动了搜索/取流/身份/播放队列内核；旧线 `ios/` 是否未动；测试/超时改动是否只做慢 runner 韧性且不放宽断言。
3. **CI/产物**：最终 UI 56/0/run/head、verify-fast、IPA run/artifact、audit、主二进制身份；UI #20 失败记录是否保留；UI #18/#19 容量取消是否与真实失败区分。
4. **CI-only 差异**：`d3f3481e`（runner）、`4ae77d23`（timeout）及最终 docs/evidence 提交是否只影响 CI/文档；最终产品树与产品提交是否一致；最终包来自哪个 head。
5. **真机**：最终包安装/版本/数据/backup/证书；最终包与旧候选的证据边界；未验项是否如实。
6. **文档一致性**：CHANGELOG（最终 v2.5.7/10）、plan、README、manifest、HANDOFF、FR-TRACE 相互一致；旧候选 2.5.7 (9) 作废/UI #20 失败历史写清；manifest 文件哈希真实（`files` 按设计排除 `judge/`，judge 以顶层引用）。
7. **manifest**：写完报告/verdict 后 lead 会重生成 manifest 并请求你复核最终 manifest；不要自己改 manifest。

## 6 输出要求

在 `evidence/v3-M8-10/judge/judge-m8-10.md` 写：
- §0 结论：`PASS` / `PASS_WITH_CONDITIONS` / `FAIL` + 一句理由。
- §1 MUST_FIX（编号、证据位置、为何必须、最小闭合方式）；非 MUST_FIX 建议另列。
- §2 T1–T15 逐项核对表（通过/风险/未验 + 证据位置）。
- §3 数字与证据核对（commit、版本、CI run/attempt、测试数、IPA sha、audit、二进制身份、旧候选失败、真机、CI-only 头、文档）。

在 `evidence/v3-M8-10/judge/verdict.json` 写：
`{"verdict":"PASS|PASS_WITH_CONDITIONS|FAIL","must_fix":[...],"notes":"...","reviewer":"independent-subagent","at":"..."}`

**不得给 PASS 的情形**：最终 UI FULL 未真实验证 56/0/`TEST SUCCEEDED`；最终包 audit/身份未核实；任何 MUST_FIX 未闭合；旧 UI #20 失败/旧包被冒充为最终通过。旧候选真机证据不是最终包证据。若只带条件，必须写清条件。

## 7 独立性声明

裁判不得修改源码或测试；需要改码的 MUST_FIX 写清最小改法，由 lead 处理并重新取证。裁判可以读任意仓库文件、运行只读验证、检查保存的 CI 日志；不要操作手机，不要改 DSH 配置。
