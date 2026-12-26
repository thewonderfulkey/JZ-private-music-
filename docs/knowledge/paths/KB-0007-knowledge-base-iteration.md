# KB-0007 · 知识库本体迭代流程：每次发现值得复用的根因就落一张路径卡（跨模型、脱离 DSH 也能用）

- **类型**：process
- **领域**：流程 / 知识库 / 交付 / 裁判
- **关键词**：知识库, 本体, 路径卡, 经验, 教训, 迭代, 记录, 沉淀, 换模型, harness, AGENTS.md 0-C, kb.py, G37, handoff_library, HANDOFF, 防再犯, 用户级 harness
- **状态**：active
- **首次发现**：2026-12-25
- **关联**：`docs/knowledge/README.md`、`docs/knowledge/index.json`、`docs/knowledge/templates/PATH-CARD.md`；`tools/dev/kb.py`、`tools/dev/kb_lib.py`；`tools/gates/g37_knowledge_base.py` + `g37_knowledge_base_test.py`；`AGENTS.md` §0-C；`docs/dev/HANDOFF-TEMPLATE.md`；skill `private-music-dev-loop`

## 现象（老板 2026-12-25 23:31 的要求）

- 每次发现一个问题并解决后，要记录有价值的“路径”（现象/取证/根因/有效解法/防再犯），形成**用户级 harness/知识库**；不只是 skills；即使之后脱离 DeepSeek Harness 接入别的模型，也不用再犯同样的错、不用在已解决的问题上重新乱试/错误迭代浪费时间和 token。要求优先级很高，“绝对不能忘”。

## 取证（怎么确认知识库真的在起作用）

- 仓库里可查：`docs/knowledge/index.json` + `paths/KB-*.md`；`python tools/dev/kb.py search <关键词>` 能命中；`python tools/dev/kb.py check` 与 G37 契约闸全绿；`AGENTS.md` §0-C 把“先查/必写”钉在会话开场规则里；HANDOFF/plan 每轮写 KB 编号；独立裁判核对新根因是否入库。
- 本轮首批入库 7 张卡（KB-0001 List 亮带 / KB-0002 歌词白底口径 / KB-0003 键盘外收键盘 / KB-0004 歌手搜索口径 / KB-0005 下载筛选索引 / KB-0006 真机动画逐帧取证 / KB-0007 本流程）。
- **跨会话知识导入（老板 2026-12-25 深夜追加）**：从历史会话/CHANGELOG/v3-M*-plan/evidence/SESSION-LESSONS/闸 README 整理 14 张跨会话路径卡（KB-0008～KB-0021：一套引擎、seek 单一真源、行统一、本地歌词、C 方案导入、网易分页、纸色令牌、Intel UI 时序、overlay GeometryReader、交付口径、旧能力迁移、真机证据口径、闸体系、数据单一真源），`index.json` 条目带 `source`；以后遇到旧坑没有卡就当场补卡（遇到即补，越用越全）。

## 根因（为什么以前记不住）

- 经验只留在某次会话的上下文 / 摘要 / 某个 DSH 插件里：换会话就丢、换模型/换 harness 更用不了；skill 只是流程提示，不是可检索的事实库；只写规则不写“为什么/怎么验证”，下一个人还是会重走错误路径。
- 所以需要：**仓库内的结构化路径卡 + 机器可读索引 + 零依赖检索 CLI + 可执行契约闸 + 每轮流程钩子（AGENTS.md/skill/HANDOFF/裁判）**，五件一起才算“忘不了”。

## 有效解法（现在怎么做）

1. **真源**：`docs/knowledge/`（README 规则、`index.json` 唯一清单、`templates/PATH-CARD.md` 模板、`paths/KB-XXXX-*.md` 路径卡）。DSH `handoff_library` 只是镜像（`action="note"` 记同主题要点），换模型/脱离 DSH 不影响仓库本体。
2. **开工前查**（与 AGENTS.md §0-B 历史查重并列）：`python tools/dev/kb.py search <症状关键词>`；命中先读卡再动手；再查 CHANGELOG/SESSION-LESSONS/旧线/ git 历史。
3. **发现即写（硬规则）**：非显然根因 / 口径变更 / 有效修法 / 可复用验证方法 / 旧卡被推翻 → 同一轮新增或更新路径卡 + 在 index 登记（必填字段 + 五个必填章节：现象/取证/根因/有效解法/防再犯；可选无效尝试/检索提示）。不写流水账；纯版本/纯文档/纯基础设施可不写，在 plan 里写「KB 本轮：未更新（原因）」。
4. **校验**：`tools/dev/kb_lib.py` 唯一校验实现（`tools/dev/kb.py check` 与 G37 闸共用）；G37 检查 index 合法性/字段/枚举/唯一 id/目录双向一致/五章节/`AGENTS.md` 引用/README 提到工具；G37 考试含红/绿变异。
5. **流程钩子**：`AGENTS.md` §0-C（会话开场必读）；skill `private-music-dev-loop` 顶部引用；`docs/dev/HANDOFF-TEMPLATE.md` 增加「本轮 KB 新增/更新」；plan 任务表写 KB 编号；独立裁判把「本轮新根因未入库」算 MUST_FIX。
6. **迭代而非重写**：口径追加在原卡补小节；被推翻标 `superseded` + 替代关系，不删历史；编号不复用。

## 追加：触发条件 / 免更新清单 / 流程位置（2026-12-26 老板授权执行 Agent 自行判断）

