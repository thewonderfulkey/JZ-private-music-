# v3-M8-14 计划（2026-12-27，第三轮 4 项反馈 + 知识库每轮判定门）

> **⚠ 判据已被推翻**：T34 的 10s 恢复窗口 → **SUPERSEDED by T40**（v3-M8-15）；T36 的 1.5s 等临时窗口 → **SUPERSEDED by T43**（v3-M8-15）；T35 的 0.97 → 由 T41（1.0）取代。本文相关口径只作历史。

> 基线：`fix/m811` @ `b8d1bc5a`（上一轮 r17 / 2.5.10 (13) 已交付；手机已装 r17）。
> 来源：老板 2026-12-27 01:36 反馈（4 项）+ 知识库流程追加；发布群截屏 01:17 / 01:18。
> 任务台账唯一真源：本文件 §2（与 HANDOFF / DSH 台账同步）。需求见 `docs/requirements/2026-12-27-第三轮反馈与KB判定门.md`。

## 0 历史查重（0-B / 0-C）

| 症状/需求 | 历史命中 | 归类 | 差异/复用 |
|---|---|---|---|
| T34 显示更多立即出现手动重试 | T25（2026-12-26，de729c31）加 2 次瞬态重试 6s×3/20s；真机 r16 单次只读探测抓到酷我 429；KB-0024 | 旧问题复发（上次只改重试次数/范围，未处理失败文案可见时机，且 429 会立刻显示） | 同一 RetryRunner；10s 恢复窗口（3s×3 < 10s），模型失败文案不早于窗口结束；403/429/cancelled 永不重试（429 只延迟显示失败，不重试） |
| T35 多歌手选择弹窗露底/丑 | T27（2026-12-26，de729c31）回旧版暗色卡；v3 仍用 `.presentationBackground(.clear)` + 悬浮圆角卡 + 0.86 黑；KB-0028 | 同类变体（旧版结构迁移不完整/新视觉口径） | 维持行高 76/最多 4 行/容器标识；改全宽贴底（上圆角 24 + 忽略底部安全区），底色 0.97 |
| T36 导入本地音乐仍有中间页 | T31（2026-12-26，de729c31）的 `ImportSheet(autoPick: true)` + 转场后自动 pick；KB-0026 | 旧问题复发（自动弹选择器≠删除中间页） | 结构改动：点击入口直接 `pickAndBeginImport()`；选中/失败后才打开 ImportSheet；模型拆清 pick / beginImport / importFiles，共用 prepare/finish 与唯一导入引擎 |
| T37 酷我歌手间出现 V 形符号 | T29（2026-12-26，de729c31/1862f1b6）唯一 ArtistText；旧测试只覆盖 `//` 和单层 `\u0026`；KB-0029 | 旧问题复发（上次漏了双重转义；未拿真实夹具断言 artistLine） | 真实夹具 ARTIST = `林俊杰\\\\u0026周杰伦`（4 个反斜杠）：旧解码剩 `\`，与 `/` 拼成 `\/`（V 形）；修 `escapeCode` 消费任意层反斜杠 + 真实夹具断言 |
| T38 知识库每轮判定门 | 老板 2026-12-26 授权触发/免更新清单；KB-0007；AGENTS §0-C；README §0b–§0e | 需求变更（流程口径：每轮必走 + 必须汇报 + 标准可迭代） | 初版判定门写 README §0f + AGENTS §0-C + KB-0007 规则迭代记录 + HANDOFF 模板；老板推翻未更新 → 当轮补卡并修标准 |

历史查重范围：`kb.py search`（重试/歌手/导入/分隔符）、KB-0007/0024/0026/0028/0029、CHANGELOG 顶部、`docs/dev/v3-M8-13-plan.md`、`docs/dev/SESSION-LESSONS.md`、旧线 `ios/` 搜索、git log -S 关键词、r17 IPA 主二进制（确认无 `∨` 字符串，真机根因是 `\/`）。

**KB 开工查重结论**：命中并复用 KB-0024（重试/429）、KB-0026（下载页导入入口）、KB-0028（多歌手选择卡）、KB-0029（歌手清洗），KB-0007 管流程；本轮需更新这 5 张（追加小节），无需新卡。

## 1 允许改 / 不许动 / 影响面

- **允许改**：
  - 显示更多：`JZCore/Policies/RetryPolicies.swift`、`JZCore/Time.swift`、`JZMusicUI/.../Discover/Detail/ArtistDetailModel.swift`、`JZCoreKit/Tests`；
  - 歌手弹层：`JZMusicUI/.../Player/PlayerArtistSheet.swift`、`JZUI/DesignTokens.swift`；
  - 导入：`JZMusicUI/.../Download/{DownloadsScreen,ImportSheet,LocalLibraryModel}.swift`、`JZMusicAdapters/.../DocumentPickerLive.swift`、`UITests/DownloadsUITests.swift`；
  - 歌手清洗：`JZCore/ArtistText.swift`、`JZCoreKit/Tests`；
  - 闸/文档：`tools/gates/g36*`、`tools/dev/test_baseline.txt`、`docs/requirements/2026-12-27-*`、`docs/dev/v3-M8-14-plan.md`、`AGENTS.md`、`docs/knowledge/README.md`、`docs/knowledge/paths/KB-0007/0024/0026/0028/0029-*`、`docs/knowledge/index.json`、`docs/dev/HANDOFF*.md`、`CHANGELOG.md`、`ios-v3/App/Version.xcconfig`、`evidence/v3-M8-14/**`。
- **不许动**：旧线 `ios/`；下载状态机/存储格式/用户数据；播放器/取流/搜索/身份引擎；403/429/cancelled 永不重试；已删除的下载入口；既有标识 `player.art*`/`downloads.*`/`import.*`（除 T36 结构自然变化）。
- **影响面**：T34 改重试/加载更多（仅歌手页显示更多 + 同端点的首屏预算）；T35 仅多歌手选择弹层；T36 改导入入口/进度页（下载页菜单/空态 + ImportSheet + LocalLibraryModel）；T37 改唯一歌手清洗的转义解码（全源搜索/发现/歌单导入共用，需跑全量 Core+适配器）；T38 纯流程文档 + KB。

## 2 任务台账

| ID | 任务 | 状态 | 改动文件 | 验证/证据 | 风险 |
|---|---|---|---|---|---|
| T34 | **[SUPERSEDED by T40 — 仅历史；判据见 v3-M8-15 T40]** 歌手页显示更多 10s 恢复窗口 + 失败文案不早于窗口 | 完成（被 T40 推翻） | RetryPolicies/Time/ArtistDetailModel/DiscoverListPhase；RetryPoliciesTests/ArtistDetailModelTests | Core 1797/0（含 ArtistMoreWindow 与注入 sleeper 的窗口测试）；G36 R15/T34；CI verify-fast #46 logic 1797/0；r19 真机离线受控：0.5s/8.6s 仅转圈、10.1s 才失败、手动重试恢复；成功 20→40 首；r19→r22 代码未变（复用） | 403/429/cancelled 永不重试（429 只延迟显示）；10s 精确边界由模型测试钉死 |
| T35 | 多歌手选择弹层全宽贴底 + 不透明度 0.97 | 完成 | PlayerArtistSheet / DesignTokens | G36 R15/T35；CI verify-fast #46 + UI #42；r19 真机 chooser 全宽贴底、仅顶部 24 圆角、0.97 不透明、点遮罩关闭（`device/final-t35-*`）；r19→r22 代码未变（复用） | 无（视觉已真机确认；行内容/标识保留） |
| T36 | **[SUPERSEDED by T43 — 1.5s 等待口径仅历史；判据见 v3-M8-15 T43]** 导入本地音乐直达系统选择器（无中间页） | 完成（被 T43 推翻等待） | DownloadsScreen / ImportSheet / LocalLibraryModel / DocumentPickerLive / DownloadsUITests | G36 R15/T36（最终锚点+红例）；CI UI #41 24/0 + UI #42；r22 真机菜单/空态直达选择器、取消回下载页、选文件后选择器退场才出 ImportSheet、追加选择、关闭（`device/final-r22-t36-*`）；UI #39 暴露 SwiftUI Menu action 直接 present 被菜单退场吞掉；r20 的 host/presentingViewController 重试方案破坏空态 CTA 且菜单用例丢连接（UI #40 24/2）已回退；最终 `pickAudioFiles` 先等高于 normal 层的可见临时窗口消失（`TimeBudget.pickerOverlayDismissTimeout=1.5s`/`pickerOverlayDismissPoll=30ms`）再按原路径 present | 真实可用音频成功导入未真机走（库为空且不动用户数据；Core/UI 覆盖）；菜单路径最多等 1.5s（实测约 2.0s 弹出） |
| T37 | 酷我双重转义歌手分隔符统一为 `/` | 完成 | ArtistText / ArtistTextTests / SearchParsingTests | Core 1797/0（2/4 层反斜杠、代理对、真实夹具 林俊杰/周杰伦）；G36 R15/T37；r19 真机酷我多歌手行单 `/`（刘嘉佳/梅小琴、雨宗林/杨蔓、周杰伦/费玉清/许…、宋祖英/周杰伦）；r19→r22 代码未变（复用） | 历史脏数据不回溯 |
| T38 | 知识库本体每轮固定判定门与汇报规则 | 完成 | AGENTS.md / docs/knowledge/README.md / KB-0007 / HANDOFF 模板 / index.json / kb_lib / G37 | `python tools/dev/kb.py check` 29 张通过；G36/G37 红绿考试；全闸 66/66；CI verify-fast #46 gates 66/66 | 需持续按老板反馈迭代标准 |
| T39 | M8-14 最终交付收尾（非用户新需求） | 完成 | evidence/v3-M8-14/**、CHANGELOG、plan、HANDOFF、KB | UI #42 与 IPA #22 日志归档（IPA #21 日志保留作历史）；manifest 全 r22 口径（criteria 24/24 OK、pending_fields 空、files 指纹一致）；文档去占位符；独立裁判第 1 轮 FAIL 3 项已修（r22 安装 04:37:32、T39 RUN=IPA #22、夹具反斜杠 4 个）→ 第 2 轮 **PASS（0 MUST_FIX）**；docs/evidence-only 提交 + push | 工作区历史未跟踪文件多，禁止 `git add -A` |

## 3 验收判据（用户可观察）

1. T34：点「显示更多」后 **10s 内任何情况下都不出现“刚才没取到，点重试”/重试按钮**；瞬态失败在窗口内自动重试（503/timeout 最多 3 次），成功立即追加；满 10s 仍失败才显示失败+重试；403/429/cancelled 只尝试 1 次。10s 是否合理：合理（理由见需求文档）。
2. T35：多歌手选择弹层全宽贴底（只留上圆角 24pt、底部无留白），底色 0.97 不透明；背景播放按钮不透出；点击遮罩仍可关闭；行内容/标识保留。
3. T36：点菜单/空态「导入本地音乐」**直接出现系统选择器**，不再先看到导入页；选中后显示进度/结果；取消留在下载页；页内追加选择可用；失败有文案；同一 `LocalLibraryModel` 状态机驱动。
4. T37：酷我搜索双歌手显示 `林俊杰/周杰伦`（与其它源一致 `/`），不出现 `\/`、`∨`、残留 `\`、`//`；真实夹具断言通过。
5. T38：每一轮都走 KB 判定门；本轮结论 `KB 本轮：已更新 KB-0007、KB-0024、KB-0026、KB-0028、KB-0029`；KB-0007 记录规则迭代机制；`kb.py check` 通过。

## 4 状态行 / 本轮 KB

- 2026-12-27 01:56：接单并完成历史查重；4 项代码 + KB 判定门初版落码。定向 Core 37/0；完整 Core **1795/0**；33 闸 + 33 考 **66/66**；G36 红绿考试通过。
- 2026-12-27 02:04：候选提交 `ca6884fd`（2.5.11 (14)）；CI verify-fast #42（run `51986386484`，head `ca6884fd`）**success**：gates 66/66、logic 1795/0、adapters 37/0；`evidence/v3-M8-14/ci/verify-fast-m814-*`。
- 2026-12-27 02:04（之后）：把“KB 每轮固定判定门”本身纳入 G37（README §0f/AGENTS 0-C 锚点 + 4 条红例），`g37_knowledge_base_test.py` 全过；这属于测试/闸-only 增量，待随收尾 docs 提交并重跑最终 verify-fast。
- 2026-12-27 02:17：最终候选 `1e533cbd`（审查修正：ArtistDetailModel/DiscoverListPhase 迁 JZDomain + 注入 sleeper 窗口测试；DocumentPickerLive 等 dismiss 完成再 `.picked`；G36/G37 加固）。本地 Core **1797/0**、适配器 **37/0**、33 闸+33 考 **66/66**、KB 29 张通过。
- 2026-12-27 02:20–02:37：CI verify-fast **#43 / run `51988955041`**（head `1e533cbd`）success：gates 66/66、logic 1797/0、adapters 37/0；IPA **#19 / run `51988974920`** success → **r19 当时候选包** `JZ-Music-v2.5.11-1e533cb-r19-ios-unsigned.ipa`（6,833,398 B，sha256 `51205e5d…`，本地 audit 16/16）；本地清理后重跑 33 闸+33 考 66/66（`evidence/v3-M8-14/local/local-gates.log`）。
- 2026-12-27 02:37–02:53：r19 真机安装（02:37:50 `Installation succeed`）并完成 T34/T35/T36/T37 定向取证（`evidence/v3-M8-14/device/README.md`）：T34 离线受控 0.5s/8.6s 仅转圈→10.1s 失败文案→手动重试恢复；T35 弹层全宽贴底 0.97；T36 菜单/空态直达选择器+取消回页+选中后 ImportSheet+追加选择；T37 酷我多歌手行单 `/`。**下载库数据异常（先于本轮，01:19:58 清空；backup 690 文件仍在）已登记 residual，未动用户数据。**
- 2026-12-27 03:17：UI targeted **#39 / run `51988965470`**（head `1e533cbd`，r19 候选）completed failure：24 tests / 2 failures = `DownloadsUITests.testMoreMenuImportOpensImportSheetAndLegacyEntriesAreAbsent`（菜单入口点导入后选择器没出现：SwiftUI Menu action 里直接 present 被菜单退场忽略）与 `SystemSurfaceUITests.testRecognizeIntentStartsListening`（隐藏 Tab `search.entry` isHittable；相关 Shell/Recognize/Discover 代码自 `de729c31` 起未改，属测试偶发）。日志 `ci/ui-targeted-m814-final-*`。
- 2026-12-27 03:19：修复提交 **`382823a1`**（r20）：`DocumentPickerLive` 只从主窗口（`windowLevel == .normal`）取宿主、以 `presentingViewController != nil` 判挂上、未挂上在菜单退场后有限次重试（`presentTriesLeft`/`busyTriesLeft`，每次重取 `topViewController`）；G36 R15/T36 加锚点+红例；KB-0026 追加菜单退场竞态口径。push 后 dispatch verify-fast / IPA / UI #40。
- 2026-12-27 03:24–03:35：verify-fast **#44 / run `51996732046`**（head `382823a1`）success（gates 66/66、logic 1797/0、adapters 37/0）；IPA **#20 / run `51996736006`** success → r20 候选包 `JZ-Music-v2.5.11-382823a-r20-ios-unsigned.ipa`（6,833,966 B，sha256 `5538af25…`，audit 16/16；后被 r22 取代）；r20 03:34:52 真机安装成功并重验 T36（菜单/空态直达选择器、取消回页、选中后 ImportSheet、追加选择、关闭；`device/final-r20-t36-*`）；r19→r20 产品 diff 仅 `DocumentPickerLive.swift`。
- 2026-12-27 03:35–04:02：UI targeted **#40 / run `51996740227`**（head `382823a1`，scope DownloadsUITests SystemSurfaceUITests SearchFocusUITests）= 24 tests / 2 failures：`DownloadsUITests.testEmptyDownloadsShowsImportCallToAction`（空态 CTA 没有直接弹选择器）与 `testMoreMenuImportOpensImportSheetAndLegacyEntriesAreAbsent`（Lost connection to the application）；r20 的 host/presentingViewController 重试方案在模拟器把空态 CTA 也弄失败，**已回退**（教训写入 KB-0026）。
- 2026-12-27 04:05–04:20：**`93df9db9`（r21）** 改为 `DocumentPickerLive.pickAudioFiles()` 先等高于 `normal` 层的可见临时窗口消失再按原路径 present；G36 R15/T36 换最终锚点（`windowLevel > .normal`、`func waitForTransientOverlaysToDismiss() async`、`await Self.waitForTransientOverlaysToDismiss()`）+ 红例；UI targeted **#41 / run `52002600899`**（head `93df9db9`）= 24 tests / 0 failures / `TEST SUCCEEDED`；verify-fast **#45 / run `52002590796`** failure = **G01 内联数字**（1500ms/30ms 写在 `DocumentPickerLive`）。
- 2026-12-27 04:25–04:37：**`52782929`（r22 最终）** 把 `1500ms`/`30ms` 移入 `TimeBudget.pickerOverlayDismissTimeout` / `TimeBudget.pickerOverlayDismissPoll`（值不变，行为同 r21）；verify-fast **#46 / run `52004055423`** success（gates 66/66、logic 1797/0、adapters 37/0）；IPA **#22 / run `52004058656`** success → **r22 最终包** `JZ-Music-v2.5.11-5278292-r22-ios-unsigned.ipa`（6,837,573 B，sha256 `fbc772e2…`，audit 16/16）；r22 04:37:32 安装成功并重验 T36（菜单/空态直达选择器、取消回页、选中后 ImportSheet、追加选择、关闭；`device/final-r22-t36-*`）；r19→r22 产品 diff 仅 `Time.swift`（新增常量）+ `DocumentPickerLive.swift`。r21/r20 历史包与证据保留。
- 2026-12-27 05:52：UI targeted **#42 / run `52008312892`**（head `52782929`，scope DownloadsUITests SystemSurfaceUITests SearchFocusUITests）= **24 tests / 0 failures / `TEST SUCCEEDED`**（DownloadsUITests 11/0、SearchFocusUITests 5/0、SystemSurfaceUITests 8/0；日志 `evidence/v3-M8-14/ci/ui-targeted-m814-final4-*`）；证据包 README/manifest/独立裁判见 `evidence/v3-M8-14/`。
- 2026-12-27 05:59：独立裁判第 1 轮 **FAIL**（3 项 MUST_FIX 均为文档事实错误：plan 安装时间 04:37:29→04:37:32；T39 最终 RUN 写成 IPA #21→#22；真实夹具反斜杠 8→4；产品/CI/真机/KB 核心证据全部通过）。已修复并重建 manifest；判决与报告见 `evidence/v3-M8-14/judge/verdict-round1.json`、`judge-m8-14-round1.md`（历史保留）。
- 2026-12-27 06:03：独立裁判第 2 轮 **PASS（0 MUST_FIX，2026-12-27T06:03:15+08:00）**：第 1 轮 3 项 MUST_FIX 逐项复核已修；T34–T38 产品行为/代码/测试/CI/真机/KB 结论一致；manifest 重建为 criteria 24/24 OK、pending_fields 空、files 指纹一致；最终判决 `evidence/v3-M8-14/judge/verdict.json`（round 2 final PASS），报告 `judge-m8-14-round2.md`；docs/evidence-only 提交 + push。
- **KB 本轮：已更新 KB-0007（每轮固定判定门+规则迭代）、KB-0024（10s 恢复窗口/429 只延迟不重试 + ArtistDetailModelTests/迁 Domain）、KB-0026（T36 覆盖 T31 autoPick + DocumentPickerLive 等退场完成 + 等临时窗口退场最终修法 + r20 无效尝试）、KB-0028（T35 弹层贴底/0.97 + frame(maxWidth:.infinity)）、KB-0029（T37 双重转义 V 形根因）**。
- 交付状态：最终包 **r22（2.5.11 (14)，`52782929`）**；r21（`93df9db9`）、r20（`382823a1`）、r19（`1e533cbd`）与 r18（`ca6884fd`）为历史候选；独立裁判第 2 轮 **PASS（0 MUST_FIX）**，manifest criteria 24/24 OK、pending_fields 空；最终证据与判决见 `evidence/v3-M8-14/`。
