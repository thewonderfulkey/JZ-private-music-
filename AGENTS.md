# Private_music · 项目规则（每个会话开场先读这一份）

> 工作流总入口：读 skill `private-music-dev-loop`（需求澄清 → 需求/架构/原型 → 小批实现 → 快内环 → 一次外环 → 交付 → 反馈迭代；土豆姐五件套增量执行）。
> 细则：`jz-dev-workflow`（判据→证据包→裁判）、`jz-ipa-bugfix`（读群→根因→出包→真机）、`jz-simulator-verify`（土豆姐五件套明细）。全局规矩见 `~/.dsh/AGENTS.md`。

## 0-A 最高优先级：上下文折叠前必须交接并新开 Private_music 工作区会话（老板 2026-12-24 追加）

- **触发**：看到上下文压缩/折叠提示，或本轮上下文已用约 >80%、判断撑不完本轮时，立即停下手头新增工作，不做“再补一点”的硬撑。
- **动作 1**：覆盖写 `docs/dev/HANDOFF.md`（模板 `docs/dev/HANDOFF-TEMPLATE.md`）：本轮目标/明确不做、**本轮任务台账逐项状态（不得省略未完成项）**、已完成/未完成、允许改/未动文件、分支与 HEAD、未提交改动、手机与真机状态、证据路径、新会话第一件事。
- **动作 2**：调用 `ceo_new_session(project: "Private_music", text: "【承接上一轮】先读 docs/dev/HANDOFF.md …")`，拿到 `workspaceId` 后确认新会话在 **Private_music 工作区分组**里。
- 不允许开在未分组或其它项目；不得用 `cwd` 兜底、不得手改 `workspace.json`、不得为此重启桌面端。找不到工作区就停下告诉老板。
- 交接后本轮只收尾，不再开新工作；新会话读交接单后继续。**没做交接就继续硬撑，算流程未完成。**
- **断干净旧会话（2026-12-24 追加）**：交接顺序 = 先 `get_goal`，若本会话 goal 为 `active` 就 `update_goal` 设 `pause` 并确认 `phase=paused`（**不许用 `complete` 冒充完成；交接时不在旧会话新建 goal**）→ 写 HANDOFF（注明旧 goal 状态）→ `ceo_new_session` → 旧会话只发**最后一条收尾消息**，不再调工具、不再回“继续执行目标”轮次。工具若因权限拒绝 pause，收尾时明确请老板点“暂停目标”。承接会话先确认旧会话已停，同一任务只允许一个活跃会话，禁止双会话并行改同一工作区。
- 细则：`~/.dsh/skills/private-music-dev-loop/SKILL.md` 顶部最高优先级 + §13。

## 0-B 遇到问题先查历史同型（老板 2026-12-24 追加）

- 定位根因/提方案前，必须先用本会话 grep 工具或 PowerShell `Select-String` 查 `CHANGELOG.md`、`docs/dev/SESSION-LESSONS.md`、`docs/dev/v3-*-plan.md`、`docs/dev/HANDOFF.md`、`docs/requirements/`、`docs/ios/`、`evidence/` 和旧线 `ios/`；并用 `git log --all --oneline -S "<关键词>"` / `--grep`。
- 查完必须先归类：**旧问题复发 / 同类变体 / 新问题**，写清旧版本/日期/证据/旧修复/旧闸；新问题列出相似旧问题与差异。
- 旧问题复发先查上次为什么没闸住，先补闸/结构约束再修；把结论写进本轮计划、交接或回复，查无也要写已查范围。
- 细则：`~/.dsh/skills/private-music-dev-loop/SKILL.md` §0-B。

## 0-C 知识库本体（最高优先级，老板 2026-12-25 23:31 立）：发现问题就记“路径”，绝不重踩

**一句话**：每次发现/解决一个值得复用的根因、口径变更、有效修法或验证方法，**同一轮**把它写进仓库里的知识库本体（`docs/knowledge/`）——不依赖 DSH、不依赖某个模型，换成别的模型/别的 harness 也能直接读、直接查、直接防再犯。

