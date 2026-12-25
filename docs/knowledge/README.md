# 项目知识库本体（Knowledge Base / Ontology）

> 目标：把「发现问题 → 取证 → 根因 → 有效解法 → 防再犯」沉淀成**仓库内的长期记忆**。
> 它不依赖 DeepSeek Harness、不依赖某个模型或某个插件：任何能读文件的 Coding Agent（换模型、换 harness、甚至人）按本文件与 `AGENTS.md` §0-C 就能直接检索和使用。
> DSH 的 `handoff_library` 知识库插件只是**镜像**（用 `action="note"` 记一份相同的要点）；**仓库里的 `docs/knowledge/` 是唯一真源**。

## 0 什么时候必须写（硬规则，见 `AGENTS.md` §0-C）

出现下面任意一种情况，**必须在同一轮**新增或更新一张路径卡并在 `index.json` 登记：

1. 定位到一个**非显然的根因**（尤其是平台/框架行为、容器差异、数据口径、状态机竞态）；
2. **改了口径**（需求澄清/追加，如「自动跟随歌词无白底」）；
3. 找到一套**有效解法或验证方法**（下次遇到同类问题可以直接复用，如「录屏逐帧测亮带铺宽」）；
4. 发现**旧修复/旧卡被推翻或过时**（更新旧卡，标 `superseded`，不删历史）；
5. 同一个问题**第二次出现**（更要写，并补闸）。

不写流水账：单次笔误、纯版本号 bump、纯文档/构建基础设施改动不需要卡；若本轮确实没有新根因，在 `docs/dev/v3-M*-plan.md` 写明「KB 无新增（原因）」。

## 1 开工前先查（与 AGENTS.md §0-B 历史查重并列）

```bash
python tools/dev/kb.py search 亮带 List      # 按症状/模块关键词检索（索引 + 卡片正文）
python tools/dev/kb.py list                  # 看全部路径卡
python tools/dev/kb.py show KB-0001          # 读一张卡
python tools/dev/kb.py check                 # 校验索引与卡片一致（G37 同源）
```

先看命中的卡，再去看 `CHANGELOG.md` / `SESSION-LESSONS.md` / 旧线 `ios/` / git 历史（§0-B）。**不要先动手再找理由**。

## 2 怎么写

1. 在 `docs/knowledge/paths/` 新建 `KB-XXXX-<短横线英文slug>.md`（编号递增，4 位数字）。
2. 按 `templates/PATH-CARD.md` 填写；**必须包含这五个章节**（G37 会检查）：
   - `## 现象`（用户可观察的“现在是什么”，不写方案）
   - `## 取证`（怎么确认为真：命令/录屏/逐帧/截图/日志/真机；证据路径）
   - `## 根因`（为什么；平台/框架/状态/口径的机制）
   - `## 有效解法`（现在怎么做；为什么不回退）
   - `## 防再犯`（执行闸编号 / 单测名 / 结构约束；没有闸的写清“结构性保证”）
   - 可选：`## 无效/错误尝试`、`## 检索提示`
3. 在 `docs/knowledge/index.json` 的 `entries` 里登记：`id`、`title`、`type`（`bug|rule|solution|method|process`）、`areas`、`keywords`（检索词，尽量覆盖用户会说的大白话 + 代码标识符）、`status`（`active|superseded|deprecated`）、`card`（仓库相对路径）、`created`、`updated`、`links`。
4. `python tools/dev/kb.py check` 必须通过（G37 契约闸同源，CI 的 gates job 也会跑）。
5. 有 DSH 知识库工具时，用 `handoff_library action="note"` 记一条同主题要点（镜像，不替代仓库文件）；对应任务写进 `handoff_tasks`。

## 2b 跨会话 / 跨模型知识导入（2026-12-25 老板追加）

- 不只本轮新发现：**跨会话积累的高价值经验**也要导入本知识库（KB-0008～KB-0021 即从历史会话、`CHANGELOG.md`、`docs/dev/v3-M*-plan.md`、`evidence/v3-M8-*/`、`docs/dev/SESSION-LESSONS.md`、`tools/gates/README.md` 等整理入库），让它们从“某个会话/某个插件里的记忆”变成**跨模型的仓库知识**。
- 导入卡片的 `index.json` 条目带 `source` 字段（来源文件/章节/日期/commit）；卡片里写清「历史查证」与当前是否仍有效。
- 导入时按类型归并（规则/坑/做法/方法/流程），同类合并成一张，不复制流水账；已被推翻的写 `superseded` + 替代关系。
- 当前首批：本轮新发现 KB-0001～KB-0007；跨会话导入 KB-0008～KB-0021（一套引擎、seek 单一真源、行统一、本地歌词、C 方案导入、网易分页、纸色令牌、Intel UI 时序、overlay GeometryReader、交付口径、旧能力迁移、真机证据口径、闸体系、数据单一真源）。
- 每轮结束后，新发现继续增量入库（见 §0）；不要求一次导完所有历史，但**每次遇到旧坑没有对应卡，就当场补一张**（遇到即补，越用越全）。

## 3 更新与淘汰

- 新证据**推翻**旧卡：旧卡 `status` 改 `superseded`，卡片顶部写“已被 KB-XXXX 取代（原因+日期）”，**不删除**；新卡写清替代关系。
- 口径追加：在原卡补“追加/变更”小节并更新 `updated`，不要另起一张含义重叠的卡。
- 编号不复用；`id` 与文件名前缀必须一致。

## 4 工具与闸（同一份校验，不造第二套）

- `tools/dev/kb_lib.py`：校验逻辑唯一实现（被下面两处共用）。
- `tools/dev/kb.py`：`list / search / show / check`（纯标准库，不联网、不写文件）。
- `tools/gates/g37_knowledge_base.py` + `g37_knowledge_base_test.py`：G37 契约闸与红/绿考试，已注册进 `tools/gates/run_all.py`。
  - 检查：`index.json` 合法；必填字段；`id` 唯一；状态/类型枚举；`index` ↔ `paths/*.md` 双向一致；每张卡含五个必填章节；`AGENTS.md` 必须引用 `docs/knowledge/`；本 README 必须给出 `kb.py search` 与 `kb.py check`。

## 5 与交付/裁判的关系

- 交付前：`python tools/dev/kb.py check` + 全闸（含 G37）通过。
- `docs/dev/HANDOFF.md` / `docs/dev/v3-M*-plan.md` 写明本轮**新增/更新的 KB 编号**。
- 独立裁判必须核对：本轮每个新根因/口径变更是否都有 KB 路径卡；**缺卡算 MUST_FIX**。
- 本知识库是“用户级 harness”的一部分：模型可以换，但规则、路径卡、闸都在仓库里。

## 6 目录

```
docs/knowledge/
  README.md                ← 本文件
  index.json               ← 机器可读索引（唯一清单）
  templates/PATH-CARD.md   ← 卡片模板
  paths/KB-XXXX-*.md       ← 路径卡
```
