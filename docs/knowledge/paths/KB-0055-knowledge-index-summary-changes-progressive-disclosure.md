# KB-0055 · 知识库图书馆索引：summary + changes 先读摘要再展开全文（渐进式披露）

- **类型**：process
- **领域**：知识库 / 索引 / 渐进式披露 / 流程
- **关键词**：图书馆索引, 渐进式披露, progressive disclosure, summary, changes, 修改记录, 摘要, 更新时间, kb.py list, kb.py search, 先读摘要, token, G37
- **状态**：active
- **首次发现**：2026-12-31（老板指示，按建议落地）
- **关联**：`docs/knowledge/index.json`、`docs/knowledge/README.md`、`tools/dev/kb.py`、`tools/dev/kb_lib.py`、`tools/gates/g37_knowledge_base.py`、`tools/gates/g37_knowledge_base_test.py`；KB-0007（知识库迭代）；T100

## 现象（用户可观察）

- 老板 2026-12-31 提出：知识库要像图书馆索引一样，每条知识先给摘要，摘要可包含时间、总结、修改记录；使用 skill 或其他知识库时先读摘要，快速判断要不要继续读全文。这是**渐进式披露**，目的是省 token、提高判断效率，并且每次适当的时候更新。
- 现状评估：`docs/knowledge/index.json` 已有机器可读索引，`kb.py list/search/show` 已有“先定位再读全文”；但条目没有独立 `summary`，没有结构化 `changes`（修改记录），`kb.py list/search` 也不显示更新时间。只靠很长的 `title` 和打开卡片才能判断是否相关。

## 取证

- 旧索引字段：`id/title/type/areas/keywords/status/card/created/updated/links`（部分有 `source`）；`title` 实际上兼作一句话摘要，但无单独摘要和变更明细。
- 旧 CLI：`kb.py list` 只打印 `id/status/type/title` + `areas/card`；`search` 只给命中标题/关键词/路径；`show` 打印元数据后直接输出全文。
- 对照：DSH skill catalog 用 frontmatter `description` 做摘要，匹配后才加载 `SKILL.md`；`handoff_library` 用会话卡的 summary/topics/files/decisions + 逐轮提纲 + 原文读取。两者都是摘要优先。
- 本轮已落地：`index.json` 全量补 `summary` 与 `changes`；`kb_lib.py` 校验必填；`kb.py list/search/show` 先显示摘要与更新时间/修改记录；G37 考试新增红例；新增本卡 KB-0055。

## 根因

- 知识库只有“路径卡全文 + 粗索引”，没有“这条知识是什么/何时更新/最近改了什么”的独立摘要层；使用方必须先打开卡片或依赖记忆，才能判断是否相关。
- 只靠 `title` 当摘要时，标题太长或混有修法细节；没有 `changes` 则无法从索引看出知识何时、因何更新。
- 没有把“先读摘要”做成显式字段和检查时，容易退化为“先读全文再判断”，浪费 token，也不利于跨模型/跨会话快速定位。

## 有效解法（现在怎么做）

1. **索引条目必填**：`summary`（1–2 句：这是什么/解决什么/什么时候该看）与 `changes`（`[{"date":"YYYY-MM-DD","note":"..."}]`，非空，按日期升序，最新日期与 `updated` 一致）。
2. **先摘要后全文**：`python tools/dev/kb.py list` / `search` 先显示 `summary` 与 `updated`（及命中关键词/最近变更）；只有确认相关才 `show <ID>` 读全文；`show` 也会先打印摘要/最近变更/评分元数据，再给卡片正文。
3. **更新纪律**：卡片每次实质变更 → 在 `index.json` 的 `changes` 追加 `{date, note}` 并更新 `updated`（最新 change 日期 = updated）；至少把改了什么写清楚。新卡强制带 `summary` 和至少一条初始 `changes`。
4. **旧卡回填**：本轮给全部旧卡补 `summary`；`changes` 由卡片正文已有的「追加/变更/补充」标题中提取日期与一句记录，无历史明细的补“初始建卡/最近内容更新（历史明细见正文）”，不编造未记录细节。
5. **单一索引**：只维护 `docs/knowledge/index.json`；不新建第二套摘要索引，不复制 skill 目录（DSH 已用 `description` 做摘要，按需加载全文）。`handoff_library` 只是会话记忆镜像，不替代仓库索引。
6. **校验与闸**：`kb_lib.validate` 把 `summary` / `changes` 纳入必填并检查日期/note/最新日期与 `updated` 一致；G37 闸与考试覆盖缺字段/空字段/坏日期/日期不一致红例。

## 防再犯（闸 / 结构约束）

- `tools/dev/kb_lib.py`：`REQUIRED_FIELDS` 含 `summary`、`changes`；校验非空、日期格式、note 非空、changes 日期升序、最新 change 日期 == `updated`。
- G37（`tools/gates/g37_knowledge_base.py`）+ 考试（`g37_knowledge_base_test.py`）红例：缺 summary / summary 空 / 缺 changes / changes 空 / changes 缺 note / 坏日期 / 最新日期与 updated 不一致 / 日期乱序。
- `docs/knowledge/README.md` §2 写明字段与“先摘要后全文”；`AGENTS.md` §0-C 写明新卡与更新纪律。
- 不再接受“只写 title、不写 summary/changes”的新卡；旧卡回填一次，之后按更新纪律追加。

## 无效/错误尝试

- 另建一份独立的 `summary-index.json`：会形成第二个真值源；必须扩展现有 `index.json`。
- 只把 title 复制成 summary：没有增加判断信息，浪费字段；summary 要独立写“这是什么/何时看”。
- 自动补一段空泛“本卡介绍…”：没有信息量；旧卡回填只从真实标题/变更段落提取，没记录就诚实写“历史明细见正文”。
- 不更新 changes 只改 updated：时间有了但不知道为什么；校验会拦。
- 为 skill 再复制一套索引到仓库：DSH catalog 的 description 已是摘要层；重复会漂移。

## 检索提示

- 「摘要 / summary / 修改记录 / changes / 图书馆索引 / 渐进式披露 / 先读摘要 / kb.py list / kb.py search / 索引更新」→ 先看这张。
- 相关：KB-0007（知识库本体迭代）、KB-0053（汇报门）、KB-0054（敢否定门）、T100。