- **真源在仓库**：`docs/knowledge/README.md`（规则）、`index.json`（唯一清单）、`paths/KB-XXXX-*.md`（路径卡）、`templates/PATH-CARD.md`（模板）。DSH 的 `handoff_library` 插件只是镜像（`action="note"` 记要点），**不是**真源；skills 只是流程提示，也**不能**替代本知识库。
- **开工前必查**（与 0-B 历史查重并列，先查 KB 再查历史）：`python tools/dev/kb.py search <症状/模块关键词>`；命中先 `python tools/dev/kb.py show KB-XXXX` 读卡，再按 0-B 查 CHANGELOG/SESSION-LESSONS/旧线/git。**不得先动手再找理由**。
- **发现即写（每次，硬规则）**：非显然根因（平台/框架/容器差异/状态竞态/数据口径）、口径变更（追加/澄清）、有效修法、可复用验证方法、旧卡被推翻 → 新增或更新 `docs/knowledge/paths/KB-XXXX-*.md` 并在 `index.json` 登记。卡片必须含五个章节：`## 现象`（用户可观察）、`## 取证`（怎么确认为真+证据路径）、`## 根因`、`## 有效解法`、`## 防再犯`（G编号/单测/结构约束）；建议补 `## 无效/错误尝试`、`## 检索提示`。不写流水账；**纯文档/版本号/构建基础设施可不写，但必须在本轮 plan 写「KB 无新增（原因）」**（不沉默跳过）。
- **触发条件（老板 2026-12-26 授权执行 Agent 自行判断；满足任一即同轮写/更新卡）**：① 非显然根因（平台/框架行为、容器/时序竞态、数据口径、服务端截断/分页、原以为 A 实际 B）；② 口径变更（追加/澄清/收窄/删入口/文案单位/排序规则）；③ 可复用有效修法或验证方法（逐帧/复现/测试写法）；④ 旧卡被推翻/过时（标 superseded 或补小节）；⑤ 同一问题第二次出现（补闸+写卡）；⑥ 新增或修改结构约束/闸/唯一引擎；⑦ 跨会话/跨模型的高价值经验遇到即补。
- **免更新清单（满足任一 → 不新增卡；在 plan/HANDOFF 写「KB 无新增（原因）」，不得沉默跳过）**：① 纯文档/版本号/证据索引/提交整理/CI 重跑等不改变行为/口径/验证方法；② 一次性环境故障（网络抖动、runner 慢、证书/链接过期、服务端维护）无复用价值；③ 现有卡片已完整覆盖且本轮无新口径/新证据（最多在原卡补证据链接，并在 plan 写复用哪张）；④ 未验证的猜测/推断（缺实测字节/截图/日志）——先等证据，不把猜测固化成知识；⑤ 试验失败已回退且无可复用教训（有教育意义时可并入旧卡「无效/错误尝试」）；⑥ 逐条改动的流水账（写 CHANGELOG/plan，不写 KB）。
- **判断权与否定**：执行 Agent 有判断权——若认为当下不该新增/更新，可拒绝并在回复/plan 写清理由（现有卡已覆盖 / 属一次性噪声 / 证据不足等），不得硬写凑数；但必须明说不沉默，老板或独立裁判可推翻。
- **流程位置（时机）**：开工先查（`kb.py search` → 读命中卡 → 写进 plan §0 历史查重）；证据确认根因/口径的那一刻立刻写/更新卡（同轮，不攒到最后）；内环收尾 `kb.py check` + plan/HANDOFF 写本轮 KB 编号或「KB 无新增（原因）」；产品候选冻结后 KB 只允许 docs-only 提交（不阻塞产品包）；交接时 HANDOFF §5b 写清本轮 KB 与未完成 KB 项；独立裁判把「本轮新根因/口径变更未入库、或沉默跳过」算 MUST_FIX。
- **迭代不重写**：口径追加在原卡补小节；被推翻标 `status=superseded` + 写替代关系，**不删历史**；编号不复用。
- **校验与闸**：`python tools/dev/kb.py check`（唯一校验 `tools/dev/kb_lib.py`，与 G37 共用）必须通过；G37「知识库本体契约」是 33 道闸之一（含红/绿考试）：index/字段/枚举/唯一 id/索引↔卡片双向一致/五章节/`AGENTS.md` 引用/README 命令。
- **交接/交付/裁判**：`docs/dev/HANDOFF.md`、`docs/dev/v3-M*-plan.md` 写本轮新增/更新的 KB 编号；`docs/dev/HANDOFF-TEMPLATE.md` 有「本轮 KB」栏；独立裁判把「本轮新根因/口径变更未入库」算 **MUST_FIX**。
- **什么算有价值**：改变原假设的、平台/框架行为（如 KB-0001 SwiftUI List 内 `withAnimation` 不驱动 `scaleEffect`）、改了口径的（KB-0002 歌词白底）、可复用的验证方法（KB-0006 真机逐帧量测）、有效修法（KB-0003/0004/0005）以及本流程本身（KB-0007）。
- **跨会话知识也要导入（老板 2026-12-25 深夜追加）**：不只记本轮新发现——从 `CHANGELOG.md`、`docs/dev/v3-M*-plan.md`、`evidence/v3-M8-*/`、`docs/dev/SESSION-LESSONS.md`、`tools/gates/README.md`、历史会话里整理出的高价值经验，也整理成路径卡入库（当前已导入 KB-0008～KB-0021：一套引擎、seek 单一真源、行统一、本地歌词、C 方案导入、网易分页、纸色令牌、Intel UI 时序、overlay GeometryReader、交付口径、旧能力迁移、真机证据口径、闸体系、数据单一真源）；导入条目在 `index.json` 带 `source`。**遇到旧坑没有对应卡 → 当场补一张**（遇到即补，越用越全）；同类合并、被推翻标 `superseded`、不复制流水账。
- 细则：`docs/knowledge/README.md`；skill `private-music-dev-loop` 顶部 §0-C。

