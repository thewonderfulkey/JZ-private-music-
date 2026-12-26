# v3-M8-14 计划（2026-12-27，第三轮 4 项反馈 + 知识库每轮判定门）

> 基线：`fix/m811` @ `b8d1bc5a`（上一轮 r17 / 2.5.10 (13) 已交付；手机已装 r17）。
> 来源：老板 2026-12-27 01:36 反馈（4 项）+ 知识库流程追加；发布群截屏 01:17 / 01:18。
> 任务台账唯一真源：本文件 §2（与 HANDOFF / DSH 台账同步）。需求见 `docs/requirements/2026-12-27-第三轮反馈与KB判定门.md`。

## 0 历史查重（0-B / 0-C）

| 症状/需求 | 历史命中 | 归类 | 差异/复用 |
|---|---|---|---|
| T34 显示更多立即出现手动重试 | T25（2026-12-26，de729c31）加 2 次瞬态重试 6s×3/20s；真机 r16 单次只读探测抓到酷我 429；KB-0024 | 旧问题复发（上次只改重试次数/范围，未处理失败文案可见时机，且 429 会立刻显示） | 同一 RetryRunner；10s 恢复窗口（3s×3 < 10s），模型失败文案不早于窗口结束；403/429/cancelled 永不重试（429 只延迟显示失败，不重试） |
| T35 多歌手选择弹窗露底/丑 | T27（2026-12-26，de729c31）回旧版暗色卡；v3 仍用 `.presentationBackground(.clear)` + 悬浮圆角卡 + 0.86 黑；KB-0028 | 同类变体（旧版结构迁移不完整/新视觉口径） | 维持行高 76/最多 4 行/容器标识；改全宽贴底（上圆角 24 + 忽略底部安全区），底色 0.97 |
| T36 导入本地音乐仍有中间页 | T31（2026-12-26，de729c31）的 `ImportSheet(autoPick: true)` + 转场后自动 pick；KB-0026 | 旧问题复发（自动弹选择器≠删除中间页） | 结构改动：点击入口直接 `pickAndBeginImport()`；选中/失败后才打开 ImportSheet；模型拆清 pick / beginImport / importFiles，共用 prepare/finish 与唯一导入引擎 |
| T37 酷我歌手间出现 V 形符号 | T29（2026-12-26，de729c31/1862f1b6）唯一 ArtistText；旧测试只覆盖 `//` 和单层 `\u0026`；KB-0029 | 旧问题复发（上次漏了双重转义；未拿真实夹具断言 artistLine） | 真实夹具 ARTIST = `林俊杰\\\\\\\\u0026周杰伦`：旧解码剩 `\`，与 `/` 拼成 `\/`（V 形）；修 `escapeCode` 消费任意层反斜杠 + 真实夹具断言 |
| T38 知识库每轮判定门 | 老板 2026-12-26 授权触发/免更新清单；KB-0007；AGENTS §0-C；README §0b–§0e | 需求变更（流程口径：每轮必走 + 必须汇报 + 标准可迭代） | 初版判定门写 README §0f + AGENTS §0-C + KB-0007 规则迭代记录 + HANDOFF 模板；老板推翻未更新 → 当轮补卡并修标准 |

历史查重范围：`kb.py search`（重试/歌手/导入/分隔符）、KB-0007/0024/0026/0028/0029、CHANGELOG 顶部、`docs/dev/v3-M8-13-plan.md`、`docs/dev/SESSION-LESSONS.md`、旧线 `ios/` 搜索、git log -S 关键词、r17 IPA 主二进制（确认无 `∨` 字符串，真机根因是 `\/`）。

**KB 开工查重结论**：命中并复用 KB-0024（重试/429）、KB-0026（下载页导入入口）、KB-0028（多歌手选择卡）、KB-0029（歌手清洗），KB-0007 管流程；本轮需更新这 5 张（追加小节），无需新卡。

## 1 允许改 / 不许动 / 影响面

- **允许改**：
  - 显示更多：`JZCore/Policies/RetryPolicies.swift`、`JZCore/Time.swift`、`JZMusicUI/.../Discover/Detail/ArtistDetailModel.swift`、`JZCoreKit/Tests`；
  - 歌手弹层：`JZMusicUI/.../Player/PlayerArtistSheet.swift`、`JZUI/DesignTokens.swift`；
  - 导入：`JZMusicUI/.../Download/{DownloadsScreen,ImportSheet,LocalLibraryModel}.swift`、`UITests/DownloadsUITests.swift`；
  - 歌手清洗：`JZCore/ArtistText.swift`、`JZCoreKit/Tests`；
  - 闸/文档：`tools/gates/g36*`、`tools/dev/test_baseline.txt`、`docs/requirements/2026-12-27-*`、`docs/dev/v3-M8-14-plan.md`、`AGENTS.md`、`docs/knowledge/README.md`、`docs/knowledge/paths/KB-0007/0024/0026/0028/0029-*`、`docs/knowledge/index.json`、`docs/dev/HANDOFF*.md`、`CHANGELOG.md`、`ios-v3/App/Version.xcconfig`、`evidence/v3-M8-14/**`。
- **不许动**：旧线 `ios/`；下载状态机/存储格式/用户数据；播放器/取流/搜索/身份引擎；403/429/cancelled 永不重试；已删除的下载入口；既有标识 `player.art*`/`downloads.*`/`import.*`（除 T36 结构自然变化）。
- **影响面**：T34 改重试/加载更多（仅歌手页显示更多 + 同端点的首屏预算）；T35 仅多歌手选择弹层；T36 改导入入口/进度页（下载页菜单/空态 + ImportSheet + LocalLibraryModel）；T37 改唯一歌手清洗的转义解码（全源搜索/发现/歌单导入共用，需跑全量 Core+适配器）；T38 纯流程文档 + KB。

## 2 任务台账

| ID | 任务 | 状态 | 改动文件 | 验证/证据 | 风险 |
|---|---|---|---|---|---|
| T34 | 歌手页显示更多 10s 恢复窗口 + 失败文案不早于窗口 | 进行中（代码/G36/Core 通过；待适配器/CI） | RetryPolicies/Time/ArtistDetailModel；RetryPoliciesTests | Core 1795/0（含新增 ArtistMoreWindow 测试）；G36 R15/T34；待适配器 + CI | 429 不重试只延迟暴露；10s 窗口行为需真机/模拟器验证 |
| T35 | 多歌手选择弹层全宽贴底 + 不透明度 0.97 | 进行中（代码/G36 通过；待编译/UI） | PlayerArtistSheet / DesignTokens | G36 R15/T35；待 CI 编译 + 截图/帧证据 | SwiftUI 布局需 Xcode 编译与视觉确认 |
| T36 | 导入本地音乐直达系统选择器（无中间页） | 进行中（代码/G36 通过；待编译/UI） | DownloadsScreen / ImportSheet / LocalLibraryModel / DownloadsUITests | G36 R15/T36；待 CI 编译 + UI 导入用例 | 需确认选中后 ImportSheet 能立即显示进度/结果 |
| T37 | 酷我双重转义歌手分隔符统一为 `/` | 进行中（代码/真实夹具/Core 通过；待适配器/CI） | ArtistText / ArtistTextTests / SearchParsingTests | Core 37 条定向 + 1795/0；G36 R15/T37 | 历史脏数据不回溯；双转义层级覆盖 2/4 层 |
| T38 | 知识库本体每轮固定判定门与汇报规则 | 进行中（规则/文档已写；待 kb check） | AGENTS.md / docs/knowledge/README.md / KB-0007 / HANDOFF 模板 / index.json | `python tools/dev/kb.py check`；本轮 conclusion 见 §4 | 需持续按老板反馈迭代标准 |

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
- **KB 本轮：已更新 KB-0007（每轮固定判定门+规则迭代）、KB-0024（10s 恢复窗口/429 只延迟不重试）、KB-0026（T36 覆盖 T31 autoPick）、KB-0028（T35 弹层贴底/0.97）、KB-0029（T37 双重转义 V 形根因）**。
- 待办：适配器测试重跑 → 版本/commit/CI（编译 + UI）→ 真机/模拟器证据 → 最终包与收尾。