老板 2026-12-26 指示：知识库迭代是**优先级很高**的事，要放进流程里，触发条件由执行 Agent 自行判断；但也要判断什么时候**不用**更新——若不建议现在做，可以否定老板的观点并说明原因。

**触发（满足任一 → 同轮写/更新卡）**：① 非显然根因（平台/框架行为、容器/时序竞态、数据口径、服务端截断/分页、“原以为 A 实际 B”）；② 口径变更（追加/澄清/收窄/删入口/文案单位/排序规则）；③ 可复用修法或验证方法；④ 旧卡被推翻/过时；⑤ 同一问题第二次出现；⑥ 新增/修改结构约束/闸/唯一引擎；⑦ 跨会话/跨模型高价值经验。

**免更新（满足任一 → 不新增卡；在 plan/HANDOFF 写「KB 本轮：未更新（原因）」）**：① 纯文档/版本号/证据索引/提交整理/CI 重跑；② 一次性环境故障（网络抖动、runner 慢、证书/链接过期、服务端维护）；③ 现有卡已覆盖且无新口径/新证据（写「复用 KB-XXXX」）；④ 未验证的猜测（缺实测字节/截图/日志）；⑤ 试验失败已回退且无可复用教训；⑥ 流水账（写 CHANGELOG/plan）。

**流程位置**：开工查（`kb.py search` + plan §0）→ 证据确认根因/口径的那一刻同轮写 → 内环收尾 `kb.py check` + 写 KB 编号或免更新原因 → 候选冻结后只允许 docs-only 提交 → 交接 HANDOFF §5b → 裁判把「未入库/沉默跳过」算 MUST_FIX。

**否定权**：执行 Agent 判断当下不该写时，可直接否定并说明理由（现有卡够用/一次性噪声/证据不足/属流水账），不得硬写凑数，但必须明说不沉默；老板/裁判可推翻。

真源同步：`AGENTS.md` §0-C、`docs/knowledge/README.md` §0b–§0e、skill `private-music-dev-loop` §0-C、`docs/dev/HANDOFF-TEMPLATE.md` §5b。

## 追加：每轮固定判定门与规则迭代（2026-12-27 老板裁定）

老板指出：上一轮虽然写了卡，但**没有在汇报里说明本轮 KB 到底更新了没有**；以后“每一轮都应该走一遍，无非是更新和不更新的区别”。要求：

1. **每轮必走判定门**（含纯文档/版本号/构建/小修）：开工先查；收尾前对照触发/免更新清单逐条判定；最终回复必须二选一：
   - `KB 本轮：已更新 KB-XXXX（原因）`
   - `KB 本轮：未更新（原因；引用免更新条款或复用 KB-XXXX，并明说“未更新”）`
   不更新也要给原因，**不允许沉默跳过**。
2. **判定标准初版**：沿用 §0b 触发七问 + §0c 免更新六问；拿不准从宽——换一个模型会不会重踩？会就写/更新（见 README §0f）。老板授权先写初版执行。
3. **规则随反馈迭代（规则迭代记录）**：
   - 2026-12-27：老板指出“未更新没汇报”的流程缺口 → 新增每轮固定判定门（本小节 + README §0f + `AGENTS.md` §0-C + HANDOFF 模板）；本卡记录为流程口径更新（KB 本轮：已更新 KB-0007）。同日把规则锚点纳入 G37 契约（`kb_lib.py` 校验 README 必须有 §0f/二选一话术、AGENTS 必须有每轮固定判定门/KB 本轮/判定标准随反馈迭代；`g37_knowledge_base_test.py` 增 4 条红例），以后删掉规则会被闸拦下。
   - 后续若老板说“这轮这个要更新进知识库本体”而本轮判了未更新 → 当轮补写/更新路径卡；把漏判原因写进本小节「规则迭代记录」；同步修 README §0f / AGENTS §0-C；能静态检查的补 G37/其他闸；以后同类默认入库。**不争辩、不删旧判断**。
4. **执行落点**：`README §0f` 是判定流程正文；`AGENTS.md §0-C` 是开场规则；`HANDOFF-TEMPLATE §5b` 要求写判定结论；交付/裁判将“未按 §0f 汇报”视为 MUST_FIX。

## 防再犯（闸 / 结构约束）

- **闸**：G37（`tools/gates/g37_knowledge_base.py`，已注册 `run_all.py`，33 闸 + 33 考）+ 考试 `g37_knowledge_base_test.py`。红用例：缺 index / 坏 JSON / 缺字段 / 重复 id / 索引无卡 / 卡无索引 / 缺五章节 / 非法状态 / AGENTS.md 未引用知识库 / README 缺工具命令。
- **结构**：唯一校验实现 `kb_lib.py`（工具与闸共用，不造第二套）；`index.json` 是唯一清单（卡文件与索引互为校验）；`AGENTS.md` 0-C + HANDOFF 模板 + 裁判口径把“写卡”变成每次会话/每轮交付的固定动作。
- **逃逸口**：纯文档/版本/构建基础设施改动不需要新卡；任何“跳过写卡”的理由写进 plan/裁判可见处（`KB 本轮：未更新（原因）`），不沉默跳过。

## 检索提示（下次遇到什么先看这张）

- 新会话开工、接手交接、准备修复、写交付/裁判请求之前先看这张 + `docs/knowledge/README.md`。
- “这个问题好像以前修过 / 是不是老毛病 / 有没有现成方案 / 要不要重试一遍” → 先 `python tools/dev/kb.py search <关键词>`，再决定动手。