## 0 硬规则：每个对话开场必须交代「本轮目标」（老板 2026-12-14 立）

一个对话做不完整个项目。每次对话的**第一条正式回复**必须先写这三行，让老板知道这次在推进哪一段：

```
本轮目标：M5 片 3（导入/写回）——FR-LIB-001~008 + FR-DATA-004 存储自检
本轮不做：M5 片 4（设置页）、M6 发现页、歌单导入（IMP 系列）
下一轮：M5 片 4（设置页 11 组）→ 之后 M6
```

- 目标变了（例如老板中途换优先级）→ 第一句写「⚠ 本轮目标变更：从 X 改为 Y」。
- 收尾汇报第一段（结论）里再重复一次本轮目标与完成度（哪几条判据过了 / 哪几条没做）。
- 交接时（会话要断）把「停在哪、下一轮从哪继续」写进 `docs/dev/v3-M*-plan.md` 的状态行。

## 1 里程碑地图（判断这次对话属于哪一段）

| 里程碑 | 内容 | 状态 | 计划文档 |
|---|---|---|---|
| M0 骨架 | 3 包 7 target、CI 四 job、闸框架 | PASS | — |
| M1 数据地基 | FileStore/Settings/Migration/LegacyLayout | PASS | `docs/dev/v3-M1-plan.md`（历史） |
| M2 身份+搜索 | IdentityEngine、4 家适配器、搜索页 | PASS | — |
| M3 取流+播放 | StreamVerifier、播放 reducer、系统面 | PASS | — |
| M4 歌词+播放页 | 六源歌词、播放页 9 面板 | PASS | `docs/dev/v3-M4-plan.md` |
| **M5 收藏+下载+导入** | 4 片：片1 收藏 PASS / 片2 下载 PASS / **片3 导入写回（当前）** / 片4 设置页 | 进行中 | `docs/dev/v3-M5-plan.md` |
| M6 发现页 | DiscoverFeedEngine、10 模块、每日缓存 | 未开始 | — |
| M7 识曲+心动+助眠 | RecognizeEngine、HeartbeatEngine、SleepEngine | 未开始 | — |
| M8 iPad+系统面+多人 | PadShell、Widget、Intents、车载、导出诊断 | 未开始 | — |
| M9 迁移实跑+真机矩阵+V1 验收 | 真机迁移、G-1~G-12、裁判 | 未开始 | — |

## 2 文档坐标（改行为前先看唯一源）

- 需求（行为唯一源）：`docs/requirements/2026-12-12-iOS重写-需求文档.md`；追溯表 `docs/requirements/FR-TRACE.md`
- 架构（结构唯一源）：`docs/design/2026-12-13-架构设计/iOS重写-架构设计.md`
- 计划（每片判据与状态）：`docs/dev/v3-M5-plan.md`（当前）；历史 M4 计划
- 历史教训：`docs/dev/SESSION-LESSONS.md`（`python tools/dev/session_digest.py` 刷新）
- **知识库本体（跨模型长期记忆，唯一真源）**：`docs/knowledge/README.md` + `index.json` + `paths/KB-*.md`；查：`python tools/dev/kb.py search <关键词>`；校验：`python tools/dev/kb.py check`（G37）
- 旧版 `ios/` 已冻结只读（CI 有旧线冻结闸），只抄交互/算法，不把旧架构带回来

## 3 每片固定仪式（从架构 §12，不许省）

1. 开工前列「允许改 / 不许动 / 影响面」三张单子；
2. **判据先写（红）→ 再实现（绿）**；
3. 跑本片判据 + 相邻面回归（共享组件波及的页面）；
4. 证据包（`evidence/`）+ 独立裁判盲审 PASS；
5. 更新 FR 追溯表 + 计划状态行。

> 内环按 `private-music-dev-loop` 只跑「改动影响的 + 未验收的」；上面的判据、证据包、裁判是最终交付门，不要求每轮全量重跑。

交付口径：**所有必须项在当前依赖指纹上有 PASS + 裁判 PASS 就算交付完毕**（按验收台账，不要求每轮重跑整表），不列待办、不要老板实机验证、不写教学卡。
